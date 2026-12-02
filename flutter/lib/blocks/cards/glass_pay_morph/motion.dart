import 'dart:math' as math;
import 'dart:typed_data';

/// A monotone cubic (PCHIP) track through keys, as in GlassPayMorphMotion.swift.
class GlassPayMorphTrack {
  GlassPayMorphTrack(List<List<double>> keys)
    : t = Float64List.fromList([for (final k in keys) k[0]]),
      v = Float64List.fromList([for (final k in keys) k[1]]),
      m = Float64List(keys.length) {
    final n = keys.length;
    final d = Float64List(n - 1);
    for (var i = 0; i < n - 1; i++) {
      d[i] = (v[i + 1] - v[i]) / (t[i + 1] - t[i]);
    }
    for (var i = 1; i < n - 1; i++) {
      if (d[i - 1] * d[i] <= 0) continue;
      final h0 = t[i] - t[i - 1], h1 = t[i + 1] - t[i];
      final w1 = 2 * h1 + h0, w2 = h1 + 2 * h0;
      m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i]);
    }
  }

  final Float64List t, v, m;

  double at(double x) {
    if (x <= t[0]) return v[0];
    if (x >= t[t.length - 1]) return v[v.length - 1];
    var i = 0;
    while (i < t.length - 2 && x > t[i + 1]) {
      i++;
    }
    final h = t[i + 1] - t[i], s = (x - t[i]) / h, s2 = s * s, s3 = s2 * s;
    return (2 * s3 - 3 * s2 + 1) * v[i] +
        (s3 - 2 * s2 + s) * h * m[i] +
        (-2 * s3 + 3 * s2) * v[i + 1] +
        (s3 - s2) * h * m[i + 1];
  }
}

/// Touch modifiers of a frame.
class GlassPayMorphMods {
  double nu = 1, driftGain = 1, yaw = 0, press = 1, parallax = 0;
  final aOff = Float64List(4), rOff = Float64List(4);
}

/// One frame of the screen (GlassPayMorphMotion.Scene).
class GlassPayMorphScene {
  double t = 0, cx = 0, cy = 0, w = 282, h = 168, r = 15, roll = 0, turn = 0;
  double scale = 1;
  final a = Float64List(GlassPayMorphMotion.trail * 3);
  final rd = Float64List(GlassPayMorphMotion.trail * 3);
  double frostA = 1, frostR = 1, dock = 0, tint = 0, face = 1;
  double textName = 1, textNumber = 1, textChip = 1, chipLines = 1;
  double rings = 1, contactless = 1, caption = 0, pulse = -1, flash = 0;
  double bright = 0, sheen = -1, glint = 0, crawl = 0;
}

/// The 4.4 s pay loop: the card condenses into a glass pill while its two lights dock as the mark,
/// the pay pulse, and the half-turn back. Exact PCHIP tracks in 402 x 874 pt space.
abstract final class GlassPayMorphMotion {
  static const loop = 4.4;
  static const collapse0 = .3, collapse1 = 1.3, dock = 1.34, pulse = 1.6;
  static const paidHold = 2.2, expand0 = 2.8, expand1 = 3.9;
  static const heroX = 207.0, heroY = 416.0;
  static const trail = 8;

  static const _kc = [0.0, .6, .77, .83, .9, 1.0, 1.1, 1.17, 1.23, 1.3];
  static const _ke = [
    2.8,
    3.0,
    3.1,
    3.17,
    3.23,
    3.3,
    3.37,
    3.47,
    3.57,
    3.67,
    3.9,
    loop,
  ];
  static GlassPayMorphTrack _zip(List<double> values) => GlassPayMorphTrack([
    for (var i = 0; i < values.length; i++)
      [
        [..._kc, ..._ke][i],
        values[i],
      ],
  ]);

  // dart format off
  static const _aKeys = <List<double>>[
    [0, -116, -47, 86], [0.3, -116, -47, 86], [0.4, -110, -51, 86], [0.5, -105, -55, 86], [0.57, -98, -59, 85],
    [0.63, -83, -63, 83], [0.7, -54, -66, 81], [0.73, -30, -64, 81], [0.77, 5, -60, 81], [0.8, 39, -49, 70],
    [0.83, 84, -58, 36], [0.87, 112, -52, 25], [0.9, 132, -45, 24], [0.93, 141, -35, 24], [0.97, 145, -24, 25],
    [1.0, 141, -15, 25], [1.03, 135, -10, 26], [1.07, 128, -7, 28], [1.1, 119, -5, 30], [1.13, 106, -4, 33],
    [1.17, 85, -3, 36], [1.23, 44, 0, 40], [1.3, 15, 2, 43], [1.4, 8, 2, 44],
    [2.8, 8, 2, 44], [2.97, 8 + 2, 2 + 1, 43], [3.03, 20, 7, 35], [3.07, 31, 12, 31], [3.13, 36, 26, 29],
    [3.17, 37, 38, 25], [3.2, 35, 52, 23], [3.23, 24, 70, 24], [3.27, 2, 88, 34], [3.3, -24, 93, 40],
    [3.33, -46, 95, 46], [3.37, -72, 88, 62], [3.4, -96, 70, 76], [3.43, -110, 53, 80], [3.47, -118, 35, 84],
    [3.53, -128, 8, 86], [3.57, -131, -4, 86], [3.63, -130, -23, 86], [3.7, -126, -34, 86], [3.8, -120, -44, 86],
    [3.9, -116, -47, 86], [4.4, -116, -47, 86],
  ];
  static const _rKeys = <List<double>>[
    [0, 131, 72, 58], [0.3, 131, 72, 58], [0.4, 124, 80, 57], [0.5, 109, 91, 57], [0.57, 92, 99, 57],
    [0.63, 70, 108, 55], [0.7, 40, 116, 46], [0.73, 14, 124, 38], [0.77, -22, 123, 30], [0.8, -55, 118, 27],
    [0.83, -98, 101, 25], [0.87, -124, 86, 25], [0.9, -141, 69, 25], [0.93, -150, 54, 26], [0.97, -152, 41, 28],
    [1.0, -151, 31, 30], [1.03, -148, 23, 32], [1.07, -144, 17, 35], [1.1, -136, 11, 37], [1.13, -122, 4, 39],
    [1.17, -106, -1, 39], [1.23, -76, -7, 36], [1.3, -52, -12, 32], [1.4, -40, -14, 30],
    [2.8, -40, -14, 30], [2.93, -40 - 1, -14 - 2, 30], [3.0, -42, -24, 27], [3.03, -44, -34, 25],
    [3.07, -36, -56, 24], [3.1, -18, -72, 26], [3.13, 8, -84, 27], [3.17, 36, -90, 27], [3.2, 62, -89, 27],
    [3.23, 92, -82, 28], [3.27, 130, -64, 38], [3.3, 152, -40, 46], [3.33, 160, -18, 46], [3.37, 162, -5, 50],
    [3.4, 164, 10, 52], [3.47, 160, 34, 52], [3.53, 153, 49, 56], [3.57, 150, 56, 58], [3.67, 142, 65, 58],
    [3.8, 134, 69, 58], [3.9, 131, 72, 58], [4.4, 131, 72, 58],
  ];
  static final _aSpan = GlassPayMorphTrack([[0, 0.06], [1.0, 0.06], [1.12, 0.02], [2.9, 0.02], [2.98, 0.06], [3.1, 0.11], [3.28, 0.14], [3.47, 0.06], [loop, 0.06]]);
  static final _rSpan = GlassPayMorphTrack([[0, 0.075], [1.0, 0.075], [1.12, 0.025], [2.88, 0.025], [2.95, 0.075], [3.06, 0.16], [3.2, 0.16], [3.32, 0.07], [loop, 0.075]]);
  static final _cardX = _zip([0, 0, 0, 0, 0, -1, -2, -4, -5, -6, -6, -6, -6, -7, -10, -12, 6, 7, 5, 2, 0, 0]);
  static final _cardW = _zip([282, 282, 265, 233, 218, 208, 206, 204, 196, 192, 192, 192, 196, 200, 205, 240, 250, 262, 280, 282, 282, 282]);
  static final _cardH = _zip([168, 168, 160, 141, 132, 126, 124, 123, 123, 123, 123, 123, 123, 125, 135, 143, 150, 158, 167, 168, 168, 168]);
  static final _cardR = _zip([15, 15, 16, 18, 20, 23, 28, 45, 60, 123 / 2, 123 / 2, 123 / 2, 61, 58, 44, 28, 18, 15, 15, 15, 15, 15]);
  static final _roll = _zip([-3, -3, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -0.5, -1.5, -2.5, -3, -3, -3]);
  static final _frostA = GlassPayMorphTrack([[0, 1], [0.94, 1], [1.0, 0], [3.19, 0], [3.27, 1], [loop, 1]]);
  static final _frostR = GlassPayMorphTrack([[0, 1], [0.94, 1], [1.0, 0], [3.4, 0], [3.49, 1], [loop, 1]]);
  static final _turn = GlassPayMorphTrack([[2.8, 180], [3.2, 180], [3.23, 162], [3.27, 140], [3.3, 114], [3.315, 90], [3.33, 74], [3.37, 55], [3.4, 47], [3.47, 33], [3.57, 21], [3.67, 12], [3.77, 5], [3.9, 0], [loop, 0]]);
  // dart format on

  static GlassPayMorphTrack _heads(
    List<List<double>> keys,
    GlassPayMorphTrack span,
    int k,
  ) {
    final sh = [
      for (final key in keys) [key[0] - .25 * span.at(key[0]), key[1 + k]],
    ];
    for (var i = 1; i < sh.length; i++) {
      if (sh[i][0] <= sh[i - 1][0]) sh[i][0] = sh[i - 1][0] + 1e-3;
    }
    return GlassPayMorphTrack(sh);
  }

  static final _ax = _heads(_aKeys, _aSpan, 0), _ay = _heads(_aKeys, _aSpan, 1);
  static final _rx = _heads(_rKeys, _rSpan, 0), _ry = _heads(_rKeys, _rSpan, 1);
  static final _ar = GlassPayMorphTrack([
    for (final k in _aKeys) [k[0], k[3]],
  ]);
  static final _rr = GlassPayMorphTrack([
    for (final k in _rKeys) [k[0], k[3]],
  ]);

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double smooth(double a, double b, double x) {
    final k = clamp01((x - a) / (b - a));
    return k * k * (3 - 2 * k);
  }

  static double wrap(double t) {
    final m = t.remainder(loop);
    return m < 0 ? m + loop : m;
  }

  static double springBump(double u, double response, double damping) {
    if (u <= 0) return 0;
    final w = 2 * math.pi / response, wd = w * math.sqrt(1 - damping * damping);
    final tp = math.atan(wd / (damping * w)) / wd;
    final peak = math.exp(-damping * w * tp) * math.sin(wd * tp);
    return math.exp(-damping * w * u) * math.sin(wd * u) / peak;
  }

  static double restWeight(double t) =>
      1 - smooth(.12, .34, t) + smooth(3.6, 3.9, t);

  static double _lx = 0, _ly = 0;
  static void _lightAt(
    double tr,
    GlassPayMorphTrack xs,
    GlassPayMorphTrack ys,
    bool amber,
    double gain,
    double sign,
    double ux,
    double uy,
  ) {
    final t = wrap(tr), w = 2 * math.pi / loop;
    final dx = amber ? 4 * math.sin(w * t) : 5 * math.sin(2 * w * t);
    final dy = amber ? 3 * math.sin(2 * w * t) : 4 * (1 - math.cos(2 * w * t));
    final k = restWeight(t) * gain;
    final j = t < dock || t > expand0
        ? 0.0
        : 3 * springBump(t - dock, .4, .55) * (1 - smooth(2.5, 2.8, t)) * sign;
    _lx = heroX + xs.at(t) + dx * k + j * ux;
    _ly = heroY + ys.at(t) + dy * k + j * uy;
  }

  static final _rest = GlassPayMorphMods();

  /// The frame at loop time [tau] with touch modifiers [mods], written into [s].
  static GlassPayMorphScene sceneAt(
    double tau,
    GlassPayMorphScene s, [
    GlassPayMorphMods? mods,
  ]) {
    final m = mods ?? _rest;
    final t = wrap(tau), rw = restWeight(t) * m.driftGain;
    final w0 = 2 * math.pi / loop;
    final float = math.sin(w0 * t);
    var turn = t < collapse1 ? 0.0 : (t < expand0 ? 180.0 : _turn.at(t));
    turn += m.yaw;
    final pulse = t >= GlassPayMorphMotion.pulse && t < expand0
        ? t - GlassPayMorphMotion.pulse
        : -1.0;
    final breath = pulse >= 0 ? .04 * springBump(pulse, .4, .6) : 0.0;
    final dl = math.sqrt(48.0 * 48 + 16 * 16), ux = 48 / dl, uy = 16 / dl;
    final ar = _ar.at(t), rr = _rr.at(t);
    final aSpan = _aSpan.at(t) * m.nu, rSpan = _rSpan.at(t) * m.nu;
    for (var k = 0; k < trail; k++) {
      final f = k / (trail - 1), taper = 1 - .3 * f, ta = f * .056;
      _lightAt(t - f * aSpan, _ax, _ay, true, m.driftGain, -1, ux, uy);
      s.a[k * 3] = _lx + m.parallax + m.aOff[0] - m.aOff[2] * ta;
      s.a[k * 3 + 1] = _ly + m.aOff[1] - m.aOff[3] * ta;
      s.a[k * 3 + 2] = ar * taper;
      _lightAt(t - f * rSpan, _rx, _ry, false, m.driftGain, 1, ux, uy);
      s.rd[k * 3] = _lx + m.parallax * 1.3 + m.rOff[0] - m.rOff[2] * ta;
      s.rd[k * 3 + 1] = _ly + m.rOff[1] - m.rOff[3] * ta;
      s.rd[k * 3 + 2] = rr * taper;
    }
    var face = 1.0, textName = 1.0, textNumber = 1.0, textChip = 1.0;
    var chipLines = 1.0, rings = 1.0, contactless = 1.0;
    if (t >= collapse0 && t < expand0) {
      textName = 1 - seg(t, 1.06, 1.15);
      contactless = 1 - seg(t, 1.08, 1.17);
      textChip = 1 - seg(t, 1.1, 1.19);
      textNumber = 1 - seg(t, 1.14, 1.25);
    } else if (t >= expand0 && t < expand1) {
      face = turn < 90
          ? clamp01((math.cos(turn * math.pi / 180) - .05) / .25)
          : 0;
      rings = easeInOutCubic(seg(t, 3.37, 3.56));
      chipLines = easeInOutCubic(seg(t, 3.5, 3.72));
      contactless = easeOutCubic(seg(t, 3.6, 3.76));
    }
    if (m.yaw != 0 && t < collapse0) {
      face = clamp01((math.cos(turn * math.pi / 180) - .15) / .4);
    }
    final caption = t < expand0
        ? easeOutCubic(seg(t, 1.3, 1.5))
        : 1 - easeOutCubic(seg(t, 3.57, 3.77));
    final dockK = t < expand0 ? smooth(1, 1.3, t) : 1 - smooth(3, 3.45, t);
    final morph = t < expand0 ? smooth(.6, 1.3, t) : 1 - smooth(3.1, 3.6, t);
    s
      ..t = t
      ..cx = heroX + _cardX.at(t)
      ..cy = heroY + 2 * float * rw
      ..w = _cardW.at(t)
      ..h = _cardH.at(t)
      ..r = _cardR.at(t)
      ..roll = _roll.at(t) + .5 * float * rw
      ..turn = turn
      ..scale = m.press * (1 + breath)
      ..frostA = _frostA.at(t)
      ..frostR = _frostR.at(t)
      ..dock = dockK
      ..tint = .062 + .045 * morph
      ..face = face
      ..textName = textName
      ..textNumber = textNumber
      ..textChip = textChip
      ..chipLines = chipLines
      ..rings = rings
      ..contactless = contactless
      ..caption = caption
      ..pulse = pulse
      ..flash = pulse >= 0 ? math.exp(-pulse / .09) * seg(pulse, -.001, .03) : 0
      ..bright = pulse >= 0 ? math.exp(-pulse / .08) : 0
      ..sheen = t >= 3.37 && t <= 3.67 ? (t - 3.37) / .3 : -1
      ..glint = t >= 3.62 && t <= 3.8
          ? math.sin(math.pi * seg(t, 3.62, 3.8))
          : 0
      ..crawl = t / loop;
    return s;
  }

  /// Card top-left pt -> screen pt, row-major 3 x 3, into [out].
  static void cardMatrix(GlassPayMorphScene s, Float64List out) {
    final th = s.turn * math.pi / 180, ro = s.roll * math.pi / 180;
    final ct = math.cos(th), st = math.sin(th), cr = math.cos(ro);
    final sr = math.sin(ro), g = st / 900;
    final a = cr * ct + s.cx * g, b = -sr, d = sr * ct + s.cy * g, e = cr;
    final k = s.scale, hx = -k * s.w / 2, hy = -k * s.h / 2;
    out
      ..[0] = a * k
      ..[1] = b * k
      ..[2] = a * hx + b * hy + s.cx
      ..[3] = d * k
      ..[4] = e * k
      ..[5] = d * hx + e * hy + s.cy
      ..[6] = g * k
      ..[7] = 0
      ..[8] = g * hx + 1;
  }

  /// Screen pt -> centred card-local pt, into [out].
  static void cardInverse(GlassPayMorphScene s, Float64List out) {
    final th = s.turn * math.pi / 180, ro = s.roll * math.pi / 180;
    final ct = math.cos(th), st = math.sin(th), cr = math.cos(ro);
    final sr = math.sin(ro), g = st / 900, k = s.scale;
    final m00 = (cr * ct + s.cx * g) * k, m01 = -sr * k, m02 = s.cx;
    final m10 = (sr * ct + s.cy * g) * k, m11 = cr * k, m12 = s.cy, m20 = g * k;
    final c00 = m11, c01 = -m01, c02 = m01 * m12 - m02 * m11;
    final c10 = m12 * m20 - m10, c11 = m00 - m02 * m20;
    final c12 = m02 * m10 - m00 * m12;
    final c20 = -m11 * m20, c21 = m01 * m20, c22 = m00 * m11 - m01 * m10;
    final inv = 1 / (m00 * c00 + m01 * c10 + m02 * c20);
    out
      ..[0] = c00 * inv
      ..[1] = c01 * inv
      ..[2] = c02 * inv
      ..[3] = c10 * inv
      ..[4] = c11 * inv
      ..[5] = c12 * inv
      ..[6] = c20 * inv
      ..[7] = c21 * inv
      ..[8] = c22 * inv;
  }

  static double progressOf(double tau) {
    final t = wrap(tau);
    if (t < collapse0 || t >= expand1) return 0;
    if (t <= collapse1) return (t - collapse0) / (collapse1 - collapse0);
    if (t < expand0) return 1;
    return 1 - (t - expand0) / (expand1 - expand0);
  }
}
