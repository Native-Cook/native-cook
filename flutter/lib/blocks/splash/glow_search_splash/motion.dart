import 'dart:math' as math;

/// The loop of Glow Search Splash as pure functions of the loop time (Swift `GlowSearchSplashScene`).
abstract final class GlowSearchSplashMotion {
  static const loop = 12.0;
  static const restTime = 5.0;

  /// Where a tap jumps to: the next category's held moment.
  static const beats = [5.0, 6.6, 8.3, 10.0];

  static const words = ['anything', 'illustration', 'typography', '3D shapes'];

  /// When each word after the first starts to be erased.
  static const erases = [5.5, 7.2, 8.9];
  static const letter = 0.045;
  static const centerX = 196.5;
  static const pillWidth = 296.0;
  static const pillHeight = 54.0;
  static const pink = 0xFF4FD8, violet = 0xA855F7, cyan = 0x22D3EE;

  /// Seconds of drag across the screen's width.
  static const scrubSpan = 8.0;

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double ease(double v) {
    final u = clamp(v);
    return u * u * (3 - 2 * u);
  }

  static double easeOut(double v) {
    final u = clamp(v);
    final k = 1 - u;
    return 1 - k * k * k;
  }

  static double easeInOut(double v) {
    final u = clamp(v);
    if (u < .5) return 4 * u * u * u;
    final k = -2 * u + 2;
    return 1 - k * k * k / 2;
  }

  static double easeOutBack(double v) {
    final u = clamp(v) - 1;
    return 1 + 2.70158 * u * u * u + 1.70158 * u * u;
  }

  static double lerp(double a, double b, double u) => a + (b - a) * u;

  static String _prefix(String text, int count) =>
      text.substring(0, math.max(0, math.min(count, text.length)));

  /// The placeholder at time t, whether a letter is being typed or erased, and when the current pause began.
  static (String, bool, double) typed(double t) {
    if (t < 2.4) return ('', false, 0);
    if (t < 3.0)
      return (_prefix('Search', ((t - 2.4) / 0.1).toInt() + 1), true, 0);
    if (t < 3.75)
      return (
        'Search${_prefix(' anything', ((t - 3.0) / (0.75 / 9)).toInt() + 1)}',
        true,
        0,
      );
    var hold = 3.75;
    for (var k = 1; k <= 3; k++) {
      final e = erases[k - 1], previous = words[k - 1], next = words[k];
      if (t < e) return ('Search $previous', false, hold);
      if (t < e + 0.3) {
        return (
          'Search ${_prefix(previous, previous.length - ((t - e) / (0.3 / previous.length)).toInt() - 1)}',
          true,
          0,
        );
      }
      final typing = letter * next.length;
      if (t < e + 0.3 + typing)
        return (
          'Search ${_prefix(next, ((t - e - 0.3) / letter).toInt() + 1)}',
          true,
          0,
        );
      hold = e + 0.3 + typing;
    }
    if (t < 10.2) return ('Search 3D shapes', false, hold);
    if (t < 10.7)
      return (
        _prefix('Search 3D shapes', 16 - ((t - 10.2) / (0.5 / 16)).toInt() - 1),
        true,
        0,
      );
    return ('', false, 0);
  }

  static double caretAlpha(double t, bool active, double hold) {
    if (t < 1.1 || t >= 11.1) return 0;
    if (t < 2.0) return 1 - (ease((t - 1.40) / 0.05) - ease((t - 1.70) / 0.05));
    if (t < 2.4 || t >= 10.2 || active || hold == 0) return 1;
    final phase = (t - hold) % 1.0;
    return phase < 0.5
        ? 1 - ease((phase - 0.45) / 0.05)
        : ease((phase - 0.95) / 0.05);
  }

  /// 0 = caret, 1 = the open pill.
  static double pillOpen(double t) {
    if (t < 2.0 || t >= 11.05) return 0;
    if (t < 2.45) return easeOut((t - 2.0) / 0.45);
    if (t < 10.7) return 1;
    return 1 - easeInOut((t - 10.7) / 0.35);
  }

  static double streak(double t) =>
      ease((t - 2.0) / 0.18) * (1 - ease((t - 2.3) / 0.6)) +
      0.8 * ease((t - 10.7) / 0.15) * (1 - ease((t - 10.9) / 0.3));

  static double prism(double t) {
    var g = ease((t - 2.3) / 0.3) * (1 - ease((t - 3.6) / 0.45));
    for (var k = 1; k <= 3; k++) {
      final start = erases[k - 1] + 0.3, typing = letter * words[k].length;
      g +=
          0.55 *
          ease((t - start) / 0.15) *
          (1 - ease((t - start - typing) / 0.3));
    }
    return g;
  }

  /// 0 = the tag mark, 1 = the caret; scale is the swell before the squeeze.
  static (double, double) mark(double t) {
    if (t < 0.6) return (0, 1);
    if (t < 0.75) return (0, 1 + 0.07 * ease((t - 0.6) / 0.15));
    if (t < 1.1) {
      final u = (t - 0.75) / 0.35;
      return (easeInOut(u), 1 + 0.07 * (1 - ease(u)));
    }
    if (t < 11.1) return (1, 1);
    return (1 - easeOutBack((t - 11.1) / 0.4), 1);
  }

  /// The next beat after [from] (a tap).
  static double nextBeat(double from) {
    for (final b in beats) {
      if (b > from + 0.05) return b;
    }
    return beats[0];
  }
}

/// One card of the flow: its column, its place in the 393-wide design space and its size.
class GlowSearchSplashCard {
  const GlowSearchSplashCard(
    this.column,
    this.row,
    this.x,
    this.baseY,
    this.width,
    this.height,
  );
  final int column, row;
  final double x, baseY, width, height;

  static const radius = 20.0;

  /// Upward drift in points per second: the left column runs faster than the right (parallax).
  static const speeds = [44.0, 30.0];

  static const all = [
    GlowSearchSplashCard(0, 0, -26, 40, 150, 196),
    GlowSearchSplashCard(0, 1, 30, 360, 118, 150),
    GlowSearchSplashCard(0, 2, -14, 640, 144, 188),
    GlowSearchSplashCard(0, 3, 46, 960, 100, 132),
    GlowSearchSplashCard(0, 4, -30, 1210, 150, 196),
    GlowSearchSplashCard(0, 5, 24, 1530, 124, 162),
    GlowSearchSplashCard(1, 0, 262, 110, 146, 186),
    GlowSearchSplashCard(1, 1, 236, 420, 140, 182),
    GlowSearchSplashCard(1, 2, 290, 740, 118, 150),
    GlowSearchSplashCard(1, 3, 226, 1010, 150, 196),
    GlowSearchSplashCard(1, 4, 280, 1330, 104, 136),
    GlowSearchSplashCard(1, 5, 244, 1580, 146, 190),
  ];

  /// Which of a category's ten artworks this card shows.
  int get artIndex => (row * 2 + column) % 10;
}
