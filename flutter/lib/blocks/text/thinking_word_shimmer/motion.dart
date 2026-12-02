import 'dart:math' as math;

/// Every word gets a 2 s slot; times are from the start of the slot, when the word has just landed:
///   0.00-0.15  at rest, dots pulsing (each dot 1 s around, 0.9 rad behind the one before)
///   0.15-1.15  a white band 0.6 of the word wide crosses it, left to right (ease-in-out); outside
///              the band the word is at 50% white
///   1.45-1.80  the word lifts 14 pt, blurs to 6 pt and fades (ease-in)
///   1.60-2.00  the next word rises 14 pt into place, sharpening and fading in (ease-out)
/// The loop is the five words, 10 s; the ambient glows drift on the same period.
abstract final class ThinkingWordShimmerMotion {
  static const slot = 2.0;
  static const sweepAt = .15;
  static const sweepFor = 1.0;
  static const switchAt = 1.45;
  static const exitFor = .35;
  static const enterDelay = .15;
  static const enterFor = .4;
  static const landed = enterDelay + enterFor;
  static const travel = 14.0;
  static const blur = 6.0;
  static const base = .5;
  static const dotPeriod = 1.0;
  static const dotLag = .9;
  static const userHold = 2.0;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double easeInOut(double t) => t * t * (3 - 2 * t);
  static double easeIn(double t) => t * t;
  static double easeOut(double t) => 1 - (1 - t) * (1 - t);

  /// The bright band's centre in units of the word's width, [s] seconds into its slot.
  static double band(double s) {
    final t = s.remainder(slot);
    return -.35 + 1.7 * easeInOut(clamp((t - sweepAt) / sweepFor));
  }

  /// A dot's opacity, [s] seconds into the word's slot.
  static double dot(int k, double s) =>
      .3 + .7 * (.5 + .5 * math.sin(2 * math.pi * s / dotPeriod - k * dotLag));

  /// The words on screen at loop time [t] of the autoplay loop: (current, previous, seconds since
  /// the change to current began).
  static (int, int, double) atLoop(double t, int count) {
    final k = (t / slot).floor();
    final s = t - k * slot;
    if (s < switchAt) return (k % count, (k + count - 1) % count, s + landed);
    return ((k + 1) % count, k % count, s - switchAt);
  }
}
