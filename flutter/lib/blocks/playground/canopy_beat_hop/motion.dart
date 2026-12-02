import 'dart:math' as math;

/// The course, palettes and clock of the rhythm hop (Swift's `CanopyBeatHopFrame` numbers), in the
/// 393 × 852 model space.
abstract final class CanopyBeatHopModel {
  static const loop = 10.0;
  static const width = 393.0;
  static const height = 852.0;

  static const lanes = [
    0.0, 0.45, -0.45, -0.8, 0.0, 0.8, 0.85, -0.85, 0.85, -0.85, 0.85, -0.85, //
    0.85, 0.0, -0.65, 0.65, -1.6, 0.0, 1.6, 0.0, -1.6, 0.0, 0.45, 0.0,
  ];
  static const faces = [0x8CFFCB, 0x91CBFF, 0xF58CF4, 0xFFE395, 0x8CFFCB];
  static const neons = [0x00FFAB, 0x2AAEFF, 0xF82AEB, 0xFFC22D, 0x00FFAB];
  static const grounds = [0x0FB36B, 0x165FA5, 0xA00E9B, 0xAC7417, 0x0FB36B];
  static const artwork = ['day', 'night', 'violet', 'amber'];

  /// Rows that score PERFECT, and their combo count.
  static const perfectRows = [2, 3, 4, 9, 10, 18];

  /// Touch travel: 24 tile spacings in 8.38 s.
  static const manualSpeed = 24 / 8.38;

  static double smooth(double value) {
    final f = value.clamp(0.0, 1.0);
    return f * f * (3 - 2 * f);
  }

  static int index(int n) => (n % 24 + 24) % 24;

  static double lane(int n) => lanes[index(n)];

  /// Tile spacings travelled at loop time [time]: rests 0.75 s, 8.5 s of travel with 120 ms ramps.
  static double progressAt(double time) {
    final q = ((time - .75) / 8.5).clamp(0.0, 1.0);
    const r = .12 / 8.5;
    final integrated = q < r
        ? q * q / (2 * r)
        : (q > 1 - r ? 1 - r - (1 - q) * (1 - q) / (2 * r) : q - r / 2);
    return integrated / (1 - r) * 24;
  }

  /// The palette and the blend toward the next one at [time].
  static (int, double) palette(double time) {
    if (time < 2.15) return (0, 0);
    if (time < 4.15) return (0, smooth((time - 2.15) / .35));
    if (time < 6.15) return (1, smooth((time - 4.15) / .35));
    if (time < 8.15) return (2, smooth((time - 6.15) / .35));
    return (3, smooth((time - 8.15) / .35));
  }

  /// A channel blend of two hex colours as 0xRRGGBB.
  static int blend(int a, int b, double f) {
    var out = 0;
    for (final shift in const [16, 8, 0]) {
      final x = (a >> shift) & 255, y = (b >> shift) & 255;
      out |= (x + (y - x) * f).round().clamp(0, 255) << shift;
    }
    return out;
  }

  static double easeOutCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
}
