import 'dart:math' as math;

/*
 Paper Cut Diorama Splash — the timeline (loop = 9 s), a pure function of the scene time t
 (Swift `PaperCutDioramaSplashMotion`). The rest pose is the finished diorama with the logo lit,
 so t = 0 and t = loop are the same frame.

   0.0 – 0.4   rest, the lamp breathing ±6 % (three whole sines a loop).
   0.4 – 1.8   the scene sways once (parallax by depth).
   1.8 – 3.0   the camera flies through the logo's door (every layer scales about the door, the
               front frame ×40, the sky ×17); the home screen fades in (2.55 – 3.0).
   3.0 – 5.0   home.
   5.0 – 5.6   home recedes while the diorama rises back from below (5.0 – 6.2, ease-out-back).
   6.4 – 7.1   the lamp comes back on.
   7.1 – 9.0   rest.
 */
abstract final class PaperCutMotion {
  static const loop = 9.0;
  static const layers = 6;

  /// Depth of each layer for parallax and zoom: sky … frame.
  static const depth = [0.42, 0.5, 0.58, 0.68, 0.8, 1.0];

  static const swayA = 0.4, swayB = 1.8;
  static const zoomA = 1.8, zoomB = 3.0;
  static const zoomMax = 40.0;
  static const homeInA = 2.55, homeInB = 3.0;
  static const homeOutA = 5.0, homeOutB = 5.6;
  static const riseAt = 5.0, riseLen = 1.2, riseLag = 40.0;
  static const lightOnA = 6.4, lightOnB = 7.1;

  /// Where a finger takes the scene: the rest pose (t = 0, the same frame as t = loop).
  static const restScene = 0.0;

  /// After this, a finger plays the rebuild forward to the loop's end rather than back through home.
  static const rebuildAt = riseAt;

  /// The finger's full tilt, in points of slide per unit of depth offset.
  static const tilt = 18.0;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double u) {
    final v = 1 - u;
    return 1 - v * v * v;
  }

  static double easeInOutCubic(double u) {
    if (u < .5) return 4 * u * u * u;
    final v = -2 * u + 2;
    return 1 - v * v * v / 2;
  }

  static double easeOutBack(double u, double c1) {
    final c3 = c1 + 1, v = u - 1;
    return 1 + c3 * v * v * v + c1 * v * v;
  }

  /// Reanimated's default withTiming curve.
  static double easeInOutQuad(double u) =>
      u < .5 ? 2 * u * u : 1 - (-2 * u + 2) * (-2 * u + 2) / 2;

  static double _coord(double s, double p1, double p2) =>
      ((((1 - 3 * p2 + 3 * p1) * s) + (3 * p2 - 6 * p1)) * s + 3 * p1) * s;

  /// CSS cubic bézier (0.65, 0, 0.35, 1), solved by bisection as Swift does.
  static double backEase(double x) {
    const x1 = .65, y1 = 0.0, x2 = .35, y2 = 1.0;
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    var lo = 0.0, hi = 1.0, s = x;
    for (var i = 0; i < 40; i++) {
      final v = _coord(s, x1, x2);
      if ((v - x).abs() < 1e-6) break;
      if (v < x) {
        lo = s;
      } else {
        hi = s;
      }
      s = (lo + hi) / 2;
    }
    return _coord(s, y1, y2);
  }

  /// A finger's rubber band: follows 1:1 near zero, never past ±1.6.
  static double rubber(double v) => v / (1 + v.abs() / 1.6);

  /// Fills [out] with the pose at scene time [t]; [riseDist] is how far below the layers start.
  static void pose(double t, double riseDist, PaperCutPose out) {
    final rebuilding = t >= riseAt;
    final zu = rebuilding ? 0.0 : easeInOutCubic(seg(t, zoomA, zoomB));
    final s = math.exp(math.log(zoomMax) * zu);
    final sw = math.sin(2 * math.pi * seg(t, swayA, swayB));
    final u = seg(t, riseAt, riseAt + riseLen);
    for (var i = 0; i < layers; i++) {
      final d = depth[i];
      out.rise[i] = rebuilding
          ? (1 - easeOutBack(u, .9)) * riseDist +
                (1 - d) * riseLag * math.sin(math.pi * u)
          : 0;
      out.swayX[i] = 16 * sw * (d - .66) * 2.2;
      out.swayY[i] = -3 * sw * sw * (d - .4);
      out.scale[i] = 1 + (s - 1) * d;
    }
    final breath = 1 + .06 * math.sin(2 * math.pi * 3 * t / loop);
    final on = rebuilding ? easeOutCubic(seg(t, lightOnA, lightOnB)) : 1.0;
    out.light = on * breath * (rebuilding ? 1 : 1 + 1.5 * seg(t, 2.0, 2.8));
    final hIn = easeOutCubic(seg(t, homeInA, homeInB));
    final hOut = easeInOutCubic(seg(t, homeOutA, homeOutB));
    out.visible = t < 3.05 || rebuilding ? 1 : 0;
    out.home = hIn * (1 - hOut);
    out.homeScale = rebuilding ? 1 - .04 * hOut : 1.04 - .04 * hIn;
  }
}

/// One frame of the scene: per-layer offsets and scales, the lamp and the home screen.
class PaperCutPose {
  final rise = List<double>.filled(PaperCutMotion.layers, 0);
  final swayX = List<double>.filled(PaperCutMotion.layers, 0);
  final swayY = List<double>.filled(PaperCutMotion.layers, 0);
  final scale = List<double>.filled(PaperCutMotion.layers, 1);
  double light = 1, visible = 1, home = 0, homeScale = 1.04;
  double tiltX = 0, tiltY = 0;
}

enum _TiltKind { hold, spring, tween }

/// One tilt axis: held by the finger, a spring back to level (0.6 s, damping ratio 0.55, carrying
/// the finger's speed), or a 0.4 s ease back to level (Swift `PaperCutDioramaSplashTilt`).
class PaperCutTilt {
  _TiltKind _kind = _TiltKind.hold;
  double _from = 0, _v0 = 0, _start = -1e9;

  double value(double now) {
    final t = math.max(0.0, now - _start);
    switch (_kind) {
      case _TiltKind.hold:
        return _from;
      case _TiltKind.spring:
        const w = 2 * math.pi / .6, z = .55;
        final wd = w * math.sqrt(1 - z * z);
        final b = (_v0 + z * w * _from) / wd;
        return math.exp(-z * w * t) *
            (_from * math.cos(wd * t) + b * math.sin(wd * t));
      case _TiltKind.tween:
        return _from *
            (1 - PaperCutMotion.easeInOutQuad(PaperCutMotion.clamp01(t / .4)));
    }
  }

  /// Whether the axis is level and still from [now] on.
  bool settled(double now) {
    switch (_kind) {
      case _TiltKind.hold:
        return _from == 0;
      case _TiltKind.spring:
        return now - _start > 3;
      case _TiltKind.tween:
        return now - _start >= .4;
    }
  }

  void set(double v) {
    _kind = _TiltKind.hold;
    _from = v;
  }

  void spring(double velocity, double now) {
    _from = value(now);
    _v0 = velocity;
    _start = now;
    _kind = _TiltKind.spring;
  }

  void tween(double now) {
    _from = value(now);
    _start = now;
    _kind = _TiltKind.tween;
  }
}

enum _Mode { auto, manual, returning }

/// The scene outside the autoplay timeline: the finger's tilt and where the story is
/// (Swift `PaperCutDioramaSplashDrive`). Times are the block's clock in seconds.
class PaperCutDrive {
  bool touching = false;
  _Mode _mode = _Mode.auto;
  double _loopClock = 0, _lastTouch = -1e9, _until = 0;
  double _sceneFrom = 0, _sceneTo = 0, _sceneStart = -1e9;
  final _tiltX = PaperCutTilt(), _tiltY = PaperCutTilt();

  /// The loop's clock while it plays.
  double get loopClock => _loopClock;
  bool get auto => _mode == _Mode.auto;

  double _sceneTime(double now) {
    final u = PaperCutMotion.clamp01((now - _sceneStart) / .7);
    return _sceneFrom + (_sceneTo - _sceneFrom) * PaperCutMotion.backEase(u);
  }

  /// Advances the loop clock by [dt] (only while it plays) and fills [out] for [now].
  void frame(
    double now,
    double dt,
    bool looping,
    bool reduced,
    double riseDist,
    PaperCutPose out,
  ) {
    if (_mode == _Mode.manual && !touching && now - _lastTouch > 2) {
      // The scene is at rest; level the tilt and hand back to the loop at t = 0.
      final start = _lastTouch + 2;
      _tiltX.tween(start);
      _tiltY.tween(start);
      _until = start + .4;
      _mode = _Mode.returning;
    }
    if (_mode == _Mode.returning && now >= _until) {
      _mode = _Mode.auto;
      _loopClock = looping ? now - _until : 0;
      dt = 0;
    }
    if (_mode == _Mode.auto) {
      _loopClock = looping ? (_loopClock + dt) % PaperCutMotion.loop : 0;
      final t = reduced ? PaperCutMotion.restScene : _loopClock;
      PaperCutMotion.pose(t, riseDist, out);
      out.tiltX = 0;
      out.tiltY = 0;
    } else {
      PaperCutMotion.pose(_sceneTime(now), riseDist, out);
      out.tiltX = _tiltX.value(now);
      out.tiltY = _tiltY.value(now);
    }
  }

  /// Whether a frame is still needed outside the loop (a finger, a spring, the hand-back).
  bool busy(double now) => _mode != _Mode.auto;

  void touch(double now, bool reduced) {
    touching = true;
    _lastTouch = now;
    switch (_mode) {
      case _Mode.manual:
        return;
      case _Mode.auto:
        _sceneFrom = reduced ? PaperCutMotion.restScene : _loopClock;
      case _Mode.returning:
        _sceneFrom = _sceneTime(now);
    }
    // Play the scene to the lit diorama: back out through the door from home, or on through the
    // rebuild, whichever way the rest pose is nearer in the story.
    _sceneTo = _sceneFrom >= PaperCutMotion.rebuildAt
        ? PaperCutMotion.loop
        : PaperCutMotion.restScene;
    _sceneStart = now;
    _mode = _Mode.manual;
  }

  void move(double dx, double dy, double now) {
    _lastTouch = now;
    _tiltX.set(PaperCutMotion.rubber(dx / 130));
    _tiltY.set(PaperCutMotion.rubber(dy / 130));
  }

  void release(double now, double vx, double vy) {
    touching = false;
    _lastTouch = now;
    _tiltX.spring(vx / 130, now);
    _tiltY.spring(vy / 130, now);
  }
}
