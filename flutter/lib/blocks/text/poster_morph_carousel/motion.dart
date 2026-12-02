import 'dart:math' as math;

/// Kiln 26's five posters. LOOP = 8 s: five 1.6 s stops, resting for 0.95 s before a 0.65 s
/// change. Six slats slide up over 0.4 s each, staggered by 0.05 s, with ease-out cubic. A
/// sideways drag scrubs 260 pt per poster; a release snaps in 0.4 s with ease-in-out cubic, holds
/// for 2 s, then the loop resumes at the selected poster.
abstract final class PosterMorphCarouselMotion {
  static const loop = 8.0;
  static const stop = 1.6;
  static const change = .95;
  static const slats = 6;
  static const delay = .05;
  static const run = .4;
  static const count = 5;
  static const per = 260.0;
  static const hold = 2.0;
  static const snap = .4;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double modulo(double x, [double divisor = 5]) {
    final r = x.remainder(divisor);
    return (r + divisor).remainder(divisor);
  }

  /// JavaScript's Math.round: negative halves round towards positive infinity.
  static double step(double x) => (x + .5).floorToDouble();

  /// The poster index (fractional while changing) at loop time [t].
  static double index(double t) {
    final k = (t / stop).floorToDouble();
    return k + clamp((t - k * stop - change) / (stop - change));
  }

  /// How far slat [i] has slid in (0...1) when the change is [fraction] done.
  static double slat(int i, double fraction) {
    const span = run + delay * (slats - 1);
    return easeOut(clamp((fraction * span - delay * i) / run));
  }
}
