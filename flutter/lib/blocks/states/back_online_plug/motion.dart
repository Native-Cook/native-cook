import 'dart:math' as math;

/// One drawn instant: lateral `a` (1 at rest, 0 on the socket axis), depth `z` (1 out, 0 seated),
/// the sway, the wall colour, the headline flip, the chip count and the spark.
class BackOnlinePlugFrame {
  double a = 1, z = 1, sway = 0, flip = 0, spark = 0;
  double wallR = BackOnlinePlugMotion.offline.$1;
  double wallG = BackOnlinePlugMotion.offline.$2;
  double wallB = BackOnlinePlugMotion.offline.$3;
  int chip = 1;

  void setOff() {
    a = z = 1;
    sway = flip = spark = 0;
    _wall(BackOnlinePlugMotion.offline);
    chip = 1;
  }

  void setOn() {
    a = z = sway = spark = 0;
    flip = 1;
    _wall(BackOnlinePlugMotion.online);
    chip = 3;
  }

  void _wall((double, double, double) c) {
    wallR = c.$1;
    wallG = c.$2;
    wallB = c.$3;
  }
}

/// Swift's `BackOnlinePlugMotion`: the 7 s film as functions of loop time, and the finger's model.
abstract final class BackOnlinePlugMotion {
  static const loop = 7.0;
  static const period = 7.0 / 3;
  static const restDX = -64.0, restDY = 92.0;
  static final restDistance = math.sqrt(restDX * restDX + restDY * restDY);
  static const offline = (46.0, 59.0, 52.0);
  static const online = (31.0, 107.0, 64.0);
  static const flash = (44.0, 138.0, 82.0);

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double out(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double ease(double x) =>
      x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2).toDouble() / 2;
  static double mod(double x, double m) => ((x % m) + m) % m;
  static double bounce(double u) =>
      u < 0 || u >= .35 ? 0 : -.03 * math.exp(-12 * u) * math.sin(30 * u);

  static double lateral(double t) {
    if (t >= 1 && t < 1.6) return 1 - ease(seg(t, 1, 1.6));
    if (t >= 1.6 && t < 5.3) return 0;
    if (t >= 5.3 && t < 5.9) return ease(seg(t, 5.3, 5.9));
    return 1;
  }

  static double depth(double t) {
    if (t >= 1.55 && t < 1.85) {
      final s = seg(t, 1.55, 1.85);
      return 1 - s * s;
    }
    if (t >= 1.85 && t < 4.8) return bounce(t - 1.85);
    if (t >= 4.8 && t < 5.3) return out(seg(t, 4.8, 5.3));
    return 1;
  }

  static void wall(double t, BackOnlinePlugFrame f) {
    var from = offline, to = offline;
    var u = 0.0;
    if (t >= 1.85 && t < 5) {
      final a = seg(t, 1.85, 1.97);
      if (a < 1) {
        from = offline;
        to = flash;
        u = a;
      } else {
        from = flash;
        to = online;
        u = ease(seg(t, 1.97, 2.6));
      }
    } else if (t >= 5) {
      from = online;
      to = offline;
      u = ease(seg(t, 5, 5.6));
    }
    f
      ..wallR = from.$1 + (to.$1 - from.$1) * u
      ..wallG = from.$2 + (to.$2 - from.$2) * u
      ..wallB = from.$3 + (to.$3 - from.$3) * u;
  }

  static double flip(double t) {
    if (t >= 1.9 && t < 5.1) return seg(t, 1.9, 2.3);
    return t >= 5.1 ? 1 - seg(t, 5.1, 5.5) : 0;
  }

  static int chip(double t) => math.min(3, 1 + (seg(t, 2.3, 4.6) * 3).floor());

  /// The film at beat [t]; [c] is the running clock the sway is measured on.
  static void frame(
    BackOnlinePlugFrame out,
    double t,
    double c,
    double start, {
    double? a,
    double? z,
    double env = 1,
  }) {
    final aa = a ?? lateral(t), zz = z ?? depth(t);
    out
      ..a = aa
      ..z = zz
      ..sway = zz <= .5
          ? 0
          : math.sin(2 * math.pi * (c - start) / period) * aa * env
      ..flip = flip(t)
      ..chip = chip(t)
      ..spark = seg(t, 1.82, 2.05);
    wall(t, out);
  }
}

typedef _M = BackOnlinePlugMotion;

/// The finger's model (Swift's `BackOnlinePlugMotion.Touch`). Plug: still, drag, seat, unseat,
/// return. Screen: offline, seat, unseat.
class BackOnlinePlugTouch {
  bool manual = false, touching = false;
  double loopStart = 0, resumeAt = -1, lastTouch = -100;
  int pk = 0;
  double pFrom = 1, pAt = 0, dragDist = 0;
  int vk = 0;
  double vAt = 0;
  int chip = 1;
  double env = 1;

  void _reset() {
    manual = touching = false;
    loopStart = 0;
    resumeAt = -1;
    lastTouch = -100;
    pk = 0;
    pFrom = 1;
    pAt = dragDist = 0;
    vk = 0;
    vAt = 0;
    chip = 1;
    env = 1;
  }

  static (double, double) seatTimes(double from) {
    final push = math.max(0.0, .6 * from - .05);
    return (push, push + .3);
  }

  (double, double) plug(double c) {
    switch (pk) {
      case 1:
        return (_M.clamp(pFrom - dragDist / _M.restDistance), 1);
      case 2:
        final u = c - pAt, align = .6 * pFrom, times = seatTimes(pFrom);
        final a = align > 0 ? pFrom * (1 - _M.ease(_M.clamp(u / align))) : 0.0;
        if (u < times.$2) {
          final s = _M.seg(u, times.$1, times.$2);
          return (a, 1 - s * s);
        }
        return (a, _M.bounce(u - times.$2));
      case 3:
        return (
          _M.ease(_M.seg(c - pAt, .5, 1.1)),
          _M.out(_M.seg(c - pAt, 0, .5)),
        );
      case 4:
        return (pFrom + (1 - pFrom) * _M.out(_M.seg(c, pAt, pAt + .35)), 1);
      default:
        return (pFrom, vk == 1 ? 0 : 1);
    }
  }

  double beat(double c) => vk == 1
      ? math.min(1.85 + (c - vAt), 4.79)
      : vk == 2
      ? math.min(4.8 + (c - vAt), 5.9)
      : 0;

  void frame(BackOnlinePlugFrame out, double c) {
    if (!manual) {
      _M.frame(out, _M.mod(c - loopStart, _M.loop), c, loopStart);
      return;
    }
    final p = plug(c);
    _M.frame(out, beat(c), c, loopStart, a: p.$1, z: p.$2, env: env);
    if (vk == 2) out.chip = chip;
    if (vk != 1) out.spark = 0;
  }

  bool online(double c) {
    if (manual) return vk == 1 && c >= vAt;
    final t = _M.mod(c - loopStart, _M.loop);
    return t >= 1.85 && t < 4.8;
  }

  void takeOver(double c) {
    resumeAt = -1;
    lastTouch = c;
    if (manual) return;
    manual = true;
    final t = _M.mod(c - loopStart, _M.loop);
    pk = 0;
    pFrom = 1;
    vk = 0;
    if (t >= 1 && t < 4.8) {
      pk = 2;
      pAt = c - (t - 1);
      vk = 1;
      vAt = c - (t - 1.85);
    } else if (t >= 4.8 && t < 5.9) {
      pk = 3;
      pAt = c - (t - 4.8);
      vk = 2;
      vAt = pAt;
      chip = 3;
    }
  }

  void seat(double c) {
    final from = plug(c).$1;
    pk = 2;
    pFrom = from;
    pAt = c;
    vk = 1;
    vAt = c + seatTimes(from).$2;
  }

  void unseat(double c) {
    chip = _M.chip(beat(c));
    pk = 3;
    pAt = c;
    vk = 2;
    vAt = c;
  }

  bool canGrab(double c) => plug(c).$2 >= 1 && !(vk == 1 && c >= vAt);

  void grab(double c) {
    pFrom = plug(c).$1;
    pk = 1;
    dragDist = 0;
    if (vk == 1) vk = 0;
  }

  void drag(double dx, double dy, double c) {
    dragDist = -(dx * _M.restDX + dy * _M.restDY) / _M.restDistance;
    lastTouch = c;
  }

  void release(double c, {required bool tap}) {
    final a = plug(c).$1;
    if (tap || a * _M.restDistance <= 40) {
      seat(c);
      return;
    }
    pk = 4;
    pFrom = a;
    pAt = c;
  }

  void toggle(double c) {
    if (vk == 1) {
      if (c >= vAt) unseat(c);
      return;
    }
    if (pk == 3 && plug(c).$2 < 1) return;
    seat(c);
  }

  bool settled(double c) {
    if (pk == 1 || (pk == 2 && c < vAt + .8)) return false;
    if (pk == 3 && c < pAt + 1.1) return false;
    if (pk == 4 && c < pAt + .35) return false;
    return vk != 2 || c >= vAt + 1.1;
  }

  void step(double c, double dt, {required bool autoPlay}) {
    if (!manual) return;
    final target = touching && pk == 1 ? 0.0 : 1.0;
    if (env != target) {
      env = (target - env).abs() < .002
          ? target
          : env + (target - env) * (1 - math.exp(-dt / .12));
    }
    if (!(autoPlay && !touching && c - lastTouch >= 2 && settled(c))) return;
    if (vk == 1) {
      unseat(c);
      return;
    }
    if (plug(c).$1 < 1) {
      pFrom = plug(c).$1;
      pk = 4;
      pAt = c;
      return;
    }
    if (resumeAt < 0) {
      resumeAt = loopStart + ((c - loopStart) / _M.period).ceil() * _M.period;
      return;
    }
    if (c >= resumeAt && env == 1) {
      final start = resumeAt;
      _reset();
      loopStart = start;
    }
  }
}
