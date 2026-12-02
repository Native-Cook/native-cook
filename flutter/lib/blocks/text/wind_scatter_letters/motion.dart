import 'dart:math' as math;
import 'dart:typed_data';

/// A body's home: the centre of its glyph or leaf, and how far it may scatter (1 for glyphs, less
/// for leaves).
class WindScatterLettersHome {
  const WindScatterLettersHome(this.x, this.y, this.reach);
  final double x, y, reach;
}

/// dx, dy, rotation (rad) and scale of a body relative to its home.
class WindScatterLettersPose {
  double x = 0, y = 0, r = 0, s = 1;

  void set(double x, double y, double r, double s) {
    this.x = x;
    this.y = y;
    this.r = r;
    this.s = s;
  }
}

/// Where every glyph and leaf is, as a pure function of the loop time (9 s):
///   0.0 – 1.6   rest: the headline set, six leaves lying on the ridge.
///   1.6 – 2.4   the gust builds: streaks sweep in, the glyphs tremble (up to 3°), eight leaves blow in.
///   2.2 – 3.2   the glyphs lift off one by one from the left, drifting, circling an eddy, tumbling.
///   5.0 – 7.2   they come home on an underdamped spring (ζ 0.55, ω 9 rad/s), 30 ms apart.
///   7.2 – 9.0   rest.
abstract final class WindScatterLettersMotion {
  static const loop = 9.0;
  static const groundLeaves = 6;
  static const flyingLeaves = 8;
  static const _liftAt = 2.2;
  static const _liftSpread = .45;
  static const _liftLen = 1.0;
  static const _returnAt = 5.0;
  static const _returnStagger = .03;
  static const _zeta = .55;
  static const _omega = 9.0;
  static const _settled = 2.1;

  /// Seconds without wind before the home springs firm up, and the two trails' lags.
  static const idle = 2.0;
  static const trailLag = [0.0, .045, .09];

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double easeInOutCubic(double x) {
    if (x < .5) return 4 * x * x * x;
    final v = -2 * x + 2;
    return 1 - v * v * v / 2;
  }

  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// Unit step response of the return spring.
  static double springStep(double tau) {
    if (tau <= 0) return 0;
    if (tau >= _settled) return 1;
    final root = math.sqrt(1 - _zeta * _zeta);
    final wd = _omega * root;
    final e = math.exp(-_zeta * _omega * tau);
    return 1 - e * (math.cos(wd * tau) + (_zeta / root) * math.sin(wd * tau));
  }

  /// How strong the gust is (0…1): streaks, tremble, trails.
  static double gustAt(double t) =>
      easeInOutCubic(seg(t, 1.6, 2.4)) * (1 - easeInOutCubic(seg(t, 4.6, 5.6)));

  /// Depth of body i: every third glyph sits behind the others, the rest come forward.
  static double depthOf(int i) {
    final h = hash(i * 9.13 + 4);
    return i % 3 == 1 ? -(.15 + .15 * h) : .1 + .35 * h;
  }

  /// The pose of body [i] at loop time [t] into [out].
  static void autoOffset(
    double t,
    int i,
    WindScatterLettersHome home,
    double w,
    double h,
    WindScatterLettersPose out,
  ) {
    final di = i.toDouble();
    final h1 = hash(di * 3.17 + 1);
    final h2 = hash(di * 5.31 + 2);
    final h3 = hash(di * 7.77 + 3);
    final h4 = hash(di * 9.13 + 4);
    // Tremble before lift-off.
    final lift = _liftAt + _liftSpread * clamp01(home.x / w) + .05 * h1;
    final tremble =
        3 *
        math.pi /
        180 *
        easeInOutCubic(seg(t, 1.6, lift)) *
        math.sin(t * 23 + di * 1.9);
    if (t < lift) {
      out.set(0, 0, tremble, 1);
      return;
    }

    // The drift: toward a spot spread over the screen, kept on it.
    final tx = math.min(
      w - 40,
      math.max(40, home.x + (60 + 240 * h1) * home.reach),
    );
    final ty = math.min(
      h * .82,
      math.max(h * .12, home.y + (-250 + 440 * h2) * home.reach),
    );
    final ax = tx - home.x;
    final ay = ty - home.y;
    final r = (20 + 40 * h3) * home.reach;
    final wv = (1.5 + 1.5 * h4) * (h1 > .5 ? 1 : -1);
    final spin = (.8 + 1.4 * h3) * (h2 > .5 ? 1 : -1);
    final depth = depthOf(i);

    final ret = _returnAt + _returnStagger * di;
    final tf = math.min(t, ret) - lift;
    final e = easeOutCubic(clamp01(tf / _liftLen));
    final th = h1 * 6.283 + wv * tf;
    final sx =
        e * ax * (1 - math.exp(-tf / .9)) +
        e * r * (math.cos(th) - math.cos(h1 * 6.283));
    final sy =
        e * ay * (1 - math.exp(-tf / .9)) +
        e * r * (math.sin(th) - math.sin(h1 * 6.283));
    final rot = e * (spin * tf + .44 * math.sin(tf * 5 + di));
    final sc = 1 + e * depth * (1 + .1 * math.sin(tf * 3 + di));
    if (t < ret) {
      out.set(sx, sy, rot + tremble * (1 - e), sc);
      return;
    }

    // Home on the spring; the offset turns as it shrinks so the way back curves.
    final k = 1 - springStep(t - ret);
    final a = .6 * k;
    final c = math.cos(a), s = math.sin(a);
    out.set(
      k * (sx * c - sy * s),
      k * (sx * s + sy * c),
      k * rot,
      1 + k * (sc - 1),
    );
  }

  /// One of the leaves crossing the screen into [out] (x, y, rotation, flip −1…1, scale); false
  /// when it is off screen.
  static bool flyingLeaf(double t, int j, double w, double h, Float64List out) {
    final dj = j.toDouble();
    final h1 = hash(dj * 11.3 + 21);
    final h2 = hash(dj * 4.7 + 22);
    final start = 1.75 + 1.9 * h1;
    final dur = 2.2 + 1.2 * h2;
    final u = seg(t, start, start + dur);
    if (u <= 0 || u >= 1) return false;
    final y0 = h * (.18 + .55 * h2);
    out[0] = -50 + (w + 100) * easeInOutCubic(u);
    out[1] = y0 + math.sin(u * 6.283 * (1 + h1)) * 40 + u * 90;
    out[2] = u * (5 + 6 * h1) * (h2 > .5 ? 1 : -1);
    out[3] = math.cos(u * 6.283 * (2 + h2 * 2));
    out[4] = .85 + .5 * h1;
    return true;
  }

  /// One wind streak's travel: a segment 0.32 of the path long runs along it, twice.
  static double streakTravel(double clock, int i) {
    final a = 1.6 + i * .13;
    final p1 = seg(clock, a, a + 1.1);
    final p = p1 < 1 ? p1 : seg(clock, a + 1.4, a + 2.5);
    return easeInOutCubic(p) * 1.32;
  }
}

/// Finger wind: at (fx, fy) moving at (fvx, fvy) pt/s, [on] while touching.
class WindScatterLettersWind {
  double fx = 0, fy = 0, fvx = 0, fvy = 0;
  bool on = false;
}

/// The touch simulation: per body offset, velocity, rotation and its speed, plus history for trails.
class WindScatterLettersSim {
  WindScatterLettersSim(int n)
    : x = Float64List(n),
      y = Float64List(n),
      vx = Float64List(n),
      vy = Float64List(n),
      r = Float64List(n),
      vr = Float64List(n),
      px0 = Float64List(n),
      py0 = Float64List(n),
      px1 = Float64List(n),
      py1 = Float64List(n);

  final Float64List x, y, vx, vy, r, vr, px0, py0, px1, py1;

  /// One step. Home springs are soft while the wind blows, firm when [settle] is set.
  void step(
    List<WindScatterLettersHome> homes,
    WindScatterLettersWind wind,
    double dt,
    bool settle,
  ) {
    final k = settle ? 70.0 : 9.0;
    final c = settle ? 2 * math.sqrt(70.0) : 2.2;
    for (var i = 0; i < homes.length; i++) {
      px1[i] = px0[i];
      py1[i] = py0[i];
      px0[i] = x[i];
      py0[i] = y[i];
      var ax = -k * x[i] - c * vx[i];
      var ay = -k * y[i] - c * vy[i];
      var ar = -k * r[i] - c * vr[i];
      if (wind.on) {
        final dx = homes[i].x + x[i] - wind.fx;
        final dy = homes[i].y + y[i] - wind.fy;
        final d2 = dx * dx + dy * dy;
        final near = math.exp(-d2 / (2 * 120 * 120)) * homes[i].reach;
        final sp = math.min(
          3000.0,
          math.sqrt(wind.fvx * wind.fvx + wind.fvy * wind.fvy),
        );
        final on = sp > 40 ? 1.0 : 0.0;
        ax += (wind.fvx * (.15 + 4.5 * near)) * on;
        ay += (wind.fvy * (.15 + 4.5 * near) - 60 * near) * on;
        ar += ((dx * wind.fvy - dy * wind.fvx) / 4000) * near;
      }
      vx[i] += ax * dt;
      vy[i] += ay * dt;
      vr[i] += ar * dt;
      x[i] += vx[i] * dt;
      y[i] += vy[i] * dt;
      r[i] += vr[i] * dt;
    }
  }

  double get energy {
    var e = 0.0;
    for (var i = 0; i < x.length; i++) {
      e = math.max(
        e,
        x[i].abs() +
            y[i].abs() +
            vx[i].abs() * .05 +
            vy[i].abs() * .05 +
            r[i].abs() * 30,
      );
    }
    return e;
  }
}
