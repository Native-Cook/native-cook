import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// One sung word: seconds into its line's slot when the fill starts and ends.
class KaraokeLyricsHighlightWord {
  const KaraokeLyricsHighlightWord(
    this.text,
    this.start,
    this.end, {
    this.held = false,
  });
  final String text;
  final double start, end;

  /// A held note: its letters wave while it fills.
  final bool held;
}

typedef _W = KaraokeLyricsHighlightWord;

/// The invented song (Swift's KaraokeLyricsHighlightSong): its chorus, four lines that repeat.
abstract final class KaraokeLyricsHighlightSong {
  static const title = 'Paper Satellites';
  static const artist = 'Lumen Fair';

  /// The chorus starts 1:12 into a 3:43 song.
  static const chorusAt = 72.0;
  static const length = 223.0;

  static const chorus = [
    [
      _W('We', .15, .40),
      _W('fold', .40, .70),
      _W('the', .70, .88),
      _W('night', .88, 1.25),
      _W('into', 1.25, 1.52),
      _W('paper', 1.52, 2.0),
    ],
    [
      _W('and', .15, .33),
      _W('throw', .33, .68),
      _W('it', .68, .82),
      _W('past', .82, 1.10),
      _W('the', 1.10, 1.25),
      _W('streetlights', 1.25, 2.0),
    ],
    [
      _W('Ohhh,', .10, 1.05, held: true),
      _W("we're", 1.05, 1.30),
      _W('paper', 1.30, 1.62),
      _W('satellites', 1.62, 2.05),
    ],
    [
      _W('still', .15, .42),
      _W('circling,', .42, .98),
      _W('still', 1.00, 1.30),
      _W('bright', 1.30, 2.0),
    ],
  ];
}

/// The pure timeline (Swift's KaraokeLyricsHighlightTimeline). Every line gets a 2.5 s slot: its
/// words fill between 0.1 and 2.05 s, and at 1.95 s the list starts scrolling to the next line,
/// reaching it at 2.5 s along an ease-out-back. Four slots make the 10 s loop, one chorus further down.
abstract final class KaraokeLyricsHighlightTimeline {
  static const slot = 2.5;
  static const lines = 4;
  static const loop = 10.0;
  static const scrollStart = 1.95;

  /// The playhead glides from the end of the chorus back to its start over the last 0.5 s.
  static const rewind = .5;

  /// Where the list is, in lines from the loop's first line, [e] seconds into the loop.
  static double scroll(double e) {
    final k = math.min((lines - 1).toDouble(), (e / slot).floorToDouble());
    final within = e - k * slot;
    return k +
        easeOutBack(math.max(0, (within - scrollStart) / (slot - scrollStart)));
  }

  /// The line being sung and how far into its slot.
  static (int, double) singing(double e) {
    final k = math.min(lines - 1, e ~/ slot);
    return (k, e - k * slot);
  }

  /// How much of a word is filled when its line is [tau] seconds into its slot.
  static double fill(KaraokeLyricsHighlightWord w, double tau) =>
      ((tau - w.start) / (w.end - w.start)).clamp(0.0, 1.0);

  /// How much a word is lifted (0…1): in over 0.12 s as it starts, out over 0.2 s as it ends.
  static double lift(KaraokeLyricsHighlightWord w, double tau) =>
      smoothstep(w.start, w.start + .12, tau) *
      (1 - smoothstep(w.end - .05, w.end + .15, tau));

  /// The song time in seconds shown by the scrubber.
  static double playhead(double e) {
    const end = KaraokeLyricsHighlightSong.chorusAt + loop - rewind;
    if (e < loop - rewind) return KaraokeLyricsHighlightSong.chorusAt + e;
    return end +
        (KaraokeLyricsHighlightSong.chorusAt - end) *
            easeInOut((e - (loop - rewind)) / rewind);
  }

  static double easeOutBack(double t) {
    const c1 = 1.2, c3 = c1 + 1;
    final u = t.clamp(0.0, 1.0) - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }

  static double easeInOut(double t) {
    final x = t.clamp(0.0, 1.0);
    return x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  static double smoothstep(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// Each line's look by its distance from the focus, d = line − scroll (negative: already sung).
  static double sungAlpha(double d) => d >= 0 ? 1 : 1 - .75 * math.min(1, -d);
  static double unsungAlpha(double d) =>
      d <= 0 ? .35 : .35 - .1 * math.min(d, 2);
  static double blur(double d) =>
      d < 0 ? 2.5 * math.min(1, -d) : 1.5 * math.min(d, 2);
}

/// One word placed on its line.
class KaraokeLyricsHighlightPlaced {
  KaraokeLyricsHighlightPlaced(
    this.word,
    this.x,
    this.row,
    this.width,
    this.letters,
  );
  final KaraokeLyricsHighlightWord word;
  final double x, width;
  final int row;

  /// Each letter's offset from the word's left edge.
  final List<double> letters;
}

class KaraokeLyricsHighlightLine {
  KaraokeLyricsHighlightLine(this.words, this.height);
  final List<KaraokeLyricsHighlightPlaced> words;
  final double height;
}

/// The chorus laid out for a width: lines wrapped into rows by measured advances (no kerning).
class KaraokeLyricsHighlightLayout {
  static const size = 32.0;
  static const rowHeight = 38.0;
  static const gap = 22.0;
  static const margin = 24.0;
  static const family = 'KaraokeLyricsHighlightPoppinsBold';

  static TextStyle style(double size, Color color) =>
      TextStyle(fontFamily: family, fontSize: size, color: color);

  /// The advance of one character at [size] with kerning off.
  static double advance(String ch, double size) {
    TextPainter p(String s) => TextPainter(
      text: TextSpan(
        text: s,
        style: style(size, const Color(0xFF000000)).copyWith(
          fontFeatures: const [
            FontFeature.disable('kern'),
            FontFeature.disable('liga'),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final bar = p('|'), both = p('$ch|');
    final w = both.width - bar.width;
    bar.dispose();
    both.dispose();
    return w;
  }

  KaraokeLyricsHighlightLayout(double width) {
    final maxWidth = width - 2 * margin;
    final cache = <String, double>{};
    double adv(String ch) => cache[ch] ??= advance(ch, size);
    final space = adv(' ');
    for (final words in KaraokeLyricsHighlightSong.chorus) {
      final placed = <KaraokeLyricsHighlightPlaced>[];
      var x = 0.0;
      var row = 0;
      for (final w in words) {
        final letters = <double>[];
        var ww = 0.0;
        for (final ch in w.text.split('')) {
          letters.add(ww);
          ww += adv(ch);
        }
        if (x > 0 && x + ww > maxWidth) {
          row++;
          x = 0;
        }
        placed.add(
          KaraokeLyricsHighlightPlaced(w, margin + x, row, ww, letters),
        );
        x += ww + space;
      }
      lines.add(KaraokeLyricsHighlightLine(placed, (row + 1) * rowHeight));
    }
    var y = 0.0;
    for (final l in lines) {
      prefix.add(y);
      y += l.height + gap;
    }
    cycle = y;
  }

  final lines = <KaraokeLyricsHighlightLine>[];

  /// Top of each chorus line within one chorus, and the height of one whole chorus.
  final prefix = <double>[];
  late final double cycle;

  KaraokeLyricsHighlightLine line(int i) =>
      lines[((i % lines.length) + lines.length) % lines.length];

  /// Top of absolute line i, from the top of line 0.
  double top(int i) {
    final n = lines.length;
    final c = (i / n).floor();
    return c * cycle + prefix[i - c * n];
  }

  /// The scroll offset in points for a scroll position in lines.
  double offset(double s) {
    final i = s.floor();
    return top(i) + (s - i) * (line(i).height + gap);
  }

  /// The scroll position in lines for an offset in points.
  double position(double y) {
    final n = lines.length;
    final c = (y / cycle).floorToDouble();
    var r = y - c * cycle;
    for (var k = 0; k < n; k++) {
      final step = lines[k].height + gap;
      if (r < step || k == n - 1) return c * n + k + math.min(1, r / step);
      r -= step;
    }
    return c * n;
  }
}
