import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// The layout of the Swift `FilmNegativeCardLayout`: a header, the strip resting on the desk, the
/// light table under it and a footer row. 35 mm film: frame height = strip height x 24 / 35.
class FncLayout {
  FncLayout(this.w, this.h, this.top, double bottom) {
    final a = top + 12 + headerH;
    footerY = h - bottom - 16 - footerH;
    final b = footerY - 16;
    stripW = w - side * 2;
    stripH = math.max(
      40.0,
      math.min(
        stripMaxH,
        math.min(stripW * .7, (b - a - tablePad * 2 - 22) / 2),
      ),
    );
    final tableH = stripH + tablePad * 2, tableY = b - tableH;
    restY = a + math.max(0.0, (tableY - 14 - a - stripH) * .5);
    final fh = stripH * 24 / 35, fw = fh * 1.5, mm = fw / 36;
    gap = 2 * mm;
    final fx = (stripW - fw) / 2, fy = (stripH - fh) / 2;
    pitch = 4.75 * mm;
    holeH = 2 * mm;
    holeW = 2.8 * mm;
    phase = fx + pitch * .5;
    holeTop = fy * .36 + holeH * .5 + 2;
    holeBottom = stripH - (fy * .36 + holeH * .5 + 2);
    onY = tableY + tablePad;
    table = Rect.fromLTWH(10, tableY, w - 20, tableH);
    panel = Rect.fromLTWH(20, tableY + 10, w - 40, tableH - 20);
    frame = Rect.fromLTWH(fx, fy, fw, fh);
  }

  static const headerH = 112.0,
      footerH = 56.0,
      side = 16.0,
      tablePad = 18.0,
      stripMaxH = 250.0;
  static const stripX = side;

  final double w, h, top;
  late final double stripW,
      stripH,
      restY,
      onY,
      gap,
      pitch,
      holeW,
      holeH,
      phase,
      holeTop,
      holeBottom,
      footerY;
  late final Rect table, panel, frame;

  /// Where the strip rests: partly over the top of the light table.
  double get homeY => restY + FncMotion.restOn * (onY - restY);

  @override
  bool operator ==(Object other) =>
      other is FncLayout &&
      other.w == w &&
      other.h == h &&
      other.top == top &&
      other.footerY == footerY;

  @override
  int get hashCode => Object.hash(w, h, top, footerY);
}

/// The pose of one moment: `on` 0 desk .. 1 light, `lift` 0 flat .. 1 held, the loupe's opacity and drift.
class FncPose {
  double on = FncMotion.restOn, lift = 0, loupe = 0, loupeDx = 0, loupeDy = 0;
}

/// The Swift `FilmNegativeCardMotion`: the 8 s film as a pure function of t.
///   0 - 1.3 rest half over the light; 1.3 - 3 slide on (a dip back, an overshoot); 3 - 5 the loupe
///   comes in, wanders and goes; 5 - 6.8 slide back; 6.8 - 8 rest.
abstract final class FncMotion {
  static const loop = 8.0,
      restOn = .45,
      back = .75,
      wanderX = 26.0,
      wanderY = 9.0;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double u) => 1 - math.pow(1 - u, 3).toDouble();
  static double easeInOutCubic(double u) {
    if (u < .5) return 4 * u * u * u;
    final v = -2 * u + 2;
    return 1 - v * v * v / 2;
  }

  static double easeInOutBack(double u, double c1) {
    final c2 = c1 * 1.525;
    if (u < .5) return (2 * u) * (2 * u) * ((c2 + 1) * 2 * u - c2) / 2;
    final v = 2 * u - 2;
    return (v * v * ((c2 + 1) * (u * 2 - 2) + c2) + 2) / 2;
  }

  static double smoothstep(double a, double b, double x) {
    final u = clamp01((x - a) / (b - a));
    return u * u * (3 - 2 * u);
  }

  static void pose(double t, FncPose out) {
    final u1 = seg(t, 1.3, 3.0), u2 = seg(t, 5.0, 6.8);
    out
      ..on =
          restOn +
          (1 - restOn) * (easeInOutBack(u1, back) - easeInOutBack(u2, back))
      ..lift = math.sin(math.pi * u1) + math.sin(math.pi * u2)
      ..loupe =
          easeOutCubic(seg(t, 3.05, 3.45)) *
          (1 - easeInOutCubic(seg(t, 4.6, 4.95)));
    final w = seg(t, 3.0, 5.0);
    out
      ..loupeDx = wanderX * math.sin(2 * math.pi * w)
      ..loupeDy = wanderY * math.sin(4 * math.pi * w);
  }

  /// Pulled past a limit, the strip follows less and less.
  static double rubber(double x, double lo, double hi) {
    if (x < lo) {
      final o = lo - x;
      return lo - o / (1 + o / 60);
    }
    if (x > hi) {
      final o = x - hi;
      return hi + o / (1 + o / 60);
    }
    return x;
  }

  static const returnEase = Cubic(.65, 0, .35, 1);
  static const loupeEase = Cubic(.23, 1, .32, 1);
  static double easeInOutQuad(double u) =>
      u < .5 ? 2 * u * u : 1 - (-2 * u + 2) * (-2 * u + 2) / 2;
}

/// One number the finger drives: held, a spring (response/damping, carrying velocity) or a tween,
/// evaluated in closed form from the clock time (the Swift `FilmNegativeCardChannel`).
class FncChannel {
  int _kind = 0; // 0 hold, 1 spring, 2 tween
  double _from = 0,
      _target = 0,
      _v0 = 0,
      _start = -1e9,
      _response = 1,
      _damping = 1,
      _duration = 1,
      _delay = 0;
  int _curve = 0; // 0 returnEase, 1 loupeEase, 2 quad

  double value(double t) {
    final s = math.max(0.0, t - _start);
    switch (_kind) {
      case 0:
        return _target;
      case 1:
        final w = 2 * math.pi / _response, a = _from - _target;
        if (_damping < 1) {
          final wd = w * math.sqrt(1 - _damping * _damping),
              b = (_v0 + _damping * w * a) / wd;
          return _target +
              math.exp(-_damping * w * s) *
                  (a * math.cos(wd * s) + b * math.sin(wd * s));
        }
        return _target + math.exp(-w * s) * (a + (_v0 + w * a) * s);
      default:
        final u = FncMotion.clamp01((s - _delay) / _duration);
        final e = _curve == 0
            ? FncMotion.returnEase.transform(u)
            : (_curve == 1
                  ? FncMotion.loupeEase.transform(u)
                  : FncMotion.easeInOutQuad(u));
        return _from + (_target - _from) * e;
    }
  }

  double velocity(double t) => (value(t + .004) - value(t)) / .004;

  bool finished(double t) => switch (_kind) {
    0 => true,
    1 => t - _start > _response * 2.5,
    _ => t - _start >= _duration + _delay,
  };

  void set(double v) {
    _kind = 0;
    _from = v;
    _target = v;
  }

  void spring(
    double to,
    double response,
    double damping,
    double t, {
    double? velocity,
  }) {
    final v = velocity ?? this.velocity(t);
    _from = value(t);
    _target = to;
    _v0 = v;
    _start = t;
    _response = response;
    _damping = damping;
    _kind = 1;
  }

  void tween(
    double to,
    double duration,
    int curve,
    double t, {
    double delay = 0,
  }) {
    _from = value(t);
    _target = to;
    _start = t;
    _duration = duration;
    _delay = delay;
    _curve = curve;
    _kind = 2;
  }
}

/// The view of one frame: the strip's top y and sideways offset, lift, loupe and its drift.
class FncView {
  double y = 0, x = 0, lift = 0, loupe = 0, loupeDx = 0, loupeDy = 0;
}

/// The Swift `FilmNegativeCardDrive`: the film, or the finger and its springs, and the slow return.
class FncDrive {
  static const holdAfterTouch = 2.0, returnDuration = .9;

  int mode = 0; // 0 auto, 1 manual, 2 returning
  bool touching = false;
  double _autoStart = 0,
      _lastTouch = -1e9,
      _returnUntil = 0,
      _grabY = 0,
      _grabX = 0;
  int _halfSide = 0;
  final _y = FncChannel(),
      _x = FncChannel(),
      _lift = FncChannel(),
      _loupe = FncChannel();
  final _pose = FncPose();

  void begin(double t) {
    _autoStart = t;
    mode = 0;
  }

  /// Nothing moves outside the film: no finger, no spring, no return.
  bool get settled => mode == 0 && !touching;

  void _fromPose(FncLayout l, FncView v) {
    v
      ..y = l.restY + _pose.on * (l.onY - l.restY)
      ..x = 0
      ..lift = _pose.lift
      ..loupe = _pose.loupe
      ..loupeDx = _pose.loupeDx
      ..loupeDy = _pose.loupeDy;
  }

  /// [auto]: the film runs (autoPlay without Reduce Motion). Writes into [v].
  void view(double t, FncLayout l, bool auto, bool reduced, FncView v) {
    if (reduced) {
      FncMotion.pose(3.02, _pose);
      _fromPose(l, v);
      return;
    }
    if (mode == 1 && !touching && t - _lastTouch > holdAfterTouch) {
      final start = _lastTouch + holdAfterTouch;
      _x.tween(0, returnDuration, 0, start);
      _y.tween(l.homeY, returnDuration, 0, start);
      _loupe.tween(0, .25, 2, start);
      mode = 2;
      _returnUntil = start + returnDuration;
    }
    if (mode == 2 && t >= _returnUntil) {
      mode = 0;
      _autoStart = _returnUntil;
    }
    if (mode == 0) {
      FncMotion.pose(
        auto ? math.max(0.0, t - _autoStart) % FncMotion.loop : 0,
        _pose,
      );
      _fromPose(l, v);
      return;
    }
    v
      ..y = _y.value(t)
      ..x = _x.value(t)
      ..lift = _lift.value(t)
      ..loupe = _loupe.value(t)
      ..loupeDx = 0
      ..loupeDy = 0;
  }

  /// A finger lands at [py]; true when it is on the strip.
  bool grab(double t, double py, FncLayout l, bool auto, FncView scratch) {
    view(t, l, auto, false, scratch);
    if (py <= scratch.y - 16 || py >= scratch.y + l.stripH + 16) return false;
    touching = true;
    _lastTouch = t;
    if (mode != 1) {
      _y.set(scratch.y);
      _x.set(scratch.x);
      _loupe.set(scratch.loupe);
      _lift.set(scratch.lift);
      mode = 1;
    }
    _y.set(_y.value(t));
    _x.set(_x.value(t));
    _grabY = _y.value(t);
    _grabX = _x.value(t);
    _halfSide = _side(_grabY, l);
    _lift.spring(1, .35, .8, t);
    _loupe.tween(0, .16, 2, t);
    return true;
  }

  int _side(double yy, FncLayout l) {
    final on = FncMotion.clamp01(
      (yy - l.restY) / math.max(1.0, l.onY - l.restY),
    );
    return on > (1 + FncMotion.restOn) / 2 ? 1 : 0;
  }

  /// The finger moves by (dx, dy) since it landed; true when the strip crosses halfway.
  bool move(double t, double dx, double dy, FncLayout l) {
    if (!touching) return false;
    _lastTouch = t;
    final ny = FncMotion.rubber(_grabY + dy, l.restY - 4, l.onY + 4);
    _y.set(ny);
    _x.set(FncMotion.rubber(_grabX + dx, 0, 0));
    final s = _side(ny, l), crossed = s != _halfSide;
    _halfSide = s;
    return crossed;
  }

  /// The finger lifts with velocity (vx, vy); true when the strip is sent to the light.
  bool release(double t, double vx, double vy, FncLayout l) {
    touching = false;
    _lastTouch = t;
    final cur = _y.value(t);
    final toLight = cur + vy * .12 > (l.homeY + l.onY) / 2;
    _y.spring(toLight ? l.onY : l.homeY, .45, .78, t, velocity: vy);
    _x.spring(0, .4, .8, t, velocity: vx);
    _lift.spring(0, .45, .85, t, velocity: 0);
    if (toLight) _loupe.tween(1, .32, 1, t, delay: .28);
    return toLight;
  }
}
