import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

typedef _M = PatternLockInputMetrics;
typedef _Timing = PatternLockInputTiming;
typedef _Spring = PatternLockInputSpringStep;

/// The lock's state, stepped once a frame like the RN frame callback, and the touch that drives it.
/// A line-by-line port of the Swift `PatternLockInputEngine`; time comes from [step]'s dt only.
class PatternLockInputEngine {
  PatternLockInputEngine({required this.pattern});

  List<int> pattern;
  bool autoPlay = false;
  bool reducedMotion = false;

  /// Haptics: 0 selection, 1 error, 2 success. Only for the user's own touches.
  void Function(int kind)? onHaptic;
  void Function()? onUnlock;

  double now = 0;
  final selected = <int>[];

  /// When each dot was hit (s, on [now]), or null if it is not in the pattern.
  final hits = List<double?>.filled(9, null);

  /// 0: taking input, 1: showing a wrong pattern, 2: unlocking.
  int stage = 0;
  bool drawing = false;
  Offset finger = Offset.zero;
  final tail = PatternLockInputPoint();
  final snap = PatternLockInputPoint();
  final wrong = PatternLockInputValue(0);
  final right = PatternLockInputValue(0);
  double shake = 0;
  double _shakeAt = -10;
  final lineAlpha = PatternLockInputValue(1);
  final pulse = PatternLockInputValue(0);
  final collapse = PatternLockInputValue(0);
  final lock = PatternLockInputValue(0);
  final open = PatternLockInputValue(0);
  final check = PatternLockInputValue(0);
  final glow = PatternLockInputValue(0);
  final ghostAlpha = PatternLockInputValue(0);
  int? _ghost;
  double clock = 0;
  bool _looping = false;
  double _hold = 0;
  bool? _lastAuto;

  /// The status line, and the one fading out under it.
  PatternLockInputStatus status = PatternLockInputStatus.idle;
  double statusAt = -10;
  PatternLockInputStatus? oldStatus;
  double oldStatusAt = -10;
  bool _touching = false;
  PatternLockInputGrid? grid;

  late final _values = [
    wrong,
    right,
    lineAlpha,
    pulse,
    collapse,
    lock,
    open,
    check,
    glow,
    ghostAlpha,
  ];

  /// Whether a frame would change anything (the clock may sleep otherwise).
  bool get busy {
    if (_lastAuto != autoPlay || _looping && _hold <= 0) return true;
    if (_hold > 0 || drawing || !snap.isZero) return true;
    for (final v in _values) {
      if (v.busy) return true;
    }
    if (now - _shakeAt < _M.shakeTime || now - statusAt < .3) return true;
    for (final h in hits) {
      if (h != null && now - h < 1) return true;
    }
    if (selected.isNotEmpty) {
      final g = grid;
      if (g != null) {
        final d = g.dots[selected.last];
        if ((tail.x - d.dx).abs() + (tail.y - d.dy).abs() > .05 ||
            tail.vx.abs() + tail.vy.abs() > .5)
          return true;
      }
    }
    return false;
  }

  void step(double dt, PatternLockInputGrid grid) {
    this.grid = grid;
    if (_lastAuto != autoPlay) {
      _lastAuto = autoPlay;
      _looping = autoPlay;
      clock = 0;
      _hold = 0;
    }
    dt = _M.clamp(dt, 0, 1 / 30);
    if (dt <= 0) return;
    now += dt;
    _stepValues(dt);

    // autoPlay: a fixed script on a clock, paused for a while by any touch.
    if (_hold > 0) {
      _hold -= dt;
      if (_hold <= 0 && _looping) {
        clock = stage == 0
            ? 0
            : _M.rightAt + (_M.patternZ.length - 1) * _M.segment + 1;
      }
    } else if (_looping) {
      final before = clock;
      final t = (before + dt) % _M.loop;
      clock = t;
      for (var s = 0; s < 2; s++) {
        final at = s == 0 ? _M.wrongAt : _M.rightAt;
        final dots = s == 0 ? _M.patternL : pattern;
        if (dots.length < 2) continue;
        final length = (dots.length - 1) * _M.segment;
        if (_M.passed(before, t, at) && stage == 0) {
          _ghost = s;
          ghostAlpha.animate([const _Timing(1, .14, _M.inOutQuad)], now: now);
          _begin(grid.along(dots, 0), false);
        }
        if (_ghost == s) {
          _move(grid.along(dots, (t - at) / length), false);
          if (t >= at + length + _M.liftAfter) {
            _ghost = null;
            ghostAlpha.animate([const _Timing(0, .18, _M.inOutQuad)], now: now);
            _release(false);
          }
        }
      }
    }

    // The wrong-pattern shake: a struck spring dying away.
    final since = now - _shakeAt;
    shake = since >= 0 && since < _M.shakeTime
        ? _M.shake *
              math.exp(-since * _M.shakeDecay) *
              math.sin(since * _M.shakeHz * math.pi * 2)
        : 0;

    // The open end chases the finger (or, once let go, falls back onto the last dot).
    final last = selected.isEmpty ? null : selected.last;
    final goal = drawing || last == null ? finger : grid.dots[last];
    if (reducedMotion) {
      tail.set(goal.dx, goal.dy);
    } else {
      tail.step(goal.dx, goal.dy, _M.tailStiffness, _M.tailDamping, dt);
    }
    if (!snap.isZero) {
      snap.step(0, 0, _M.snapStiffness, _M.snapDamping, dt);
      if (snap.x.abs() + snap.y.abs() < .05 &&
          snap.vx.abs() + snap.vy.abs() < 1)
        snap.set(0, 0);
    }
  }

  void _stepValues(double dt) {
    final callbacks = <void Function()>[];
    for (final v in _values) {
      final done = v.step(now, dt);
      if (done != null) callbacks.add(done);
    }
    for (final c in callbacks) {
      c();
    }
  }

  void _setStatus(PatternLockInputStatus copy) {
    if (copy == status) return;
    oldStatus = status;
    oldStatusAt = now;
    status = copy;
    statusAt = now;
  }

  void _clearPattern() {
    selected.clear();
    hits.fillRange(0, 9, null);
    lineAlpha.set(1);
    glow.animate([const _Timing(0, .4, _M.inOutQuad)], now: now);
  }

  /// Adds a dot to the pattern, with the dot it jumped over first if it skipped one.
  void _pick(int k, bool user) {
    final grid = this.grid!;
    if (selected.contains(k)) return;
    if (selected.isNotEmpty) {
      final middle = _M.between(selected.last, k);
      if (middle != null && !selected.contains(middle)) {
        selected.add(middle);
        hits[middle] = now - .04;
      }
    }
    selected.add(k);
    hits[k] = now;
    // The line's end snaps from where the finger is onto the dot, and springs home.
    final dot = grid.dots[k];
    if (reducedMotion) {
      snap.set(0, 0);
    } else {
      snap.set(finger.dx - dot.dx, finger.dy - dot.dy);
    }
    glow.animate([
      PatternLockInputTiming(selected.length / 9, .26, _M.out),
    ], now: now);
    if (user) onHaptic?.call(0);
  }

  /// Picks up any dot the finger passes over between two points.
  void _sweep(Offset a, Offset b, bool user) {
    final grid = this.grid!;
    final distance = (b - a).distance;
    if (!distance.isFinite) return;
    final steps = math.max(1, math.min((distance / 6).ceil(), 2000));
    final reach = grid.spacing * _M.hit;
    for (var s = 1; s <= steps; s++) {
      final x = a.dx + (b.dx - a.dx) * s / steps;
      final y = a.dy + (b.dy - a.dy) * s / steps;
      for (var k = 0; k < 9; k++) {
        final d = grid.dots[k];
        final dx = x - d.dx, dy = y - d.dy;
        if (math.sqrt(dx * dx + dy * dy) < reach) _pick(k, user);
      }
    }
  }

  void _fail(bool user) {
    stage = 1;
    wrong.animate([const _Timing(1, .16, _M.inOutQuad)], now: now);
    if (!reducedMotion) _shakeAt = now;
    lineAlpha.animate(
      [const _Timing(0, _M.fadeTime, _M.inOutQuad)],
      delay: _M.wrongHold,
      now: now,
      done: () {
        _clearPattern();
        wrong.animate([const _Timing(0, .24, _M.inOutQuad)], now: now);
        stage = 0;
        _setStatus(PatternLockInputStatus.idle);
      },
    );
    _setStatus(PatternLockInputStatus.wrong);
    if (user) onHaptic?.call(1);
  }

  void _succeed(bool user) {
    stage = 2;
    right.animate([const _Timing(1, .2, _M.inOutQuad)], now: now);
    pulse.animate([
      const _Timing(1, _M.pulseIn, _M.out),
      const _Timing(0, _M.pulseOut, _M.inOutQuad),
    ], now: now);
    if (reducedMotion) {
      collapse.animate(
        [const _Timing(1, .3, _M.inOutQuad)],
        delay: _M.collapseAt,
        now: now,
      );
      lock.animate(
        [const _Timing(1, .3, _M.inOutQuad)],
        delay: _M.lockAt,
        now: now,
      );
      check.animate(
        [const _Timing(1, _M.checkTime, _M.inOutQuad)],
        delay: _M.checkAt,
        now: now,
      );
    } else {
      collapse.animate(
        [_Spring(1, _M.collapseSpring.duration, _M.collapseSpring.ratio)],
        delay: _M.collapseAt,
        now: now,
      );
      lock.animate(
        [_Spring(1, _M.lockSpring.duration, _M.lockSpring.ratio)],
        delay: _M.lockAt,
        now: now,
      );
      open.animate(
        [_Spring(1, _M.openSpring.duration, _M.openSpring.ratio)],
        delay: _M.openAt,
        now: now,
      );
      check.animate(
        [const _Timing(1, _M.checkTime, _M.out)],
        delay: _M.checkAt,
        now: now,
      );
    }
    // Then everything goes back the way it came, and the grid takes input again.
    open.animate(
      [const _Timing(0, .2, _M.inOutQuad)],
      delay: _M.resetAfter,
      now: now,
    );
    check.animate(
      [const _Timing(0, .2, _M.inOutQuad)],
      delay: _M.resetAfter,
      now: now,
    );
    lock.animate(
      [const _Timing(0, .28, _M.inOutQuad)],
      delay: _M.resetAfter,
      now: now,
      done: () {
        _clearPattern();
        right.animate([const _Timing(0, .3, _M.inOutQuad)], now: now);
        if (reducedMotion) {
          collapse.animate([const _Timing(0, .3, _M.inOutQuad)], now: now);
        } else {
          collapse.animate([
            _Spring(0, _M.expandSpring.duration, _M.expandSpring.ratio),
          ], now: now);
        }
        stage = 0;
        _setStatus(PatternLockInputStatus.idle);
      },
    );
    _setStatus(PatternLockInputStatus.right);
    onUnlock?.call();
    if (user) onHaptic?.call(2);
  }

  void _release(bool user) {
    if (!drawing) return;
    drawing = false;
    if (selected.isEmpty) return;
    var same = selected.length == pattern.length;
    for (var i = 0; same && i < selected.length; i++) {
      same = selected[i] == pattern[i];
    }
    if (selected.length >= _M.minDots && same) {
      _succeed(user);
    } else {
      _fail(user);
    }
  }

  void _begin(Offset point, bool user) {
    if (stage != 0) return;
    drawing = true;
    finger = point;
    tail.set(point.dx, point.dy);
    _sweep(point, point, user);
  }

  void _move(Offset point, bool user) {
    if (!drawing) return;
    final from = finger;
    finger = point;
    _sweep(from, point, user);
  }

  void _touched() {
    _hold = _M.userHold;
    if (_ghost != null) {
      // A virtual stroke in progress is dropped.
      _ghost = null;
      ghostAlpha.animate([const _Timing(0, .15, _M.inOutQuad)], now: now);
      if (drawing) {
        drawing = false;
        _clearPattern();
      }
    }
  }

  // Touch (needs [grid] from a first step).

  void touchDown(Offset point) {
    if (grid == null) return;
    _touching = true;
    _touched();
    _begin(point, true);
  }

  void touchMoved(Offset point) {
    if (grid == null) return;
    if (!_touching) touchDown(point);
    _move(point, true);
  }

  void touchEnded() {
    if (!_touching) return;
    _touching = false;
    _release(true);
  }
}
