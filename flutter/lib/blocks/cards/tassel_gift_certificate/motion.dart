import '../../../shared/paint_kit.dart';

/// Timing of Tassel Gift Certificate: the tassel fans out and falls back once a loop.
abstract final class TasselGiftCertificateMotion {
  static const loop = 8.0;

  /// The pose under Reduce Motion: the tassel fanned.
  static const reducedPose = 1.0;

  /// Seconds a released tassel holds its pose, then the ease back to rest.
  static const hold = 2.0, settle = .45;

  /// Points of sideways drag for the whole fan (times the design scale).
  static const dragSpan = 180.0;

  /// The press of the button: scale and opacity eased over [press] seconds.
  static const press = .13;

  /// The loop's pose at [t]: fans from 1.4 s over 1.8 s, falls back from 4.8 s.
  static double pose(double t) =>
      smoothstep((t - 1.4) / 1.8) * (1 - smoothstep((t - 4.8) / 1.8));

  /// A released fan [since] seconds after the finger let go.
  static double released(double manual, double since) =>
      manual * (1 - smoothstep((since - hold) / settle));
}
