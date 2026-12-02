import 'dart:math' as math;

/// One calculator theme: the card, three key roles (digit, function, operator), the display ink and the
/// ring colour a key shows while it is hollow.
class KeypadThemeWaveTheme {
  const KeypadThemeWaveTheme(
    this.name,
    this.bg,
    this.digit,
    this.digitInk,
    this.fn,
    this.fnInk,
    this.op,
    this.opInk,
    this.display,
    this.ring,
  );

  final String name;
  final int bg, digit, digitInk, fn, fnInk, op, opInk, display, ring;

  int fill(int role) => role == 1 ? fn : (role == 2 ? op : digit);
  int ink(int role) => role == 1 ? fnInk : (role == 2 ? opInk : digitInk);
}

/// A theme change: when, to which theme, and from which side (+1 the new swatch came from the right).
class KeypadThemeWaveChange {
  const KeypadThemeWaveChange(this.at, this.to, this.dir);
  final double at;
  final int to, dir;
}

/// What one frame shows.
class KeypadThemeWaveScene {
  double now = 0;
  int base = KeypadThemeWaveModel.home;
  List<KeypadThemeWaveChange> changes = const [];

  /// The strip's position in swatches (wraps every `themes.length`).
  double scroll = KeypadThemeWaveModel.home.toDouble();
  String display = '0';

  /// The time each key was last pressed (index row * 5 + column).
  List<double> presses = KeypadThemeWaveModel.noPresses;
  bool reduced = false;
}

/// One key's look at progress u of its change.
class KeypadThemeWaveLook {
  double oldR = 0,
      oldLabel = 0,
      ring = 0,
      ringLabel = 0,
      newR = 0,
      newLabel = 0;
  double scale = 1, mix = 1;
}

/// Keypad Theme Wave — the pure part: palettes, the keypad, the strip's layout, the timing of a theme
/// change and the autoPlay timeline (the Swift `KeypadThemeWaveModel`).
abstract final class KeypadThemeWaveModel {
  static const double loop = 10;

  static const themes = [
    KeypadThemeWaveTheme(
      'Paper',
      0xE8E7EA,
      0xBEBDC3,
      0x2C2C31,
      0xBEBDC3,
      0x2C2C31,
      0x8F8E95,
      0xFFFFFF,
      0x2C2C31,
      0x75747B,
    ),
    KeypadThemeWaveTheme(
      'Classic',
      0xDCD8D0,
      0xA9A49B,
      0x26241F,
      0xF0532F,
      0xFFFFFF,
      0x383532,
      0xFFFFFF,
      0x1F1D1A,
      0x5E5A53,
    ),
    KeypadThemeWaveTheme(
      'Garden',
      0x23A05A,
      0xF5F2E6,
      0x1F5F38,
      0xF26A2A,
      0xFFFFFF,
      0xE3392F,
      0xFFFFFF,
      0xFFFFFF,
      0xE6F6EA,
    ),
    KeypadThemeWaveTheme(
      'Marigold',
      0xF8B33C,
      0xFFF8EA,
      0x3A2A12,
      0xE2432D,
      0xFFFFFF,
      0x2B6FBE,
      0xFFFFFF,
      0xD93A22,
      0x7A4E0E,
    ),
    KeypadThemeWaveTheme(
      'Lilac',
      0xD0C2F9,
      0x9B7CF1,
      0xFFFFFF,
      0x9B7CF1,
      0xFFFFFF,
      0xCFF24B,
      0x3D3470,
      0x5B46C2,
      0x6A55C9,
    ),
    KeypadThemeWaveTheme(
      'Sky',
      0x6CCAF4,
      0x2F9AD5,
      0xF2FAFF,
      0x2F9AD5,
      0xF2FAFF,
      0xF26C22,
      0xFFFFFF,
      0x145C88,
      0x1F6F9C,
    ),
    KeypadThemeWaveTheme(
      'Mint',
      0x7DE8D6,
      0x1DA388,
      0xF2FFFB,
      0x137E69,
      0xFFFFFF,
      0x55D3B9,
      0x0F5A4B,
      0x0F5A4B,
      0x167D6A,
    ),
    KeypadThemeWaveTheme(
      'Meadow',
      0x68D877,
      0x41BC55,
      0xF3FFF4,
      0x2E9C43,
      0xF3FFF4,
      0xA6EC7A,
      0x1F5A28,
      0x1F5A28,
      0x2B8A3C,
    ),
    KeypadThemeWaveTheme(
      'Lemon',
      0xFADA5E,
      0xF6A623,
      0xFFFFFF,
      0xF6A623,
      0xFFFFFF,
      0xE8562A,
      0xFFFFFF,
      0x8A5A00,
      0xA8740E,
    ),
    KeypadThemeWaveTheme(
      'Night',
      0x1D1C1B,
      0x3A3936,
      0xF3F1EC,
      0x5A5854,
      0xF3F1EC,
      0x8E8B85,
      0x1D1C1B,
      0xF3F1EC,
      0x8A8782,
    ),
  ];
  static int get count => themes.length;

  /// The resting theme: Classic.
  static const home = 1;

  static final noPresses = List<double>.filled(20, -1e9);

  // MARK: Keypad

  /// Labels, row by row; "" is the wordmark's cell.
  static const labels = [
    ['AC', '7', '8', '9', '÷'],
    ['±', '4', '5', '6', '×'],
    ['%', '1', '2', '3', '−'],
    ['', '0', '.', '=', '+'],
  ];

  /// 0 digit, 1 function (AC ± %), 2 operator (÷ × − + =).
  static int role(int r, int c) {
    if (c == 0) return 1;
    if (c == 4 || (r == 3 && c == 3)) return 2;
    return 0;
  }

  static bool isKey(int r, int c) => !(r == 3 && c == 0);

  static const keyRadius = 25.0;
  static const pitch = 59.0;

  // MARK: Timing of a change

  static const keyDur = .64;
  static const keyLead = .08;
  static const keyStagger = .06;
  static const revealDur = .62;

  /// After this a change is complete everywhere and can become the base.
  static const settle = 1.3;
  static const reducedDur = .25;

  /// The diagonal a key sits on, counted from the corner the colour comes from (0 … 7).
  static int diagonal(int r, int c, int dir) => (3 - r) + (dir > 0 ? 4 - c : c);

  static double keyDelay(int r, int c, int dir) =>
      keyLead + keyStagger * diagonal(r, c, dir);

  /// One key's transition: the theme it leaves, the one it goes to, and its progress (1 = done).
  static (int, int, double) keyState(KeypadThemeWaveScene s, int r, int c) {
    var from = s.base, to = s.base, prev = s.base;
    var u = 1.0;
    for (final ch in s.changes) {
      final start = ch.at + (s.reduced ? 0 : keyDelay(r, c, ch.dir));
      if (s.now >= start) {
        from = prev;
        to = ch.to;
        u = math.min(1, (s.now - start) / (s.reduced ? reducedDur : keyDur));
      }
      prev = ch.to;
    }
    return (from, to, u);
  }

  /// What a key draws at progress u of its change (written into [l]).
  static void look(double u, bool reduced, KeypadThemeWaveLook l) {
    l
      ..oldR = 0
      ..oldLabel = 0
      ..ring = 0
      ..ringLabel = 0
      ..newR = 0
      ..newLabel = 0
      ..scale = 1
      ..mix = 1;
    const r = keyRadius;
    if (reduced) {
      l
        ..mix = easeInOutCubic(u)
        ..newR = r
        ..newLabel = 1;
      return;
    }
    if (u >= 1) {
      l
        ..newR = r
        ..newLabel = 1;
      return;
    }
    final drain = easeInCubic(seg(u, 0, .28));
    l.oldR = r * (1 - drain);
    l.oldLabel = 1 - seg(u, 0, .15);
    final v = seg(u, .46, 1);
    final grow = easeOutBack(v, 1.9);
    l.newR = r * grow;
    l.ring = seg(u, .06, .2) * (1 - seg(grow, .85, 1));
    final swap = seg(v, .25, .6);
    l.ringLabel = seg(u, .12, .26) * (1 - swap);
    l.newLabel = swap;
    final dip = easeOutCubic(seg(u, 0, .28));
    l.scale = 1 - .08 * dip * (1 - grow);
  }

  /// The press dip of a key tapped [tau] seconds ago: 0 at rest, 1 fully pressed.
  static double press(double tau) {
    if (tau < 0 || tau > .5) return 0;
    if (tau < .07) return easeOutCubic(tau / .07);
    return 1 - easeOutBack(seg(tau, .07, .4), 1.6);
  }

  /// The reveal radius of a change [tau] seconds old, as a fraction of the card's diagonal.
  static double reveal(double tau) {
    if (tau <= 0) return 0;
    final x = math.min(1.0, tau / revealDur);
    return (1 - math.cos(math.pi * x)) / 2;
  }

  // MARK: The strip

  static const swatchPitch = 34.0;

  /// Distance of swatch i from the centre, in swatches, wrapped into [−count/2, count/2).
  static double wrap(double d) {
    final n = count.toDouble();
    var x = (d + n / 2).remainder(n);
    if (x < 0) x += n;
    return x - n / 2;
  }

  static int mod(int i) => ((i % count) + count) % count;

  /// Horizontal offset of a swatch d swatches from the centre (the centred one is wider and pushes the others).
  static double swatchX(double d) {
    final a = math.min(d.abs(), 1.0);
    return d * swatchPitch + (d < 0 ? -1 : 1) * a * 8;
  }

  // MARK: Springs

  /// An underdamped spring from x0 with speed v0 towards 0, after tau seconds.
  static double spring(
    double x0,
    double v0,
    double tau, {
    double response = .5,
    double damping = .8,
  }) {
    if (tau <= 0) return x0;
    final w = 2 * math.pi / response;
    final z = damping;
    final wd = w * math.sqrt(1 - z * z);
    final e = math.exp(-z * w * tau);
    return e *
        (x0 * math.cos(wd * tau) +
            ((v0 + z * w * x0) / wd) * math.sin(wd * tau));
  }

  static double springVelocity(double x0, double v0, double tau) {
    const h = .001;
    final lo = math.max(0.0, tau - h);
    return (spring(x0, v0, tau + h) - spring(x0, v0, lo)) / (tau + h - lo);
  }

  // MARK: autoPlay

  /// The strip's moves: start time, from, to (unwrapped swatch positions).
  static const autoMoves = <(double, double, double)>[
    (1.0, 1, 3), // Classic → Marigold
    (3.2, 3, 4), // → Lilac
    (5.2, 4, 6), // → Mint
    (7.2, 6, 1), // back to Classic
  ];

  /// Each move sends its wave a moment after the strip starts to travel.
  static const waveAfterMove = .15;

  static final autoChanges = [
    for (final m in autoMoves)
      KeypadThemeWaveChange(
        m.$1 + waveAfterMove,
        mod(m.$3.toInt()),
        m.$3 > m.$2 ? 1 : -1,
      ),
  ];

  /// Strip position, speed and target at loop time t.
  static (double, double, double) autoScroll(double t) {
    var s = autoMoves[0].$2, v = 0.0, target = s;
    for (final m in autoMoves) {
      if (t < m.$1) continue;
      final x0 = m.$2 - m.$3;
      s = m.$3 + spring(x0, 0, t - m.$1);
      v = springVelocity(x0, 0, t - m.$1);
      target = m.$3;
    }
    return (s, v, target);
  }

  /// The loop's frame at time t, written into [s].
  static void autoScene(
    double t,
    KeypadThemeWaveScene s,
    List<KeypadThemeWaveChange> into,
  ) {
    into.clear();
    for (final c in autoChanges) {
      if (c.at <= t) into.add(c);
    }
    s
      ..now = t
      ..base = home
      ..changes = into
      ..scroll = autoScroll(t).$1
      ..display = '0'
      ..presses = noPresses
      ..reduced = false;
  }

  // MARK: Curves

  static double seg(double t, double a, double b) =>
      math.min(math.max((t - a) / (b - a), 0.0), 1.0);
  static double easeInCubic(double x) => x * x * x;
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;
  static double easeOutBack(double x, double s) {
    final y = x - 1;
    return 1 + (s + 1) * y * y * y + s * y * y;
  }

  static double lerp(double a, double b, double t) => a + (b - a) * t;

  /// The two colours mixed in sRGB, as 0xRRGGBB.
  static int mixHex(int a, int b, double t) {
    int ch(int s) => lerp(
      ((a >> s) & 0xFF).toDouble(),
      ((b >> s) & 0xFF).toDouble(),
      t,
    ).round().clamp(0, 255);
    return ch(16) << 16 | ch(8) << 8 | ch(0);
  }
}

/// The tiny calculator behind the preview's keys.
class KeypadThemeWaveCalc {
  String display = '0';
  double? acc;
  String? op;
  bool fresh = true;

  static const maxDigits = 9;

  double get value => double.tryParse(display.replaceAll('−', '-')) ?? 0;

  void clear() {
    display = '0';
    acc = null;
    op = null;
    fresh = true;
  }

  void press(String key) {
    if (display == 'Error' && key != 'AC') clear();
    switch (key) {
      case 'AC':
        clear();
      case '0' || '1' || '2' || '3' || '4' || '5' || '6' || '7' || '8' || '9':
        if (fresh || display == '0') {
          display = key;
          fresh = false;
        } else if (_digits < maxDigits) {
          display += key;
        }
      case '.':
        if (fresh) {
          display = '0.';
          fresh = false;
        } else if (!display.contains('.') && _digits < maxDigits) {
          display += '.';
        }
      case '±':
        if (display == '0') return;
        display = display.startsWith('−') ? display.substring(1) : '−$display';
      case '%':
        display = format(value / 100);
      case '÷' || '×' || '−' || '+':
        final o = op, a = acc;
        if (o != null && a != null && !fresh)
          display = format(apply(o, a, value));
        acc = value;
        op = key;
        fresh = true;
      case '=':
        final o = op, a = acc;
        if (o != null && a != null) {
          display = format(apply(o, a, value));
          acc = null;
          op = null;
        }
        fresh = true;
    }
  }

  /// The delete tag: drops the last character.
  void backspace() {
    if (fresh || display == 'Error') return;
    display = display.substring(0, display.length - 1);
    if (display.isEmpty || display == '−') display = '0';
  }

  int get _digits => display
      .split('')
      .where((c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57)
      .length;

  static double apply(String op, double a, double b) => switch (op) {
    '÷' => b == 0 ? double.nan : a / b,
    '×' => a * b,
    '−' => a - b,
    _ => a + b,
  };

  /// At most nine characters, the minus sign written as "−".
  static String format(double x) {
    if (!x.isFinite) return 'Error';
    String? s;
    if (x == x.roundToDouble() && x.abs() < 1e9) {
      s = x.toInt().toString();
    } else {
      for (var d = 8; d >= 0; d--) {
        var t = x.toStringAsFixed(d);
        if (t.contains('.')) {
          while (t.endsWith('0')) {
            t = t.substring(0, t.length - 1);
          }
          if (t.endsWith('.')) t = t.substring(0, t.length - 1);
        }
        if (t.length <= 9) {
          s = t;
          break;
        }
      }
    }
    if (s == null) return 'Error';
    if (s == '-0') s = '0';
    return s.replaceAll('-', '−');
  }
}
