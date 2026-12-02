import 'dart:math' as math;

abstract final class ColourOrbitCardsMotion {
  static const loop = 8.0;

  /// Quintic smoothstep.
  static double smooth(double value) {
    final u = math.min(1.0, math.max(0.0, value));
    return u * u * u * (10 + u * (-15 + 6 * u));
  }

  static double seg(double t, double a, double b) => smooth((t - a) / (b - a));

  /// How far the orbit has turned (degrees) at loop time [t]: three 120° steps.
  static double turn(double t) =>
      120 * (seg(t, 1, 2) + seg(t, 3.1, 4.1) + seg(t, 5.2, 6.3));
}
