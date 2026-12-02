import 'dart:math' as math;

/// One frame of the block (CashbackCloudCardMotion.Frame).
class CashbackCloudCardFrame {
  double squeeze = 0, release = 0, rainU = -1, refill = 0;

  /// The share of the cashback already collected.
  double get fraction {
    if (rainU < 0) return 0;
    var n = 0;
    for (var i = 0; i < 6; i++) {
      if (CashbackCloudCardMotion.coinK(rainU, i) >= 1) n++;
    }
    return n / 6 * (1 - refill);
  }
}

abstract final class CashbackCloudCardMotion {
  static const loop = 9.0;

  static double clamp(double v) => math.min(1, math.max(0, v));
  static double smoother(double k) {
    final x = clamp(k);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  static double coinK(double u, int i) => clamp((u - i * .36) / .6);

  /// Writes the scripted loop at [time] into [f].
  static void at(double time, CashbackCloudCardFrame f) {
    final t = time.remainder(loop);
    f.squeeze = t >= 1 && t < 3.8 ? smoother((t - 1) / .3) : 0;
    f.release = t >= 3.8
        ? math.exp(-6 * (t - 3.8)) * math.sin(16 * (t - 3.8)) * .4
        : 0;
    f.rainU = t >= 1.3 && t < 7.2 ? t - 1.3 : -1;
    f.refill = t >= 7.2 ? smoother((t - 7.2) / 1) : 0;
  }
}
