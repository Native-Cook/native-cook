import 'dart:math' as math;

/// The poster's clock: four 2 s steps in an 8 s loop, each holding for 1.3 s and then moving for
/// 0.7 s with an ease-in-out cubic. The right column follows 80 ms later.
abstract final class SwissPosterShuffleMotion {
  static const double loop = 8;
  static const double lag = .08;
  static const double snap = .35;
  static const double hold = 2;

  /// The drag must travel this far (points) before it moves the strips.
  static const double activation = 4;

  /// `((s % 4) + 4) % 4`.
  static double wrap(double s) => (s % 4 + 4) % 4;

  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// The strip step (0...4) at loop time [t].
  static double step(double t) {
    final u = (t % loop + loop) % loop;
    final k = (u / 2).floorToDouble();
    return k + ease(((u - k * 2 - 1.3) / .7).clamp(0.0, 1.0));
  }
}
