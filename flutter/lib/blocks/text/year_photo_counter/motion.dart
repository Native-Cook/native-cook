import 'dart:math' as math;

/// One stop of the exhibition: the year, its caption and the room's colour.
class YearPhotoCounterEra {
  const YearPhotoCounterEra(
    this.year,
    this.title,
    this.text,
    this.background,
    this.tilt,
  );
  final int year;
  final String title, text;
  final int background;

  /// The print's resting turn, degrees.
  final double tilt;
}

/// Four 2.2 s stops make an 8.8 s loop: hold 1.4 s, then change over 0.8 s. Digit i rolls
/// forward over 0.5 s after a 0.08 * i s delay (ease-in-out cubic). The outgoing print flies left
/// 420 pt and turns -24° over 0.45 s (cubic in); after 0.25 s the incoming one drops 160 pt from
/// scale 1.15 and lands over 0.55 s (ease-out back 1.4). Swipe 240 pt per stop; a release snaps
/// over 0.4 s, holds 2 s, then the loop carries on from that era.
abstract final class YearPhotoCounterMotion {
  static const loop = 8.8;
  static const stop = 2.2;
  static const per = 240.0;
  static const snap = .4;
  static const hold = 2.0;
  static const ink = 0x1E1A16;
  static const paper = 0xFBF8F1;

  static const eras = [
    YearPhotoCounterEra(
      1905,
      'The box camera',
      'Folded wood and leather. One roll, eight pictures, a week to develop.',
      0xECE5D8,
      -5,
    ),
    YearPhotoCounterEra(
      1957,
      'The city scooter',
      'Mint paint, chrome trim and a spare wheel strapped to the back.',
      0xE1ECE3,
      4,
    ),
    YearPhotoCounterEra(
      1984,
      'The pocket tape player',
      'Ninety minutes of music, and a pencil to wind the tape back.',
      0xEFE0E4,
      -3,
    ),
    YearPhotoCounterEra(
      2021,
      'The wireless earbuds',
      'Two grams each. Lost behind the sofa within a month.',
      0xDFE4EE,
      6,
    ),
  ];

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double back(double x) =>
      1 + 2.4 * math.pow(x - 1, 3) + 1.4 * math.pow(x - 1, 2);

  static int wrap(int x) => ((x % 4) + 4) % 4;

  static double mod(double x, double n) => ((x % n) + n) % n;

  /// The era position at loop time [t]: whole numbers while holding, fractions while changing.
  static double index(double t) {
    final k = (t / stop).floorToDouble();
    return k + clamp((t - k * stop - 1.4) / .8);
  }

  static int digit(int year, int i) => year ~/ const [1000, 100, 10, 1][i] % 10;

  /// Swift's per-channel mix, rounded to whole channel values.
  static int mix(int a, int b, double u) {
    int channel(int shift) =>
        (((a >> shift) & 255) * (1 - u) + ((b >> shift) & 255) * u).round();
    return channel(16) << 16 | channel(8) << 8 | channel(0);
  }
}

/// The block's two bundled faces.
abstract final class YearPhotoCounterFont {
  static const display = 'YearPhotoCounterArchivoExpandedBlack';
  static const mono = 'YearPhotoCounterJetBrainsMonoMedium';
}
