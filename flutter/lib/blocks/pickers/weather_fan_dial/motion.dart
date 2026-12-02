import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart' show Cubic, Curve;

import '../../../shared/paint_kit.dart';

/// Numbers of Swift's `Metrics` (points, degrees and seconds).
abstract final class WeatherFanDialMetrics {
  static const double width = 340, height = 320;

  /// The knob's centre: the wheel turns about it.
  static const double knobX = 170, knobY = 192, knob = 27, bezel = 36;

  /// The fan's radius, the bite round the knob, and the degrees it opens to each side.
  static const double radius = 176, bite = 43, spread = 62;

  /// Degrees one condition takes on the wheel.
  static const double segment = 45;
  static const double iconRadius = 112, iconScale = 1.3, glow = 120;
  static const double leadY = 262, readoutY = 294, readoutShift = 28;

  static const double slop = 8, carry = .18;
  static const double refreshTime = .6, shiver = 2.4;
  static const double backTime = 1, loop = 7, resumeAfter = 2;

  /// The script: one segment on, two more, the knob, and the spin back (seconds into the loop).
  static const double stepAt = 1, flickAt = 2.4, refreshAt = 4.1, backAt = 5.2;

  static const refreshCurve = Cubic(.45, 0, .25, 1);

  /// Ease-in-out that runs 4.5 % past its target at 79 % of the time and comes back.
  static const backCurve = _Overshoot(.5, 0, .2, 1.3);
}

/// `UnitCurve.bezier` whose control points leave 0...1 in y (Flutter's `Cubic` allows it, but its
/// `transform` asserts the end values; the curve itself is the same).
class _Overshoot extends Curve {
  const _Overshoot(this.a, this.b, this.c, this.d);
  final double a, b, c, d;

  double _bez(double p1, double p2, double m) =>
      3 * p1 * (1 - m) * (1 - m) * m + 3 * p2 * (1 - m) * m * m + m * m * m;

  @override
  double transformInternal(double t) {
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 40; i++) {
      final m = (lo + hi) / 2;
      if (_bez(a, c, m) < t) {
        lo = m;
      } else {
        hi = m;
      }
    }
    return _bez(b, d, (lo + hi) / 2);
  }
}

typedef _K = WeatherFanDialMetrics;

enum WeatherFanDialKind { jump, tween, spring, pulse }

/// A number heading for a target on the dial's clock (Swift's `Track`): springs keep the speed they
/// had unless given another.
class WeatherFanDialTrack {
  WeatherFanDialTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9, _a = 0, _b = 0;
  double _stiffness = 1, _damping = 1;
  Curve? _curve;
  WeatherFanDialKind _kind = WeatherFanDialKind.jump;

  double get target => _to;

  void set(double value) {
    _from = _to = value;
    _speed = 0;
    _start = -1e9;
    _kind = WeatherFanDialKind.jump;
  }

  double value(double at) {
    final t = at - _start;
    if (t <= 0) return _from;
    switch (_kind) {
      case WeatherFanDialKind.jump:
        return _to;
      case WeatherFanDialKind.tween:
        return t >= _a
            ? _to
            : _from + (_to - _from) * _curve!.transform(t / _a);
      case WeatherFanDialKind.spring:
        return spring(
          _from,
          _to,
          t,
          velocity: _speed,
          stiffness: _stiffness,
          damping: _damping,
        );
      case WeatherFanDialKind.pulse:
        return _to * (t < _a ? t / _a : math.max(0, 1 - (t - _a) / _b));
    }
  }

  double _velocity(double at) {
    final t = at - _start;
    if (t <= 0) return 0;
    switch (_kind) {
      case WeatherFanDialKind.spring:
        const h = 1e-4;
        return (value(at + h) - value(at - math.min(h, t))) /
            (h + math.min(h, t));
      case WeatherFanDialKind.tween when t < _a:
        return (value(at + .004) - value(at)) / .004;
      default:
        return 0;
    }
  }

  bool moving(double at) {
    final t = at - _start;
    return switch (_kind) {
      WeatherFanDialKind.jump => false,
      WeatherFanDialKind.tween => t < _a,
      WeatherFanDialKind.spring =>
        t <
            springSettleTime(
              stiffness: _stiffness,
              damping: _damping,
              epsilon: 1e-6,
            ),
      WeatherFanDialKind.pulse => t < _a + _b,
    };
  }

  void tween(double target, double at, double duration, Curve curve) =>
      _retarget(
        target,
        WeatherFanDialKind.tween,
        at,
        a: duration,
        curve: curve,
      );

  /// `Spring(mass: 1, stiffness: k, damping: c)`.
  void springTo(
    double target,
    double at, {
    required double stiffness,
    required double damping,
    double? velocity,
  }) {
    final from = value(at), speed = velocity ?? _velocity(at);
    _stiffness = stiffness;
    _damping = damping / (2 * math.sqrt(stiffness));
    _from = from;
    _speed = speed;
    _to = target;
    _start = at;
    _kind = WeatherFanDialKind.spring;
  }

  void jump(double target) => set(target);

  void pulse(double at, double up, double down) =>
      _retarget(1, WeatherFanDialKind.pulse, at, a: up, b: down);

  void _retarget(
    double target,
    WeatherFanDialKind kind,
    double at, {
    double a = 0,
    double b = 0,
    Curve? curve,
  }) {
    final now = value(at);
    _speed = _velocity(at);
    _from = kind == WeatherFanDialKind.pulse ? 0 : now;
    _to = target;
    _start = at;
    _kind = kind;
    _a = a;
    _b = b;
    _curve = curve;
  }
}

/// One piece of an icon's outline, in a box of ±24 points: move, line, arc (centre, radius, start
/// degrees, sweep degrees clockwise from 3 o'clock) or close.
class WeatherFanDialStroke {
  const WeatherFanDialStroke.move(this.x, this.y)
    : kind = 0,
      r = 0,
      start = 0,
      sweep = 0;
  const WeatherFanDialStroke.line(this.x, this.y)
    : kind = 1,
      r = 0,
      start = 0,
      sweep = 0;
  const WeatherFanDialStroke.arc(this.x, this.y, this.r, this.start, this.sweep)
    : kind = 2;
  const WeatherFanDialStroke.close()
    : kind = 3,
      x = 0,
      y = 0,
      r = 0,
      start = 0,
      sweep = 0;

  final int kind;
  final double x, y, r, start, sweep;
}

typedef _S = WeatherFanDialStroke;

class WeatherFanDialCondition {
  const WeatherFanDialCondition(this.name, this.temperature, this.icon);

  final String name;

  /// Degrees shown next to the name.
  final int temperature;
  final List<WeatherFanDialStroke> icon;

  String get readout => '$name & $temperature°';

  static final samples = [
    const WeatherFanDialCondition('Clear', 24, moon),
    WeatherFanDialCondition('Cloudy', 21, [
      ...cloud(-3, 3),
      const _S.move(-.4, -10.2),
      const _S.arc(8, -7, 9, 201, 205),
    ]),
    WeatherFanDialCondition('Drizzle', 18, [
      ...cloud(0, -5),
      ...drops(const [(-8, 12), (0, 16), (8, 12)], .4, .8),
    ]),
    WeatherFanDialCondition('Rain', 17, [
      ...cloud(0, -6),
      ...drops(const [(-7, 10), (1, 10), (9, 10)], -3, 8),
    ]),
    WeatherFanDialCondition('Storm', 16, [
      ...cloud(0, -7),
      const _S.move(3, 7),
      const _S.line(-3, 14),
      const _S.line(3, 14),
      const _S.line(-2, 22),
    ]),
    WeatherFanDialCondition('Snow', -1, [
      ...cloud(0, -6),
      const _S.move(-6.4, 13),
      const _S.arc(-8, 13, 1.6, 0, 359.9),
      const _S.move(1.6, 17),
      const _S.arc(0, 17, 1.6, 0, 359.9),
      const _S.move(9.6, 13),
      const _S.arc(8, 13, 1.6, 0, 359.9),
    ]),
    WeatherFanDialCondition('Fog', 9, [
      ...cloud(0, -8),
      const _S.move(-13, 11),
      const _S.line(13, 11),
      const _S.move(-7, 18),
      const _S.line(7, 18),
    ]),
    const WeatherFanDialCondition('Windy', 19, [
      _S.move(-16, -5),
      _S.line(3, -5),
      _S.arc(3, -10, 5, 90, -250),
      _S.move(-16, 3),
      _S.line(11, 3),
      _S.arc(11, -2, 5, 90, -250),
      _S.move(-16, 11),
      _S.line(1, 11),
      _S.arc(1, 16, 5, -90, 250),
    ]),
  ];

  /// A crescent open to the upper right.
  static const moon = [
    _S.move(14.85, 2.07),
    _S.arc(0, 0, 15, 7.9, 254.1),
    _S.arc(7, -7, 12, 220.9, -171.8),
    _S.close(),
  ];

  /// The knob's arrow: three quarters of a circle, clockwise, with a head at its end.
  static const refresh = [
    _S.move(9.77, -3.56),
    _S.arc(0, 0, 10.4, -20, 275),
    _S.move(-6.9, -5.8),
    _S.line(-2.7, -10.05),
    _S.line(-8.5, -11.6),
  ];

  /// A cloud about 38 points wide whose middle is at (x, y).
  static List<WeatherFanDialStroke> cloud(double x, double y) => [
    _S.move(x - 12, y + 9),
    _S.line(x + 12, y + 9),
    _S.arc(x + 12, y + 2, 7, 90, -180),
    _S.arc(x + 1.8, y - 3.5, 10.31, -8.4, -168.5),
    _S.arc(x - 12, y + 2, 7, -60, -210),
    const _S.close(),
  ];

  /// Short strokes under a cloud, each from a point down by (dx, dy).
  static List<WeatherFanDialStroke> drops(
    List<(double, double)> from,
    double dx,
    double dy,
  ) => [
    for (final p in from) ...[
      _S.move(p.$1, p.$2),
      _S.line(p.$1 + dx, p.$2 + dy),
    ],
  ];

  static Path path(List<WeatherFanDialStroke> strokes) {
    final path = Path();
    for (final s in strokes) {
      switch (s.kind) {
        case 0:
          path.moveTo(s.x, s.y);
        case 1:
          path.lineTo(s.x, s.y);
        case 2:
          path.arcTo(
            Rect.fromCircle(center: Offset(s.x, s.y), radius: s.r),
            s.start * math.pi / 180,
            s.sweep * math.pi / 180,
            false,
          );
        default:
          path.close();
      }
    }
    return path;
  }
}

/// The dial on its own clock: the wheel's turn (in segments, counting past the last condition), the
/// knob's arrow and dip, the pointer's flicker, and the 7 s script fired at its exact times. Frozen
/// frames replay a fresh dial at 60 Hz, as the live one is stepped.
class WeatherFanDialModel {
  WeatherFanDialModel({
    required this.count,
    int initial = 0,
    this.autoPlay = true,
    this.reduced = false,
  }) : home = initial.clamp(0, math.max(1, count) - 1) {
    reset();
  }

  final int count, home;
  bool autoPlay, reduced;
  bool get auto => autoPlay && !reduced && count > 3;

  double clock = 0;
  final turn = WeatherFanDialTrack(0);
  final arrow = WeatherFanDialTrack(0);
  final knobPress = WeatherFanDialTrack(0);
  final flicker = WeatherFanDialTrack(0);
  int target = 0, caught = 0;

  bool dragging = false, byHand = false;
  double grabTurn = 0, lastAngle = 0, swept = 0;

  /// Drained by the widget: selection haptics, settled indices, knob taps.
  int ticks = 0, refreshes = 0;
  final changes = <int>[];

  double? begin;
  int _beat = 0;
  double? _resumeAt, _restartAt;

  int wrap(int i) => ((i % count) + count) % count;

  /// How many segments [index] is clockwise of the pointer, by the shorter way round.
  double away(int index, double t) {
    final n = count.toDouble();
    var d = (index - t).remainder(n);
    if (d > n / 2) d -= n;
    if (d < -n / 2) d += n;
    return d;
  }

  void reset() {
    turn.set(home.toDouble());
    target = home;
    caught = home;
  }

  void touch() {
    byHand = true;
    begin = null;
    _restartAt = null;
    _resumeAt = auto ? clock + _K.resumeAfter : null;
  }

  void _notice() {
    final nearest = turn.value(clock).round();
    if (nearest == caught) return;
    caught = nearest;
    if (byHand) ticks++;
    if (!reduced) flicker.pulse(clock, .05, .25);
  }

  /// Turns the wheel [by] segments from where it is heading: one on the catch spring, more on a
  /// softer one.
  void step(int by) {
    if (by == 0) return;
    final soft = by.abs() != 1;
    _spring(target + by, soft: soft);
  }

  void _spring(int to, {bool soft = false, double? velocity}) {
    if (reduced) {
      turn.jump(to.toDouble());
    } else {
      turn.springTo(
        to.toDouble(),
        clock,
        stiffness: soft ? 110 : 240,
        damping: soft ? 14 : 18,
        velocity: velocity,
      );
    }
    _settle(to);
  }

  void _settle(int to) {
    if (to == target) return;
    target = to;
    changes.add(wrap(to));
  }

  void _back(int to) {
    if (reduced) {
      turn.jump(to.toDouble());
    } else {
      turn.tween(to.toDouble(), clock, _K.backTime, _K.backCurve);
    }
    _settle(to);
  }

  /// The knob: its arrow goes once round and the wheel shakes in its catch.
  void refresh() {
    if (!reduced) {
      knobPress.pulse(clock, .08, .2);
      arrow
        ..set(0)
        ..tween(360, clock, _K.refreshTime, _K.refreshCurve);
      turn.springTo(
        target.toDouble(),
        clock,
        stiffness: 240,
        damping: 18,
        velocity: _K.shiver,
      );
    }
    refreshes++;
  }

  // MARK: finger

  static double degreesOf(Offset p) =>
      math.atan2(p.dx - _K.knobX, _K.knobY - p.dy) * 180 / math.pi;

  static bool inFan(Offset p) {
    final reach = (p - const Offset(_K.knobX, _K.knobY)).distance;
    return reach > _K.bite &&
        reach < _K.radius + 12 &&
        degreesOf(p).abs() < _K.spread + 4;
  }

  void drag(Offset start, Offset at) {
    final angle = degreesOf(at);
    if (!dragging) {
      dragging = true;
      grabTurn = turn.value(clock);
      lastAngle = degreesOf(start);
      swept = 0;
      touch();
    }
    var delta = angle - lastAngle;
    if (delta > 180) delta -= 360;
    if (delta < -180) delta += 360;
    lastAngle = angle;
    if ((at - start).distance < _K.slop || !inFan(start)) return;
    swept += delta;
    turn.set(grabTurn - swept / _K.segment);
    _notice();
  }

  void end(Offset start, Offset at, Offset velocity) {
    dragging = false;
    touch();
    if ((at - start).distance < _K.slop) {
      tap(at);
      return;
    }
    if (!inFan(start)) return;
    final t = turn.value(clock);
    if (reduced) {
      turn.jump(t.roundToDouble());
      _settle(t.round());
      _notice();
      return;
    }
    final x = at.dx - _K.knobX, y = at.dy - _K.knobY;
    final reach = math.max(x * x + y * y, 50.0 * 50);
    final speed =
        -(x * velocity.dy - y * velocity.dx) /
        reach *
        180 /
        math.pi /
        _K.segment;
    _spring((t + speed * _K.carry).round(), velocity: speed);
  }

  void tap(Offset at) {
    final reach = (at - const Offset(_K.knobX, _K.knobY)).distance;
    if (reach <= _K.bezel + 4) {
      refresh();
    } else if (inFan(at)) {
      final d = (degreesOf(at) / _K.segment + turn.value(clock)).round();
      final by = d - target;
      if (by != 0) step(by);
    }
    _notice();
  }

  void adjust(int by) {
    touch();
    step(by);
    _notice();
  }

  // MARK: the script

  void startLoop(double at) {
    begin = at;
    _beat = 0;
  }

  static const _beats = [_K.stepAt, _K.flickAt, _K.refreshAt, _K.backAt];

  void _fire(int i) {
    switch (i) {
      case 0:
        step(1);
      case 1:
        step(2);
      case 2:
        refresh();
      default:
        _back(home);
    }
  }

  /// Runs the script's beats and the return after a touch due by [to], each at its own time.
  void _events(double to) {
    while (true) {
      final b = begin;
      if (b != null && auto) {
        if (_beat < _beats.length && b + _beats[_beat] <= to) {
          clock = b + _beats[_beat];
          _fire(_beat++);
          continue;
        }
        if (_beat >= _beats.length && b + _K.loop <= to) {
          clock = b + _K.loop;
          if (!dragging) {
            reset();
            arrow.set(0);
          }
          startLoop(clock);
          continue;
        }
      }
      final resume = _resumeAt;
      if (resume != null && resume <= to) {
        _resumeAt = null;
        clock = resume;
        if (!dragging && auto) {
          byHand = false;
          final around = ((turn.value(clock) - home) / count).round();
          _back(home + around * count);
          _restartAt = resume + _K.backTime + .2;
        }
        continue;
      }
      final restart = _restartAt;
      if (restart != null && restart <= to) {
        _restartAt = null;
        clock = restart;
        if (auto) {
          reset();
          startLoop(restart);
        }
        continue;
      }
      break;
    }
  }

  /// Advances by [dt] in steps of at most 1/60 s, noticing each segment that comes under the pointer.
  void advance(double dt) {
    final end = clock + dt;
    while (clock < end - 1e-9) {
      final next = math.min(end, clock + 1 / 60);
      _events(next);
      clock = next;
      _notice();
    }
  }

  bool get moving =>
      (auto && (begin != null || _resumeAt != null || _restartAt != null)) ||
      dragging ||
      turn.moving(clock) ||
      arrow.moving(clock) ||
      knobPress.moving(clock) ||
      flicker.moving(clock);

  /// A fresh dial frozen [t] seconds into its loop, stepped at 60 Hz like the live one.
  static WeatherFanDialModel filmAt(
    double t, {
    int count = 8,
    int initial = 0,
  }) {
    final m = WeatherFanDialModel(count: count, initial: initial)..startLoop(0);
    final frames = ((t % _K.loop) * 60).floor();
    for (var i = 0; i < frames; i++) {
      final next = (i + 1) / 60;
      m
        .._events(next)
        ..clock = next
        .._notice();
    }
    final last = t % _K.loop;
    m
      .._events(last)
      ..clock = last
      .._notice()
      ..changes.clear()
      ..ticks = 0
      ..refreshes = 0;
    return m;
  }
}

/// An icon's colour: dull grey 0x3a3c44 in the dark, cream 0xf4efdc under the pointer.
Color weatherFanDialInk(double lit) => Color.fromARGB(
  255,
  (58 + (244 - 58) * lit).round(),
  (60 + (239 - 60) * lit).round(),
  (68 + (220 - 68) * lit).round(),
);
