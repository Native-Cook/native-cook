import 'dart:math' as math;

/// The loop as pure functions of time, the glyph pairing and the measured layout (Swift's
/// GlyphReflowEditMotion.swift; every stack reads the same numbers).
abstract final class GlyphReflowEditMotion {
  static const double loop = 9;
  static const double resumeAfter = 2;

  static const morphA = (.95, 2.35); // original -> Shorter
  static const scrubBack = (
    3.55,
    4.35,
  ); // the ghost drags the bar back to the original
  static const toneToWarmer = (4.55, 4.8);
  static const morphB = (4.85, 6.25); // original -> Warmer
  static const morphBack = (7.05, 7.85); // Warmer -> original
  static const toneToFirst = (7.95, 8.2);

  // Glyph flight.
  static const spread = .34;
  static const letterLag = .008;
  static const arcMin = 5.0;
  static const arcMax = 22.0;
  static const arcPerPoint = .09;
  static const outEnd = .34;
  static const outStagger = .25;
  static const drop = 10.0;
  static const inStart = .52;
  static const inStagger = .2;
  static const inLength = .28;
  static const rise = 7.0;

  /// Response ~0.48 s, damping ratio 0.85 (stepped per frame, as in Swift).
  static const stiffness = 170.0;
  static const damping = 22.2;

  static double seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double segR(double t, (double, double) r) => seg(t, r.$1, r.$2);
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double easeInOutCubic(double k) =>
      k < .5 ? 4 * k * k * k : 1 - math.pow(-2 * k + 2, 3) / 2;
  static double easeInOutSine(double k) => -(math.cos(math.pi * k) - 1) / 2;
  static double easeOutCubic(double k) => 1 - math.pow(1 - k, 3).toDouble();

  /// Morph amount 0 (original) to 1 (rewrite). Linear in the morphs: each glyph applies its own ease.
  static double progressAt(double t) {
    if (t < scrubBack.$1) return segR(t, morphA);
    if (t < morphB.$1) return 1 - easeInOutSine(segR(t, scrubBack));
    if (t < morphBack.$1) return segR(t, morphB);
    return 1 - segR(t, morphBack);
  }

  /// Which rewrite the text is morphing to. It only changes while the morph is at 0.
  static int toneAt(double t) =>
      t >= toneToWarmer.$1 && t < toneToFirst.$1 ? 1 : 0;

  static double toneIndicatorAt(double t) =>
      easeInOutCubic(segR(t, toneToWarmer)) *
      (1 - easeInOutCubic(segR(t, toneToFirst)));

  static double ghostOpacityAt(double t) {
    final chipA = seg(t, .6, .78) * (1 - seg(t, 1.05, 1.25));
    final bar = seg(t, 3.15, 3.38) * (1 - seg(t, 4.3, 4.48));
    final chipB = seg(t, 4.5, 4.66) * (1 - seg(t, 4.95, 5.15));
    return math.max(chipA, math.max(bar, chipB));
  }

  /// 0 = hovering, 1 = pressed.
  static double ghostPressAt(double t) {
    final chipA = seg(t, .82, .92) * (1 - seg(t, .98, 1.1));
    final bar = seg(t, 3.4, 3.52) * (1 - seg(t, 4.3, 4.42));
    final chipB = seg(t, 4.7, 4.8) * (1 - seg(t, 4.86, 4.98));
    return math.max(chipA, math.max(bar, chipB));
  }

  /// The bar past its ends gives way like a rubber band.
  static double rubber(double value) {
    if (value < 0) return value / (1 - value * 3) * .4;
    if (value > 1) {
      final over = value - 1;
      return 1 + (over / (1 + over * 3)) * .4;
    }
    return value;
  }

  /// JavaScript's `Math.round` (halves go up), so the stats read as in the other stacks.
  static double jsRound(double v) => (v + .5).floorToDouble();
}

typedef _M = GlyphReflowEditMotion;

// MARK: - Which letters of the old text become which letters of the new one

abstract final class GlyphReflowEditMatch {
  static bool _isSpace(int c) => c == 32 || c == 9 || c == 10 || c == 13;
  static final _keep = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static List<(int, int, String)> _wordsOf(List<int> text) {
    final out = <(int, int, String)>[];
    var i = 0;
    while (i < text.length) {
      if (_isSpace(text[i])) {
        i++;
        continue;
      }
      var end = i;
      while (end < text.length && !_isSpace(text[end])) {
        end++;
      }
      final word = String.fromCharCodes(text.sublist(i, end)).toLowerCase();
      final key = _keep.allMatches(word).map((m) => m[0]).join();
      out.add((i, end, key));
      i = end;
    }
    return out;
  }

  /// Longest common subsequence, as index pairs in increasing order.
  static List<(int, int)> _commonRun<T>(List<T> a, List<T> b) {
    final row = b.length + 1;
    final table = List<int>.filled((a.length + 1) * row, 0);
    for (var i = a.length - 1; i >= 0; i--) {
      for (var j = b.length - 1; j >= 0; j--) {
        table[i * row + j] = a[i] == b[j]
            ? table[(i + 1) * row + j + 1] + 1
            : math.max(table[(i + 1) * row + j], table[i * row + j + 1]);
      }
    }
    final out = <(int, int)>[];
    var i = 0, j = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        out.add((i, j));
        i++;
        j++;
      } else if (table[(i + 1) * row + j] >= table[i * row + j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return out;
  }

  static List<int> _letters(List<int> text, int from, int to) => [
    for (var k = from; k < to; k++)
      if (!_isSpace(text[k])) k,
  ];

  static void _pairLetters(
    List<int> a,
    List<int> b,
    int aFrom,
    int aTo,
    int bFrom,
    int bTo,
    List<(int, int)> out,
  ) {
    final aAt = _letters(a, aFrom, aTo), bAt = _letters(b, bFrom, bTo);
    for (final (i, j) in _commonRun(
      [for (final k in aAt) a[k]],
      [for (final k in bAt) b[k]],
    )) {
      out.add((aAt[i], bAt[j]));
    }
  }

  /// Whole words that survive the edit are anchors, so they travel together. In the gaps between
  /// anchors, the letters the two versions share are paired in reading order. Everything unpaired fades.
  static List<(int, int)> glyphs(String aText, String bText) {
    final a = aText.codeUnits, b = bText.codeUnits;
    final aWords = _wordsOf(a), bWords = _wordsOf(b);
    final anchors = _commonRun(
      [for (final w in aWords) w.$3],
      [for (final w in bWords) w.$3],
    );
    final out = <(int, int)>[];
    var aCursor = 0, bCursor = 0;
    for (final (i, j) in anchors) {
      _pairLetters(a, b, aCursor, aWords[i].$1, bCursor, bWords[j].$1, out);
      _pairLetters(
        a,
        b,
        aWords[i].$1,
        aWords[i].$2,
        bWords[j].$1,
        bWords[j].$2,
        out,
      );
      aCursor = aWords[i].$2;
      bCursor = bWords[j].$2;
    }
    _pairLetters(a, b, aCursor, a.length, bCursor, b.length, out);
    return out;
  }
}

// MARK: - Measured once: glyph positions and the morph tables

/// A text laid out letter by letter: the character, its pen x and baseline y per code unit.
class GlyphReflowEditLaid {
  GlyphReflowEditLaid(int n)
    : x = List.filled(n, 0),
      y = List.filled(n, 0),
      line = List.filled(n, 0);
  final List<double> x, y;
  final List<int> line;
  int lines = 1;
  double height = 0;
}

class GlyphReflowEditMorph {
  // Glyphs both versions share.
  final ids = <int>[];
  final ax = <double>[], ay = <double>[], bx = <double>[], by = <double>[];
  final arc = <double>[], delay = <double>[];
  // Glyphs only the original has.
  final outIds = <int>[];
  final outX = <double>[], outY = <double>[], outDelay = <double>[];
  // Glyphs only the rewrite has.
  final inIds = <int>[];
  final inX = <double>[], inY = <double>[], inDelay = <double>[];
}

abstract final class GlyphReflowEditLayout {
  /// Greedy word wrap on real glyph advances ([advance] of one code unit, no kerning).
  static GlyphReflowEditLaid layOut(
    String text,
    double Function(int unit) advance, {
    required double width,
    required double lineHeight,
    required double ascent,
    required double descent,
  }) {
    final chars = text.codeUnits;
    final n = chars.length;
    final baseline = (lineHeight - (descent + ascent)) / 2 + ascent;
    final out = GlyphReflowEditLaid(n);
    var row = 0;
    var pen = 0.0;
    var i = 0;
    while (i < n) {
      var end = i;
      while (end < n && chars[end] != 32) {
        end++;
      }
      var wordWidth = 0.0;
      for (var k = i; k < end; k++) {
        wordWidth += advance(chars[k]);
      }
      if (pen > 0 && pen + wordWidth > width) {
        row++;
        pen = 0;
      }
      for (var k = i; k < end; k++) {
        out.x[k] = pen;
        out.y[k] = row * lineHeight + baseline;
        out.line[k] = row;
        pen += advance(chars[k]);
      }
      if (end < n) {
        out.x[end] = pen;
        out.y[end] = row * lineHeight + baseline;
        out.line[end] = row;
        pen += advance(chars[end]);
      }
      i = end + 1;
    }
    out.lines = row + 1;
    out.height = (row + 1) * lineHeight;
    return out;
  }

  static double _hash(int i) {
    final v = math.sin(i * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  static double _orderOf(GlyphReflowEditLaid laid, int i, double width) {
    final rows = math.max(laid.lines - 1, 1).toDouble();
    return math.min(laid.line[i] / rows * .62 + laid.x[i] / width * .38, 1.0);
  }

  static GlyphReflowEditMorph buildMorph(
    String fromText,
    String toText,
    GlyphReflowEditLaid from,
    GlyphReflowEditLaid to, {
    required double width,
  }) {
    final pairs = GlyphReflowEditMatch.glyphs(fromText, toText);
    final a = fromText.codeUnits, b = toText.codeUnits;
    final usedFrom = <int>{}, usedTo = <int>{};
    final m = GlyphReflowEditMorph();
    // Letters landing in one word share its arc and its start, so words stay readable in flight.
    final wordOf = List<int>.filled(b.length, 0);
    for (var i = 1; i < b.length; i++) {
      wordOf[i] = wordOf[i - 1] + (b[i] != 32 && b[i - 1] == 32 ? 1 : 0);
    }
    final flights = <int, (double, double, int)>{};
    for (final (ia, ib) in pairs) {
      usedFrom.add(ia);
      usedTo.add(ib);
      final dx = to.x[ib] - from.x[ia], dy = to.y[ib] - from.y[ia];
      final distance = math.sqrt(dx * dx + dy * dy);
      final w = wordOf[ib];
      final flight =
          flights[w] ??
          (
            -math.min(_M.arcMin + distance * _M.arcPerPoint, _M.arcMax) *
                (.8 + _hash(w) * .2),
            _orderOf(to, ib, width),
            0,
          );
      m.ids.add(a[ia]);
      m.ax.add(from.x[ia]);
      m.ay.add(from.y[ia]);
      m.bx.add(to.x[ib]);
      m.by.add(to.y[ib]);
      m.arc.add(distance < .5 ? 0 : flight.$1);
      m.delay.add(math.min(flight.$2 + flight.$3 * _M.letterLag, 1.0));
      flights[w] = (flight.$1, flight.$2, flight.$3 + 1);
    }
    for (var i = 0; i < a.length; i++) {
      if (usedFrom.contains(i) || a[i] == 32) continue;
      m.outIds.add(a[i]);
      m.outX.add(from.x[i]);
      m.outY.add(from.y[i]);
      m.outDelay.add(_orderOf(from, i, width));
    }
    for (var i = 0; i < b.length; i++) {
      if (usedTo.contains(i) || b[i] == 32) continue;
      m.inIds.add(b[i]);
      m.inX.add(to.x[i]);
      m.inY.add(to.y[i]);
      m.inDelay.add(_orderOf(to, i, width));
    }
    return m;
  }

  static (String, String, String) stats(String original, String text) {
    int count(String s) =>
        s.split(RegExp(r'[ \n\t]')).where((w) => w.isNotEmpty).length;
    final words = count(text), base = count(original);
    final change = _M.jsRound((words - base) / base * 100).toInt();
    final read = math.max(_M.jsRound(words / 3.6).toInt(), 1);
    return (
      '$words',
      '$read s',
      change == 0 ? '0%' : '${change > 0 ? '+' : '−'}${change.abs()}%',
    );
  }
}
