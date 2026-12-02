import '../../../shared/paint_kit.dart';

/// Timing of Apex Review Relief: the circuit lifts into its relief and settles back once a loop.
abstract final class ApexReviewReliefMotion {
  static const loop = 8.0;

  /// The pose shown under Reduce Motion: the relief partly lifted.
  static const reducedPose = .7;

  /// Seconds a released relief holds its pose, then the ease back to rest.
  static const hold = 2.0, settle = .45;

  /// Points of horizontal drag for the whole lift.
  static const dragSpan = 150.0;

  /// The loop's pose at [t]: lifts from 1.4 s over 1.6 s, lowers from 4.8 s.
  static double pose(double t) =>
      smoothstep((t - 1.4) / 1.6) * (1 - smoothstep((t - 4.8) / 1.6));

  /// A released pose [since] seconds after the finger let go.
  static double released(double manual, double since) =>
      manual * (1 - smoothstep((since - hold) / settle));
}
