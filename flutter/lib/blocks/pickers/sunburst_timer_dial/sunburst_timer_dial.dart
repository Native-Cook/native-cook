import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

/// Sizes and times of SunburstTimerDial.swift.
abstract final class SunburstMetrics {
  static const size = 320.0, rays = 28, units = 60.0;
  static const inner = 83.0, outer = 140.0, marker = 151.0, hub = 24.0;
  static const flick = 4.0, lean = 3.0, textY = 54.0, dead = 12.0;
  static const lightTime = .08, reachTime = .3, followTime = .1;
  static const loop = 8.0, resumeAfter = 2.0, returnTime = .6;

  /// (start, to, seconds, ease out (else ease in-out)).
  static const script = <(double, double, double, bool)>[
    (.8, 15, 1.0, true),
    (2.5, 40, 1.2, false),
    (4.4, 25, .7, false),
    (5.7, 0, 1.0, false),
  ];
}

typedef _K = SunburstMetrics;

enum SunburstKind { jump, tween, spring, pulse }

/// SunburstTimerDialTrack: a number heading for a target, sampled at a time on the block's clock.
class SunburstTrack {
  SunburstTrack(double value) : from = value, to = value;
  double from,
      to,
      speed = 0,
      start = -1e9,
      duration = 0,
      stiffness = 0,
      ratio = 1;
  Curve curve = Curves.linear;
  SunburstKind kind = SunburstKind.jump;

  static const easeOut = Cubic(.23, 1, .32, 1),
      easeInOut = Cubic(.42, 0, .58, 1);

  void reset(double value) {
    from = to = value;
    speed = 0;
    start = -1e9;
    kind = SunburstKind.jump;
  }

  double value(double at) {
    final t = at - start;
    if (t <= 0) return from;
    switch (kind) {
      case SunburstKind.jump:
        return to;
      case SunburstKind.tween:
        return t >= duration
            ? to
            : from + (to - from) * ease(curve, t / duration);
      case SunburstKind.spring:
        return t > 3
            ? to
            : spring(
                from,
                to,
                t,
                velocity: speed,
                stiffness: stiffness,
                damping: ratio,
              );
      case SunburstKind.pulse:
        return to * (t < .03 ? t / .03 : math.max(0, 1 - (t - .03) / .12));
    }
  }

  bool moving(double at) {
    final t = at - start;
    return switch (kind) {
      SunburstKind.jump => false,
      SunburstKind.tween => t < duration,
      SunburstKind.spring => t <= 3,
      SunburstKind.pulse => t < .15,
    };
  }

  void retarget(
    double target,
    SunburstKind kind,
    double at, {
    double duration = 0,
    Curve? curve,
    double k = 0,
    double c = 0,
  }) {
    final v = value(at);
    final t = at - start;
    speed = this.kind == SunburstKind.spring && t > 0 && t <= 3
        ? (value(at + 1e-4) - value(at - 1e-4)) / 2e-4
        : 0;
    from = kind == SunburstKind.pulse ? 0 : v;
    to = target;
    start = at;
    this.kind = kind;
    this.duration = duration;
    this.curve = curve ?? Curves.linear;
    stiffness = k;
    ratio = k > 0 ? c / (2 * math.sqrt(k)) : 1;
  }
}

/// A timer dial drawn as a burst of 28 rays around a dark hub. The face counts 60 units: rays light
/// clockwise from 12 o'clock as the value grows, the two-digit value sits above the hub and a caption
/// below it. Dragging round the dial sets the value to the angle under the finger, without wrapping
/// past the top; each ray flicks outward as it lights, and the hub's dot leans towards the newest ray.
class SunburstTimerDial extends StatefulWidget {
  const SunburstTimerDial({
    super.key,
    this.initial = 0,
    this.label = 'Timer',
    this.autoPlay = false,
    this.onChange,
    this.previewTime,
  });

  static const loop = SunburstMetrics.loop;
  final int initial;
  final String label;
  final bool autoPlay;
  final ValueChanged<int>? onChange;
  final double? previewTime;

  @override
  State<SunburstTimerDial> createState() => SunburstTimerDialState();
}

class SunburstTimerDialState extends State<SunburstTimerDial>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  final value = SunburstTrack(0), press = SunburstTrack(0);
  final lit = [for (var i = 0; i < _K.rays; i++) SunburstTrack(0)];
  final flick = [for (var i = 0; i < _K.rays; i++) SunburstTrack(0)];
  int count = 1;
  double? angle;
  double dragged = 0, shown = 0;

  /// The dial turns under a finger, not under the script: only then it ticks.
  bool byHand = false;

  /// Where the script's loop started (null: not playing), and the last touch (null: none yet).
  double? loopStart;
  double? lastTouch;
  bool returning = false;
  int? _pointer;

  double get _start => widget.initial.toDouble().clamp(0, _K.units - 1);
  bool get auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (loopStart != null ||
          angle != null ||
          (auto && lastTouch != null) ||
          value.moving(now) ||
          press.moving(now) ||
          _raysMoving());

  bool _raysMoving() {
    for (var i = 0; i < _K.rays; i++) {
      if (lit[i].moving(now) || flick[i].moving(now)) return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    value.reset(_start);
    press.reset(0);
    count = _lit(_start);
    for (var i = 0; i < _K.rays; i++) {
      lit[i].reset(i < count ? 1 : 0);
      flick[i].reset(0);
    }
    angle = null;
    shown = _start;
    final t = widget.previewTime;
    if (t != null) {
      // A fresh dial run through the film frame by frame up to t (the rays' changes depend on the path).
      final frames = ((t % _K.loop) * 60).round();
      loopStart = 0;
      for (var i = 0; i <= frames; i++) {
        _frame(i / 60);
      }
      loopStart = null;
    } else {
      loopStart = auto ? now : null;
    }
  }

  @override
  void didUpdateWidget(SunburstTimerDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime ||
        oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.initial != widget.initial) {
      lastTouch = null;
      _reset();
      wake();
    }
    frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    lastTouch = null;
    _reset();
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  /// The script's sweeps of the current loop, replayed into the value and the press from rest.
  void _replay(double at) {
    final start = loopStart!;
    final base = start + ((at - start) / _K.loop).floorToDouble() * _K.loop;
    value.reset(_start);
    press.reset(0);
    for (final (t, to, time, out) in _K.script) {
      if (base + t > at) break;
      press.retarget(1, SunburstKind.spring, base + t, k: 320, c: 22);
      value.retarget(
        (_start + to).clamp(0, _K.units - 1),
        SunburstKind.tween,
        base + t,
        duration: time,
        curve: out ? SunburstTrack.easeOut : SunburstTrack.easeInOut,
      );
      if (base + t + time <= at)
        press.retarget(0, SunburstKind.spring, base + t + time, k: 320, c: 22);
    }
  }

  void _frame(double at) {
    if (loopStart != null) _replay(at);
    shown = value.value(at);
    _notice(shown, at);
  }

  @override
  void onTick(double now, double dt) {
    final touched = lastTouch;
    if (auto && touched != null && angle == null && loopStart == null) {
      if (!returning && now >= touched + _K.resumeAfter) {
        returning = true;
        byHand = false;
        _settle(_start, now, time: _K.returnTime);
      } else if (returning && now >= touched + _K.resumeAfter + _K.returnTime) {
        returning = false;
        lastTouch = null;
        loopStart = touched + _K.resumeAfter + _K.returnTime;
      }
    }
    _frame(now);
    frame.value++;
  }

  /// How many rays are lit at [v]: the one at 12 o'clock, and one more every 60/28 units.
  static int _lit(double v) =>
      ((v.roundToDouble() * _K.rays / _K.units + .0001).floor() + 1).clamp(
        1,
        _K.rays,
      );

  void _notice(double v, double at) {
    final c = _lit(v);
    if (c == count) return;
    final kind = reducedMotion ? SunburstKind.jump : SunburstKind.tween;
    if (c > count) {
      for (var i = count; i < c; i++) {
        lit[i].retarget(1, kind, at, duration: _K.lightTime);
        if (!reducedMotion) flick[i].retarget(1, SunburstKind.pulse, at);
      }
    } else {
      for (var i = c; i < count; i++) {
        lit[i].retarget(0, kind, at, duration: _K.lightTime);
      }
    }
    count = c;
    if (byHand) HapticFeedback.selectionClick();
  }

  void _settle(double target, double at, {double? time, bool out = false}) {
    final to = target.clamp(0.0, _K.units - 1);
    if (reducedMotion) {
      value.retarget(to, SunburstKind.jump, at);
    } else if (time != null) {
      value.retarget(
        to,
        SunburstKind.tween,
        at,
        duration: time,
        curve: out ? SunburstTrack.easeOut : SunburstTrack.easeInOut,
      );
    } else {
      value.retarget(to, SunburstKind.spring, at, k: 400, c: 26);
    }
    widget.onChange?.call(to.round());
  }

  void _hold(bool down) => press.retarget(
    down ? 1 : 0,
    reducedMotion ? SunburstKind.jump : SunburstKind.spring,
    now,
    k: 320,
    c: 22,
  );

  void _touch() {
    byHand = true;
    loopStart = null;
    returning = false;
    lastTouch = now;
  }

  void _down(PointerDownEvent e) {
    final d = e.localPosition - const Offset(_K.size / 2, _K.size / 2);
    if (_pointer != null ||
        widget.previewTime != null ||
        d.distance > _K.size / 2)
      return;
    _pointer = e.pointer;
    _drag(e.localPosition);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _pointer) _drag(e.localPosition);
  }

  void _drag(Offset p) {
    final x = p.dx - _K.size / 2, y = p.dy - _K.size / 2;
    final r = math.sqrt(x * x + y * y);
    // Right over the centre the angle means nothing.
    if (r <= _K.dead && angle != null) return;
    var turn = math.atan2(x, -y);
    if (turn < 0) turn += 2 * math.pi;
    final before = angle;
    if (before != null) {
      var step = turn - before;
      if (step > math.pi) {
        step -= 2 * math.pi;
      } else if (step < -math.pi) {
        step += 2 * math.pi;
      }
      dragged = (dragged + step / (2 * math.pi) * _K.units).clamp(
        0,
        _K.units - 1,
      );
      value.retarget(
        dragged,
        reducedMotion ? SunburstKind.jump : SunburstKind.tween,
        now,
        duration: _K.followTime,
        curve: SunburstTrack.easeOut,
      );
    } else {
      final current = value.value(now);
      _touch();
      _hold(true);
      dragged = r > _K.dead
          ? math.min(turn / (2 * math.pi) * _K.units, _K.units - 1)
          : current;
      value.retarget(
        dragged,
        reducedMotion ? SunburstKind.jump : SunburstKind.tween,
        now,
        duration: _K.reachTime,
        curve: SunburstTrack.easeOut,
      );
    }
    angle = turn;
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (angle == null) return;
    angle = null;
    _hold(false);
    _settle(dragged.roundToDouble(), now);
    _touch();
    wake();
  }

  void _step(int by) {
    final next = (value.value(now) + by).roundToDouble();
    _touch();
    _settle(next, now);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final current = shown.round().clamp(0, _K.units - 1);
    return Center(
      child: Semantics(
        container: true,
        label: widget.label,
        value: '$current',
        increasedValue: '${math.min(current + 1, 59)}',
        decreasedValue: '${math.max(current - 1, 0)}',
        onIncrease: () => _step(1),
        onDecrease: () => _step(-1),
        child: Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: CustomPaint(
            size: const Size.square(_K.size),
            painter: _DialPainter(this),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.state) : super(repaint: state.frame);
  final SunburstTimerDialState state;

  static final _ray = Paint();
  static final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final now = state.widget.previewTime ?? state.now;
    final at = state.widget.previewTime == null ? now : (now % _K.loop);
    final c = size.center(Offset.zero);
    final p = state.press.value(at);
    for (var i = 0; i < _K.rays; i++) {
      final lit = state.lit[i].value(at);
      final turn = 2 * math.pi * i / _K.rays;
      final outer = _K.outer + _K.flick * state.flick[i].value(at);
      final s = math.sin(turn), co = math.cos(turn);
      final g = (0xA3 + (0x11 - 0xA3) * lit).round(),
          b = (0xA0 + (0x11 - 0xA0) * lit).round();
      _ray
        ..color = Color.fromARGB(255, g, g, b)
        ..strokeWidth = 1 + lit;
      canvas.drawLine(
        Offset(c.dx + s * _K.inner, c.dy - co * _K.inner),
        Offset(c.dx + s * outer, c.dy - co * outer),
        _ray,
      );
    }
    _fill.color = const Color(0xFF111111);
    for (var i = 0; i < 8; i++) {
      final turn = 2 * math.pi * i / 8;
      canvas.drawCircle(
        Offset(
          c.dx + math.sin(turn) * _K.marker,
          c.dy - math.cos(turn) * _K.marker,
        ),
        1.5,
        _fill,
      );
    }
    // The hub dips under the finger, and its dot leans towards the newest ray.
    canvas.drawCircle(
      c,
      _K.hub * (1 - .05 * p),
      _fill..color = const Color(0xFF333333),
    );
    final v = state.shown;
    final turn = 2 * math.pi * v / _K.units;
    final lean = _K.lean * p;
    canvas.drawCircle(
      Offset(c.dx + math.sin(turn) * lean, c.dy - math.cos(turn) * lean),
      1.5,
      _fill..color = const Color(0xFFFFFFFF),
    );
    final n = v.round().clamp(0, _K.units - 1).toInt();
    final digits = textPainter(
      n < 10 ? '0$n' : '$n',
      typeStyle(
        22,
        const Color(0xFF111111),
        weight: FontWeight.w600,
        tabular: true,
      ),
    );
    digits.paint(
      canvas,
      Offset(c.dx - digits.width / 2, c.dy - _K.textY - digits.height / 2),
    );
    final caption = textPainter(
      state.widget.label,
      typeStyle(14, const Color(0xFF111111)),
    );
    caption.paint(
      canvas,
      Offset(
        c.dx - caption.width / 2,
        c.dy + _K.textY - 4 - caption.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) => true;
}
