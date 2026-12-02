import 'dart:math' as math;

/// One hour of the forecast.
class MgwHour {
  const MgwHour(
    this.label,
    this.temp,
    this.symbol,
    this.cond,
    this.rain,
    this.wind,
  );
  final String label, symbol;
  final double temp, rain, wind;
  final int cond;
}

/// Soft Weather's forecast, sky palettes and film as pure functions of `hour` (a fractional index
/// into [hours], what the hourly row is scrolled to) and the ambient clock (MeshGradientWeatherMotion).
abstract final class MgwMotion {
  static const loop = 16.0;

  static const conditions = [
    'Clear',
    'Sunny',
    'Partly Cloudy',
    'Cloudy',
    'Light Rain',
    'Rain',
  ];

  static const hours = [
    MgwHour('Now', 13, 'sunrise', 0, 0, 6),
    MgwHour('8 AM', 14, 'sun', 1, 0, 7),
    MgwHour('9 AM', 16, 'sun', 1, 0, 8),
    MgwHour('10 AM', 18, 'sun', 1, 0, 9),
    MgwHour('11 AM', 19, 'cloud.sun', 2, 5, 11),
    MgwHour('12 PM', 20, 'cloud.sun', 2, 10, 12),
    MgwHour('1 PM', 19, 'cloud', 3, 30, 15),
    MgwHour('2 PM', 17, 'cloud.drizzle', 4, 70, 18),
    MgwHour('3 PM', 16, 'cloud.rain', 5, 90, 21),
    MgwHour('4 PM', 16, 'cloud.rain', 5, 80, 19),
    MgwHour('5 PM', 16, 'cloud.drizzle', 4, 40, 14),
    MgwHour('6 PM', 16, 'cloud.sun', 2, 10, 11),
    MgwHour('7 PM', 15, 'sunset', 0, 0, 9),
    MgwHour('8 PM', 14, 'cloud.moon', 2, 0, 8),
    MgwHour('9 PM', 13, 'moon.stars', 0, 0, 7),
    MgwHour('10 PM', 12, 'moon.stars', 0, 0, 6),
    MgwHour('11 PM', 12, 'moon', 0, 0, 6),
    MgwHour('12 AM', 11, 'moon', 0, 0, 5),
  ];
  static final lastHour = (hours.length - 1).toDouble();
  static final temps = [for (final h in hours) h.temp];
  static final rainPct = [for (final h in hours) h.rain];
  static final wind = [for (final h in hours) h.wind];

  // ---------------------------------------------------------------- colour

  static List<double> hexToLab(int n) {
    double lin(int v) {
      final c = v / 255;
      return c <= .04045
          ? c / 12.92
          : math.pow((c + .055) / 1.055, 2.4).toDouble();
    }

    double cbrt(double x) => math.pow(x, 1 / 3).toDouble();
    final r = lin((n >> 16) & 255), g = lin((n >> 8) & 255), b = lin(n & 255);
    final l = cbrt(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    final m = cbrt(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    final s = cbrt(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    return [
      .2104542553 * l + .793617785 * m - .0040720468 * s,
      1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
      .0259040371 * l + .7827717662 * m - .808675766 * s,
    ];
  }

  static List<double> _palette(List<int> rows) => [
    for (final c in rows) ...hexToLab(c),
  ];

  // Six skies, each a 4 x 4 grid read row by row from the top of the screen.
  static final dawn = _palette(const [
    0x7C86C8, 0x8D8BCB, 0xA592C8, 0xB79BC6, //
    0xA49ACB, 0xD6A3BE, 0xEBAFAE, 0xD9A6B9,
    0xE9B6AA, 0xF4C3A6, 0xF6C59F, 0xEDB7A8,
    0xF7D3B6, 0xFADBBD, 0xF5CFB5, 0xEEC6B8,
  ]);
  static final day = _palette(const [
    0x5E97DA, 0x6FA3DE, 0x93B9E0, 0xE9CF9E, //
    0x73A7E0, 0x8BB6E6, 0xA9C8E9, 0xDCD3B8,
    0x9CC0E8, 0xB1CDEC, 0xC3D7EE, 0xCCDBEA,
    0xBFD6EE, 0xCBDDF0, 0xD4E2F0, 0xD9E4EE,
  ]);
  static final overcast = _palette(const [
    0x6F7F99, 0x7A89A0, 0x8693A8, 0x929CAE, //
    0x8291A8, 0x8E9BB0, 0x9AA5B6, 0xA2ABBA,
    0x9AA6B8, 0xA6B0BF, 0xAEB6C3, 0xB3BAC5,
    0xAEB7C3, 0xB6BEC8, 0xBBC2CB, 0xBEC4CC,
  ]);
  static final rainy = _palette(const [
    0x4B586E, 0x536077, 0x5B677D, 0x636D82, //
    0x5A677E, 0x647189, 0x6C788E, 0x6A7489,
    0x6E7B91, 0x78849A, 0x7F8A9D, 0x7A8598,
    0x7D889B, 0x8590A1, 0x8A94A4, 0x86909F,
  ]);
  static final dusk = _palette(const [
    0x4F4E8E, 0x5E5396, 0x705797, 0x7F5B95, //
    0x7C5F9D, 0xB06E93, 0xC77D88, 0xA06E94,
    0xD38C83, 0xE2A07F, 0xE6A87B, 0xD99383,
    0xEAB585, 0xEEBF8C, 0xEAB185, 0xE0A388,
  ]);
  static final night = _palette(const [
    0x161B3E, 0x1A2048, 0x202552, 0x262551, //
    0x1E2854, 0x283669, 0x30356A, 0x2A2A5A,
    0x263563, 0x30447A, 0x38467A, 0x2F3769,
    0x212E57, 0x283962, 0x2E3D69, 0x262F59,
  ]);

  static const skyH = <double>[0, 3, 5, 6.5, 8, 9.2, 10.6, 12, 14];
  static final skyP = [
    dawn,
    day,
    day,
    overcast,
    rainy,
    rainy,
    overcast,
    dusk,
    night,
  ];
  static const rainH = <double>[6, 7, 8, 9.3, 10.3, 11];
  static const rainV = <double>[0, .45, 1, 1, .35, 0];

  // ---------------------------------------------------------------- easing

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;
  static double smooth(double x) => x * x * (3 - 2 * x);

  /// Writes the OKLab blend of [a] and [b] into [out] (chroma eased, like the source).
  static void mixLab(
    List<double> a,
    List<double> b,
    double f,
    List<double> out,
  ) {
    for (var k = 0; k < a.length; k += 3) {
      final ca = math.sqrt(a[k + 1] * a[k + 1] + a[k + 2] * a[k + 2]);
      final cb = math.sqrt(b[k + 1] * b[k + 1] + b[k + 2] * b[k + 2]);
      final x = a[k + 1] + (b[k + 1] - a[k + 1]) * f;
      final y = a[k + 2] + (b[k + 2] - a[k + 2]) * f;
      final c = math.sqrt(x * x + y * y);
      final s = c > .0001 ? (ca + (cb - ca) * f) / c : 1.0;
      out[k] = a[k] + (b[k] - a[k]) * f;
      out[k + 1] = x * s;
      out[k + 2] = y * s;
    }
  }

  /// Linear lookup in a table of fractional-index values.
  static double sample(List<double> table, double h) {
    final n = table.length - 1;
    final x = h.clamp(0.0, n.toDouble());
    final i = x.floor();
    if (i >= n) return table[n];
    return table[i] + (table[i + 1] - table[i]) * (x - i);
  }

  static double keyed(List<double> xs, List<double> ys, double x) {
    if (x <= xs[0]) return ys[0];
    final n = xs.length - 1;
    if (x >= xs[n]) return ys[n];
    var i = 0;
    while (i < n - 1 && x > xs[i + 1]) {
      i++;
    }
    return ys[i] +
        (ys[i + 1] - ys[i]) * smooth((x - xs[i]) / (xs[i + 1] - xs[i]));
  }

  static double rain(double h) => keyed(rainH, rainV, h);

  /// The sky's 48 OKLab numbers at hour [h], written into [out].
  static void sky(double h, List<double> out) {
    final n = skyH.length - 1;
    var i = 0;
    if (h >= skyH[n]) {
      i = n - 1;
    } else {
      while (i < n - 1 && h > skyH[i + 1]) {
        i++;
      }
    }
    final span = skyH[i + 1] - skyH[i];
    final f = h <= skyH[0]
        ? 0.0
        : (h >= skyH[n] ? 1.0 : smooth(clamp01((h - skyH[i]) / span)));
    mixLab(skyP[i], skyP[i + 1], f, out);
  }

  /// Control-point offsets (32 numbers) at hour [h] and ambient time [amb], written into [out].
  static void offsets(double h, double amb, double rain, List<double> out) {
    final tau = amb / loop * math.pi * 2;
    final sun = h < 3 ? h / 3 : (h < 6 ? 1.0 : (h < 8 ? 1 - (h - 6) / 2 : 0.0));
    for (var j = 0; j < 4; j++) {
      for (var i = 0; i < 4; i++) {
        final k = (j * 4 + i) * 2;
        final edgeX = i == 0 || i == 3, edgeY = j == 0 || j == 3;
        final s = (i * 7 + j * 13) * .37;
        var dx =
            .05 * math.sin(tau * (1 + ((i + j) & 1)) + s) +
            .055 * math.sin(h * .75 + i * 1.3 + j * .6);
        var dy =
            .03 * math.cos(tau * (1 + (i & 1)) + s * 1.7) +
            .035 * math.cos(h * .6 + j * 1.7 + i * .4);
        dx += -.07 * sun * (i / 3) * (1 - j / 3);
        dy += .05 * sun * (i / 3) * (1 - j / 3) + .04 * rain * (edgeY ? 0 : 1);
        out[k] = edgeX ? 0 : dx;
        out[k + 1] = edgeY ? 0 : dy;
      }
    }
  }

  // ---------------------------------------------------------------- the film

  static double filmHour(double t) {
    if (t < 2) return 0;
    if (t < 4.6) return 4 * easeInOut(seg(t, 2, 4.6));
    if (t < 5.6) return 4 + smooth(seg(t, 4.6, 5.6));
    if (t < 7.6) return 5 + 3 * easeInOut(seg(t, 5.6, 7.6));
    if (t < 8.8) return 8 + smooth(seg(t, 7.6, 8.8));
    if (t < 13) return 9 + 6 * easeInOut(seg(t, 8.8, 11.2));
    return 15 * (1 - easeInOut(seg(t, 13, 14.6)));
  }

  /// Rain is kept off the glass while the row rewinds to Now.
  static double filmRainGate(double t) =>
      1 -
      smooth(seg(t, 13 - .2, 13 + .1)) *
          (1 - smooth(seg(t, 14.6 - .1, 14.6 + .2)));

  /// Weight of condition [c] at hour [h]: a tent around each hour that has it.
  static double condWeight(int c, double h) {
    var w = 0.0;
    for (var i = 0; i < hours.length; i++) {
      if (hours[i].cond != c) continue;
      final d = (h - i).abs();
      if (d < 1) w += 1 - d;
    }
    return smooth(clamp01(w));
  }
}
