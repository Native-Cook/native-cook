import 'dart:math' as math;

/// ZodiacJellyDishMotion: the 8 s script, the jelly's springs (semi-implicit Euler at 240 Hz) and the
/// buttons' press springs.
abstract final class ZjdMotion {
  static const loop = 8.0;
  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double smooth(double k) {
    final x = clamp(k);
    return x * x * (3 - 2 * x);
  }

  static double ease(double k) {
    final x = clamp(k);
    return x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }
}

/// The slab: pull (px, py) toward the grab point and squash, with velocities.
class ZjdJelly {
  double px = 0,
      py = 0,
      vx = 0,
      vy = 0,
      sq = 0,
      sv = 0,
      gx = 92,
      gy = 150,
      tx = 0,
      ty = 0;
  bool hold = false;

  void reset() {
    px = py = vx = vy = sq = sv = tx = ty = 0;
    gx = 92;
    gy = 150;
    hold = false;
  }

  void step(double dt) {
    final n = math.max(1, (dt / (1 / 240)).ceil());
    final h = dt / n;
    for (var i = 0; i < n; i++) {
      final k = hold ? 420.0 : 210.0, c = hold ? 40.0 : 4.2;
      vx += (((hold ? tx : 0) - px) * k - vx * c) * h;
      vy += (((hold ? ty : 0) - py) * k - vy * c) * h;
      px += vx * h;
      py += vy * h;
      sv += (-sq * 260 - sv * 6) * h;
      sq += sv * h;
    }
  }

  /// The virtual finger (1.1-1.75 s) and the drop when Add is pressed (4.95 s).
  void script(double before, double t) {
    if (t >= 1.1 && t < 1.75) {
      final k = ZjdMotion.ease(ZjdMotion.seg(t, 1.1, 1.75));
      hold = true;
      gx = 92;
      gy = 150;
      tx = 26 * k;
      ty = 34 * k;
    } else if (before < 1.75 && t >= 1.75) {
      hold = false;
    }
    if (before < 4.95 && t >= 4.95) sv += 1.6;
  }

  /// The jelly as the loop leaves it at [time], from rest at 0 in 1/60 s steps.
  void replay(double time) {
    reset();
    var t = 0.0;
    final end = math.max(0.0, time % ZjdMotion.loop);
    while (t < end) {
      final dt = math.min(1 / 60, end - t), next = t + dt;
      script(t, next);
      step(dt);
      t = next;
    }
  }
}

/// One moment of the card.
class ZjdFrame {
  double t = 0, clock = 0, addedAt = -10, buyPress = 0, savePress = 0;
  final jelly = ZjdJelly();

  double get swirl => ZjdMotion.ease(ZjdMotion.seg(t, 2.9, 4.5));
  double get lx => -0.55 + math.sin(swirl * math.pi) * 1.3 + jelly.px / 70;
  double get ly => -0.8 + jelly.py / 90;

  double get pulse {
    final a = t >= 4.95
        ? math.exp(-(t - 4.95) * 6) *
              ZjdMotion.smooth(ZjdMotion.seg(t, 4.95, 5))
        : 0.0;
    final dt = clock - addedAt;
    return math.max(a, dt >= 0 && dt < 1 ? math.exp(-dt * 6) : 0);
  }

  double get added {
    final a =
        ZjdMotion.smooth(ZjdMotion.seg(t, 5, 5.25)) *
        (1 - ZjdMotion.smooth(ZjdMotion.seg(t, 6.45, 6.7)));
    final dt = clock - addedAt;
    return math.max(
      a,
      dt >= 0 && dt < 1.8
          ? ZjdMotion.smooth(dt / 0.25) *
                (1 - ZjdMotion.smooth((dt - 1.55) / 0.25))
          : 0,
    );
  }

  double get buyScale {
    final a = t >= 4.75 && t < 5.15
        ? math.sin(ZjdMotion.seg(t, 4.75, 5.15) * math.pi)
        : 0.0;
    return 1 - math.max(buyPress, a) * 0.04;
  }
}

/// Reanimated's duration spring: mass 4, energy threshold 6e-9, stiffness found by bisection.
class ZjdPress {
  double _from = 0,
      _velocity = 0,
      _aim = 0,
      at = 0,
      _omega = 1,
      _zeta = 1,
      _energy = 0;
  double _v = 0;

  /// The value at [now] (its velocity goes to the last read's `_v`).
  double sample(double now) {
    final t = math.max(0.0, now - at), x = _from - _aim;
    final envelope = math.exp(-_zeta * _omega * t);
    double p, v;
    if (_zeta >= 1) {
      final b = _velocity + _omega * x;
      p = (x + b * t) * envelope;
      v = (_velocity - _omega * b * t) * envelope;
    } else {
      final wd = _omega * math.sqrt(1 - _zeta * _zeta),
          b = (_velocity + _zeta * _omega * x) / wd;
      final displacement = x * math.cos(wd * t) + b * math.sin(wd * t);
      p = envelope * displacement;
      v =
          envelope *
          ((-x * wd * math.sin(wd * t) + b * wd * math.cos(wd * t)) -
              _zeta * _omega * displacement);
    }
    if (_energy == 0 ||
        (0.5 * 4 * _omega * _omega * p * p + 0.5 * 4 * v * v) / _energy <=
            6e-9) {
      _v = 0;
      return _aim;
    }
    _v = v;
    return _aim + p;
  }

  void set(double target, double now, {bool reduced = false}) {
    final current = sample(now);
    _from = current;
    _velocity = _v;
    _aim = target;
    at = now;
    if (reduced) {
      _from = target;
      _velocity = 0;
      _energy = 0;
      return;
    }
    _zeta = target == 1 ? 1 : 0.7;
    final duration = (target == 1 ? 0.150 : 0.320) * 1.5;
    if ((target > _from && _velocity < 0) || (target < _from && _velocity > 0))
      _velocity = 0;
    final x = _from - target, v0 = _velocity, zeta = _zeta;
    if (x == 0 && v0 == 0) {
      _omega = 1;
      _energy = 0;
      return;
    }
    double difference(double stiffness) {
      final w = math.sqrt(stiffness / 4) * zeta;
      final e = math.exp(-w * duration);
      final xt = (x + (v0 + x * w) * duration) * e;
      final vt = -w * xt + (v0 + x * w) * e;
      return (0.5 * stiffness * xt * xt + 2 * vt * vt) /
              (0.5 * stiffness * x * x + 2 * v0 * v0) -
          6e-9;
    }

    var low = 2.220446049250313e-16, high = 8000.0;
    final direction = difference(high) >= difference(low) ? 1.0 : -1.0;
    var stiffness = (low + high) / 2;
    for (var i = 0; i < 100; i++) {
      if (difference(stiffness).abs() <= 6e-12) break;
      if (difference(stiffness) * direction < 0) {
        low = stiffness;
      } else {
        high = stiffness;
      }
      stiffness = (low + high) / 2;
    }
    _omega = math.sqrt(stiffness / 4);
    _energy = 0.5 * stiffness * x * x;
  }
}
