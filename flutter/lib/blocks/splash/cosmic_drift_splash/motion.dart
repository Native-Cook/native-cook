import 'dart:math' as math;

/// Curves and timeline of Cosmic Drift Splash (the static part of Swift's `CosmicDriftSplash`).
///
/// One loop (11 s): 0–1 rest on the end card; 1.0–2.1 the copy fades, the mark slides to the
/// centre and the camera flies into it; 1.9–4.1 fly-through of 56 glossy spheres and dust;
/// 4.1–5.7 the field recedes in a spiral; 5.7–7.15 a white dot swells into a blob and becomes the
/// mark while its orbits draw themselves; 7.5–9.2 the end card comes back; 9.2–11 rest.
abstract final class CosmicMotion {
  static const loop = 11.0;

  /// Reduced motion shows the end card at this time.
  static const restTime = 9.6;

  static double seg(double t, double a, double b) =>
      math.min(1, math.max(0, (t - a) / (b - a)));

  static double _c(double v) => math.min(1, math.max(0, v));

  static double easeInOut(double v) {
    final u = _c(v);
    return u < .5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;
  }

  static double easeOut(double v) => 1 - math.pow(1 - _c(v), 3).toDouble();

  static double easeIn(double v) {
    final u = _c(v);
    return u * u * u;
  }

  static double easeOutBack(double v, [double s = 1.6]) {
    final u = _c(v) - 1;
    return 1 + u * u * ((s + 1) * u + s);
  }

  static double mix(double a, double b, double k) => a + (b - a) * k;

  static double smoothstep(double u) => u * u * (3 - 2 * u);

  /// 1 on the end card, 0 while it is away: out over [a, b], back in over [c, d].
  static double card(
    double t,
    double a,
    double b,
    double c,
    double d, {
    double Function(double) out = easeInOut,
    double Function(double) back = easeInOut,
  }) {
    if (t < c) return 1 - out(seg(t, a, b));
    return back(seg(t, c, d));
  }

  // MARK: fly-through

  static double camera(double t) {
    final tf = t - 1.9;
    if (tf < 2.2) return 4.2 * tf;
    final s = math.min(tf - 2.2, 1.4);
    return 9.24 + 4.2 * (s - s * s / 2.8);
  }

  static double recede(double t) => easeInOut(seg(t, 4.1, 5.5));

  static double roll(double t) => .32 * (t - 1.9) + 4.2 * recede(t);

  // MARK: touch

  /// A screen width of horizontal drag scrubs this many seconds.
  static const scrubSpan = 5.0;

  /// A tap skips to the end card at this time.
  static const skipTo = 9.3;

  /// Seconds the film holds after the finger lifts, then how long it runs to the nearest rest.
  static const hold = 2.0, settle = .8;

  /// The film time [elapsed] s after a release at [held] (Swift's `time(_:)` after `releasedAt`).
  static double released(double held, double elapsed, bool autoPlay) {
    if (elapsed < hold) return held;
    if (elapsed < hold + settle) {
      final target = held >= 6 ? loop : 0.0;
      return held + (target - held) * easeInOut((elapsed - hold) / settle);
    }
    return autoPlay ? (elapsed - hold - settle) % loop : 0;
  }

  /// How much of the finger's steer is left [elapsed] s after the release.
  static double steerLeft(double elapsed) =>
      elapsed < hold ? 1 : 1 - easeInOut((elapsed - hold) / settle);
}
