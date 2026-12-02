import 'dart:math' as math;

/// Stream Fade Answer: the clocks.
///
/// The stream clock S (seconds) is the only thing the answer depends on: every word, row and the chip has a start
/// time on it and is a pure function of S. S < 0 is "nothing yet", S >= end is the finished answer.
///
/// The loop clock t (10 s) maps to S:
///   0.00 - 0.70   rest: the finished answer (S = end).
///   0.70 - 1.00   the answer fades out (ease-in), the question stays.
///   0.90 - 1.50   the thread scrolls back so the question sits where a new turn starts.
///   1.25 - 2.60   "thinking": one grey line with a light band sweeping across it twice (0.7 s a sweep).
///   2.60 - 8.14   the stream: S = t - 2.6, linear. Words arrive 28 ms apart on average.
///   8.14 - 10.0   rest with the finished answer; t = 10 is t = 0.
abstract final class StreamFadeAnswerMotion {
  static const loop = 10.0;

  static const holdEnd = 0.7;
  static const fadeEnd = 1.0;
  static const scrollBackA = 0.9;
  static const scrollBackB = 1.5;
  static const thinkA = 1.25;
  static const thinkIn = 0.2;
  static const streamAt = 2.6;
  static const thinkOut = 0.25;
  static const thinkSweep = 0.7;

  /// A word: 28 ms after the one before on average, 0.42 s to arrive from 6 pt below and a 4 pt blur.
  static const wordGap = 0.028;
  static const wordRate = 1 / wordGap;
  static const wordDur = 0.42;
  static const wordRise = 6.0;
  static const wordBlur = 4.0;

  /// The newest line fades toward the front of the stream over this many points.
  static const feather = 96.0;

  static const blockPause = 0.28;
  static const rowGap = 0.34;
  static const rowDur = 0.46;
  static const rowRise = 10.0;
  static const lineDur = 0.4;
  static const chipDur = 0.36;
  static const chipCount = 0.7;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double easeOutQuad(double x) => 1 - (1 - x) * (1 - x);
  static double easeInQuad(double x) => x * x;
  static double easeInOutCubic(double x) =>
      x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// When each of [count] words starts, in seconds from the first: each gap is 0.4-1.6 x the mean (seeded).
  static List<double> wordStarts(
    int count, {
    required double rate,
    required double seed,
  }) {
    final out = <double>[];
    var at = 0.0;
    for (var i = 0; i < count; i++) {
      out.add(at);
      at += (0.4 + 1.2 * hash(i * 1.37 + seed * 17.1 + 3)) / rate;
    }
    return out;
  }

  /// S for the self-playing loop at loop time t; [end] is the S of the finished answer.
  static double stream(double t, double end) =>
      t < fadeEnd ? end : t - streamAt;

  /// Opacity of the whole answer in the loop: it fades out before the next turn.
  static double answerAlpha(double t) =>
      t < fadeEnd ? 1 - easeInQuad(seg(t, holdEnd, fadeEnd)) : 1;

  /// The thinking line in the loop: opacity, and the band's position 0...1 across the line.
  static (double, double) thinking(double t) {
    final alpha =
        seg(t, thinkA, thinkA + thinkIn) *
        (1 - seg(t, streamAt - thinkOut, streamAt));
    final u = (t - thinkA) / thinkSweep;
    return (
      alpha,
      easeInOutCubic(clamp01(u - math.max(0.0, u).floorToDouble())),
    );
  }

  /// Rubber band past the ends of the stream while scrubbing: `over` seconds become fewer.
  static double rubber(double over) => (over * 0.55) / (1 + over.abs() / 0.6);
}
