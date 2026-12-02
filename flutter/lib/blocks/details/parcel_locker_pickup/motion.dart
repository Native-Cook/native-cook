import 'dart:math' as math;

/// One frame of the pickup: [angle] is degrees, [takeAge] seconds and [digits] a fractional count
/// out of four; the rest are 0...1 progress (springs may overshoot). [led] is 0 amber pulse,
/// 1 steady green, 2 off.
class ParcelLockerPickupPose {
  double press = 0, digits = 0, angle = 0, light = 0, parcel = 0, sheet = 0;
  double takeAge = -10, fold = 0;
  int led = 0;

  void reset() {
    press = digits = angle = light = parcel = sheet = fold = 0;
    takeAge = -10;
    led = 0;
  }
}

/// Timing of Parcel Locker Pickup, shared by the autoplay script and the touch-driven clock.
/// Times are seconds, angles degrees.
abstract final class ParcelLockerPickupMotion {
  static const loop = 10.0;

  /// Progress of [t] through [a]...[b], clamped.
  static double seg(double t, double a, double b) =>
      math.min(1, math.max(0, (t - a) / (b - a)));

  /// Smoothstep of [x] between [a] and [b].
  static double smooth(double a, double b, double x) {
    final t = seg(x, a, b);
    return t * t * (3 - 2 * t);
  }

  static double easeInOut(double x) => x < .5
      ? 4 * x * x * x
      : 1 - (-2 * x + 2) * (-2 * x + 2) * (-2 * x + 2) / 2;

  /// Unit-step spring response: [duration] seconds per cycle, damping [ratio].
  static double springStep(double t, double duration, double ratio) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / duration;
    if (ratio >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(1 - ratio * ratio);
    return 1 -
        math.exp(-ratio * w * t) *
            (math.cos(wd * t) + ratio * w / wd * math.sin(wd * t));
  }

  /// The latch kick: a decaying 0.22 s spring impulse with damping ratio 0.35.
  static double springKick(double t) {
    if (t <= 0) return 0;
    const w = 2 * math.pi / .22;
    final wd = w * math.sqrt(1 - .35 * .35);
    return math.exp(-.35 * w * t) * math.sin(wd * t) * 1.6;
  }

  /// Lit digits, 0...4, fractional while a cell lights; [t] is seconds since Open.
  static double digitsAt(double t) =>
      t < 0 ? 0 : math.min(4, math.max(0, (t - .15) / .12 + 1));

  /// The tube light's strike: off, a fixed stutter 1.05...1.6 s after Open, then on.
  static double lightAt(double t) {
    if (t < 1.05) return 0;
    if (t >= 1.6) return 1;
    final u = (t - 1.05) / .55;
    if (u < .12) return 1;
    if (u < .28) return .08;
    if (u < .36) return .7;
    if (u < .5) return .15;
    if (u < .58) return .9;
    if (u < .66) return .4;
    return 1;
  }

  /// The door angle after Open: the latch kicks at 0.72 s, the hinge swings from 0.95 s.
  static double openAngle(double t) {
    if (t < .72) return 0;
    return math.max(
      0,
      4 * springKick(t - .72) * (1 - seg(t, .95, 1.15)) +
          104 * springStep(t - .95, .95, .7),
    );
  }

  /// The whole pose at loop time [time] into [pose]. Beats: press 1.2...1.4, Open 1.4, latch
  /// 2.12, swing 2.35, light 2.45...3.0, Take 4.0, receipt 4.45, door slam 4.62, Done 8.4...8.9,
  /// rest from 9.2.
  static void script(double time, ParcelLockerPickupPose pose) {
    pose.reset();
    if (time >= 9.2 || time < 1.2) return;
    final openAge = time - 1.4, takeAge = time - 4, doneAge = time - 8.4;
    final opened = openAngle(openAge);
    final angle = takeAge >= .62
        ? (opened * (1 - springStep(takeAge - .62, .55, .42))).abs()
        : opened;
    final closed = takeAge > .87 && angle < 3;
    pose
      ..press = math.sin(math.pi * seg(time, 1.2, 1.4))
      ..digits = digitsAt(openAge) * (1 - seg(doneAge, 0, .3))
      ..angle = angle
      ..light =
          lightAt(openAge) *
          (takeAge > .77 ? 1 - smooth(.77, 1.02, takeAge) : 1)
      ..parcel = takeAge < 0 ? 0 : easeInOut(seg(takeAge, 0, .92))
      ..sheet =
          springStep(takeAge - .45, .6, .86) *
          (1 - easeInOut(seg(doneAge, 0, .5)))
      ..takeAge = takeAge
      ..fold = easeInOut(seg(doneAge, 0, .5))
      ..led = openAge < .72 ? 0 : (closed && takeAge > 1.32 ? 2 : 1);
  }
}
