import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = MoonOrbitTimeScrubberMetrics;

/// A time scrubber over a little model of the sky. A white pill with the time rides the card's right edge,
/// midnight at the top and 23:59 at the bottom, and everything follows it: the sky turns from navy through
/// violet to periwinkle, the horizon ring and the moon's dotted path turn as one solid model around a small
/// pyramid, the moon climbs that path between moonrise and moonset, and the bar counts its lit share.
///
/// A touch within 120 pt of the right edge takes the pill (it grows 6 % and comes 8 pt off the edge on a
/// spring) and it follows the finger on a stiff spring, with a selection haptic every half hour; release
/// settles on the nearest five minutes. [autoPlay]: a 9 s script from noon (to 22:00, 23:50, 04:00 and
/// back); after a touch it waits 2 s, glides back to noon and starts over. Reduce Motion: the pill jumps,
/// and the script is off.
class MoonOrbitTimeScrubber extends StatefulWidget {
  const MoonOrbitTimeScrubber({
    super.key,
    this.initial = 720,
    this.moonrise = 980,
    this.moonset = 250,
    this.now = 570,
    this.date = 'Mar 10',
    this.phase = 'Waxing Gibbous',
    this.place = 'Reykjavik',
    this.autoPlay = true,
    this.onChange,
    this.previewTime,
  });

  /// Minutes after midnight: where the pill starts, moonrise, moonset and the "Now" chip.
  final int initial, moonrise, moonset, now;
  final String date, phase, place;
  final bool autoPlay;

  /// Called with the time the pill settles on, in minutes after midnight.
  final void Function(int minute)? onChange;

  /// Freezes the script at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _K.loop;

  @override
  State<MoonOrbitTimeScrubber> createState() => _MoonOrbitTimeScrubberState();
}

class _MoonOrbitTimeScrubberState extends State<MoonOrbitTimeScrubber>
    with SingleTickerProviderStateMixin, EngineClock {
  late MoonOrbitTimeScrubberModel model;
  final _repaint = ValueNotifier(0);
  late final _painter = _MoonOrbitTimeScrubberPainter(this, _repaint);

  /// What the painter draws.
  double time = 720, grab = 0;
  String _label = '';

  Rect _card = Rect.zero;
  int? _pointer;

  bool get _auto => widget.autoPlay && !reducedMotion;
  bool get _pinned => widget.previewTime != null;

  @override
  bool get moving =>
      !_pinned &&
      (model.scripted ||
          model.held ||
          model.time.active(now) ||
          model.grab.active(now));

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    model = MoonOrbitTimeScrubberModel(widget.initial.toDouble())
      ..onChange = widget.onChange;
    if (_auto) model.startScript(now);
    _frame();
  }

  @override
  void didUpdateWidget(MoonOrbitTimeScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial) {
      _reset();
    } else {
      model.onChange = widget.onChange;
      _script();
      _frame();
    }
    wake();
  }

  void _script() {
    if (_auto && !model.scripted) model.startScript(now);
    if (!_auto) model.stopScript();
  }

  @override
  void onReducedMotion(bool reduced) {
    _script();
    _frame();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    model.advance(now);
    model.notice(now);
    if (model.tick) HapticFeedback.selectionClick();
    _frame();
  }

  void _frame() {
    final p = widget.previewTime;
    if (p != null) {
      final m = MoonOrbitTimeScrubberModel(widget.initial.toDouble())
        ..startScript(0)
        ..advance(p % _K.loop);
      time = m.time.value(p % _K.loop);
      grab = m.grab.value(p % _K.loop);
    } else {
      time = model.time.value(now);
      grab = model.grab.value(now);
    }
    final label = clock(time);
    if (label != _label && mounted) setState(() => _label = label);
    _repaint.value++;
  }

  static String clock(double time) {
    final minute = time.round().clamp(0, _K.lastMinute.toInt());
    String two(int n) => n < 10 ? '0$n' : '$n';
    return '${two(minute ~/ 60)}:${two(minute % 60)}';
  }

  // MARK: touch

  double _along(Offset p) =>
      (p.dy - _card.top - _K.trackTop) / (_K.trackBottom - _K.trackTop);

  void _down(PointerDownEvent e) {
    if (_pinned || _pointer != null) return;
    final x = e.localPosition.dx;
    if (x <= _card.right - _K.grip || x >= _card.right + _K.margin) return;
    _pointer = e.pointer;
    model.grabAt(now, _along(e.localPosition), reduced: reducedMotion);
    _frame();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    model.grabAt(now, _along(e.localPosition), reduced: reducedMotion);
    _frame();
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    model.release(now, reduced: reducedMotion);
    _frame();
    wake();
  }

  void _adjust(double minutes) {
    if (_pinned) return;
    model.touched(now);
    model.settle(now, model.time.value(now) + minutes, reduced: reducedMotion);
    _frame();
    wake();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final width = math.min(size.width - _K.margin * 2, _K.maxWidth);
      _card = Rect.fromLTWH(
        (size.width - width) / 2,
        (size.height - _K.height) / 2,
        width,
        _K.height,
      );
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: Semantics(
          slider: true,
          label: 'Time',
          value: _label,
          increasedValue: clock(math.min(_K.lastMinute, time + 30)),
          decreasedValue: clock(math.max(0, time - 30)),
          onIncrease: () => _adjust(30),
          onDecrease: () => _adjust(-30),
          child: RepaintBoundary(
            child: CustomPaint(painter: _painter, size: Size.infinite),
          ),
        ),
      );
    },
  );
}

class _MoonOrbitTimeScrubberPainter extends CustomPainter {
  _MoonOrbitTimeScrubberPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final _MoonOrbitTimeScrubberState state;

  static const _pale = Color(0xFF8E93C9);
  static const _navyInk = Color(0xFF14163A);

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _pose = MoonOrbitTimeScrubberPose();
  final _far = Path(), _near = Path(), _outline = Path(), _face = Path();
  final _base = List.filled(6, 0.0);

  static const _down = (Offset.zero, Offset(0, _K.height));
  static final _night = ui.Gradient.linear(_down.$1, _down.$2, const [
    Color(0xFF0C1033),
    Color(0xFF0A0D28),
  ]);
  static final _day = ui.Gradient.linear(_down.$1, _down.$2, const [
    Color(0xFF3F45C4),
    Color(0xFF6A55D6),
  ]);
  static final _dusk = ui.Gradient.linear(_down.$1, _down.$2, const [
    Color(0xFF5A49C9),
    Color(0xFF7C55D2),
  ]);
  static final _glow = ui.Gradient.radial(Offset.zero, 150, const [
    Color(0xFFFFFFFF),
    Color(0x00FFFFFF),
  ]);
  static final _moonFace = ui.Gradient.radial(
    const Offset(-.35 * _K.moon, -.4 * _K.moon),
    1.6 * _K.moon,
    const [Color(0xFFF6F6F8), Color(0xFFC8C9D2), Color(0xFF8B8D9B)],
    const [0, .55, 1],
  );

  static final _pillText = typeStyle(
    14,
    _navyInk,
    weight: FontWeight.w700,
    tabular: true,
  );
  static final _endText = typeStyle(
    9,
    rgb(0xFFFFFF, .6),
    weight: FontWeight.w500,
    tabular: true,
  );
  static final _nowText = typeStyle(
    9.5,
    rgb(0xFFFFFF, .85),
    weight: FontWeight.w600,
  );
  static final _dateText = typeStyle(12, _navyInk, weight: FontWeight.w700);
  static final _phaseText = typeStyle(
    14,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w700,
  );
  static final _shareText = typeStyle(
    14,
    _pale,
    weight: FontWeight.w500,
    tabular: true,
  );
  static final _placeText = typeStyle(11, _pale.withValues(alpha: .85));

  static void _centred(Canvas c, TextPainter p, double x, double y) =>
      p.paint(c, Offset(x - p.width / 2, y - p.height / 2));

  static void _leading(Canvas c, TextPainter p, double x, double y) =>
      p.paint(c, Offset(x, y - p.height / 2));

  static Color _mix(int a, int b, double t) {
    double ch(int s) =>
        (((a >> s) & 255) + ((((b >> s) & 255) - ((a >> s) & 255)) * t)) / 255;
    return Color.from(alpha: 1, red: ch(16), green: ch(8), blue: ch(0));
  }

  static double _track(double minute) =>
      _K.trackTop + (_K.trackBottom - _K.trackTop) * minute / _K.lastMinute;

  @override
  void paint(Canvas canvas, Size size) {
    final s = state, card = s._card;
    final time = s.time, grab = s.grab, hour = time / 60;
    final day = moonOrbitDaylight(hour);
    final w = card.width;
    canvas.save();
    canvas.translate(card.left, card.top);
    final shape = RRect.fromLTRBR(
      0,
      0,
      w,
      _K.height,
      const Radius.circular(_K.radius),
    );
    canvas.save();
    canvas.clipRRect(shape);

    // The sky: night, with day laid over it, and a wash of violet where one turns into the other.
    final sky = Offset.zero & Size(w, _K.height);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _night;
    canvas.drawRect(sky, _fill);
    _fill
      ..color = Color.fromRGBO(0, 0, 0, day)
      ..shader = _day;
    canvas.drawRect(sky, _fill);
    _fill
      ..color = Color.fromRGBO(0, 0, 0, .6 * 4 * day * (1 - day))
      ..shader = _dusk;
    canvas.drawRect(sky, _fill);

    final cx = w / 2 + _K.modelX, cy = _K.modelY;
    canvas.save();
    canvas.translate(cx, cy);
    _fill
      ..color = Color.fromRGBO(0, 0, 0, .05 + .07 * day)
      ..shader = _glow;
    canvas.drawCircle(Offset.zero, 150, _fill);
    _fill.shader = null;
    canvas.restore();

    _model(canvas, cx, cy, hour, time, day);
    _edges(canvas, w);
    _bar(canvas, w, time);

    // The pill, and the nub that ties it to the edge.
    final y = _track(time);
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawRRect(
      RRect.fromLTRBR(w - 3, y - 8, w + 3, y + 8, const Radius.circular(3)),
      _fill,
    );
    canvas.save();
    canvas.translate(w - _K.pillInset - _K.pillW / 2 - _K.pull * grab, y);
    canvas.scale(1 + .06 * grab);
    final pill = RRect.fromLTRBR(
      -_K.pillW / 2,
      -_K.pillH / 2,
      _K.pillW / 2,
      _K.pillH / 2,
      const Radius.circular(_K.pillH / 2),
    );
    _fill
      ..color = rgb(0x000000, .28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawRRect(pill.shift(const Offset(0, 3)), _fill);
    _fill
      ..maskFilter = null
      ..color = const Color(0xFFFFFFFF);
    canvas.drawRRect(pill, _fill);
    _centred(
      canvas,
      textPainter(_MoonOrbitTimeScrubberState.clock(time), _pillText),
      0,
      0,
    );
    canvas.restore();
    canvas.restore();

    _stroke
      ..color = rgb(0xFFFFFF, .07)
      ..strokeWidth = 1;
    canvas.drawRRect(shape.deflate(.5), _stroke);
    canvas.restore();
  }

  void _model(
    Canvas c,
    double cx,
    double cy,
    double hour,
    double time,
    double day,
  ) {
    final v = _pose..at(hour);
    final ink = .22 + .1 * day;
    _stroke
      ..color = rgb(0xFFFFFF, ink)
      ..strokeWidth = 1.2;
    c.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy),
        width: _K.ring * 2,
        height: _K.ring * 2 * v.open,
      ),
      _stroke,
    );

    // The path's far half is drawn before the pyramid and its near half after.
    _far.reset();
    _near.reset();
    for (var i = 0; i < _K.dots; i++) {
      v.onPath(i / (_K.dots - 1));
      final dot = Rect.fromCircle(
        center: Offset(cx + v.x * _K.ring, cy + v.y * _K.ring),
        radius: 1.3,
      );
      (v.depth < 0 ? _far : _near).addOval(dot);
    }
    _fill.color = rgb(0xFFFFFF, ink + .12);
    c.drawPath(_far, _fill);

    _fill
      ..color = rgb(0x000000, .16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    c.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy),
        width: _K.solid * 2.2,
        height: _K.solid * 2.2 * v.open,
      ),
      _fill,
    );
    _fill.maskFilter = null;

    // The pyramid: a rounded outline in a middle tone, with each face that looks at us laid softly over it.
    v.apex();
    final tx = cx + v.x * _K.solid, ty = cy + v.y * _K.solid;
    for (var i = 0; i < 3; i++) {
      v.base(i);
      _base[i * 2] = cx + v.x * _K.solid;
      _base[i * 2 + 1] = cy + v.y * _K.solid;
    }
    _outline
      ..reset()
      ..moveTo(_base[0], _base[1])
      ..lineTo(_base[2], _base[3])
      ..lineTo(_base[4], _base[5])
      ..close();
    for (var side = 0; side < 3; side++) {
      if (v.shade(side) < 0) continue;
      final n = (side + 1) % 3;
      _outline
        ..moveTo(tx, ty)
        ..lineTo(_base[side * 2], _base[side * 2 + 1])
        ..lineTo(_base[n * 2], _base[n * 2 + 1])
        ..close();
    }
    final middle = _mix(0x5E648F, 0x8A90DC, day),
        lightA = _mix(0xB9BEDD, 0xD9DCFF, day);
    final mid = Color.lerp(middle, lightA, .5)!;
    _fill.color = mid;
    c.drawPath(_outline, _fill);
    _stroke
      ..color = mid
      ..strokeWidth = 8;
    c.drawPath(_outline, _stroke);
    _fill.maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    for (var side = 0; side < 3; side++) {
      final lit = v.shade(side);
      if (lit < 0) continue;
      final n = (side + 1) % 3;
      _face
        ..reset()
        ..moveTo(tx, ty)
        ..lineTo(_base[side * 2], _base[side * 2 + 1])
        ..lineTo(_base[n * 2], _base[n * 2 + 1])
        ..close();
      _fill.color = Color.lerp(middle, lightA, lit)!;
      c.drawPath(_face, _fill);
    }
    _fill
      ..maskFilter = null
      ..color = rgb(0xFFFFFF, ink + .3);
    c.drawPath(_near, _fill);

    // The moon rides the path while it is up, and fades where the path meets the ring.
    final w = state.widget;
    final up = ((w.moonset - w.moonrise + 1440) % 1440).toDouble();
    final since = (time - w.moonrise + 1440) % 1440;
    if (up <= 0 || since > up) return;
    final along = since / up;
    v.onPath(along);
    final radius = _K.moon * (1 + .1 * v.depth);
    final opacity = clamp01(along / .06) * clamp01((1 - along) / .06);
    final mx = cx + v.x * _K.ring, my = cy + v.y * _K.ring;
    paintGroup(
      c,
      Rect.fromCircle(center: Offset(mx, my), radius: radius + 24),
      opacity,
      () {
        c.save();
        c.translate(mx, my);
        c.scale(radius / _K.moon);
        final disc = Rect.fromCircle(center: Offset.zero, radius: _K.moon);
        _fill
          ..color = rgb(0xFFFFFF, .3 * (1 - day))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
        c.drawOval(disc, _fill);
        _fill
          ..maskFilter = null
          ..color = const Color(0xFFFFFFFF)
          ..shader = _moonFace;
        c.drawOval(disc, _fill);
        _fill.shader = null;
        c.save();
        c.clipRRect(
          RRect.fromRectAndRadius(disc, const Radius.circular(_K.moon)),
        );
        _fill
          ..color = const Color(0x8070727F)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1);
        for (final sea in _K.seas) {
          c.drawOval(
            Rect.fromCenter(
              center: Offset(sea[0] * _K.moon, sea[1] * _K.moon),
              width: sea[2] * 2 * _K.moon,
              height: sea[3] * 2 * _K.moon,
            ),
            _fill,
          );
        }
        _fill.maskFilter = null;
        c.restore();
        c.restore();
      },
    );
  }

  /// What is fixed along the two edges: the ends of the day, moonset and moonrise, "Now", and the date.
  void _edges(Canvas c, double width) {
    final w = state.widget;
    for (final (text, at, up) in [
      ('00:00', _K.trackTop - 34, true),
      ('23:59', _K.trackBottom + 32, false),
    ]) {
      final box = Rect.fromLTWH(width - 12 - 52, at - 9, 52, 18);
      _stroke
        ..color = rgb(0xFFFFFF, .28)
        ..strokeWidth = 1;
      c.drawRRect(
        RRect.fromRectAndRadius(box.deflate(.5), const Radius.circular(8.5)),
        _stroke,
      );
      _centred(c, textPainter(text, _endText), box.left + 21, at);
      final k = up ? 1.5 : -1.5;
      _stroke
        ..color = rgb(0xFFFFFF, .6)
        ..strokeWidth = 1.1;
      c.drawLine(
        Offset(box.right - 14, at + k),
        Offset(box.right - 11, at - k),
        _stroke,
      );
      c.drawLine(
        Offset(box.right - 11, at - k),
        Offset(box.right - 8, at + k),
        _stroke,
      );
    }

    // A small moon with an arrow: down where it sets, up where it rises.
    for (final (minute, rising) in [(w.moonset, false), (w.moonrise, true)]) {
      final ax = width - 21, ay = _track(minute.toDouble());
      _fill.color = _pale;
      c.drawCircle(Offset(ax, ay), 5, _fill);
      final turn = rising ? -1.0 : 1.0;
      _stroke
        ..color = _pale
        ..strokeWidth = 1.2;
      c.drawLine(
        Offset(ax + 9, ay - 3.5 * turn),
        Offset(ax + 9, ay + 3.5 * turn),
        _stroke,
      );
      c.drawLine(
        Offset(ax + 6.5, ay + turn),
        Offset(ax + 9, ay + 3.5 * turn),
        _stroke,
      );
      c.drawLine(
        Offset(ax + 9, ay + 3.5 * turn),
        Offset(ax + 11.5, ay + turn),
        _stroke,
      );
    }

    final ny = _track(w.now.toDouble());
    final chip = Rect.fromLTWH(width - 14 - 36, ny - 9.5, 36, 19);
    _fill.color = rgb(0xFFFFFF, .16);
    c.drawRRect(
      RRect.fromRectAndRadius(chip, const Radius.circular(9.5)),
      _fill,
    );
    _centred(c, textPainter('Now', _nowText), chip.center.dx, chip.center.dy);

    _fill.color = const Color(0xFFFFFFFF);
    c.drawRRect(
      RRect.fromLTRBR(
        -3,
        _K.dateY - 8,
        3,
        _K.dateY + 8,
        const Radius.circular(3),
      ),
      _fill,
    );
    final tag = Rect.fromLTWH(14, _K.dateY - 13, 60, 26);
    c.drawRRect(RRect.fromRectAndRadius(tag, const Radius.circular(13)), _fill);
    _centred(c, textPainter(w.date, _dateText), tag.center.dx, tag.center.dy);
    for (final (at, filled) in const [
      (120.0, false),
      (300.0, true),
      (470.0, false),
    ]) {
      final stop = Rect.fromLTWH(9.5, at - 2.5, 5, 5);
      if (filled) {
        _fill.color = rgb(0xFFFFFF, .7);
        c.drawOval(stop, _fill);
      } else {
        _stroke
          ..color = rgb(0xFFFFFF, .5)
          ..strokeWidth = 1;
        c.drawOval(stop.deflate(.5), _stroke);
      }
    }
  }

  /// The bar at the bottom: the phase, the lit share of the moon's face, and the place.
  void _bar(Canvas c, double width, double time) {
    final w = state.widget;
    final bar = Rect.fromLTWH(12, _K.barY, width - 24, 56);
    _fill.color = rgb(0x000000, .24);
    c.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(22)), _fill);
    _stroke
      ..color = rgb(0xFFFFFF, .07)
      ..strokeWidth = 1;
    c.drawRRect(
      RRect.fromRectAndRadius(bar.deflate(.5), const Radius.circular(21.5)),
      _stroke,
    );

    // A gibbous disc: lit, with a sliver of shadow on its left.
    final tx = bar.left + 28, ty = bar.center.dy;
    _fill.color = rgb(0xFFFFFF, .1);
    c.drawCircle(Offset(tx, ty), 18, _fill);
    final disc = Rect.fromCircle(center: Offset(tx, ty), radius: 8);
    _fill.color = const Color(0xFFDADDF6);
    c.drawOval(disc, _fill);
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(disc, const Radius.circular(8)));
    _fill.color = rgb(0x14163A, .6);
    c.drawOval(Rect.fromLTWH(tx - 20.5, ty - 8, 16, 16), _fill);
    c.restore();

    final name = textPainter(w.phase, _phaseText);
    _leading(c, name, bar.left + 56, ty - 8);
    final share =
        _K.shareFrom + (_K.shareTo - _K.shareFrom) * time / _K.lastMinute;
    final tenths = (share * 10).round();
    _leading(
      c,
      textPainter('${tenths ~/ 10}.${tenths % 10}%', _shareText),
      bar.left + 56 + name.width + 5,
      ty - 8,
    );
    _leading(c, textPainter(w.place, _placeText), bar.left + 56, ty + 10);

    final button = Rect.fromLTWH(bar.right - 42, ty - 15, 30, 30);
    _fill.color = rgb(0xFFFFFF, .1);
    c.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(10)),
      _fill,
    );
    _stroke
      ..color = rgb(0xFFFFFF, .8)
      ..strokeWidth = 1.2;
    final bx = button.center.dx, by = button.center.dy;
    c.drawRRect(
      RRect.fromLTRBR(
        bx - 6,
        by - 5,
        bx + 6,
        by + 6,
        const Radius.circular(2.5),
      ),
      _stroke,
    );
    c.drawLine(Offset(bx - 6, by - 1.5), Offset(bx + 6, by - 1.5), _stroke);
  }

  @override
  bool shouldRepaint(covariant _MoonOrbitTimeScrubberPainter oldDelegate) =>
      false;
}
