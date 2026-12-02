import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Sizes, places and timings of the reference (points and seconds).
abstract final class ExpandingTripCardMotion {
  static const double width = 340, height = 600, radius = 28;
  static const double cardWidth = 232,
      cardHeight = 290,
      cardLeft = 22,
      cardTop = 108,
      cardRadius = 10;
  static const double step = 244, resistance = .3;
  static const double lineY = 424,
      notchX = 46,
      notchHeight = 9,
      arrivalTop = 446,
      arrivalShift = 36,
      tabY = 548;
  static const double openTitleScale = 1.13,
      activitiesY = 304,
      dayTop = 322,
      dayLeft = 24;
  static const double dayWidth = 146,
      dayHeight = 172,
      mapWidth = 122,
      mapHeight = 56,
      dayGap = 12,
      dayRise = 120;

  /// `interpolatingSpring(stiffness: 170, damping: 24 / 22)` as stiffness and damping ratio.
  static const double stiffness = 170;
  static final double slideRatio = 24 / (2 * math.sqrt(170)),
      openRatio = 22 / (2 * math.sqrt(170));
  static const double dayAt = .28,
      dayGapSeconds = .09,
      dayStiffness = 210,
      dayDamping = 19;
  static const double stageSeconds = 1.3, stageLeave = .3;
  static const reducedCurve = Cubic(.23, 1, .32, 1);

  /// autoPlay: next trip, back to the first, open it, close it.
  static const double nextAt = .8,
      backAt = 2.3,
      openAt = 3.8,
      closeAt = 6.2,
      loop = 8;
  static const double idle = 2.5, settle = 1.2;

  /// How far day card [order] has come up [stage] seconds after the trip was opened.
  static double dayProgress(double stage, int order, bool reduced) {
    final t = stage - dayAt - order * dayGapSeconds;
    if (t <= 0) return 0;
    if (reduced) return math.min(1, t / .2);
    const decay = dayDamping / 2;
    final omega = math.sqrt(dayStiffness - decay * decay);
    return 1 -
        math.exp(-decay * t) *
            (math.cos(omega * t) + decay / omega * math.sin(omega * t));
  }
}

/// A value SwiftUI animates with springs that add up when retargeted in flight: the target minus
/// every move's delta times what is left of its unit spring.
class EtcChannel {
  double target = 0;
  final _delta = <double>[],
      _start = <double>[],
      _velocity = <double>[],
      _ratio = <double>[];
  final _reduced = <bool>[];

  void reset([double value = 0]) {
    target = value;
    _delta.clear();
    _start.clear();
    _velocity.clear();
    _ratio.clear();
    _reduced.clear();
  }

  /// A spring to [to] from time [time]; [velocity] is in units per second.
  void springTo(
    double to,
    double time, {
    double velocity = 0,
    double? ratio,
    bool reduced = false,
  }) {
    final delta = to - target;
    if (delta.abs() < 1e-9) return;
    _prune(time);
    _delta.add(delta);
    _start.add(time);
    _velocity.add(velocity / delta);
    _ratio.add(ratio ?? ExpandingTripCardMotion.slideRatio);
    _reduced.add(reduced);
    target = to;
  }

  /// Copies [other], with its clock moved on by [shift] seconds.
  void copyFrom(EtcChannel other, double shift) {
    reset(other.target);
    _delta.addAll(other._delta);
    _velocity.addAll(other._velocity);
    _ratio.addAll(other._ratio);
    _reduced.addAll(other._reduced);
    for (final s in other._start) {
      _start.add(s + shift);
    }
  }

  /// Jumps (a drag, or Reduce Motion's slide).
  void set(double value) => reset(value);

  double _unit(int i, double t) {
    final dt = t - _start[i];
    if (dt <= 0) return 0;
    if (_reduced[i]) return ease(ExpandingTripCardMotion.reducedCurve, dt / .2);
    return spring(
      0,
      1,
      dt,
      velocity: _velocity[i],
      stiffness: ExpandingTripCardMotion.stiffness,
      damping: _ratio[i],
    );
  }

  double at(double t) {
    var v = target;
    for (var i = 0; i < _delta.length; i++) {
      v -= _delta[i] * (1 - _unit(i, t));
    }
    return v;
  }

  double velocityAt(double t) => (at(t + .001) - at(t - .001)) / .002;

  bool settled(double t) {
    for (var i = 0; i < _delta.length; i++) {
      if (t - _start[i] < 1.2) return false;
    }
    return true;
  }

  void _prune(double t) {
    for (var i = _delta.length - 1; i >= 0; i--) {
      if (t - _start[i] > 3) {
        _delta.removeAt(i);
        _start.removeAt(i);
        _velocity.removeAt(i);
        _ratio.removeAt(i);
        _reduced.removeAt(i);
      }
    }
  }
}

/// The open trip's clock: linear to a target at one unit a second (open) or over 0.3 s (close).
class EtcStage {
  double _from = 0, _to = 0, _start = 0, _duration = 0;

  void reset() => _from = _to = _start = _duration = 0;

  double at(double t) {
    if (_duration <= 0) return _to;
    final u = ((t - _start) / _duration).clamp(0.0, 1.0);
    return _from + (_to - _from) * u;
  }

  void to(double value, double time, double duration) {
    _from = at(time);
    _to = value;
    _start = time;
    _duration = duration;
  }

  bool settled(double t) => _duration <= 0 || t - _start >= _duration;

  void copyFrom(EtcStage other, double shift) {
    _from = other._from;
    _to = other._to;
    _start = other._start + shift;
    _duration = other._duration;
  }
}

/// The three animated numbers and what the face needs besides them.
class EtcState {
  final pos = EtcChannel(), open = EtcChannel(), stage = EtcStage();
  int openIndex = 0;
  bool isOpen = false;

  void reset() {
    pos.reset();
    open.reset();
    stage.reset();
    openIndex = 0;
    isOpen = false;
  }

  void copyFrom(EtcState other, double shift) {
    pos.copyFrom(other.pos, shift);
    open.copyFrom(other.open, shift);
    stage.copyFrom(other.stage, shift);
    openIndex = other.openIndex;
    isOpen = other.isOpen;
  }

  void slide(
    double target,
    double time, {
    double velocity = 0,
    bool reduced = false,
  }) {
    if (reduced) {
      pos.set(target);
    } else {
      pos.springTo(target, time, velocity: velocity);
    }
  }

  void openCard(int index, double time, {bool reduced = false}) {
    openIndex = index;
    isOpen = true;
    open.springTo(
      1,
      time,
      ratio: ExpandingTripCardMotion.openRatio,
      reduced: reduced,
    );
    stage.to(
      ExpandingTripCardMotion.stageSeconds,
      time,
      ExpandingTripCardMotion.stageSeconds - stage.at(time),
    );
  }

  void close(double time, {bool reduced = false}) {
    isOpen = false;
    open.springTo(
      0,
      time,
      ratio: ExpandingTripCardMotion.openRatio,
      reduced: reduced,
    );
    stage.to(0, time, ExpandingTripCardMotion.stageLeave);
  }

  /// Film event [k] (0 next, 1 back, 2 open, 3 close) at [time].
  void play(int k, double time) {
    switch (k) {
      case 0:
        slide(1, time);
      case 1:
        slide(0, time);
      case 2:
        openCard(0, time);
      default:
        close(time);
    }
  }

  static const events = [
    ExpandingTripCardMotion.nextAt,
    ExpandingTripCardMotion.backAt,
    ExpandingTripCardMotion.openAt,
    ExpandingTripCardMotion.closeAt,
  ];

  /// The film from rest up to loop time [t].
  void replay(double t) {
    reset();
    for (var k = 0; k < 4; k++) {
      if (events[k] <= t) play(k, events[k]);
    }
  }

  bool settled(double t) =>
      pos.settled(t) && open.settled(t) && stage.settled(t);
}
