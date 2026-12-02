import 'dart:math' as math;

/// Swift's `CrossStitchInputMotion`: the autoplay script, every value a pure function of the loop
/// time t, so the frame at t = loop is the frame at 0.
///
///   0.0 – 1.2   rest: "Hi" worked in indigo, the needle parked in the cloth at the lower right.
///   1.0 – 1.3   the needle comes up to the last stitch; 1.2 – 2.2 it unpicks "Hi" in reverse.
///               The field is erased (1.35, 1.5).
///   1.95        the Madder chip is chosen; "June" is typed (1.95 – 2.45).
///   2.0 – 5.6   the needle works "June", stitch by stitch.
///   5.6 – 5.85  a knot round the last hole; 5.85 – 6.35 the needle goes back to rest.
///   7.2 – 8.5   "June" pulls out while "Hi" is worked again in indigo in a quick time-lapse.
abstract final class CrossStitchInputMotion {
  static const loop = 9.0;
  static const restText = 'Hi';
  static const secondText = 'June';
  static const restThread = 1;
  static const secondThread = 0;

  /// The field's text over the loop: (from t, text).
  static const textScript = <(double, String)>[
    (0, 'Hi'),
    (1.35, 'H'),
    (1.5, ''),
    (1.95, 'J'),
    (2.12, 'Ju'),
    (2.29, 'Jun'),
    (2.46, 'June'),
    (7.2, 'Jun'),
    (7.3, 'Ju'),
    (7.4, 'J'),
    (7.5, ''),
    (7.62, 'H'),
    (7.76, 'Hi'),
  ];

  static double seg(double t, double a, double b) =>
      math.min(1, math.max(0, (t - a) / (b - a)));
  static double easeInOut(double u) =>
      u < .5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;
  static double easeOut(double u) => 1 - math.pow(1 - u, 3).toDouble();

  /// Ease-out with a small overshoot (about 4 %), for the chip ring.
  static double easeOutBack(double u) {
    const c1 = .9;
    final v = u - 1;
    return 1 + (c1 + 1) * v * v * v + c1 * v * v;
  }

  static double _pace(double u) => .6 * u + .4 * easeInOut(u);

  static int scriptIndex(double t) {
    var i = 0;
    for (var k = 0; k < textScript.length; k++) {
      if (t >= textScript[k].$1) i = k;
    }
    return i;
  }

  /// How many of "Hi"'s n stitches are on the cloth (fractional: the one being worked or pulled).
  static double restPresent(double t, double n) {
    if (t < 1.2) return n;
    if (t < 2.2) return n * (1 - easeInOut(seg(t, 1.2, 2.2)));
    if (t < 7.6) return 0;
    if (t < 8.5) return n * _pace(seg(t, 7.6, 8.5));
    return n;
  }

  static double secondPresent(double t, double n) {
    if (t < 2.0) return 0;
    if (t < 5.6) return n * _pace(seg(t, 2.0, 5.6));
    if (t < 7.2) return n;
    if (t < 7.9) return n * (1 - easeInOut(seg(t, 7.2, 7.9)));
    return 0;
  }

  /// The chip ring's position (thread index, fractional while it moves).
  static double chipPosition(double t) {
    final a = easeOutBack(seg(t, 1.95, 2.3));
    final b = easeOutBack(seg(t, 7.45, 7.8));
    return restThread +
        (secondThread - restThread) * a +
        (restThread - secondThread) * b;
  }

  /// 0: the counter's total is "Hi"'s, 1: "June"'s.
  static double totalBlend(double t) =>
      easeInOut(seg(t, 1.95, 2.35)) * (1 - easeInOut(seg(t, 7.45, 7.85)));

  /// 0: indigo, 1: madder (the name's thread in the loop's two halves).
  static double threadBlend(double t) =>
      easeInOut(seg(t, 1.9, 2.1)) * (1 - easeInOut(seg(t, 7.4, 7.6)));

  /// The needle's script as blend weights: (park, follow "Hi", follow "June", knot phase 0..1, lift).
  static (double, double, double, double, double) needleScript(double t) {
    final toWork = easeInOut(seg(t, 1.0, 1.3));
    final handOff = easeInOut(seg(t, 1.95, 2.2));
    final home = easeInOut(seg(t, 5.85, 6.35));
    final knot = seg(t, 5.6, 5.85);
    final park = 1 - toWork + toWork * home;
    final work = toWork * (1 - home);
    final lift =
        math.sin(math.pi * seg(t, 1.0, 1.3)) * .6 +
        math.sin(math.pi * seg(t, 5.85, 6.35)) * .8;
    return (park, work * (1 - handOff), work * handOff, knot, lift);
  }
}

/// A laid-out name (Swift's `CrossStitchInputLayout`): the cell of every stitch (grid units, the
/// fabric's centre at 0), the glyph each stitch belongs to, and per glyph its first stitch, count and
/// top-left cell. Stitches are in working order: glyph by glyph, rows top to bottom, each row worked
/// back the other way.
class CrossStitchLayout {
  final cx = <double>[], cy = <double>[];
  final glyphOf = <int>[];
  final first = <int>[], count = <int>[];
  final col = <double>[], row = <double>[];
  int get total => cx.length;
}

/// The 5 x 7 sampler alphabet (Swift's `CrossStitchInputFont`).
abstract final class CrossStitchFont {
  static const maxLetters = 10;
  static const lineCols = 24;

  static const _glyphs = <String, String>{
    'A': '.XXX.|X...X|X...X|XXXXX|X...X|X...X|X...X',
    'B': 'XXXX.|X...X|X...X|XXXX.|X...X|X...X|XXXX.',
    'C': '.XXX.|X...X|X....|X....|X....|X...X|.XXX.',
    'D': 'XXXX.|X...X|X...X|X...X|X...X|X...X|XXXX.',
    'E': 'XXXXX|X....|X....|XXXX.|X....|X....|XXXXX',
    'F': 'XXXXX|X....|X....|XXXX.|X....|X....|X....',
    'G': '.XXX.|X...X|X....|X.XXX|X...X|X...X|.XXXX',
    'H': 'X...X|X...X|X...X|XXXXX|X...X|X...X|X...X',
    'I': 'XXX|.X.|.X.|.X.|.X.|.X.|XXX',
    'J': '..XXX|...X.|...X.|...X.|...X.|X..X.|.XX..',
    'K': 'X...X|X..X.|X.X..|XX...|X.X..|X..X.|X...X',
    'L': 'X....|X....|X....|X....|X....|X....|XXXXX',
    'M': 'X...X|XX.XX|X.X.X|X.X.X|X...X|X...X|X...X',
    'N': 'X...X|XX..X|X.X.X|X..XX|X...X|X...X|X...X',
    'O': '.XXX.|X...X|X...X|X...X|X...X|X...X|.XXX.',
    'P': 'XXXX.|X...X|X...X|XXXX.|X....|X....|X....',
    'Q': '.XXX.|X...X|X...X|X...X|X.X.X|X..X.|.XX.X',
    'R': 'XXXX.|X...X|X...X|XXXX.|X.X..|X..X.|X...X',
    'S': '.XXXX|X....|X....|.XXX.|....X|....X|XXXX.',
    'T': 'XXXXX|..X..|..X..|..X..|..X..|..X..|..X..',
    'U': 'X...X|X...X|X...X|X...X|X...X|X...X|.XXX.',
    'V': 'X...X|X...X|X...X|X...X|X...X|.X.X.|..X..',
    'W': 'X...X|X...X|X...X|X.X.X|X.X.X|X.X.X|.X.X.',
    'X': 'X...X|X...X|.X.X.|..X..|.X.X.|X...X|X...X',
    'Y': 'X...X|X...X|.X.X.|..X..|..X..|..X..|..X..',
    'Z': 'XXXXX|....X|...X.|..X..|.X...|X....|XXXXX',
    'a': '.....|.....|.XXX.|....X|.XXXX|X...X|.XXXX',
    'b': 'X....|X....|XXXX.|X...X|X...X|X...X|XXXX.',
    'c': '.....|.....|.XXX.|X....|X....|X...X|.XXX.',
    'd': '....X|....X|.XXXX|X...X|X...X|X...X|.XXXX',
    'e': '.....|.....|.XXX.|X...X|XXXXX|X....|.XXX.',
    'f': '..XX.|.X..X|.X...|XXX..|.X...|.X...|.X...',
    'g': '.....|.....|.XXXX|X...X|X...X|X...X|.XXXX|....X|.XXX.',
    'h': 'X....|X....|XXXX.|X...X|X...X|X...X|X...X',
    'i': '.X.|...|XX.|.X.|.X.|.X.|XXX',
    'j': '...X|....|..XX|...X|...X|...X|...X|X..X|.XX.',
    'k': 'X...|X...|X..X|X.X.|XX..|X.X.|X..X',
    'l': 'XX.|.X.|.X.|.X.|.X.|.X.|XXX',
    'm': '.....|.....|XX.X.|X.X.X|X.X.X|X.X.X|X.X.X',
    'n': '.....|.....|XXXX.|X...X|X...X|X...X|X...X',
    'o': '.....|.....|.XXX.|X...X|X...X|X...X|.XXX.',
    'p': '.....|.....|XXXX.|X...X|X...X|X...X|XXXX.|X....|X....',
    'q': '.....|.....|.XXXX|X...X|X...X|X...X|.XXXX|....X|....X',
    'r': '.....|.....|X.XX.|XX..X|X....|X....|X....',
    's': '.....|.....|.XXXX|X....|.XXX.|....X|XXXX.',
    't': '.X...|.X...|XXX..|.X...|.X...|.X..X|..XX.',
    'u': '.....|.....|X...X|X...X|X...X|X..XX|.XX.X',
    'v': '.....|.....|X...X|X...X|X...X|.X.X.|..X..',
    'w': '.....|.....|X...X|X...X|X.X.X|X.X.X|.X.X.',
    'x': '.....|.....|X...X|.X.X.|..X..|.X.X.|X...X',
    'y': '.....|.....|X...X|X...X|X...X|X...X|.XXXX|....X|.XXX.',
    'z': '.....|.....|XXXXX|...X.|..X..|.X...|XXXXX',
    '0': '.XXX.|X...X|X..XX|X.X.X|XX..X|X...X|.XXX.',
    '1': '..X..|.XX..|..X..|..X..|..X..|..X..|.XXX.',
    '2': '.XXX.|X...X|....X|...X.|..X..|.X...|XXXXX',
    '3': 'XXXX.|....X|....X|.XXX.|....X|....X|XXXX.',
    '4': '...X.|..XX.|.X.X.|X..X.|XXXXX|...X.|...X.',
    '5': 'XXXXX|X....|XXXX.|....X|....X|X...X|.XXX.',
    '6': '.XXX.|X....|X....|XXXX.|X...X|X...X|.XXX.',
    '7': 'XXXXX|....X|...X.|..X..|.X...|.X...|.X...',
    '8': '.XXX.|X...X|X...X|.XXX.|X...X|X...X|.XXX.',
    '9': '.XXX.|X...X|X...X|.XXXX|....X|....X|.XXX.',
    '.': 'X|X',
    '!': 'X|X|X|X|X|.|X',
    '-': '...|...|...|XXX|...|...|...',
    "'": 'X|X',
    '&': '.XX..|X..X.|.XX..|.X...|X.X.X|X..X.|.XX.X',
  };

  static (List<List<bool>>, int, int)? _glyph(String ch) {
    if (ch == ' ') return (const [], 3, 0);
    final src = _glyphs[ch];
    if (src == null) return null;
    final rows = [
      for (final r in src.split('|'))
        [for (var i = 0; i < r.length; i++) r[i] == 'X'],
    ];
    final top = ch == '.' ? 5 : 0;
    var width = 0;
    for (final r in rows) {
      width = math.max(width, r.length);
    }
    for (final r in rows) {
      while (r.length < width) {
        r.add(false);
      }
    }
    return (rows, width, top);
  }

  static final _cache = <String, CrossStitchLayout>{};

  /// The layout of [text], cached (layouts are read-only).
  static CrossStitchLayout layout(String text) {
    final hit = _cache[text];
    if (hit != null) return hit;
    if (_cache.length > 200) _cache.clear();
    return _cache[text] = _layout(text);
  }

  static CrossStitchLayout _layout(String text) {
    final runes = text.runes.toList();
    final chars = [
      for (final r in runes.take(maxLetters)) String.fromCharCode(r),
    ];
    final gl = [for (final c in chars) _glyph(c) ?? _glyph(c.toUpperCase())];
    int advance(int from, int to) {
      var w = 0;
      for (var i = from; i < to; i++) {
        w += (gl[i]?.$2 ?? 0) + (i < to - 1 ? 1 : 0);
      }
      return w;
    }

    var lines = <(int, int)>[(0, chars.length)];
    if (advance(0, chars.length) > lineCols && chars.length > 1) {
      var best = 1, bestScore = 1 << 40;
      for (var s = 1; s < chars.length; s++) {
        final a = advance(0, s);
        final b = advance(chars[s] == ' ' ? s + 1 : s, chars.length);
        final score = math.max(a, b) - (chars[s] == ' ' ? 3 : 0);
        if (score < bestScore) {
          bestScore = score;
          best = s;
        }
      }
      lines = [(0, best), (chars[best] == ' ' ? best + 1 : best, chars.length)];
    }
    final out = CrossStitchLayout();
    out.first.addAll(List.filled(chars.length, 0));
    out.count.addAll(List.filled(chars.length, 0));
    out.col.addAll(List.filled(chars.length, 0.0));
    out.row.addAll(List.filled(chars.length, 0.0));
    final tops = lines.length == 1 ? [-3] : [-8, 1];
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final w = advance(line.$1, line.$2);
      var col = -(w / 2).floor();
      final rowTop = tops[li];
      if (line.$1 >= line.$2) continue;
      for (var i = line.$1; i < line.$2; i++) {
        out.first[i] = out.cx.length;
        out.col[i] = col.toDouble();
        out.row[i] = rowTop.toDouble();
        final g = gl[i];
        if (g != null) {
          var leftToRight = true;
          for (var r = 0; r < g.$1.length; r++) {
            final cols = <int>[
              for (var c = 0; c < g.$2; c++)
                if (g.$1[r][c]) c,
            ];
            if (cols.isEmpty) continue;
            final ordered = leftToRight ? cols : cols.reversed;
            for (final c in ordered) {
              out.cx.add((col + c).toDouble());
              out.cy.add((rowTop + g.$3 + r).toDouble());
              out.glyphOf.add(i);
            }
            leftToRight = !leftToRight;
          }
          col += g.$2 + 1;
        }
        out.count[i] = out.cx.length - out.first[i];
      }
    }
    return out;
  }

  /// The sampler's printed border: a row of little hearts above and a zig-zag below, in cells.
  static (List<double>, List<double>) border() {
    final cx = <double>[], cy = <double>[];
    const heart = ['.X.X.', 'XXXXX', '.XXX.', '..X..'];
    for (var k = -1; k <= 1; k++) {
      final ox = k * 7 - 2;
      for (var r = 0; r < heart.length; r++) {
        for (var c = 0; c < heart[r].length; c++) {
          if (heart[r][c] == 'X') {
            cx.add((ox + c).toDouble());
            cy.add((-12 + r).toDouble());
          }
        }
      }
    }
    for (var c = -9; c <= 9; c++) {
      cx.add(c.toDouble());
      cy.add((10 + (c.abs() % 2 == 0 ? 0 : 1)).toDouble());
    }
    return (cx, cy);
  }
}
