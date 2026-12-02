import 'dart:math' as math;

typedef _M = SeasonTierMedalsMotion;

/// SeasonTierMedalsTheme.swift.
abstract final class SeasonTierMedalsTheme {
  static const names = ['BRONZE', 'SILVER', 'GOLD'];
  static const kickers = [
    'Your level in the spring season',
    'Your level in the summer season',
    'Your next level',
  ];
  static const titles = [
    'Bronze reached in April',
    'Earn 1,500 more points',
    'Gold starts at 2,000 points',
  ];
  static const nums = ['500 / 500', '500 / 2,000', '500 / 2,000'];
  static const feet = [
    '1% back as points on every purchase',
    'Get it by August 31 to reach Gold',
    '10% back on travel and dining',
  ];
  static const fills = [1.0, .25, .25];
  static const bars = [0xC98D68, 0xE9EAEE, 0xF2C56C];
  static const halos = [
    [1.0, .72, .55],
    [1.0, 1.0, 1.0],
    [1.0, .86, .55],
  ];
  static const pages = [
    [.42, .2, .1],
    [.26, .28, .36],
    [.46, .33, .08],
  ];
  static const metals = [
    [.86, .5, .33],
    [.9, .91, .94],
    [1.0, .76, .34],
  ];
  static const deeps = [
    [.36, .15, .08],
    [.3, .32, .38],
    [.47, .28, .05],
  ];

  /// The colour between two neighbouring levels at rail position [p], as 0xRRGGBB.
  static int blended(List<List<double>> colors, double p) {
    final i = math.min(1, math.max(0, p.floor()));
    final k = SeasonTierMedalsMotion.clamp(p - i);
    var hex = 0;
    for (var c = 0; c < 3; c++) {
      final v =
          (SeasonTierMedalsMotion.mix(colors[i][c], colors[i + 1][c], k) * 255)
              .round();
      hex = hex << 8 | v;
    }
    return hex;
  }
}

/// SeasonTierMedalsMotion.swift (stm-motion.ts), with the same semi-implicit Euler substeps.
abstract final class SeasonTierMedalsMotion {
  static const loop = 8.0;
  static const spin = .95;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double x) {
    final k = clamp(x);
    return k * k * (3 - 2 * k);
  }

  static double modulo(double t) => ((t % loop) + loop) % loop;
  static int target(double t) => t >= 1.4 && t < 4.4 ? 2 : 1;
  static int round(double p) => (p + .5).floor();

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  static double rubber(double p) {
    if (p < 0) return -.35 * _tanh(-p / .35);
    if (p > 2) return 2 + .35 * _tanh((p - 2) / .35);
    return p;
  }

  static double yaw(double since) {
    if (since < 0 || since >= spin) return 0;
    final x = clamp(since / spin) - 1;
    return 2 * math.pi * (2.2 * x * x * x + 1.2 * x * x);
  }

  static double flash(double since) => since > spin * .75 && since < spin + 1.2
      ? math.exp(-(since - spin * .75) * 3.2)
      : 0;

  /// The film at [t]: the rail replayed from rest in 1/120 s steps, as the RN `at(t)` hook.
  static SeasonTierMedalsFrame at(
    double t, {
    bool reduced = false,
    SeasonTierMedalsFrame? into,
  }) {
    final f = into ?? SeasonTierMedalsFrame();
    f.rail.reset();
    var st = 0.0;
    while (st < t) {
      final d = math.min(1 / 120, t - st);
      f.rail.script(st, d, st + d, reduced);
      st += d;
    }
    f
      ..time = t
      ..now = t;
    return f;
  }
}

class SeasonTierMedalsRail {
  double p = 1, v = 0, finger = 1, stiff = 150;
  int target = 1, mode = 0, landed = -1;
  final spins = [-10.0, -10.0, -10.0];

  void reset() {
    p = finger = 1;
    v = 0;
    stiff = 150;
    target = 1;
    mode = 0;
    landed = -1;
    spins.fillRange(0, 3, -10);
  }

  void setSpin(int index, double now) {
    spins[index] = now;
    landed = -1;
  }

  void step(double dt) {
    if (mode == 1) {
      if (dt > 0) v = v * .6 + ((finger - p) / dt) * .4;
      p = finger;
      return;
    }
    final c = 2 * math.sqrt(stiff) * .9;
    final n = math.max(1, (dt / (1 / 240)).ceil());
    final h = dt / n;
    for (var i = 0; i < n; i++) {
      v += (stiff * (target - p) - c * v) * h;
      p += v * h;
    }
  }

  void script(double t, double dt, double now, bool reduced) {
    final tg = SeasonTierMedalsMotion.target(t);
    if (tg != target) {
      target = tg;
      stiff = 70;
      if (!reduced) setSpin(tg, now);
    }
    step(dt);
  }
}

/// One medal on the rail.
class SeasonTierMedalsMedal {
  int index = 0;
  double x = 0, y = 0, radius = 0, yaw = 0, sweep = 9, glow = 0;
  bool visible = true;
}

class SeasonTierMedalsFrame {
  final rail = SeasonTierMedalsRail();
  double time = 0, now = 0;

  int get current =>
      math.min(2, math.max(0, SeasonTierMedalsMotion.round(rail.p)));

  double get flash {
    var m = 0.0;
    for (final s in rail.spins) {
      m = math.max(m, SeasonTierMedalsMotion.flash(now - s));
    }
    return m;
  }

  /// The light band across the front medal from 6 s to 7.1 s of the film (off at 9).
  double get sweep {
    final sw = SeasonTierMedalsMotion.clamp((time - 6) / 1.1);
    return sw > 0 && sw < 1
        ? SeasonTierMedalsMotion.mix(
            -2.2,
            2.2,
            SeasonTierMedalsMotion.smooth(sw),
          )
        : 9;
  }

  double layer(int i) =>
      SeasonTierMedalsMotion.clamp(1 - (rail.p - i).abs() * 2.1);

  /// The medals far from the rail's position first; writes into [out].
  void order(List<int> out) {
    out
      ..[0] = 0
      ..[1] = 1
      ..[2] = 2;
    for (var a = 0; a < 2; a++) {
      for (var b = 0; b < 2 - a; b++) {
        if ((out[b] - rail.p).abs() < (out[b + 1] - rail.p).abs()) {
          final x = out[b];
          out[b] = out[b + 1];
          out[b + 1] = x;
        }
      }
    }
  }

  void medal(int i, double width, double my, SeasonTierMedalsMedal m) {
    final o = i - rail.p;
    final ao = o.abs(), side = math.min(ao, 1.0), far = math.max(0.0, ao - 1);
    final rc = math.min(84.0, width * .21), sp = math.min(172.0, width * .43);
    final since = now - rail.spins[i];
    m
      ..index = i
      ..x =
          width / 2 + (o == 0 ? 0 : (o > 0 ? 1 : -1)) * (sp * side + far * 110)
      ..y = my + side * 4
      ..radius = rc * _M.mix(1, .64, side) * _M.mix(1, .8, math.min(far, 1))
      ..yaw =
          -o.clamp(-1.5, 1.5) * .62 +
          _M.yaw(since) +
          .05 * math.sin(2 * math.pi * 2 * time / _M.loop + i * 1.7)
      ..sweep = ao < .5 ? sweep : 9
      ..glow = -.42 * side + .5 * _M.flash(since)
      ..visible = ao <= 2.3;
  }
}

/// SeasonTierMedalsClock.swift: the film while untouched; a drag moves the rail under the finger, a
/// fling or release springs it to a level and spins that medal; two seconds after a touch the film goes on.
class SeasonTierMedalsDriver {
  SeasonTierMedalsDriver({this.buzz});

  /// 0 a selection tick, 1 a light tap (a medal lands), 2 a medium tap.
  void Function(int kind)? buzz;
  final frame = SeasonTierMedalsFrame();
  SeasonTierMedalsRail get rail => frame.rail;
  double _last = -10, _startP = 1, _at = 0;
  int _detent = 1;
  bool _byHand = false;

  double get now => frame.now;

  bool get filmPlaying => rail.mode != 1 && now - _last >= 2;

  bool get settled {
    if (rail.mode == 1 ||
        (rail.p - rail.target).abs() > 1e-6 ||
        rail.v.abs() > 1e-6)
      return false;
    for (final s in rail.spins) {
      if (now - s < SeasonTierMedalsMotion.spin + 1.2) return false;
    }
    return true;
  }

  void step(double raw, {required bool auto, required bool reduced}) {
    final dt = math.min(raw, .05);
    frame.now += dt;
    final playing = auto && !reduced && rail.mode != 1 && now - _last >= 2;
    if (playing) {
      frame.time += math.min(raw, .5);
      if (frame.time >= SeasonTierMedalsMotion.loop)
        frame.time -= SeasonTierMedalsMotion.loop;
      rail.script(frame.time, dt, now, reduced);
    } else {
      rail.step(dt);
    }
    if (_byHand && !playing) {
      for (var i = 0; i < 3; i++) {
        final since = now - rail.spins[i];
        if (since >= SeasonTierMedalsMotion.spin * .78 &&
            since < SeasonTierMedalsMotion.spin &&
            rail.landed != i) {
          rail.landed = i;
          buzz?.call(1);
        }
      }
    }
  }

  bool _go(int target, bool spin, bool reduced) {
    final tg = target.clamp(0, 2);
    final changed = tg != rail.target;
    rail
      ..target = tg
      ..stiff = reduced ? 260 : 150;
    if ((changed || spin) && !reduced) rail.setSpin(tg, now);
    return changed;
  }

  void adjust(int dir, bool reduced) {
    _last = now;
    if (_go(rail.target + dir, false, reduced)) buzz?.call(0);
  }

  void begin() {
    _last = now;
    _startP = rail.p;
    _at = now;
    _detent = SeasonTierMedalsMotion.round(rail.p);
    _byHand = true;
    rail
      ..mode = 1
      ..finger = rail.p;
  }

  void drag(double dx, double width) {
    _last = now;
    rail.finger = SeasonTierMedalsMotion.rubber(
      _startP - dx / math.min(172.0, width * .43),
    );
    final next = SeasonTierMedalsMotion.round(rail.finger.clamp(0, 2));
    if (next != _detent) {
      _detent = next;
      buzz?.call(0);
    }
  }

  /// [localY] is the point's y in the touch strip; like RN (and Swift) it is compared with the
  /// screen's `my`, so a tap almost never picks a side medal. Kept as the reference does.
  void end(
    double x,
    double localY,
    double dx,
    double vx,
    double width,
    double my,
    bool reduced,
  ) {
    _last = now;
    rail.mode = 0;
    final sp = math.min(172.0, width * .43), rc = math.min(84.0, width * .21);
    if (dx.abs() <= 8 && now - _at < .35) {
      if ((localY - my).abs() < rc * 1.2) {
        final pick = SeasonTierMedalsMotion.round(
          rail.p +
              SeasonTierMedalsMotion.round((x - width / 2) / sp).clamp(-1, 1),
        );
        final changed = _go(pick, true, reduced);
        buzz?.call(changed ? 0 : 2);
      }
      return;
    }
    rail.v = -vx / sp;
    _go(SeasonTierMedalsMotion.round(rail.p + rail.v * .16), false, reduced);
  }
}
