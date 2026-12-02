import 'dart:math' as math;

/// Numbers and pure functions of time of Liquid Folder Year (Swift `LiquidFolderYear`).
abstract final class LiquidFolderMotion {
  /// One period of the film, in seconds.
  static const loop = 8.8;

  /// The year, held under reduced motion and at the end of a tap.
  static const year = 4.8;

  /// A tap plays from [tapStart] (or from where the film was, inside 1.1...4.6) to [year].
  static const tapStart = 1.1, tapLimit = 4.6, tapRate = 2.8461538461538463;

  /// A drag across the whole width moves the film by this many seconds (0...[dragSpan]).
  static const dragSpan = 5.2;

  /// Under this many points a release is a tap.
  static const tapSlop = 8.0;

  /// Held after a release, then the material settles over the next 0.6 s and the film restarts.
  static const hold = 2.0, settle = 2.6;

  /// The design canvas.
  static const width = 393.0, height = 852.0;

  static double ease(double value) {
    final u = value < 0 ? 0.0 : (value > 1 ? 1.0 : value);
    return u * u * (3 - 2 * u);
  }

  /// The Swift `hash`: fract(sin(x * 12.9898) * 43758.5453).
  static double hash(double x) {
    final v = math.sin(x * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// How strongly the selected material and shape show (1 = the film's own values); falls to 0
  /// between 2 and 2.6 s after a release so the folder comes back without rewinding the phases.
  static double recoveryAt(double sinceRelease) => sinceRelease < settle
      ? 1 - ease((sinceRelease - hold) / (settle - hold))
      : 1;

  /// The opacity of the 24 sparks around the mass.
  static double sparks(double t, double recovery) =>
      ease((t - 1.4) / .5) * (1 - ease((t - 4.6) / .5)) * recovery;
}
