import 'dart:math' as math;

/// The Liquid Fill Word's loop (Swift `LiquidFillWordMotion`), levels from 0 (bottom of the
/// descender) to 1 (top of the ascenders); 1.15 is brim-full and -0.08 empty:
///   0.0-2.0   full and resting: lime, with green blobs swirling near the top
///   2.0-4.0   drains (ease-in-out cubic), only the lime showing; the blobs fade out by 2.8
///   4.0-4.5   empty: only the faint glass of the letters
///   4.5-7.1   pours: salmon first (4.5 + 1.6 s), green behind it (4.8 + 1.8 s), lime last
///             (5.1 + 2.0 s); the blobs come back 6.4-7.6
///   7.1-8.0   full and resting again
/// The surfaces slosh harder while the level moves; the swirl's phase runs once around per loop.
abstract final class LiquidFillWordMotion {
  static const loop = 8.0;
  static const full = 1.15;
  static const empty = -.08;
  static const drainAt = 2.0;
  static const drainFor = 2.0;

  /// While draining, green and salmon sit this far under the lime, hidden.
  static const hidden = .25;

  /// While a finger sets the level, green and salmon ride this far above the lime.
  static const greenBand = .06;
  static const salmonBand = .12;

  /// Points of drag for the whole range.
  static const dragRange = 300.0;
  static const userHold = 2.0;
  static const settle = 1.2;

  /// The word's ink box per point of font size (CoreText's glyph outlines of "Liquid" in Paytone
  /// One): left of the pen, top above the baseline, width and height.
  static const inkLeft = .055,
      inkTop = .759,
      inkWidth = 3.149,
      inkHeight = .948;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double easeInOutCubic(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  static double level(double t, double start, double length) =>
      empty + (full - empty) * easeInOutCubic(clamp((t - start) / length));
  static double bump(double t, double a, double b) =>
      math.sin(math.pi * clamp((t - a) / (b - a)));

  /// The liquids [t] seconds into the loop, written into [out].
  static void liquid(double t, LiquidFillWordLiquid out) {
    out.slosh = .35 + .65 * (bump(t, 2.0, 4.3) + bump(t, 4.5, 7.6));
    out.blobs = t < 4.25
        ? 1 - easeInOutCubic(clamp((t - drainAt) / .8))
        : easeInOutCubic(clamp((t - 6.4) / 1.2));
    if (t < 4.25) {
      final l =
          full +
          (empty - full) * easeInOutCubic(clamp((t - drainAt) / drainFor));
      out
        ..lime = l
        ..green = l - hidden
        ..salmon = l - hidden;
      return;
    }
    out
      ..lime = level(t, 5.1, 2.0)
      ..green = level(t, 4.8, 1.8)
      ..salmon = level(t, 4.5, 1.6);
  }
}

/// The three levels, the blobs' strength and the slosh, reused between frames.
class LiquidFillWordLiquid {
  double lime = LiquidFillWordMotion.full;
  double green = LiquidFillWordMotion.full;
  double salmon = LiquidFillWordMotion.full;
  double blobs = 1;
  double slosh = .35;

  void rest() {
    lime = green = salmon = LiquidFillWordMotion.full;
    blobs = 1;
    slosh = .35;
  }
}
