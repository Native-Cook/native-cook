import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// One of the four copy blocks that rise into place (`Reveal`).
enum DaylightBlock { title, subtitle, button, note }

/// The numbers of the loop (Swift's `DaylightIconRevealScript`). Every function takes the loop
/// time `t` in seconds, so a frame is a pure function of `t`.
abstract final class DaylightMotion {
  /// One period of the loop in seconds.
  static const loop = 8.8;

  /// `EASE`: the strong ease-out of every reveal.
  static const easeCurve = Cubic(.23, 1, .32, 1);

  /// `SWEEP`: the light sweep across the icon.
  static const sweepCurve = Cubic(.77, 0, .175, 1);

  static double easeOut(double p) => ease(easeCurve, p);

  /// `IMAGE_SIZE`: the artwork's box in points before the plane transform.
  static const imageSize = 256.0;

  /// Where the icon's body sits inside the 1254 px artwork.
  static const bodyX = 82.0 / 1254;
  static const bodyY = 86.0 / 1254;
  static const bodyWidth = 1093.0 / 1254;
  static const bodyHeight = 1090.0 / 1254;

  /// `POSES`: t, horizontal extent, horizontal perspective, vertical perspective, top-centre Y,
  /// top-edge inclination, vertical extent, opacity.
  static const poses = <List<double>>[
    [0.35, 4, 0.15, -0.3, 0.66, -0.581, 1.2, 0],
    [0.4, 4, 0.15, -0.3, 0.66, -0.581, 1.2, 0.06],
    [0.5, 3.3, 0.15, -0.25, 0.6075, -0.4072, 0.95, 0.14],
    [0.75, 2.2, 0.15, -0.27, 0.467, -0.04, 0.65, 0.48],
    [1, 1.3, 0.15, -0.27, 0.407, 0.035, 0.45, 0.76],
    [1.2, 0.86, 0.14, -0.27, 0.352, 0.055, 0.35, 0.94],
    [1.3, 0.769814, 0.135696, -0.263308, 0.33301, 0.054257, 0.260944, 1],
    [1.4, 0.695834, 0.104908, -0.216638, 0.31571, 0.038729, 0.239891, 1],
    [1.5, 0.653934, 0.08079, -0.149138, 0.300033, 0.036785, 0.247728, 1],
    [1.6, 0.617184, 0.085426, -0.102367, 0.288539, 0.0336, 0.246882, 1],
    [1.7, 0.584664, 0.056244, -0.080393, 0.278003, 0.025165, 0.239353, 1],
    [1.8, 0.56726, 0.049661, -0.026634, 0.267928, 0.023277, 0.25257, 1],
    [2, 0.517074, 0.060975, -0.038964, 0.255785, 0.01578, 0.222516, 1],
    [2.2, 0.5037, 0, 0, 0.24573, 0, 0.23549, 1],
    [2.5, 0.48889, 0, 0, 0.23891, 0, 0.22867, 1],
    [2.7, 0.48889, 0, 0, 0.23891, 0, 0.22526, 1],
    [3, 0.48889, 0, 0, 0.23891, 0, 0.22526, 1],
    [3.3, 0.5037, 0, 0, 0.23891, 0, 0.23208, 1],
    [4, 0.5037, 0, 0, 0.24232, 0, 0.23208, 1],
  ];

  /// `HEADING_LIFT`: t, remaining lift of the headline (a fraction of its 0.32 start).
  static const headingLift = <List<double>>[
    [1.75, 0.32], [1.85, 0.29], [1.9, 0.24061], [2, 0.18089], [2.1, 0.1314], //
    [2.2, 0.09215], [2.3, 0.06143], [2.4, 0.03754], [2.5, 0.02048], //
    [2.6, 0.01024], [2.7, 0.00171], [2.9, -0.00683], [3.3, -0.00683], [4, 0],
  ];

  /// `BUTTON_LIFT`: the same for the Continue button (fraction of its 0.25 start).
  static const buttonLift = <List<double>>[
    [2.15, 0.25],
    [2.25, 0.165],
    [2.3, 0.13311],
    [2.4, 0.09215],
    [2.5, 0.06143], //
    [2.6, 0.03754],
    [2.7, 0.02048],
    [2.8, 0.01024],
    [2.9, 0],
    [3.1, -0.00683], //
    [3.5, -0.00683], [4, 0],
  ];

  /// `previewPhase`: any time folded into one period.
  static double previewPhase(double t) {
    if (!t.isFinite) return 0;
    final phase = t % loop;
    return phase < 0 ? phase + loop : phase;
  }

  /// `sampleChannel`: a monotone cubic Hermite curve through the keys of one column.
  static double sample(double t, List<List<double>> keys, int channel) {
    final last = keys.length - 1;
    if (t <= keys[0][0]) return keys[0][channel];
    if (t >= keys[last][0]) return keys[last][channel];
    var i = 0;
    while (keys[i + 1][0] < t) {
      i++;
    }
    final a = keys[i][0], b = keys[i + 1][0];
    final y0 = keys[i][channel], y1 = keys[i + 1][channel];
    final d = (y1 - y0) / (b - a);
    final before = i > 0
        ? (y0 - keys[i - 1][channel]) / (a - keys[i - 1][0])
        : 0.0;
    final after = i + 1 < last
        ? (keys[i + 2][channel] - y1) / (keys[i + 2][0] - b)
        : 0.0;
    final m0 = before * d > 0 ? 2 * before * d / (before + d) : 0.0;
    final m1 = after * d > 0 ? 2 * after * d / (after + d) : 0.0;
    final p = (t - a) / (b - a), p2 = p * p, p3 = p2 * p;
    return (2 * p3 - 3 * p2 + 1) * y0 +
        (p3 - 2 * p2 + p) * (b - a) * m0 +
        (-2 * p3 + 3 * p2) * y1 +
        (p3 - p2) * (b - a) * m1;
  }

  static double pose(double t, int channel) => sample(t, poses, channel);

  /// `imagePlane`: the projective transform of the 256 pt artwork box at time [t], written into
  /// [out] as a column-major 4x4 for `canvas.transform` (SwiftUI's `ProjectionTransform` fields).
  static void imagePlane(
    double t,
    double width,
    double height,
    Float64List out,
  ) {
    final a = pose(t, 1), g = pose(t, 2), h = pose(t, 3), y = pose(t, 4);
    final b = pose(t, 5), c = pose(t, 6);
    const ux = 1 / (imageSize * bodyWidth);
    const u0 = -bodyX / bodyWidth - .5;
    const vy = 1 / (imageSize * bodyHeight);
    const v0 = -bodyY / bodyHeight;
    final den = 1 + g * u0 + h * v0;
    out.fillRange(0, 16, 0);
    out[0] = width * (.5 * g + a) * ux / den; // m11
    out[1] = height * b * ux / den; // m12
    out[3] = g * ux / den; // m13
    out[4] = width * .5 * h * vy / den; // m21
    out[5] = height * c * vy / den; // m22
    out[7] = h * vy / den; // m23
    out[10] = 1;
    out[12] = width * ((.5 * g + a) * u0 + .5 * h * v0 + .5) / den; // m31
    out[13] = height * (y + b * u0 + c * v0) / den; // m32
    out[15] = 1; // m33
  }

  /// The icon's own alpha track; one under Reduce Motion.
  static double iconOpacity(double t, bool reduced) =>
      reduced ? 1 : pose(math.min(t, 4), 7);

  /// The time the icon's tracks are read at.
  static double iconTime(double t, bool reduced) =>
      reduced ? 4 : math.min(t, 4);

  /// `recede`: the settled icon leaves at the end of the loop, 4% smaller and out of focus.
  static (double opacity, double blur, double scale) recede(
    double t,
    bool reduced,
  ) {
    final p = reduced ? 0.0 : easeOut(segment(t, 7.45, 8.15));
    return (1 - p, p * 8, 1 - .04 * p);
  }

  /// `glint`: one sweep of light crosses the icon as it comes to rest.
  static (double opacity, double translateX) glint(double t, bool reduced) {
    final p = segment(t, 2.5, 3.4);
    return (
      reduced ? 0.0 : math.sin(p * math.pi),
      -110 + ease(sweepCurve, p) * 400,
    );
  }

  /// `glow`: the faint warm and cool light behind the icon.
  static double glow(double t, bool reduced) =>
      reduced ? .55 : .55 * segment(t, 1.4, 2.6) * (1 - segment(t, 7.45, 8.1));

  /// What `Reveal` does to a block at [t]: opacity, blur radius and vertical offset.
  static (double opacity, double blur, double dy) reveal(
    DaylightBlock block,
    double t,
    bool reduced,
    double distance,
  ) {
    final start = switch (block) {
      DaylightBlock.title => 1.75,
      DaylightBlock.subtitle => 1.8,
      DaylightBlock.button => 2.15,
      DaylightBlock.note => 3.25,
    };
    final progress = reduced ? 1.0 : easeOut(segment(t, start, start + .75));
    final back = reduced ? 0.0 : easeOut(segment(t, 7.2, 7.55));
    final remaining = switch (block) {
      DaylightBlock.title => sample(t, headingLift, 1) / .32,
      DaylightBlock.subtitle => sample(t - .1, headingLift, 1) / .32,
      DaylightBlock.button => sample(t, buttonLift, 1) / .25,
      DaylightBlock.note => 1 - progress,
    };
    final blur = reduced ? 0.0 : math.max(0.0, 1 - progress) * 6 + back * 4;
    return (
      progress * (1 - back),
      blur,
      reduced ? 0.0 : distance * remaining - back * 10,
    );
  }

  /// The button answers a touch only while it is on screen and settled: 2.25 s to 7.2 s.
  static bool isReady(double t, bool reduced) =>
      reduced || (t >= 2.25 && t < 7.2);

  /// What `SwapText` does [elapsed] seconds after its text changed: incoming alpha, its lift,
  /// outgoing alpha. [delay] is the text's own extra delay in seconds.
  static (double incoming, double lift, double outgoing) swap(
    double? elapsed,
    bool reduced,
    double delay,
  ) {
    if (elapsed == null) return (1, 0, 0);
    if (reduced) {
      final out = quadInOut(clamp01(elapsed / .12));
      final into = quadInOut(clamp01(elapsed / .18));
      return (into, 0, 1 - out);
    }
    final out = easeOut(clamp01(elapsed / .14));
    final into = easeOut(clamp01((elapsed - (.06 + delay)) / .26));
    return (into, 10 * (1 - into), 1 - out);
  }

  /// The seconds after which a swap has fully settled.
  static const swapDuration = .06 + .1 + .26;

  /// `Easing.inOut(Easing.quad)`.
  static double quadInOut(double p) =>
      p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
}

/// The words on screen; once Continue has been pressed they change.
abstract final class DaylightCopy {
  static String title(bool began) => began
      ? 'Make room for\nyour rhythm.'
      : 'Find your energy.\nFollow your rhythm.';

  static String subtitle(bool began) => began
      ? 'Daylight is ready. Begin with a quiet moment and notice how you feel.'
      : 'Meet Daylight, a gentle guide to the daily patterns that help you feel your best.';

  static String button(bool began) => began ? 'Replay welcome' : 'Continue';

  static String note(bool began) => began
      ? 'A fresh start, whenever you need one.'
      : 'By continuing you agree to the Terms and Conditions and confirm that you have read and understood the Privacy Notice. ›';
}
