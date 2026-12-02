import 'dart:math' as math;

/// The story's numbers and curves (Swift's `KineticStatsStory.M`, the mesh and the eases).
abstract final class KineticStatsStoryMotion {
  static const loop = 10.0;
  static const family = 'KineticStatsStoryInterTightBold';

  /// Inter Tight Bold's cap height per em (OS/2 sCapHeight 1490 / 2048).
  static const capPerEm = 1490 / 2048;
  static double capHeight(double size) => size * capPerEm;

  static const margin = 24.0;
  static const shift = 48.0;
  static const blur = 10.0;

  /// Where each card starts when it is reached with a tap, and where its bar runs.
  static const cards = [0.0, 1.55, 4.95];
  static const bars = [(0.0, 1.55), (1.55, 4.95), (4.95, 8.85)];
  static const drain = (8.85, .6);
  static const tapTime = .3;
  static const tapSlop = 10.0;
  static const fade = .3;

  static int cardAt(double s) =>
      s >= cards[2] && s < 9.2 ? 2 : (s >= cards[1] && s < cards[2] ? 1 : 0);

  /// How much of each card's palette the mesh shows.
  static (double, double, double) meshWeights(double s) {
    final c1 = smoothstep(1.5, 2.4, s) * (1 - smoothstep(4.9, 5.8, s));
    final c2 = smoothstep(4.9, 5.8, s) * (1 - smoothstep(8.8, 9.9, s));
    return (1 - c1 - c2, c1, c2);
  }

  /// Base colour then the five blobs, for the cover, the first card and the second card.
  static const palettes = [
    [0x0d2433, 0x1f8f7d, 0x2c5da8, 0x5fd39a, 0x081520, 0xb9772c],
    [0xff6a00, 0x25d98c, 0xffb300, 0xff4400, 0xff8a00, 0xffd34d],
    [0xff7400, 0xffc02e, 0xff5000, 0x38e0a0, 0xffa000, 0xffe58a],
  ];

  /// Centre (fractions of the screen), swing, frequency (turns per loop), phase and radius (fraction
  /// of the longer side): x, y, ax, ay, fx, fy, px, py, r.
  static const blobs = [
    [.15, .22, .25, .08, 1.0, 2.0, 0.0, 1.1, .42],
    [.85, .35, .20, .12, 1.0, 1.0, 2.1, 0.4, .48],
    [.35, .75, .30, .10, 2.0, 1.0, 4.0, 2.6, .5],
    [.90, .90, .15, .08, 1.0, 2.0, 1.3, 3.7, .4],
    [.45, .05, .30, .06, 1.0, 1.0, 5.2, 0.9, .35],
  ];

  static double clamp(double x) => x.clamp(0.0, 1.0);
  static double easeOutCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
  static double easeInCubic(double t) => t * t * t;
  static double easeInOut(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  static double smoothstep(double a, double b, double x) {
    final t = clamp((x - a) / (b - a));
    return t * t * (3 - 2 * t);
  }

  /// `1284` as en_US groups it.
  static String grouped(int n) {
    final digits = n.abs().toString();
    final out = StringBuffer(n < 0 ? '-' : '');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }
}

typedef _M = KineticStatsStoryMotion;

/// An element's offset, opacity and blur (sigma, pt) during a transition.
class KineticStatsStoryLook {
  const KineticStatsStoryLook({this.dx = 0, this.alpha = 1, this.blur = 0});
  final double dx, alpha, blur;

  /// Comes in from the right, sharpening.
  static KineticStatsStoryLook enter(double s, double start, double duration) {
    final e = _M.easeOutCubic(_M.clamp((s - start) / duration));
    return KineticStatsStoryLook(
      dx: _M.shift * (1 - e),
      alpha: e,
      blur: _M.blur * (1 - e),
    );
  }

  /// Leaves to the left, blurring.
  static KineticStatsStoryLook leave(double s, double start, double duration) {
    final q = _M.clamp((s - start) / duration);
    final e = _M.easeInCubic(q);
    return KineticStatsStoryLook(
      dx: -_M.shift * e,
      alpha: 1 - q,
      blur: _M.blur * e,
    );
  }

  KineticStatsStoryLook then(KineticStatsStoryLook other) =>
      KineticStatsStoryLook(
        dx: dx + other.dx,
        alpha: alpha * other.alpha,
        blur: blur + other.blur,
      );
}
