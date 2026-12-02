import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ColourOrbitCardsMotion;

/// Three printed cards orbit a carousel in turn (a bear print, a sticker print, a word print) above
/// "Your everyday, with more play." Drag sideways to orbit them by hand, tap to bring the next print
/// forward; 2 s after the finger the orbit eases back and the loop plays again.
class ColourOrbitCards extends StatefulWidget {
  const ColourOrbitCards({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [ColourOrbitCardsMotion.loop]).
  final double? previewTime;

  @override
  State<ColourOrbitCards> createState() => _ColourOrbitCardsState();
}

class _ColourOrbitCardsState extends State<ColourOrbitCards>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _ColourOrbitCardsPainter(this, _repaint);
  double _clock = 0, _start = 0, _phase = 0, _velocity = 0;
  double? _lastTouch, _gestureStart;
  Offset _down = Offset.zero;
  int? _pointer;
  final _tracker = <(Duration, double)>[];

  /// The loop time drawn now (ColourOrbitCards.time(_:)).
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return math.max(0.0, preview).remainder(_M.loop);
    if (reducedMotion) return 0;
    final touched = _lastTouch;
    if (touched != null) {
      final age = math.max(0.0, _clock - touched);
      if (_gestureStart != null) return _phase;
      if (age < 2)
        return math.min(
          _M.loop - .001,
          math.max(0, _phase + _velocity * age * math.exp(-8 * age)),
        );
      if (age < 2.4) return _phase * (1 - _M.smooth((age - 2) / .4));
      return widget.autoPlay ? (age - 2.4).remainder(_M.loop) : 0;
    }
    return widget.autoPlay
        ? math.max(0.0, _clock - _start).remainder(_M.loop)
        : 0;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || _lastTouch != null);

  @override
  void onTick(double now, double dt) {
    _clock += dt;
    final touched = _lastTouch;
    // The reference's task: 2.4 s after the last touch the loop restarts from its start.
    if (touched != null && _gestureStart == null && _clock - touched >= 2.4) {
      _start = touched + 2.4;
      _lastTouch = null;
      _phase = 0;
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void didUpdateWidget(ColourOrbitCards old) {
    super.didUpdateWidget(old);
    wake();
    _repaint.value++;
  }

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _tracker
      ..clear()
      ..add((e.timeStamp, e.localPosition.dx));
    _gestureStart = time;
    _phase = _gestureStart!;
    _lastTouch = _clock;
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final dx = (e.localPosition.dx - _down.dx);
    _phase = math.min(_M.loop - .001, math.max(0, _gestureStart! + dx / 90));
    _lastTouch = _clock;
    _tracker.add((e.timeStamp, e.localPosition.dx));
    while (_tracker.length > 2 &&
        e.timeStamp - _tracker.first.$1 > const Duration(milliseconds: 100)) {
      _tracker.removeAt(0);
    }
    _repaint.value++;
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final d = e.localPosition - _down;
    if (d.dx.abs() + d.dy.abs() < 5) _phase = 2.5;
    var v = 0.0;
    if (_tracker.length > 1) {
      final first = _tracker.first, last = _tracker.last;
      final span = (last.$1 - first.$1).inMicroseconds / 1e6;
      if (span > 0) v = (last.$2 - first.$2) / span;
    }
    _velocity = math.max(-5, math.min(5, v / 90));
    _lastTouch = _clock;
    _gestureStart = null;
    HapticFeedback.lightImpact();
    wake();
  }

  void _adjust(double by) {
    if (widget.previewTime != null) return;
    _phase = math.min(_M.loop - .001, math.max(0, time + by));
    _velocity = 0;
    _lastTouch = _clock;
    wake();
    _repaint.value++;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Colour Orbit Cards',
    hint:
        'Drag sideways to orbit the cards. Tap to bring the next print forward.',
    value: 'Interactive motion preview',
    increasedValue: 'Interactive motion preview',
    decreasedValue: 'Interactive motion preview',
    onIncrease: () => _adjust(1),
    onDecrease: () => _adjust(-1),
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _pointerDown,
      onPointerMove: _pointerMove,
      onPointerUp: _pointerUp,
      onPointerCancel: _pointerUp,
      child: CustomPaint(painter: _painter, size: Size.infinite),
    ),
  );
}

class _ColourOrbitCardsPainter extends CustomPainter {
  _ColourOrbitCardsPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final _ColourOrbitCardsState state;
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _layer = Paint();
  final _order = [0, 1, 2];

  /// Gradients are fixed in each card's own space: made once, not per frame.
  final _shaders = <int, Shader>{};
  late Canvas c;

  static final _paths = {
    'star': Path()
      ..moveTo(-4, 84)
      ..lineTo(-1, 93)
      ..lineTo(9, 96)
      ..lineTo(-1, 99)
      ..lineTo(-4, 108)
      ..lineTo(-7, 99)
      ..lineTo(-17, 96)
      ..lineTo(-7, 93)
      ..close(),
    'diamond': Path()
      ..moveTo(-57, -31)
      ..lineTo(-70, -43)
      ..lineTo(-57, -56)
      ..lineTo(-45, -44)
      ..close(),
    'hexagon': Path()
      ..moveTo(-63, 25)
      ..lineTo(-38, 10)
      ..lineTo(-18, 23)
      ..lineTo(-23, 55)
      ..lineTo(-54, 61)
      ..lineTo(-70, 42)
      ..close(),
    'tulip': Path()
      ..moveTo(-65, -70)
      ..cubicTo(-82, -90, -95, -60, -56, -39)
      ..cubicTo(-22, -63, -33, -85, -48, -72)
      ..cubicTo(-53, -84, -61, -83, -65, -70)
      ..close(),
    'bag': Path()
      ..moveTo(-71, 82)
      ..lineTo(-69, 64)
      ..quadraticBezierTo(-52, 54, -36, 64)
      ..lineTo(-32, 82)
      ..lineTo(-43, 82)
      ..lineTo(-48, 75)
      ..lineTo(-57, 75)
      ..lineTo(-61, 82)
      ..close(),
    'triangle': Path()
      ..moveTo(18, 8)
      ..lineTo(53, -4)
      ..lineTo(51, 32)
      ..close(),
    'smile': Path()
      ..moveTo(34, 74)
      ..quadraticBezierTo(41, 79, 48, 74),
    'mountain': Path()
      ..moveTo(35, 127)
      ..lineTo(52, 98)
      ..lineTo(70, 127)
      ..close(),
    'plane': Path()
      ..moveTo(45, -103)
      ..lineTo(54, -96)
      ..lineTo(70, -100)
      ..lineTo(75, -94)
      ..lineTo(52, -86)
      ..lineTo(36, -91)
      ..lineTo(39, -96)
      ..lineTo(49, -93)
      ..close(),
  };

  void r(
    double x,
    double y,
    double w,
    double h,
    int color, [
    double radius = 0,
    double alpha = 1,
  ]) {
    _fill.color = rgb(color, alpha);
    final rect = Rect.fromLTWH(x, y, math.max(0, w), math.max(0, h));
    radius == 0
        ? c.drawRect(rect, _fill)
        : c.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(radius)),
            _fill,
          );
  }

  void e(
    double x,
    double y,
    double rx,
    double ry,
    int color, [
    double alpha = 1,
  ]) {
    _fill.color = rgb(color, alpha);
    c.drawOval(Rect.fromLTRB(x - rx, y - ry, x + rx, y + ry), _fill);
  }

  void line(
    double x,
    double y,
    double xx,
    double yy,
    int color, [
    double width = 1,
    double alpha = 1,
  ]) {
    _stroke
      ..color = rgb(color, alpha)
      ..strokeWidth = width;
    c.drawLine(Offset(x, y), Offset(xx, yy), _stroke);
  }

  void grad(
    double x,
    double y,
    double w,
    double h,
    int a,
    int b,
    int d, [
    double radius = 0,
    bool horizontal = false,
  ]) {
    _fill
      ..color = const Color(0xFF000000)
      ..shader = _shaders[Object.hash(x, y, w, h, a, b, d, horizontal)] ??=
          ui.Gradient.linear(
            Offset(x, y),
            Offset(horizontal ? x + w : x, horizontal ? y : y + h),
            [rgb(a), rgb(b), rgb(d)],
            const [0, .5, 1],
          );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        Radius.circular(radius),
      ),
      _fill,
    );
    _fill.shader = null;
  }

  void radial(
    double x,
    double y,
    double radius,
    int a,
    int b, [
    double alpha = 1,
  ]) {
    _fill
      ..color = const Color(0xFF000000)
      ..shader = _shaders[Object.hash(x, y, radius, a, b, alpha)] ??=
          ui.Gradient.radial(Offset(x, y), radius, [rgb(a, alpha), rgb(b, 0)]);
    c.drawCircle(Offset(x, y), radius, _fill);
    _fill.shader = null;
  }

  /// SwiftUI `Text` drawn by its top: [align] 0 leading, 1 centre, 2 trailing.
  void text(
    String value,
    double x,
    double y,
    double size,
    int color, [
    String style = 'regular',
    int align = 0,
  ]) {
    final weight = style == 'heavy'
        ? FontWeight.w800
        : style == 'bold'
        ? FontWeight.w700
        : FontWeight.w400;
    final p = textPainter(value, typeStyle(size, rgb(color), weight: weight));
    p.paint(c, Offset(x - p.width * align / 2, y));
  }

  void path(String key, int color, [double width = 0]) {
    final p = _paths[key]!;
    if (width > 0) {
      _stroke
        ..color = rgb(color)
        ..strokeWidth = width;
      c.drawPath(p, _stroke);
    } else {
      _fill.color = rgb(color);
      c.drawPath(p, _fill);
    }
  }

  void rotate(double degrees) => c.rotate(degrees * math.pi / 180);

  @override
  void paint(Canvas canvas, Size size) {
    c = canvas;
    r(0, 0, size.width, size.height, 0xFCFBFD);
    final scale = math.min(size.width / 393, size.height / 852);
    c.save();
    c.translate(
      (size.width - 393 * scale) / 2,
      (size.height - 852 * scale) / 2,
    );
    c.scale(scale);
    _scene(state.time);
    c.restore();
  }

  void _scene(double t) {
    final turn = _M.turn(t);
    e(196.5, 508, 130, 8, 0xBDBDC4, .08);
    _order
      ..[0] = 0
      ..[1] = 1
      ..[2] = 2;
    for (var idx = 0; idx < 3; idx++) {
      for (var j = 0; j < 2; j++) {
        final a = (_order[j] * 120 - turn) * math.pi / 180;
        final b = (_order[j + 1] * 120 - turn) * math.pi / 180;
        if (math.cos(a) > math.cos(b)) {
          final hold = _order[j];
          _order[j] = _order[j + 1];
          _order[j + 1] = hold;
        }
      }
    }
    for (var idx = 0; idx < 3; idx++) {
      final card = _order[idx];
      final theta = (card * 120 - turn) * math.pi / 180;
      final depth = math.cos(theta);
      final scale = .72 + .28 * (depth + 1) / 2;
      final yaw = .5 + .5 * depth.abs();
      c.save();
      c.translate(196.5 + 143 * math.sin(theta), 335 - 13 * depth);
      c.scale(scale * yaw, scale);
      c.skew(0, -.12 * math.sin(theta));
      rotate(2.5 * math.sin(theta));
      e(4, 152, 80, 9, 0x6C7074, .07);
      final blur = 1.8 * math.max(0, 1 - depth);
      final layered = blur > .01;
      if (layered) {
        _layer.imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
        c.saveLayer(const Rect.fromLTWH(-100, -150, 200, 300), _layer);
      }
      _card(card, depth);
      if (layered) c.restore();
      c.restore();
    }
    text('Your everyday,', 196.5, 585, 31, 0x161719, 'bold', 1);
    text('with more play.', 196.5, 623, 31, 0x161719, 'bold', 1);
    text(
      'Three little ways to make it yours.',
      196.5,
      681,
      14,
      0x939194,
      'regular',
      1,
    );
    line(191, 746, 196.5, 752, 0xB1ADB3, 1.3);
    line(196.5, 752, 202, 746, 0xB1ADB3, 1.3);
  }

  void _card(int card, double depth) {
    r(-85, -135, 172, 272, 0x8A9493, 12, .7);
    grad(
      -84,
      -136,
      168,
      270,
      card == 0 ? 0xD6DEDC : (card == 1 ? 0xF5F5F6 : 0xEEEFF0),
      card == 0 ? 0xB9C7C5 : (card == 1 ? 0xFDFCFD : 0xE3E5E6),
      card == 0 ? 0xCAD3D0 : (card == 1 ? 0xF2F2F2 : 0xD8DCDD),
      12,
    );
    c.save();
    c.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-84, -136, 168, 270),
        const Radius.circular(12),
      ),
    );
    if (card == 0) _bears();
    if (card == 1) _stickers();
    if (card == 2) _words();
    // The same contact chip sits above every printed surface.
    r(-13, -108, 29, 37, 0x8A9192, 5);
    grad(-11.5, -106.5, 26, 34, 0xD0D3CE, 0xAFB6B4, 0xDDE0D8, 4, true);
    line(-3, -106, -3, -97, 0x7D8784, .65);
    line(6, -106, 6, -97, 0x7D8784, .65);
    r(-4, -97, 11, 15, 0xB8BFBB, 2);
    line(-11, -89, -4, -89, 0x7D8784, .65);
    line(7, -89, 14, -89, 0x7D8784, .65);
    line(-3, -82, -3, -73, 0x7D8784, .65);
    line(6, -82, 6, -73, 0x7D8784, .65);
    line(-81, -133, 80, -133, 0xFFFFFF, .9, .65);
    line(-82, -125, -82, 125, 0xFFFFFF, .7, .27 + .2 * math.max(0, depth));
    line(82, -125, 82, 125, 0x4A5552, .8, .2);
    c.restore();
  }

  void _bears() {
    text('h.', -70, -127, 18, 0x172224, 'heavy');
    text('ONE', 12, -129, 24, 0x202B2B, 'heavy');
    c.save();
    c.translate(-68, 104);
    rotate(-90);
    text('MORE GOOD', 0, 0, 21, 0x202B2B, 'heavy');
    c.restore();
    c.save();
    c.translate(72, -86);
    rotate(90);
    text('DAYS', 0, 0, 22, 0x202B2B, 'heavy');
    c.restore();
    for (var j = 0; j < 2; j++) {
      final cx = -10 + 19.0 * j, cy = -36 + 108.0 * j;
      e(cx - 22, cy - 28, 12, 13, 0xEDB532);
      e(cx + 22, cy - 28, 12, 13, 0xEDB532);
      e(cx, cy + 3, 38, 36, 0xC78A29, .25);
      e(cx, cy, 38, 37, 0xF9C840);
      e(cx, cy + 17, 29, 19, 0xDE9E20, .20);
      e(cx - 8, cy - 11, 24, 26, 0xFFE16D, .30);
      e(cx - 22, cy - 28, 6, 8, 0xFFE781, .45);
      e(cx + 22, cy - 28, 6, 8, 0xFFE781, .45);
      radial(cx - 12, cy - 14, 41, 0xFFE783, 0xFBC937, .8);
      e(cx - 11, cy - 2, 2.5, 3, 0x302720);
      e(cx + 10, cy - 2, 2.5, 3, 0x302720);
      e(cx - 19, cy + 8, 5, 3, 0xEF8A53, .8);
      e(cx + 18, cy + 8, 5, 3, 0xEF8A53, .8);
      e(cx, cy + 9, 9, 7, 0xFFF3CA);
      e(cx, cy + 6, 3, 2.1, 0x4D3422);
      line(cx, cy + 9, cx, cy + 12, 0x4D3422, 1.1);
    }
  }

  void _stickers() {
    text('h.', -71, -127, 18, 0x191D21, 'heavy');
    c.save();
    c.translate(33, -95);
    rotate(24);
    r(-24, -12, 65, 27, 0x3CEB69, 2);
    text('PLAY', 7, -5, 10, 0x122A17, 'heavy', 1);
    c.restore();
    path('tulip', 0x4547DF);
    c.save();
    rotate(-17);
    r(-88, -26, 176, 31, 0xFFDE11);
    c.restore();
    path('triangle', 0x8F50D7);
    path('hexagon', 0xFE7724);
    e(41, 67, 26, 26, 0xFFE30D);
    e(34, 63, 1.5, 2, 0x342F1A);
    e(48, 63, 1.5, 2, 0x342F1A);
    path('smile', 0x342F1A, 1.2);
    c.save();
    c.translate(-47, 98);
    rotate(-39);
    r(-38, -14, 76, 30, 0x5153E8, 3);
    text('GOOD STUFF', 0, -6, 9, 0xE3E4FF, 'heavy', 1);
    c.restore();
    c.save();
    c.translate(72, 116);
    rotate(14);
    r(-24, -24, 48, 48, 0x25AB60, 2);
    text('+', 0, -17, 29, 0x0C6A37, 'heavy', 1);
    c.restore();
    e(-4, 96, 18, 18, 0xFBD519);
    path('star', 0xFEF6A1);
  }

  void _words() {
    text('h.', -72, -128, 20, 0xC8CECE, 'heavy');
    text('travel', -73, -82, 37, 0xCBD1D2);
    text('love', -7, -33, 39, 0xCBD1D2);
    text('sports', -73, 16, 36, 0xCBD1D2);
    text('game', -22, 59, 37, 0xCBD1D2);
    text('hike', -72, 100, 34, 0xCBD1D2);
    path('diamond', 0xC9CFD0, 2.2);
    path('plane', 0xC7CDCF, 2);
    path('mountain', 0xBFC8C8, 2.2);
    path('bag', 0xC6CDCF, 2.4);
    line(-63, 67, -63, 73, 0xC6CDCF, 2);
    line(-66, 70, -60, 70, 0xC6CDCF, 2);
  }

  @override
  bool shouldRepaint(_ColourOrbitCardsPainter old) => false;
}
