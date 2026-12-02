import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

typedef _M = GlassPayMorphMotion;

class _Spring {
  const _Spring(this.k, this.c);
  factory _Spring.response(double response, double ratio) {
    final k = math.pow(2 * math.pi / response, 2).toDouble();
    return _Spring(k, 2 * ratio * math.sqrt(k));
  }
  final double k, c;
}

/// The touch driver (GlassPayMorphDriver.swift): the loop clock, the takeover by a finger, the
/// scrub of the morph, the yaw of a sideways drag, lights dragged by a finger, the press, and the
/// return to the loop 2 s after the last touch. Springs keep the source's four-step semi-implicit
/// Euler. Events: 1 medium impact (docked), 2 success (paid), 3 selection (half-way while
/// scrubbing), 0 light impact (card pressed).
class GlassPayMorphDriver {
  static const _scrubTravel = 150.0, _rubber = .12, _rubberFall = .55;
  static const _commitSpeed = 600.0, _axisLock = 10.0, _yawPerPt = 1 / 2.2;
  static const _yawMax = 28.0, _parallax = -.12, _idle = 2.0, _driftIn = .8;
  static const _driftOut = .35, _pressIn = .97, _bandScale = .45;

  static const _morph = _Spring(170, 20);
  static final _yawS = _Spring.response(.5, .55);
  static final _pressS = _Spring.response(.22, .85);
  static final _lightS = _Spring.response(.55, .5);

  int mode = 0;
  double t = 0, gain = 1, tau = 0, tauV = 0;
  int play = 0, holdAfter = 0, held = 0;
  double tauTarget = 0, playEnd = 0, nu = 1;
  double yaw = 0, yawV = 0, press = 1, pressV = 0, pressTarget = 1;
  double band = 0, bandV = 0, last = 0;
  final aOff = Float64List(4), rOff = Float64List(4);

  // gesture
  double _p0 = 0, _p = 0, _tx0 = 0, _ty0 = 0;
  bool _onCard = false;
  bool fingerDown = false;

  final scene = GlassPayMorphScene();
  final _mods = GlassPayMorphMods();
  final _probe = GlassPayMorphScene();
  final _inverse = Float64List(9);

  /// Called with each haptic event.
  void Function(int event)? onEvent;

  double get time => mode == 0 ? t : tau;

  GlassPayMorphMods get mods {
    _mods
      ..nu = mode == 0 ? 1 : nu
      ..driftGain = gain
      ..yaw = yaw
      ..press = press * (1 - _bandScale * band)
      ..parallax = _parallax * (yaw / _yawPerPt);
    for (var i = 0; i < 4; i++) {
      _mods.aOff[i] = aOff[i];
      _mods.rOff[i] = rOff[i];
    }
    return _mods;
  }

  void reset() {
    mode = 0;
    t = 0;
    gain = 1;
    tau = tauV = 0;
    play = holdAfter = held = 0;
    tauTarget = playEnd = 0;
    nu = 1;
    yaw = yawV = 0;
    press = 1;
    pressV = 0;
    pressTarget = 1;
    band = bandV = 0;
    aOff.fillRange(0, 4, 0);
    rOff.fillRange(0, 4, 0);
    fingerDown = false;
    _p0 = _p = _tx0 = _ty0 = 0;
    _onCard = false;
  }

  /// Whether a frame still changes something.
  bool get busy => mode == 1 || gain < 1;

  /// One frame of [dt] seconds at clock [now]; [auto] plays the loop.
  GlassPayMorphScene frame(double now, double dt, bool auto) {
    final wasTouch = mode == 1;
    if (mode == 0 && auto) t = _M.wrap(t + dt);
    final event = _step(math.min(.05, dt), now);
    if (wasTouch && mode == 0) t = 0;
    if (event >= 0) onEvent?.call(event);
    return _M.sceneAt(time, scene, mods);
  }

  void begin(double x, double y, double now) {
    _takeOver(now);
    final onCard = _hitCard(x, y);
    final lit = onCard ? 0 : _hitLight(x, y);
    final p = _M.progressOf(tau);
    _p0 = _p = p;
    _onCard = onCard;
    _tx0 = _ty0 = 0;
    held = lit != 0 ? lit : 5;
    fingerDown = true;
    if (onCard) {
      pressTarget = _pressIn;
      onEvent?.call(0);
    }
  }

  /// Translation and velocity in design points.
  void move(double tx, double ty, double vx, double vy, double now) {
    if (!fingerDown) return;
    last = now;
    if (held == 3 || held == 4) {
      final o = held == 3 ? aOff : rOff;
      o
        ..[0] = tx
        ..[1] = ty
        ..[2] = vx
        ..[3] = vy;
      return;
    }
    if (held == 5 && math.sqrt(tx * tx + ty * ty) > _axisLock) {
      final midExpand = tau > _M.expand0 && tau < _M.expand1;
      if (ty.abs() >= tx.abs() && !midExpand) {
        held = 1;
        _p0 = _p = _M.progressOf(tau);
        _ty0 = ty;
        pressTarget = 1;
      } else if (_onCard && _isRest(tau) && tx.abs() > ty.abs()) {
        held = 2;
        _tx0 = tx;
        pressTarget = 1;
      } else {
        held = 6;
        pressTarget = 1;
      }
      return;
    }
    if (held == 1) {
      _p = _scrubTo(_p0, ty - _ty0);
    } else if (held == 2) {
      final over = ((tx - _tx0) * _yawPerPt) / _yawMax;
      final sign = over < 0 ? -1.0 : 1.0;
      final a = over.abs();
      final y = a <= 1 ? a : 1 + (a - 1) / (1 + (a - 1) * 3);
      yaw = sign * y * _yawMax;
      yawV = 0;
    }
  }

  void end(double vx, double vy, double now) {
    if (!fingerDown) return;
    fingerDown = false;
    last = now;
    pressTarget = 1;
    final h = held;
    held = 0;
    if (h == 5) {
      if (_onCard) _toggleTimeline();
    } else if (h == 1) {
      _scrubEnd(_p, vy);
    } else if (h == 2) {
      yawV = vx * _yawPerPt;
    }
  }

  /// The accessibility action: the same path as a tap on the card.
  void toggle(double now) {
    _takeOver(now);
    _toggleTimeline();
  }

  void _takeOver(double now) {
    if (mode == 0) {
      mode = 1;
      tau = t;
      tauV = 0;
      play = 0;
      tauTarget = t;
      holdAfter = 0;
      final w = _M.wrap(t);
      if (w > _M.collapse0 && w < _M.paidHold) {
        play = 1;
        playEnd = _M.paidHold;
      } else if (w > _M.expand0 && w < _M.expand1) {
        play = 1;
        playEnd = _M.expand1;
      }
    }
    last = now;
  }

  void _toggleTimeline() {
    final w = _M.wrap(tau);
    if (_isRest(w)) {
      tau = _M.collapse0;
      play = 1;
      playEnd = _M.paidHold;
    } else if (w >= _M.collapse1 && w < _M.expand0) {
      tau = _M.expand0;
      play = 1;
      playEnd = _M.expand1;
    } else if (w > _M.collapse0 && w < _M.collapse1) {
      play = 0;
      tauTarget = _M.collapse0;
      tauV = 0;
    }
  }

  bool _isRest(double v) {
    final w = _M.wrap(v);
    return w <= _M.collapse0 + 1e-4 || w >= _M.expand1 - 1e-4;
  }

  double _rubberBand(double over, double limit, double fall) =>
      over <= 0 ? 0 : (limit * over) / (over + limit / fall);

  double _scrubTo(double p0, double dy) {
    var p = p0 - dy / _scrubTravel;
    if (p < 0) {
      p = -_rubberBand(-p, _rubber, _rubberFall);
    } else if (p > 1) {
      p = 1 + _rubberBand(p - 1, _rubber, _rubberFall);
    }
    play = 0;
    tau = _M.collapse0 + (_M.collapse1 - _M.collapse0) * p.clamp(0.0, 1.0);
    tauTarget = tau;
    band = p < 0 ? p : (p > 1 ? p - 1 : 0);
    bandV = 0;
    return p;
  }

  void _scrubEnd(double p, double vy) {
    final vp = -vy / _scrubTravel;
    final toPill = vy.abs() > _commitSpeed ? vp > 0 : p > .5;
    play = 0;
    tauTarget = toPill ? _M.collapse1 : _M.collapse0;
    tauV = vp * (_M.collapse1 - _M.collapse0);
    holdAfter = toPill ? 1 : 0;
  }

  static double _sx = 0, _sv = 0;
  static void _springStep(
    double x,
    double v,
    double target,
    _Spring s,
    double dt,
  ) {
    var xx = x, vv = v;
    final h = dt / 4;
    for (var i = 0; i < 4; i++) {
      vv += (-s.k * (xx - target) - s.c * vv) * h;
      xx += vv * h;
    }
    _sx = xx;
    _sv = vv;
  }

  int _step(double dt, double now) {
    if (mode == 0) {
      gain = math.min(1, gain + dt / _driftIn);
      nu = 1;
      return -1;
    }
    final prev = tau, h = held;
    if (h != 1) {
      if (play == 1) {
        final k = ((tau - .42) / .2).clamp(0.0, 1.0);
        tau = math.min(
          playEnd,
          tau + dt * (1 + 1.2 * (1 - k * k * (3 - 2 * k))),
        );
        if (tau >= playEnd) {
          play = 0;
          tauTarget = playEnd;
          tauV = 0;
        }
      } else {
        const length = _M.collapse1 - _M.collapse0;
        _springStep(
          tau / length,
          tauV / length,
          tauTarget / length,
          _morph,
          dt,
        );
        tau = _sx * length;
        tauV = _sv * length;
        if (holdAfter == 1 &&
            (tau - _M.collapse1).abs() < .004 &&
            tauV.abs() < .05) {
          holdAfter = 0;
          tau = _M.collapse1;
          play = 1;
          playEnd = _M.paidHold;
        }
      }
    }
    final speed = dt > 0 ? (tau - prev) / dt : 0.0;
    nu += (speed.clamp(-2.5, 2.5) - nu) * math.min(1, dt * 30);
    if (nu.abs() < .02) nu = 0;

    if (h != 2) {
      _springStep(yaw, yawV, 0, _yawS, dt);
      yaw = _sx;
      yawV = _sv;
    }
    if (h != 1) {
      _springStep(band, bandV, 0, _pressS, dt);
      band = _sx;
      bandV = _sv;
    }
    _springStep(press, pressV, pressTarget, _pressS, dt);
    press = _sx;
    pressV = _sv;
    if (h != 3) {
      for (var i = 0; i < 2; i++) {
        _springStep(aOff[i], aOff[i + 2], 0, _lightS, dt);
        aOff[i] = _sx;
        aOff[i + 2] = _sv;
      }
    }
    if (h != 4) {
      for (var i = 0; i < 2; i++) {
        _springStep(rOff[i], rOff[i + 2], 0, _lightS, dt);
        rOff[i] = _sx;
        rOff[i + 2] = _sv;
      }
    }
    gain = math.max(0, gain - dt / _driftOut);

    if (h == 0 && now - last > _idle) {
      final w = _M.wrap(tau);
      if (play == 0 &&
          w > _M.collapse0 + 1e-4 &&
          w < _M.collapse1 &&
          holdAfter == 0) {
        tauTarget = _M.collapse0;
      } else if (play == 0 && w >= _M.collapse1 && w < _M.expand0) {
        tau = _M.expand0;
        play = 1;
        playEnd = _M.expand1;
      }
      final offsets = math.sqrt(
        aOff[0] * aOff[0] +
            aOff[1] * aOff[1] +
            rOff[0] * rOff[0] +
            rOff[1] * rOff[1],
      );
      final settled =
          _isRest(tau) &&
          play == 0 &&
          tauV.abs() < .02 &&
          yaw.abs() < .05 &&
          (press - 1).abs() < .002 &&
          band.abs() < .002 &&
          offsets < .2;
      if (settled) {
        mode = 0;
        t = 0;
        gain = 0;
        yaw = 0;
        aOff.fillRange(0, 4, 0);
        rOff.fillRange(0, 4, 0);
        press = 1;
        nu = 1;
      }
    }
    final a = _M.wrap(prev), b = _M.wrap(tau);
    if (a < _M.collapse1 && b >= _M.collapse1 && b < _M.expand0) return 1;
    if (a < _M.pulse && b >= _M.pulse && b < _M.expand0) return 2;
    if (h == 1 && (_M.progressOf(a) - .5) * (_M.progressOf(b) - .5) < 0) {
      return 3;
    }
    return -1;
  }

  bool _hitCard(double x, double y) {
    final s = _M.sceneAt(time, _probe, mods);
    final m = _inverse;
    _M.cardInverse(s, m);
    final z = m[6] * x + m[7] * y + m[8];
    final lx = (m[0] * x + m[1] * y + m[2]) / z;
    final ly = (m[3] * x + m[4] * y + m[5]) / z;
    return lx.abs() < s.w / 2 + 10 && ly.abs() < s.h / 2 + 10;
  }

  int _hitLight(double x, double y) {
    final s = _M.sceneAt(time, _probe, mods);
    double dist(double ax, double ay) =>
        math.sqrt((x - ax) * (x - ax) + (y - ay) * (y - ay));
    if (dist(s.a[0], s.a[1]) < s.a[2]) return 3;
    if (dist(s.rd[0], s.rd[1]) < s.rd[2]) return 4;
    return 0;
  }
}
