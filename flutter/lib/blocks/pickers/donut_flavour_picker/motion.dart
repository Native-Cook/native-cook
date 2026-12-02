import 'dart:math' as math;

/// Where the carousel is: [index] counts flavours rolled past (fractional while rolling), and
/// [landed] is the time since the doughnut in front came to rest (it squashes for 0.8 s).
class DonutFlavourPickerFrame {
  DonutFlavourPickerFrame([this.index = 0, this.landed = 1]);
  double index, landed;

  void set(double index, double landed) {
    this.index = index;
    this.landed = landed;
  }
}

class DonutFlavour {
  const DonutFlavour(
    this.word,
    this.name,
    this.notes,
    this.price,
    this.tint,
    this.deep,
    this.image,
  );
  final String word, name, notes, price, image;
  final int tint, deep;

  static const samples = [
    DonutFlavour(
      'Berry',
      'Strawberry glaze',
      'Brioche dough, fresh strawberry icing, white sprinkles.',
      '\$3.20',
      0xFBE1E8,
      0xB0244F,
      'strawberry',
    ),
    DonutFlavour(
      'Cocoa',
      'Dark chocolate',
      'Seventy per cent cocoa glaze with gold sugar pearls.',
      '\$3.40',
      0xF0E2D6,
      0x5A2E16,
      'chocolate',
    ),
    DonutFlavour(
      'Matcha',
      'Matcha drizzle',
      'Ceremonial matcha icing and a white chocolate drizzle.',
      '\$3.60',
      0xE2EFD8,
      0x3D6B2A,
      'matcha',
    ),
  ];
}

/// The numbers and curves of the Swift `DonutFlavourPickerMotion`.
abstract final class DonutFlavourPickerMotion {
  static const loop = 7.2, stop = 2.4, switchAt = 1.6;
  static const size = 290.0, gap = 215.0, snap = .4, hold = 2.0, activate = 4.0;

  static double clamp(double x) => x.clamp(0.0, 1.0);
  static double mod(double x, double n) => ((x % n) + n) % n;
  static int wrap(int i) => ((i % 3) + 3) % 3;

  /// JavaScript's Math.round: halves go up, also below zero.
  static int round(double x) => (x + .5).floor();
  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  /// Signed distance of flavour [j] from the front, in -1.5 ..< 1.5.
  static double offset(int j, double index) {
    var r = j - mod(index, 3);
    if (r > 1.5) r -= 3;
    if (r <= -1.5) r += 3;
    return r;
  }

  /// The landing squash: a damped wobble over the first 0.8 s at rest.
  static double landing(double x) =>
      x <= 0 || x > .8 ? 0 : .06 * math.exp(-7 * x) * math.sin(16 * x);

  /// Each 2.4 s stop holds for 1.6 s, then rolls to the next doughnut in 0.8 s.
  static void carousel(double time, DonutFlavourPickerFrame out) {
    final t = mod(time, loop);
    final k = (t / stop).floorToDouble();
    final u = t - k * stop;
    out.set(k + ease(clamp((u - switchAt) / (stop - switchAt))), u);
  }

  static int mix(int a, int b, double u) {
    var c = 0xFF000000;
    for (final shift in const [16, 8, 0]) {
      c |=
          (((a >> shift) & 255) * (1 - u) + ((b >> shift) & 255) * u).round() <<
          shift;
    }
    return c;
  }
}
