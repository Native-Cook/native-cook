import 'dart:math' as math;

import 'package:flutter/animation.dart' show Curve, Curves;

import '../../../shared/paint_kit.dart' show spring;

const _tau = 2 * math.pi;

/// Sizes and timings (Swift `Metrics`).
abstract final class MoonOrbitTimeScrubberMetrics {
  static const height = 640.0,
      margin = 16.0,
      maxWidth = 380.0,
      radius = 36.0,
      lastMinute = 1439.0;
  static const trackTop = 64.0, trackBottom = 508.0;
  static const pillW = 74.0,
      pillH = 30.0,
      pillInset = 20.0,
      pull = 8.0,
      grip = 120.0;
  static const snap = 5.0, notch = 30.0;
  static const modelX = -16.0,
      modelY = 268.0,
      ring = 96.0,
      solid = 24.0,
      moon = 13.0;
  static const dots = 30;
  static const seas = [
    [-.3, -.2, .36, .28],
    [.32, .22, .26, .22],
    [.02, -.56, .2, .13],
    [-.34, .46, .18, .14],
  ];
  static const dateY = 205.0, barY = 568.0, shareFrom = 82.2, shareTo = 88.2;

  /// When the pill sets off, to which minute (null: back to where it began) and how long it takes.
  static const script = [
    (.8, 1320.0, 2.2),
    (3.9, 1430.0, .7),
    (5.1, 240.0, 1.6),
    (7.2, null, 1.3),
  ];
  static const loop = 9.0, resumeAfter = 2.0, returnTime = .8;

  // Springs as (stiffness, damping coefficient), mass 1.
  static const follow = (600.0, 46.0),
      snapSpring = (300.0, 24.0),
      grabSpring = (320.0, 20.0);
}

typedef _K = MoonOrbitTimeScrubberMetrics;

/// How much of the sky is day at [hour]: dawn 04:36 → 06:36, dusk 17:54 → 19:24.
double moonOrbitDaylight(double hour) {
  double smooth(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  return smooth((hour - 4.6) / 2) * (1 - smooth((hour - 17.9) / 1.5));
}

/// The model's pose at an hour of the day; points in units of the ring's radius (the pyramid's in its own
/// size), y down. Written into fields so a frame allocates nothing.
class MoonOrbitTimeScrubberPose {
  double open = 0, turn = 0, _rise = 0;

  /// The last projected point.
  double x = 0, y = 0, depth = 0;

  void at(double hour) {
    open = .36 - .3 * math.cos(_tau * (hour - 7) / 24);
    // The moon's path is edge-on at 07:30 and 19:30, away from moonrise and moonset.
    turn = _tau * (hour - 1.5) / 24;
    _rise = math.sqrt(1 - open * open);
  }

  void _project(double px, double up, double pz) {
    final c = math.cos(turn), s = math.sin(turn);
    x = px * c + pz * s;
    depth = pz * c - px * s;
    y = depth * open - up * _rise;
  }

  /// A point of the moon's path, 0 where it rises … 1 where it sets: half an ellipse standing on the ring.
  void onPath(double along) =>
      _project(math.cos(math.pi * along), .78 * math.sin(math.pi * along), 0);

  void apex() => _project(0, 1.5, 0);

  void base(int corner) {
    final a = _tau * corner / 3;
    _project(math.cos(a), 0, math.sin(a));
  }

  /// How brightly side [side] is lit, 0…1, or −1 when it faces away.
  double shade(int side) {
    final a = _tau * (side + .5) / 3;
    final length = math.sqrt(1.5 * 1.5 + .25);
    _project(1.5 * math.cos(a) / length, 0, 1.5 * math.sin(a) / length);
    final up = .5 / length;
    if (open * up + _rise * depth <= 0) return -1;
    // Light comes from the upper left, a little in front.
    return (.5 + .5 * (-.5 * x + .62 * up + .6 * depth) / .997).clamp(0.0, 1.0);
  }
}

/// A number that jumps, eases or springs towards a target, on the clock in seconds (Swift `Track`).
class MoonOrbitTimeScrubberTrack {
  MoonOrbitTimeScrubberTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9;
  int _kind = 0; // 0 jump, 1 tween, 2 spring
  double _duration = 0, _k = 0, _ratio = 1;
  Curve _curve = Curves.linear;

  double get target => _to;

  double value(double now) {
    final t = now - _start;
    if (t <= 0) return _from;
    switch (_kind) {
      case 1:
        return t >= _duration
            ? _to
            : _from + (_to - _from) * _curve.transform(t / _duration);
      case 2:
        return t > 3
            ? _to
            : spring(
                _from,
                _to,
                t,
                velocity: _speed,
                stiffness: _k,
                damping: _ratio,
              );
      default:
        return _to;
    }
  }

  bool active(double now) {
    final t = now - _start;
    return switch (_kind) {
      1 => t < _duration,
      2 => t <= 3,
      _ => false,
    };
  }

  double _velocity(double now) {
    final t = now - _start;
    if (_kind != 2 || t <= 0 || t > 3) return 0;
    const h = 1e-4;
    return (value(now + h) - value(now - h)) / (2 * h);
  }

  void _retarget(double now, double target, int kind) {
    final v = value(now);
    _speed = _velocity(now);
    _from = v;
    _to = target;
    _start = now;
    _kind = kind;
  }

  /// Lands at once (a jump must not wait for the next frame: under Reduce Motion there may be none).
  void jump(double now, double target) {
    _from = _to = target;
    _speed = 0;
    _kind = 0;
  }

  void tween(
    double now,
    double target,
    double duration, [
    Curve curve = Curves.easeInOut,
  ]) {
    _retarget(now, target, 1);
    _duration = duration;
    _curve = curve;
  }

  void springTo(double now, double target, (double, double) s) {
    _retarget(now, target, 2);
    _k = s.$1;
    _ratio = s.$2 / (2 * math.sqrt(s.$1));
  }
}

/// The pill's time and grab, the finger and the self-playing script, on a clock in seconds.
class MoonOrbitTimeScrubberModel {
  MoonOrbitTimeScrubberModel(double initial)
    : home = initial.clamp(0.0, _K.lastMinute) {
    time = MoonOrbitTimeScrubberTrack(home);
    notch = home ~/ _K.notch;
  }

  final double home;
  late MoonOrbitTimeScrubberTrack time;
  final grab = MoonOrbitTimeScrubberTrack(0);
  late int notch;
  bool held = false, byHand = false;

  /// Called with the time the pill settles on.
  void Function(int minute)? onChange;

  // The script: 0 off, 1 waiting after a touch, 2 gliding home, 3 playing.
  int _phase = 0;
  double _at = 0;
  int _step = 0;
  bool _moving = false;

  bool get scripted => _phase != 0;

  /// Set by [notice] when the pill passed a half hour under a finger.
  bool tick = false;

  void notice(double now) {
    final n = time.value(now) ~/ _K.notch;
    tick = false;
    if (n == notch) return;
    notch = n;
    if (byHand) tick = true;
  }

  void hold(double now, bool down, {required bool reduced}) => reduced
      ? grab.jump(now, down ? 1 : 0)
      : grab.springTo(now, down ? 1 : 0, _K.grabSpring);

  void settle(double now, double t, {required bool reduced}) {
    final target = ((t / _K.snap).round() * _K.snap).clamp(0.0, _K.lastMinute);
    reduced
        ? time.jump(now, target)
        : time.springTo(now, target, _K.snapSpring);
    onChange?.call(target.toInt());
  }

  void touched(double now) {
    byHand = true;
    if (_phase == 0) return;
    _phase = 1;
    _at = now + _K.resumeAfter;
  }

  /// [along] is the finger's place on the track, 0 midnight … 1 23:59.
  void grabAt(double now, double along, {required bool reduced}) {
    if (!held) {
      held = true;
      touched(now);
      hold(now, true, reduced: reduced);
    }
    final t = along.clamp(0.0, 1.0) * _K.lastMinute;
    reduced ? time.jump(now, t) : time.springTo(now, t, _K.follow);
  }

  void release(double now, {required bool reduced}) {
    if (!held) return;
    held = false;
    hold(now, false, reduced: reduced);
    settle(now, time.target, reduced: reduced);
    touched(now);
  }

  void startScript(double now) {
    byHand = false;
    _phase = 3;
    _at = now;
    _step = 0;
    _moving = false;
  }

  void stopScript() => _phase = 0;

  /// Runs every event of the script up to [now] at its own time, so a late frame changes nothing.
  void advance(double now) {
    if (_phase == 1 && now >= _at) {
      if (held) return;
      byHand = false;
      time.tween(_at, home, _K.returnTime);
      _phase = 2;
      _at += _K.returnTime;
    }
    if (_phase == 2 && now >= _at) startScript(_at);
    if (_phase != 3) return;
    while (true) {
      if (_step == _K.script.length) {
        if (now < _at + _K.loop) return;
        _at += _K.loop;
        _step = 0;
      }
      final (at, to, duration) = _K.script[_step];
      if (!_moving) {
        if (now < _at + at) return;
        hold(_at + at, true, reduced: false);
        time.tween(_at + at, to ?? home, duration);
        _moving = true;
      }
      if (now < _at + at + duration) return;
      hold(_at + at + duration, false, reduced: false);
      onChange?.call((to ?? home).toInt());
      _moving = false;
      _step++;
    }
  }
}
