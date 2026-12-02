import 'dart:math' as math;

import 'package:flutter/animation.dart' show Curve, Curves;

// Branching Price Wheel: the tracks, timers and script of BranchingPriceWheel.swift, on the model's own clock.

abstract final class BranchingPriceWheelMetrics {
  static const width = 320.0, height = 500.0, corner = 36.0;
  static const navy = 0x1b2540, green = 0x10d48a, pale = 0xcbd5e0;

  static const centerY = 250.0, rowPitch = 50.0, unitPitch = 76.0;
  static const columnX = 70.0,
      cellX = 38.0,
      cellWidth = 140.0,
      smallSize = 15.0,
      largeSize = 28.0;
  static const closeX = 286.0,
      closeY = 34.0,
      saveX = 252.0,
      saveY = 446.0,
      saveWidth = 84.0,
      saveHeight = 36.0;

  static const slop = 8.0,
      coast = .18,
      dimmed = .3,
      dimTime = .2,
      foldTime = .12;
  static const branchAfter = .3,
      branchRise = .25,
      branchStagger = .04,
      branchTime = branchRise + branchStagger * 3;
  static const branchSlide = 20.0, snapTime = .45, savedTime = 1.0;

  static const loop = 8.5, resumeAfter = 2.0, settle = 1.0;

  /// Response 0.4 s, damping ratio 0.8; and Save's pop.
  static const snapK = 247.0, snapC = 25.0, popK = 400.0, popC = 18.0;
}

typedef _K = BranchingPriceWheelMetrics;

/// How far out the branch's number in [place] (1 next to the selection) is, 0…1, when the branch as a whole is
/// at [branch]: each number sets off 40 ms after the one before it and takes 250 ms.
double branchingPriceWheelOut(double branch, int place) {
  final t =
      ((branch * _K.branchTime - _K.branchStagger * (place - 1)) /
              _K.branchRise)
          .clamp(0.0, 1.0);
  return 1 - math.pow(1 - t, 3).toDouble();
}

enum _Kind { jump, tween, spring }

/// A number heading for a target: it jumps, eases or springs (mass 1).
class BranchingPriceWheelTrack {
  BranchingPriceWheelTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9, _duration = 0, _k = 0, _c = 0;
  Curve _curve = Curves.linear;
  _Kind _kind = _Kind.jump;

  double get target => _to;

  double value(double now) {
    if (_kind == _Kind.jump) return _to; // also on a stopped clock
    final t = now - _start;
    if (t <= 0) return _from;
    if (_kind == _Kind.tween)
      return t >= _duration
          ? _to
          : _from + (_to - _from) * _curve.transform(t / _duration);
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

  double velocity(double now) {
    final t = now - _start;
    if (t <= 0 || _kind != _Kind.spring) return 0;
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
      case _Kind.jump:
        return true;
      case _Kind.tween:
        return now - _start >= _duration;
      case _Kind.spring:
        if (now - _start > 0 &&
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

  void _retarget(double target, double now, double speed) {
    final v = value(now);
    _speed = velocity(now) + speed;
    _from = v;
    _to = target;
    _start = now;
  }

  void jump(double target, double now) {
    _retarget(target, now, 0);
    _kind = _Kind.jump;
  }

  void tween(double target, double duration, Curve curve, double now) {
    _retarget(target, now, 0);
    _kind = _Kind.tween;
    _duration = duration;
    _curve = curve;
  }

  void spring(
    double target,
    double stiffness,
    double damping,
    double now, {
    double speed = 0,
  }) {
    _retarget(target, now, speed);
    _kind = _Kind.spring;
    _k = stiffness;
    _c = damping;
  }
}

enum BranchingPriceWheelAxis { none, column, branch }

/// The wheels, Save, the timers ("later" by name: dim, branch, saved) and the self-playing script.
class BranchingPriceWheelModel {
  BranchingPriceWheelModel({
    required this.low,
    required this.high,
    required this.initial,
    required bool auto,
    required this.reduced,
  }) : _auto = auto {
    for (var v = low; v <= math.max(low, high); v += 10) {
      tens.add(v);
    }
    final value = initial.clamp(low, high);
    firstTen = math.min(tens.length - 1, (value - low) ~/ 10);
    firstUnit = value - tens[firstTen];
    _far = math.min(tens.length - 1, firstTen + 2);
    reset();
  }

  final int low, high, initial;
  final tens = <int>[];
  late final int firstTen, firstUnit, _far;
  bool reduced;
  bool _auto;

  double now = 0;
  late BranchingPriceWheelTrack column, units;
  final branch = BranchingPriceWheelTrack(1), dim = BranchingPriceWheelTrack(1);
  var pop = BranchingPriceWheelTrack(1);
  final saved = BranchingPriceWheelTrack(0);
  int ten = 0, unit = 0, kept = 0;
  var axis = BranchingPriceWheelAxis.none;
  double grabbed = 0;

  /// Steps a finger passed on each wheel (for the haptics), and every amount stepped to (for onChange).
  int tenTicks = 0, unitTicks = 0;
  final changes = <int>[];
  final saves = <int>[];

  double? _dimAt, _branchAt, _savedAt, _filmStart, _resumeAt;
  int _event = 0;

  bool get auto => _auto && !reduced;
  bool get playing => _filmStart != null;
  int get amount => tens[ten] + unit;

  void reset() {
    ten = firstTen;
    unit = firstUnit;
    kept = amount;
    column = BranchingPriceWheelTrack(firstTen.toDouble());
    units = BranchingPriceWheelTrack(firstUnit.toDouble());
    branch.set(1);
    dim.set(1);
    axis = BranchingPriceWheelAxis.none;
    _dimAt = _branchAt = _savedAt = _resumeAt = null;
    _filmStart = auto ? now : null;
    _event = 0;
  }

  void configure({required bool auto, required bool reduced}) {
    final was = this.auto;
    _auto = auto;
    this.reduced = reduced;
    if (this.auto != was) {
      _resumeAt = null;
      _filmStart = this.auto && axis == BranchingPriceWheelAxis.none
          ? now
          : null;
      _event = 0;
    }
  }

  /// The units a ten can take before the range ends.
  int maxUnit(int ten) =>
      ten < 0 || ten >= tens.length ? 0 : math.min(9, high - tens[ten]);

  bool get moving =>
      auto ||
      axis != BranchingPriceWheelAxis.none ||
      _dimAt != null ||
      _branchAt != null ||
      _savedAt != null ||
      _resumeAt != null ||
      !column.settled(now) ||
      !units.settled(now) ||
      !branch.settled(now) ||
      !dim.settled(now) ||
      !pop.settled(now) ||
      !saved.settled(now);

  static const _script = <(double, bool, int)>[
    (1.0, false, 1),
    (1.4, false, 2),
    (2.6, false, 0),
    (3.3, true, -1),
    (4.9, false, 1),
    (6.0, false, 0),
    (6.6, true, -2),
  ];

  /// Moves the clock on by [dt], running every timer and script step at its own time.
  void advance(double dt) {
    final end = now + dt;
    while (true) {
      var due = double.infinity;
      var which = -1;
      void consider(double? at, int id) {
        if (at != null && at < due) {
          due = at;
          which = id;
        }
      }

      consider(_dimAt, 0);
      consider(_branchAt, 1);
      consider(_savedAt, 2);
      consider(_resumeAt, 3);
      final start = _filmStart;
      if (start != null) consider(start + _script[_event].$1, 4);
      if (which < 0 || due > end) break;
      now = due;
      switch (which) {
        case 0:
          _dimAt = null;
          dimColumn(false);
        case 1:
          _branchAt = null;
          branch.tween(
            1,
            reduced ? _K.foldTime : _K.branchTime,
            Curves.linear,
            now,
          );
        case 2:
          _savedAt = null;
          if (reduced) {
            saved.jump(0, now);
          } else {
            saved.tween(0, _K.dimTime, Curves.easeInOut, now);
          }
        case 3:
          _resume();
        case 4:
          final (_, isTen, to) = _script[_event];
          if (isTen) {
            turn(to == -1 ? _far : firstTen);
          } else {
            slide(to);
          }
          _event++;
          if (_event == _script.length) {
            _event = 0;
            _filmStart = _filmStart! + _K.loop;
          }
      }
    }
    now = end;
  }

  void _resume() {
    _resumeAt = null;
    if (axis != BranchingPriceWheelAxis.none || !auto) return;
    if (ten != firstTen) turn(firstTen);
    slide(firstUnit);
    kept = tens[firstTen] + firstUnit;
    _filmStart = now + _K.settle;
    _event = 0;
  }

  /// Any touch stops the script and restarts the wait before it resumes.
  void touch() {
    _filmStart = null;
    _resumeAt = auto ? now + _K.resumeAfter : null;
  }

  void _changed() {
    if (amount != kept && !reduced) {
      // Save dips and springs back when there is something new to keep.
      pop = BranchingPriceWheelTrack(.9)..spring(1, _K.popK, _K.popC, now);
    }
    changes.add(amount);
  }

  void passUnit(int to, {bool tick = false}) {
    final u = to.clamp(0, maxUnit(ten));
    if (u == unit) return;
    unit = u;
    if (tick) unitTicks++;
    _changed();
  }

  void passTen(int to, {bool tick = false}) {
    final t = to.clamp(0, tens.length - 1);
    if (t == ten && unit == 0) return;
    ten = t;
    unit = 0;
    if (tick) tenTicks++;
    _changed();
  }

  void dimColumn(bool dimmed) {
    _dimAt = null;
    if (reduced) {
      dim.jump(dimmed ? _K.dimmed : 1, now);
    } else {
      dim.tween(dimmed ? _K.dimmed : 1, _K.dimTime, Curves.easeInOut, now);
    }
  }

  /// Folds the branch into the selected amount; the units go back to the ten itself.
  void fold() {
    _branchAt = null;
    if (reduced) {
      branch.jump(0, now);
    } else {
      branch.tween(0, _K.foldTime, Curves.easeInOut, now);
    }
    if (units.value(now) != 0) {
      if (reduced) {
        units.jump(0, now);
      } else {
        units.spring(0, _K.snapK, _K.snapC, now);
      }
    }
    dimColumn(false);
  }

  /// Slides the branch until [to] is in the shared cell.
  void slide(int to, {double speed = 0, bool tick = false}) {
    passUnit(to, tick: tick);
    if (reduced) {
      units.jump(unit.toDouble(), now);
    } else {
      units.spring(unit.toDouble(), _K.snapK, _K.snapC, now, speed: speed);
    }
    dimColumn(true);
    _dimAt = now + _K.snapTime;
  }

  /// Turns the column until row [to] is in the middle; the branch shoots out once it has snapped.
  void turn(int to, {double speed = 0, bool tick = false}) {
    fold();
    passTen(to, tick: tick);
    if (reduced) {
      column.jump(ten.toDouble(), now);
    } else {
      column.spring(ten.toDouble(), _K.snapK, _K.snapC, now, speed: speed);
    }
    _branchAt = now + (reduced ? 0 : _K.branchAfter);
  }

  /// Keeps the amount: the label gives way to a large check for a second.
  void save() {
    kept = amount;
    if (reduced) {
      saved.jump(1, now);
    } else {
      saved.spring(1, _K.popK, _K.popC, now);
    }
    _savedAt = now + _K.savedTime;
    saves.add(kept);
  }

  static double _rubber(double position, double last) {
    if (position < 0) return position / 3;
    if (position > last) return last + (position - last) / 3;
    return position;
  }

  /// A drag over the card, [dx], [dy] from where it began. Returns whether it has picked a wheel.
  bool drag(double dx, double dy) {
    if (axis == BranchingPriceWheelAxis.none) {
      if (math.sqrt(dx * dx + dy * dy) < _K.slop) return false;
      final sideways = dx.abs() > dy.abs();
      axis = sideways
          ? BranchingPriceWheelAxis.branch
          : BranchingPriceWheelAxis.column;
      touch();
      if (sideways) {
        grabbed = units.value(now);
        dimColumn(true);
      } else {
        grabbed = column.value(now);
        fold();
      }
    }
    if (axis == BranchingPriceWheelAxis.branch) {
      final at = _rubber(grabbed - dx / _K.unitPitch, maxUnit(ten).toDouble());
      units.jump(at, now);
      passUnit(at.round(), tick: true);
    } else {
      final at = _rubber(grabbed - dy / _K.rowPitch, tens.length - 1.0);
      column.jump(at, now);
      passTen(at.round(), tick: true);
    }
    return true;
  }

  /// The drag ends with the finger's velocity; without a wheel it was a tap at [x], [y].
  void end(double vx, double vy, double x, double y) {
    switch (axis) {
      case BranchingPriceWheelAxis.branch:
        // The branch coasts a little way on the finger's speed before it snaps.
        final speed = -vx / _K.unitPitch,
            rest = (units.value(now) + speed * _K.coast).round();
        slide(rest.clamp(0, maxUnit(ten)), speed: speed, tick: true);
      case BranchingPriceWheelAxis.column:
        final speed = -vy / _K.rowPitch,
            rest = (column.value(now) + speed * _K.coast).round();
        turn(rest.clamp(0, tens.length - 1), speed: speed, tick: true);
      case BranchingPriceWheelAxis.none:
        _tap(x, y);
    }
    axis = BranchingPriceWheelAxis.none;
    touch();
  }

  void _tap(double x, double y) {
    if ((x - _K.saveX).abs() < _K.saveWidth / 2 + 6 &&
        (y - _K.saveY).abs() < _K.saveHeight / 2 + 6)
      return;
    if ((x - _K.closeX).abs() < 22 && (y - _K.closeY).abs() < 22) return;
    if ((y - _K.centerY).abs() < _K.rowPitch / 2) {
      final u = unit + ((x - _K.cellX - 30) / _K.unitPitch).round();
      touch();
      slide(u.clamp(0, maxUnit(ten)), tick: true);
    } else {
      final row = ten + ((y - _K.centerY) / _K.rowPitch).round();
      if (row < 0 || row >= tens.length) return;
      touch();
      turn(row, tick: true);
    }
  }

  /// The self-playing film at loop time [t]: every track is a closed form, so one call replays it exactly.
  static BranchingPriceWheelModel filmAt(
    double t, {
    required int low,
    required int high,
    required int initial,
  }) => BranchingPriceWheelModel(
    low: low,
    high: high,
    initial: initial,
    auto: true,
    reduced: false,
  )..advance(t % _K.loop);
}
