import 'dart:math' as math;

/// Swift's `SketchCoffeeSplashScript`: one 10 s loop, t in seconds.
///
///   0.00-1.20  the welcome at rest: title, a tilted paper cup with coffee splashing out of it.
///   1.20-1.90  it leaves: button to a dot, title off to the right, notes to the left, cup away.
///   2.20-2.60  a top-view cup pops up in the middle, "0%" fades in under it.
///   2.50-3.10  a hand slides in from the bottom right holding a spoon.
///   2.95-6.95  the spoon stirs (0.85 s a turn); the percentage counts 1 to 100 from 3.0 to 6.55.
///   6.70-7.30  the hand pulls out, the cup shrinks away.
///   7.30-8.40  the button, title, notes and paper cup come back; 8.4-10 at rest, as at t = 0.
abstract final class SketchCoffeeMotion {
  static const loop = 10.0;
  static const exitAt = 1.2;
  static const cupInAt = 2.2;
  static const handInAt = 2.5;
  static const stirFrom = 2.95;
  static const stirTo = 6.55;
  static const ramp = .4;
  static const pctFrom = 3.0;
  static const pctTo = 6.55;
  static const scrubFrom = 3.1;
  static const skipTo = 6.6;
  static const handOutAt = 6.7;
  static const cupOutAt = 7.0;
  static const buttonInAt = 7.3;
  static const titleInAt = 7.4;
  static const notesInAt = 7.45;
  static const cupBackAt = 7.5;
  static const splashAt = 7.75;
  static const dropsAt = 7.8;
  static const restAt = 8.4;

  /// The spoon's speed, radians a second (0.85 s a turn).
  static const omega = 2 * math.pi / .85;
  static const boilRate = 8.0;
  static const restTilt = -14.0;

  static double clamp01(double v) => math.min(1, math.max(0, v));
  static double span(double t, double from, double length) =>
      clamp01((t - from) / length);
  static double easeIn(double u) => u * u * u;
  static double easeOut(double u) => 1 - math.pow(1 - u, 3).toDouble();
  static double easeOutQuint(double u) => 1 - math.pow(1 - u, 5).toDouble();
  static double backOut(double u, [double s = 1.7]) {
    final v = u - 1;
    return 1 + (s + 1) * v * v * v + s * v * v;
  }

  static double backIn(double u, [double s = 1.7]) =>
      (s + 1) * u * u * u - s * u * u;

  /// A damped spring from 0 to 1 that overshoots by about 8 % and settles exactly at u = 1.
  static double spring(double u) {
    final c = clamp01(u);
    return 1 - math.exp(-5 * c) * math.cos(2.5 * math.pi * c) * (1 - c);
  }

  /// How far the spoon has turned (in seconds at full speed).
  static double stirTravel(double t) {
    const a = stirFrom, b = stirTo, r = ramp;
    if (t < a) return 0;
    if (t < a + r) return (t - a) * (t - a) / (2 * r);
    if (t < b) return r / 2 + (t - a - r);
    if (t < b + r)
      return r / 2 + (b - a - r) + (t - b) - (t - b) * (t - b) / (2 * r);
    return b - a;
  }

  /// The speed of the spoon, 0 to 1.
  static double stirSpeed(double t) =>
      clamp01((t - stirFrom) / ramp) * (1 - clamp01((t - stirTo) / ramp));

  static double percent(double t) =>
      100 * clamp01((t - pctFrom) / (pctTo - pctFrom));
}
