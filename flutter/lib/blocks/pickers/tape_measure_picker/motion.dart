import 'dart:math' as math;

/// The tape's value (cm under the red hairline) and its wobble (TapeMeasurePickerMotion.swift).
///
/// autoPlay (loop = 8 s): 178 cm plus a sum of closed-form spring steps that start at rest:
///   1.3 slips back 0.5 cm · 1.42 pulled out to 192 · 3.8 let go, reels in to 165 with a whip ·
///   6.6 pulled back to 178 · 7.6–8.0 rest (the residual faded out so t = 8 is exactly t = 0).
abstract final class TapeMotion {
  static const loop = 8.0, rest = 178.0, minValue = 120.0, maxValue = 230.0;
  static const ppcm = 20.0, waveHz = 3.0, waveLength = 170.0, waveMax = 6.0;

  /// (start, change, ω, ζ)
  static const steps = <(double, double, double, double)>[
    (1.3, -.5, 18, .9),
    (1.42, 14.5, 6, .72),
    (3.8, -27, 11, .6),
    (6.6, 13, 7.5, .8),
  ];

  static double seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double _pos = 0, _speed = 0;

  /// Step response of a spring released from rest, into [_pos] and [_speed].
  static void _springStep(double tau, double w, double z) {
    if (tau <= 0) {
      _pos = _speed = 0;
      return;
    }
    final wd = w * math.sqrt(1 - z * z);
    final e = math.exp(-z * w * tau);
    final c = math.cos(wd * tau), s = math.sin(wd * tau);
    _pos = 1 - e * (c + z * w / wd * s);
    _speed = e * (w * w / wd) * s;
  }

  /// The loop's value (cm) at loop time t.
  static double loopValue(double t) {
    var v = rest;
    for (final (start, change, w, z) in steps) {
      _springStep(t - start, w, z);
      v += change * _pos;
    }
    return rest + (v - rest) * (1 - seg(t, 7.6, 7.95));
  }

  /// The loop's speed (cm/s) at loop time t.
  static double loopSpeed(double t) {
    var speed = 0.0;
    for (final (start, change, w, z) in steps) {
      _springStep(t - start, w, z);
      speed += change * _speed;
    }
    return speed * (1 - seg(t, 7.6, 7.95));
  }

  static double wobble(double speed) => waveMax * (1 - math.exp(-speed / 70));

  /// The wobble's amplitude: the strongest recent speed, remembered with a 0.3 s decay.
  static double loopWobble(double t) {
    var s = 0.0;
    for (var j = 0; j < 7; j++) {
      final tau = j * .06;
      final sp = loopSpeed(math.max(0, t - tau)).abs() * math.exp(-tau / .3);
      if (sp > s) s = sp;
    }
    return wobble(s);
  }

  static double band(double v) {
    if (v > maxValue) {
      final o = v - maxValue;
      return maxValue + o / (1 + o / 8);
    }
    if (v < minValue) {
      final o = minValue - v;
      return minValue - o / (1 + o / 8);
    }
    return v;
  }

  static double unband(double v) {
    if (v > maxValue) {
      final o = math.min(v - maxValue, 7.9);
      return maxValue + o / (1 - o / 8);
    }
    if (v < minValue) {
      final o = math.min(minValue - v, 7.9);
      return minValue - o / (1 - o / 8);
    }
    return v;
  }

  /// Swift's `rounded()` (half away from zero) on positive values.
  static double round(double v) => (v + .5).floorToDouble();

  static String feetInches(int cm) {
    final inches = round(cm / 2.54).toInt();
    return '${inches ~/ 12} ft ${inches % 12} in';
  }
}

/// The tape's value, its wobble, the loop clock and the touch, stepped once a frame
/// (TapeMeasurePickerEngine). Modes: 0 loop · 1 dragging · 2 springing to a centimetre · 3 easing
/// back to 178 cm (0.9 s) two seconds after the last touch.
class TapeEngine {
  static const flick = -90.0, returnAfter = 2.0, returnFor = .9;

  double? last, loopStart;
  int? mode;
  double value = TapeMotion.rest, speed = 0, amp = 0, phase = 0;
  double springTarget = TapeMotion.rest, springW = 9, springZ = .72;
  bool springSettled = true;
  bool dragging = false, touching = false, idle = false;
  double dragX0 = 0, dragRaw0 = 0, dragX = 0, dragTime = 0, dragVelocity = 0;
  double lastTouch = 0, backStart = 0, backFrom = TapeMotion.rest;
  int detentCm = TapeMotion.rest.toInt();
  double detentTime = 0;

  void Function()? onDetent, onSnap;

  void reset() {
    last = loopStart = null;
    mode = null;
    value = TapeMotion.rest;
    speed = amp = phase = 0;
    springSettled = true;
    dragging = touching = idle = false;
  }

  /// One frame at [t0] (seconds on the block's clock).
  void step(double t0, {required bool auto, required bool reduced}) {
    final previous = last;
    if (previous != null && t0 <= previous) return;
    final dt = math.min(previous == null ? 1 / 60 : t0 - previous, 1 / 30);
    last = t0;
    loopStart ??= t0;
    mode ??= auto ? 0 : 2;
    final start = loopStart!;
    const tau = math.pi * 2;
    phase =
        ((t0 - start) * TapeMotion.waveHz * tau) %
        (tau * TapeMotion.waveHz * TapeMotion.loop);
    if (mode == 0) {
      final t = (t0 - start) % TapeMotion.loop;
      value = TapeMotion.loopValue(t);
      speed = TapeMotion.loopSpeed(t);
      amp = TapeMotion.loopWobble(t);
      phase = (t * TapeMotion.waveHz) % 1 * tau;
      idle = false;
      return;
    }
    if (mode == 1) {
      // A finger that holds still stops the wobble.
      speed *= math.exp(-dt / .05);
    } else if (mode == 2) {
      if (!springSettled) {
        final h = dt / 4;
        for (var i = 0; i < 4; i++) {
          speed +=
              (-springW * springW * (value - springTarget) -
                  2 * springZ * springW * speed) *
              h;
          value += speed * h;
        }
        if ((value - springTarget).abs() < .02 && speed.abs() < .3) {
          value = springTarget;
          speed = 0;
          springSettled = true;
          onSnap?.call();
        }
      } else if (auto && t0 - lastTouch > returnAfter) {
        mode = 3;
        backStart = t0;
        backFrom = value;
      }
    } else if (mode == 3) {
      final k = TapeMotion.easeInOut(
        TapeMotion.seg(t0 - backStart, 0, returnFor),
      );
      value = backFrom + (TapeMotion.rest - backFrom) * k;
      speed = 0;
      if (k >= 1) {
        mode = 0;
        loopStart = t0;
      }
    }
    amp = reduced
        ? 0
        : math.max(amp * math.exp(-dt / .3), TapeMotion.wobble(speed.abs()));
    if (mode == 1 || mode == 2) {
      final cm = TapeMotion.round(value).toInt();
      if (cm != detentCm && t0 - detentTime > .08) {
        detentCm = cm;
        detentTime = t0;
        onDetent?.call();
      }
    }
    idle = !auto && mode == 2 && springSettled && !touching && amp < .01;
  }

  /// A finger at [x] at time [t] (seconds of the pointer's own clock, for its speed).
  void touch(double x, double t, double now) {
    if (!touching) {
      touching = true;
      dragging = true;
      mode = 1;
      dragX0 = dragX = x;
      dragRaw0 = TapeMotion.unband(value);
      dragTime = t;
      dragVelocity = 0;
      detentCm = TapeMotion.round(value).toInt();
      detentTime = now;
      return;
    }
    if (!dragging) return;
    final raw = dragRaw0 + (x - dragX0) / TapeMotion.ppcm;
    final dtt = math.max(1 / 240, t - dragTime);
    dragVelocity =
        .6 * dragVelocity + .4 * ((x - dragX) / TapeMotion.ppcm) / dtt;
    dragX = x;
    dragTime = t;
    final v = TapeMotion.band(raw);
    speed = (v - value) / dtt;
    value = v;
  }

  void release(double now, {required bool reduced}) {
    touching = false;
    if (!dragging) return;
    dragging = false;
    final vel = dragVelocity;
    lastTouch = now;
    // A fast flick to the left lets the spring reel the tape all the way in.
    final whip = vel < flick && !reduced;
    springTarget = whip
        ? TapeMotion.minValue
        : TapeMotion.round(
            value + (reduced ? 0 : vel * .12),
          ).clamp(TapeMotion.minValue, TapeMotion.maxValue);
    speed = reduced ? 0 : vel;
    springW = whip ? 11 : (reduced ? 14 : 9);
    springZ = whip ? .6 : (reduced ? 1 : .72);
    springSettled = false;
    mode = 2;
  }
}
