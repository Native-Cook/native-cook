// Split Amount Pad — the loop, the springs and the amount's rules, as named numbers and pure
// functions (SplitAmountPadMotion.swift). The script is the whole 9 s loop: the ghost finger presses
// the same keys a finger would, at these times.

import 'dart:math' as math;

enum SapAct { key, friend, clear }

/// One script row: time (s), kind, argument, the time the ghost finger lifts.
class SapRow {
  const SapRow(this.at, this.act, this.arg, this.lift);
  final double at;
  final SapAct act;
  final int arg;
  final double lift;
}

/// Stiffness and damping, mass 1.
class SapSpring {
  const SapSpring(this.stiffness, this.damping);
  final double stiffness, damping;
}

abstract final class SplitAmountPadMotion {
  static const double loop = 9;

  /// Key codes: 0…9 the digits, then these.
  static const keyDot = 10, keyBack = 11, keyClear = 12;

  /// Most a bill may be, in cents.
  static const limitCents = 250000;
  static const maxIntDigits = 4, maxDecimals = 2, friends = 4;

  static const script = <SapRow>[
    SapRow(.7, SapAct.key, 1, .7),
    SapRow(1.02, SapAct.key, 2, 1.02),
    SapRow(1.34, SapAct.key, 8, 1.34),
    SapRow(1.72, SapAct.key, keyDot, 1.72),
    SapRow(2.04, SapAct.key, 4, 2.04),
    SapRow(2.36, SapAct.key, 0, 2.36),
    SapRow(4.1, SapAct.friend, 2, 4.1),
    SapRow(5.9, SapAct.key, keyBack, 6.32),
    // fired by the long press the row before it began: no finger move of its own
    SapRow(6.32, SapAct.clear, 0, 6.32),
    SapRow(6.95, SapAct.friend, 2, 6.95),
  ];

  /// A touch hands the pad back this long after it ends; then the amount clears and the loop restarts.
  static const double idle = 2, returnTime = .7;

  /// A held backspace clears the amount after this long.
  static const double hold = .42;

  /// A digit dropping in, the amount re-centring, a share's digit rolling, an avatar toggling.
  static const drop = SapSpring(260, 17);
  static const slide = SapSpring(340, 30);
  static const roll = SapSpring(220, 24);
  static const toggle = SapSpring(300, 20);

  static const keyDown = .07, keyUp = .17;
  static const flick = .23, flickStagger = .028, dropStagger = .045;
  static const rollFriend = .045, rollPlace = .018;
  static const shakeLeg = .055;

  static const dropRise = -24.0, dropScale = .6;
  static const dropTurnMin = 6, dropTurnSpan = 7;
  static const flickX = 26.0,
      flickUp = -34.0,
      flickFall = 60.0,
      flickTurn = 38.0;
  static const flickShrink = .35;
  static const shakeHard = <double>[-11, 9, -6, 3, 0];
  static const shakeSoft = <double>[-5, 4, -2, 0];

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double smooth(double v) => v * v * (3 - 2 * v);

  /// Reanimated's default timing curve.
  static double inOutQuad(double v) =>
      v < .5 ? 2 * v * v : 1 - 2 * (1 - v) * (1 - v);
  static double outQuad(double v) => 1 - (1 - v) * (1 - v);

  static int dotAt(List<int> codes) => codes.indexOf(keyDot);

  /// The typed codes as cents.
  static int centsOf(List<int> codes) {
    final dot = dotAt(codes);
    final whole = dot < 0 ? codes.length : dot;
    var cents = 0;
    for (var i = 0; i < whole; i++) {
      cents = cents * 10 + codes[i];
    }
    cents *= 100;
    if (dot >= 0) {
      if (dot + 1 < codes.length) cents += codes[dot + 1] * 10;
      if (dot + 2 < codes.length) cents += codes[dot + 2];
    }
    return cents;
  }

  /// Splits cents between the friends that are in: the first ones take the odd cents; -1 for one
  /// who sits out.
  static List<int> splitShares(int cents, List<int> active) {
    final count = active.where((on) => on > 0).length;
    final base = count > 0 ? cents ~/ count : 0;
    var odd = count > 0 ? cents - base * count : 0;
    return [
      for (final on in active)
        if (on <= 0) -1 else base + (odd-- > 0 ? 1 : 0),
    ];
  }

  /// Which pad cell a key code sits in (rows of three: 1 2 3 / 4 5 6 / 7 8 9 / . 0 back).
  static int cellOf(int code) {
    if (code == 0) return 10;
    if (code == keyDot) return 9;
    if (code == keyBack) return 11;
    return code - 1;
  }

  /// Which script row the ghost finger is heading for or pressing at t (clear rows are skipped).
  static int ghostRow(double t) {
    var last = 0;
    for (var i = 0; i < script.length; i++) {
      final row = script[i];
      if (row.act == SapAct.clear) continue;
      last = i;
      if (t < row.lift + .3) return i;
    }
    return last;
  }

  /// The row before it that has a finger move, or itself.
  static int ghostPrev(int row) {
    for (var i = row - 1; i >= 0; i--) {
      if (script[i].act != SapAct.clear) return i;
    }
    return row;
  }

  static double ghostGlide(double t, int row) {
    final at = script[row].at;
    return smooth(seg(t, at - .27, at - .05));
  }

  static double ghostAlpha(double t) {
    var a = 0.0;
    for (final row in script) {
      if (row.act == SapAct.clear) continue;
      final v =
          smooth(seg(t, row.at - .32, row.at - .12)) *
          (1 - smooth(seg(t, row.lift + .12, row.lift + .36)));
      if (v > a) a = v;
    }
    return a;
  }

  static double ghostPress(double t, int row) {
    final r = script[row];
    return smooth(seg(t, r.at - .07, r.at)) *
        (1 - smooth(seg(t, r.lift + .03, r.lift + .19)));
  }
}

enum _Kind { rest, spring, timing }

/// One number on its way somewhere, in closed form: a spring (with the velocity it had when it was
/// retargeted), a timed ease, or at rest. Read at any clock time.
class SapValue {
  SapValue(double value) : _from = value, _to = value;

  _Kind _kind = _Kind.rest;
  double _from, _to, _velocity = 0, _start = 0, _duration = 0;
  SapSpring _spring = SplitAmountPadMotion.drop;
  double Function(double) _ease = SplitAmountPadMotion.inOutQuad;

  double get target => _to;
  double at(double now) => _sample(now, false);

  /// True once the value no longer changes after [now].
  bool settled(double now) {
    final tau = now - _start;
    switch (_kind) {
      case _Kind.rest:
        return true;
      case _Kind.timing:
        return tau >= _duration;
      case _Kind.spring:
        if (tau <= 0) return false;
        return (_sample(now, false) - _to).abs() < 1e-3 &&
            _sample(now, true).abs() < 1e-2;
    }
  }

  double _sample(double now, bool speed) {
    final tau = now - _start;
    switch (_kind) {
      case _Kind.rest:
        return speed ? 0 : _to;
      case _Kind.spring:
        if (tau <= 0) return speed ? _velocity : _from;
        final w0 = math.sqrt(_spring.stiffness);
        final zeta = _spring.damping / (2 * w0);
        final a = _from - _to;
        if (zeta < 1) {
          final wd = w0 * math.sqrt(1 - zeta * zeta);
          final b = (_velocity + zeta * w0 * a) / wd;
          final e = math.exp(-zeta * w0 * tau);
          final c = math.cos(wd * tau), sn = math.sin(wd * tau);
          return speed
              ? e *
                    ((b * wd - zeta * w0 * a) * c -
                        (a * wd + zeta * w0 * b) * sn)
              : _to + e * (a * c + b * sn);
        }
        final b = _velocity + w0 * a;
        final e = math.exp(-w0 * tau);
        return speed ? e * (b - w0 * (a + b * tau)) : _to + e * (a + b * tau);
      case _Kind.timing:
        if (speed) return 0;
        if (tau <= 0) return _from;
        if (tau >= _duration) return _to;
        return _from + (_to - _from) * _ease(tau / _duration);
    }
  }

  void set(double value) {
    _kind = _Kind.rest;
    _from = _to = value;
    _velocity = 0;
  }

  void springTo(
    double target,
    double now,
    SapSpring spring, {
    double delay = 0,
  }) {
    final v = _sample(now, false), speed = _sample(now, true);
    _from = v;
    _velocity = speed;
    _to = target;
    _start = now + delay;
    _spring = spring;
    _kind = _Kind.spring;
  }

  void timingTo(
    double target,
    double now, {
    required double duration,
    double delay = 0,
    double Function(double) ease = SplitAmountPadMotion.inOutQuad,
  }) {
    _from = _sample(now, false);
    _velocity = 0;
    _to = target;
    _start = now + delay;
    _duration = duration;
    _ease = ease;
    _kind = _Kind.timing;
  }
}

/// A run of timed legs from wherever the value was (the shake, the limit line's flash).
class SapSequence {
  /// target, duration, delay before the leg
  List<(double, double, double)> _legs = const [];
  double _from = 0, _start = 0, _end = 0;

  double at(double now) {
    var t = now - _start;
    var v = _from;
    for (final (target, duration, delay) in _legs) {
      if (t < delay) return v;
      t -= delay;
      if (t < duration) {
        return v + (target - v) * SplitAmountPadMotion.inOutQuad(t / duration);
      }
      t -= duration;
      v = target;
    }
    return v;
  }

  bool settled(double now) => now >= _end;

  void run(List<(double, double, double)> next, double now) {
    _from = at(now);
    _start = now;
    _legs = next;
    var total = 0.0;
    for (final (_, d, w) in next) {
      total += d + w;
    }
    _end = now + total;
  }
}
