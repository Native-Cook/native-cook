import 'dart:math' as math;
import 'dart:typed_data';

/// Floating Letters Stir — where every letter is, as a pure function of the loop time, plus the small live
/// simulation a finger drives (Swift's `FloatingLettersStirMotion`, line by line).
///
/// LOOP = 10 s
///   0.00 – 0.80   rest: the phrase readable, letters bobbing 1–2 pt on the ambient swell.
///   0.80 – 1.20   the ghost finger lands left of the phrase (fade 0.4 s, scale 1.25 → 1).
///   1.20 – 4.80   the stir: 1.6 clockwise turns of an elliptical spiral around the phrase, a ring every 0.5 s
///                 (8 rings, each alive 2.8 s, front at 150 pt/s); each letter is carried by the
///                 Gaussian-weighted integral of the finger's velocity near it, then keeps turning and spins.
///   4.80 – 5.10   the finger lifts.
///   6.30 – 8.35   home: an underdamped spring per letter (zeta 0.62, omega 6.5 rad/s), 60 ms apart.
///   8.35 – 10.0   rest.
abstract final class FloatingLettersStirMotion {
  static const loop = 10.0;

  static const ghostIn = .8;
  static const stirA = 1.2;
  static const stirB = 4.8;
  static const ghostOut = 5.1;
  static const stirTurns = 1.6;
  static const _stirPhi0 = math.pi * 1.1;
  static const _stirR0 = 1.02;
  static const _stirR1 = .6;

  static const pushSigma = 70.0;
  static const pushGain = .55;
  static const pushMax = 130.0;
  static const pushSpread = 16.0;
  static const _pushLead = .35;
  static const _pushRise = 1.6;

  static const returnAt = 6.3;
  static const returnStagger = .06;
  static const _zeta = .62;
  static const _omega = 6.5;
  static const _settled = 2.0;

  static const ripples = 8;
  static const rippleT0 = 1.25;
  static const rippleEvery = .5;
  static const rippleLife = 2.8;
  static const rippleSpeed = 150.0;
  static const rippleLambda = 34.0;
  static const rippleWidth = 30.0;
  static const _rippleK = 2 * math.pi / rippleLambda;

  /// Letters ride the rings: lift in pt per unit height, tilt in rad per unit slope.
  static const bobLift = 3.0;
  static const bobTilt = .05;

  static const _tau = math.pi * 2;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double easeInOutSine(double x) => .5 - .5 * math.cos(math.pi * x);
  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// Unit step response of the return spring (0 → 1, a little past 1 on the way).
  static double springStep(double tau) {
    if (tau <= 0) return 0;
    if (tau >= _settled) return 1;
    final root = math.sqrt(1 - _zeta * _zeta);
    final wd = _omega * root;
    final e = math.exp(-_zeta * _omega * tau);
    return 1 - e * (math.cos(wd * tau) + (_zeta / root) * math.sin(wd * tau));
  }

  /// Where the ghost finger is at loop time t, written into out[0], out[1].
  static void stirPos(double t, FlsGeo geo, Float64List out) {
    final u = easeInOutSine(seg(t, stirA, stirB));
    final phi = _stirPhi0 + _tau * stirTurns * u;
    final r = _stirR0 + (_stirR1 - _stirR0) * u;
    out[0] = geo.cx + geo.hw * r * math.cos(phi);
    out[1] = geo.cy + geo.hh * r * math.sin(phi);
  }

  /// How visible the ghost finger is (0…1).
  static double ghostAt(double t) =>
      seg(t, ghostIn, stirA) * (1 - seg(t, stirB, ghostOut));

  /// Integrates the scripted finger's velocity near each home. Runs once per layout.
  static List<FlsPush> makePushes(List<(double, double)> homes, FlsGeo geo) {
    const samples = 180;
    const step = (stirB - stirA) / samples;
    final out = <FlsPush>[];
    final a = Float64List(2), b = Float64List(2);
    for (var n = 0; n < homes.length; n++) {
      final home = homes[n];
      final i = n.toDouble();
      var sx = 0.0, sy = 0.0, sw = 0.0, st = 0.0;
      for (var s = 0; s < samples; s++) {
        final t0 = stirA + step * s;
        stirPos(t0, geo, a);
        stirPos(t0 + step, geo, b);
        final mx = (a[0] + b[0]) / 2 - home.$1;
        final my = (a[1] + b[1]) / 2 - home.$2;
        final w = math.exp(-(mx * mx + my * my) / (2 * pushSigma * pushSigma));
        final dx = b[0] - a[0];
        final dy = b[1] - a[1];
        sx += dx * w;
        sy += dy * w;
        final len = math.sqrt(dx * dx + dy * dy) * w;
        sw += len;
        st += len * (t0 + step / 2);
      }
      final raw = math.sqrt(sx * sx + sy * sy) * pushGain;
      final mag = pushMax * (1 - math.exp(-raw / pushMax));
      final k = raw > .001 ? mag / (raw / pushGain) : 0.0;
      final side = hash(i * 5.31 + 2) > .22 ? 1.0 : -.45;
      // Water spreads what it carries: a little outward from the middle of the phrase, so letters part.
      final ox = home.$1 - geo.cx;
      final oy = home.$2 - geo.cy;
      final ol = math.max(1.0, math.sqrt(ox * ox + oy * oy));
      final spread =
          (pushSpread + pushSpread * 2 * hash(i * 3.9 + 6)) *
          math.min(1.0, mag / 50);
      out.add(
        FlsPush(
          sx * k + (ox / ol) * spread,
          sy * k + (oy / ol) * spread * .8,
          sw > .001 ? st / sw : (stirA + stirB) / 2,
          side * (.3 + .8 * hash(i * 7.77 + 3)) * math.min(1.0, mag / 60),
        ),
      );
    }
    return out;
  }

  /// Offset, rotation and scale of letter n at loop time t, relative to its home, written into [o].
  static void autoOffset(double t, int n, FlsPush push, FlsPose o) {
    final i = n.toDouble();
    final start = push.tc - _pushLead;
    if (t <= start) return o.set(0, 0, 0, 1);
    final h1 = hash(i * 3.17 + 1);
    final h2 = hash(i * 9.13 + 4);
    final ret = returnAt + returnStagger * i;
    final tau = math.min(t, ret) - start;
    final e = easeOutCubic(clamp01(tau / _pushRise));
    // The carry keeps turning with the vortex; a small eddy rides on it.
    final turn = (.1 + .12 * h1) * tau;
    final c = math.cos(turn), s = math.sin(turn);
    final eddyR = 5 + 7 * h2;
    final eddyA = h1 * _tau + (.9 + .7 * h2) * tau;
    final ox =
        e * (push.px * c - push.py * s) +
        e * eddyR * (math.cos(eddyA) - math.cos(h1 * _tau));
    final oy =
        e * (push.px * s + push.py * c) +
        e * eddyR * (math.sin(eddyA) - math.sin(h1 * _tau));
    final rot =
        push.spin * (1 - math.exp(-tau / 1.4)) +
        .06 * e * math.sin(1.7 * tau + i);
    final sc = 1 + .03 * e * math.sin(2.1 * tau + i * 1.3);
    if (t < ret) return o.set(ox, oy, rot, sc);

    final k = 1 - springStep(t - ret);
    final a = .5 * k;
    final ca = math.cos(a), sa = math.sin(a);
    o.set(
      k * (ox * ca - oy * sa),
      k * (ox * sa + oy * ca),
      k * rot,
      1 + k * (sc - 1),
    );
  }

  /// The ambient swell under letter n at ambient time a (period LOOP): dy (pt) into out[0], tilt (rad) into out[1].
  static void swellAt(double a, int n, Float64List out) {
    final i = n.toDouble();
    final p = _tau * a / loop;
    final f1 = hash(i * 2.11 + 9) * _tau;
    final f2 = hash(i * 4.57 + 11) * _tau;
    out[0] = 1.3 * math.sin(p + f1) + .7 * math.sin(2 * p + f2);
    out[1] = .012 * math.sin(p + f2);
  }

  /// Rings on the water, as a flat list of `ripples` × [x, y, age (s), strength]; strength 0 = unused.
  static void autoRipples(
    double t,
    FlsGeo geo,
    Float64List out, {
    required bool on,
  }) {
    out.fillRange(0, out.length, 0);
    if (!on) return;
    for (var k = 0; k < ripples; k++) {
      final born = rippleT0 + rippleEvery * k;
      final age = t - born;
      if (age > 0 && age < rippleLife) {
        stirPos(born, geo, _xy);
        out[k * 4] = _xy[0];
        out[k * 4 + 1] = _xy[1];
        out[k * 4 + 2] = age;
        out[k * 4 + 3] = .6 + .4 * hash(k * 6.3 + 17);
      }
    }
  }

  static final _xy = Float64List(2);

  /// Height and slope (divided by the wave number) of the rings at a point, into out[0..2].
  static void ripplesAt(double x, double y, Float64List rips, Float64List out) {
    var h = 0.0, gx = 0.0, gy = 0.0;
    for (var k = 0; k < ripples; k++) {
      final amp = rips[k * 4 + 3];
      if (amp <= 0) continue;
      final age = rips[k * 4 + 2];
      final dx = x - rips[k * 4];
      final dy = y - rips[k * 4 + 1];
      final d = math.max(.001, math.sqrt(dx * dx + dy * dy));
      final off = d - rippleSpeed * age;
      if (off > rippleWidth * 2.5 || off < -rippleWidth * 2.5) continue;
      final env =
          amp * seg(age, 0, .15) * math.pow(1 - clamp01(age / rippleLife), 1.5);
      final g = math.exp(-(off * off) / (rippleWidth * rippleWidth));
      final sn = math.sin(off * _rippleK), cs = math.cos(off * _rippleK);
      final dh =
          env *
          g *
          (cs - ((2 * off) / (rippleWidth * rippleWidth * _rippleK)) * sn);
      h += env * g * sn;
      gx += dh * dx / d;
      gy += dh * dy / d;
    }
    out[0] = h;
    out[1] = gx;
    out[2] = gy;
  }

  // Under a real finger: a small live simulation

  static const _fingerSigma = 95.0;
  static const _fingerMax = 1800.0;
  static const _couple = 9.0;
  static const _drag = 2.2;
  static const _softK = 1.2;
  static const _firmK = 42.0;
  static const _edge = 28.0;
  static const _edgeK = 30.0;

  /// One step of the live water. While stirring the letters follow the water the finger moves (velocity
  /// coupling, Gaussian of 95 pt), drift against drag and feel only a faint pull home; with `settle` the pull
  /// is a critically damped spring. Past the screen's margins a spring pushes back (the rubber band).
  static void stepSim(
    FlsSim s,
    List<(double, double)> homes,
    FlsFinger finger,
    FlsGeo geo,
    double dt, {
    required bool settle,
  }) {
    final k = settle ? _firmK : _softK;
    final c = settle ? 2 * math.sqrt(_firmK) : _drag;
    final sp = math.sqrt(finger.vx * finger.vx + finger.vy * finger.vy);
    final cap = sp > _fingerMax ? _fingerMax / sp : 1.0;
    final fvx = finger.vx * cap, fvy = finger.vy * cap;
    for (var i = 0; i < homes.length; i++) {
      final x = homes[i].$1 + s.x[i];
      final y = homes[i].$2 + s.y[i];
      var ax = -k * s.x[i] - c * s.vx[i];
      var ay = -k * s.y[i] - c * s.vy[i];
      var ar =
          -(settle ? _firmK : .4) * s.r[i] -
          (settle ? 2 * math.sqrt(_firmK) : 1.6) * s.vr[i];
      if (finger.on && sp > 20) {
        final dx = x - finger.x;
        final dy = y - finger.y;
        final near = math.exp(
          -(dx * dx + dy * dy) / (2 * _fingerSigma * _fingerSigma),
        );
        final pull = _couple * (.04 + near);
        ax += (fvx - s.vx[i]) * pull;
        ay += (fvy - s.vy[i]) * pull;
        // The water turns around the finger's path: letters beside it are spun by its curl.
        ar += ((dx * fvy - dy * fvx) / 5200) * near;
      }
      if (!settle) {
        if (x < _edge) ax += (_edge - x) * _edgeK;
        if (x > geo.w - _edge) ax -= (x - (geo.w - _edge)) * _edgeK;
        if (y < _edge * 2) ay += (_edge * 2 - y) * _edgeK;
        if (y > geo.h - _edge * 2) ay -= (y - (geo.h - _edge * 2)) * _edgeK;
      }
      s.vx[i] += ax * dt;
      s.vy[i] += ay * dt;
      s.vr[i] += ar * dt;
      s.x[i] += s.vx[i] * dt;
      s.y[i] += s.vy[i] * dt;
      s.r[i] += s.vr[i] * dt;
    }
  }

  /// How far from rest the live water is (pt-like units).
  static double simEnergy(FlsSim s) {
    var e = 0.0;
    for (var i = 0; i < s.x.length; i++) {
      e = math.max(
        e,
        s.x[i].abs() +
            s.y[i].abs() +
            (s.vx[i].abs() + s.vy[i].abs()) * .05 +
            s.r[i].abs() * 30,
      );
    }
    return e;
  }
}

/// The phrase box the stir circles: centre and half extents, and the screen.
class FlsGeo {
  const FlsGeo(this.cx, this.cy, this.hw, this.hh, this.w, this.h);
  final double cx, cy, hw, hh, w, h;
}

/// What the scripted stir does to one letter: its carry (pt), when the finger passed, its spin target (rad).
class FlsPush {
  const FlsPush(this.px, this.py, this.tc, this.spin);
  final double px, py, tc, spin;
}

class FlsPose {
  double dx = 0, dy = 0, rot = 0, scale = 1;
  void set(double x, double y, double r, double s) {
    dx = x;
    dy = y;
    rot = r;
    scale = s;
  }
}

/// Per letter: offset, velocity, rotation and its speed.
class FlsSim {
  FlsSim(int n)
    : x = Float64List(n),
      y = Float64List(n),
      vx = Float64List(n),
      vy = Float64List(n),
      r = Float64List(n),
      vr = Float64List(n);
  final Float64List x, y, vx, vy, r, vr;
}

/// The finger: where it is, how fast it moves (pt/s), and whether it is down.
class FlsFinger {
  double x = 0, y = 0, vx = 0, vy = 0;
  bool on = false;
}
