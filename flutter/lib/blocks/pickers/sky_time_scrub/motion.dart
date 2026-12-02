import 'dart:math' as math;

/// SkyTimeScrubMotion.swift: the 10 s film, the solar model and the 402 × 874 reference layout.
abstract final class SkyMotion {
  static const loop = 10.0;
  static const rest = 1086.0;

  static double clamp(double v, [double lo = 0, double hi = 1]) =>
      math.min(hi, math.max(lo, v));
  static double mix(double a, double b, double p) => a + (b - a) * p;
  static double wrap(double v) => ((v % 1440) + 1440) % 1440;

  /// JS Math.round: the upper integer at a negative half.
  static double round(double v) => (v + .5).floorToDouble();
  static double smooth(double v) {
    final x = clamp(v);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  static double diff(double a, double b) => (wrap(a - b + 720) - 720).abs();

  static double dayParam(double minutes, SkyDay day) {
    final m = wrap(minutes);
    return m <= day.noon
        ? (m - day.sunrise) / (day.noon - day.sunrise) * .5
        : .5 + (m - day.noon) / (day.sunset - day.noon) * .5;
  }

  static double fromDay(double d, SkyDay day) => d <= .5
      ? day.sunrise + d / .5 * (day.noon - day.sunrise)
      : day.noon + (d - .5) / .5 * (day.sunset - day.noon);

  /// (elevation in degrees, sun x in reference points).
  static (double, double) solar(double minutes, SkyDay day) {
    final m = wrap(minutes), d = dayParam(m, day);
    double elevation;
    if (m >= day.sunrise && m <= day.sunset) {
      elevation = day.maxElevation * math.sin(math.pi * clamp(d));
    } else {
      final length = 1440 - (day.sunset - day.sunrise);
      final n =
          (m > day.sunset ? m - day.sunset : m + 1440 - day.sunset) / length;
      elevation = -45 * math.sin(math.pi * clamp(n));
    }
    return (elevation, 86 + 230 * d);
  }

  static double sunHeight(double elevation, SkyDay day, double projection) =>
      103 *
          math.max(math.sin(elevation * math.pi / 180) * day.lift, -.5) *
          projection +
      4 * math.exp(-math.pow(elevation / 3, 2));

  static double semiHeight(double elevation) {
    final x = clamp(elevation / 2);
    return 7.7 * mix(.72, 1, x * x * (3 - 2 * x));
  }

  static double arch(double x, double centre, double amplitude) {
    final q = clamp((x - 201) / 201, -1, 1), q2 = q * q;
    return centre +
        amplitude -
        2 *
            amplitude *
            math.pow(
              math.max(.0001, math.cos(q * 1.57079633)),
              1.75 - .75 * q2 + 1.63 * q2 * q2,
            );
  }

  static double evTarget(double elevation) =>
      mix(-.35, .9, smooth((-elevation + 1) / 15));
  static double target(double minutes, SkyDay day) =>
      evTarget(solar(minutes, day).$1);

  static (double, double) nearest(double m, List<double> detents) {
    var best = m, distance = 1e9;
    for (final d in detents) {
      final candidate = d + round((m - d) / 1440) * 1440;
      if ((candidate - m).abs() < distance) {
        best = candidate;
        distance = (candidate - m).abs();
      }
    }
    return (best, distance);
  }

  static String label(
    double minutes,
    SkyDay day,
    double now, {
    bool named = true,
  }) {
    final m = wrap(round(minutes)).toInt();
    final clock =
        '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    if (!named) return clock;
    if (diff(m.toDouble(), day.sunset) < 3) return 'Sunset · $clock';
    if (diff(m.toDouble(), day.sunrise) < 3) return 'Sunrise · $clock';
    if (diff(m.toDouble(), day.noon) < 3) return 'Solar noon · $clock';
    if (diff(m.toDouble(), now) < 3) return 'Now';
    return clock;
  }

  static double hintAt(double t) =>
      t < 8.1 ? 1 - smooth((t - .6) / .35) : smooth((t - 8.1) / .6);

  // R.skyTint: 15 elevation stops of 10 values (elevation + three RGB triples).
  static const _tint = <double>[
    -18,
    27,
    24,
    47,
    9,
    8,
    16,
    224,
    48,
    26,
    -12,
    28,
    25,
    50,
    12,
    11,
    19,
    224,
    48,
    26,
    -6,
    19,
    21,
    45,
    82,
    57,
    26,
    224,
    48, //
    26,
    -3,
    28,
    41,
    57,
    114,
    73,
    24,
    224,
    48,
    26,
    -1,
    31,
    44,
    54,
    116,
    64,
    18,
    224,
    48,
    26,
    0,
    31,
    43,
    51,
    115,
    61,
    16, //
    255,
    106,
    30,
    1,
    33,
    46,
    54,
    118,
    63,
    16,
    255,
    129,
    41,
    2,
    36,
    51,
    58,
    122,
    68,
    16,
    255,
    171,
    63,
    3,
    37,
    54,
    59,
    128, //
    77,
    18,
    255,
    194,
    74,
    4.5,
    38,
    54,
    58,
    137,
    94,
    22,
    255,
    220,
    146,
    6,
    38,
    54,
    58,
    145,
    115,
    27,
    255,
    246,
    218,
    10,
    34, //
    48,
    55,
    153,
    154,
    40,
    255,
    246,
    218,
    18,
    22,
    33,
    55,
    106,
    141,
    141,
    255,
    246,
    218,
    30,
    20,
    32,
    61,
    106,
    153,
    177,
    255, //
    246,
    218,
    45,
    21,
    33,
    64,
    106,
    154,
    182,
    255,
    246,
    218,
    62,
    21,
    34,
    66,
    105,
    154,
    183,
    255,
    246,
    218,
  ];

  /// Nine tint values for an elevation, written into [out] (no allocation per frame).
  static void skyTint(double elevation, List<double> out) {
    final e = math.min(_tint[150], math.max(_tint[0], elevation));
    var i = 0;
    while (i < 14 && e > _tint[(i + 1) * 10]) {
      i++;
    }
    final a = i * 10, b = a + 10, span = _tint[b] - _tint[a];
    final t = span > 0 ? (e - _tint[a]) / span : 0.0;
    for (var k = 1; k < 10; k++) {
      out[k - 1] = _tint[a + k] + (_tint[b + k] - _tint[a + k]) * t;
    }
  }
}

class SkyDay {
  factory SkyDay({
    double sunrise = 372,
    double noon = 751,
    double sunset = 1098,
    double maxElevation = 62,
  }) {
    final rise = math.min(math.max(sunrise, 1.0), 1437.0),
        set = math.min(math.max(sunset, rise + 2), 1439.0);
    return SkyDay._(
      rise,
      math.min(math.max(noon, rise + 1), set - 1),
      set,
      math.min(89.0, math.max(1.0, maxElevation)),
    );
  }
  const SkyDay._(this.sunrise, this.noon, this.sunset, this.maxElevation);
  final double sunrise, noon, sunset, maxElevation;
  double get night => sunset + 71;
  double get lift =>
      math.sin(62 * math.pi / 180) / math.sin(maxElevation * math.pi / 180);
}

class SkyPose {
  double minutes = SkyMotion.rest;
  double ev = 0;
  double held = 0;
  double wake = 0;
  double hint = 1;
  final ticks = [99.0, 99.0, 99.0];
  double press = 0;

  void copyFrom(SkyPose o) {
    minutes = o.minutes;
    ev = o.ev;
    held = o.held;
    wake = o.wake;
    hint = o.hint;
    ticks
      ..[0] = o.ticks[0]
      ..[1] = o.ticks[1]
      ..[2] = o.ticks[2];
    press = o.press;
  }
}

/// The film: key minutes, a baked exposure track (120 Hz) and the row-tick times (240 Hz probe).
class SkyTimeline {
  SkyTimeline({
    required this.day,
    this.now = SkyMotion.rest,
    bool adapt = true,
    double up = .18,
    double down = .6,
  }) {
    final events = <double>[
      for (var i = 0; i < 3; i++) ...[
        day.sunrise + i * 1440,
        day.sunset + i * 1440,
      ],
    ]..sort();
    final next = events.where((e) => e > now + .5).toList();
    k = [
      now,
      next[0],
      math.min(next[0] + 172, (next[0] + next[1]) / 2),
      next[1],
      now + 1440,
    ];
    ev.add(SkyMotion.target(now, day));
    const step = 1.0 / 120;
    for (var i = 1; i <= 1200; i++) {
      final target = SkyMotion.target(minutes(i * step), day), prev = ev[i - 1];
      final tau = target < prev ? up : down;
      ev.add(
        adapt
            ? prev +
                  (target - prev) * (1 - math.exp(-step / math.max(tau, .001)))
            : target,
      );
    }
    final rowTimes = [day.noon, day.sunset, day.night];
    var prev = minutes(0);
    for (var i = 1; i <= 2400; i++) {
      final t = i * (1.0 / 240), cur = minutes(t);
      for (var r = 0; r < 3; r++) {
        if (((prev - rowTimes[r]) / 1440).floor() !=
            ((cur - rowTimes[r]) / 1440).floor())
          ticks[r].add(t);
      }
      prev = cur;
    }
  }

  final SkyDay day;
  final double now;
  late final List<double> k;
  final ev = <double>[];
  final ticks = <List<double>>[[], [], []];

  double minutes(double t) {
    final mix = SkyMotion.mix, smooth = SkyMotion.smooth;
    if (t <= .9) return k[0];
    if (t >= 7.6) return k[4];
    if (t < 1.7) return mix(k[0], k[1], smooth((t - .9) / (1.7 - .9)));
    if (t < 2.7) return k[1];
    if (t < 3.5) return mix(k[1], k[2], smooth((t - 2.7) / (3.5 - 2.7)));
    if (t < 4.1) return k[2];
    if (t < 5.6) {
      final u = (t - 4.1) / (5.6 - 4.1);
      return mix(k[2], k[3], u * u);
    }
    final u = (t - 5.6) / (7.6 - 5.6);
    return mix(k[3], k[4], 1 - (1 - u) * (1 - u));
  }

  double exposure(double t) {
    final restEV = SkyMotion.target(now, day);
    if (t >= 8 || t <= .6) return restEV;
    final p = SkyMotion.clamp(t / (1.0 / 120), 0, ev.length - 1.0),
        i = p.floor();
    final value = SkyMotion.mix(
      ev[i],
      ev[math.min(i + 1, ev.length - 1)],
      p - i,
    );
    final target = SkyMotion.target(minutes(t), day);
    return SkyMotion.clamp(
      SkyMotion.mix(value, restEV, SkyMotion.smooth((t - 7.6) / (8 - 7.6))),
      target - .8,
      target + 1.2,
    );
  }

  /// The pose at film time [time] into [out].
  void sample(double time, SkyPose out) {
    const loop = SkyMotion.loop;
    final t = ((time % loop) + loop) % loop;
    out
      ..minutes = minutes(t)
      ..ev = exposure(t)
      ..held =
          SkyMotion.smooth((t - .6) / (.9 - .6)) *
          (1 - SkyMotion.smooth((t - 7.6) / (8 - 7.6)))
      ..wake = math.max(
        0,
        SkyMotion.clamp(t - .75, 0, .6) - SkyMotion.clamp((t - 7.8) * 2, 0, .6),
      )
      ..hint = SkyMotion.hintAt(time)
      ..press = 0;
    for (var r = 0; r < 3; r++) {
      var age = 99.0;
      final list = ticks[r];
      for (var i = list.length - 1; i >= 0; i--) {
        if (list[i] <= t) {
          age = t - list[i];
          break;
        }
      }
      out.ticks[r] = age;
    }
  }
}

/// SkyTimeScrubLayout: every rect of the screen from size, insets and the font scale.
class SkyLayout {
  SkyLayout({
    required this.width,
    required this.height,
    required double top,
    required double bottom,
    required double fontScale,
  }) : s = width / 402,
       textScale = fontScale,
       largeText = fontScale > 1.5 {
    final topShift = math.max(0.0, top - 62 * s),
        available = math.max(0.0, height - bottom - 16 * s);
    controlsH = largeText ? (20 + 24 + 18 * fontScale) * s : 62 * s;
    controlsY = math.min(765 * s + topShift, available - controlsH);
    final compact = math.min(
      1.0,
      math.max(.64, (controlsY - top) / ((765 - 62) * s)),
    );
    double instrument(double y) => top + (y - 62) * s * compact;
    hintX = largeText ? 16 * s : 67 * s;
    hintW = width - hintX * 2;
    final lines = largeText
        ? (238 * s * fontScale / (hintW - 48 * s)).ceilToDouble()
        : 1.0;
    hintH = math.max(28 * s, (lines * 18 * fontScale + 8) * s);
    rulerY = math.min(instrument(481), controlsY - (3 * 48 + 44) * s);
    horizon = math.min(instrument(358), rulerY - 123 * s);
    arcCentre = horizon - 7 * s;
    arcAmplitude = math.min(87 * s * compact, rulerY - 43 * s - arcCentre);
    scheduleY = largeText
        ? rulerY + 52 * s
        : math.max(
            math.min(instrument(525), controlsY - 236 * s - 8 * s),
            rulerY + 36 * s,
          );
    scheduleH = math.max(
      48 * s,
      math.min(236 * s, controlsY - scheduleY - 8 * s),
    );
    rowH = largeText
        ? 78 * s
        : math.max(40 * s, math.min(78 * s, scheduleH / 3));
    chipY = rulerY - 76 * s;
    hintY = rulerY - 48 * s - hintH;
    tipY = rulerY - 22 * s;
  }

  final double width, height, s, textScale;
  final bool largeText;
  late final double controlsY,
      controlsH,
      rulerY,
      horizon,
      arcCentre,
      arcAmplitude,
      chipY,
      hintX,
      hintW,
      hintH;
  late final double hintY, tipY, scheduleY, scheduleH, rowH;
  double get projection => arcAmplitude / s / 87;
}
