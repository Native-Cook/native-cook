import 'dart:math' as math;

/// FruitSmoothieCarouselMath: the loop's selection, the snap spring and the tab row.
abstract final class FruitSmoothieCarouselMotion {
  static const loop = 8.0;
  static const flavors = [
    'Strawberry',
    'Blueberry',
    'Orange',
    'Kiwi',
    'Apricot',
  ];
  static const art = ['strawberry', 'blueberry', 'orange', 'kiwi', 'apricot'];
  static const tops = [0xEE91B0, 0xA8B8F1, 0xFFE690, 0xDAF78B, 0xF5D5BE];
  static const bottoms = [0xD26388, 0x6F83D1, 0xF2B751, 0xB7DF60, 0xE2A18F];
  static const _tabX = <double>[63, 196, 315, 420, 505];
  static const _tabW = <double>[106, 92, 78, 58, 70];

  static double clamp(double x, [double lower = 0, double upper = 1]) =>
      math.min(upper, math.max(lower, x));
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static int wrap(int index) => (index % 5 + 5) % 5;

  /// The scripted selection: one step every 1.6 s, each a 0.6 s smoothstep, 0 to 5 over the loop.
  static double automatic(double seconds) {
    final t = math.max(0.0, seconds) % loop;
    final slot = (t / 1.6).floorToDouble();
    return slot + smooth((t - slot * 1.6 - 1) / .6);
  }

  static double spring(double progress) {
    if (progress >= 1) return 1;
    final u = math.max(0.0, progress);
    const a = 5.15, b = 3.59;
    final end = 1 - math.exp(-a) * (math.cos(b) + a / b * math.sin(b));
    return (1 -
            math.exp(-a * u) * (math.cos(b * u) + a / b * math.sin(b * u))) /
        end;
  }

  static int mixedColor(int from, int to, double value) {
    final t = clamp(value);
    int channel(int shift) {
      final a = (from >> shift) & 255, b = (to >> shift) & 255;
      return (a + (b - a) * t).round();
    }

    return channel(16) << 16 | channel(8) << 8 | channel(0);
  }

  static double tabX(int index) =>
      _tabX[wrap(index)] + (index / 5).floorToDouble() * 575;
  static double tabShift(double selection) {
    final index = selection.floor();
    final fraction = selection - index;
    return tabX(index) + (tabX(index + 1) - tabX(index)) * fraction - 63;
  }

  static double tabWidth(int index) => _tabW[wrap(index)];
}
