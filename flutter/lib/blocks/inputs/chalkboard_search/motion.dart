import 'dart:math' as math;

/// Swift's `ChalkboardSearchMotion`: the loop script and the menu.
///
/// loop = 9 s
///   0.0 – 1.2   rest: the board, a faint "search the menu…" in chalk on the search line.
///   1.0 – 1.2   the placeholder rubs away.
///   1.2 – 3.3   "lemon tart" is chalked letter by letter (0.21 s a glyph), dust falling.
///   3.4 – 4.45  three menu lines are chalked in, 0.3 s apart, 0.55 s each.
///   6.0 – 7.2   a felt eraser sweeps the board in four passes, leaving a haze.
///   7.2 – 8.6   the haze clears; 7.6 – 8.4 the placeholder comes back.
abstract final class ChalkboardSearchMotion {
  static const loop = 9.0;
  static const query = 'lemon tart';
  static const qAt = 1.2;
  static const qStep = .21;
  static const sugAt = 3.4;
  static const sugStep = .3;
  static const sugLen = .55;
  static const eraseAt = 6.0;
  static const eraseEnd = 7.2;
  static const hazeEnd = 8.6;
  static const dustLife = .9;
  static const dustPerGlyph = 8;

  static const menu = <(String, int)>[
    ('Lemon tart', 6),
    ('Lemon curd scone', 4),
    ('Tarte au citron', 7),
    ('Flat white', 4),
    ('Cardamom bun', 5),
    ('Oat milk latte', 5),
    ('Sourdough toast', 8),
    ('Almond croissant', 5),
    ('Rhubarb crumble', 6),
    ('Fresh mint tea', 3),
    ('Mushroom tartine', 11),
    ('Spiced chai', 4),
    ('Pear & ginger cake', 6),
    ('Iced lemonade', 4),
    ('Shakshuka', 12),
    ('Butter scone', 3),
  ];

  static String itemLine((String, int) i) => '${i.$1} · \$${i.$2}';

  static final autoSuggestions = [
    itemLine(menu[0]),
    itemLine(menu[1]),
    itemLine(menu[2]),
  ];

  /// Up to three menu lines for a query: items sharing a word stem, best matches first.
  static List<String> suggest(String query) {
    final lower = query.toLowerCase();
    final words = <String>[];
    var cur = StringBuffer();
    for (final rune in lower.runes) {
      final word =
          (rune >= 0x61 && rune <= 0x7A) || (rune >= 0xE0 && rune <= 0xFF);
      if (word) {
        cur.writeCharCode(rune);
      } else {
        words.add(cur.toString());
        cur = StringBuffer();
      }
    }
    words.add(cur.toString());
    words.removeWhere((w) => w.length < 2);
    if (words.isEmpty) return const [];
    final scored = <(int, int, (String, int))>[];
    for (var idx = 0; idx < menu.length; idx++) {
      final item = menu[idx];
      final name = item.$1.toLowerCase();
      final parts = name.split(RegExp(r'\s+'));
      var score = 0;
      for (final w in words) {
        final stem = w.substring(
          0,
          math.min(w.length, math.max(3, w.length - 1)),
        );
        if (name.startsWith(w)) {
          score += 3;
        } else if (parts.any((p) => p.startsWith(stem))) {
          score += 2;
        } else if (name.contains(w)) {
          score += 1;
        }
      }
      if (score > 0) scored.add((score, idx, item));
    }
    scored.sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : a.$2 - b.$2);
    return [for (final s in scored.take(3)) itemLine(s.$3)];
  }

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeInOutSine(double x) => .5 - .5 * math.cos(math.pi * x);
  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// When glyph i of the loop's query starts to be chalked.
  static double glyphAt(int i) => qAt + i * qStep;

  /// The pen's x on the query line at loop time t, from the glyph edges.
  static double autoPen(double t, List<double> lefts, List<double> rights) {
    if (lefts.isEmpty || t < qAt) return lefts.isEmpty ? 0 : lefts.first;
    final i = math.min(lefts.length - 1, ((t - qAt) / qStep).floor());
    final u = easeInOutSine(clamp01((t - glyphAt(i)) / qStep));
    return lefts[i] + (rights[i] - lefts[i]) * u;
  }

  /// The loop's board at [t], written into [b].
  static void autoBoard(
    double t,
    List<double> lefts,
    List<double> rights,
    ChalkboardSearchBoard b,
  ) {
    final erasing = t >= eraseAt;
    final first = lefts.isEmpty ? 0.0 : lefts.first;
    b.pen = t >= eraseEnd ? first : autoPen(t, lefts, rights);
    for (var j = 0; j < 3; j++) {
      b.sug[j] = t >= eraseEnd
          ? 0
          : easeInOutSine(
              seg(t, sugAt + j * sugStep, sugAt + j * sugStep + sugLen),
            );
    }
    b.trail = erasing && t < hazeEnd
        ? easeInOutCubic(seg(t, eraseAt, eraseEnd))
        : 0;
    b.eraserOn = erasing
        ? clamp01((t - eraseAt) / .15) * (1 - seg(t, eraseEnd - .15, eraseEnd))
        : 0;
    b.haze = erasing
        ? clamp01((t - eraseAt) / .2) *
              (1 - easeInOutSine(seg(t, eraseEnd, hazeEnd)))
        : 0;
    b.placeholder = math.max(
      1 - seg(t, 1, 1.2),
      easeInOutSine(seg(t, 7.6, 8.4)),
    );
  }

  /// The part of the loop's query already chalked at [t] (what the field holds).
  static String typed(double t) {
    if (t >= eraseEnd) return '';
    var n = 0;
    for (var i = 0; i < query.length; i++) {
      if (glyphAt(i) <= t) n = i + 1;
    }
    return query.substring(0, n);
  }
}

/// One frame of the board (Swift's `ChalkboardSearchBoard`).
class ChalkboardSearchBoard {
  double pen = 0;
  final sug = [0.0, 0.0, 0.0];

  /// How far along its path the eraser has wiped, the eraser's opacity, the haze's opacity.
  double trail = 0, eraserOn = 0, haze = 0, placeholder = 1;

  void rest(double qx) {
    pen = qx;
    sug.fillRange(0, 3, 0);
    trail = eraserOn = haze = 0;
    placeholder = 1;
  }
}

/// A timed tween of one number (Reanimated's `withTiming` with its in-out quad easing).
class ChalkboardSearchTween {
  ChalkboardSearchTween(double v) : from = v, to = v;
  double from, to;
  double _start = 0, _duration = 0;

  double value(double now) {
    if (_duration <= 0) return to;
    final u = ChalkboardSearchMotion.clamp01((now - _start) / _duration);
    final e = u < .5 ? 2 * u * u : 1 - math.pow(-2 * u + 2, 2) / 2;
    return from + (to - from) * e;
  }

  void set(double v) {
    from = to = v;
    _duration = 0;
  }

  void animate(double v, double duration, double now) {
    from = value(now);
    to = v;
    _start = now;
    _duration = duration;
  }

  bool settled(double now) => _duration <= 0 || now - _start >= _duration;
}
