import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = DaypartWeatherBandsMotion;

/// Four overlapping weather bands (morning, day, evening, night) under a header: one band is open
/// and shows its icon, condition and stats. A tap opens a band, a vertical drag slides between
/// them. With [autoPlay] each band holds two seconds and hands over to the next (8 s loop); a
/// touch stops the loop, which resumes from the open band two seconds after the last touch.
class DaypartWeatherBands extends StatefulWidget {
  const DaypartWeatherBands({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = _M.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<DaypartWeatherBands> createState() => _DaypartWeatherBandsState();
}

/// The screen's measures in points.
class _Layout {
  _Layout(this.width, this.height, this.top, this.bottom, this.dpr)
    : headerBottom = top + 64,
      fullHeight = height - top - 64,
      openHeight = height - top - 64 - bottom - 3 * _M.closed {
    span = (openHeight - _M.closed).clamp(1, double.infinity).toDouble();
    hairTop = (openHeight - 100)
        .clamp(_M.closed + 200, double.infinity)
        .toDouble();
    detailTop =
        _M.closed +
        ((hairTop - _M.closed - 160) / 2 + .5)
            .floorToDouble()
            .clamp(4, double.infinity)
            .toDouble();
    final open = openHeight < fullHeight ? openHeight : fullHeight;
    for (var i = 0; i < 4; i++) {
      final c = DaypartWeatherBand.bands[i].colors;
      bandShaders.add(
        ui.Gradient.linear(
          Offset.zero,
          Offset(0, open),
          [rgb(c[0]), rgb(c[1]), rgb(c[2])],
          const [0, .45, 1],
        ),
      );
    }
  }

  final double width, height, top, bottom, dpr;
  final double headerBottom, fullHeight, openHeight;
  late final double span, hairTop, detailTop;
  final bandShaders = <Shader>[];
  late final Shader cast = ui.Gradient.linear(
    const Offset(0, -14),
    Offset.zero,
    [rgb(0x2E140E, 0), rgb(0x2E140E, .16)],
  );
  late final Shader header = ui.Gradient.linear(
    Offset.zero,
    Offset(0, top + 64),
    [rgb(0x94B19B), rgb(0x8BA892), rgb(0x83A08A)],
    const [0, .5, 1],
  );
  late final Shader headerShade = ui.Gradient.linear(
    Offset(0, top + 64),
    Offset(0, top + 74),
    [rgb(0x28221A, .16), rgb(0x28221A, 0)],
  );

  bool same(_Layout? o) =>
      o != null &&
      o.width == width &&
      o.height == height &&
      o.top == top &&
      o.bottom == bottom &&
      o.dpr == dpr;
}

/// What one frame shows.
class _View {
  final weights = Float64List(4)..[0] = 1;
  final tops = Float64List(4);
  double alpha = 1, clock = 0;
}

class _DaypartWeatherBandsState extends State<DaypartWeatherBands>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _view = _View();
  _Layout? _layout;

  double _clock = 0, _loopTime = 0;
  bool _playing = true;

  /// Rest weights, or a spring's target, and where the spring left from.
  final _to = Float64List(4)..[0] = 1;
  final _from = Float64List(4);
  double? _springAt;
  double _alpha = 1;

  // The Reduce Motion cross-fade.
  final _fadeFrom = Float64List(4);
  double _fadeFromAlpha = 1;
  int _fadeTarget = 0;
  double? _fadeAt;

  // The touch.
  int? _pointer;
  double _startY = 0, _lastY = 0, _velocity = 0, _startFocus = 0;
  Duration _startAt = Duration.zero, _lastAt = Duration.zero;
  bool _dragging = false;
  int _startBand = 0;
  double? _idleAt;
  int _dominant = 0;

  bool get _auto => widget.autoPlay && !reducedMotion;

  static final double _settle = springSettleTime(
    stiffness: _M.stiffness,
    damping: _M.damping,
    epsilon: 1e-4,
  );

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion ||
          _fadeAt != null ||
          _springAt != null ||
          _idleAt != null);

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  void onReducedMotion(bool reduced) => _restart();

  @override
  void didUpdateWidget(DaypartWeatherBands oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _restart();
    _present();
    wake();
  }

  void _restart() {
    _pointer = null;
    _fadeAt = null;
    _springAt = null;
    _idleAt = null;
    _to.fillRange(0, 4, 0);
    _to[0] = 1;
    _alpha = 1;
    _clock = 0;
    _loopTime = 0;
    _playing = true;
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (!reducedMotion) _clock = _M.wrap(_clock + dt);
    if (_playing && _auto) _loopTime = _M.wrap(_loopTime + dt);
    final idle = _idleAt;
    if (idle != null && _pointer == null && now - idle >= 2) {
      _idleAt = null;
      if (!_playing && _auto) {
        // The loop picks up at the open band, as if it had never stopped.
        final band = _M.dominant(_view.weights);
        _springAt = null;
        _to.fillRange(0, 4, 0);
        _to[band] = 1;
        _alpha = 1;
        _loopTime = 2.0 * band;
        _playing = true;
      }
    }
    _present();
  }

  void _present() {
    final w = _view.weights, preview = widget.previewTime;
    if (preview != null) {
      final t = _M.wrap(preview);
      _M.autoWeights(t, w);
      _view
        ..alpha = 1
        ..clock = t;
    } else {
      _view.clock = reducedMotion ? .45 : _clock;
      final fadeAt = _fadeAt;
      if (fadeAt != null) {
        final elapsed = now - fadeAt;
        if (elapsed >= .3) {
          _fadeAt = null;
          _to.fillRange(0, 4, 0);
          _to[_fadeTarget] = 1;
          _alpha = 1;
          w.setAll(0, _to);
          _view.alpha = 1;
        } else if (elapsed < .11) {
          w.setAll(0, _fadeFrom);
          _view.alpha =
              _fadeFromAlpha * (1 - _M.inOutQuad(_M.seg(elapsed, 0, .11)));
        } else {
          w.fillRange(0, 4, 0);
          w[_fadeTarget] = 1;
          _view.alpha = _M.inOutQuad(_M.seg(elapsed, .11, .3));
        }
      } else if (_playing && _auto) {
        _M.autoWeights(_loopTime, w);
        _view.alpha = 1;
      } else {
        final at = _springAt;
        if (at != null && now - at < _settle) {
          final s = now - at;
          for (var i = 0; i < 4; i++) {
            w[i] = spring(
              _from[i],
              _to[i],
              s,
              stiffness: _M.stiffness,
              damping: _M.damping,
            );
          }
        } else {
          _springAt = null;
          w.setAll(0, _to);
        }
        _view.alpha = _alpha;
      }
    }
    final layout = _layout;
    if (layout != null) _M.tops(w, layout.openHeight, _view.tops);
    _frame.value++;
    final dominant = _M.dominant(w);
    if (dominant != _dominant) {
      _dominant = dominant;
      if (mounted) setState(() {});
    }
  }

  /// The visible frame becomes the rest state: the loop and any spring stop there.
  void _freeze() {
    _present();
    _playing = false;
    _to.setAll(0, _view.weights);
    _springAt = null;
    _alpha = _view.alpha;
  }

  void _springTo(int target) {
    _from.setAll(0, _view.weights);
    _to.fillRange(0, 4, 0);
    _to[target] = 1;
    _springAt = now;
  }

  void _fadeTo(int target) {
    _fadeFrom.setAll(0, _view.weights);
    _fadeFromAlpha = _view.alpha;
    _fadeTarget = target;
    _fadeAt = now;
  }

  void _select(int target) {
    if (target != _M.dominant(_view.weights)) HapticFeedback.lightImpact();
    reducedMotion ? _fadeTo(target) : _springTo(target);
  }

  void _accessibilitySelect(int index) {
    if (widget.previewTime != null) return;
    _freeze();
    _select(index);
    _idleAt = now;
    _present();
    wake();
  }

  void _onDown(PointerDownEvent e) {
    final layout = _layout;
    if (widget.previewTime != null || _pointer != null || layout == null)
      return;
    if (e.localPosition.dy < layout.headerBottom)
      return; // the header takes no touches
    _pointer = e.pointer;
    _idleAt = null;
    _freeze();
    _startY = _lastY = e.localPosition.dy - layout.headerBottom;
    _startAt = _lastAt = e.timeStamp;
    _velocity = 0;
    _dragging = false;
    _present();
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    final layout = _layout;
    if (e.pointer != _pointer || layout == null) return;
    final y = e.localPosition.dy - layout.headerBottom, dy = y - _startY;
    final dt = (e.timeStamp - _lastAt).inMicroseconds / 1e6;
    if (dt > .001) {
      _velocity = .7 * ((y - _lastY) / dt) + .3 * _velocity;
      _lastAt = e.timeStamp;
    }
    _lastY = y;
    if (!_dragging) {
      if (dy.abs() < 10) return;
      _dragging = true;
      final ws = _view.weights;
      final adjacent = ws[0] < .01 || ws[3] < .01;
      _startFocus = adjacent
          ? ws[1] + 2 * ws[2] + 3 * ws[3]
          : _M.dominant(ws).toDouble();
      _startBand = _M.dominant(ws);
    }
    if (reducedMotion) return;
    _M.tentWeights(_M.rubber(_startFocus - dy / layout.span), _to);
    _springAt = null;
    _present();
  }

  void _onUp(PointerUpEvent e) {
    final layout = _layout;
    if (e.pointer != _pointer || layout == null) return;
    _pointer = null;
    final y = e.localPosition.dy - layout.headerBottom, dy = y - _startY;
    if (_dragging) {
      if (reducedMotion) {
        _select((_startBand + (dy < 0 ? 1 : -1)).clamp(0, 3));
      } else {
        final focus = _startFocus - dy / layout.span;
        final projected = focus - .18 * _velocity / layout.span;
        final target = (projected + .5).floor().clamp(0, 3);
        if (target != _startBand) HapticFeedback.lightImpact();
        _springTo(target);
      }
    } else if ((e.timeStamp - _startAt).inMilliseconds < 500) {
      final tops = _view.tops;
      var band = 0;
      for (var i = 3; i >= 1; i--) {
        if (y >= tops[i]) {
          band = i;
          break;
        }
      }
      _select(band);
    }
    _idleAt = now;
    _present();
    wake();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_dragging && !reducedMotion) _springTo(_M.dominant(_view.weights));
    _idleAt = now;
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context),
        dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: rgb(0x4E363B),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final layout = _Layout(
            size.width,
            size.height,
            padding.top,
            padding.bottom,
            dpr,
          );
          if (!layout.same(_layout)) {
            _layout = layout;
            _M.tops(_view.weights, layout.openHeight, _view.tops);
          }
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onCancel,
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: _Painter(
                  _frame,
                  _view,
                  _layout!,
                  _dominant,
                  _accessibilitySelect,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }
}

class _Painter extends CustomPainter {
  _Painter(this.frame, this.view, this.layout, this.dominant, this.select)
    : super(repaint: frame);
  final ValueNotifier<int> frame;
  final _View view;
  final _Layout layout;
  final int dominant;
  final void Function(int) select;

  static final _art = DaypartWeatherBandsArtwork();
  static final _paint = Paint();
  static final _layer = Paint();
  static final _styles = <int, TextStyle>{};
  static const _headerInk = 0xFBF6EE;

  /// Text styles per (kind, ink), built once.
  static TextStyle _style(int kind, int ink) =>
      _styles[kind << 24 | ink] ??= switch (kind) {
        0 => typeStyle(
          11,
          rgb(ink),
          weight: FontWeight.w700,
          kerning: 2.2,
        ), // label
        1 => typeStyle(
          30,
          rgb(ink),
          weight: FontWeight.w300,
          lineHeight: 36,
        ), // temperature
        2 => typeStyle(12, rgb(ink, .74), weight: FontWeight.w600), // hours
        3 => typeStyle(13, rgb(ink, .84)), // feels like
        4 => typeStyle(24, rgb(ink), lineHeight: 30), // condition
        5 => typeStyle(14, rgb(ink), lineHeight: 19), // note
        6 => typeStyle(
          10.5,
          rgb(ink, .66),
          weight: FontWeight.w700,
          kerning: 1.6,
        ), // stat name
        7 => typeStyle(
          17,
          rgb(ink),
          weight: FontWeight.w500,
          lineHeight: 22,
        ), // stat value
        8 => typeStyle(
          17,
          rgb(ink),
          weight: FontWeight.w600,
          lineHeight: 22,
        ), // place
        _ => typeStyle(
          12,
          rgb(ink, .78),
          weight: FontWeight.w500,
          lineHeight: 16,
        ), // date
      };

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout, w = l.width;
    canvas.clipRect(Offset.zero & size);
    canvas.save();
    canvas.translate(0, l.headerBottom);
    for (var i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(0, view.tops[i]);
      _band(canvas, i);
      canvas.restore();
    }
    canvas.restore();

    // The header and its shade over the bands.
    _paint.color = const Color(0xFF000000);
    _paint.shader = l.header;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, l.top + 64), _paint);
    _paint.shader = null;
    _paint.color = rgb(_headerInk);
    canvas.save();
    canvas.translate(24, l.top + 15);
    canvas.drawPath(DaypartWeatherBandsArtwork.pin, _paint);
    canvas.restore();
    textPainter(
      'Larkhaven',
      _style(8, _headerInk),
    ).paint(canvas, Offset(46, l.top + 11));
    textPainter(
      'Tuesday, 10 November',
      _style(9, _headerInk),
    ).paint(canvas, Offset(46, l.top + 34));
    canvas.save();
    canvas.translate(w - 75, l.top + 23);
    _art.headerMarks(canvas, rgb(_headerInk));
    canvas.restore();
    _paint.color = const Color(0xFF000000);
    _paint.shader = l.headerShade;
    canvas.drawRect(Rect.fromLTWH(0, l.headerBottom, w, 10), _paint);
    _paint.shader = null;
  }

  void _band(Canvas canvas, int index) {
    final l = layout,
        w = l.width,
        band = DaypartWeatherBand.bands[index],
        ink = band.ink;
    final openness = view.weights[index], alpha = view.alpha;
    _paint.color = rgb(band.colors[2]);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, l.fullHeight), _paint);
    if (index > 0) {
      _paint.color = const Color(0xFF000000);
      _paint.shader = l.cast;
      canvas.drawRect(Rect.fromLTWH(0, -14, w, 14), _paint);
    }
    _paint.color = const Color(0xFF000000);
    _paint.shader = l.bandShaders[index];
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        0,
        w,
        l.openHeight < l.fullHeight ? l.openHeight : l.fullHeight,
      ),
      _paint,
    );
    _paint.shader = null;
    if (index > 0) {
      _paint.color = rgb(0xFFFFFF, .14);
      canvas.drawRect(Rect.fromLTWH(0, 0, w, 1), _paint);
    }

    textPainter(band.label, _style(0, ink)).paint(canvas, const Offset(24, 16));
    textPainter(band.temp, _style(1, ink)).paint(canvas, const Offset(23, 30));
    final hours = textPainter(band.hours, _style(2, ink));
    hours.paint(canvas, Offset(w - 24 - hours.width, 16));
    final feels = textPainter(band.feels, _style(3, ink));
    feels.paint(canvas, Offset(w - 24 - feels.width, 38));

    // The details rise in as the band opens.
    var e = _reveal(openness, .15, .8);
    if (e * alpha > .001) {
      final y = l.detailTop + 18 * (1 - e), scale = 1 - .28 + .28 * e;
      final layered = _begin(
        canvas,
        Rect.fromLTWH(4, y - 10, 180, 180),
        e * alpha,
      );
      canvas.save();
      canvas.translate(14 + 80, y + 80);
      canvas.scale(scale);
      canvas.translate(-80, -80);
      _art.icon(canvas, index, view.clock);
      canvas.restore();
      if (layered) canvas.restore();
    }
    final textWidth = w - 204;
    e = _reveal(openness, .35, .9);
    if (e * alpha > .001) {
      final y = l.detailTop + 42 + 10 * (1 - e);
      final layered = _begin(
        canvas,
        Rect.fromLTWH(180, y - 4, textWidth + 8, 38),
        e * alpha,
      );
      textPainter(
        band.condition,
        _style(4, ink),
        maxLines: 1,
      ).paint(canvas, Offset(184, y));
      if (layered) canvas.restore();
    }
    e = _reveal(openness, .42, .95);
    if (e * alpha > .001) {
      final y = l.detailTop + 78 + 10 * (1 - e);
      final layered = _begin(
        canvas,
        Rect.fromLTWH(180, y - 4, textWidth + 8, 46),
        e * alpha,
      );
      textPainter(
        band.note,
        _style(5, ink),
        width: textWidth,
        maxLines: 2,
      ).paint(canvas, Offset(184, y));
      if (layered) canvas.restore();
    }
    e = _reveal(openness, .5, 1);
    if (e * alpha > .001) {
      final y = l.hairTop + 8 * (1 - e), hair = 2 / l.dpr;
      final layered = _begin(
        canvas,
        Rect.fromLTWH(20, y - 4, w - 40, 80),
        e * alpha,
      );
      _paint.color = rgb(ink, .2);
      canvas.drawRect(Rect.fromLTWH(24, y, w - 48, hair), _paint);
      final column = (w - 48) / 3, top = y + hair + 16;
      for (var i = 0; i < 3; i++) {
        final x = 24 + column * i;
        final name = textPainter(band.stats[i].$1, _style(6, ink));
        name.paint(canvas, Offset(x, top));
        textPainter(
          band.stats[i].$2,
          _style(7, ink),
        ).paint(canvas, Offset(x, top + name.height + 4));
      }
      if (layered) canvas.restore();
    }
  }

  static double _reveal(double openness, double from, double to) =>
      _M.easeOutCubic(_M.seg(openness, from, to));

  /// `.opacity()` on a group: a layer only while partly faded.
  static bool _begin(Canvas canvas, Rect bounds, double opacity) {
    if (opacity >= .999) return false;
    _layer.color = Color.fromRGBO(0, 0, 0, opacity);
    canvas.saveLayer(bounds, _layer);
    return true;
  }

  @override
  bool shouldRepaint(_Painter old) => old.layout != layout;

  @override
  bool shouldRebuildSemantics(_Painter old) =>
      old.dominant != dominant || old.layout != layout;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final l = layout, tops = view.tops;
    return [
      CustomPainterSemantics(
        rect: Rect.fromLTWH(0, 0, l.width, l.headerBottom),
        properties: const SemanticsProperties(
          label: 'Larkhaven, Tuesday, 10 November',
          header: true,
          textDirection: TextDirection.ltr,
        ),
      ),
      for (var i = 0; i < 4; i++)
        CustomPainterSemantics(
          rect: Rect.fromLTRB(
            0,
            l.headerBottom + tops[i],
            l.width,
            l.headerBottom + (i < 3 ? tops[i + 1] : l.fullHeight),
          ),
          properties: SemanticsProperties(
            label: DaypartWeatherBand.bands[i].spoken,
            button: true,
            selected: i == dominant,
            textDirection: TextDirection.ltr,
            onTap: () => select(i),
          ),
        ),
    ];
  };
}
