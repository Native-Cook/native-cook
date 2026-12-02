import 'dart:math' as math;

/// Timings and eases of Horizon Arc Splash (Swift `HorizonArcSplashMotion`), an 8.5 s loop:
/// 0–1.4 the top rim sweeps down; 0.9–2 staggered words; 1.5–2.5 the lower rim rises;
/// 2.5–3.9 its glow breathes; 3.9–4.7 the planet swells; 4.4–7.4 meteors; 4.6–5.2 the welcome
/// page appears; 7.2–7.9 it dims; 7.9–8.5 the opening rim returns.
abstract final class HorizonArcSplashMotion {
  static const loop = 8.5;

  /// The frame shown under Reduce Motion or without autoplay.
  static const restTime = 6.0;

  /// A tap's meteor shower lasts this long.
  static const shower = 1.8;

  static const background = 0x000005;
  static const blue = 0x2E7BFF;
  static const ice = 0x8EC5FF;
  static const rimRadius = 250.0;

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double easeIn(double x) => x * x * x;
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;

  /// The shower's envelope [age] seconds after a tap.
  static double showerAt(double age) =>
      age > 0 && age < shower ? math.sin(math.pi * age / shower) : 0;
}
