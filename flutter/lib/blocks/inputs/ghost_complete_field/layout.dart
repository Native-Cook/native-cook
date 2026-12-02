import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

class GhostCompleteFieldWord {
  const GhostCompleteFieldWord(this.a, this.b, this.x0, this.off);
  final int a, b;
  final double x0, off;
}

class GhostCompleteFieldRun {
  const GhostCompleteFieldRun(
    this.start,
    this.end,
    this.length,
    this.words,
    this.chipX,
    this.chipY,
  );
  final int start, end;
  final double length, chipX, chipY;
  final List<GhostCompleteFieldWord> words;
}

/// Measuring and wrapping. The field draws its own text, so it needs to know where every glyph
/// goes. The typed text and the suggestion after it are wrapped as ONE paragraph: accepting the
/// suggestion then moves nothing, the grey glyphs just take ink where they already are. Glyphs are
/// set by their advances (no kerning), as Core Text's advances in the Swift version.
class GhostCompleteFieldLayout {
  static const maxWords = 8;
  static const keycapW = 70.0;
  static const _keycapGap = 10.0;

  GhostCompleteFieldLayout(
    this.style,
    this.text,
    List<(int, int)> ghosts,
    double width,
    double lineHeight,
  ) {
    final n = text.length;
    count = n;
    final widths = Float64List(n);
    for (var i = 0; i < n; i++) {
      widths[i] = advance(style, text[i]);
    }
    final metrics = metricsOf(style);
    base = (lineHeight - (metrics.$1 + metrics.$2)) / 2 + metrics.$1;
    xs = Float64List(n);
    lineOf = Int32List(n);
    var x = 0.0;
    var line = 0;
    var i = 0;
    while (i < n) {
      final ch = text.codeUnitAt(i);
      if (ch == 10) {
        xs[i] = x;
        lineOf[i] = line;
        widths[i] = 0;
        line += 1;
        x = 0;
        i += 1;
      } else if (ch == 32) {
        xs[i] = x;
        lineOf[i] = line;
        x += widths[i];
        i += 1;
      } else {
        var j = i;
        var word = 0.0;
        while (j < n && text.codeUnitAt(j) != 32 && text.codeUnitAt(j) != 10) {
          word += widths[j];
          j += 1;
        }
        if (x > 0 && x + word > width) {
          line += 1;
          x = 0;
        }
        for (var k = i; k < j; k++) {
          if (x > 0 && x + widths[k] > width) {
            line += 1;
            x = 0;
          }
          xs[k] = x;
          lineOf[k] = line;
          x += widths[k];
        }
        i = j;
      }
    }
    final cxs = <double>[0], cys = <double>[0];
    for (var k = 1; k <= n; k++) {
      if (text.codeUnitAt(k - 1) == 10) {
        cxs.add(0);
        cys.add((lineOf[k - 1] + 1) * lineHeight);
      } else {
        cxs.add(math.min(width, xs[k - 1] + widths[k - 1]));
        cys.add(lineOf[k - 1] * lineHeight);
      }
    }
    cx = cxs;
    cy = cys;
    final out = <GhostCompleteFieldRun>[];
    for (final (g0, g1) in ghosts) {
      final start = math.max(0, math.min(n, g0));
      final end = math.max(start, math.min(n, g1));
      final words = <GhostCompleteFieldWord>[];
      var flow = 0.0, lineStartX = 0.0, lineStartFlow = 0.0;
      var current = -1;
      var a = start;
      for (var k = start; k < end; k++) {
        final newLine = lineOf[k] != current;
        final newWord =
            k > start &&
            text.codeUnitAt(k) != 32 &&
            text.codeUnitAt(k - 1) == 32;
        if (k > a && (newLine || newWord) && words.length < maxWords - 1) {
          words.add(GhostCompleteFieldWord(a, k, lineStartX, lineStartFlow));
          a = k;
        }
        if (newLine) {
          current = lineOf[k];
          lineStartX = xs[k];
          lineStartFlow = flow;
        }
        flow += widths[k];
      }
      if (end > a)
        words.add(GhostCompleteFieldWord(a, end, lineStartX, lineStartFlow));
      var chipX = 0.0, chipY = 0.0;
      if (end > start) {
        final last = end - 1;
        final after = xs[last] + widths[last];
        if (after + _keycapGap + keycapW <= width) {
          chipX = after + _keycapGap;
          chipY = lineOf[last] * lineHeight;
        } else {
          chipY = (lineOf[last] + 1) * lineHeight;
        }
      }
      out.add(GhostCompleteFieldRun(start, end, flow, words, chipX, chipY));
    }
    runs = out;
    this.lineHeight = lineHeight;
  }

  final TextStyle style;
  final String text;
  late final int count;
  late final double base, lineHeight;
  late final Float64List xs;
  late final Int32List lineOf;
  late final List<double> cx, cy;
  late final List<GhostCompleteFieldRun> runs;

  static final empty = GhostCompleteFieldLayout(
    const TextStyle(fontSize: 17),
    '',
    const [],
    100,
    22,
  );

  /// Paints glyphs [a, b) in the style's colour (one cached painter per character).
  void paintRange(Canvas canvas, int a, int b) {
    final lo = math.max(0, a), hi = math.min(count, b);
    if (hi <= lo) return;
    final s = style;
    for (var g = lo; g < hi; g++) {
      final ch = text[g];
      if (ch == ' ' || ch == '\n') continue;
      paintBaseline(
        canvas,
        textPainter(ch, s),
        xs[g],
        lineOf[g] * lineHeight + base,
      );
    }
  }

  // MARK: text helpers

  static double advance(TextStyle style, String ch) =>
      textPainter(ch, style).width;

  static double textWidth(TextStyle style, String text) {
    var w = 0.0;
    for (var i = 0; i < text.length; i++) {
      w += advance(style, text[i]);
    }
    return w;
  }

  /// The font's ascent and descent.
  static (double, double) metricsOf(TextStyle style) {
    final line = textPainter('Hg', style).computeLineMetrics().first;
    return (line.ascent, line.descent);
  }

  static String cleanText(String text, {required bool multiline}) {
    final kept = <int>[];
    for (final c in text.codeUnits) {
      if (c >= 0xD800 && c <= 0xDFFF) continue;
      if (c == 10 && !multiline) continue;
      if (c == 13 || c == 9) continue;
      kept.add(c);
    }
    return String.fromCharCodes(kept);
  }

  // MARK: suggestions

  static const _phrases = [
    'Hi Mara, thanks for the notes — ',
    'can we walk through them Thursday?',
    'thanks for getting back to me so quickly.',
    'let me know what works for you.',
    'sounds good to me.',
    'see you on Thursday.',
    'happy to take a look this week.',
    'I will send the updated draft tonight.',
    'looking forward to it.',
    'Best, Ines',
  ];
  static const _minMatch = 3;

  static String? suggestPhrase(String text) {
    final n = text.length;
    if (n < _minMatch || text.codeUnitAt(n - 1) == 10) return null;
    for (var s = math.max(0, n - 40); s <= n - _minMatch; s++) {
      if (s > 0 && text.codeUnitAt(s - 1) != 32 && text.codeUnitAt(s - 1) != 10)
        continue;
      final tail = text.substring(s).toLowerCase();
      if (tail.trim().length < _minMatch) continue;
      for (final phrase in _phrases) {
        if (phrase.length > tail.length &&
            phrase.toLowerCase().startsWith(tail)) {
          return phrase.substring(tail.length);
        }
      }
    }
    return null;
  }

  static const domains = [
    'postbox.co',
    'northmail.com',
    'fernhill.org',
    'studio-okafor.com',
  ];

  static List<String> suggestDomains(String address) {
    final parts = address.split('@');
    if (parts.length != 2 || parts[0].isEmpty || address.contains(' '))
      return const [];
    final started = parts[1].toLowerCase();
    return domains
        .where((d) => d.startsWith(started) && d != started)
        .take(2)
        .toList();
  }
}
