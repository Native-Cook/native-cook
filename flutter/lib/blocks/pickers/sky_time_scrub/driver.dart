import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'motion.dart';

typedef _M = SkyMotion;

/// SkyTimeScrubDriver.swift: autoplay is the timeline sampled at loop time; a finger, a coast, a
/// detent spring and the 2 s return to now are modes on the block's clock. Feedback is touch-only.
class SkyDriver {
  SkyDriver({
    SkyDay? day,
    double now = 1086,
    List<double>? detents,
    this.adapt = true,
    this.up = .18,
    this.down = .6,
  }) : timeline = SkyTimeline(
         day: day ?? SkyDay(),
         now: _M.wrap(now),
         adapt: adapt,
         up: up,
         down: down,
       ) {
    this.detents =
        detents ??
        [
          timeline.day.sunrise,
          timeline.day.noon,
          timeline.day.sunset,
          _M.wrap(now),
        ];
    pose
      ..minutes = _M.wrap(now)
      ..ev = _M.target(now, timeline.day);
  }

  final SkyTimeline timeline;
  late final List<double> detents;
  final bool adapt;
  final double up, down;
  final pose = SkyPose();
  late final _rowTimes = [
    timeline.day.noon,
    timeline.day.sunset,
    timeline.day.night,
  ];
  bool haptics = true;

  bool fingerDown = false;
  bool _touchActive = false, _sunTouch = false;
  double _touchAt = 0,
      _base = 0,
      _lastCue = -1,
      _clock = 0,
      _loopTime = 0,
      _lastTouch = -1;
  int mode = 0;
  double _coastFrom = 0,
      _coastVelocity = 0,
      _coastAt = 0,
      _returnFrom = 0,
      _returnAt = 0;
  double _previousMinutes = -1e9, _lastProjection = 1;
  final _tickAt = [-100.0, -100.0, -100.0];
  _Spring? _spring;

  /// Whether anything still changes without a finger.
  bool get busy =>
      fingerDown ||
      mode >= 2 ||
      _lastTouch >= 0 ||
      pose.held > .0005 ||
      (pose.wake > 0 && pose.wake < .6) ||
      (pose.hint > 0 && pose.hint < 1) ||
      pose.ticks[0] < .3 ||
      pose.ticks[1] < .3 ||
      pose.ticks[2] < .3;

  void _cue(String kind) {
    if (!haptics) return;
    switch (kind) {
      case 'step':
        HapticFeedback.selectionClick();
      case 'onset' || 'lowerLimb':
        HapticFeedback.mediumImpact();
      case 'landing':
        HapticFeedback.heavyImpact();
      default:
        HapticFeedback.lightImpact();
    }
  }

  /// One frame at the block's clock [clock] (seconds).
  void frame(
    double clock,
    double rawDt, {
    required bool auto,
    required bool reduce,
    required double projection,
  }) {
    final dt = math.min(math.max(0.0, rawDt), .05);
    _clock = clock;
    _lastProjection = projection;
    if (mode == 0 && auto && !reduce) {
      _loopTime = (_loopTime + rawDt) % _M.loop;
      if (_M.loop - _loopTime < 1e-9) _loopTime = 0;
      final hint = pose.hint;
      timeline.sample(_loopTime, pose);
      pose.hint = math.min(_M.hintAt(_loopTime), hint + dt / .6);
      for (var r = 0; r < 3; r++) {
        _tickAt[r] = clock - pose.ticks[r];
      }
      _previousMinutes = pose.minutes;
      return;
    }
    final previousStep = (_M.wrap(pose.minutes) / 15).floor();
    final previousLimb = _limb(pose.minutes, projection);
    if (fingerDown) {
      if (!_touchActive && clock - _touchAt >= .28) {
        _touchActive = true;
        _lastCue = clock;
        _cue('onset');
      }
      final target = _touchActive || clock - _touchAt >= .28 ? 1.0 : 0.0;
      pose.held = reduce
          ? target
          : _M.mix(pose.held, target, 1 - math.exp(-dt / .08));
    } else {
      pose.held = reduce ? 0 : _M.mix(pose.held, 0, 1 - math.exp(-dt / .12));
      if (pose.held < 1e-4) pose.held = 0;
    }
    if (mode == 2) {
      final elapsed = math.max(0.0, clock - _coastAt),
          speed = _coastVelocity * math.exp(-6.018 * elapsed);
      pose.minutes =
          _coastFrom +
          _coastVelocity / 6.018 * (1 - math.exp(-6.018 * elapsed));
      final d = _M.nearest(pose.minutes, detents);
      if (speed.abs() < 200 && d.$2 < 35) {
        _startSpring(d.$1, speed, 260, 22);
        _cue('landing');
      } else if (speed.abs() < 2) {
        mode = 1;
      }
    }
    if (mode == 3 && _spring != null) {
      final done = _spring!.step(clock);
      pose.minutes = _spring!.value;
      if (done) {
        _spring = null;
        mode = 1;
      }
    }
    if (!fingerDown &&
        _lastTouch >= 0 &&
        clock - _lastTouch >= 2 &&
        mode != 4) {
      _spring = null;
      _returnFrom = pose.minutes;
      _returnAt = clock;
      mode = 4;
    }
    if (mode == 4) {
      final p = _M.clamp((clock - _returnAt) / .6);
      final target =
          timeline.now + _M.round((_returnFrom - timeline.now) / 1440) * 1440;
      pose.minutes = _M.mix(_returnFrom, target, reduce ? 1 : _M.smooth(p));
      if (p >= 1 || reduce) {
        pose
          ..minutes = timeline.now
          ..ev = _M.target(timeline.now, timeline.day);
        mode = auto && !reduce ? 0 : 1;
        _loopTime = 0;
        _lastTouch = -1;
      }
    }
    final target = _M.target(pose.minutes, timeline.day),
        tau = target < pose.ev ? up : down;
    pose.ev = reduce || !adapt
        ? target
        : _M.clamp(
            _M.mix(pose.ev, target, 1 - math.exp(-dt / math.max(tau, .001))),
            target - .8,
            target + 1.2,
          );
    final session = pose.held > .5 || (_lastTouch >= 0 && mode != 4);
    pose.wake = reduce
        ? (session ? .6 : 0)
        : _M.clamp(pose.wake + (session ? dt : -dt * 2), 0, .6);
    final away = pose.held > .02 || _lastTouch >= 0;
    pose.hint = reduce
        ? (away ? 0 : 1)
        : _M.clamp(pose.hint + (away ? -dt / .35 : dt / .6));
    final times = _rowTimes;
    if (_previousMinutes > -1e8) {
      for (var r = 0; r < 3; r++) {
        if (((_previousMinutes - times[r]) / 1440).floor() !=
            ((pose.minutes - times[r]) / 1440).floor()) {
          _tickAt[r] = clock;
          if (_touchActive && clock - _lastCue >= .1) {
            _lastCue = clock;
            _cue('step');
          }
        }
      }
    }
    _previousMinutes = pose.minutes;
    for (var r = 0; r < 3; r++) {
      pose.ticks[r] = clock - _tickAt[r];
    }
    pose.press = fingerDown ? 1 : 0;
    _emitCrossings(previousStep, previousLimb);
  }

  int _limb(double minutes, double projection) {
    final e = _M.solar(minutes, timeline.day).$1;
    final h = _M.sunHeight(e, timeline.day, projection),
        semi = _M.semiHeight(e);
    return h - semi > 0 ? 2 : (h + semi < 0 ? 0 : 1);
  }

  void _emitCrossings(int previousStep, int previousLimb) {
    if (mode == 0) return;
    final step = (_M.wrap(pose.minutes) / 15).floor();
    if (step != previousStep &&
        (_touchActive || mode == 2) &&
        _clock - _lastCue >= .1) {
      _lastCue = _clock;
      _cue(step % 4 == 0 ? 'hour' : 'step');
    }
    final next = _limb(pose.minutes, _lastProjection);
    if (next != previousLimb) {
      final lower =
          (next == 1 && previousLimb == 2) || (next == 2 && previousLimb == 1);
      _cue(lower ? 'lowerLimb' : 'upperLimb');
    }
  }

  void begin({required bool sun, required double clock}) {
    _clock = clock;
    _spring = null;
    mode = 1;
    _lastTouch = clock;
    fingerDown = true;
    _touchActive = sun;
    _sunTouch = sun;
    _touchAt = clock;
    _base = pose.minutes;
    _lastCue = sun ? clock : -1;
    if (sun) _cue('onset');
  }

  void move(double translationX) {
    if (!fingerDown) return;
    final oldStep = (_M.wrap(pose.minutes) / 15).floor(),
        oldLimb = _limb(pose.minutes, _lastProjection);
    final moved = translationX.abs() > 8;
    if (!_sunTouch && !_touchActive && moved) {
      _touchActive = true;
      _lastCue = _clock;
      _cue('onset');
    }
    if (_sunTouch) {
      final x = _M.solar(_base, timeline.day).$2 + translationX,
          d = (x - 86) / 230;
      pose.minutes = _base - _M.wrap(_base) + _M.fromDay(d, timeline.day);
    } else if (_touchActive || moved) {
      pose.minutes = _base - translationX * 2.5;
    }
    _lastTouch = _clock;
    _emitCrossings(oldStep, oldLimb);
  }

  void end(double velocityX, {required bool reduce}) {
    if (!fingerDown) return;
    if (_touchActive) {
      final d = _M.dayParam(pose.minutes, timeline.day);
      final minutesPerDay = d <= .5
          ? 2 * (timeline.day.noon - timeline.day.sunrise)
          : 2 * (timeline.day.sunset - timeline.day.noon);
      final speed = _M.clamp(
        _sunTouch ? velocityX * minutesPerDay / 230 : -velocityX * 2.5,
        -3600,
        3600,
      );
      if (reduce) {
        final detent = _M.nearest(pose.minutes, detents);
        if (detent.$2 < 35) pose.minutes = detent.$1;
      } else {
        _coastFrom = pose.minutes;
        _coastVelocity = speed;
        _coastAt = _clock;
        mode = 2;
      }
    }
    fingerDown = false;
    _touchActive = false;
    _sunTouch = false;
    _lastTouch = _clock;
  }

  void travel(double rawTarget, {required bool reduce, required double clock}) {
    _clock = clock;
    _spring = null;
    mode = 3;
    _lastTouch = clock;
    final target =
        rawTarget + _M.round((pose.minutes - rawTarget) / 1440) * 1440;
    _cue('onset');
    if (reduce) {
      pose.minutes = target;
      mode = 1;
    } else {
      _startSpring(target, 0, 157.9, 22.1);
    }
  }

  /// Keeps the 2 s return from starting while something stays in use (a hint the finger is on).
  void touched(double clock) => _lastTouch = clock;

  void _startSpring(
    double target,
    double speed,
    double stiffness,
    double damping,
  ) {
    final away =
        (target > pose.minutes && speed < 0) ||
        (target < pose.minutes && speed > 0);
    _spring = _Spring(
      pose.minutes,
      target,
      away ? 0 : speed,
      _clock,
      stiffness,
      damping,
      speed,
    );
    mode = 3;
  }
}

/// Reanimated's analytic mass-1 spring with its 64 ms step cap and relative energy threshold.
class _Spring {
  _Spring(
    this.from,
    this.target,
    this.velocity,
    this.at,
    this.stiffness,
    this.damping,
    this.energyVelocity,
  );
  final double from, target, velocity, stiffness, damping, energyVelocity;
  double at, elapsed = 0, value = 0;

  bool step(double time) {
    elapsed += math.min(math.max(0.0, time - at), .064);
    at = time;
    final t = elapsed, z = damping / 2, w = math.sqrt(stiffness - z * z);
    final a = from - target, b = (velocity + z * a) / w;
    final wave = a * math.cos(w * t) + b * math.sin(w * t),
        decay = math.exp(-z * t);
    final x = wave * decay;
    final v =
        decay *
        ((-a * w * math.sin(w * t) + b * w * math.cos(w * t)) - z * wave);
    final initialEnergy = energyVelocity * energyVelocity + stiffness * a * a;
    final done =
        initialEnergy == 0 ||
        (v * v + stiffness * x * x) / initialEnergy <= 6e-9;
    value = done ? target : target + x;
    return done;
  }
}
