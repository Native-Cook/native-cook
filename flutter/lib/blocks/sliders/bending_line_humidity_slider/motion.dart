import 'dart:math' as math;

import 'package:flutter/animation.dart' show Cubic, Curve, Curves;

// Bending Line Humidity Slider: the scale, the tracks and the model of BendingLineHumiditySlider.swift, in points
// on its 340 x 600 panel.

abstract final class BendingLineHumiditySliderMetrics {
  static const width = 340.0, height = 600.0;

  // The line, its bump and the knob.
  static const axis = 122.0,
      bump = 23.0,
      span = 46.0,
      maxLean = 18.0,
      knobOut = 3.0,
      endFade = 28.0;
  static const blendAbove = 12.0, blendBelow = 8.0;

  // The scale.
  static const scaleTop = 48.0,
      labelX = 26.0,
      dotX = 17.0,
      tickInset = 5.0,
      hideWithin = 18.0,
      hideFade = 12.0;

  // The read-outs.
  static const readX = 182.0, digitW = 34.0, digitH = 60.0, rollTime = .18;

  // The knob's settling, the bump's ends and the press.
  static const stiffness = 300.0,
      damping = 26.0,
      lagStiffness = 260.0,
      lagDamping = 24.0;
  static const pressScale = .92,
      pressTime = .12,
      releaseTime = .2,
      tapSlop = 4.0;

  // autoPlay: when each move starts, the set-point it goes to (null: the resting one) and how long it takes.
  static const loop = 8.0;
  static const script = <(double, double?, double)>[
    (1.0, 48, .9),
    (2.6, 28, 1.1),
    (4.4, 18, .5),
    (5.5, null, .9),
  ];
  static const resumeAfter = 2.0, homeTime = .7;
}

typedef _K = BendingLineHumiditySliderMetrics;

const bendingLineEaseInOut = Cubic(.45, 0, .55, 1);

/// Ease-in-out that runs a little past the end and comes back.
const bendingLineSettle = Cubic(.45, 0, .3, 1.18);

/// The scale: the labels are `gap` apart whatever their values.
class BendingLineHumiditySliderScale {
  BendingLineHumiditySliderScale(this.stops);

  final List<double> stops;
  double get top => _K.scaleTop;
  double get gap =>
      (_K.height - _K.scaleTop * 2) / math.max(1, stops.length - 1);

  double clamped(double y) =>
      math.min(math.max(y, top), top + gap * (stops.length - 1));

  double valueAt(double y) {
    if (stops.length < 2) return stops.isEmpty ? 0 : stops.first;
    final u = (clamped(y) - top) / gap;
    final k = math.min(u.floor(), stops.length - 2);
    return stops[k] + (stops[k + 1] - stops[k]) * (u - k);
  }

  double yOf(double value) {
    if (stops.length < 2) return top;
    for (var k = 0; k < stops.length - 1; k++) {
      if (value <= stops[k] &&
          value >= stops[k + 1] &&
          stops[k] != stops[k + 1]) {
        return top + (k + (stops[k] - value) / (stops[k] - stops[k + 1])) * gap;
      }
    }
    return value > stops[0] ? top : top + gap * (stops.length - 1);
  }
}

enum BendingLineTrackKind { jump, tween, spring }

/// A number that jumps, eases or springs (mass 1) towards a target, sampled against the model's clock.
class BendingLineTrack {
  BendingLineTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9, _duration = 0, _k = 0, _c = 0;
  Curve _curve = Curves.linear;
  BendingLineTrackKind _kind = BendingLineTrackKind.jump;

  double get target => _to;

  double value(double now) {
    if (_kind == BendingLineTrackKind.jump)
      return _to; // also on a stopped clock
    final t = now - _start;
    if (t <= 0) return _from;
    switch (_kind) {
      case BendingLineTrackKind.jump:
        return _to;
      case BendingLineTrackKind.tween:
        return t >= _duration
            ? _to
            : _from + (_to - _from) * _curve.transform(t / _duration);
      case BendingLineTrackKind.spring:
        final x0 = _from - _to, w0 = math.sqrt(_k), decay = _c / 2;
        if (decay < w0) {
          final wd = math.sqrt(_k - decay * decay);
          return _to +
              math.exp(-decay * t) *
                  (x0 * math.cos(wd * t) +
                      (_speed + decay * x0) / wd * math.sin(wd * t));
        }
        return _to + math.exp(-w0 * t) * (x0 + (_speed + w0 * x0) * t);
    }
  }

  double velocity(double now) {
    final t = now - _start;
    if (t <= 0 || _kind != BendingLineTrackKind.spring) return 0;
    final x = _from - _to, w0 = math.sqrt(_k), decay = _c / 2;
    if (decay < w0) {
      final wd = math.sqrt(_k - decay * decay), b = (_speed + decay * x) / wd;
      return math.exp(-decay * t) *
          ((b * wd - decay * x) * math.cos(wd * t) -
              (x * wd + decay * b) * math.sin(wd * t));
    }
    final b = _speed + w0 * x;
    return math.exp(-w0 * t) * (b - w0 * (x + b * t));
  }

  /// Whether it has arrived; a spring that has is made exact.
  bool settled(double now) {
    switch (_kind) {
      case BendingLineTrackKind.jump:
        return true;
      case BendingLineTrackKind.tween:
        return now - _start >= _duration;
      case BendingLineTrackKind.spring:
        if (now - _start > 0 &&
            (value(now) - _to).abs() < 1e-3 &&
            velocity(now).abs() < 1e-3) {
          set(_to);
          return true;
        }
        return false;
    }
  }

  void set(double value) {
    _from = _to = value;
    _kind = BendingLineTrackKind.jump;
  }

  void _retarget(double target, double now) {
    final v = value(now);
    _speed = velocity(now);
    _from = v;
    _to = target;
    _start = now;
  }

  void jump(double target, double now) {
    _retarget(target, now);
    _kind = BendingLineTrackKind.jump;
  }

  void tween(double target, double duration, Curve curve, double now) {
    _retarget(target, now);
    _kind = BendingLineTrackKind.tween;
    _duration = duration;
    _curve = curve;
  }

  void spring(double target, double stiffness, double damping, double now) {
    _retarget(target, now);
    _kind = BendingLineTrackKind.spring;
    _k = stiffness;
    _c = damping;
  }
}

/// Everything that moves, on its own clock: the knob, the bump's lagging ends, the rolling figure, the press,
/// the warning, the self-playing script and the wait after a touch.
class BendingLineHumiditySliderModel {
  BendingLineHumiditySliderModel({
    required this.scale,
    required this.initial,
    required this.safeLow,
    required this.safeHigh,
    required bool auto,
    required this.reduced,
  }) : _auto = auto,
       knob = BendingLineTrack(0) {
    reset();
  }

  final BendingLineHumiditySliderScale scale;
  final double initial, safeLow, safeHigh;
  bool reduced;
  bool _auto;

  double now = 0;
  BendingLineTrack knob;
  final press = BendingLineTrack(0), size = BendingLineTrack(1);
  double lag = 0, lagSpeed = 0, shown = 0, warned = -1e9;
  bool wasSafe = true, dragging = false, dragged = false, felt = false;
  double dragFrom = 0;
  int ticked = 0;

  /// The whole percents a finger crossed since the last read (for haptics), and every change (for onChange).
  int feltTicks = 0;
  final changes = <int>[];

  // The script: its start on the model's clock, the next event (two per move: go, let go) and the wait after a touch.
  double? _filmStart, _resumeAt;
  int _event = 0;

  bool get auto => _auto && !reduced && scale.stops.length > 1;
  bool get playing => _filmStart != null;

  void reset() {
    final y = scale.yOf(initial);
    knob = BendingLineTrack(y);
    lag = y;
    lagSpeed = 0;
    shown = initial.roundToDouble();
    ticked = initial.round();
    wasSafe = initial >= safeLow && initial <= safeHigh;
    _filmStart = auto ? now : null;
    _event = 0;
    _resumeAt = null;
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

  double get y => knob.value(now);
  double get value => scale.valueAt(y);
  double get warn => reduced ? 0 : _pulse(now - warned);

  static double _pulse(double t) =>
      t <= 0 || t >= .5 ? 0 : math.sin(math.pi * t / .5);

  /// Whether another frame is needed.
  bool get moving =>
      auto ||
      dragging ||
      !knob.settled(now) ||
      !press.settled(now) ||
      !size.settled(now) ||
      lag != y ||
      shown != value.roundToDouble() ||
      now - warned < .5;

  void advance(double dt) {
    final end = now + dt;
    // Script events at their own times, then the frame.
    while (true) {
      final due = _nextDue();
      if (due == null || due > end) break;
      now = due;
      _fire();
    }
    now = end;
    _step(math.min(math.max(dt, 0), 1 / 30));
  }

  double? _nextDue() {
    final resume = _resumeAt;
    if (resume != null) return resume;
    final start = _filmStart;
    if (start == null) return null;
    final (at, _, time) = _K.script[_event ~/ 2];
    return start + at + (_event.isOdd ? time : 0);
  }

  void _fire() {
    if (_resumeAt != null) {
      _resumeAt = null;
      if (dragging || !auto) return;
      felt = false;
      knob.tween(scale.yOf(initial), _K.homeTime, bendingLineEaseInOut, now);
      _filmStart = now + _K.homeTime + .6;
      _event = 0;
      return;
    }
    final (_, to, time) = _K.script[_event ~/ 2];
    if (_event.isEven) {
      hold(true);
      knob.tween(
        scale.yOf(to ?? initial),
        time,
        to == null ? bendingLineSettle : bendingLineEaseInOut,
        now,
      );
    } else {
      hold(false);
    }
    _event++;
    if (_event == _K.script.length * 2) {
      _event = 0;
      _filmStart = _filmStart! + _K.loop;
    }
  }

  void _step(double dt) {
    final y = this.y, value = scale.valueAt(y);
    if (reduced) {
      lag = y;
      lagSpeed = 0;
      shown = value.roundToDouble();
    } else {
      lagSpeed += (_K.lagStiffness * (y - lag) - _K.lagDamping * lagSpeed) * dt;
      lag += lagSpeed * dt;
      if ((lag - y).abs() < 1e-4 && lagSpeed.abs() < 1e-3) {
        lag = y;
        lagSpeed = 0;
      }
      final gap = value.roundToDouble() - shown;
      shown = gap.abs() < .01
          ? value.roundToDouble()
          : shown + gap * (1 - math.exp(-dt / _K.rollTime));
    }
    final whole = value.round();
    if (whole != ticked) {
      ticked = whole;
      if (felt) feltTicks++;
      changes.add(whole);
    }
    final safe = whole >= safeLow && whole <= safeHigh;
    if (safe != wasSafe) {
      wasSafe = safe;
      if (!safe) warned = now;
    }
  }

  void hold(bool down) {
    if (reduced) {
      press.set(down ? 1 : 0);
    } else if (down) {
      press.tween(1, _K.pressTime, Curves.linear, now);
      size.tween(_K.pressScale, _K.pressTime, Curves.easeOut, now);
    } else {
      press.tween(0, _K.releaseTime, Curves.linear, now);
      size.spring(1, 420, 13, now);
    }
  }

  void _move(double value, double now) {
    final to = scale.yOf(value);
    if (reduced) {
      knob.jump(to, now);
    } else {
      knob.spring(to, _K.stiffness, _K.damping, now);
    }
  }

  /// A finger goes down: the script stops.
  void begin() {
    _filmStart = null;
    _resumeAt = null;
    dragging = true;
    dragged = false;
    felt = true;
    dragFrom = y;
    knob.set(dragFrom);
    hold(true);
  }

  void drag(double dy) {
    if (!dragged && dy.abs() <= _K.tapSlop) return;
    dragged = true;
    knob.set(scale.clamped(dragFrom + dy));
  }

  /// The finger lifts at [x], [y]: a tap on the scale sends the knob there; either way it rests on a whole percent.
  void end(double x, double y) {
    dragging = false;
    hold(false);
    final at = !dragged && x < _K.readX - 10 ? scale.clamped(y) : this.y;
    _move(scale.valueAt(at).roundToDouble(), now);
    if (auto) _resumeAt = now + _K.resumeAfter;
  }

  /// The self-playing film at loop time [t]: a fresh model played from rest in 1/120 s steps.
  static BendingLineHumiditySliderModel filmAt(
    double t, {
    required BendingLineHumiditySliderScale scale,
    required double initial,
    required double safeLow,
    required double safeHigh,
  }) {
    final m = BendingLineHumiditySliderModel(
      scale: scale,
      initial: initial,
      safeLow: safeLow,
      safeHigh: safeHigh,
      auto: true,
      reduced: false,
    );
    final tt = t % _K.loop, steps = (tt * 120).round();
    for (var i = 0; i < steps; i++) {
      m.advance(1 / 120);
    }
    return m;
  }
}
