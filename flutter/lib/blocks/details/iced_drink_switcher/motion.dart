import 'dart:math' as math;
import 'dart:ui';

/// One drink of the carousel.
class IcedDrink {
  const IcedDrink(
    this.word,
    this.name,
    this.line,
    this.price,
    this.tint,
    this.deep,
  );
  final String word, name, line, price;
  final int tint, deep;
}

/// One drawn frame: the carousel position (0, 1, 2 = matcha, coffee, cocoa; fractions between)
/// and the loop clock that drives the bob and the drift.
class IcedDrinkFrame {
  double index = 0, clock = 0;

  void set(double index, double clock) {
    this.index = index;
    this.clock = clock;
  }
}

/// An ingredient floating around a glass, from the Swift build's seeded hash.
class IcedDrinkBit {
  const IcedDrinkBit(
    this.dx,
    this.dy,
    this.size,
    this.depth,
    this.turn,
    this.phase,
  );
  final double dx, dy, size, depth, turn, phase;
}

/// The Swift build's timing: each drink holds 1.8 s, then switches with an ease-in-out cubic over
/// 0.7 s (2.5 s a stop, 7.5 s loop); glasses bob three times a loop, ingredients drift twice.
abstract final class IcedDrinkSwitcherMotion {
  static const loop = 7.5;
  static const stop = 2.5;
  static const snap = .35;
  static const hold = 2.0;

  /// Points of horizontal swipe per drink.
  static const swipe = 300.0;

  static const drinks = [
    IcedDrink(
      'MATCHA',
      'Iced Matcha Latte',
      'Stone-ground matcha, oat milk, a little honey.',
      r'$5.40',
      0xDDEFD1,
      0x2F6B2A,
    ),
    IcedDrink(
      'COFFEE',
      'Iced Cold Brew',
      'Steeped for 18 hours, finished with whole milk.',
      r'$4.80',
      0xF1E3D2,
      0x6A3B1D,
    ),
    IcedDrink(
      'COCOA',
      'Iced Cocoa Cream',
      'Dark cocoa, cold milk and a cloud of cream.',
      r'$5.10',
      0xECD5C8,
      0x5B271A,
    ),
  ];

  static final bits = List<IcedDrinkBit>.unmodifiable(
    List.generate(8, (i) {
      double hash(double n) {
        final x = math.sin((i + 1) * 31.17 + n * 11.73) * 43758.5453;
        return x - x.floorToDouble();
      }

      final angle = i / 8 * math.pi * 2 + (hash(1) - .5) * .6;
      final radius = 120 + 60 * hash(2);
      return IcedDrinkBit(
        math.cos(angle) * radius,
        math.sin(angle) * radius * 1.15 - 10,
        44 + 46 * hash(3),
        hash(4),
        hash(5) * 360,
        hash(6) * math.pi * 2,
      );
    }),
  );

  static double clamp(double x) => math.min(1, math.max(0, x));

  static double mod(double x, double period) =>
      ((x.remainder(period)) + period).remainder(period);

  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double index(double clock) {
    final k = (clock / stop).floorToDouble();
    return k + ease(clamp((clock - k * stop - 1.8) / .7));
  }

  static double offset(int drink, double index) {
    var r = drink - mod(index, 3);
    if (r > 1.5) r -= 3;
    if (r <= -1.5) r += 3;
    return r;
  }

  /// The tint (or the deep colour) between the two drinks around [index], rounded per channel.
  static Color mixed(double index, {required bool deep}) {
    final base = index.floorToDouble();
    final a = drinks[mod(base, 3).toInt()],
        b = drinks[mod(base + 1, 3).toInt()];
    final from = deep ? a.deep : a.tint, to = deep ? b.deep : b.tint;
    final u = index - base;
    int channel(int shift) {
      final start = (from >> shift) & 255, end = (to >> shift) & 255;
      return (start * (1 - u) + end * u + .5).floor();
    }

    return Color.fromARGB(255, channel(16), channel(8), channel(0));
  }
}
