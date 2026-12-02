import 'dart:math' as math;

/// The eight-second clock and the touch model of the Swift build, in seconds and screen points.
abstract final class KiteWindCardMotion {
  static const loop = 8.0;
  static const winds = [10.0, 12, 15, 18, 21, 24, 26, 22, 17, 12];

  static double seg(double t, double a, double b) =>
      math.min(1, math.max(0, (t - a) / (b - a)));
  static double out(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double quad(double x) =>
      x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;
  static double phase(double c) => c - (c / 8).floorToDouble() * 8;

  static double wind(double p) {
    final q = math.min(9.0, math.max(0.0, p));
    final i = math.min(8, q.toInt());
    return winds[i] + (winds[i + 1] - winds[i]) * (q - i);
  }

  static String hour(double p) {
    final h = math.min(9, math.max(0, p.round())) + 9;
    return h < 12 ? '$h am' : '${h == 12 ? 12 : h - 12} pm';
  }

  /// The hour slider's position in the loop: 12 pm, glide to 3 pm, hold, glide back.
  static double loopP(double t) {
    if (t < 1.2) return 3;
    if (t < 3.2) return 3 + 3 * quad(seg(t, 1.2, 3.2));
    if (t < 4.6) return 6;
    if (t < 6.4) return 6 - 3 * quad(seg(t, 4.6, 6.4));
    return 3;
  }
}

typedef _M = KiteWindCardMotion;

/// One drawn frame: slider position, loop time, the ghost finger's strength and the kite's pull.
class KiteWindFrame {
  double p = 3, t = 0, finger = 0, x = 0, y = 0;

  void set(double p, double t, double finger, double x, double y) {
    this.p = p;
    this.t = t;
    this.finger = finger;
    this.x = x;
    this.y = y;
  }
}

/// The Swift `Touch` model: the loop until a finger takes over, then a dragged or eased slider and
/// a kite that springs back after a pull; 2 s after the last touch it eases to 12 pm and hands the
/// block back to the loop once the loop reaches its rest stretch.
class KiteWindTouch {
  bool manual = false, dragging = false, pulling = false;
  double last = -100, p0 = 3, dx = 0, from = 3, to = 3, at = -100;
  double duration = .35;
  double kx = 0, ky = 0, kFromX = 0, kFromY = 0, kAt = -100;

  void reset() {
    manual = dragging = pulling = false;
    last = -100;
    p0 = from = to = 3;
    dx = kx = ky = kFromX = kFromY = 0;
    at = kAt = -100;
    duration = .35;
  }

  double p(double c) => dragging
      ? math.min(9, math.max(0, p0 + dx / 31.4))
      : from + (to - from) * _M.out(_M.seg(c, at, at + duration));

  double pullX(double c) => pulling ? kx : kFromX * _pullK(c);
  double pullY(double c) => pulling ? ky : kFromY * _pullK(c);

  double _pullK(double c) {
    final u = c - kAt;
    if (u < 0 || u > 1.2) return 0;
    return math.exp(-7 * u) * math.cos(12 * u);
  }

  void frame(double c, bool reduced, KiteWindFrame out) {
    final t = reduced ? 0.0 : _M.phase(c);
    if (!manual) {
      final f =
          _M.seg(t, 1, 1.2) * (1 - _M.seg(t, 3.2, 3.4)) +
          _M.seg(t, 4.4, 4.6) * (1 - _M.seg(t, 6.4, 6.6));
      out.set(reduced ? 3 : _M.loopP(t), t, reduced ? 0 : f, 0, 0);
      return;
    }
    out.set(p(c), t, 0, reduced ? 0 : pullX(c), reduced ? 0 : pullY(c));
  }

  double _shownP(double c, bool reduced) {
    if (manual) return p(c);
    return reduced ? 3 : _M.loopP(_M.phase(c));
  }

  void takeOver(double c, bool reduced) {
    last = c;
    if (manual) return;
    final current = _shownP(c, reduced);
    manual = true;
    from = to = current;
    at = c;
  }

  void go(double target, double c, bool reduced) {
    from = p(c);
    to = math.min(9, math.max(0, target));
    at = c;
    duration = .35;
    if (reduced) from = to;
    dragging = false;
    last = c;
  }

  void step(double c, bool auto, bool reduced) {
    if (!manual ||
        !auto ||
        reduced ||
        dragging ||
        pulling ||
        c - last < 2 ||
        c < at + duration ||
        c < kAt + 1.2) {
      return;
    }
    if ((p(c) - 3).abs() > .001) {
      final previous = last;
      go(3, c, false);
      last = previous;
      duration = .6;
    } else if (_M.phase(c) >= 6.6 || _M.phase(c) < 1) {
      reset();
    }
  }

  /// Whether a touch animation is still running at [c] (the slider's ease or the kite's spring).
  bool animating(double c) =>
      dragging || pulling || c < at + duration || c < kAt + 1.2;
}
