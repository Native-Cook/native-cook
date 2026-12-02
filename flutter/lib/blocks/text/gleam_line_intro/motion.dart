import 'dart:math' as math;

/// One beat's times in the loop.
class GleamLineIntroBeat {
  const GleamLineIntroBeat({
    required this.reveal,
    required this.hold,
    required this.lineStarts,
    required this.stagger,
    required this.fades,
    required this.fadeSpan,
  });

  /// When its first word starts, and the latest loop time that still shows it whole.
  final double reveal, hold;

  /// When each line starts, and the gap between its words.
  final List<double> lineStarts;
  final double stagger;

  /// When each line fades, and over how long; the last beat fades at 1.2 of the next loop.
  final List<double> fades;
  final double fadeSpan;
}

/// A word's look at one loop time: opacity, blur (sigma), vertical drift and gleam.
class GleamLineIntroLook {
  double alpha = 0, blur = 0, dy = 0, gleam = 0;

  void clear() => alpha = blur = dy = gleam = 0;
}

/// The chrome at one loop time: the segments' fills, the hint's and the pill's opacity.
class GleamLineIntroChrome {
  final fills = [0.0, 0.0, 0.0];
  double hint = 0, pill = 0;
}

/// The 10 s loop starts and ends on the last beat, fully shown. 0 … 1.2 rest; 1.2 … 1.8 that
/// beat and the pill fade out; beat 1 word by word from 1.9 (every 0.16 s), out at 4.9; beat 2's
/// three lines at 5.5, 6.3 and 7.1 (every 0.12 s), dimmed line by line from 7.9; beat 3 again from
/// 8.7 (every 0.09 s), the pill fading in from 9.3 to 9.8. A word arrives over 0.7 s: smoothstep
/// opacity, a 5 → 0 blur, a 7 pt rise and a gleam exp(−((p − 0.42) / 0.2)²).
abstract final class GleamLineIntroMotion {
  static const loop = 10.0;
  static const fontSize = 26.0;
  static const wordSpan = .7;

  /// A tap's cross-fade, the quiet time before the last beat comes back, and its arrival.
  static const swap = .35;
  static const quiet = 2.0;
  static const comeBack = 1.7;

  static const settled = 0xD8D2C8;
  static const hintInk = 0x8A857D;

  static const beats = [
    GleamLineIntroBeat(
      reveal: 1.9,
      hold: 4.85,
      lineStarts: [1.9],
      stagger: .16,
      fades: [4.9],
      fadeSpan: .6,
    ),
    GleamLineIntroBeat(
      reveal: 5.5,
      hold: 7.85,
      lineStarts: [5.5, 6.3, 7.1],
      stagger: .12,
      fades: [7.9, 8.05, 8.2],
      fadeSpan: .45,
    ),
    GleamLineIntroBeat(
      reveal: 8.7,
      hold: 9.999,
      lineStarts: [8.7],
      stagger: .09,
      fades: [1.2],
      fadeSpan: .6,
    ),
  ];

  static double smoothstep(double a, double b, double x) {
    final t = math.min(1.0, math.max(0.0, (x - a) / (b - a)));
    return t * t * (3 - 2 * t);
  }

  static double easeOutCubic(double t) =>
      1 - math.pow(1 - math.min(1.0, math.max(0.0, t)), 3).toDouble();

  /// The beat after the one on screen at loop time [e].
  static int next(double e) {
    if (e < 1.2) return 0;
    if (e < 4.9) return 1;
    if (e < 8.7) return 2;
    return 0;
  }

  /// The beat on screen (or arriving) at loop time [e], for semantics.
  static int shown(double e) {
    if (e < 1.8) return 2;
    if (e < 5.5) return 0;
    if (e < 8.7) return 1;
    return 2;
  }

  /// Writes a word's look into [look]. A beat with one start counts its words through the beat
  /// ([index]); one with a start per line counts them through the line ([place]).
  static void look(
    GleamLineIntroLook look,
    int beat,
    int line,
    int index,
    int place,
    double e,
    bool reduced,
  ) {
    look.clear();
    final b = beats[beat];
    double s, f;
    if (b.lineStarts.length == 1) {
      s = b.lineStarts[0] + index * b.stagger;
      f = b.fades[0];
    } else {
      s =
          b.lineStarts[math.min(line, b.lineStarts.length - 1)] +
          place * b.stagger;
      f = b.fades[math.min(line, b.fades.length - 1)];
    }
    if (beat == 2) {
      // Whole at the start of the loop and fading at 1.2; later it arrives again.
      if (e < 5) {
        s -= loop;
      } else {
        f += loop;
      }
    }
    final p = (e - s) / wordSpan;
    if (p <= 0) return;
    look.alpha = smoothstep(0, .6, p);
    if (!reduced) {
      look.blur = 5 * (1 - easeOutCubic(math.min(1, p / .8)));
      look.dy = 7 * (1 - easeOutCubic(math.min(1, p)));
      if (p < 1.2) {
        final z = (p - .42) / .2;
        look.gleam = math.exp(-z * z);
      }
    }
    if (e >= f) {
      final q = (e - f) / b.fadeSpan;
      if (q >= 1) {
        look.clear();
        return;
      }
      final k = smoothstep(0, 1, q);
      look.alpha *= 1 - k;
      if (!reduced) {
        look.blur += 4 * q;
        look.dy -= 6 * k;
      }
    }
  }

  static void chrome(GleamLineIntroChrome c, double e) {
    final fills = c.fills;
    if (e < 1.2) {
      fills.fillRange(0, 3, 1);
    } else if (e < 1.8) {
      fills.fillRange(0, 3, 1 - smoothstep(1.2, 1.8, e));
    } else {
      fills[0] = ((e - 1.9) / 3.0).clamp(0.0, 1.0);
      fills[1] = ((e - 5.5) / 3.1).clamp(0.0, 1.0);
      fills[2] = ((e - 8.7) / 1.2).clamp(0.0, 1.0);
    }
    c.hint = smoothstep(1.6, 2.0, e) * (1 - smoothstep(8.6, 9.0, e));
    c.pill = e < 5 ? 1 - smoothstep(1.2, 1.6, e) : smoothstep(9.3, 9.8, e);
  }
}

/// The block's two Newsreader files.
abstract final class GleamLineIntroFont {
  static const regular = 'GleamLineIntroNewsreader';
  static const italic = 'GleamLineIntroNewsreaderItalic';
}
