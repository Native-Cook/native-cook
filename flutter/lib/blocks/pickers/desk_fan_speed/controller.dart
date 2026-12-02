import 'dart:math' as math;

import 'package:flutter/animation.dart';

import 'motion.dart';

typedef _M = DfsMotion;

/// One frame of the block: the stage's pose, the film's time, the level shown and whether the film plays.
class DfsFrame {
  final pose = DfsPose();
  double t = 0;
  int level = 0;
  bool filming = true;
}

/// A value of the head's angle: held, a damped spring (mass 1) or an eased run.
class _Value {
  _Value.held(this.target) : kind = 0;

  _Value.spring(double x, this.target, double velocity, double now) : kind = 1 {
    x0 = x - target;
    v0 = velocity;
    t0 = now;
  }

  _Value.run(this.from, this.target, this.t0, this.dur, this.curve) : kind = 2;

  final int kind;
  double target;
  double from = 0, x0 = 0, v0 = 0, t0 = 0, dur = 0;
  Curve curve = Curves.linear;

  static const double _z = 18 / 2;
  static final double _w = math.sqrt(150 - _z * _z);

  double at(double now) {
    switch (kind) {
      case 1:
        final s = math.max(0.0, now - t0), b = (v0 + _z * x0) / _w;
        return target +
            math.exp(-_z * s) * (x0 * math.cos(_w * s) + b * math.sin(_w * s));
      case 2:
        return _run(from, target, t0, dur, curve, now);
      default:
        return target;
    }
  }
}

double _run(
  double from,
  double to,
  double t0,
  double dur,
  Curve curve,
  double now,
) {
  if (dur <= 0 || now >= t0 + dur) return to;
  if (now <= t0) return from;
  return from + (to - from) * curve.transform((now - t0) / dur);
}

/// The motor: from speed `s0` and angle `turns0` at `t0`, the speed chases `target` exponentially with `tau`,
/// and the angle is that speed's exact integral.
class _Motor {
  _Motor(
    this.t0,
    this.s0,
    this.turns0,
    this.target,
    this.tau, {
    this.still = false,
  });

  final double t0, s0, turns0, target, tau;
  final bool still;

  double speed(double now) => still
      ? s0
      : target + (s0 - target) * math.exp(-math.max(0.0, now - t0) / tau);

  double turns(double now) {
    if (still) return turns0;
    final dt = math.max(0.0, now - t0);
    return turns0 +
        target * dt +
        (s0 - target) * tau * (1 - math.exp(-dt / tau));
  }
}

enum _Mode { auto, manual, home }

/// The block's one source of truth: the film's clock and whatever a finger set, every value a closed-form
/// function of the block's clock [now] (seconds, frame deltas capped by the widget).
///
/// The film (auto), a finger's values (manual: the motor chases the chosen level with inertia), and the way
/// home 2 s after the last touch (Off, the blades coast to a stop on a quarter turn, the head comes home, and
/// 1.3 s later the film restarts).
class DfsController {
  DfsController({required bool autoPlay, required this.reduced})
    : film = autoPlay && !reduced,
      _mode = (autoPlay && !reduced) ? _Mode.auto : _Mode.manual,
      _level = reduced ? _reducedLevel : 0 {
    _motor = _Motor(0, 0, 0, 0, _M.spinUpTau, still: reduced);
    _oneHot(_level, _keysFrom);
  }

  static const double _idle = 2;
  static const double _returnTime = 1.3;
  static const double _keyRate = 11.0 * 3;
  static const int _reducedLevel = 2;
  static const Curve _easeOut = Cubic(.23, 1, .32, 1);
  static const Curve _easeInOut = Cubic(.65, 0, .35, 1);

  final bool film;
  final bool reduced;

  _Mode _mode;
  bool ready = false;
  double? _start;
  double _filmT = 0;

  int _level;
  late _Motor _motor;

  /// When set (the way home), the blades and the speed follow these runs instead of the motor.
  bool _coasting = false;
  double _coastTurnsFrom = 0,
      _coastTurnsTo = 0,
      _coastSpeedFrom = 0,
      _coastAt = 0,
      _coastDur = 0;
  final List<double> _keysFrom = [0, 0, 0, 0];
  final List<double> _keysScratch = [0, 0, 0, 0];
  double _keysAt = 0;
  _Value _yaw = _Value.held(_M.yawRest);
  bool _dragging = false;
  double _dragFrom = 0;
  double? _lastTouch;
  double _returnAt = 0;

  bool get filming => _mode == _Mode.auto;

  /// Something still moves on its own (the film, the motor settling, a spring, the way home).
  bool get busy => !reduced || _mode != _Mode.manual;

  static void _oneHot(int v, List<double> out) {
    for (var i = 0; i < 4; i++) {
      out[i] = i == v ? 1 : 0;
    }
  }

  void _keysValue(double now, List<double> out) {
    if (reduced) {
      _oneHot(_level, out);
      return;
    }
    final k = math.exp(-_keyRate * math.max(0.0, now - _keysAt));
    for (var i = 0; i < 4; i++) {
      final to = i == _level ? 1.0 : 0.0;
      out[i] = to + (_keysFrom[i] - to) * k;
    }
  }

  double _turnsValue(double now) => _coasting
      ? _run(_coastTurnsFrom, _coastTurnsTo, _coastAt, _coastDur, _easeOut, now)
      : _motor.turns(now);

  double _speedValue(double now) => _coasting
      ? _run(_coastSpeedFrom, 0, _coastAt, _coastDur, _easeOut, now)
      : _motor.speed(now);

  /// Writes the frame at [now] into [f].
  void frame(double now, DfsFrame f) {
    final p = f.pose;
    if (_mode == _Mode.auto) {
      if (!ready) {
        _film(0, f);
        return;
      }
      _start ??= now;
      var el = now - _start!;
      if (el >= _M.loop) {
        final n = (el / _M.loop).floorToDouble();
        _start = _start! + n * _M.loop;
        el -= n * _M.loop;
      }
      el = math.max(0, el);
      _filmT = el;
      _film(el, f);
      return;
    }

    if (_mode == _Mode.home) {
      if (now - _returnAt >= _returnTime) {
        // Off, the blades on a quarter turn (the four blades look the same), the head home: the film starts over
        _coasting = false;
        _motor = _Motor(now, 0, 0, 0, _M.spinDownTau);
        _yaw = _Value.held(_M.yawRest);
        _start = now;
        _mode = _Mode.auto;
        frame(now, f);
        return;
      }
    } else if (_lastTouch == null || _dragging) {
      _lastTouch = now;
    } else if (film && now - _lastTouch! >= _idle) {
      // 2 s after the last touch: Off, the blades coast to a stop on a quarter turn, the head comes home
      _mode = _Mode.home;
      _returnAt = now;
      final tr = _turnsValue(now), sp = _speedValue(now);
      _level = 0;
      _oneHot(0, _keysFrom);
      _keysAt = now;
      final stop = ((tr + sp * .42) * 4).ceilToDouble() / 4;
      const dur = _returnTime - .06;
      _coasting = true;
      _coastTurnsFrom = tr;
      _coastTurnsTo = stop;
      _coastSpeedFrom = sp;
      _coastAt = now;
      _coastDur = dur;
      _yaw = _Value.run(_yaw.at(now), _M.yawRest, now, dur, _easeInOut);
    }
    p
      ..turns = _turnsValue(now)
      ..speed = _speedValue(now)
      ..yaw = _yaw.at(now);
    _keysValue(now, p.keys);
    f
      ..t = _filmT
      ..level = _level
      ..filming = false;
  }

  /// The film's frame at loop time [t] (also the preview).
  static void filmFrame(double t, DfsFrame f) {
    f.pose
      ..turns = _M.filmTurns(t)
      ..speed = _M.filmSpeed(t)
      ..yaw = _M.filmYaw(t);
    _M.filmKeys(t, f.pose.keys);
    f
      ..t = t
      ..level = _M.filmLevel(t)
      ..filming = true;
  }

  void _film(double t, DfsFrame f) => filmFrame(t, f);

  /// The motor chases the current level from where it is now.
  void _rebase(double now, double s, double turns) {
    final target = _M.speeds[_level];
    _motor = _Motor(
      now,
      s,
      turns,
      target,
      target > s ? _M.spinUpTau : _M.spinDownTau,
      still: reduced,
    );
  }

  final _scratch = DfsFrame();

  /// A touch takes over from wherever the film (or the return) is.
  void _pause(double now) {
    frame(now, _scratch);
    final p = _scratch.pose;
    if (_mode == _Mode.auto) {
      _level = _scratch.level;
      for (var i = 0; i < 4; i++) {
        _keysFrom[i] = p.keys[i];
      }
      _keysAt = now;
      _yaw = _Value.held(p.yaw);
      _coasting = false;
      _rebase(now, p.speed, p.turns);
      _start = null;
    } else if (_mode == _Mode.home) {
      // the way home stops where it is; the motor takes over from there
      _coasting = false;
      _yaw = _Value.held(p.yaw);
      _rebase(now, p.speed, p.turns);
    }
    _mode = _Mode.manual;
    _lastTouch = null;
  }

  /// A finger picked a level on the segmented control.
  void userLevel(int v, double now) {
    _pause(now);
    final s = _speedValue(now), tr = _turnsValue(now);
    _keysValue(now, _keysScratch);
    for (var i = 0; i < 4; i++) {
      _keysFrom[i] = _keysScratch[i];
    }
    _keysAt = now;
    _level = v;
    _rebase(now, s, tr);
  }

  void dragBegan(double now) {
    _pause(now);
    _dragging = true;
    final y = _yaw.at(now);
    _yaw = _Value.held(y);
    _dragFrom = y;
  }

  void dragMoved(double dx, double width) {
    if (!_dragging) return;
    _yaw = _Value.held(_M.aimFromDrag(_dragFrom, dx, width));
  }

  void dragEnded(double vx, double width, double now) {
    if (!_dragging) return;
    _dragging = false;
    final y = _yaw.at(now);
    final v = vx / width * _M.aimSpan;
    final to = math.max(-_M.aimMax, math.min(_M.aimMax, y + v * .12));
    _yaw = reduced ? _Value.held(to) : _Value.spring(y, to, v, now);
  }
}
