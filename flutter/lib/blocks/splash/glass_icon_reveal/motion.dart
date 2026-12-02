import 'dart:math' as math;

import '../../../shared/paint_kit.dart';

/// Stride's launch card. 7 s loop: clear glass 0–1.2; corner flood 1.2–2.6 (0 → 300 pt, cubic
/// in/out); runner trim 1.8–3.0; head 2.9–3.3 (back out); glow 2.4–3.4; sheen 4.2–5.0; drain
/// 5.8–6.6. A tap on the icon restarts at 1.2 s; reduced motion holds the lit 4 s pose.
abstract final class GlassIconRevealMotion {
  static const loop = 7.0;
  static const restTime = 4.0;
  static const tapTime = 1.2;

  static double cubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double back(double x) =>
      1 + 2.8 * math.pow(x - 1, 3) + 1.8 * math.pow(x - 1, 2);
}

/// Every animated value of one moment of the loop.
class GlassIconRevealFrame {
  GlassIconRevealFrame(double t) {
    const m = GlassIconRevealMotion.cubic;
    drain = 1 - m(segment(t, 5.8, 6.6));
    flood = 300 * m(segment(t, 1.2, 2.6)) * drain;
    trim = m(segment(t, 1.8, 3));
    head =
        11 *
        math.max(0, GlassIconRevealMotion.back(segment(t, 2.9, 3.3))) *
        drain;
    glow = m(segment(t, 2.4, 3.4)) * drain;
    sheen = segment(t, 4.2, 5);
    sheenOpacity = sheen > 0 && sheen < 1 ? .5 : 0;
  }

  late final double drain, flood, trim, head, glow, sheen, sheenOpacity;
}
