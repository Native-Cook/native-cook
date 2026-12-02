import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// The Morphing Title Menu's loop (Swift `MorphingTitleMenuMotion`, loop 6 s):
///   0.00        rest on "Queue", popover closed
///   0.60        the title is tapped: the popover springs open from under it
///               (response 0.42 s, damping 0.64; scale 0.45 -> 1 from its top-left corner, blur 10 -> 0)
///   1.45        "Favorites" is tapped: the highlight pill and its check slide down (spring 0.32 / 0.78)
///   1.68        the popover shrinks back into the title (ease-in, 0.2 s)
///   1.80        the title morphs "Queue" -> "Faves" (0.63 s); the list cross-fades (0.35 s, ease-out)
///   2.43-3.60   rest on "Faves"
///   3.60        open; 4.45 pick "Queue"; 4.68 close; 4.80 the title morphs back
///   5.43-6.00   rest on "Queue"
abstract final class MorphingTitleMenuMotion {
  static const loop = 6.0;
  static const half = 3.0;
  static const openAt = .6;
  static const pickAt = 1.45;

  /// From a pick to the popover closing, and from closing to the title morph.
  static const closeAfterPick = .23;
  static const commitAfterClose = .12;

  /// Wait after the last touch before the loop takes over again.
  static const userHold = 2.0;

  static final openStiffness = springStiffness(.42);
  static const openDamping = .64;
  static final highlightStiffness = springStiffness(.32);
  static const highlightDamping = .78;
  static const closeFor = .2;
  static const contentFor = .35;
}

/// The per-letter morph of the title (Swift `MorphingTitleMenuMorph`).
abstract final class MorphingTitleMenuMorph {
  /// Delay between one letter slot and the next, left to right.
  static const stagger = .06;

  /// An old letter sinks out over this long.
  static const outDuration = .28;

  /// A new letter starts this long after the old letter of its slot, and lands over [inDuration].
  static const inDelay = .05;
  static const inDuration = .34;

  /// How far a letter travels, how small it gets and how much it blurs, in units of the font size.
  static const drop = .48;
  static const minScale = .55;
  static const blur = .09;

  /// Under reduced motion the words only cross-fade, over this long.
  static const fade = .25;

  static double duration(int slots) =>
      (math.max(slots, 1) - 1) * stagger +
      math.max(outDuration, inDelay + inDuration);

  static double clamp(double x) => math.min(1, math.max(0, x));

  static double easeInOutCubic(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

  /// The old letter of a slot, [p] from 0 (in place) to 1 (gone): written into [out] as
  /// (dy, scale, blur, opacity).
  static void outPose(double p, double size, List<double> out) {
    final e = p * p;
    out[0] = drop * size * e;
    out[1] = 1 - (1 - minScale) * e;
    out[2] = blur * size * p;
    out[3] = 1 - p;
  }

  /// The new letter of a slot, [q] from 0 (above, small, blurred) to 1 (landed).
  static void inPose(double q, double size, List<double> out) {
    final e = 1 - math.pow(1 - q, 3);
    final soft = 1 - (1 - q) * (1 - q);
    out[0] = -drop * size * (1 - e);
    out[1] = minScale + (1 - minScale) * e;
    out[2] = blur * size * (1 - soft);
    out[3] = math.min(1, q * 2);
  }
}

/// SwiftUI's `.easeIn` / `.easeOut` timing curves.
const mtmEaseIn = Cubic(.42, 0, 1, 1);
const mtmEaseOut = Cubic(0, 0, .58, 1);
