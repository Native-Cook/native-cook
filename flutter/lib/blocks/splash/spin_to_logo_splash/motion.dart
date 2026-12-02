import 'dart:math' as math;

// Spin to Logo Splash: the scene's fixed numbers and the film (Swift's SpinToLogoSplashMotion). glTF space: y up,
// the outer arch's radius is 1, the arches stand on their feet at y = 0 round the vertical axis through the origin.
// Every film value is a pure function of the loop time t, so t = loop gives the same frame as t = 0; the turn of the
// sculpture (yaw, degrees) is a separate value a finger can own.
//
//  0.0 –  1.25 poster: the sculpture still, the floor track empty, "Give it a full turn." above
//  1.25 – 3.45 a ghost finger drags left to right, lets go; the turn decelerates: 0 -> 181 deg
//  3.3  – 5.0  a second flick takes it to exactly 360 deg; the track closes and pops
//  5.1  – 6.5  the fold: the camera sinks to the front; the middle and inner arches swing round with an overshoot;
//              the pearl drops onto the baseline and bounces once
//  6.6  – 7.15 hand-off: the flat 2D mark fades in over the 3D one, the 3D fades out; a gleam crosses it
//  7.45 – 9.1  the mark rises and shrinks to the top, "arca" sets letter by letter, the welcome screen fades up
//  9.1  – 11.4 hold
// 11.4  – 14.0 everything in reverse back to the poster. Last frame = first frame.

class V3 {
  const V3(this.x, this.y, this.z);
  final double x, y, z;
  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  double get length => math.sqrt(dot(this));
}

class Shot {
  const Shot(this.eye, this.target);
  final V3 eye, target;
}

class Arch {
  const Arch(this.name, this.r, this.a, this.b);
  final String name;
  final double r, a, b;
}

class Basis {
  const Basis(this.f, this.rx, this.rz, this.u, this.focal);
  final V3 f;
  final double rx, rz;
  final V3 u;
  final double focal;
}

abstract final class SpinToLogoSplashMotion {
  static const loop = 14.0;

  // scene
  static const arches = [
    Arch('ArchOuter', 1.0, .092, .115),
    Arch('ArchMiddle', .74, .086, .108),
    Arch('ArchInner', .49, .08, .1),
  ];
  static const restYaw = [0.0, 60.0, -60.0];
  static const pearlR = .17;
  static const pearlFloat = .62;
  static const trackR = 1.16;

  static const hfovDeg = 26.0;
  static const near = .1;
  static const far = 40.0;

  static const poster = Shot(V3(0, 1.655, 5.246), V3(0, 0, 0));
  static const front = Shot(V3(0, .42, 5.9), V3(0, .3, 0));

  static const paperTop = 0xF4F1EC;
  static const paperMid = 0xEFEBE4;
  static const paperBottom = 0xE6E1D9;
  static const ink = 0x1D1C1A;
  static const mute = 0x6E6961;
  static const markColors = [0x1D1C1A, 0xC2A27B, 0x2B2926, 0xCF4A2A];

  // phases
  static const down1 = 1.25, drag1 = 1.4, rel1 = 2.25, stop1 = 3.45;
  static const down2 = 3.3, drag2 = 3.45, rel2 = 4.2;
  static const turnEnd = 5.0;
  static const foldStart = 5.15, foldEnd = 6.5;
  static const handoff = 6.6;
  static const riseStart = 7.45, riseEnd = 8.35;
  static const welcomeIn = 8.3;
  static const holdEnd = 11.4;
  static const unfoldStart = 12.7, unfoldEnd = 13.75;

  static const yawPerPt = .45;
  static const _d1 = 75.0;
  static const _td1 = stop1 - rel1;
  static const _t1 = rel1 - drag1;
  static const _v1 = 2 * _d1 / _t1;
  static const a1 = _d1 + _v1 * _td1 / 2;
  static const _t2 = rel2 - drag2;
  static const _td2 = turnEnd - rel2;
  static const d2 = (360 - a1) / (1 + _td2 / _t2);
  static const _v2 = 2 * d2 / _t2;

  static const idle = 2.0;
  static const returnDuration = 1.2;

  /// Where the story clock starts after a finger completes the turn (just before the track's pop).
  static const storyT0 = turnEnd - .05;

  /// Reduced motion: the welcome screen, still.
  static const reducedT = 10.0;

  // helpers
  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double lerp(double a, double b, double k) => a + (b - a) * k;
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInCubic(double x) => x * x * x;

  /// Ease out with a small overshoot (about 4 %).
  static double easeOutBack(double x) {
    const c1 = 1.05, c3 = c1 + 1;
    return 1 + c3 * math.pow(x - 1, 3) + c1 * math.pow(x - 1, 2);
  }

  static double bump(double t, double a, double b) {
    final k = math.sin(math.pi * seg(t, a, b));
    return k * k;
  }

  static double bezier(double x1, double y1, double x2, double y2, double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    double bx(double s) =>
        3 * (1 - s) * (1 - s) * s * x1 + 3 * (1 - s) * s * s * x2 + s * s * s;
    double by(double s) =>
        3 * (1 - s) * (1 - s) * s * y1 + 3 * (1 - s) * s * s * y2 + s * s * s;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 30; i++) {
      final m = (lo + hi) / 2;
      if (bx(m) < x) {
        lo = m;
      } else {
        hi = m;
      }
    }
    return by((lo + hi) / 2);
  }

  static double easeInOutTouch(double x) => bezier(.65, 0, .35, 1, x);

  // the turn
  static double _flick(
    double t,
    double a,
    double r,
    double d,
    double v,
    double td,
  ) {
    if (t <= a) return 0;
    if (t < r) {
      final x = (t - a) / (r - a);
      return d * x * x;
    }
    final u = math.min((t - r) / td, 1.0);
    return d + v * td / 2 * (1 - (1 - u) * (1 - u));
  }

  /// Turn of the sculpture in the film (degrees). 360 from turnEnd on: the same pose as 0.
  static double filmYaw(double t) {
    if (t >= turnEnd) return 360;
    return _flick(t, drag1, rel1, _d1, _v1, _td1) +
        _flick(t, drag2, rel2, d2, _v2, _td2);
  }

  /// The ghost finger: x offset in degrees of drag, visibility, press.
  static (double, double, double) filmFinger(double t) {
    if (t >= down1 - .15 && t < rel1 + .3) {
      final k = clamp01((t - drag1) / _t1);
      return (
        -_d1 / 2 + _d1 * k * k,
        easeOutCubic(seg(t, down1 - .15, drag1)) *
            (1 - easeOutCubic(seg(t, rel1, rel1 + .25))),
        seg(t, down1, drag1) * (1 - seg(t, rel1, rel1 + .12)),
      );
    }
    if (t >= down2 - .15 && t < turnEnd) {
      final k = clamp01((t - drag2) / _t2);
      return (
        -d2 / 2 + d2 * k * k,
        easeOutCubic(seg(t, down2 - .15, drag2)) *
            (1 - easeOutCubic(seg(t, rel2, rel2 + .25))),
        seg(t, down2, drag2) * (1 - seg(t, rel2, rel2 + .12)),
      );
    }
    return (0, 0, 0);
  }

  static double trackFill(double t, double yaw) =>
      t >= 9 ? 0 : clamp01(yaw.abs() / 360);
  static double trackPop(double t) => bump(t, turnEnd - .05, turnEnd + .4);

  // the fold
  static double archYaw(double t, int i) {
    final rest = restYaw[i];
    if (rest == 0) return 0;
    final lag = i == 1 ? 0.0 : .15;
    final fold = easeOutBack(
      seg(t, foldStart + .1 + lag, foldStart + 1.1 + lag),
    );
    final unfold = easeInOutCubic(
      seg(t, unfoldStart + lag * .6, unfoldEnd - .15 + lag * .6),
    );
    return rest * (1 - fold + unfold);
  }

  static double pearlY(double t) {
    const dropA = foldStart + .3;
    const land = dropA + .45;
    if (t < dropA) return pearlFloat;
    if (t < land) {
      final x = seg(t, dropA, land);
      return lerp(pearlFloat, pearlR, x * x);
    }
    if (t < unfoldStart) {
      final u = seg(t, land, land + .36);
      return pearlR + .075 * math.sin(math.pi * u) * (1 - u * .3);
    }
    return lerp(
      pearlR,
      pearlFloat,
      easeInOutCubic(seg(t, unfoldStart + .1, unfoldEnd)),
    );
  }

  static double camFront(double t) =>
      easeInOutCubic(seg(t, turnEnd, foldEnd)) -
      easeInOutCubic(seg(t, 12.35, 13.95));

  static Shot cameraAt(double t) {
    final k = camFront(t);
    return Shot(
      poster.eye + (front.eye - poster.eye) * k,
      poster.target + (front.target - poster.target) * k,
    );
  }

  static Shot get handoffCamera => cameraAt(handoff);

  // layers
  static double stageVisible(double t) =>
      1 - seg(t, handoff + .25, handoff + .55) + seg(t, 12.4, 12.7);
  static double markVisible(double t) =>
      easeOutCubic(seg(t, handoff, handoff + .35)) * (1 - seg(t, 12.6, 12.85));
  static (double, double) markGleam(double t) {
    final u = seg(t, handoff + .35, handoff + .95);
    return (
      lerp(-.25, 1.25, easeInOutCubic(u)),
      bump(t, handoff + .35, handoff + .95),
    );
  }

  static double markRise(double t) =>
      easeInOutCubic(seg(t, riseStart, riseEnd)) -
      easeInOutCubic(seg(t, 11.7, 12.5));
  static double posterUi(double t) =>
      1 -
      easeOutCubic(seg(t, turnEnd + .1, turnEnd + .5)) +
      easeInOutCubic(seg(t, 13.35, 13.95));
  static double wordLetter(double t, int i) {
    final a = 7.9 + i * .05;
    return easeOutCubic(seg(t, a, a + .5)) *
        (1 - easeInCubic(seg(t, 11.5, 11.8)));
  }

  static double welcomeItem(double t, int j) {
    final a = welcomeIn + j * .08;
    final b = holdEnd + (3 - j) * .04;
    return easeOutCubic(seg(t, a, a + .55)) *
        (1 - easeInCubic(seg(t, b, b + .3)));
  }

  // the stage camera, for drawing 2D over 3D
  static Basis basis(Shot c, double width) {
    var f = c.target - c.eye;
    final fl = f.length;
    f = fl > 0 ? f * (1 / fl) : const V3(0, 0, -1);
    var rx = -f.z, rz = f.x;
    final rl = math.sqrt(rx * rx + rz * rz);
    if (rl > 0) {
      rx /= rl;
      rz /= rl;
    }
    final u = V3(-rz * f.y, rz * f.x - rx * f.z, rx * f.y);
    return Basis(f, rx, rz, u, width / 2 / math.tan(hfovDeg * math.pi / 360));
  }

  /// Screen point (pt) and depth of a world point.
  static (double, double, double) project(
    Shot c,
    Basis b,
    double w,
    double h,
    V3 p,
  ) {
    final q = p - c.eye;
    final z = q.dot(b.f);
    return (
      w / 2 + (q.x * b.rx + q.z * b.rz) / z * b.focal,
      h / 2 - q.dot(b.u) / z * b.focal,
      z,
    );
  }
}
