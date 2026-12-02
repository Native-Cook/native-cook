import 'dart:math' as math;
import 'dart:ui';

// The Swift `FilamentBulbDimmerMotion`, `FilamentBulbDimmerTheme` and `FilamentBulbDimmerSpring`, line
// by line.

double _cbrt(double x) =>
    x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

/// One frame of the lamp: swing, pull, twist, power, heat, level, colour (lead/trail swatches), the
/// ghost finger and the UI springs.
class FbdFrame {
  double th = 0,
      s = 0,
      tw = 0,
      on = 1,
      heat = .78,
      level = .78,
      lead = 2,
      trail = 2;
  double finger = 0, fingerDot = 0, fingerPress = 0;
  int fingerAt = 0;
  double time = 0, tog = 1, shownPct = 78, knobPress = 0;
  double get colour => (lead + trail) / 2;

  void setFrom(FbdFrame f) {
    th = f.th;
    s = f.s;
    tw = f.tw;
    on = f.on;
    heat = f.heat;
    level = f.level;
    lead = f.lead;
    trail = f.trail;
    finger = f.finger;
    fingerDot = f.fingerDot;
    fingerPress = f.fingerPress;
    fingerAt = f.fingerAt;
    time = f.time;
    tog = f.tog;
    shownPct = f.shownPct;
    knobPress = f.knobPress;
  }

  void reset() => setFrom(_rest);
  static final _rest = FbdFrame();
}

abstract final class FbdMotion {
  static const loop = 10.0;
  static const swingW = 2 * math.pi / 1.6,
      swingZ = .14,
      twistW = 2 * math.pi / 2.4,
      twistZ = .12;
  static const pullW = 22.0, pullZ = .32, grav = 3400.0, warm = .45, cool = .22;
  static final off = 8.12 + .3 * (1 - _cbrt(1 - 16.0 / 24));
  static const colours = [(4.8, 1.0), (5.8, 4.0), (6.8, 2.0)];
  static const _levelPushes = [(2.2, 3.1), (3.35, 4.25), (7.35, 7.95)];

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double smooth(double x) => x * x * (3 - 2 * x);
  static double warmUp(double x) =>
      easeOut(x) * (1 - .14 * math.sin(x * 38) * (1 - x));
  static double lum(double h) => math.pow(math.max(0.0, h), 2.1).toDouble();
  static double osc(double t, double x, double v, double w, double z) {
    final wd = w * math.sqrt(1 - z * z);
    return math.exp(-z * w * t) *
        (x * math.cos(wd * t) + (v + z * w * x) / wd * math.sin(wd * t));
  }

  static double levelAt(double t) =>
      .78 -
      .6 * easeInOut(seg(t, 2.2, 3.1)) +
      .82 * easeInOut(seg(t, 3.35, 4.25)) -
      .22 * easeInOut(seg(t, 7.35, 7.95));

  /// The autoplay film at loop time [t], written into [f].
  static void frameAt(double t, FbdFrame f) {
    f.reset();
    f.time = t;
    final fade = 1 - smooth(seg(t, 8.8, 9.8));
    if (t >= .6 && t < 1.3) {
      final x = easeInOut(seg(t, .6, 1.3));
      f
        ..th = .32 * x
        ..tw = .55 * x
        ..s = -8 * x;
    } else if (t >= 1.3) {
      final tau = t - 1.3, t0 = math.sqrt(16 / grav);
      f
        ..th = osc(tau, .32, 0, swingW, swingZ)
        ..tw = osc(tau, .55, 0, twistW, twistZ)
        ..s = tau < t0
            ? -8 + .5 * grav * tau * tau
            : osc(tau - t0, 0, grav * t0, pullW, pullZ);
    }
    if (t >= 8.12 && t < 8.42) {
      f.s += 24 * easeOut(seg(t, 8.12, 8.42));
    } else if (t >= 8.42) {
      f.s += osc(t - 8.42, 24, 0, pullW, pullZ * 1.1);
    }
    f
      ..th =
          f.th * fade +
          .004 * math.sin(2 * math.pi * t / loop) +
          .002 * math.sin(4 * math.pi * t / loop + 1)
      ..tw = f.tw * fade + .16 * math.sin(2 * math.pi * t / loop)
      ..s = f.s * fade
      ..level = levelAt(t);
    var from = 2.0;
    for (final (at, to) in colours) {
      f
        ..lead += (to - from) * easeOut(seg(t, at + .03, at + .36))
        ..trail += (to - from) * easeInOut(seg(t, at + .08, at + .62));
      from = to;
    }
    f
      ..on = t >= off && t < 9.15 ? 0 : 1
      ..heat = levelAt(t - .06);
    if (t >= off && t < 9.15) {
      f.heat = levelAt(off) * math.exp(-(t - off) / cool);
    } else if (t >= 9.15) {
      f.heat = levelAt(t) * warmUp(seg(t, 9.15, 9.6));
    }
    final grab = easeOut(seg(t, .42, .58)) * (1 - easeOut(seg(t, 1.3, 1.46)));
    if (grab > f.finger) {
      f
        ..finger = grab
        ..fingerAt = 0
        ..fingerPress = grab;
    }
    for (final (a, b) in _levelPushes) {
      final p =
          easeOut(seg(t, a - .22, a - .06)) *
          (1 - easeOut(seg(t, b + .05, b + .22)));
      if (p > f.finger) {
        f
          ..finger = p
          ..fingerAt = 1
          ..fingerPress = p;
      }
    }
    for (final (at, to) in colours) {
      final p =
          easeOut(seg(t, at - .18, at - .04)) *
          (1 - easeOut(seg(t, at + .14, at + .3)));
      if (p > f.finger) {
        f
          ..finger = p
          ..fingerAt = 2
          ..fingerDot = to
          ..fingerPress =
              easeOut(seg(t, at - .04, at + .05)) *
              (1 - easeOut(seg(t, at + .1, at + .22)));
      }
    }
    final pull =
        easeOut(seg(t, 7.94, 8.09)) * (1 - easeOut(seg(t, 8.42, 8.58)));
    if (pull > f.finger) {
      f
        ..finger = pull
        ..fingerAt = 4
        ..fingerPress = pull;
    }
    final tg = easeOut(seg(t, 8.97, 9.11)) * (1 - easeOut(seg(t, 9.29, 9.45)));
    if (tg > f.finger) {
      f
        ..finger = tg
        ..fingerAt = 3
        ..fingerPress =
            easeOut(seg(t, 9.11, 9.2)) * (1 - easeOut(seg(t, 9.25, 9.37)));
    }
    f
      ..tog = f.on
      ..shownPct = (f.level * 100).roundToDouble();
  }

  static double bezier(double x, double x1, double y1, double x2, double y2) {
    double b(double t, double a, double c) =>
        3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * c + t * t * t;
    var lo = 0.0, hi = 1.0;
    final cx = clamp01(x);
    for (var i = 0; i < 30; i++) {
      final t = (lo + hi) / 2;
      if (b(t, x1, x2) < cx) {
        lo = t;
      } else {
        hi = t;
      }
    }
    return b((lo + hi) / 2, y1, y2);
  }
}

/// Colours: the swatches, the OKLab accent ramps, the light's colour by heat and swatch.
abstract final class FbdTheme {
  static Color color(int h, [double a = 1]) =>
      Color(h & 0xFFFFFF | (a.clamp(0.0, 1.0) * 255).round() << 24);

  /// SwiftUI `mix`: gamma 2.2 interpolation of two sRGB colours.
  static Color mix(int a, Color b, double p) {
    final q = FbdMotion.clamp01(p);
    double m(double x, double y) => math
        .pow(
          math.pow(x, 2.2) + (math.pow(y, 2.2) - math.pow(x, 2.2)) * q,
          1 / 2.2,
        )
        .toDouble();
    return Color.from(
      alpha: 1,
      red: m((a >> 16 & 255) / 255, b.r),
      green: m((a >> 8 & 255) / 255, b.g),
      blue: m((a & 255) / 255, b.b),
    );
  }

  static const dots = [0xAF3AFA, 0x54F7FC, 0xF8BC02, 0xFF963F, 0xFF6B8B];
  static const names = ['Violet', 'Ice', 'Warm', 'Amber', 'Rose'];
  static const xs = [62.0, 125, 201, 278, 340];
  static const lin = [
    [.46, .2, 1.0],
    [.34, .86, 1.0],
    [1.0, .43, .11],
    [1.0, .3, .06],
    [1.0, .24, .34],
  ];
  static const accents = [
    [0x7A52FF, 0x9F54FF, 0xD884FF, 0x9B62F4, 0xB884FF, 0xAF3AFA],
    [0x2E9BFF, 0x37C6F2, 0x86F2FF, 0x33A9E0, 0x5CD6F5, 0x54F7FC],
    [0xFF8344, 0xFE923A, 0xFFB71C, 0xEE7E5E, 0xFFA13A, 0xF8BC02],
    [0xFF6A2C, 0xFF7F35, 0xFFA445, 0xEF6B44, 0xFF8A40, 0xFF963F],
    [0xFF4F7C, 0xFF6C90, 0xFFA0B8, 0xEE5F82, 0xFF7C9C, 0xFF6B8B],
  ];
  static final List<List<List<double>>> _labs = [
    for (final row in accents)
      [
        for (final h in row)
          () {
            double dec(int c) {
              final v = c / 255;
              return v <= .04045
                  ? v / 12.92
                  : math.pow((v + .055) / 1.055, 2.4).toDouble();
            }

            final r = dec(h >> 16 & 255),
                g = dec(h >> 8 & 255),
                b = dec(h & 255);
            final l = _cbrt(
              .4122214708 * r + .5363325363 * g + .0514459929 * b,
            );
            final m = _cbrt(
              .2119034982 * r + .6806995451 * g + .1073969566 * b,
            );
            final s = _cbrt(
              .0883024619 * r + .2817188376 * g + .6299787005 * b,
            );
            return [
              .2104542553 * l + .793617785 * m - .0040720468 * s,
              1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
              .0259040371 * l + .7827717662 * m - .808675766 * s,
            ];
          }(),
      ],
  ];

  /// The accent [kind] (0...5) of swatch position [sw] in linear light, written into [out].
  static void accentLin(double sw, int kind, List<double> out) {
    final v = sw.clamp(0.0, 3.9999);
    final i = v.toInt(), k = v - i;
    final a = _labs[i][kind], b = _labs[i + 1][kind];
    final c0 = a[0] + (b[0] - a[0]) * k,
        c1 = a[1] + (b[1] - a[1]) * k,
        c2 = a[2] + (b[2] - a[2]) * k;
    final l = math.pow(c0 + .3963377774 * c1 + .2158037573 * c2, 3).toDouble();
    final m = math.pow(c0 - .1055613458 * c1 - .0638541728 * c2, 3).toDouble();
    final s = math.pow(c0 - .0894841775 * c1 - 1.291485548 * c2, 3).toDouble();
    out[0] = math.max(0, 4.0767416621 * l - 3.3077115913 * m + .2309699292 * s);
    out[1] = math.max(
      0,
      -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s,
    );
    out[2] = math.max(0, -.0041960863 * l - .7034186147 * m + 1.707614701 * s);
  }

  static final _scratch = [0.0, 0.0, 0.0];

  static Color accent(double sw, int kind) {
    accentLin(sw, kind, _scratch);
    double enc(double v) {
      final x = v.clamp(0.0, 1.0);
      return (255 *
                  (x <= .0031308
                      ? x * 12.92
                      : 1.055 * math.pow(x, 1 / 2.4) - .055))
              .roundToDouble() /
          255;
    }

    return Color.from(
      alpha: 1,
      red: enc(_scratch[0]),
      green: enc(_scratch[1]),
      blue: enc(_scratch[2]),
    );
  }

  /// The light's colour (linear, max channel 1) at [heat] and swatch [sw], into [out].
  static void lightColor(double heat, double sw, List<double> out) {
    final t = (900 + 1800 * math.pow(math.max(0.0, heat), .6)) / 100;
    final g = ((99.4708025861 * math.log(t) - 161.1195681661) / 255).clamp(
      0.0,
      1.0,
    );
    final b = t <= 19
        ? 0.0
        : ((138.5177312231 * math.log(t - 10) - 305.0447927307) / 255).clamp(
            0.0,
            1.0,
          );
    final bb0 = 1.0,
        bb1 = math.pow(g, 2.2).toDouble(),
        bb2 = math.pow(b, 2.2).toDouble();
    final v = sw.clamp(0.0, 3.9999);
    final i = v.toInt(), k = v - i;
    final smart = ((heat - .3) / .5).clamp(0.0, 1.0),
        sm = smart * smart * (3 - 2 * smart);
    final a = lin[i], c = lin[i + 1];
    final r0 = bb0 + (a[0] + (c[0] - a[0]) * k - bb0) * sm;
    final r1 = bb1 + (a[1] + (c[1] - a[1]) * k - bb1) * sm;
    final r2 = bb2 + (a[2] + (c[2] - a[2]) * k - bb2) * sm;
    final mx = math.max(math.max(r0, r1), math.max(r2, 1e-4));
    out[0] = r0 / mx;
    out[1] = r1 / mx;
    out[2] = r2 / mx;
  }

  static double dotX(double sx, double sw) {
    final s = sw.clamp(0.0, 3.9999);
    final i = s.toInt();
    return (xs[i] + (xs[i + 1] - xs[i]) * (s - i)) * sx;
  }
}

/// The screen's geometry: the reference design is 402 wide and 788 tall between the insets.
class FbdLayout {
  FbdLayout(this.w, this.h, this.top, this.bottom)
    : sx = w / 402,
      k = (h - math.max(bottom, 16) - 14 - top) / 788;

  final double w, h, top, bottom, sx, k;

  double y(double p) => top + (p - 43) * k;
  late final card = Rect.fromLTWH(29 * sx, y(121), 344 * sx, 135 * k);
  late final chipL = Rect.fromLTWH(50 * sx, y(313), 108 * sx, 50 * k);
  late final chipR = Rect.fromLTWH(244 * sx, y(313), 108 * sx, 50 * k);
  late final tab = Rect.fromLTWH(-26 * sx, y(322), 92 * sx, 250 * k);
  late final r = (y(541) - y(364)) / 3;
  double get anchorX => w / 2;
  double get anchorY => card.bottom;
  late final restY = y(364) - .5 * r;
  double get cord => restY - anchorY;
  double get cx => 202 * sx;
  late final cy = y(724);
  double get rOut => 130 * sx;
  double get rIn => 82 * sx;
  double get leg => 22 * k;
  late final dotsY = y(831);
  late final toggle = Rect.fromLTWH(54 * sx, y(196), 82 * sx, 38 * k);

  @override
  bool operator ==(Object o) =>
      o is FbdLayout &&
      o.w == w &&
      o.h == h &&
      o.top == top &&
      o.bottom == bottom;
  @override
  int get hashCode => Object.hash(w, h, top, bottom);

  Offset arcPoint(double level) {
    final rm = (rOut + rIn) / 2, half = math.pi * rm;
    final s = math.pow(level.clamp(0.0, 1.0), 2.1) * (leg * 2 + half);
    if (s < leg) return Offset(cx - rm, cy + leg - s);
    if (s > leg + half) return Offset(cx + rm, cy + s - leg - half);
    final a = math.pi - (s - leg) / half * math.pi;
    return Offset(cx + rm * math.cos(a), cy - rm * math.sin(a));
  }

  double levelAt(Offset p) {
    final rm = (rOut + rIn) / 2, half = math.pi * rm;
    double s;
    if (p.dy > cy) {
      final down = math.min(leg, p.dy - cy);
      s = p.dx < cx ? leg - down : leg + half + down;
    } else {
      final a = math.atan2(cy - p.dy, p.dx - cx);
      s = leg + (math.pi - a.clamp(0.0, math.pi)) / math.pi * half;
    }
    return math.pow((s / (leg * 2 + half)).clamp(0.0, 1.0), 1 / 2.1).toDouble();
  }

  /// The cap's top (hx, hy), the filament (fx, fy) and the cord's sag for frame [f], into [out].
  void pose(FbdFrame f, List<double> out) {
    final len = math.max(8.0, cord + f.s),
        sn = math.sin(f.th),
        cs = math.cos(f.th);
    final hx = anchorX + len * sn, hy = anchorY + len * cs;
    out[0] = hx;
    out[1] = hy;
    out[2] = hx + 2.55 * r * sn;
    out[3] = hy + 2.55 * r * cs;
    out[4] = math.sqrt(3 * len * math.max(0.0, cord - len) / 8);
  }

  final _p = List<double>.filled(5, 0);

  Offset finger(FbdFrame f) {
    if (f.fingerAt == 0 || f.fingerAt == 4) {
      pose(f, _p);
      final a = f.fingerAt == 0 ? .42 : 0.0, d = f.fingerAt == 0 ? 2.95 : 3.55;
      return Offset(
        _p[0] + (math.cos(f.th) * a + math.sin(f.th) * d) * r,
        _p[1] + (-math.sin(f.th) * a + math.cos(f.th) * d) * r,
      );
    }
    if (f.fingerAt == 1) return arcPoint(f.level);
    if (f.fingerAt == 2) return Offset(FbdTheme.dotX(sx, f.fingerDot), dotsY);
    return toggle.center;
  }
}

/// A Reanimated-style spring towards 0 that stops by its energy (the Swift `FilamentBulbDimmerSpring`).
class FbdSpring {
  FbdSpring({
    required double value,
    required this.duration,
    required this.ratio,
    double velocity = 0,
  }) : value = value,
       velocity = value * velocity > 0 ? 0 : velocity {
    final settle = duration * 1.5, v0 = this.velocity;
    double residual(double k) {
      final z = math.sqrt(k / 4) * ratio, envelope = math.exp(-z * settle);
      final p = (value + (v0 + value * z) * settle) * envelope;
      final v =
          -(value + (v0 + value * z) * settle) * envelope * z +
          (v0 + value * z) * envelope;
      final e0 = .5 * k * value * value + 2 * v0 * v0;
      return e0 == 0 ? 0 : (.5 * k * p * p + 2 * v * v) / e0 - 6e-9;
    }

    var lo = 2.220446049250313e-16, hi = 8000.0, mid = 4000.0;
    for (var i = 0; i < 100; i++) {
      mid = (lo + hi) / 2;
      final res = residual(mid);
      if (res.abs() <= 6e-12) break;
      if (res > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    stiffness = mid;
    initialEnergy = .5 * mid * value * value;
  }

  double value, velocity;
  final double duration, ratio;
  late final double stiffness, initialEnergy;
  bool done = false;

  double step(double rawDt) {
    final dt = math.min(.064, rawDt), omega = math.sqrt(stiffness / 4);
    final wd = omega * math.sqrt(math.max(0, 1 - ratio * ratio)),
        z = ratio * omega;
    if (ratio >= 1) {
      final a = value, b = velocity + z * value, e = math.exp(-z * dt);
      value = e * (a + b * dt);
      velocity = e * (b - z * (a + b * dt));
    } else {
      final a = value, b = (velocity + z * value) / wd, e = math.exp(-z * dt);
      value = e * (a * math.cos(wd * dt) + b * math.sin(wd * dt));
      velocity =
          e *
          ((-z * a + wd * b) * math.cos(wd * dt) +
              (-z * b - wd * a) * math.sin(wd * dt));
    }
    if (initialEnergy == 0 ||
        (.5 * stiffness * value * value + 2 * velocity * velocity) /
                initialEnergy <=
            6e-9) {
      value = 0;
      velocity = 0;
      done = true;
    }
    return value;
  }
}

/// A tween on the clock: Reanimated's `Easing.bezier` in/out curves or a quadratic ease.
class FbdTween {
  FbdTween(this.from, this.to, this.at, this.duration, {this.out = false});
  final double from, to, at, duration;
  final bool out;
  bool quad = false;

  double value(double now) {
    final x = FbdMotion.seg(now, at, at + duration);
    if (quad)
      return from +
          (to - from) * (x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2);
    final v = out
        ? FbdMotion.bezier(x, .23, 1, .32, 1)
        : FbdMotion.bezier(x, .77, 0, .175, 1);
    return from + (to - from) * v;
  }
}
