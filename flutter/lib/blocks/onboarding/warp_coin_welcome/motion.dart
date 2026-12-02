import 'dart:math' as math;

// Warp Coin Welcome: the loop's timeline as pure functions of the loop time, and the touch state
// (Swift `WarpCoinWelcomeMotion`, `WarpCoinWelcomeTouch`, `WarpCoinWelcomePose`, `WarpCoinWelcomeFrame`).

const double warpLoop = 7.0;
const double warpIdle = 2.0;

class WarpPose {
  WarpPose();

  /// ln of the depth (1 at rest), world offset from the vanishing point at depth 1, angles in radians.
  double lnZ = 0,
      x = 0,
      y = 162,
      pitch = 1.13,
      roll = 0,
      twist = 0,
      spin = 0,
      hop = 0;

  void reset() {
    lnZ = 0;
    x = 0;
    y = 162;
    pitch = 1.13;
    roll = 0;
    twist = 0;
    spin = 0;
    hop = 0;
  }

  /// `this += (o - this) * k`.
  void mixWith(WarpPose o, double k) {
    double m(double a, double b) => a + (b - a) * k;
    lnZ = m(lnZ, o.lnZ);
    x = m(x, o.x);
    y = m(y, o.y);
    pitch = m(pitch, o.pitch);
    roll = m(roll, o.roll);
    twist = m(twist, o.twist);
    spin = m(spin, o.spin);
    hop = m(hop, o.hop);
  }
}

class WarpFrame {
  WarpFrame();

  /// Continuous loop phase for twinkle and hover (seconds, 0 ..< loop).
  double phase = 0;

  /// Distance travelled through the tunnel (depth units; only its fraction matters).
  double travel = 0;

  /// Signed speed in depth units per second.
  double speed = WarpMotion.restSpeed;
  final pose = WarpPose();
  double glint = 0;
  double vanishShift = 0;
  double hover = 1;

  /// 0 at rest speed, 1 at full warp.
  double get warp =>
      ((speed.abs() - WarpMotion.restSpeed) / WarpMotion.boost).clamp(0.0, 1.0);

  void setRest() {
    phase = 0;
    travel = 0;
    speed = WarpMotion.restSpeed;
    pose.reset();
    glint = 0;
    vanishShift = 0;
    hover = 0;
  }
}

/// Touch state read by the frame function (Swift `WarpCoinWelcomeTouch`).
class WarpTouch {
  bool touching = false;
  double start = 0, engageFrom = 0;
  double? release;

  /// Loop time = clock - base (wrapped).
  double base = 0;

  /// Loop time held while the finger drives the scene.
  double heldStory = 0;
  double dragX = 0, dragY = 0, releaseX = 0, releaseY = 0;
  double spinStart = -10;
  double lastTravel = 0, lastClock = -1, lastStory = 0, travelOffset = 0;
  bool resumeApplied = true;
  double lastSpeed = WarpMotion.restSpeed;
  double _ax = 0, _ay = 0, _dx = 0, _dy = 0, _moved = 0;
  bool _full = false;

  double lastSpeedStep(double clock) => lastClock < 0
      ? 0
      : lastSpeed * math.min(.1, math.max(0, clock - lastClock));

  /// 0 → 1 blend from the loop's pose to the finger's control pose.
  double engage(double clock) {
    if (touching)
      return engageFrom +
          (1 - engageFrom) * WarpMotion.easeOut((clock - start) / .45);
    final r = release;
    if (r == null) return 0;
    final resume = r + warpIdle;
    if (clock < resume)
      return engageFrom +
          (1 - engageFrom) * WarpMotion.easeOut((clock - start) / .45);
    return 1 - WarpMotion.easeOut((clock - resume) / .45);
  }

  /// The drag the control pose follows: live while touching, then a critically damped return to 0.
  (double, double) drag(double clock) {
    if (touching) return (dragX, dragY);
    final r = release;
    if (r == null) return (0, 0);
    final age = math.max(0.0, clock - r);
    const tau = .16;
    final k = (1 + age / tau) * math.exp(-age / tau);
    return (releaseX * k, releaseY * k);
  }

  bool held(double clock) =>
      touching || (release != null && clock < release! + warpIdle);

  void begin(double x, double y, double clock) {
    final current = engage(clock);
    if (!held(clock)) heldStory = lastStory;
    engageFrom = current;
    touching = true;
    start = clock;
    release = null;
    resumeApplied = false;
    _ax = _dx = x;
    _ay = _dy = y;
    _moved = 0;
    dragX = 0;
    dragY = 0;
    _full = false;
  }

  /// Returns true when the drag passes full warp, for a haptic.
  bool move(double x, double y) {
    dragX = x - _ax;
    dragY = y - _ay;
    final dx = x - _dx, dy = y - _dy;
    _moved = math.max(_moved, math.sqrt(dx * dx + dy * dy));
    final c = WarpMotion.control(dragY);
    if (c > .9 && !_full) {
      _full = true;
      return true;
    }
    if (c < .7) _full = false;
    return false;
  }

  /// Returns true when the touch was a tap on the coin (it spins).
  bool end(double clock, double coinY) {
    touching = false;
    release = clock;
    releaseX = dragX;
    releaseY = dragY;
    final tap =
        _moved < 10 &&
        clock - start < .35 &&
        (_dx - 196.5).abs() < 150 &&
        (_dy - coinY).abs() < 95;
    if (tap && clock - spinStart > 1.0) {
      spinStart = clock;
      return true;
    }
    return false;
  }
}

abstract final class WarpMotion {
  /// One tunnel length per loop at rest.
  static const restSpeed = 1.0 / 7.0;

  /// Extra speed at full warp: 9 extra tunnel lengths over the loop (∫w = 3.45 s).
  static const boost = 9.0 / 3.45;

  static double vanishY(double height) => .45 * height;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOut(double x) {
    final u = clamp01(x);
    return 1 - (1 - u) * (1 - u) * (1 - u);
  }

  static double easeIn(double x) {
    final u = clamp01(x);
    return u * u * u;
  }

  static double easeInOut(double x) {
    final u = clamp01(x);
    if (u < .5) return 4 * u * u * u;
    final v = -2 * u + 2;
    return 1 - v * v * v / 2;
  }

  static double smooth(double x) {
    final u = clamp01(x);
    return u * u * (3 - 2 * u);
  }

  static double smoother(double x) {
    final u = clamp01(x);
    return u * u * u * (u * (u * 6 - 15) + 10);
  }

  static double wrap(double t) {
    final r = t.remainder(warpLoop);
    return r < 0 ? r + warpLoop : r;
  }

  /// Warp level: smoothstep up over 0.8–2.0 s, full until 3.9 s, down over 3.9–5.8 s.
  static double warp(double t) {
    if (t < .8 || t >= 5.8) return 0;
    if (t < 2.0) return smooth((t - .8) / 1.2);
    if (t < 3.9) return 1;
    return 1 - smooth((t - 3.9) / 1.9);
  }

  /// ∫₀ᵗ warp (the smoothstep's integral is x³ − x⁴/2).
  static double warpArea(double t) {
    double f(double x) => x * x * x - x * x * x * x / 2;
    if (t < .8) return 0;
    if (t < 2.0) return 1.2 * f((t - .8) / 1.2);
    if (t < 3.9) return .6 + (t - 2.0);
    if (t < 5.8) {
      final x = (t - 3.9) / 1.9;
      return 2.5 + 1.9 * (x - f(x));
    }
    return 3.45;
  }

  /// Travel over one loop is exactly 10 tunnel lengths.
  static double travel(double t) => restSpeed * t + boost * warpArea(t);
  static double speed(double t) => restSpeed + boost * warp(t);

  /// Step response of a spring (damping 0.62, period 1 s) from 1 to 0, forced to 0 after 1.8 s.
  static double settle(double tau) {
    if (tau <= 0) return 1;
    const zeta = .62, wn = 2 * math.pi;
    final wd = wn * math.sqrt(1 - zeta * zeta);
    const decay = zeta * wn;
    final v =
        math.exp(-decay * tau) *
        (math.cos(wd * tau) + decay / wd * math.sin(wd * tau));
    return v * (1 - smooth((tau - 1.4) / .4));
  }

  static final _far = math.log(9.0),
      _dip = math.log(.93),
      _close = math.log(.62);

  static void pose(double t, WarpPose p) {
    p.reset();
    if (t < 2.65) {
      final a = easeOut(seg(t, .85, 1.15));
      final f = easeIn(seg(t, 1.15, 2.25));
      final h = easeInOut(seg(t, 2.25, 2.65));
      p.lnZ = _dip * a + (_far - _dip) * f;
      p.pitch = 1.13 - .12 * a + .10 * f;
      p.roll = .25 * f;
      p.twist = -.9 * f + 1.8 * h;
    } else if (t < 3.6) {
      final r = smoother(seg(t, 2.65, 3.6));
      p.lnZ = _far + (_close - _far) * r;
      p.x = -50 * r;
      p.y = 162 - 52 * r;
      p.pitch = 1.11 + .15 * r;
      p.roll = .25 - .53 * r;
      p.twist = .9 - .55 * r;
    } else {
      final s = settle(t - 3.6);
      p.lnZ = _close * s;
      p.x = -50 * s;
      p.y = 162 - 52 * s;
      p.pitch = 1.13 + .13 * s;
      p.roll = -.28 * s;
      p.twist = .35 * s;
    }
  }

  static double glint(double t) {
    if (t <= 2.05 || t >= 2.95) return 0;
    final s = math.sin(math.pi * (t - 2.05) / .9);
    return s * s;
  }

  /// Warp control from the vertical drag: up is faster (1 = full warp), down drifts back (to −0.5).
  static double control(double dragY) {
    final c = -dragY / 240;
    if (c > 1) {
      final over = c - 1;
      return 1 + over / (1 + over * 2) * .5;
    }
    return math.max(-.5, c);
  }

  /// The finger's pose into [p]; returns its speed.
  static double controlPose(double dx, double dy, WarpPose p) {
    final c = control(dy);
    p.reset();
    p.lnZ = math.log(1 + .25 * math.max(c, 0));
    p.x = dx * .15;
    p.pitch = 1.13 - .22 * c;
    p.roll = (dx / 300).clamp(-1.0, 1.0) * .35;
    return c >= 0 ? restSpeed + boost * c : restSpeed + .8 * c;
  }

  static (double, double) spin(double clock, double start) {
    final u = clock - start;
    if (u <= 0 || u >= 1) return (0, 0);
    return (2 * math.pi * easeInOut(u), 14 * math.sin(math.pi * u));
  }

  static final _control = WarpPose();

  /// One frame from the clock (seconds since the view appeared) and the touch state, into [f].
  static void frame(double clock, WarpTouch touch, bool autoPlay, WarpFrame f) {
    f.phase = wrap(clock);
    f.hover = 1;
    final engage = touch.engage(clock);
    final (dx, dy) = touch.drag(clock);
    final controlSpeed = controlPose(dx, dy, _control);
    final held = touch.held(clock);

    double story;
    if (held) {
      story = touch.heldStory;
    } else {
      final r = touch.release;
      if (r != null && !touch.resumeApplied) {
        // Resume: the loop restarts from rest, and its travel continues from where the finger left it.
        touch.base = r + warpIdle;
        touch.resumeApplied = true;
        touch.travelOffset =
            touch.lastTravel +
            touch.lastSpeedStep(clock) -
            travel(wrap(clock - touch.base));
      }
      story = autoPlay ? wrap(clock - touch.base) : 0;
    }

    final p = f.pose;
    pose(story, p);
    var sp = speed(story);
    if (engage > 0) {
      p.mixWith(_control, engage);
      sp = sp + (controlSpeed - sp) * engage;
    }
    final (spinA, hop) = spin(clock, touch.spinStart);
    p.spin += spinA;
    p.hop += hop;

    double travelNow;
    if (held) {
      final dt = touch.lastClock < 0
          ? 0.0
          : math.min(.1, math.max(0.0, clock - touch.lastClock));
      travelNow = touch.lastTravel + sp * dt;
    } else {
      travelNow = travel(story) + touch.travelOffset;
    }
    touch
      ..lastTravel = travelNow
      ..lastClock = clock
      ..lastStory = story
      ..lastSpeed = sp;

    f
      ..travel = travelNow
      ..speed = sp
      ..glint = glint(story) * (1 - engage)
      ..vanishShift = -dx * .12 * engage;
  }
}
