import 'dart:math' as math;

/// The scripted scroll and the reading front as pure functions (Swift's `ScrollReadHighlightMotion`).
abstract final class ScrollReadHighlightMotion {
  static const loop = 10.0;
  static const resumeAfter = 2.0;
  static const returnSeconds = 1.1;

  /// Three flicks, each to a share of the article's scroll range.
  static const flickStart = [1.0, 2.7, 4.4];
  static const flickEnd = [2.6, 4.3, 6.2];
  static const flickTo = [0.2, 0.42, 0.62];
  static const scriptReturnStart = 7.0, scriptReturnEnd = 8.6;

  /// A word takes this many words of travel to ink in: the soft leading edge.
  static const fadeWords = 4.0;
  static const wordsPerMinute = 140.0;

  static double seg(double t, double a, double b) =>
      math.min(math.max((t - a) / (b - a), 0.0), 1.0);
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double easeOutCubic(double k) => 1 - math.pow(1 - k, 3).toDouble();
  static double easeInOutCubic(double k) =>
      k < 0.5 ? 4 * k * k * k : 1 - math.pow(-2 * k + 2, 3) / 2;

  /// Share of the scroll range (0..1) at loop time t.
  static double scriptAt(double t) {
    var at = 0.0;
    for (var i = 0; i < 3; i++) {
      at = mix(
        at,
        flickTo[i],
        easeOutCubic(seg(t, flickStart[i], flickEnd[i])),
      );
    }
    return at *
        (1 - easeInOutCubic(seg(t, scriptReturnStart, scriptReturnEnd)));
  }

  static double ghostOpacityAt(double t) {
    var opacity = 0.0;
    for (final s in flickStart) {
      opacity = math.max(
        opacity,
        seg(t, s - 0.2, s - 0.04) * (1 - seg(t, s + 0.34, s + 0.5)),
      );
    }
    return opacity;
  }

  /// The ghost finger's travel, 0 (low on the screen) to 1 (high), during each flick.
  static double ghostTravelAt(double t) {
    var travel = 0.0;
    for (final s in flickStart) {
      if (t >= s - 0.2 && t <= s + 0.5) {
        travel = easeOutCubic(seg(t, s, s + 0.4));
      }
    }
    return travel;
  }

  /// Index of the last line whose top is at or above y, or -1.
  static int lineAt(double y, List<double> tops) {
    var low = 0, high = tops.length - 1, found = -1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      if (tops[middle] <= y) {
        found = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return found;
  }

  static double wordInk(double front, int word) {
    final k = math.min(math.max((front - word) / fadeWords, 0.0), 1.0);
    return k * k * (3 - 2 * k);
  }
}
