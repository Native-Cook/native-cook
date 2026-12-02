import 'dart:math' as math;
import 'dart:ui';

/// One frame of the film: the flavour position (0, 1, 2 and between), the seconds into the
/// current stop (drives the nuts' fall) and the loop clock (drives the bottle's sway).
typedef NutMilkFlavoursFrame = ({double index, double local, double clock});

/// One flavour's copy and colours: the word is split around the bottle.
typedef NutMilkFlavour = ({
  String left,
  String right,
  String name,
  String line,
  String price,
  int tint,
  int deep,
});

/// A nut on the table: offset from the centre, size, fall delay, turn and how far it sinks.
typedef NutMilkNut = ({
  double dx,
  double size,
  double delay,
  double turn,
  double sink,
});

/// Timing of Nut Milk Flavours: three 2.6 s stops, a 0.9 s fall of the nuts with two bounces and
/// a cubic switch over each stop's 1.9 ... 2.6 s. A drag moves one flavour per 300 points; on
/// release it snaps for 0.35 s, holds 2 s and resumes that flavour at its 1.2 s.
abstract final class NutMilkFlavoursMotion {
  static const loop = 7.8, stop = 2.6, snap = .35, hold = 2.0;

  /// Points of horizontal drag per flavour; the pan starts after 4 points.
  static const dragSpan = 300.0, activation = 4.0;

  static const flavours = <NutMilkFlavour>[
    (
      left: 'Alm',
      right: 'ond',
      name: 'Almond milk',
      line: 'Toasted almonds, a pinch of sea salt. 1 L',
      price: r'$4.20',
      tint: 0xF4EBDD,
      deep: 0x6E4A26,
    ),
    (
      left: 'Haze',
      right: 'lnut',
      name: 'Hazelnut milk',
      line: 'Roasted hazelnuts, no added sugar. 1 L',
      price: r'$4.60',
      tint: 0xEAD9C6,
      deep: 0x5B3519,
    ),
    (
      left: 'Wal',
      right: 'nut',
      name: 'Walnut milk',
      line: 'Cold-pressed walnuts and a little date. 1 L',
      price: r'$4.90',
      tint: 0xE3E6D6,
      deep: 0x3F4A2A,
    ),
  ];

  /// The six nuts, from Swift's sine hash.
  static final List<NutMilkNut> nuts = List.unmodifiable([
    for (var i = 0; i < 6; i++) _nut(i),
  ]);

  static NutMilkNut _nut(int i) {
    double hash(double n) {
      final x = math.sin((i + 1) * 19.31 + n * 7.77) * 43758.5453;
      return x - x.floorToDouble();
    }

    final side = i.isEven ? -1.0 : 1.0;
    return (
      dx: side * (70 + 90 * hash(1)),
      size: 40 + 22 * hash(2),
      delay: i * .1,
      turn: hash(3) * 360,
      sink: hash(4) * 18,
    );
  }

  static double clamp(double x) => math.min(1, math.max(0, x));

  static double mod(double x, double d) => (x % d + d) % d;

  static int wrap(int i) => (i % 3 + 3) % 3;

  /// Cubic in-out.
  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;

  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  /// Flavour [j]'s signed distance from [index], wrapped into -1.5 ... 1.5.
  static double offset(int j, double index) {
    var r = j - mod(index, 3);
    if (r > 1.5) r -= 3;
    if (r <= -1.5) r += 3;
    return r;
  }

  /// The autoplay frame at loop time [t].
  static NutMilkFlavoursFrame stopAt(double t) {
    final k = (t / stop).floorToDouble(), u = t - k * stop;
    return (
      index: k + ease(clamp((u - 1.9) / (stop - 1.9))),
      local: u,
      clock: t,
    );
  }

  /// A nut's height above the table [x] seconds after its fall began.
  static double dropHeight(double x) {
    if (x <= 0) return 260;
    if (x >= .9) return 0;
    if (x < .45) return 260 * (1 - (x / .45) * (x / .45));
    if (x < .72) return 34 * math.sin(math.pi * (x - .45) / .27);
    return 9 * math.sin(math.pi * (x - .72) / .18);
  }

  /// The two colours mixed per channel and rounded, as Swift does.
  static Color mixed(int a, int b, double u) {
    int channel(int shift) =>
        (((a >> shift) & 255) * (1 - u) + ((b >> shift) & 255) * u).round();
    return Color.fromARGB(255, channel(16), channel(8), channel(0));
  }
}
