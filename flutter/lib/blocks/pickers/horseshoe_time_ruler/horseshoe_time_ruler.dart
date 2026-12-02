import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

double _smooth(double v) {
  final u = v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
  return u * u * u * (10 + u * (-15 + 6 * u));
}

double _seg(double t, double a, double b) => _smooth((t - a) / (b - a));

/// A day planner whose time ruler is bent into a horseshoe: a ribbed groove runs down the left, round the
/// bottom and up the right, and the day's ticks and entries ("08:00 Morning pages" … "19:00 Plan tomorrow",
/// 13:30 marked in red) travel along it. A blue dial with a hand and a dotted stem sits in the bend
/// ("IN 18 HOURS"), a date bar sits on top and "Days · Follow the day" along the bottom.
///
/// [autoPlay] runs an 8 s loop: the day slides 410 pt round the bend, holds, and slides back. Touch: drag
/// vertically to travel through the day (90 pt per second of the loop), let go to coast, tap to jump to the
/// afternoon; 2 s later it eases back to the start and the loop restarts. Reduce Motion: a still afternoon.
class HorseshoeTimeRuler extends StatefulWidget {
  const HorseshoeTimeRuler({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = 8;

  @override
  State<HorseshoeTimeRuler> createState() => HorseshoeTimeRulerState();
}

class HorseshoeTimeRulerState extends State<HorseshoeTimeRuler>
    with SingleTickerProviderStateMixin, EngineClock {
  static const double _loop = HorseshoeTimeRuler.loop;
  final _repaint = ValueNotifier(0);
  late final _painter = _HorseshoePainter(this, _repaint);

  double _start = 0;
  double? _lastTouch;
  double phase = 0, _velocity = 0;
  double? _gestureStart;
  int? _pointer;
  Offset _down = Offset.zero;
  double _scale = 1;

  /// The loop time on screen.
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return math.max(0.0, preview) % _loop;
    if (reducedMotion) return 3.8;
    final touched = _lastTouch;
    if (touched != null) {
      final age = math.max(0.0, now - touched);
      if (_gestureStart != null) return phase;
      if (age < 2)
        return (phase + _velocity * age * math.exp(-8 * age)).clamp(
          0.0,
          _loop - .001,
        );
      if (age < 2.4) return phase * (1 - _smooth((age - 2) / .4));
      return widget.autoPlay ? (age - 2.4) % _loop : 0;
    }
    return widget.autoPlay ? math.max(0.0, now - _start) % _loop : 0;
  }

  /// How far the day has slid round the bend.
  double get travel {
    final t = time;
    return 410 * _seg(t, 1, 3.8) * (1 - _seg(t, 4.8, 7));
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay ||
          (_lastTouch != null &&
              (_gestureStart != null || now - _lastTouch! < 2.5)));

  @override
  void onTick(double now, double dt) {
    final touched = _lastTouch;
    if (touched != null && _gestureStart == null && now - touched >= 2.4) {
      _start = touched + 2.4;
      _lastTouch = null;
      phase = 0;
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _start = now;
    _lastTouch = _gestureStart = null;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(HorseshoeTimeRuler oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _touched() {
    _lastTouch = now;
    _repaint.value++;
    wake();
  }

  /// One step through the day (the adjustable semantic action).
  void step(int direction) {
    if (widget.previewTime != null) return;
    phase = (phase + direction).clamp(0.0, _loop - .001);
    _velocity = 0;
    _touched();
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _gestureStart = time;
    phase = _gestureStart!;
    _touched();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final distance = -(e.localPosition.dy - _down.dy) / _scale;
    phase = (_gestureStart! + distance / 90).clamp(0.0, _loop - .001);
    _touched();
  }

  void _onUp(PointerEvent e, double velocityY) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final d = e.localPosition - _down;
    if (d.dx.abs() + d.dy.abs() < 5) phase = 3.8;
    _velocity = (-velocityY / _scale / 90).clamp(-5.0, 5.0);
    _gestureStart = null;
    HapticFeedback.lightImpact();
    _touched();
  }

  // Finger speed from the last few moves.
  double _vy = 0, _lastY = 0, _lastT = 0;

  @override
  Widget build(BuildContext context) {
    final live = widget.previewTime == null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _scale = math.min(size.width / 393, size.height / 852);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            _vy = 0;
            _lastY = e.localPosition.dy;
            _lastT = e.timeStamp.inMicroseconds / 1e6;
            _onDown(e);
          },
          onPointerMove: (e) {
            final t = e.timeStamp.inMicroseconds / 1e6;
            if (t > _lastT)
              _vy =
                  _vy * .3 + .7 * (e.localPosition.dy - _lastY) / (t - _lastT);
            _lastY = e.localPosition.dy;
            _lastT = t;
            _onMove(e);
          },
          onPointerUp: (e) => _onUp(
            e,
            e.timeStamp.inMicroseconds / 1e6 - _lastT > .1 ? 0 : _vy,
          ),
          onPointerCancel: (e) => _onUp(e, 0),
          child: Semantics(
            label: 'Horseshoe Time Ruler',
            hint:
                'Drag vertically to travel through the day. Tap to explore the afternoon.',
            value: 'Interactive motion preview',
            increasedValue: 'Later in the day',
            decreasedValue: 'Earlier in the day',
            onIncrease: live ? () => step(1) : null,
            onDecrease: live ? () => step(-1) : null,
            child: CustomPaint(painter: _painter, size: size),
          ),
        );
      },
    );
  }
}

class _HorseshoePainter extends CustomPainter {
  _HorseshoePainter(this.state, Listenable repaint) : super(repaint: repaint);

  final HorseshoeTimeRulerState state;
  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _groove = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static final _shoe = Path()
    ..moveTo(82, 145)
    ..lineTo(82, 548)
    ..cubicTo(82, 700, 311, 700, 311, 548)
    ..lineTo(311, 145);
  static const _grooves = [
    (0x171619, 111.0),
    (0x050506, 105.0),
    (0x27262A, 100.0),
    (0x09090B, 94.0),
    (0x2F2E32, 88.0),
    (0x08080A, 82.0),
    (0x252428, 74.0),
  ];
  static const _names = [
    'Morning pages',
    'Studio review',
    'A walk outside',
    'Time to make',
    'Lunch with team',
    'Creative hour',
    'Evening reset',
    'Plan tomorrow',
  ];
  static const _times = [
    '08:00',
    '09:30',
    '11:00',
    '12:15',
    '13:30',
    '15:00',
    '17:30',
    '19:00',
  ];

  static final _bar = ui.Gradient.linear(
    const Offset(0, 55),
    const Offset(0, 157),
    [rgb(0x232225), rgb(0x262528), rgb(0x242326)],
    const [0, .5, 1],
  );
  static final _halo = ui.Gradient.radial(const Offset(196.5, 593), 35, [
    rgb(0x208EFF, .13),
    rgb(0x070708, 0),
  ]);

  static const _mono = ['Courier', 'monospace'];
  static final _date = typeStyle(12, rgb(0xD6D4D9));
  static final _time = typeStyle(
    9,
    rgb(0x969199),
    family: 'Menlo',
  ).copyWith(fontFamilyFallback: _mono);
  static final _name = typeStyle(10, rgb(0x8B858F));
  static final _hours = typeStyle(
    9,
    rgb(0x77717D),
    family: 'Menlo',
  ).copyWith(fontFamilyFallback: _mono);
  static final _days = typeStyle(13, rgb(0x368FE6));
  static final _follow = typeStyle(14, rgb(0x368FE6));

  void _rect(
    Canvas c,
    double x,
    double y,
    double w,
    double h,
    int color, [
    double r = 0,
    double a = 1,
  ]) {
    final rect = Rect.fromLTWH(x, y, w, h);
    _fill.color = rgb(color, a);
    if (r == 0) {
      c.drawRect(rect, _fill);
    } else {
      c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), _fill);
    }
  }

  void _ellipse(
    Canvas c,
    double x,
    double y,
    double r,
    int color, [
    double a = 1,
  ]) => c.drawCircle(Offset(x, y), r, _fill..color = rgb(color, a));

  void _stroke(
    Canvas c,
    double x,
    double y,
    double xx,
    double yy,
    int color, [
    double w = 1,
    double a = 1,
  ]) {
    _line
      ..color = rgb(color, a)
      ..strokeWidth = w;
    c.drawLine(Offset(x, y), Offset(xx, yy), _line);
  }

  /// SwiftUI's `context.draw(Text, at:, anchor:)`: align 0 top-leading, 1 top-centre.
  void _text(
    Canvas c,
    String s,
    double x,
    double y,
    TextStyle style, [
    int align = 0,
  ]) {
    final p = textPainter(s, style);
    p.paint(c, Offset(align == 1 ? x - p.width / 2 : x, y));
  }

  /// Moves [c] to the point on the bent ruler [distance] along it, turned along it.
  static void _along(Canvas c, double distance) {
    if (distance > 393 && distance < 753) {
      final theta = math.pi - (distance - 393) / 114.5;
      c.translate(
        196.5 + 114.5 * math.cos(theta),
        548 + 114.5 * math.sin(theta),
      );
      c.rotate(theta - math.pi / 2);
    } else if (distance >= 753) {
      c.translate(311, 548 - (distance - 753));
      c.rotate(-math.pi / 2);
    } else {
      c.translate(82, 155 + distance);
      c.rotate(math.pi / 2);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final travel = state.travel;
    _rect(canvas, 0, 0, size.width, size.height, 0x070708);
    final scale = math.min(size.width / 393, size.height / 852);
    canvas.save();
    canvas.translate(
      (size.width - 393 * scale) / 2,
      (size.height - 852 * scale) / 2,
    );
    canvas.scale(scale, scale);

    // The date bar.
    canvas.save();
    canvas.translate(0, -22);
    canvas.drawRect(const Rect.fromLTWH(0, 55, 393, 102), _fill..shader = _bar);
    _fill.shader = null;
    _rect(canvas, 53, 97, 70, 30, 0x2D2C2F, 5);
    _rect(canvas, 130, 97, 130, 30, 0x2D2C2F, 5);
    _rect(canvas, 267, 97, 72, 30, 0x2D2C2F, 5);
    _text(canvas, 'Friday', 88, 105, _date, 1);
    _text(canvas, '23 Oct 2026', 195, 105, _date, 1);
    _text(canvas, '13:36', 303, 105, _date, 1);
    canvas.restore();

    // The groove and the day travelling along it.
    canvas.save();
    canvas.translate(0, -32);
    canvas.clipRect(const Rect.fromLTWH(20, 155, 353, 575));
    for (final (color, width) in _grooves) {
      _groove
        ..color = rgb(color)
        ..strokeWidth = width;
      canvas.drawPath(_shoe, _groove);
    }
    for (var idx = 0; idx < 64; idx++) {
      var distance = idx * 18 + travel;
      if (distance >= 1150) distance -= 1150;
      canvas.save();
      _along(canvas, distance);
      _stroke(canvas, 0, -36, 0, -32, 0x545158, .7, .55);
      _stroke(canvas, 0, 32, 0, 36, 0x545158, .7, .55);
      canvas.restore();
    }
    for (var idx = 0; idx < 8; idx++) {
      var distance = 45 + idx * 143 + travel;
      if (distance >= 1150) distance -= 1150;
      canvas.save();
      _along(canvas, distance);
      final now = idx == 4;
      _stroke(canvas, 0, -36, 0, 36, now ? 0xEF3B59 : 0x434147, now ? 1.8 : .8);
      _text(canvas, _times[idx], 8, -22, _time);
      _text(canvas, _names[idx], 8, -7, _name);
      canvas.restore();
    }
    canvas.restore();

    // The dial in the bend.
    canvas.save();
    canvas.translate(0, -48);
    _stroke(canvas, 196.5, 616, 196.5, 729, 0x117AFF, 1.5, .9);
    _stroke(canvas, 194.5, 623, 194.5, 690, 0x0A4D91, .7, .7);
    for (var i = 0; i < 8; i++) {
      _ellipse(canvas, 196.5, 626 + 14.0 * i, 1.5, 0x50A7FF, .45);
    }
    canvas.drawCircle(const Offset(196.5, 593), 35, _fill..shader = _halo);
    _fill.shader = null;
    _rect(canvas, 169, 565, 55, 58, 0x070708, 28);
    _ellipse(canvas, 196.5, 593, 25, 0x0B1826);
    _ellipse(canvas, 196.5, 593, 23, 0x1987F9);
    _ellipse(canvas, 196.5, 593, 20, 0x050A0E);
    canvas.save();
    canvas.translate(196.5, 593);
    canvas.rotate((-42 + travel * .085) * math.pi / 180);
    _stroke(canvas, 0, 0, 12, -10, 0x258FFF, 2.2);
    _stroke(canvas, 0, 0, -3, 6, 0x258FFF, 2);
    _ellipse(canvas, 0, 0, 2.2, 0x59B9FF);
    canvas.restore();
    canvas.save();
    canvas.translate(196.5, 553);
    canvas.rotate(-math.pi / 2);
    _text(canvas, 'IN 18 HOURS', 0, -6, _hours);
    canvas.restore();
    canvas.restore();

    // The bottom bar.
    canvas.save();
    canvas.translate(0, -14);
    _ellipse(canvas, 42, 756, 7, 0x157DE0);
    _ellipse(canvas, 42, 756, 5.8, 0x070708);
    _stroke(canvas, 42, 756, 42, 752, 0x268DF7);
    _stroke(canvas, 42, 756, 45, 757, 0x268DF7);
    _text(canvas, 'Days', 42, 780, _days, 1);
    _text(canvas, 'Follow the day', 196.5, 780, _follow, 1);
    _ellipse(canvas, 351, 786, 8, 0x1F7FE5);
    _ellipse(canvas, 351, 786, 6.5, 0x070708);
    _stroke(canvas, 347, 789, 355, 781, 0x368FE6, 1.2);
    _stroke(canvas, 350, 781, 355, 781, 0x368FE6, 1.2);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HorseshoePainter oldDelegate) => false;
}
