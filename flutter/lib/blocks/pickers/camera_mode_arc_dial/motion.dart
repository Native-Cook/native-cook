import 'dart:math' as math;

import 'package:flutter/animation.dart' show Cubic, Curve;

// Camera Mode Arc Dial: the ring's track, the model and the script of CameraModeArcDial.swift, on its own clock.

abstract final class CameraModeArcDialMetrics {
  static const width = 336.0, height = 304.0, centerX = 168.0, centerY = 166.0;
  static const radius = 160.0,
      tick = 10.0,
      index = 26.0,
      kick = 5.0,
      ticks = 49;
  static const ring = 106.0,
      step = 19.0,
      capsuleW = 46.0,
      capsuleH = 23.0,
      disc = 27.0,
      grow = .12;
  static const reach = 20.0,
      slop = 8.0,
      carry = .18,
      captionFade = .12,
      sweepMax = .9;
  static const rest = .9, stepGap = .6, loop = 8.0, resumeAfter = 2.0;
  static const clickK = 190.0, clickC = 18.0, flingK = 140.0, flingC = 20.0;
}

typedef _K = CameraModeArcDialMetrics;

/// Ease-in-out that runs 4.5% past its target at 79% of the time and comes back.
const cameraModeArcDialSweep = Cubic(.5, 0, .2, 1.3);

enum _Kind { jump, tween, spring, pulse }

/// A number heading for a target: it jumps, eases, springs (mass 1) or pulses (60 ms up, 220 ms back).
class CameraModeArcDialTrack {
  CameraModeArcDialTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9, _a = 0, _b = 0;
  Curve _curve = cameraModeArcDialSweep;
  _Kind _kind = _Kind.jump;

  double get target => _to;

  double value(double now) {
    if (_kind == _Kind.jump) return _to; // also on a stopped clock
    final t = now - _start;
    if (t <= 0) return _from;
    switch (_kind) {
      case _Kind.jump:
        return _to;
      case _Kind.tween:
        return t >= _a ? _to : _from + (_to - _from) * _curve.transform(t / _a);
      case _Kind.spring:
        final x0 = _from - _to, w0 = math.sqrt(_a), decay = _b / 2;
        if (decay < w0) {
          final wd = math.sqrt(_a - decay * decay);
          return _to +
              math.exp(-decay * t) *
                  (x0 * math.cos(wd * t) +
                      (_speed + decay * x0) / wd * math.sin(wd * t));
        }
        return _to + math.exp(-w0 * t) * (x0 + (_speed + w0 * x0) * t);
      case _Kind.pulse:
        return _to * (t < .06 ? t / .06 : math.max(0, 1 - (t - .06) / .22));
    }
  }

  double velocity(double now) {
    final t = now - _start;
    if (t <= 0) return 0;
    switch (_kind) {
      case _Kind.spring:
        final x = _from - _to, w0 = math.sqrt(_a), decay = _b / 2;
        if (decay < w0) {
          final wd = math.sqrt(_a - decay * decay),
              b = (_speed + decay * x) / wd;
          return math.exp(-decay * t) *
              ((b * wd - decay * x) * math.cos(wd * t) -
                  (x * wd + decay * b) * math.sin(wd * t));
        }
        final b = _speed + w0 * x;
        return math.exp(-w0 * t) * (b - w0 * (x + b * t));
      case _Kind.tween:
        return t < _a ? (value(now + .004) - value(now)) / .004 : 0;
      default:
        return 0;
    }
  }

  /// Whether it has come to rest; a spring that has is made exact.
  bool settled(double now) {
    final t = now - _start;
    switch (_kind) {
      case _Kind.jump:
        return true;
      case _Kind.tween:
        return t >= _a;
      case _Kind.pulse:
        return t >= .28;
      case _Kind.spring:
        if (t > 0 &&
            (value(now) - _to).abs() < 1e-4 &&
            velocity(now).abs() < 1e-3) {
          set(_to);
          return true;
        }
        return false;
    }
  }

  void set(double value) {
    _from = _to = value;
    _kind = _Kind.jump;
  }

  void _retarget(
    double target,
    double now,
    _Kind kind,
    double a,
    double b,
    double? velocity,
  ) {
    final v = value(now);
    _speed = velocity ?? this.velocity(now);
    _from = kind == _Kind.pulse ? 0 : v;
    _to = target;
    _start = now;
    _kind = kind;
    _a = a;
    _b = b;
  }

  void jump(double target, double now) =>
      _retarget(target, now, _Kind.jump, 0, 0, null);

  void tween(double target, double duration, Curve curve, double now) {
    _retarget(target, now, _Kind.tween, duration, 0, null);
    _curve = curve;
  }

  void spring(
    double target,
    double stiffness,
    double damping,
    double now, {
    double? velocity,
  }) => _retarget(target, now, _Kind.spring, stiffness, damping, velocity);

  void pulse(double now) => _retarget(1, now, _Kind.pulse, 0, 0, null);
}

/// The ring, the index's kick, the caption, the drag, the script and the wait after a touch.
class CameraModeArcDialModel {
  CameraModeArcDialModel({
    required this.count,
    required int initial,
    required bool auto,
    required this.reduced,
  }) : _auto = auto,
       home = math.min(math.max(initial, 0), math.max(0, count - 1)) {
    reset();
  }

  final int count, home;
  bool reduced;
  bool _auto;

  double now = 0;
  var turn = CameraModeArcDialTrack(0);
  final kick = CameraModeArcDialTrack(0);
  int selected = 0, caption = 0, captionWas = 0;
  double captionAt = -1e9;
  bool dragging = false, byHand = false;
  double _grabTurn = 0, _lastAngle = 0, _swept = 0;

  /// Marks felt under a finger (for haptics) and settled modes (for onChange) since the last read.
  int felt = 0;
  final changes = <int>[];

  double? _filmStart, _resumeAt;
  int _event = 0;

  int get last => math.max(0, count - 1);
  bool get auto => _auto && !reduced && count > 1;
  bool get playing => _filmStart != null;

  // The script: a click every gap from `rest`, one gap skipped halfway, the sweep back 0.5 s after the last gap.
  late final bool _forward = home < last;
  late final int _steps = _forward ? last - home : home;
  late final double _gap = math.min(_K.stepGap, 4.8 / (_steps + 1));

  double _eventAt(int k) {
    if (k == _steps) return _K.rest + (_steps + 1) * _gap + .5;
    final slot = k >= (_steps + 1) ~/ 2 ? k + 1 : k;
    return _K.rest + slot * _gap;
  }

  void reset() {
    turn = CameraModeArcDialTrack(home.toDouble());
    selected = caption = captionWas = home;
    captionAt = -1e9;
    _filmStart = auto ? now : null;
    _resumeAt = null;
    _event = 0;
  }

  void configure({required bool auto, required bool reduced}) {
    final was = this.auto;
    _auto = auto;
    this.reduced = reduced;
    if (this.auto != was) {
      _resumeAt = null;
      _filmStart = this.auto && !dragging ? now : null;
      _event = 0;
    }
  }

  bool get moving =>
      auto ||
      dragging ||
      _resumeAt != null ||
      !turn.settled(now) ||
      !kick.settled(now) ||
      now - captionAt < _K.captionFade ||
      _nearest != caption;

  int get _nearest => math.min(math.max(turn.value(now).round(), 0), last);

  /// Moves the clock on by [dt]: script steps and the resume at their own times, then one frame.
  void advance(double dt) {
    final end = now + dt;
    while (true) {
      final resume = _resumeAt, start = _filmStart;
      final due = resume ?? (start == null ? null : start + _eventAt(_event));
      if (due == null || due > end) break;
      now = due;
      if (resume != null) {
        _resumeAt = null;
        if (dragging || !auto) continue;
        byHand = false;
        select(home);
        _filmStart = now + _K.sweepMax + .2;
        _event = 0;
      } else {
        if (_event < _steps) {
          select(home + (_forward ? _event + 1 : -(_event + 1)));
          _event++;
        } else {
          select(home);
          _event = 0;
          _filmStart = _filmStart! + _K.loop;
        }
      }
    }
    now = end;
    frame();
  }

  /// Notes the mark under the index: the caption changes and the index kicks.
  void frame() {
    final index = _nearest;
    if (index == caption) return;
    captionWas = caption;
    caption = index;
    captionAt = reduced ? -1e9 : now;
    if (!reduced) kick.pulse(now);
    if (byHand) felt++;
  }

  void touch() {
    byHand = true;
    _filmStart = null;
    _resumeAt = auto ? now + _K.resumeAfter : null;
  }

  /// Turns the ring until mode [index] is under the index: one click to a neighbour, one sweep further away.
  void select(int index) {
    final i = math.min(math.max(index, 0), last);
    final distance = (i - turn.value(now)).abs();
    if (reduced) {
      turn.jump(i.toDouble(), now);
    } else if (distance <= 1.2) {
      turn.spring(i.toDouble(), _K.clickK, _K.clickC, now);
    } else {
      turn.tween(
        i.toDouble(),
        math.min(_K.sweepMax, .3 + .1 * distance),
        cameraModeArcDialSweep,
        now,
      );
    }
    _settle(i);
  }

  void _settle(int index) {
    if (index == selected) return;
    selected = index;
    changes.add(index);
  }

  static double degreesOf(double x, double y) =>
      math.atan2(x - _K.centerX, _K.centerY - y) * 180 / math.pi;

  /// Past either end the ring gives less and less, up to 0.6 of a mark.
  double _rubber(double t) {
    final over = t < 0 ? -t : math.max(0.0, t - last);
    if (over <= 0) return t;
    final give = .6 * (1 - 1 / (over * .9 + 1));
    return t < 0 ? -give : last + give;
  }

  void dragStart(double x, double y) {
    dragging = true;
    _grabTurn = turn.value(now);
    _lastAngle = degreesOf(x, y);
    _swept = 0;
    touch();
  }

  /// The finger is at [x], [y], [moved] points from where it came down.
  void dragTo(double x, double y, double moved) {
    final angle = degreesOf(x, y);
    // The finger's angle wraps at 6 o'clock; the turn it adds up to does not.
    var delta = angle - _lastAngle;
    if (delta > 180) delta -= 360;
    if (delta < -180) delta += 360;
    _lastAngle = angle;
    if (moved < _K.slop) return;
    _swept += delta;
    turn = CameraModeArcDialTrack(_rubber(_grabTurn - _swept / _K.step));
  }

  /// The finger lifts at [x], [y] with velocity [vx], [vy]; a touch that hardly moved is a tap on a mark.
  void dragEnd(double x, double y, double vx, double vy, double moved) {
    dragging = false;
    touch();
    if (moved < _K.slop) {
      final hit = markAt(x, y);
      if (hit != null) select(hit);
      return;
    }
    final t = turn.value(now);
    if (reduced) {
      select(t.round());
      return;
    }
    // How fast the finger was going round the centre, in marks a second.
    final dx = x - _K.centerX, dy = y - _K.centerY;
    final reach = math.max(dx * dx + dy * dy, 40.0 * 40);
    final speed = -(dx * vy - dy * vx) / reach * 180 / math.pi / _K.step;
    final target = math.min(
      math.max((t + speed * _K.carry).roundToDouble(), 0.0),
      last.toDouble(),
    );
    turn.spring(target, _K.flingK, _K.flingC, now, velocity: speed);
    _settle(target.toInt());
  }

  /// The mode whose mark is under [x], [y], if any.
  int? markAt(double x, double y) {
    final t = turn.value(now);
    for (var i = 0; i < count; i++) {
      final a = (i - t) * _K.step * math.pi / 180;
      final cx = _K.centerX + _K.ring * math.sin(a),
          cy = _K.centerY - _K.ring * math.cos(a);
      if (math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) < _K.reach)
        return i;
    }
    return null;
  }

  /// The self-playing film at loop time [t]: a fresh model played from rest in 1/60 s frames.
  static CameraModeArcDialModel filmAt(
    double t, {
    required int count,
    required int initial,
  }) {
    final m = CameraModeArcDialModel(
      count: count,
      initial: initial,
      auto: true,
      reduced: false,
    );
    final steps = ((t % _K.loop) * 60).round();
    for (var i = 0; i < steps; i++) {
      m.advance(1 / 60);
    }
    return m;
  }
}
