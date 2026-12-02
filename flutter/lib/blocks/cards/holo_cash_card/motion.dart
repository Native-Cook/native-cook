import 'dart:math' as math;
import 'dart:typed_data';

/// The Swift build's model, line by line: an 8 s script (a tilt at 1 s, a boost from 3.2 s to
/// 6.4 s that speeds up the accruing balance, the fraction dipping out at 7.25 s and the loop
/// coming back to the starting value at 7.5 s) on springs integrated at 240 Hz.
abstract final class HoloCashCardMotion {
  static const loop = 8.0;
  static const start = 502020313;

  static double seg(double t, double a, double b) =>
      math.min(1, math.max(0, (t - a) / (b - a)));
  static double smooth(double t) {
    final x = math.min(1.0, math.max(0.0, t));
    return x * x * (3 - 2 * x);
  }

  static double mix(double a, double b, double k) => a + (b - a) * k;

  /// Whether the script holds the card, and the tilt it asks for (degrees about x and y).
  static bool scriptOn(double t) => t >= 1 && t < 2.4;
  static double scriptX(double t) {
    if (!scriptOn(t)) return 0;
    final k = seg(t, 1, 2.4);
    final a = smooth(seg(k, 0, .35)), b = smooth(seg(k, .35, .9));
    return mix(mix(0, 9, a), -7, b);
  }

  static double scriptY(double t) {
    if (!scriptOn(t)) return 0;
    final k = seg(t, 1, 2.4);
    final a = smooth(seg(k, 0, .35)), b = smooth(seg(k, .35, .9));
    return mix(mix(0, -15, a), 15, b);
  }

  static int ticksAt(double t) =>
      (math.min(t, 3.2) / .3 +
              math.max(0, math.min(t, 6.4) - 3.2) / .11 +
              math.max(0, t - 6.4) / .3)
          .floor();

  static const _pow10 = [
    100000000,
    10000000,
    1000000,
    100000,
    10000,
    1000,
    100,
    10,
    1,
  ];

  static int digit(int value, int k) => value ~/ _pow10[k] % 10;

  /// The whole model replayed at 60 Hz from a fresh state up to [seconds] (taken `% loop`).
  static HoloCashState at(double seconds) {
    final t = math.max(0.0, seconds) % loop;
    final state = HoloCashState();
    final frames = (t * 60 + 1e-10).floor();
    for (var i = 1; i <= frames; i++) {
      state.step(1 / 60, auto: true, reduced: false, scriptTime: i / 60);
    }
    final elapsed = frames / 60;
    if (t - elapsed > 1e-10) {
      state.step(t - elapsed, auto: true, reduced: false, scriptTime: t);
    }
    return state;
  }
}

typedef _M = HoloCashCardMotion;

/// Nine rolling digits on critically damped springs (the shown value per column, unwrapped).
class HoloCashOdometer {
  HoloCashOdometer(int value) {
    reset(value);
  }

  final disp = Float64List(9), tgt = Float64List(9), vel = Float64List(9);
  final last = Int32List(9);

  void reset(int value) {
    for (var k = 0; k < 9; k++) {
      last[k] = _M.digit(value, k);
      disp[k] = tgt[k] = last[k].toDouble();
      vel[k] = 0;
    }
  }

  void step(int value, double dt) {
    final n = math.max(1, (dt / (1 / 240)).ceil()), h = dt / n;
    final c = 2 * math.sqrt(420) * .9;
    for (var k = 0; k < 9; k++) {
      final d = _M.digit(value, k);
      if (d != last[k]) {
        tgt[k] += (d - last[k] + 10) % 10;
        last[k] = d;
      }
      for (var i = 0; i < n; i++) {
        vel[k] += (420 * (tgt[k] - disp[k]) - c * vel[k]) * h;
        disp[k] += vel[k] * h;
      }
      if (tgt[k] > 1000) {
        tgt[k] -= 1000;
        disp[k] -= 1000;
      }
    }
  }
}

/// Everything the screen shows; [step] is the Swift `State.step`.
class HoloCashState {
  double time = 0, clock = 0, last = -10;
  double rx = 0, ry = 0, vx = 0, vy = 0, tx = 0, ty = 0;
  bool on = false, son = false;
  int value = _M.start, extra = 0;
  double acc = 0;
  bool boost = false;
  double boostK = 0, dip = 0;
  final odo = HoloCashOdometer(_M.start);
  double apy = 3, apyVelocity = 0, popAt = -10, hide = 0, hideTarget = 0;

  void setBoost(bool enabled) {
    if (boost == enabled) return;
    boost = enabled;
    popAt = clock;
  }

  void step(
    double dt, {
    required bool auto,
    required bool reduced,
    double? scriptTime,
  }) {
    clock += dt;
    if (auto && !reduced && !(on || clock - last < 2)) {
      time = scriptTime ?? (time + dt);
      if (time >= _M.loop) time -= _M.loop;
      son = _M.scriptOn(time);
      tx = _M.scriptX(time);
      ty = _M.scriptY(time);
      setBoost(time >= 3.2 && time < 6.4);
      final target = _M.start + extra + _M.ticksAt(time);
      dip = math.sin(_M.seg(time, 7.25, 7.75) * math.pi);
      if (time >= 7.5 || time < 7.25) {
        final v = time >= 7.5 ? _M.start + extra : target;
        if (time >= 7.5 && value != v) odo.reset(v);
        value = v;
      } else {
        value = target;
      }
    } else {
      dip = 0;
      acc += dt;
      final tick = boost ? .11 : .3;
      while (acc >= tick) {
        acc -= tick;
        value += 1;
      }
    }
    final held = on || son, k = held ? 320.0 : 170.0, z = held ? .9 : .32;
    final c = 2 * math.sqrt(k) * z;
    final n = math.max(1, (dt / (1 / 240)).ceil()), h = dt / n;
    final gx = held ? tx : 0.0, gy = held ? ty : 0.0;
    for (var i = 0; i < n; i++) {
      vx += (k * (gx - rx) - c * vx) * h;
      rx += vx * h;
      vy += (k * (gy - ry) - c * vy) * h;
      ry += vy * h;
    }
    boostK += ((boost ? 1 : 0) - boostK) * (1 - math.exp(-dt * 6));
    final ad = boost ? 8.0 : 3.0;
    if (reduced) {
      apy = ad;
      odo.reset(value);
    } else {
      apyVelocity +=
          (380 * (ad - apy) - 2 * math.sqrt(380) * .8 * apyVelocity) * dt;
      apy += apyVelocity * dt;
      odo.step(value, dt);
    }
    hide += (hideTarget - hide) * (1 - math.exp(-dt * 14));
  }

  /// The boost sticker's pop when it flips.
  double get stickerScale {
    final s = clock - popAt;
    return s >= 0 && s < .6
        ? 1 +
              .16 * math.sin(s * 22) * math.exp(-s * 7) -
              .08 * math.exp(-s * 30)
        : 1;
  }
}
