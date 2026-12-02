import 'dart:math' as math;

import '../../../shared/paint_kit.dart';

/// Numbers and the film of Noodle Net Orbit (Swift `NoodleNetOrbit`).
/// 8 s: rest 0–0.6, inhale to 3, hold to 4.6, exhale to 7.2, rest to 8.
abstract final class NoodleNetOrbitMotion {
  static const double loop = 8;
  static const double inward = 64;
  static const double bulge = 12;
  static const double beadGap = 9;
  static const double restAngle = -math.pi / 2;

  /// Seconds after a release before the bead eases home, and that ease.
  static const double hold = 2;
  static const double returnDuration = .8;

  static const int background = 0x0D0B0A;
  static const int lift = 0x1E1915;
  static const int cream = 0xF3EDE4;
  static const int bead = 0xFF3B2F;
  static const int warm = 0xFF7A3D;

  static double cubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// The breathing circle's radius on a screen [width] wide.
  static double radius(double width) => math.min(width * .42, 166);

  /// The autoplay film at loop time [t] into [f] ([duration] = seconds since the loop began, for
  /// the weave's phase).
  static void film(NoodleFrame f, double t, double duration) {
    f.angle =
        restAngle + math.pi * (1 - math.cos(math.pi * segment(t, .6, 7.2)));
    final inhale = cubic(segment(t, .6, 3));
    final exhale = cubic(segment(t, 4.6, 7.2));
    final tremble =
        math.sin(segment(t, 3, 4.6) * math.pi) * math.sin(t * 19) * 3 / inward;
    f
      ..press = inhale * (1 - exhale) + tremble
      ..time = t
      ..phase = 4 * math.pi * duration / loop
      ..touching = false;
  }

  /// The bead held still at the top (reduced motion, or no autoplay before a touch).
  static void rest(NoodleFrame f) => f
    ..angle = restAngle
    ..press = 0
    ..time = 0
    ..phase = 0
    ..touching = false;
}

/// One frame of the block: where the bead is and how deep it pulls.
class NoodleFrame {
  double angle = NoodleNetOrbitMotion.restAngle;
  double press = 0;
  double time = 0;
  double phase = 0;
  bool touching = false;
}
