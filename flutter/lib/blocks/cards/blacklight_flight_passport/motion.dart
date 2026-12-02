import 'dart:math' as math;
import 'dart:typed_data';

/// One frame of the analytic timeline (Swift's `BlacklightFlightPassportMotion.Frame`). Filled in
/// place by [BfpMotion.frameAt] so a frame allocates nothing.
class BfpFrame {
  double t = 0, fade = 1, count = 1, press = 0, uv = 0, glow = 0;
  final routes = Float64List(18);
}

/// What the finger and the clock add to the timeline (Swift's `Driver`).
class BfpDriver {
  double t = 0;

  /// 0 the loop plays, 1 a toggle runs to [stop], 2 held after a touch.
  int mode = 0;
  double stop = 0, rate = 1, last = -10;

  /// A clock that never stops: the rosette, the button's breath, the hologram sheen.
  double amb = 0;
  double torch = 0, torchAim = 0, tx = 200, ty = 400;
  double pressAim = 0, pressP = 0;

  void reset() {
    t = 0;
    mode = 0;
    stop = 0;
    rate = 1;
    last = -10;
    amb = 0;
    torch = 0;
    torchAim = 0;
    tx = 200;
    ty = 400;
    pressAim = 0;
    pressP = 0;
  }
}

abstract final class BfpMotion {
  static const loop = 9.0;
  static const resume = 2.0;
  static const uvPeak = 5.2;
  static const fadeA = .5, fadeB = .85;
  static const drawA = .9, drawB = 3.2;
  static const pressA = 3.55, pressB = 3.72;
  static const uvOnA = 3.72, uvOnB = 4.55;
  static const glowA = 4.4, glowB = 5.2;
  static const pressOffA = 6.75, pressOffB = 6.9;
  static const uvOffA = 6.9, uvOffB = 7.6;

  /// Reduce Motion's cross-fade between daylight and the blacklight.
  static const crossfade = .22;

  static double clamp(double v) => math.min(1, math.max(0, v));
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double easeOutCubic(double x) =>
      1 - math.pow(1 - clamp(x), 3).toDouble();
  static double easeInOut(double x) {
    final p = clamp(x);
    return p < .5
        ? 16 * math.pow(p, 5).toDouble()
        : 1 - math.pow(-2 * p + 2, 5).toDouble() / 2;
  }

  static double smooth(double x) {
    final p = clamp(x);
    return p * p * (3 - 2 * p);
  }

  static double quadInOut(double p) =>
      p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2).toDouble() / 2;

  static double routeAt(int route, double t) {
    if (t < fadeA || t >= drawB + .2) return 1;
    if (t < drawA) return 1;
    final start = drawA + route / 17 * (drawB - drawA - .55);
    return easeInOut(seg(t, start, start + .55));
  }

  static double routeFade(double t) =>
      t >= fadeA && t < drawA ? 1 - smooth(seg(t, fadeA, fadeB)) : 1;

  static BfpFrame frameAt(double t, BfpFrame f) {
    final counting = t >= fadeA && t < drawB + .3;
    f
      ..t = t
      ..count = counting
          ? (t < drawA
                ? 1 - smooth(seg(t, fadeA, fadeB))
                : easeOutCubic(seg(t, drawA, drawB)))
          : 1;
    final pOn = seg(t, pressA, pressB), pOff = seg(t, pressOffA, pressOffB);
    f.press = pOn > 0 && pOn < 1
        ? math.sin(math.pi * pOn)
        : pOff > 0 && pOff < 1
        ? math.sin(math.pi * pOff)
        : 0;
    f.uv = t < uvOffA
        ? easeInOut(seg(t, uvOnA, uvOnB))
        : 1 - easeInOut(seg(t, uvOffA, uvOffB));
    f.glow = t < uvOffA
        ? smooth(seg(t, glowA, glowB))
        : 1 - smooth(seg(t, uvOffA, uvOffA + .3));
    for (var i = 0; i < 18; i++) {
      f.routes[i] = routeAt(i, t);
    }
    f.fade = routeFade(t);
    return f;
  }

  static double follow(double current, double aim, double k, double dt) =>
      current + (aim - current) * (1 - math.exp(-dt * k));

  static void step(BfpDriver d, double dt, double now, bool auto) {
    if (d.mode == 1) {
      d.t += dt * d.rate;
      if (d.t >= d.stop) {
        d.t = d.stop >= loop ? 0 : d.stop;
        d
          ..mode = 2
          ..rate = 1
          ..last = now;
      }
    } else if (d.mode == 2) {
      if (auto && d.torchAim == 0 && now - d.last >= resume) d.mode = 0;
    } else if (auto) {
      d.t = (d.t + dt) % loop;
    }
    d.amb = (d.amb + dt) % loop;
    d.torch = follow(d.torch, d.torchAim, d.torchAim > 0 ? 14 : 9, dt);
    d.pressP = follow(d.pressP, d.pressAim, d.pressAim > 0 ? 40 : 16, dt);
  }

  static bool isUv(double t) => t >= uvOnA + .3 && t < uvOffA;

  static void touched(BfpDriver d, double now) {
    d.last = now;
    if (d.mode != 0) return;
    d.rate = 1;
    if (d.t >= pressA && d.t < uvPeak) {
      d
        ..mode = 1
        ..stop = uvPeak;
    } else if (d.t >= pressOffA && d.t < uvOffB) {
      d
        ..mode = 1
        ..stop = loop;
    } else {
      d.mode = 2;
    }
  }

  /// Switches the blacklight; true when it ends up on.
  static bool toggle(BfpDriver d) {
    if (isUv(d.t) || (d.t >= uvPeak && d.t < uvOffA)) {
      d
        ..t = pressOffA
        ..stop = loop
        ..rate = 1.25;
    } else {
      d
        ..t = d.t >= drawB + .3 || d.t < fadeA ? pressA : d.t
        ..stop = uvPeak
        ..rate = 1.25;
    }
    d.mode = 1;
    return isUv(d.stop - .01);
  }
}
