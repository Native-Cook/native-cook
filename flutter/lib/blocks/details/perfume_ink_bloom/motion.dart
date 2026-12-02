import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Copy, layout and the film of the Swift build (PerfumeInkBloomTheme / PerfumeInkBloomMotion).
abstract final class PerfumeInkBloomMotion {
  static const loop = 10.0, rate = 240.0, sloshW = 9.0, sloshZ = .16;
  static const name = 'Azure Tide Bloom';
  static const body =
      'Bottled by a small house on the coast: bright citrus over a soft vanilla heart, worn close and lasting into the evening.';

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double out(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double timing(double p) =>
      p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;

  static double leanAt(double t) {
    if (t < 7.1) return 0;
    if (t < 7.7) return -.22 * ease(seg(t, 7.1, 7.7));
    if (t < 8.4) return -.22 + .4 * ease(seg(t, 7.7, 8.4));
    final u = t - 8.4;
    return .18 * math.exp(-3.2 * u) * math.cos(7 * u);
  }

  /// The same two-pass 240 Hz semi-implicit Euler table as Swift, periodic carry included.
  static final Float64List slosh = () {
    final n = (loop * rate).round();
    const dt = 1 / rate;
    final out = Float64List(n);
    var x = 0.0, v = 0.0;
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < n; i++) {
        final t = i * dt;
        final a =
            (leanAt(t + dt) - 2 * leanAt(t) + leanAt(math.max(0, t - dt))) /
            (dt * dt);
        v += (-sloshW * sloshW * x - 2 * sloshZ * sloshW * v - a * .06) * dt;
        x += v * dt;
        if (pass == 1) out[i] = x;
      }
    }
    return out;
  }();

  static PerfumeInkBloomFrame frameAt(double t, [PerfumeInkBloomFrame? into]) {
    final s = (into ?? PerfumeInkBloomFrame())..clear();
    s.press = out(seg(t, .75, .95)) * (1 - out(seg(t, .95, 1.2)));
    s.age = t >= .75 && t < 7.2 ? t - .75 : -1;
    s.condense = ease(seg(t, 1.9, 3.2));
    s.evaporate = seg(t, 5.6, 6.8);
    s.tilt = leanAt(t);
    s.slosh = slosh[(t * rate + .5).floor().clamp(0, slosh.length - 1)];
    final f0 = out(seg(t, .55, .71)) * (1 - out(seg(t, 1.2, 1.36)));
    if (f0 > s.finger) {
      s.finger = f0;
      s.press2 = s.press;
    }
    final f1 = out(seg(t, 6.88, 7.06)) * (1 - out(seg(t, 8.4, 8.56)));
    if (f1 > s.finger) {
      s.finger = f1;
      s.fingerAt = 1;
      s.fingerU = s.tilt / .22;
      s.press2 = f1;
    }
    return s;
  }
}

class PerfumeInkBloomFrame {
  double press = 0, age = -1, condense = 0, evaporate = 0, tilt = 0, slosh = 0;
  double finger = 0, fingerU = 0, press2 = 0;
  int fingerAt = 0;

  void clear() {
    press = condense = evaporate = tilt = slosh = finger = fingerU = press2 = 0;
    age = -1;
    fingerAt = 0;
  }
}

/// The 402 x 874 design laid onto the screen: width scaled, the column between the safe areas stretched.
class PerfumeInkBloomLayout {
  PerfumeInkBloomLayout(this.w, this.h, double top, double bottom)
    : top = math.max(top, 44),
      bottom = math.max(bottom, 20);
  final double w, h, top, bottom;
  double get sx => w / 402;
  double get k => (h - top - bottom) / 778;
  double y(double v) => v < 62 ? v * top / 62 : top + (v - 62) * k;
  double get cx => 163 * sx;
  double get cy => y(300);
  double get capX => cx + math.sin(.375) * 138 * sx;
  double get capY => cy - math.cos(.375) * 138 * sx;
  Rect get touchBox => Rect.fromLTWH(
    cx - 100 * sx - 10,
    capY - 70 * sx,
    320 * sx,
    cy + 100 * sx - capY + 80 * sx,
  );

  /// Back, bag, save, buy, bottle: the touch targets in Swift's order.
  List<Rect> get boxes => [
    Rect.fromLTWH(39 * sx - 22, y(83) - 22, 44, 44),
    Rect.fromLTWH(358 * sx - 22, y(85) - 22, 44, 44),
    Rect.fromLTWH(31 * sx, y(754), 77 * sx, 76 * k),
    Rect.fromLTWH(135 * sx, y(754), 235 * sx, 76 * k),
    touchBox,
  ];

  bool same(PerfumeInkBloomLayout o) =>
      o.w == w && o.h == h && o.top == top && o.bottom == bottom;
}

/// A button's press, 0.15 s on the (.23, 1, .32, 1) bezier from wherever it was.
class PerfumeInkBloomControl {
  double from = 0, to = 0, start = -100;

  double at(double now) {
    final x = PerfumeInkBloomMotion.clamp((now - start) / .15);
    if (x >= 1) return to;
    var lo = 0.0, hi = 1.0;
    double bez(double t, double a, double b) =>
        3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t;
    for (var i = 0; i < 24; i++) {
      final m = (lo + hi) / 2;
      if (bez(m, .23, .32) < x) {
        lo = m;
      } else {
        hi = m;
      }
    }
    return from + (to - from) * bez((lo + hi) / 2, 1, 1);
  }
}

/// Reanimated 4 duration spring (mass 4, energy threshold 6e-9, 1.5x perceptual duration), stepped
/// exactly per frame as in Swift.
class PerfumeInkBloomSpring {
  PerfumeInkBloomSpring(
    double value,
    double duration,
    this.z, [
    double velocity = 0,
  ]) : x = value {
    final v0 = value * velocity > 0 ? 0.0 : velocity;
    v = v0;
    var lo = 2.220446049250313e-16, hi = 8000.0;
    final t = duration * 1.5;
    double fraction(double stiffness) {
      final om = math.sqrt(stiffness / 4) * z;
      final xt = (value + (v0 + value * om) * t) * math.exp(-om * t);
      final vt = xt * (-om) + (v0 + value * om) * math.exp(-om * t);
      final energy = stiffness * value * value + 4 * v0 * v0;
      return energy == 0
          ? 0
          : (stiffness * xt * xt + 4 * vt * vt) / energy - 6e-9;
    }

    for (var i = 0; i < 100; i++) {
      final mid = (lo + hi) / 2, f = fraction(mid);
      if (f.abs() <= 6e-12) {
        lo = hi = mid;
        break;
      }
      if (f > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    w = math.sqrt((lo + hi) / 8);
    initial = w * w * value * value + velocity * velocity;
  }

  double x, v = 0;
  late final double w;
  final double z;
  late final double initial;
  bool done = false;

  double step(double dt) {
    final wd = w * math.sqrt(1 - z * z),
        s = math.sin(wd * dt),
        c = math.cos(wd * dt),
        e = math.exp(-z * w * dt);
    final a = e * (s * ((v + z * w * x) / wd) + x * c);
    v = -z * w * a + e * (c * (v + z * w * x) - wd * x * s);
    x = a;
    if (initial == 0 || (w * w * x * x + v * v) / initial <= 6e-9) {
      x = 0;
      v = 0;
      done = true;
    }
    return x;
  }
}
