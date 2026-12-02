import 'dart:math' as math;

import 'package:flutter/animation.dart' show Cubic, Curve, Curves;

// Budget Scrub Scale: the tracks, the model and the script of BudgetScrubScale.swift, on the model's own clock.

abstract final class BudgetScrubScaleMetrics {
  static const width = 340.0, height = 468.0, corner = 36.0, inset = 24.0;

  static const rowY = 56.0,
      chip = 52.0,
      chipRadius = 18.0,
      chipGap = 16.0,
      pillW = 150.0,
      pillH = 64.0;

  static const cardY = 112.0,
      cardRadius = 30.0,
      amountY = 174.0,
      digitsX = 62.0,
      digitW = 28.0,
      digitH = 56.0;
  static const wheelLag = .05, smearAt = 30.0;

  static const scaleY = 236.0,
      rulerY = 282.0,
      indicatorX = 48.0,
      pitch = 14.0,
      streak = .016,
      streakMax = 9.0;
  static const verdictY = 312.0,
      verdictShift = 12.0,
      verdictTime = .25,
      save = 64.0;

  static const carry = .2, glideTime = 1.0, switchTime = .5;
  static const loop = 7.0, resumeAfter = 2.0, restart = .9;

  static const chipK = 220.0, chipC = 24.0, snapK = 300.0, snapC = 26.0;
}

typedef _K = BudgetScrubScaleMetrics;

const budgetScrubSwitch = Cubic(.45, 0, .25, 1);

enum _Kind { jump, tween, spring, glide, pulse }

/// A number heading for a target: it jumps, eases, springs (mass 1), glides on friction or pulses.
class BudgetScrubScaleTrack {
  BudgetScrubScaleTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9, _a = 0, _b = 0;
  Curve _curve = Curves.linear;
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
      case _Kind.glide:
        return t >= _a
            ? _to
            : _from +
                  (_to - _from) *
                      (1 - math.exp(-5 * t / _a)) /
                      (1 - math.exp(-5));
      case _Kind.pulse:
        return _to * (t < _a ? t / _a : math.max(0, 1 - (t - _a) / _b));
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
      case _Kind.glide:
        return (value(now + .004) - value(now)) / .004;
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
      case _Kind.glide:
        return t >= _a;
      case _Kind.pulse:
        return t >= _a + _b;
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

  void _retarget(double target, double now, _Kind kind, double a, double b) {
    final v = value(now);
    _speed = velocity(now);
    _from = kind == _Kind.pulse ? 0 : v;
    _to = target;
    _start = now;
    _kind = kind;
    _a = a;
    _b = b;
  }

  void jump(double target, double now) =>
      _retarget(target, now, _Kind.jump, 0, 0);

  void tween(double target, double duration, Curve curve, double now) {
    _retarget(target, now, _Kind.tween, duration, 0);
    _curve = curve;
  }

  void spring(double target, double stiffness, double damping, double now) =>
      _retarget(target, now, _Kind.spring, stiffness, damping);

  void glide(double target, double duration, double now) =>
      _retarget(target, now, _Kind.glide, duration, 0);

  void pulse(double up, double down, double now) =>
      _retarget(1, now, _Kind.pulse, up, down);
}

/// One category's start, and one verdict's threshold, as the model needs them.
class BudgetScrubScaleSetup {
  const BudgetScrubScaleSetup({
    required this.amounts,
    required this.thresholds,
    this.initial = 0,
    this.maximum = 2000,
    this.step = 10,
  });

  final List<int> amounts;
  final List<int> thresholds;
  final int initial, maximum, step;
}

/// Everything that moves: the ruler's amount, the chips, the digit wheels, the verdict, the presses, the
/// self-playing script and the wait after a touch.
class BudgetScrubScaleModel {
  BudgetScrubScaleModel(this.setup, {required bool auto, required this.reduced})
    : _auto = auto {
    final n = setup.amounts.length;
    home = math.min(math.max(setup.initial, 0), math.max(0, n - 1));
    expand = List.generate(n, (i) => BudgetScrubScaleTrack(i == home ? 1 : 0));
    chipPress = List.generate(n, (_) => BudgetScrubScaleTrack(0));
    verdictShown = List.generate(
      setup.thresholds.length,
      (_) => BudgetScrubScaleTrack(0),
    );
    verdictSide = List.filled(setup.thresholds.length, 1);
    reset();
  }

  final BudgetScrubScaleSetup setup;
  late final int home;
  bool reduced;
  bool _auto;

  double now = 0;
  var amount = BudgetScrubScaleTrack(0);
  final amounts = <int>[];
  int selected = 0;
  late final List<BudgetScrubScaleTrack> expand, chipPress, verdictShown;
  late final List<double> verdictSide;
  var scroll = BudgetScrubScaleTrack(0);
  final savePress = BudgetScrubScaleTrack(0), tick = BudgetScrubScaleTrack(0);
  int notch = 0, verdict = 0;
  final wheels = [0.0, 0, 0, 0],
      wheelSpeed = [0.0, 0, 0, 0],
      presence = [1.0, 0, 0, 0];
  double speed = 0, _lastAmount = 0;
  bool dragging = false, byHand = false;
  double _grab = 0;

  /// Marks felt under a finger (for haptics), settled amounts (category, amount) and saves, since the last read.
  int felt = 0;
  final changes = <(int, int)>[];
  final saves = <List<int>>[];

  double? _filmStart, _resumeAt;
  int _event = 0;

  double get _unit => math.max(1, setup.step).toDouble();
  double get pointsPerUnit => _K.pitch / _unit;
  bool get auto => _auto && !reduced && setup.amounts.isNotEmpty;
  bool get playing => _filmStart != null;
  double get value => amount.value(now);

  void reset() {
    amounts
      ..clear()
      ..addAll(setup.amounts.map((a) => a.clamp(0, setup.maximum)));
    selected = home;
    for (var i = 0; i < expand.length; i++) {
      expand[i].set(i == home ? 1 : 0);
      chipPress[i].set(0);
    }
    scroll = BudgetScrubScaleTrack(home * (_K.chip + _K.chipGap));
    final a = amounts.isEmpty ? 0 : amounts[home];
    amount = BudgetScrubScaleTrack(a.toDouble());
    _lastAmount = a.toDouble();
    notch = a ~/ _unit;
    var place = 1;
    for (var k = 0; k < 4; k++) {
      wheels[k] = (a ~/ place).toDouble();
      wheelSpeed[k] = 0;
      presence[k] = k == 0 || a >= place ? 1 : 0;
      place *= 10;
    }
    verdict = _verdictOf(a);
    for (var i = 0; i < verdictShown.length; i++) {
      verdictShown[i].set(i == verdict ? 1 : 0);
      verdictSide[i] = 1;
    }
    _filmStart = auto ? now : null;
    _resumeAt = null;
    _event = 0;
  }

  int _verdictOf(int whole) {
    var v = 0;
    for (var i = 0; i < setup.thresholds.length; i++) {
      if (whole >= setup.thresholds[i]) v = i;
    }
    return v;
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

  bool get moving {
    if (auto || dragging || _resumeAt != null) return true;
    if (!amount.settled(now) ||
        !scroll.settled(now) ||
        !savePress.settled(now) ||
        !tick.settled(now))
      return true;
    for (final t in expand) {
      if (!t.settled(now)) return true;
    }
    for (final t in chipPress) {
      if (!t.settled(now)) return true;
    }
    for (final t in verdictShown) {
      if (!t.settled(now)) return true;
    }
    if (speed != 0) return true;
    final whole = math.max(0, value.round());
    var place = 1;
    for (var k = 0; k < 4; k++) {
      if (wheels[k] != (whole ~/ place) ||
          presence[k] != (k == 0 || whole >= place ? 1 : 0))
        return true;
      place *= 10;
    }
    return false;
  }

  /// Moves the clock on by [dt]: script steps and the resume at their own times, then one frame.
  void advance(double dt) {
    final end = now + dt;
    while (true) {
      final resume = _resumeAt, start = _filmStart;
      final step = start == null ? null : start + _script[_event];
      final due = resume ?? step;
      if (due == null || due > end) break;
      now = due;
      if (resume != null) {
        _resume();
      } else {
        _play(_event);
        _event++;
        if (_event == _script.length) {
          _event = 0;
          _filmStart = _filmStart! + _K.loop;
        }
      }
    }
    now = end;
    _frame(math.min(dt, .1));
  }

  static const _script = [1.0, 2.4, 3.8, 5.1];

  void _play(int event) {
    final far = setup.maximum.toDouble();
    switch (event) {
      case 0:
        _settleGlide(far * .45, .9);
      case 1:
        _settleGlide(far * .8, .8);
      case 2:
        _press((home + 1) % amounts.length);
      case 3:
        _restore();
    }
  }

  void _resume() {
    _resumeAt = null;
    if (dragging || !auto) return;
    _restore();
    _filmStart = now + _K.restart;
    _event = 0;
  }

  void _frame(double dt) {
    final value = this.value;
    if (dt > 0) {
      speed = (value - _lastAmount) / dt * pointsPerUnit;
      _lastAmount = value;
      final whole = math.max(0, value.round());
      final still = reduced;
      var place = 1;
      for (var k = 0; k < 4; k++) {
        final target = (whole ~/ place).toDouble(), gap = target - wheels[k];
        final move = still || gap.abs() < .004
            ? gap
            : gap * (1 - math.exp(-dt / _K.wheelLag));
        wheelSpeed[k] = move / dt;
        wheels[k] += move;
        final wanted = k == 0 || whole >= place ? 1.0 : 0.0;
        presence[k] = still || (wanted - presence[k]).abs() < 1e-4
            ? wanted
            : presence[k] +
                  (wanted - presence[k]) * (1 - math.exp(-dt / _K.wheelLag));
        place *= 10;
      }
      final next = _verdictOf(whole);
      if (next != verdict) {
        // The old title leaves upward, the new one comes up from below.
        verdictSide[verdict] = -1;
        verdictSide[next] = 1;
        if (still) {
          verdictShown[verdict].jump(0, now);
          verdictShown[next].jump(1, now);
        } else {
          verdictShown[verdict].tween(0, _K.verdictTime, Curves.easeOut, now);
          verdictShown[next].tween(1, _K.verdictTime, Curves.easeOut, now);
        }
        verdict = next;
      }
    }
    // A mark has come under the indicator: it twitches.
    final n = (value / _unit).round();
    if (n != notch) {
      notch = n;
      if (!reduced) tick.pulse(.05, .18, now);
      if (byHand) felt++;
    }
  }

  void touch() {
    byHand = true;
    _filmStart = null;
    _resumeAt = auto ? now + _K.resumeAfter : null;
  }

  /// The amount rounded to a mark of the scale.
  int snapped(double value) => math.min(
    math.max(((value / _unit).round() * _unit).toInt(), 0),
    setup.maximum,
  );

  void _settle(double to, void Function(double target) start) {
    if (amounts.isEmpty) return;
    final target = snapped(to);
    if (reduced) {
      amount.jump(target.toDouble(), now);
    } else {
      start(target.toDouble());
    }
    if (target == amounts[selected]) return;
    amounts[selected] = target;
    changes.add((selected, target));
  }

  void _settleGlide(double to, double duration) =>
      _settle(to, (t) => amount.glide(t, duration, now));

  void settleSpring(double to) =>
      _settle(to, (t) => amount.spring(t, _K.snapK, _K.snapC, now));

  /// Keeps where the ruler is heading as the open category's amount.
  void commit() {
    if (amounts.isEmpty) return;
    amounts[selected] = snapped(amount.target);
  }

  /// Opens category [index]: its chip grows into the pill, the row slides, and the ruler runs to its amount.
  void select(int index) {
    if (index < 0 || index >= amounts.length || index == selected) return;
    commit();
    final old = selected;
    selected = index;
    final scrollTo = index * (_K.chip + _K.chipGap),
        to = amounts[index].toDouble();
    if (reduced) {
      expand[old].jump(0, now);
      expand[index].jump(1, now);
      scroll.jump(scrollTo, now);
      amount.jump(to, now);
    } else {
      expand[old].spring(0, _K.chipK, _K.chipC, now);
      expand[index].spring(1, _K.chipK, _K.chipC, now);
      scroll.spring(scrollTo, _K.chipK, _K.chipC, now);
      amount.tween(to, _K.switchTime, budgetScrubSwitch, now);
    }
    changes.add((index, amounts[index]));
  }

  void _press(int index) {
    if (index == selected) return;
    chipPress[index].pulse(.08, .18, now);
    select(index);
  }

  /// Back to the first category with every amount as it began.
  void _restore() {
    byHand = false;
    _press(home);
    amounts
      ..clear()
      ..addAll(setup.amounts.map((a) => a.clamp(0, setup.maximum)));
    amount.tween(
      amounts[home].toDouble(),
      _K.switchTime,
      budgetScrubSwitch,
      now,
    );
  }

  void tapChip(int index) {
    touch();
    chipPress[index].pulse(.08, .18, now);
    select(index);
  }

  void tapSave() {
    touch();
    savePress.pulse(.08, .18, now);
    commit();
    saves.add(List.of(amounts));
  }

  /// Past either end the ruler gives less and less, up to four marks.
  double _rubber(double a) {
    final over = a < 0 ? -a : math.max(0.0, a - setup.maximum);
    if (over <= 0) return a;
    final limit = _unit * 4, give = limit * (1 - 1 / (over / limit + 1));
    return a < 0 ? -give : setup.maximum + give;
  }

  void dragStart() {
    dragging = true;
    _grab = value;
    touch();
  }

  void dragTo(double dx) =>
      amount = BudgetScrubScaleTrack(_rubber(_grab - dx / pointsPerUnit));

  /// The finger lifts with [vx] points a second: a flick carries the ruler on, a slow release snaps.
  void dragEnd(double vx) {
    dragging = false;
    touch();
    final a = value, carry = -vx / pointsPerUnit * _K.carry;
    if (reduced || carry.abs() < setup.step) {
      settleSpring(a);
    } else {
      _settleGlide(a + carry, _K.glideTime);
    }
  }

  /// The self-playing film at loop time [t]: a fresh model played from rest in 1/60 s frames.
  static BudgetScrubScaleModel filmAt(double t, BudgetScrubScaleSetup setup) {
    final m = BudgetScrubScaleModel(setup, auto: true, reduced: false);
    final steps = ((t % _K.loop) * 60).round();
    for (var i = 0; i < steps; i++) {
      m.advance(1 / 60);
    }
    return m;
  }
}

/// `1,600`.
String budgetScrubGrouped(int n) {
  var digits = '$n', out = '';
  while (digits.length > 3) {
    out = ',${digits.substring(digits.length - 3)}$out';
    digits = digits.substring(0, digits.length - 3);
  }
  return digits + out;
}
