import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'motion.dart';

typedef _M = MorphOtpInputMetrics;
typedef _Ease = double Function(double);

// MARK: - Animated values

sealed class _Plan {}

class _SpringPlan extends _Plan {
  _SpringPlan(this.target, this.duration, this.ratio);
  final double target, duration, ratio;
}

class _TimingPlan extends _Plan {
  _TimingPlan(this.target, this.duration, this.ease);
  final double target, duration;
  final _Ease ease;
}

sealed class _Running {}

class _SpringRun extends _Running {
  _SpringRun(this.spring);
  final MorphOtpInputSpring spring;
}

class _TimingRun extends _Running {
  _TimingRun(this.target, this.from, this.elapsed, this.duration, this.ease);
  final double target, from, elapsed, duration;
  final _Ease ease;
}

class _DelayRun extends _Running {
  _DelayRun(this.remaining, this.next, this.previous);
  final double remaining;
  final _Plan next;
  final _Running? previous;
}

/// A number moved by springs and timings the way Reanimated moves a shared value: a delayed
/// animation lets the one before it run on during the delay, a sequence runs its steps one after
/// another, and a spring restarted towards the same target carries on. Stepped once a frame.
class MorphOtpInputValue {
  MorphOtpInputValue(this.value);

  double value;
  _Running? _running;
  List<_Plan> _queue = [];

  bool get busy => _running != null;

  static double quadInOut(double t) =>
      t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;

  void set(double next) {
    value = next;
    _running = null;
    _queue = [];
  }

  void spring(double target, double duration, double ratio) {
    _running = _start(_SpringPlan(target, duration, ratio), _running);
    _queue = [];
  }

  void timing(double target, double duration, [_Ease ease = quadInOut]) {
    _running = _start(_TimingPlan(target, duration, ease), _running);
    _queue = [];
  }

  /// Timings run one after another, each from where the last one stopped.
  void sequence(List<(double, double, _Ease)> steps) {
    if (steps.isEmpty) return;
    final first = steps.first;
    _running = _start(_TimingPlan(first.$1, first.$2, first.$3), _running);
    _queue = [for (final s in steps.skip(1)) _TimingPlan(s.$1, s.$2, s.$3)];
  }

  /// A timing that starts after [delay]; until then whatever moved the value keeps moving it.
  void delayedTiming(
    double delay,
    double target,
    double duration, [
    _Ease ease = quadInOut,
  ]) {
    _running = _DelayRun(delay, _TimingPlan(target, duration, ease), _running);
    _queue = [];
  }

  _Running _start(_Plan plan, _Running? previous) {
    switch (plan) {
      case _SpringPlan(:final target, :final duration, :final ratio):
        if (previous is _SpringRun &&
            previous.spring.target == target &&
            previous.spring.duration == duration &&
            previous.spring.ratio == ratio) {
          return previous;
        }
        final carried = previous is _SpringRun ? previous.spring.velocity : 0.0;
        return _SpringRun(
          MorphOtpInputSpring(value, target, carried, duration, ratio),
        );
      case _TimingPlan(:final target, :final duration, :final ease):
        if (previous is _TimingRun && previous.target == target) {
          return _TimingRun(
            target,
            previous.from,
            previous.elapsed,
            duration,
            ease,
          );
        }
        return _TimingRun(target, value, 0, duration, ease);
    }
  }

  void step(double dt) {
    final current = _running;
    if (current == null) return;
    final (next, finished) = _advance(current, dt);
    if (finished) {
      _running = _queue.isEmpty ? null : _start(_queue.removeAt(0), null);
    } else {
      _running = next;
    }
  }

  (_Running?, bool) _advance(_Running r, double dt) {
    switch (r) {
      case _SpringRun(:final spring):
        final done = spring.step(this, dt);
        return (r, done);
      case _TimingRun(
        :final target,
        :final from,
        :final elapsed,
        :final duration,
        :final ease,
      ):
        final t = elapsed + dt;
        if (t >= duration || duration <= 0) {
          value = target;
          return (null, true);
        }
        value = from + (target - from) * ease(t / duration);
        return (_TimingRun(target, from, t, duration, ease), false);
      case _DelayRun(:final remaining, :final next, :final previous):
        final left = remaining - dt;
        if (left <= 0) return (_start(next, previous), false);
        var kept = previous;
        if (previous != null) {
          final (moved, done) = _advance(previous, dt);
          kept = done ? null : moved;
        }
        return (_DelayRun(left, next, kept), false);
    }
  }
}

/// Reanimated's `withSpring` with a duration and damping ratio.
class MorphOtpInputSpring {
  MorphOtpInputSpring(
    double value,
    this.target,
    double velocity,
    this.duration,
    this.ratio,
  ) {
    var v = velocity;
    if ((target > value && v < 0) || (target < value && v > 0)) v = 0;
    this.velocity = v;
    final x0 = value - target;
    final zeta = ratio;
    final settling = duration * 1.5;
    double energy(double x, double v, double k) => .5 * k * x * x + .5 * v * v;
    double difference(double k) {
      final w = math.sqrt(k) * zeta;
      final e = math.exp(-w * settling);
      final xt = (x0 + (v + x0 * w) * settling) * e;
      final vt = (x0 + (v + x0 * w) * settling) * e * -w + (v + x0 * w) * e;
      return energy(xt, vt, k) / energy(x0, v, k) - _threshold;
    }

    // Bisection, as Reanimated solves it.
    var low = 2.220446049250313e-16;
    var high = 2e3;
    final rising = difference(high) >= difference(low);
    var k = (low + high) / 2;
    var left = 100;
    while ((difference(k)).abs() > _threshold * 1e-3 && left > 0) {
      left -= 1;
      if ((difference(k) < 0) == rising) {
        low = k;
      } else {
        high = k;
      }
      k = (low + high) / 2;
    }
    if (!k.isFinite) k = 170;
    _stiffness = k;
    _omega0 = math.sqrt(k);
    _omega1 = zeta < 1 ? _omega0 * math.sqrt(1 - zeta * zeta) : 0;
    _initialEnergy = energy(x0, 0, k);
  }

  static const _threshold = 6e-9;
  final double target, duration, ratio;
  late double velocity;
  late final double _stiffness, _omega0, _omega1, _initialEnergy;

  bool step(MorphOtpInputValue holder, double dt) {
    if (_initialEnergy == 0 || _initialEnergy.isNaN) {
      holder.value = target;
      return true;
    }
    final x0 = holder.value - target;
    final v0 = velocity;
    final zeta = ratio;
    if (zeta < 1) {
      final sin1 = math.sin(_omega1 * dt), cos1 = math.cos(_omega1 * dt);
      final envelope = math.exp(-zeta * _omega0 * dt);
      final frag =
          envelope *
          (sin1 * ((v0 + zeta * _omega0 * x0) / _omega1) + x0 * cos1);
      holder.value = target + frag;
      velocity =
          -zeta * _omega0 * frag +
          envelope * (cos1 * (v0 + zeta * _omega0 * x0) - _omega1 * x0 * sin1);
    } else {
      final envelope = math.exp(-_omega0 * dt);
      holder.value = target + envelope * (x0 + (v0 + _omega0 * x0) * dt);
      velocity =
          envelope * -_omega0 * (x0 + (v0 + _omega0 * x0) * dt) +
          envelope * (v0 + _omega0 * x0);
    }
    final d = target - holder.value;
    final now = .5 * _stiffness * d * d + .5 * velocity * velocity;
    if (now / _initialEnergy <= _threshold) {
      holder.value = target;
      velocity = 0;
      return true;
    }
    return false;
  }
}

// MARK: - Engine

enum MorphOtpInputPhase { idle, error, success }

/// One cell's moving parts: its focus outline collapsing into the caret (`focus`), the mint outline
/// lighting up (`lit`), the caret fading once the cell lets it go (`leave`), its fill, and its
/// digit rolling in or out (`roll`: 0 below, 1 in place, 2 dropped out).
class MorphOtpInputCell {
  final focus = MorphOtpInputValue(0);
  final lit = MorphOtpInputValue(0);
  final leave = MorphOtpInputValue(1);
  final fill = MorphOtpInputValue(0);
  final roll = MorphOtpInputValue(2);

  /// The last digit shown, kept while it drops out of an emptied cell.
  String glyph = ' ';
  bool active = false, filled = false;

  late final values = [focus, lit, leave, fill, roll];
}

class _Timer {
  _Timer(this.at, this.run);
  final double at;
  final void Function() run;
}

/// The controller: typing, checking, the error and success sequences and the script, stepped once
/// a frame (a line-by-line port of the Swift engine).
class MorphOtpInputEngine {
  MorphOtpInputEngine(String source)
    : code = '${source.replaceAll(RegExp(r'[^0-9]'), '')}000000'.substring(
        0,
        _M.length,
      );

  /// The six digits that can actually match.
  final String code;
  bool reduced = false;

  /// No haptics or callbacks: the silent loop a preview or the first frame is built from.
  bool silent = false;
  void Function()? onVerified;

  double now = 0;
  String value = '';
  List<String> shown = List.filled(_M.length, '');
  MorphOtpInputPhase phase = MorphOtpInputPhase.idle;
  double resendFrom = 0;

  /// The moment the script last started a loop: the caret breathes from there, so the loop's
  /// first and last frames match.
  double loopOrigin = 0;

  /// Bumped to ask the hidden field to take or drop the keyboard.
  int focusId = 0;
  bool focusWanted = false;

  double shake = 0;
  double _shakeAt = -1;
  final merge = MorphOtpInputValue(0);
  final check = MorphOtpInputValue(0);
  final burst = MorphOtpInputValue(0);
  final errorAmt = MorphOtpInputValue(0);
  final idleShown = MorphOtpInputValue(1);
  final errorShown = MorphOtpInputValue(0);
  final successShown = MorphOtpInputValue(0);
  final cells = [for (var i = 0; i < _M.length; i++) MorphOtpInputCell()];
  late final _values = [
    merge,
    check,
    burst,
    errorAmt,
    idleShown,
    errorShown,
    successShown,
  ];

  bool playing = false;
  bool _byScript = false;

  /// The hidden field holds the keyboard.
  bool fieldFocused = false;
  final _timers = <_Timer>[];
  final _script = <_Timer>[];

  /// Something is moving or waiting to happen.
  bool get busy =>
      _shakeAt != -1 ||
      _timers.isNotEmpty ||
      _script.isNotEmpty ||
      _values.any((v) => v.busy) ||
      cells.any((c) => c.values.any((v) => v.busy));

  void step(double dt, {required bool autoPlay}) {
    if (autoPlay != playing) {
      playing = autoPlay;
      if (autoPlay) {
        _runScript();
      } else {
        _script.clear();
      }
    }
    now += math.min(math.max(dt, 0), .064);
    _advance(math.min(math.max(dt, 0), .064));
  }

  /// One frame of exactly 1/60 s with the clock counted in frames, so a replay lands on the same
  /// moments every loop.
  int _frames = 0;
  void stepFrame({required bool autoPlay}) {
    if (autoPlay != playing) {
      playing = autoPlay;
      if (autoPlay) {
        _runScript();
      } else {
        _script.clear();
      }
    }
    _frames++;
    now = _frames / 60;
    _advance(1 / 60);
  }

  void _advance(double dt) {
    // A shake asked for between frames starts on this one.
    if (_shakeAt == -2) _shakeAt = now;
    if (_shakeAt >= 0) {
      final k = now - _shakeAt;
      if (k > _M.shakeLength) {
        _shakeAt = -1;
        shake = 0;
      } else {
        shake =
            _M.shakeAmplitude *
            math.exp(-k / _M.shakeDecay) *
            math.sin(2 * math.pi * _M.shakeFrequency * k);
      }
    }
    for (final v in _values) {
      v.step(dt);
    }
    for (final cell in cells) {
      for (final v in cell.values) {
        v.step(dt);
      }
    }
    // Timers fire after the values moved, so what they start is first drawn at rest.
    _fire(_timers);
    _fire(_script);
  }

  void _fire(List<_Timer> list) {
    while (true) {
      var index = -1;
      for (var i = 0; i < list.length; i++) {
        if (index < 0 || list[i].at < list[index].at) index = i;
      }
      if (index < 0 || list[index].at > now) return;
      list.removeAt(index).run();
    }
  }

  void _later(double seconds, void Function() run) =>
      _timers.add(_Timer(now + seconds, run));

  // MARK: State that renders

  void _sync() {
    final activeIndex = math.min(value.length, _M.length - 1);
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      final digit = shown[i];
      final filled = digit.isNotEmpty;
      final active =
          phase == MorphOtpInputPhase.idle &&
          i == activeIndex &&
          value.length < _M.length;
      if (active != cell.active) {
        cell.active = active;
        if (active) {
          cell.focus.set(0);
          cell.leave.set(0);
          cell.lit.timing(1, reduced ? .16 : _M.focusIn);
          if (reduced) {
            cell.focus.set(1);
          } else {
            cell.focus.spring(1, _M.focusDuration, _M.focusRatio);
          }
        } else {
          cell.lit.timing(0, _M.caretLeave);
          cell.leave.timing(1, _M.caretLeave, morphOtpInputEaseOut);
        }
      }
      if (filled && digit != cell.glyph) cell.glyph = digit;
      if (filled != cell.filled) {
        cell.filled = filled;
        cell.fill.timing(filled ? 1 : 0, .18);
        if (filled) {
          cell.roll.set(0);
          cell.roll.timing(
            1,
            reduced ? .2 : _M.rollInTime,
            morphOtpInputEaseOut,
          );
        } else {
          cell.roll.timing(2, _M.rollOutTime, morphOtpInputEaseOut);
        }
      }
    }
  }

  void _setPhase(MorphOtpInputPhase p) {
    phase = p;
    idleShown.timing(p == MorphOtpInputPhase.idle ? 1 : 0, .22);
    errorShown.timing(p == MorphOtpInputPhase.error ? 1 : 0, .22);
    successShown.timing(p == MorphOtpInputPhase.success ? 1 : 0, .22);
    _sync();
  }

  void _fail(bool user) {
    _setPhase(MorphOtpInputPhase.error);
    errorAmt.timing(1, .12);
    if (!reduced) _shakeAt = -2;
    if (user && !silent) HapticFeedback.heavyImpact();
    _later(_M.errorHold, () {
      // Digits drop out last to first while the red drains away.
      value = '';
      errorAmt.timing(0, .32);
      _sync();
      for (var i = _M.length - 1; i >= 0; i--) {
        _later((_M.length - 1 - i) * _M.clearStagger, () {
          shown[i] = '';
          _sync();
        });
      }
      _later(
        _M.length * _M.clearStagger + .12,
        () => _setPhase(MorphOtpInputPhase.idle),
      );
    });
  }

  void _succeed(bool user) {
    _setPhase(MorphOtpInputPhase.success);
    focusId++;
    focusWanted = false;
    if (reduced) {
      merge.timing(2, .32);
      check.delayedTiming(.24, 1, .26);
    } else {
      merge.sequence([
        (1, _M.mergeTime, morphOtpInputEaseInOut),
        (2, _M.circleTime, morphOtpInputEaseInOut),
      ]);
      check.delayedTiming(_M.checkAt, 1, _M.checkTime, morphOtpInputEaseOut);
      burst.set(0);
      burst.delayedTiming(_M.checkAt, 1, _M.burstTime, (t) => t);
    }
    // The success haptic lands with the check, as the ring leaves.
    _later(reduced ? .24 : _M.checkAt, () {
      if (silent) return;
      if (user) HapticFeedback.mediumImpact();
      onVerified?.call();
    });
  }

  void _verify(bool user) => value == code ? _succeed(user) : _fail(user);

  /// Takes the field's text (typed, pasted or filled from a message) as the new code.
  void _enter(String text, {required bool user}) {
    if (phase != MorphOtpInputPhase.idle) return;
    var next = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (next.length > _M.length) next = next.substring(0, _M.length);
    if (next == value) return;
    value = next;
    _byScript = !user;
    shown = [
      for (var i = 0; i < _M.length; i++) i < next.length ? next[i] : '',
    ];
    _sync();
    if (next.length == _M.length) _later(_M.checkDelay, () => _verify(user));
  }

  /// Back to an empty row: the circle opens back out into six cells.
  void _reset() {
    _timers.clear();
    value = '';
    shown = List.filled(_M.length, '');
    errorAmt.timing(0, .2);
    check.timing(0, .16);
    burst.set(0);
    merge.timing(0, reduced ? .3 : _M.unmergeTime, morphOtpInputEaseInOut);
    resendFrom = now;
    _setPhase(MorphOtpInputPhase.idle);
  }

  // MARK: Script

  void _typeCode(String digits, double at) {
    for (var i = 0; i < digits.length; i++) {
      final digit = digits[i];
      _script.add(
        _Timer(
          now + at + i * _M.typeStep,
          () => _enter(value + digit, user: false),
        ),
      );
    }
  }

  void _runScript() {
    _script.clear();
    loopOrigin = now;
    // A wrong code that differs from the right one in two places.
    final c = code;
    var wrong = code;
    if (c.length == _M.length) {
      wrong = c.substring(0, 3) + c[4] + c[3] + c[5];
    }
    _typeCode(
      wrong == code ? code.split('').reversed.join() : wrong,
      _M.wrongAt,
    );
    _typeCode(code, _M.rightAt);
    _script
      ..add(_Timer(now + _M.resetAt, _reset))
      ..add(_Timer(now + _M.loop, _runScript));
  }

  /// A touch pauses the script; returns whether it cleared a code the demo was half way through.
  bool _touched() {
    if (!playing) return false;
    _script.clear();
    var cleared = false;
    if (_byScript && phase == MorphOtpInputPhase.idle && value.isNotEmpty) {
      _timers.clear();
      value = '';
      _byScript = false;
      shown = List.filled(_M.length, '');
      _sync();
      cleared = true;
    }
    _script.add(_Timer(now + _M.userHold, _resume));
    return cleared;
  }

  /// The demo waits while the keyboard is up.
  void _resume() {
    if (fieldFocused) {
      _script.add(_Timer(now + _M.userHold, _resume));
      return;
    }
    _reset();
    _script.add(_Timer(now + _M.unmergeTime + .3, _runScript));
  }

  // MARK: Input

  /// The hidden field's text changed; returns the text it should show.
  String type(String text) {
    final before = value;
    final cleared = _touched();
    _enter(
      cleared && text.length >= before.length
          ? text.substring(before.length)
          : text,
      user: true,
    );
    return value;
  }

  void tapRow() {
    _touched();
    if (phase == MorphOtpInputPhase.success) {
      _reset();
      return;
    }
    if (!silent) HapticFeedback.selectionClick();
    focusId++;
    focusWanted = true;
  }

  void resend() {
    _touched();
    if (!silent) HapticFeedback.selectionClick();
    resendFrom = now;
  }

  /// Seconds left before the code can be sent again.
  double get resendLeft =>
      math.max(0, _M.resendSeconds - (math.max(0, now - resendFrom)).floor());
}
