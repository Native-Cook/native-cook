import '../../../shared/paint_kit.dart';

/// Timing of Pearl Jewel Drawer: the silver lid lifts off the tray and settles back once a loop.
abstract final class PearlJewelDrawerMotion {
  static const loop = 8.0;

  /// The pose under Reduce Motion: the lid open, the treasures shown.
  static const reducedPose = 1.0;

  /// Seconds a released lid holds its pose, then the ease back to rest.
  static const hold = 2.0, settle = .45;

  /// Points of upward drag for the whole lift (times the design scale).
  static const dragSpan = 180.0;

  /// The press of the button: scale and opacity eased over [press] seconds.
  static const press = .13;

  /// The loop's pose at [t]: lifts from 1.4 s over 1.8 s, lowers from 4.8 s.
  static double pose(double t) =>
      smoothstep((t - 1.4) / 1.8) * (1 - smoothstep((t - 4.8) / 1.8));

  /// A released pose [since] seconds after the finger let go.
  static double released(double manual, double since) =>
      manual * (1 - smoothstep((since - hold) / settle));
}
