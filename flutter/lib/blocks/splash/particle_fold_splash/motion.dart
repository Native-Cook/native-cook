/// The film of Swift's `ParticleFoldSplash`: every value a pure function of loop time t (0...8 s).
abstract final class ParticleFoldMotion {
  static const loop = 8.0;

  /// The frame Reduce Motion holds (and a tap selects): the cube folded and turning.
  static const reducedTime = 4.8;

  /// Dragging maps the finger's x across the screen to 0...[scrubSpan] seconds.
  static const scrubSpan = 7.4;

  /// A release that moved less than this (pt, horizontally) is a tap.
  static const tapSlop = 8.0;

  /// After a release the frame holds for [hold] s, then eases back to 0 over [settle] s.
  static const hold = 2.0, settle = .6;

  /// The flat grid's points sit [pitch] pt apart; the cube's half edge is [half] pt.
  static const pitch = 8.0, half = 68.0;

  /// Perspective distance and the projection centre.
  static const distance = 400.0, cx = 196.5, cy = 350.0;

  static double smooth(double x) {
    final u = x < 0 ? 0.0 : (x > 1 ? 1.0 : x);
    return u * u * (3 - 2 * u);
  }

  /// The time shown [elapsed] s after a release that held [held].
  static double released(double held, double elapsed) {
    if (elapsed < hold) return held;
    return held * (1 - smooth((elapsed - hold) / settle));
  }

  /// 0 = flat grid, 1 = cube.
  static double fold(double t) =>
      smooth((t - .6) / 2) * (1 - smooth((t - 5) / 2.4));

  /// One full turn of the cube, 2.6...7.4 s.
  static double turn(double t) =>
      smooth((t - 2.6) / 4.8) * 3.141592653589793 * 2;
}
