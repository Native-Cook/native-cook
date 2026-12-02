import 'dart:math' as math;
import 'dart:ui';

/// Timing, copy, colours, icons and the frame the Oracle Glass Grid draws (Swift's
/// OracleGlassGridModel). Every value is a function of the story time `t` (0 ..< loop) and the
/// shimmer clock.
abstract final class OracleModel {
  static const loop = 10.0;

  // Copy.
  static const titleGrid = 'What answers do you seek?';
  static const titleField = 'Type your question';
  static const placeholder = 'Tap to type';
  static const sample = 'Should I take the leap?';
  static const ask = 'ASK FOR ME';
  static const labels = [
    ['School'],
    ['Friends and', 'Family'],
    ['Love'],
    ['Career'],
    ["Life's Greatest", 'Mysteries'],
    ['My Future'],
    ['Myself'],
    ['Style'],
    ['Lunch'],
  ];

  /// The card the self-playing story picks: Career.
  static const autoChoice = 3;

  // Colours.
  static const white = 0xFFFFFF;
  static const cardWhite = 0xF6F3EE;
  static const ink = 0x1E2A23;

  // Layout (pt).
  static const cardW = 100.0;
  static const cardH = 120.0;
  static const cardR = 14.0;
  static const gap = 7.0;
  static const centerScale = 1.22;
  static const fieldH = 56.0;
  static const fieldMargin = 26.5;
  static const caretW = 2.0;
  static const caretH = 24.0;
  static const camera = 600.0;
  static const iconScale = 1.18;
  static const iconLift = 13.0;
  static const askW = 236.0;
  static const askH = 44.0;

  static Offset gridCenter(double w, double h, double top, double bottom) =>
      Offset(w / 2, top + (h - top - bottom) / 2 + 10);

  static Offset fieldCenter(double w, double h) => Offset(w / 2, h / 2);

  static Offset slot(int i, Offset grid) {
    final col = (i % 3 - 1).toDouble(), row = (i ~/ 3 - 1).toDouble();
    return Offset(grid.dx + col * (cardW + gap), grid.dy + row * (cardH + gap));
  }

  /// Rank of card `i` by distance from the chosen card (1 = nearest); ties keep index order.
  static List<int> ranks(int chosen) {
    double d(int i) {
      final dx = (i % 3 - chosen % 3).toDouble(),
          dy = (i ~/ 3 - chosen ~/ 3).toDouble();
      return math.sqrt(dx * dx + dy * dy);
    }

    final order = [
      for (var i = 0; i < 9; i++)
        if (i != chosen) i,
    ]..sort((a, b) => d(a) != d(b) ? d(a).compareTo(d(b)) : a.compareTo(b));
    final r = List.filled(9, 0);
    for (var k = 0; k < order.length; k++) {
      r[order[k]] = k + 1;
    }
    return r;
  }

  static final _ranks = [for (var c = 0; c < 9; c++) ranks(c)];

  // Curves.
  static double seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeIn(double x) => x * x * x;
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOutBack(double x, [double s = 1.70158]) {
    final c3 = s + 1;
    return 1 + c3 * math.pow(x - 1, 3) + s * math.pow(x - 1, 2);
  }

  static double lerp(double a, double b, double t) => a + (b - a) * t;
  static double wave(double t, double k, double phase) =>
      .5 + .5 * math.sin(2 * math.pi * k * t / loop + phase);

  /// A caret blink of 1 s: on for the first half, with soft edges.
  static double blink(double s) =>
      (.5 + 3 * math.cos(2 * math.pi * s)).clamp(0.0, 1.0);

  // Typing.
  static double typeTime(int k) =>
      5.60 + .056 * k + (k == 0 ? 0 : .018 * math.sin(k * 2.3));

  static int typed(double t) {
    if (t >= 7.50) return 0;
    var n = 0;
    for (var k = 0; k < sample.length; k++) {
      if (typeTime(k) <= t) n = k + 1;
    }
    return n;
  }

  /// The story at time `t`. `chosen` is the picked card; `typed` overrides the typed characters (null:
  /// the self-playing sample); `blinkClock` overrides the caret blink; `clock` drives lava and shimmer.
  static OracleFrame frame(
    double t,
    int chosen, {
    int? typedOverride,
    double? blinkClock,
    required double clock,
  }) {
    final f = OracleFrame()
      ..clock = clock
      ..chosen = chosen;
    final rank = _ranks[chosen];

    f.press =
        easeOut(seg(t, 1.30, 1.45)) *
        (1 - easeOutBack(seg(t, 1.45, 1.85), 1.2));
    f.pick = easeOut(seg(t, 1.45, 1.85)) * (1 - easeInOut(seg(t, 8.50, 8.90)));
    f.center =
        easeInOut(seg(t, 2.40, 3.30)) * (1 - easeInOut(seg(t, 8.50, 9.30)));
    f.vanish = easeIn(seg(t, 3.10, 3.50)) * (1 - easeOut(seg(t, 8.45, 8.65)));
    f.flip = easeIn(seg(t, 3.50, 4.00)) * (1 - easeOut(seg(t, 8.20, 8.55)));
    f.line =
        easeInOut(seg(t, 4.00, 4.25)) * (1 - easeInOut(seg(t, 7.95, 8.20)));
    f.open =
        easeOutBack(seg(t, 4.25, 4.90), 1.1) *
        (1 - easeInOut(seg(t, 7.45, 7.95)));
    f.halo =
        easeOut(seg(t, 1.45, 1.85)) *
        (1 - f.flip) *
        (1 - easeInOut(seg(t, 8.50, 8.90)));
    for (var i = 0; i < 9; i++) {
      if (i == chosen) continue;
      final a = 1.70 + .045 * (rank[i] - 1);
      final b = 8.60 + .04 * (rank[i] - 1);
      f.gather[i] =
          easeInOut(seg(t, a, a + .60)) *
          (1 - easeOutBack(seg(t, b, b + .55), 1.4));
    }
    f.ranks = rank;

    f.titleGrid =
        (1 - easeIn(seg(t, 1.70, 2.00))) + easeOut(seg(t, 9.00, 9.40));
    f.titleGridY = t < 5
        ? -8 * easeIn(seg(t, 1.70, 2.00))
        : -8 * (1 - easeOut(seg(t, 9.00, 9.40)));
    f.titleField =
        easeOut(seg(t, 4.50, 4.90)) * (1 - easeIn(seg(t, 7.40, 7.70)));
    f.titleFieldY = t < 7.70 ? 8 * (1 - easeOut(seg(t, 4.50, 4.90))) : 8;
    f.askAlpha =
        (1 - easeIn(seg(t, 1.70, 2.00))) +
        easeOut(seg(t, 4.70, 5.05)) * (1 - easeIn(seg(t, 7.40, 7.60))) +
        easeOut(seg(t, 9.10, 9.45));
    f.rings = easeOut(seg(t, 4.66, 4.90)) * (1 - easeIn(seg(t, 7.45, 7.60)));

    final n = typedOverride ?? typed(t);
    f.typed = n;
    f.textAlpha = 1 - easeIn(seg(t, 7.30, 7.50));
    f.toPlaceholder =
        easeInOut(seg(t, 4.75, 5.00)) * (1 - easeIn(seg(t, 7.30, 7.50)));
    f.placeholder = n == 0
        ? easeInOut(seg(t, 4.75, 5.00)) * (1 - easeIn(seg(t, 7.30, 7.45)))
        : 0;
    // Caret: steady while it is the line, blinking while it waits, steady while typing and closing.
    var caret = 1.0;
    if (t >= 4.90 && t < 7.30) {
      if (blinkClock != null) {
        caret = blink(blinkClock);
      } else if (t < 5.60) {
        caret = blink(t - 4.90);
      } else if (t >= 6.95) {
        caret = blink(t - 6.95);
      }
      caret = math.max(caret, seg(t, 7.20, 7.30));
    }
    f.caret = caret;
    f.lineAlpha = seg(f.flip, .86, 1);

    // The grid sheen crosses once while the screen rests.
    f.sheen = t < 1.15 ? seg(t, .15, 1.15) : 0;
    return f;
  }

  /// Reduced motion: the grid (s = 0) or the open field (s = 1), crossfaded.
  static OracleFrame reduced(double s, int chosen) {
    final f = frame(0, chosen, clock: 0);
    final open = frame(5.2, chosen, typedOverride: 0, blinkClock: .1, clock: 0);
    return f
      ..cardAlpha = 1 - s
      ..titleGrid = 1 - s
      ..titleField = s
      ..titleFieldY = 0
      ..open = open.open
      ..line = 1
      ..lineAlpha = 1
      ..fieldAlpha = s
      ..placeholder = 1
      ..toPlaceholder = 1
      ..rings = 1
      ..caret = 1
      ..sheen = 0
      ..reducedField = true;
  }

  /// Opacity of one mark at shimmer clock `c` (glowing marks breathe between 0.45 and 1).
  static double markAlpha(OracleMark m, double c) =>
      m.k <= 0 ? m.dim : m.dim * (.45 + .55 * wave(c, m.k, m.ph));

  // Icons — 56 × 56 boxes, absolute SVG paths (M L C Z), drawn with 1.3 pt round strokes.
  static const icons = <List<OracleMark>>[
    // School: an open book under a fan of rays that ripple left to right.
    [
      OracleMark('M28 41C22 37 14 37 8 39L8 23C14 21 22 21 28 25Z'),
      OracleMark('M28 41C34 37 42 37 48 39L48 23C42 21 34 21 28 25Z'),
      OracleMark('M28 25L28 41'),
      OracleMark('M19.5 19.9L13.9 17.9', glow: true, k: 4, ph: 0.0),
      OracleMark('M21.1 17.2L16.5 13.4', glow: true, k: 4, ph: -0.6),
      OracleMark('M23.5 15.2L20.5 10', glow: true, k: 4, ph: -1.2),
      OracleMark('M26.4 14.1L25.4 8.2', glow: true, k: 4, ph: -1.8),
      OracleMark('M29.6 14.1L30.6 8.2', glow: true, k: 4, ph: -2.4),
      OracleMark('M32.5 15.2L35.5 10', glow: true, k: 4, ph: -3.0),
      OracleMark('M34.9 17.2L39.5 13.4', glow: true, k: 4, ph: -3.6),
      OracleMark('M36.5 19.9L42.1 17.9', glow: true, k: 4, ph: -4.2),
    ],
    // Friends and Family: a constellation of four stars.
    [
      OracleMark('M14 36L28 15L42 32L24 46Z', dim: 0.45),
      OracleMark(
        'M14 32L14.8 35.2L18 36L14.8 36.8L14 40L13.2 36.8L10 36L13.2 35.2Z',
        fill: true,
        glow: true,
        k: 3,
        ph: 0.4,
      ),
      OracleMark(
        'M28 10.5L28.8 14.2L32.5 15L28.8 15.8L28 19.5L27.2 15.8L23.5 15L27.2 14.2Z',
        fill: true,
        glow: true,
        k: 4,
        ph: 2.1,
      ),
      OracleMark(
        'M42 28L42.8 31.2L46 32L42.8 32.8L42 36L41.2 32.8L38 32L41.2 31.2Z',
        fill: true,
        glow: true,
        k: 5,
        ph: 4.0,
      ),
      OracleMark(
        'M24 43.4L24.6 45.4L26.6 46L24.6 46.6L24 48.6L23.4 46.6L21.4 46L23.4 45.4Z',
        fill: true,
        glow: true,
        k: 6,
        ph: 1.3,
      ),
    ],
    // Love: a heart around a pulsing inner heart, two sparkles.
    [
      OracleMark(
        'M28 46C14 36 9 28 13 21C17 14 25 15 28 21C31 15 39 14 43 21C47 28 42 36 28 46Z',
      ),
      OracleMark(
        'M28 36C22 32 20 28 22 25C24 22 27 23 28 26C29 23 32 22 34 25C36 28 34 32 28 36Z',
        fill: true,
        glow: true,
        k: 5,
        ph: 0.9,
      ),
      OracleMark(
        'M12 8.5L12.6 11.4L15.5 12L12.6 12.6L12 15.5L11.4 12.6L8.5 12L11.4 11.4Z',
        fill: true,
        glow: true,
        k: 3,
        ph: 2.6,
      ),
      OracleMark(
        'M45 8L45.6 10.4L48 11L45.6 11.6L45 14L44.4 11.6L42 11L44.4 10.4Z',
        fill: true,
        glow: true,
        k: 4,
        ph: 5.0,
      ),
    ],
    // Career: three arcs that light outward in turn over a four-point star.
    [
      OracleMark(
        'M19 40L19.2 38.2L19.7 36.6L20.5 35L21.6 33.6L23 32.5L24.6 31.7L26.2 31.2L28 31L29.8 31.2L31.4 31.7L33 32.5L34.4 33.6L35.5 35L36.3 36.6L36.8 38.2L37 40',
        glow: true,
        k: 3,
        ph: 0.0,
      ),
      OracleMark(
        'M13 40L13.3 37.1L14.1 34.3L15.5 31.7L17.4 29.4L19.7 27.5L22.3 26.1L25.1 25.3L28 25L30.9 25.3L33.7 26.1L36.3 27.5L38.6 29.4L40.5 31.7L41.9 34.3L42.7 37.1L43 40',
        glow: true,
        k: 3,
        ph: -0.9,
      ),
      OracleMark(
        'M7 40L7.4 35.9L8.6 32L10.5 28.3L13.2 25.2L16.3 22.5L20 20.6L23.9 19.4L28 19L32.1 19.4L36 20.6L39.7 22.5L42.8 25.2L45.5 28.3L47.4 32L48.6 35.9L49 40',
        glow: true,
        k: 3,
        ph: -1.8,
      ),
      OracleMark(
        'M28 29.5L29.1 33.9L33.5 35L29.1 36.1L28 40.5L26.9 36.1L22.5 35L26.9 33.9Z',
        fill: true,
        glow: true,
        k: 5,
        ph: 1.5,
      ),
    ],
    // Life's Greatest Mysteries: an eye with lashes and a glowing pupil.
    [
      OracleMark('M7 30C15 19 41 19 49 30C41 41 15 41 7 30Z'),
      OracleMark(
        'M34 30C34 33.3 31.3 36 28 36C24.7 36 22 33.3 22 30C22 26.7 24.7 24 28 24C31.3 24 34 26.7 34 30Z',
      ),
      OracleMark(
        'M30.6 30C30.6 31.4 29.4 32.6 28 32.6C26.6 32.6 25.4 31.4 25.4 30C25.4 28.6 26.6 27.4 28 27.4C29.4 27.4 30.6 28.6 30.6 30Z',
        fill: true,
        glow: true,
        k: 4,
        ph: 3.1,
      ),
      OracleMark('M19 21L16.5 15.5', glow: true, k: 6, ph: 0.2),
      OracleMark('M28 19L28 12.5', glow: true, k: 6, ph: -0.8),
      OracleMark('M37 21L39.5 15.5', glow: true, k: 6, ph: -1.6),
    ],
    // My Future: a glowing sun on a horizon under flickering rays.
    [
      OracleMark('M6 40L50 40'),
      OracleMark(
        'M35 36C35 39.9 31.9 43 28 43C24.1 43 21 39.9 21 36C21 32.1 24.1 29 28 29C31.9 29 35 32.1 35 36Z',
        fill: true,
        glow: true,
        k: 3,
        ph: 0.6,
      ),
      OracleMark('M16.2 33.9L9.3 32.7', glow: true, k: 5, ph: 0.0),
      OracleMark('M17.6 30L11.5 26.5', glow: true, k: 5, ph: 2.4),
      OracleMark('M20.3 26.8L15.8 21.4', glow: true, k: 5, ph: 0.9),
      OracleMark('M23.9 24.7L21.5 18.1', glow: true, k: 5, ph: 3.6),
      OracleMark('M28 24L28 17', glow: true, k: 5, ph: 1.7),
      OracleMark('M32.1 24.7L34.5 18.1', glow: true, k: 5, ph: 4.4),
      OracleMark('M35.7 26.8L40.2 21.4', glow: true, k: 5, ph: 0.3),
      OracleMark('M38.4 30L44.5 26.5', glow: true, k: 5, ph: 2.9),
      OracleMark('M39.8 33.9L46.7 32.7', glow: true, k: 5, ph: 5.2),
    ],
    // Myself: a hand mirror with a glint.
    [
      OracleMark(
        'M28 7C35 7 39 14 39 21C39 28 35 35 28 35C21 35 17 28 17 21C17 14 21 7 28 7Z',
      ),
      OracleMark('M28 35L28 50'),
      OracleMark('M24.5 38L31.5 38'),
      OracleMark(
        'M21.5 17C22.3 14.2 24 12.4 26.4 11.6',
        glow: true,
        k: 4,
        ph: 1.0,
      ),
      OracleMark(
        'M45 8L45.6 10.4L48 11L45.6 11.6L45 14L44.4 11.6L42 11L44.4 10.4Z',
        fill: true,
        glow: true,
        k: 3,
        ph: 3.7,
      ),
    ],
    // Style: a hanger with two sparkles.
    [
      OracleMark(
        'M28 22C28 18 32 17.5 32 14C32 11 29.5 10 27.5 10.6C26 11.1 25 12.3 25 13.6',
      ),
      OracleMark('M28 22L8 36L48 36Z'),
      OracleMark(
        'M44 12L44.6 14.4L47 15L44.6 15.6L44 18L43.4 15.6L41 15L43.4 14.4Z',
        fill: true,
        glow: true,
        k: 4,
        ph: 0.5,
      ),
      OracleMark(
        'M12 19.4L12.5 21.5L14.6 22L12.5 22.5L12 24.6L11.5 22.5L9.4 22L11.5 21.5Z',
        fill: true,
        glow: true,
        k: 6,
        ph: 2.8,
      ),
    ],
    // Lunch: fork and knife.
    [
      OracleMark('M17 9L17 21C17 25 19 27 21 27L21 49'),
      OracleMark('M21 9L21 21'),
      OracleMark('M25 9L25 21C25 25 23 27 21 27'),
      OracleMark('M36 49L36 9C41 13 42 22 40 29L36 29'),
      OracleMark(
        'M41 8.2L41.5 10.5L43.8 11L41.5 11.5L41 13.8L40.5 11.5L38.2 11L40.5 10.5Z',
        fill: true,
        glow: true,
        k: 5,
        ph: 4.2,
      ),
    ],
  ];

  /// Absolute M, L, C, Z only.
  static Path path(String d) {
    final p = Path();
    final tokens = RegExp(
      r'[MLCZ]|-?[0-9.]+',
    ).allMatches(d).map((m) => m.group(0)!).toList();
    var cmd = 'M';
    final nums = <double>[];
    var first = true;
    void flush() {
      switch (cmd) {
        case 'M':
          for (var i = 0; i + 1 < nums.length; i += 2) {
            if (i == 0) {
              p.moveTo(nums[i], nums[i + 1]);
            } else {
              p.lineTo(nums[i], nums[i + 1]);
            }
          }
        case 'L':
          for (var i = 0; i + 1 < nums.length; i += 2) {
            p.lineTo(nums[i], nums[i + 1]);
          }
        case 'C':
          for (var i = 0; i + 5 < nums.length; i += 6) {
            p.cubicTo(
              nums[i],
              nums[i + 1],
              nums[i + 2],
              nums[i + 3],
              nums[i + 4],
              nums[i + 5],
            );
          }
        case 'Z':
          p.close();
      }
      nums.clear();
    }

    for (final t in tokens) {
      if (t == 'M' || t == 'L' || t == 'C' || t == 'Z') {
        if (!first) flush();
        first = false;
        cmd = t;
      } else {
        nums.add(double.parse(t));
      }
    }
    flush();
    return p;
  }

  static final iconPaths = [
    for (final marks in icons) [for (final m in marks) path(m.d)],
  ];
}

class OracleMark {
  const OracleMark(
    this.d, {
    this.fill = false,
    this.glow = false,
    this.k = 0,
    this.ph = 0,
    this.dim = 1,
  });
  final String d;
  final bool fill;
  final bool glow;

  /// Shimmer cycles per loop (0 = steady), its phase and the base opacity.
  final double k;
  final double ph;
  final double dim;
}

class OracleFrame {
  double clock = 0;
  int chosen = OracleModel.autoChoice;
  List<int> ranks = const [0, 0, 0, 0, 0, 0, 0, 0, 0];
  double press = 0;
  double pick = 0;
  final gather = List.filled(9, 0.0);
  double center = 0;
  double vanish = 0;
  double flip = 0;
  double line = 0;
  double open = 0;
  double halo = 0;
  double lineAlpha = 0;
  double caret = 1;
  int typed = 0;
  double textAlpha = 1;
  double placeholder = 0;
  double toPlaceholder = 0;
  double rings = 0;
  double titleGrid = 1;
  double titleGridY = 0;
  double titleField = 0;
  double titleFieldY = 8;
  double askAlpha = 1;
  double sheen = 0;
  double cardAlpha = 1;
  double fieldAlpha = 1;
  bool reducedField = false;
}

enum _Phase { opening, hold, closing, rest }

typedef _M = OracleModel;

/// Plays the story, hands it to the finger, and returns to the loop 2 s after the last touch.
class OracleDriver {
  double? _epoch;
  double? _storyEpoch;
  bool manual = false;
  _Phase _phase = _Phase.rest;
  double _tm0 = 0;
  double _phaseStart = 0;
  int chosen = _M.autoChoice;
  int _frozenTyped = 0;
  double lastTouch = -100;
  double _shown = 0;
  double _fadeFrom = 0;
  double _fadeStart = -100;

  void reset() {
    _epoch = null;
    _storyEpoch = null;
    manual = false;
    _phase = _Phase.rest;
    _shown = 0;
    _fadeFrom = 0;
    _fadeStart = -100;
  }

  double _clock(double now) => (now - (_epoch ??= now)) % _M.loop;
  double _storyTime(double now) => (now - (_storyEpoch ??= now)) % _M.loop;

  double _manualTime(double now, bool auto) {
    switch (_phase) {
      case _Phase.opening:
        final t = math.min(_tm0 + (now - _phaseStart), 4.90);
        if (t >= 4.90) {
          _phase = _Phase.hold;
          _tm0 = 4.90;
          _phaseStart = now;
          _frozenTyped = 0;
        }
        return t;
      case _Phase.hold:
        if (auto && now - lastTouch > 2 && now - _phaseStart > 2) {
          _startClosing(now);
          return 7.30;
        }
        return _tm0;
      case _Phase.closing:
        final t = math.min(_tm0 + (now - _phaseStart), 9.45);
        if (t >= 9.45) _phase = _Phase.rest;
        return t;
      case _Phase.rest:
        return 0;
    }
  }

  OracleFrame frame(double now, {required bool auto, required bool reduced}) {
    final c = _clock(now);
    if (reduced) return _M.reduced(shownAmount(now), chosen);
    if (manual) {
      final t = _manualTime(now, auto);
      if (_phase == _Phase.rest && auto && now - lastTouch > 2) {
        manual = false;
        _storyEpoch = now;
        return _M.frame(0, _M.autoChoice, clock: c);
      }
      if (_phase == _Phase.rest) return _M.frame(0, chosen, clock: c);
      final blinkClock = _phase == _Phase.hold ? now - _phaseStart : null;
      return _M.frame(
        t,
        chosen,
        typedOverride: _frozenTyped,
        blinkClock: blinkClock,
        clock: c,
      );
    }
    if (!auto) return _M.frame(0, chosen, clock: c);
    return _M.frame(_storyTime(now), _M.autoChoice, clock: c);
  }

  void _startClosing(double now) {
    _phase = _Phase.closing;
    _tm0 = 7.30;
    _phaseStart = now;
  }

  bool isRest(double now, {required bool auto}) {
    if (manual) return _phase == _Phase.rest;
    if (!auto) return true;
    final t = _storyTime(now);
    return t < 1.30 || t >= 9.45;
  }

  /// A tap on card `i` at rest opens it.
  bool pick(int i, double now) {
    lastTouch = now;
    manual = true;
    chosen = i;
    _phase = _Phase.opening;
    _tm0 = 1.30;
    _phaseStart = now;
    _frozenTyped = 0;
    return true;
  }

  /// Any touch while the story plays takes it over where it is.
  void takeOver(double now, {required bool auto}) {
    lastTouch = now;
    if (manual || !auto) return;
    final t = _storyTime(now);
    manual = true;
    chosen = _M.autoChoice;
    _frozenTyped = _M.typed(t);
    if (t >= 1.30 && t < 4.90) {
      _phase = _Phase.opening;
    } else if (t >= 4.90 && t < 7.30) {
      _phase = _Phase.hold;
    } else if (t >= 7.30 && t < 9.45) {
      _phase = _Phase.closing;
    } else {
      _phase = _Phase.rest;
      return;
    }
    _tm0 = t;
    _phaseStart = now;
  }

  /// Back arrow or swipe down on the open field. Returns true when it folds.
  bool close(double now) {
    lastTouch = now;
    if (!manual || _phase != _Phase.hold) return false;
    _startClosing(now);
    return true;
  }

  bool get holding => manual && _phase == _Phase.hold;

  // Reduced motion.
  double shownAmount(double now) {
    final k = _M.seg(now, _fadeStart, _fadeStart + .25);
    return _fadeFrom + (_shown - _fadeFrom) * k;
  }

  void setReduced({required bool open, int? chosen, required double now}) {
    _fadeFrom = shownAmount(now);
    _shown = open ? 1 : 0;
    if (chosen != null) this.chosen = chosen;
    _fadeStart = now;
  }

  bool get reducedOpen => _shown > .5;
}
