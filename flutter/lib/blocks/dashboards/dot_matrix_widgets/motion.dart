import 'dart:math' as math;

/// The 8 s film of Dot Matrix Widgets: the tiles fold away last first, then pop back one by one,
/// while the calendar's streak goes dark and lights day by day.
abstract final class DotMatrixWidgetsMotion {
  static const double loop = 8;

  /// Tile order: 0 calendar, 1 weather, 2...5 icons, 6 map.
  static const tiles = 7;

  /// How far tile [n] is shown at loop time [t] (1 = in place; overshoots past 1 on the way in).
  static double shown(int n, double t) {
    final exitStart = 1 + (6 - n) * .08;
    final away = ((t - exitStart) / .4).clamp(0.0, 1.0);
    if (t < 1.9) return 1 - away * away * away;
    final entrance = ((t - 2.3 - n * .42) / .6).clamp(0.0, 1.0);
    final e = entrance - 1;
    return 1 + 2.6 * e * e * e + 1.6 * e * e;
  }

  /// The calendar dot colour of [day] at loop time [t].
  static int dayColour(int day, double t) {
    if (day >= 12 && day <= 14) {
      final dark =
          (t >= 1 && t < 2.3) || (t >= 2.3 && t < 2.7 + (day - 12) * .2);
      return dark ? 0x2E2E33 : 0x43D86B;
    }
    if (day == 15) return t >= 2.3 && t < 3.5 ? 0x2E2E33 : 0xFF3B4E;
    return 0x2E2E33;
  }

  /// How much of the held tilt is left [sinceRelease] seconds after the finger lifted.
  static double tiltLeft(double sinceRelease) =>
      math.exp(-6 * sinceRelease.clamp(0.0, 2.0));

  /// The held tilt in degrees for a drag of ([dx], [dy]) points: (x rotation, y rotation).
  static (double, double) heldTilt(double dx, double dy) =>
      ((-dy * .08).clamp(-14.0, 14.0), (dx * .08).clamp(-14.0, 14.0));
}
