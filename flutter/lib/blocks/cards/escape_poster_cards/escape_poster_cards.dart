import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = EscapePosterCardsMotion;

const _dir = 'lib/blocks/cards/escape_poster_cards';
const _archivo = 'EscapePosterCardsArchivoExpandedBlack';

/// The four photographs, decoded once.
abstract final class EscapePosterCardsResources {
  static final photos = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => photos.length == 4;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final loaded = <ui.Image>[];
    for (final trip in _M.trips) {
      final data = await rootBundle.load('$_dir/assets/${trip.photo}.jpg');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      loaded.add((await codec.getNextFrame()).image);
    }
    photos.addAll(loaded);
  }
}

/// Wander Post, travel posters over full-screen photos. Every 2.2 s the cream poster turns through
/// 90 degrees and comes back as the next trip while the next photo wipes in from the right. A
/// sideways swipe (300 pt a trip) turns the posters by hand; on release it snaps to the nearest
/// trip, holds 2 s and plays on from there.
class EscapePosterCards extends StatefulWidget {
  const EscapePosterCards({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.brand = 'Wander Post',
    this.action = 'See this trip',
  });

  final bool autoPlay;
  final String brand, action;

  /// Freezes the loop at this time (seconds, taken modulo [EscapePosterCardsMotion.loop]).
  final double? previewTime;

  @override
  State<EscapePosterCards> createState() => EscapePosterCardsState();
}

class EscapePosterCardsState extends State<EscapePosterCards>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _EscapePosterCardsPainter(this, _repaint);

  bool touching = false, _activated = false;
  double _grabbed = 0, _manual = 0, _lastStep = 0, _snapFrom = 0, _snapTo = 0;
  double? _released;
  int? _pointer;
  Offset _down = Offset.zero;

  @override
  void initState() {
    super.initState();
    if (!EscapePosterCardsResources.ready) {
      EscapePosterCardsResources.load().then((_) {
        if (mounted) _fontsChanged();
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.drop();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.drop();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(EscapePosterCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) touching = false;
    _repaint.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null || reducedMotion) return false;
    final released = _released;
    return widget.autoPlay ||
        touching ||
        (released != null && now - released < _M.snap);
  }

  @override
  void onTick(double now, double dt) => _repaint.value++;

  /// The trip index shown now (fractional while a poster turns).
  double get index {
    final preview = widget.previewTime;
    if (preview != null) return _M.index(_M.mod(preview, _M.loop));
    if (reducedMotion) return 0;
    if (touching) return _manual;
    final released = _released;
    if (released != null) {
      final since = math.max(0.0, now - released);
      if (since < _M.snap)
        return _snapFrom + (_snapTo - _snapFrom) * _M.ease(since / _M.snap);
      if (since <= _M.snap + _M.hold || !widget.autoPlay) return _snapTo;
      return _M.index(
        _M.mod(_M.wrap(_snapTo) * _M.stop + since - _M.snap - _M.hold, _M.loop),
      );
    }
    return widget.autoPlay ? _M.index(_M.mod(now, _M.loop)) : _manual;
  }

  void _pointerDown(PointerDownEvent event) {
    if (reducedMotion || widget.previewTime != null || _pointer != null) return;
    _pointer = event.pointer;
    _down = event.localPosition;
    final current = index;
    _grabbed = current;
    _manual = current;
    _lastStep = (current + .5).floorToDouble();
    touching = true;
    _activated = false;
    _released = null;
    wake();
    _repaint.value++;
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer || !touching) return;
    final d = event.localPosition - _down;
    if (!_activated) {
      if (d.distance < 4) return;
      _activated = true;
    }
    _manual = _grabbed - d.dx / 300;
    final step = (_manual + .5).floorToDouble();
    if (step != _lastStep) {
      _lastStep = step;
      HapticFeedback.selectionClick();
    }
    _repaint.value++;
  }

  void _pointerEnd(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (!touching) return;
    touching = false;
    _activated = false;
    _snapFrom = _manual;
    _snapTo = (_manual + .5).floorToDouble();
    _released = now;
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    _painter.insets = MediaQuery.paddingOf(context);
    final face = _M.wrap(index.roundToDouble());
    return Semantics(
      label: 'Trip poster. Swipe for the next trip.',
      value: _M.trips[face].title.replaceAll('\n', ' '),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: _pointerEnd,
        onPointerCancel: _pointerEnd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(child: CustomPaint(painter: _painter)),
            Semantics(
              button: true,
              label: widget.action,
              child: const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _EscapePosterCardsPainter extends CustomPainter {
  _EscapePosterCardsPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final EscapePosterCardsState state;
  EdgeInsets insets = EdgeInsets.zero;
  final _posters = List<ui.Picture?>.filled(4, null);
  ui.Picture? _overlay;
  Size? _overlaySize;
  EdgeInsets? _overlayInsets;

  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _fill = Paint();
  final _shadow = Paint()
    ..color = rgb(0, .3)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  final _matrix = Matrix4.identity(), _temp = Matrix4.identity();

  void drop() {
    for (var i = 0; i < 4; i++) {
      _posters[i]?.dispose();
      _posters[i] = null;
    }
    _overlay?.dispose();
    _overlay = null;
  }

  static ui.Picture _record(void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  /// `aspectFill` of photo [k] into [frame], clipped to it.
  void _photo(Canvas canvas, int k, Rect frame) {
    final photo = EscapePosterCardsResources.photos[k];
    final w = photo.width.toDouble(), h = photo.height.toDouble();
    final s = math.max(frame.width / w, frame.height / h);
    canvas.save();
    canvas.clipRect(frame);
    canvas.drawImageRect(
      photo,
      Rect.fromLTWH(0, 0, w, h),
      Rect.fromCenter(center: frame.center, width: w * s, height: h * s),
      _image,
    );
    canvas.restore();
  }

  ui.Picture _poster(int k) => _posters[k] ??= _record((canvas) {
    final trip = _M.trips[k];
    final green = rgb(0x1E4D2B);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 264, 360),
        const Radius.circular(10),
      ),
      Paint()..color = rgb(0xF6F2E7),
    );
    canvas.save();
    const window = Rect.fromLTWH(10, 10, 244, 156);
    canvas.clipRRect(RRect.fromRectAndRadius(window, const Radius.circular(3)));
    _photo(canvas, k, window);
    canvas.restore();
    final title = TextPainter(
      text: TextSpan(
        text: trip.title,
        style: TextStyle(
          fontFamily: _archivo,
          fontSize: 30,
          letterSpacing: -.8,
          height: 32 / 30,
          leadingDistribution: TextLeadingDistribution.even,
          color: green,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 236);
    title.paint(canvas, const Offset(14, 180));
    title.dispose();
    final values = [
      ('DATE', trip.date),
      ('FROM', trip.from),
      ('FOR', trip.nights),
      ('BOARD', trip.board),
    ];
    for (var i = 0; i < 4; i++) {
      final row = TextPainter(
        text: TextSpan(
          style: TextStyle(
            fontFamily: systemFamily(11),
            fontSize: 11,
            height: 15 / 11,
            leadingDistribution: TextLeadingDistribution.even,
            color: green,
          ),
          children: [
            TextSpan(
              text: '${values[i].$1} ',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(text: values[i].$2),
          ],
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 180);
      row.paint(canvas, Offset(14, 286 + 15.0 * i));
      row.dispose();
    }
    final price = TextPainter(
      text: TextSpan(
        text: r'from $640',
        style: TextStyle(fontFamily: _archivo, fontSize: 13, color: green),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    price.paint(
      canvas,
      Offset(250 - price.width, 347 - price.height.ceilToDouble()),
    );
    price.dispose();
  });

  /// Gradients and heading: fixed for a size and safe area.
  ui.Picture _overlayFor(Size size) {
    if (_overlay != null && _overlaySize == size && _overlayInsets == insets)
      return _overlay!;
    _overlay?.dispose();
    _overlaySize = size;
    _overlayInsets = insets;
    return _overlay = _record((canvas) {
      final top = Rect.fromLTWH(0, 0, size.width, insets.top + 90);
      canvas.drawRect(
        top,
        Paint()
          ..shader = ui.Gradient.linear(top.topCenter, top.bottomCenter, [
            rgb(0, .35),
            rgb(0, 0),
          ]),
      );
      final bottom = Rect.fromLTWH(0, size.height - 220, size.width, 220);
      canvas.drawRect(
        bottom,
        Paint()
          ..shader = ui.Gradient.linear(bottom.topCenter, bottom.bottomCenter, [
            rgb(0, 0),
            rgb(0, .55),
          ]),
      );
      final mid = insets.top + 8 + 17;
      final brand = textPainter(
        state.widget.brand,
        const TextStyle(
          fontFamily: _archivo,
          fontSize: 17,
          color: Color(0xFFFFFFFF),
        ),
      );
      brand.paint(canvas, Offset(24, mid - brand.height / 2));
      final deals = textPainter(
        'Deals · Spring',
        typeStyle(14, rgb(0xFFFFFF, .8), weight: FontWeight.w600),
      );
      deals.paint(
        canvas,
        Offset(size.width - 24 - deals.width, mid - deals.height / 2),
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x1B2A22));
    if (!EscapePosterCardsResources.ready) return;
    final index = state.index;
    final base = index.floorToDouble();
    final fraction = index - base;
    final face = _M.wrap(fraction < .5 ? base : base + 1);
    final angle = fraction < .5 ? fraction * 180 : (fraction - 1) * 180;
    final scale = 1 - .06 * math.sin(math.pi * fraction);
    final w = size.width, h = size.height;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _photo(canvas, _M.wrap(base), Rect.fromLTWH(-60 * fraction, 0, w + 60, h));
    if (fraction > 0) {
      final edge = w * (1 - fraction);
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(edge, 0, w - edge, h));
      _photo(
        canvas,
        _M.wrap(base + 1),
        Rect.fromLTWH(60 * (1 - fraction), 0, w + 60, h),
      );
      canvas.restore();
    }
    canvas.drawPicture(_overlayFor(size));

    // The poster, turning about its centre.
    canvas.save();
    canvas.translate((w - 264) / 2, h * .47 - 180);
    _turn(angle, scale);
    canvas.transform(_matrix.storage);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 14, 264, 360),
        const Radius.circular(10),
      ),
      _shadow,
    );
    canvas.drawPicture(_poster(face));
    canvas.restore();

    // Footer: page dots and the button.
    final top = h - insets.bottom - 14 - 84;
    var widths = 0.0;
    for (var k = 0; k < 4; k++) {
      widths += 8 + 18 * (1 - _distance(index, k));
    }
    var x = w / 2 - (widths + 24) / 2;
    for (var k = 0; k < 4; k++) {
      final d = _distance(index, k);
      final dot = 8 + 18 * (1 - d);
      _fill.color = rgb(0xFFFFFF, .45 + .55 * (1 - d));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, top, dot, 8),
          const Radius.circular(4),
        ),
        _fill,
      );
      x += dot + 8;
    }
    final button = Rect.fromLTWH(24, top + 26, w - 48, 58);
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(29)),
      _fill..color = rgb(0xF6F2E7),
    );
    final label = textPainter(
      state.widget.action,
      TextStyle(fontFamily: _archivo, fontSize: 15, color: rgb(0x1E4D2B)),
    );
    label.paint(
      canvas,
      button.center - Offset(label.width / 2, label.height / 2),
    );
    canvas.restore();
  }

  static double _distance(double index, int k) =>
      math.min(1.0, (_M.mod(index - k + 2, 4) - 2).abs());

  /// The poster's turn: perspective (m34 = -1/900), y rotation and scale about the 264 x 360 centre.
  void _turn(double angle, double scale) {
    _matrix
      ..setIdentity()
      ..setTranslationRaw(132, 180, 0);
    _temp
      ..setIdentity()
      ..setEntry(3, 2, -1 / 900);
    _matrix.multiply(_temp);
    _temp
      ..setIdentity()
      ..setRotationY(angle * math.pi / 180);
    _matrix.multiply(_temp);
    _temp
      ..setIdentity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale);
    _matrix.multiply(_temp);
    _temp
      ..setIdentity()
      ..setTranslationRaw(-132, -180, 0);
    _matrix.multiply(_temp);
    final m = _matrix.storage;
    m[2] = m[6] = m[14] = m[8] = m[9] = m[11] = 0;
    m[10] = 1;
  }

  @override
  bool shouldRepaint(_EscapePosterCardsPainter oldDelegate) => false;
}
