import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart' show Cubic, Curve;

import '../../../shared/paint_kit.dart';

/// Numbers of Swift's `Metrics` (points and seconds).
abstract final class WalkRadiusDialMetrics {
  static const double width = 340, height = 476;
  static const double titleHeight = 68, buttonHeight = 52;

  /// The dial's radius and the height of its centre.
  static const double dial = 150, dialY = 246;

  /// The circle's radius at the fewest and at the most minutes.
  static const double minRadius = 72, maxRadius = 145.5;

  /// How far past either end a finger can pull the handle.
  static const double give = 4.5;
  static const double badge = 66, handleWidth = 42, handleHeight = 30;
  static const double halo = 36;
  static const Color blue = Color(0xFF2E8FD0);

  static const double rollWindow = .25, rollTravel = 18;
  static const double pressTime = .15, rippleTime = .45;
  static const double maxFling = 600;
  static const double dragEndSpeed = 1.25;

  /// autoPlay: the handle is held at [grabAt] and dragged for [dragTime] 150 ms later.
  static const grabAt = [.9, 3.15, 5.5];
  static const dragTime = [1.2, 1.3, .5];
  static const double loop = 8;
  static const double resumeAfter = 2, settle = .9;

  /// `Spring(mass: 1, stiffness: 180, damping: 12)`.
  static const double springStiffness = 180;
  static final double springDamping = 12 / (2 * math.sqrt(180));
  static const dragCurve = Cubic(.45, 0, .8, .75);
}

typedef _K = WalkRadiusDialMetrics;

enum WalkRadiusDialKind { jump, tween, spring, pulse }

/// A number heading for a target on the block's clock (Swift's `WalkRadiusDialTrack`).
class WalkRadiusDialTrack {
  WalkRadiusDialTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9, _duration = 0;
  Curve? _curve;
  WalkRadiusDialKind _kind = WalkRadiusDialKind.jump;

  double get target => _to;

  void reset(double value) {
    _from = _to = value;
    _speed = 0;
    _start = -1e9;
    _kind = WalkRadiusDialKind.jump;
  }

  double value(double at) {
    final t = at - _start;
    if (t <= 0) return _from;
    switch (_kind) {
      case WalkRadiusDialKind.jump:
        return _to;
      case WalkRadiusDialKind.tween:
        return t >= _duration
            ? _to
            : _from + (_to - _from) * _curve!.transform(t / _duration);
      case WalkRadiusDialKind.spring:
        return spring(
          _from,
          _to,
          t,
          velocity: _speed,
          stiffness: _K.springStiffness,
          damping: _K.springDamping,
        );
      case WalkRadiusDialKind.pulse:
        return _to *
            (t < .08
                ? t / .08
                : t < .12
                ? 1
                : math.max(0, 1 - (t - .12) / .18));
    }
  }

  static final double _springEnd = springSettleTime(
    stiffness: _K.springStiffness,
    damping: _K.springDamping,
    epsilon: 1e-5,
  );

  /// Whether the track still changes after [at].
  bool moving(double at) {
    final t = at - _start;
    return switch (_kind) {
      WalkRadiusDialKind.jump => false,
      WalkRadiusDialKind.tween => t < _duration,
      WalkRadiusDialKind.spring => t < _springEnd,
      WalkRadiusDialKind.pulse => t < .3,
    };
  }

  void retarget(
    double target,
    WalkRadiusDialKind kind,
    double at, {
    double duration = 0,
    Curve? curve,
    double speed = 0,
  }) {
    // A jump is there at once, also on a clock that stands still (Swift's next frame has t > 0).
    _from = kind == WalkRadiusDialKind.pulse
        ? 0
        : kind == WalkRadiusDialKind.jump
        ? target
        : value(at);
    _to = target;
    _speed = speed;
    _start = at;
    _kind = kind;
    _duration = duration;
    _curve = curve;
  }
}

/// The dial's state on its own clock: the circle's radius, the handle's press, the ripple, the
/// button's pulse, and the script that plays by itself (Swift's `runLoop`), fired at its exact times
/// so a frozen frame is a pure function of loop time.
class WalkRadiusDialModel {
  WalkRadiusDialModel({
    this.low = 4,
    this.high = 18,
    int initial = 6,
    this.reduced = false,
  }) : start = initial.clamp(low, high) {
    reset();
  }

  final int low, high, start;
  bool reduced;

  /// The block's own clock (seconds).
  double clock = 0;
  final radius = WalkRadiusDialTrack(_K.minRadius);
  final press = WalkRadiusDialTrack(0);
  final ripple = WalkRadiusDialTrack(1);
  final nextPress = WalkRadiusDialTrack(0);
  int minutes = 0;
  bool dragging = false;
  double grabbed = 0, carry = 0;

  /// Haptics and callbacks the widget drains after each change.
  int ticks = 0, impacts = 0;
  final changes = <int>[];

  /// The script: the loop's begin on [clock], and the next of its nine beats (3 stops × hold,
  /// drag, release); `null` while a finger owns the dial.
  double? begin;
  int _beat = 0;

  /// After a touch: when the dial returns to [start], and when the loop starts again.
  double? _resumeAt, _restartAt;

  void reset() {
    minutes = start;
    radius.reset(radiusFor(start));
    press.reset(0);
    ripple.reset(1);
    nextPress.reset(0);
    dragging = false;
  }

  // MARK: minutes and radius

  double radiusFor(int m) {
    final share = (m - low) / math.max(1, high - low);
    return _K.minRadius + (_K.maxRadius - _K.minRadius) * share;
  }

  double minutesAt(double r) {
    final share = (r - _K.minRadius) / (_K.maxRadius - _K.minRadius);
    return low + share * (high - low);
  }

  int snapped(double r) => minutesAt(r).round().clamp(low, high);

  /// The map's scale: 1 at the most minutes, where the whole map shows.
  double zoomAt(double r) {
    final m = math.max(minutesAt(r), math.max(1.0, low * .75));
    return (r / m) / (_K.maxRadius / math.max(1, high));
  }

  double rubber(double r) {
    if (r > _K.maxRadius) {
      return _K.maxRadius + math.min(_K.give, (r - _K.maxRadius) / 3);
    }
    if (r < _K.minRadius) {
      return _K.minRadius - math.min(_K.give, (_K.minRadius - r) / 3);
    }
    return r;
  }

  // MARK: steps

  void touch() {
    impacts++;
    begin = null;
    _restartAt = null;
    _resumeAt = auto ? clock + _K.resumeAfter : null;
  }

  bool autoPlay = true;
  bool get auto => autoPlay && !reduced;

  void pass(int m, {required bool tick}) {
    if (m == minutes) return;
    minutes = m;
    if (tick) ticks++;
    changes.add(m);
  }

  void hold(bool held, double at) {
    press.retarget(
      held ? 1 : 0,
      reduced ? WalkRadiusDialKind.jump : WalkRadiusDialKind.tween,
      at,
      duration: _K.pressTime,
      curve: easeOutStrong,
    );
  }

  void letGo(double speed, double at) {
    final m = snapped(radius.value(at));
    pass(m, tick: false);
    radius.retarget(
      radiusFor(m),
      reduced ? WalkRadiusDialKind.jump : WalkRadiusDialKind.spring,
      at,
      speed: speed,
    );
    hold(false, at);
    if (!reduced) {
      ripple.reset(0);
      ripple.retarget(
        1,
        WalkRadiusDialKind.tween,
        at,
        duration: _K.rippleTime,
        curve: easeOutStrong,
      );
    }
  }

  void set(int m, double at) {
    pass(m, tick: true);
    radius.retarget(
      radiusFor(m),
      reduced ? WalkRadiusDialKind.jump : WalkRadiusDialKind.spring,
      at,
    );
  }

  void _drag(int m, double time, double at) {
    final target = radiusFor(m);
    carry = _K.dragEndSpeed * (target - radius.value(at)) / time;
    radius.retarget(
      target,
      WalkRadiusDialKind.tween,
      at,
      duration: time,
      curve: _K.dragCurve,
    );
  }

  // MARK: finger

  void grab(double at) {
    dragging = true;
    grabbed = radius.value(at);
    hold(true, at);
    touch();
  }

  void dragBy(double dx, double at) {
    final r = rubber(grabbed + dx);
    radius.retarget(r, WalkRadiusDialKind.jump, at);
    pass(snapped(r), tick: true);
  }

  void release(double velocity, double at) {
    dragging = false;
    letGo(velocity.clamp(-_K.maxFling, _K.maxFling), at);
    touch();
  }

  void tapMap(double distance, double at) {
    if (distance <= _K.badge / 2) return;
    touch();
    set(snapped(distance), at);
  }

  void tapNext(double at) {
    touch();
    nextPress.retarget(1, WalkRadiusDialKind.pulse, at);
  }

  void adjust(int by, double at) {
    touch();
    set((minutes + by).clamp(low, high), at);
  }

  // MARK: the script

  /// Starts the loop at [at] (the first frame of a fresh dial).
  void startLoop(double at) {
    begin = at;
    _beat = 0;
  }

  double _beatTime(int i) {
    final step = i ~/ 3, phase = i % 3;
    final grab = begin! + _K.grabAt[step];
    return switch (phase) {
      0 => grab,
      1 => grab + _K.pressTime,
      _ => grab + _K.pressTime + _K.dragTime[step],
    };
  }

  void _fire(int i, double at) {
    final step = i ~/ 3;
    switch (i % 3) {
      case 0:
        hold(true, at);
      case 1:
        _drag([high, low, start][step], _K.dragTime[step], at);
      default:
        letGo(carry, at);
    }
  }

  /// Moves the clock to [to], running every beat and resume step at its own time.
  void advanceTo(double to) {
    while (true) {
      final b = begin;
      if (b != null && auto) {
        if (_beat < 9 && _beatTime(_beat) <= to) {
          final at = _beatTime(_beat);
          clock = at;
          _fire(_beat++, at);
          continue;
        }
        if (_beat >= 9 && b + _K.loop <= to) {
          clock = b + _K.loop;
          // The dial has long settled on the first value: start the next loop from exact rest.
          if (!dragging) reset();
          startLoop(b + _K.loop);
          continue;
        }
      }
      final resume = _resumeAt;
      if (resume != null && resume <= to) {
        _resumeAt = null;
        clock = resume;
        if (!dragging && auto) {
          set(start, resume);
          _restartAt = resume + _K.settle;
        }
        continue;
      }
      final restart = _restartAt;
      if (restart != null && restart <= to) {
        _restartAt = null;
        clock = restart;
        if (auto) startLoop(restart);
        continue;
      }
      break;
    }
    clock = to;
  }

  bool get moving =>
      (auto && (begin != null || _resumeAt != null || _restartAt != null)) ||
      dragging ||
      radius.moving(clock) ||
      press.moving(clock) ||
      ripple.moving(clock) ||
      nextPress.moving(clock);

  /// A fresh dial frozen [t] seconds into its loop.
  static WalkRadiusDialModel filmAt(
    double t, {
    int low = 4,
    int high = 18,
    int initial = 6,
  }) {
    final m = WalkRadiusDialModel(low: low, high: high, initial: initial)
      ..startLoop(0);
    m.advanceTo(t % _K.loop);
    m.changes.clear();
    m.ticks = 0;
    return m;
  }
}
