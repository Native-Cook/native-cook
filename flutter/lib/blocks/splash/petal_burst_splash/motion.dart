/// The film of Swift's `PetalBurstSplash`: every value a pure function of loop time t (0...8 s).
abstract final class PetalBurstMotion {
  static const loop = 8.0;

  /// The frame Reduce Motion holds (and a tap selects): the welcome fully open.
  static const reducedTime = 4.8;

  /// Dragging maps the finger's x across the screen to 0...[scrubSpan] seconds.
  static const scrubSpan = 7.4;

  /// A release that moved less than this (pt, horizontally) is a tap.
  static const tapSlop = 8.0;

  /// After a release the frame holds for [hold] s, then eases back to 0 over [settle] s.
  static const hold = 2.0, settle = .6;

  /// The flower's centre on the 393×852 canvas.
  static const cx = 196.5, cy = 426.0;

  static double smooth(double x) {
    final u = x < 0 ? 0.0 : (x > 1 ? 1.0 : x);
    return u * u * (3 - 2 * u);
  }

  /// The time shown [elapsed] s after a release that held [held].
  static double released(double held, double elapsed) {
    if (elapsed < hold) return held;
    return held * (1 - smooth((elapsed - hold) / settle));
  }

  /// The close, 5.8...7.4 s: 1 while open, 0 at rest.
  static double reset(double t) => 1 - smooth((t - 5.8) / 1.6);

  /// The flower blooms and turns 60 degrees, 0.6...2.0 s.
  static double bloom(double t) => smooth((t - .6) / 1.4) * reset(t);

  /// The aperture expands to fill the screen, 2.0...3.2 s.
  static double open(double t) => smooth((t - 2) / 1.2) * reset(t);

  /// The welcome fades in and rises 16 pt from 3.0 s, out from 5.8 s.
  static double reveal(double t) =>
      smooth((t - 3) / .6) * (1 - smooth((t - 5.8) / .5));

  /// The resting "FLORI" caption.
  static double caption(double t) => 1 - smooth((t - 1.2) / .5) * reset(t);

  /// The petal outline's radius.
  static double radius(double t) => (22 + 26 * bloom(t)) * (1 + 18 * open(t));
}
