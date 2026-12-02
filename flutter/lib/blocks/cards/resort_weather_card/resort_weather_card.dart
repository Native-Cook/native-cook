import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart';

typedef _M = ResortWeatherCardMotion;

/// A ski resort on a light card inside a near-black panel: a strip of thumbnails picks the resort,
/// and the card shows its photo under a little snowfall, the temperature on a seven-segment
/// display, a cluster of fans, the name and three facts. Picking another resort wipes its photo in
/// from the top, ticks the display through the degrees in between and rolls the texts.
class ResortWeatherCard extends StatefulWidget {
  const ResortWeatherCard({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.resorts = resortWeatherCardResorts,
    this.fans = resortWeatherCardFans,
    this.country = 'Austria',
    this.mapLabel = 'Map',
    this.temperatureLabel = 'Temperature',
    this.temperatureNote = 'Currently',
    this.onSelect,
    this.onBack,
    this.onMap,
  });

  /// Picks the next resort by itself every 2.2 seconds (loop 8.8 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [ResortWeatherCardMotion.loop]).
  final double? previewTime;
  final List<ResortWeatherCardResort> resorts;

  /// The three round badges on the photo, smallest first.
  final List<ResortWeatherCardFan> fans;
  final String country, mapLabel, temperatureLabel, temperatureNote;

  /// Called with the index of the resort a thumbnail picks.
  final ValueChanged<int>? onSelect;
  final VoidCallback? onBack, onMap;

  @override
  State<ResortWeatherCard> createState() => ResortWeatherCardState();
}

class ResortWeatherCardState extends State<ResortWeatherCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);

  /// The live state after a touch; the untouched loop replays its film into [_film].
  final live = ResortWeatherCardModel();
  final _film = ResortWeatherCardModel();
  bool _touched = false;
  double _filmStart = 0;
  double? _resumeAt;
  int _selected = 0;

  int? _pointer;
  Offset _down = Offset.zero;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.resorts.length > 1;

  @override
  void initState() {
    super.initState();
    if (!ResortWeatherCardPhotos.ready) {
      ResortWeatherCardPhotos.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ResortWeatherCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touched = false;
    _resumeAt = null;
    _filmStart = now;
    _repaint.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    // The snow never stops falling, as Swift's TimelineView only pauses under Reduce Motion.
    if (!reducedMotion) return true;
    return _resumeAt != null;
  }

  @override
  void onTick(double now, double dt) {
    final resume = _resumeAt;
    if (resume != null && now >= resume && _pointer == null) {
      _resumeAt = null;
      if (_auto) {
        // After a touch the loop waits, returns to the first resort and starts over.
        if (live.to != 0) {
          live.select(0, resume, reducedMotion);
          _filmStart = resume + _M.settle;
        } else {
          _filmStart = resume;
        }
      }
    }
    if (_touched && _resumeAt == null && _auto && now >= _filmStart)
      _touched = false;
    _repaint.value++;
    _syncSelected();
  }

  /// Loop time when the film is on screen, else null.
  double? get filmTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (_auto && !_touched) {
      final t = (now - _filmStart) % _M.loop;
      return t < 0 ? t + _M.loop : t;
    }
    return null;
  }

  /// The state on screen and the clock it is read at.
  (ResortWeatherCardModel, double) get shown {
    final t = filmTime;
    if (t != null) {
      _film.replay(t, widget.resorts.length);
      return (_film, t);
    }
    return (live, now);
  }

  /// The clock the snow falls on.
  double get snowTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    return reducedMotion ? 0 : now;
  }

  void _syncSelected() {
    final to = shown.$1.to;
    if (to != _selected) {
      _selected = to;
      // Semantics only (the selected trait); not per frame.
      if (mounted) setState(() {});
    }
  }

  double _scaleFor(Size size) =>
      math.min(1.0, math.min(size.width / _M.width, size.height / _M.height));

  Offset _toPanel(Offset p, Size size) {
    final s = _scaleFor(size);
    return Offset(
      (p.dx - (size.width - _M.width * s) / 2) / s,
      (p.dy - (size.height - _M.height * s) / 2) / s,
    );
  }

  /// Picks resort [index] the way a thumbnail tap does.
  void pick(int index) {
    if (widget.previewTime != null ||
        index < 0 ||
        index >= widget.resorts.length)
      return;
    HapticFeedback.selectionClick();
    if (!_touched) {
      final (model, t) = shown;
      live.copyFrom(model, now - t);
      _touched = true;
    }
    if (live.select(index, now, reducedMotion)) widget.onSelect?.call(index);
    _resumeAt = _auto ? now + _M.idle : null;
    _repaint.value++;
    _syncSelected();
    wake();
  }

  void _pointerDown(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
  }

  void _pointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if ((e.localPosition - _down).distance > 12) return;
    final size = (context.findRenderObject() as RenderBox).size;
    final p = _toPanel(e.localPosition, size);
    final (model, at) = shown;
    final thumbs = ResortWeatherCardLayout.thumbRects(
      model.selection.value(at),
      widget.resorts.length,
    );
    for (var i = 0; i < thumbs.length; i++) {
      if (thumbs[i].inflate(4).contains(p)) {
        pick(i);
        return;
      }
    }
    if (ResortWeatherCardLayout.back.contains(p)) widget.onBack?.call();
    if (ResortWeatherCardLayout.map.contains(p)) widget.onMap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final resorts = widget.resorts;
    return Semantics(
      label: 'Ski resorts in ${widget.country}',
      hint: 'Pick a resort from the thumbnails to see its weather',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _pointerDown,
        onPointerUp: _pointerUp,
        onPointerCancel: (_) => _pointer = null,
        child: LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            final s = _scaleFor(size);
            final origin = Offset(
              (size.width - _M.width * s) / 2,
              (size.height - _M.height * s) / 2,
            );
            Rect place(Rect r) => Rect.fromLTWH(
              origin.dx + r.left * s,
              origin.dy + r.top * s,
              r.width * s,
              r.height * s,
            );
            final thumbs = ResortWeatherCardLayout.thumbRects(
              _selected.toDouble(),
              resorts.length,
            );
            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ResortWeatherCardPainter(this, _repaint),
                  ),
                ),
                Positioned.fromRect(
                  rect: place(ResortWeatherCardLayout.back),
                  child: Semantics(
                    button: true,
                    label: 'Back, ${widget.country}',
                    onTap: widget.onBack,
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: place(ResortWeatherCardLayout.map),
                  child: Semantics(
                    button: true,
                    label: widget.mapLabel,
                    onTap: widget.onMap,
                    child: const SizedBox.expand(),
                  ),
                ),
                for (var i = 0; i < thumbs.length; i++)
                  Positioned.fromRect(
                    rect: place(thumbs[i]),
                    child: Semantics(
                      button: true,
                      selected: i == _selected,
                      label: resorts[i].name,
                      onTap: () => pick(i),
                      child: const SizedBox.expand(),
                    ),
                  ),
                Positioned.fromRect(
                  rect: place(ResortWeatherCardLayout.pill),
                  child: Semantics(
                    label:
                        '${widget.temperatureLabel} ${resorts[_selected].temperature} °C',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: place(ResortWeatherCardLayout.name),
                  child: Semantics(
                    label:
                        '${resorts[_selected].name}, ${resorts[_selected].region}',
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Rects in panel points (340 x 600) that the painter, touch and semantics share.
abstract final class ResortWeatherCardLayout {
  static const back = Rect.fromLTWH(20, 23, 110, 30);
  static const map = Rect.fromLTWH(246, 23, 74, 30);
  static const card = Rect.fromLTWH(10, _M.cardTop, 320, 440);
  static final photo = _M.photo.shift(card.topLeft);
  static final pill = Rect.fromLTWH(
    photo.left + (_M.photo.width - _M.pill.width) / 2,
    photo.top + 12,
    _M.pill.width,
    _M.pill.height,
  );
  static final name = Rect.fromLTWH(
    card.left,
    card.top + _M.nameY - 15,
    320,
    50,
  );

  static double weight(int i, double sel) => math.max(0, 1 - (i - sel).abs());

  /// The thumbnails' rects: the picked one is larger and its neighbours make room.
  static List<Rect> thumbRects(double sel, int count) {
    var total = _M.thumbGap * (count - 1);
    for (var i = 0; i < count; i++) {
      total += _M.thumb + (_M.thumbPicked - _M.thumb) * weight(i, sel);
    }
    var x = _M.width / 2 - total / 2;
    return [
      for (var i = 0; i < count; i++)
        () {
          final side = _M.thumb + (_M.thumbPicked - _M.thumb) * weight(i, sel);
          final r = Rect.fromLTWH(x, _M.thumbY - side / 2, side, side);
          x += side + _M.thumbGap;
          return r;
        }(),
    ];
  }
}

final _paths = <String, Path>{};

/// The Swift block's tiny SVG reader (M, L, C, Z), cached.
Path _svg(String d) => _paths[d] ??= () {
  final path = Path();
  final tokens = [
    for (final m in RegExp(r'[MLCZ]|-?[0-9.]+').allMatches(d)) m.group(0)!,
  ];
  var i = 0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    final command = tokens[i++];
    switch (command) {
      case 'M':
        path.moveTo(n(), n());
      case 'L':
        path.lineTo(n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      default:
        path.close();
    }
  }
  return path;
}();

/// One path of the seven-segment display per (degrees): lit and unlit segments.
final _displayPaths = <int, (Path, Path)>{};

(Path, Path) _display(int degrees) => _displayPaths[degrees] ??= () {
  final size = degrees.abs();
  const minus = 0x40;
  final tens = size >= 10
      ? _M.digits[size ~/ 10 % 10]
      : (degrees < 0 ? minus : 0);
  final glyphs = [
    (0.0, _M.glyph.width, size >= 10 && degrees < 0 ? minus : 0, true),
    (_M.glyphPitch, _M.glyph.width, tens, true),
    (_M.glyphPitch * 2, _M.glyph.width, _M.digits[size % 10], true),
    (_M.degreeX, _M.degreeWidth, 0x63, false),
    (_M.unitX, _M.glyph.width, 0x39, false),
  ];
  final lit = Path(), ghost = Path();
  for (final (x, width, bits, hasGhost) in glyphs) {
    const top = 1.0;
    final bottom = top + _M.glyph.height, middle = (top + bottom) / 2;
    final left = x + 1, right = left + width;
    const gap = _M.segmentGap;
    final segments = [
      (left + gap, top, right - gap, top),
      (right, top + gap, right, middle - gap),
      (right, middle + gap, right, bottom - gap),
      (left + gap, bottom, right - gap, bottom),
      (left, middle + gap, left, bottom - gap),
      (left, top + gap, left, middle - gap),
      (left + gap, middle, right - gap, middle),
    ];
    for (var bit = 0; bit < 7; bit++) {
      final (x0, y0, x1, y1) = segments[bit];
      if (hasGhost) {
        ghost
          ..moveTo(x0, y0)
          ..lineTo(x1, y1);
      }
      if (bits & (1 << bit) != 0) {
        lit
          ..moveTo(x0, y0)
          ..lineTo(x1, y1);
      }
    }
  }
  return (lit, ghost);
}();

class _ResortWeatherCardPainter extends CustomPainter {
  _ResortWeatherCardPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final ResortWeatherCardState state;

  final _fill = Paint()..isAntiAlias = true;
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _mask = Paint()..blendMode = BlendMode.dstIn;
  static final _flakeSmall = Paint()..color = const Color(0x80FFFFFF);
  static final _flakeMid = Paint()..color = const Color(0xB3FFFFFF);
  static final _flakeBig = Paint()..color = const Color(0xE6FFFFFF);
  static String _runs(ResortWeatherCardResort r) => r.runs;
  static String _distance(ResortWeatherCardResort r) => r.distance;
  static String _lifts(ResortWeatherCardResort r) => r.lifts;
  static const _texts = [_runs, _distance, _lifts];

  ResortWeatherCard get widget => state.widget;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(
      1.0,
      math.min(size.width / _M.width, size.height / _M.height),
    );
    canvas.save();
    canvas.translate(
      (size.width - _M.width * s) / 2,
      (size.height - _M.height * s) / 2,
    );
    canvas.scale(s);

    final (model, at) = state.shown;
    final reduced = state.reducedMotion;
    final t = reduced
        ? _M.changeSeconds
        : math.min(_M.changeSeconds, at - model.changedAt);
    final sel = model.selection.value(at);

    // The panel.
    final panel = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, _M.width, _M.height),
      const Radius.circular(_M.radius),
    );
    canvas.drawRRect(panel, _fill..color = rgb(0x0f1114));
    canvas.drawRRect(
      panel.deflate(.5),
      _stroke
        ..color = rgb(0xffffff, .07)
        ..strokeWidth = 1,
    );

    _header(canvas);
    _thumbnails(canvas, sel);
    _card(canvas, model, t, sel);
    canvas.restore();
  }

  void _header(Canvas canvas) {
    const y = _M.headerY - 15;
    canvas.save();
    canvas.translate(20, y + 5);
    canvas.drawPath(
      _svg(_M.backIcon),
      _stroke
        ..color = rgb(0xffffff)
        ..strokeWidth = 1.7,
    );
    canvas.restore();
    final country = textPainter(
      widget.country,
      typeStyle(20, rgb(0xffffff), weight: FontWeight.w500),
    );
    country.paint(canvas, Offset(48, _M.headerY - country.height / 2));

    final map = RRect.fromRectAndRadius(
      ResortWeatherCardLayout.map,
      const Radius.circular(15),
    );
    canvas.drawRRect(map, _fill..color = rgb(0xffffff, .1));
    canvas.drawRRect(
      map.deflate(.5),
      _stroke
        ..color = rgb(0xffffff, .28)
        ..strokeWidth = 1,
    );
    final label = textPainter(
      widget.mapLabel,
      typeStyle(13, rgb(0xffffff), weight: FontWeight.w500),
    );
    final w = 14 + 6 + label.width;
    final x = ResortWeatherCardLayout.map.center.dx - w / 2;
    canvas.save();
    canvas.translate(x, _M.headerY - 8);
    canvas.drawPath(
      _svg(_M.pinIcon),
      _stroke
        ..color = rgb(0xffffff)
        ..strokeWidth = 1.4,
    );
    canvas.restore();
    label.paint(canvas, Offset(x + 20, _M.headerY - label.height / 2));
  }

  void _photo(Canvas canvas, int index, Rect rect) {
    final resort = widget.resorts[index];
    canvas.drawRect(rect, _fill..color = rgb(resort.tint));
    final image = ResortWeatherCardPhotos.images[resort.photo];
    if (image == null) return;
    // scaledToFill, centred.
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final k = math.max(rect.width / iw, rect.height / ih);
    final sw = rect.width / k, sh = rect.height / k;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
      rect,
      _image,
    );
  }

  void _thumbnails(Canvas canvas, double sel) {
    final rects = ResortWeatherCardLayout.thumbRects(
      sel,
      widget.resorts.length,
    );
    for (var i = 0; i < rects.length; i++) {
      final w = ResortWeatherCardLayout.weight(i, sel);
      final radius =
          _M.thumbRadius + (_M.thumbPickedRadius - _M.thumbRadius) * w;
      final rrect = RRect.fromRectAndRadius(rects[i], Radius.circular(radius));
      paintGroup(canvas, rects[i].inflate(1), .6 + .4 * w, () {
        canvas.save();
        canvas.clipRRect(rrect);
        _photo(canvas, i, rects[i]);
        canvas.restore();
        if (w > 0)
          canvas.drawRRect(
            rrect.deflate(1),
            _stroke
              ..color = rgb(0xffffff, .5 * w)
              ..strokeWidth = 2,
          );
      });
    }
  }

  /// A line of text per resort in the same place: the leaving one rolls up and out, the arriving one in from below.
  void _rolling(
    Canvas canvas,
    ResortWeatherCardModel model,
    Rect box,
    double t,
    String Function(ResortWeatherCardResort) text,
    TextStyle style, {
    bool centre = true,
  }) {
    canvas.save();
    canvas.clipRect(box);
    for (var i = 0; i < widget.resorts.length; i++) {
      final (shift, opacity) = _M.roll(i, model.from, model.to, t);
      if (opacity <= 0) continue;
      final painter = textPainter(text(widget.resorts[i]), style);
      final x = centre ? box.center.dx - painter.width / 2 : box.left;
      final y = box.center.dy - painter.height / 2 + shift * box.height;
      final bounds = Rect.fromLTWH(x, y, painter.width, painter.height);
      paintGroup(canvas, bounds, opacity, () {
        textPainter(
          text(widget.resorts[i]),
          style,
        ).paint(canvas, bounds.topLeft);
      });
    }
    canvas.restore();
  }

  void _card(
    Canvas canvas,
    ResortWeatherCardModel model,
    double t,
    double sel,
  ) {
    const card = ResortWeatherCardLayout.card;
    canvas.save();
    canvas.translate(card.left, card.top);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & _M.cardSize,
        const Radius.circular(_M.cardRadius),
      ),
      _fill..color = rgb(0xe9e9e9),
    );

    canvas.save();
    canvas.translate(_M.photo.left, _M.photo.top);
    _photoArea(canvas, model, t);
    canvas.restore();

    // Page dots: the current one is a short bar.
    final n = widget.resorts.length;
    var total = 4.0 * (n - 1);
    for (var i = 0; i < n; i++) {
      total += 4 + 10 * ResortWeatherCardLayout.weight(i, sel);
    }
    var x = _M.cardSize.width / 2 - total / 2;
    for (var i = 0; i < n; i++) {
      final w = ResortWeatherCardLayout.weight(i, sel);
      final width = 4 + 10 * w;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, _M.dotsY - 2, width, 4),
          const Radius.circular(2),
        ),
        _fill..color = rgb(0x1d1f22, .3 + .4 * w),
      );
      x += width + 4;
    }

    _rolling(
      canvas,
      model,
      Rect.fromLTWH(0, _M.nameY - 15, _M.cardSize.width, 30),
      t - _M.nameAt,
      (r) => r.name,
      typeStyle(23, rgb(0x1d1f22), weight: FontWeight.w600, kerning: -.3),
    );
    _rolling(
      canvas,
      model,
      Rect.fromLTWH(0, _M.regionY - 10, _M.cardSize.width, 20),
      t - _M.regionAt,
      (r) => r.region,
      typeStyle(14, rgb(0x86898d)),
    );
    _facts(canvas, model, t);
    canvas.restore();
  }

  void _facts(Canvas canvas, ResortWeatherCardModel model, double t) {
    const f = _M.facts;
    canvas.drawRRect(
      RRect.fromRectAndRadius(f, Radius.circular(f.height / 2)),
      _fill..color = rgb(0xd8d8d8),
    );
    final style = typeStyle(
      12.5,
      rgb(_M.fact),
      weight: FontWeight.w500,
      tabular: true,
    );
    // The three columns (icon 18 + 5 + text box) are 259 pt wide in 248: SwiftUI centres the overflow.
    const columns = [
      (_M.runsIcon, 78.0),
      (_M.distanceIcon, 56.0),
      (_M.liftsIcon, 56.0),
    ];
    var x = f.left + (f.width - 259) / 2;
    for (var j = 0; j < 3; j++) {
      final (icon, width) = columns[j];
      canvas.save();
      canvas.translate(x, f.center.dy - 9);
      canvas.drawPath(
        _svg(icon),
        _stroke
          ..color = rgb(_M.fact)
          ..strokeWidth = 1.4,
      );
      canvas.restore();
      _rolling(
        canvas,
        model,
        Rect.fromLTWH(x + 23, f.center.dy - 9, width, 18),
        t - _M.factsAt - j * _M.factsGap,
        _texts[j],
        style,
        centre: false,
      );
      x += 23 + width;
    }
  }

  void _photoArea(Canvas canvas, ResortWeatherCardModel model, double t) {
    final area = Offset.zero & _M.photo.size;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(area, const Radius.circular(_M.photoRadius)),
    );
    final from = model.from, to = model.to;
    final edge = _M.wipe(t) * (_M.photo.height + _M.feather);
    // The leaving photo lies whole under the arriving one, which the wipe cuts with a soft band.
    if (from != to) _photo(canvas, from, area);
    final cut = edge;
    if (cut >= _M.photo.height + _M.feather - 1e-9) {
      _photo(canvas, to, area);
    } else if (cut > 0) {
      canvas.saveLayer(area, Paint());
      _photo(canvas, to, area);
      _mask.shader = ui.Gradient.linear(
        Offset(0, cut - _M.feather),
        Offset(0, cut),
        [rgb(0), rgb(0, 0)],
      );
      canvas.drawRect(area, _mask);
      canvas.restore();
    }

    // Snow.
    final resorts = widget.resorts;
    final shown = (t / _M.changeSeconds).clamp(0.0, 1.0);
    final a = _M.flakeCount(resorts[from].temperature),
        b = _M.flakeCount(resorts[to].temperature);
    final flakes = a + (b - a) * shown;
    final turn = (state.snowTime % _M.loop) / _M.loop;
    final f = resortWeatherCardFlakes;
    for (var i = 0; i < _M.flakes; i++) {
      final grown = (flakes - i).clamp(0.0, 1.0);
      if (grown <= 0) continue;
      final o = i * 7;
      final fall = (f[o + 1] + f[o + 2] * turn) % 1;
      final x =
          f[o] * _M.photo.width +
          f[o + 4] * math.sin(2 * math.pi * f[o + 3] * turn + f[o + 6]);
      final y = -6 + fall * (_M.photo.height + 12);
      final radius = f[o + 5];
      canvas.drawCircle(
        Offset(x, y),
        radius * grown,
        radius < 1.2 ? _flakeSmall : (radius < 1.6 ? _flakeMid : _flakeBig),
      );
    }

    // The temperature pill.
    final pill = Rect.fromLTWH(
      (_M.photo.width - _M.pill.width) / 2,
      12,
      _M.pill.width,
      _M.pill.height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(14)),
      _fill..color = rgb(0x0b0d10),
    );
    final degrees = reducedDegrees(model, t);
    final (lit, ghost) = _display(degrees);
    canvas.save();
    canvas.translate(pill.left + 16, pill.center.dy - _M.display.height / 2);
    _stroke
      ..strokeWidth = _M.segment
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(ghost, _stroke..color = rgb(0xffffff, .1));
    canvas.drawPath(lit, _stroke..color = rgb(0xffffff));
    canvas.restore();
    final lx = pill.left + 16 + _M.display.width + 10;
    final l1 = textPainter(
      widget.temperatureLabel,
      typeStyle(10, rgb(0xffffff), weight: FontWeight.w600),
    );
    final l2 = textPainter(
      widget.temperatureNote,
      typeStyle(10, rgb(0x8d9096)),
    );
    l1.paint(canvas, Offset(lx, pill.center.dy - 13 + 6.5 - l1.height / 2));
    l2.paint(canvas, Offset(lx, pill.center.dy + 6.5 - l2.height / 2));

    // The fans, smallest first.
    final fans = widget.fans;
    for (var i = 0; i < math.min(fans.length, _M.fanSpots.length); i++) {
      final (fx, fy, size) = _M.fanSpots[i];
      final c = Offset(fx + size / 2, fy + size / 2);
      canvas.drawCircle(c, size / 2, _fill..color = rgb(fans[i].color));
      canvas.drawCircle(
        c,
        size / 2 - 1,
        _stroke
          ..color = rgb(0xffffff, .9)
          ..strokeWidth = 2,
      );
      final initials = textPainter(
        fans[i].initials,
        typeStyle(size * .34, rgb(0xffffff), weight: FontWeight.w700),
      );
      initials.paint(
        canvas,
        c - Offset(initials.width / 2, initials.height / 2),
      );
      // The heart: a 12 pt frame at the badge's bottom right, moved (3, 2) and scaled 1.2 about its centre.
      final hc = Offset(fx + size - 6 + 3, fy + size - 6 + 2);
      paintAbout(canvas, hc, () {
        canvas.save();
        canvas.translate(hc.dx - 6, hc.dy - 6);
        canvas.drawPath(_svg(_M.heartIcon), _fill..color = rgb(0xf08a3c));
        canvas.restore();
      }, scale: 1.2);
    }

    // The likes pill.
    final likes = Rect.fromLTWH(
      _M.photo.width - 12 - _M.likes.width,
      _M.photo.height - 12 - _M.likes.height,
      _M.likes.width,
      _M.likes.height,
    );
    final likesShape = RRect.fromRectAndRadius(
      likes,
      Radius.circular(likes.height / 2),
    );
    canvas.drawRRect(
      likesShape,
      _fill..color = const Color.fromRGBO(28, 32, 36, .5),
    );
    canvas.drawRRect(
      likesShape.deflate(.5),
      _stroke
        ..color = rgb(0xffffff, .3)
        ..strokeWidth = 1,
    );
    final lx0 = likes.left + (likes.width - 98) / 2;
    canvas.save();
    canvas.translate(lx0, likes.center.dy - 7);
    _stroke.strokeCap = StrokeCap.round;
    canvas.drawPath(
      _svg(_M.flakeIcon),
      _stroke
        ..color = rgb(0xffffff)
        ..strokeWidth = 1.4,
    );
    canvas.restore();
    _rolling(
      canvas,
      model,
      Rect.fromLTWH(lx0 + 20, likes.center.dy - 9, 78, 18),
      t - _M.nameAt,
      (r) => r.likes,
      typeStyle(13, rgb(0xffffff), weight: FontWeight.w500, tabular: true),
      centre: false,
    );
    canvas.restore();
  }

  int reducedDegrees(ResortWeatherCardModel model, double t) => _M.degrees(
    widget.resorts[model.from].temperature,
    widget.resorts[model.to].temperature,
    t,
  );

  @override
  bool shouldRepaint(_ResortWeatherCardPainter old) => old.state != state;
}
