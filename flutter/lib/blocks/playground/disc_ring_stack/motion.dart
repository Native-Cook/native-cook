import 'dart:math' as math;

/// One frame of the token wall: how far the row slid, which slot pops and how far it is up.
class DiscRingStackWall {
  const DiscRingStackWall(this.shift, this.slot, this.up, this.wobble);
  final double shift;
  final int slot;
  final double up;
  final double wobble;

  static const rest = DiscRingStackWall(0, 0, 0, 0);
}

/// Swift's `DiscRingStackMotion`: six 36 pt slots slide at 24 pt/s; every 1.5 s one token pops.
abstract final class DiscRingStackMotion {
  static const double loop = 9;
  static const double gap = 36;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double modulo(double x, double period) =>
      (x.remainder(period) + period).remainder(period);
  static int index(int slot) => ((slot % 6) + 6) % 6;
  static double cubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// Rises over 0.4 s (back easing), wobbles until 0.9 s, sinks by 1.3 s. Returns (up, wobble).
  static (double, double) pop(double age) {
    if (age < 0 || age > 1.3) return (0, 0);
    if (age < .4) {
      final x = age / .4 - 1;
      return (1 + 2.4 * x * x * x + 1.4 * x * x, 0);
    }
    if (age < .9) {
      final x = age - .4;
      return (1, 2 * math.sin(x * 14) * math.exp(-x * 2));
    }
    return (1 - cubic(clamp((age - .9) / .4)), 0);
  }

  static DiscRingStackWall wall(double elapsed) {
    final t = modulo(elapsed, loop);
    final slot = (t / 1.5).floor();
    final (up, wobble) = pop(t - slot * 1.5);
    return DiscRingStackWall(24 * t, slot, up, wobble);
  }
}
