import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

typedef _M = PillRiseMotion;
typedef _J = PillRiseJars;

/// Swift's `PillRiseSplashEngine`: the splash's state, stepped once a frame like the RN frame
/// callback, and the touches that drive it. Haptics and the button's callback come back as flags.
class PillRiseEngine {
  final s = PillRiseValue(0);
  final board = PillRiseValue(0);
  final exit = PillRiseValue(0);
  final logoIn = PillRiseValue(1);
  final press = PillRiseValue(0);

  /// 0 splash, 1 opening or board, 2 on the way back.
  int phase = 0;

  /// Seconds since the block appeared (drives the floating and the coins), and the autoplay clock.
  double time = 0, clock = 0, hold = 0;
  bool looping = false, reduced = false;
  bool _started = false, _lastAuto = false;
  final coins = List.generate(_J.coinSlots, (_) => PillRiseCoin());
  int _nextSlot = 0;
  final offsetX = [0.0, 0.0, 0.0], offsetY = [0.0, 0.0, 0.0];
  final speedX = [0.0, 0.0, 0.0], speedY = [0.0, 0.0, 0.0];
  final landed = [-100.0, -100.0, -100.0];
  late PillRiseLayout layout;

  // The touch under way.
  bool touching = false, _panning = false, onCta = false;
  int _panMode = 0, grabbed = -1;
  double _grabS = 0, _grabX = 0, _grabY = 0;

  /// Set when a haptic is due / the button was pressed by a finger; the widget clears them.
  int haptics = 0;
  int getStarted = 0;

  /// Configures autoplay and reduced motion; restarts the script when they change (Swift's `step`).
  void configure({required bool autoPlay, required bool reducedMotion}) {
    final auto = autoPlay && !reducedMotion;
    reduced = reducedMotion;
    if (!_started || auto != _lastAuto) {
      _started = true;
      _lastAuto = auto;
      looping = auto;
      clock = 0;
      hold = 0;
      if (!auto) _peek(.7);
    }
  }

  /// Whether a frame changes anything (the floating and the nudge never rest unless reduced).
  bool get busy =>
      !_started ||
      looping ||
      hold > 0 ||
      touching ||
      s.isAnimating ||
      board.isAnimating ||
      exit.isAnimating ||
      logoIn.isAnimating ||
      press.isAnimating ||
      _jarsMoving ||
      coins.any((c) => time - c.t0 < 2) ||
      landed.any((l) => time - l < 1.4);

  bool get _jarsMoving {
    for (var i = 0; i < 3; i++) {
      if (offsetX[i].abs() +
              offsetY[i].abs() +
              speedX[i].abs() +
              speedY[i].abs() >=
          .05)
        return true;
    }
    return false;
  }

  void advance(double dt) {
    final before = time;
    final now = before + dt;
    time = now;

    final callbacks = <void Function()>[];
    for (final v in [s, board, exit, logoIn, press]) {
      final c = v.step(dt, now);
      if (c != null) callbacks.add(c);
    }
    for (final c in callbacks) {
      c();
    }

    final jars = layout.jars;
    for (final coin in coins) {
      if (coin.t0 < 0 || coin.jar >= jars.length) continue;
      final at = coin.t0 + _J.landingTime(jars[coin.jar].drop);
      if (before < at && now >= at) {
        landed[coin.jar] = at;
        if (coin.user) haptics++;
      }
    }

    for (var i = 0; i < 3; i++) {
      if (i == grabbed) continue;
      if (offsetX[i].abs() +
              offsetY[i].abs() +
              speedX[i].abs() +
              speedY[i].abs() <
          .05)
        continue;
      speedX[i] += (-_M.jarK * offsetX[i] - _M.jarC * speedX[i]) * dt;
      speedY[i] += (-_M.jarK * offsetY[i] - _M.jarC * speedY[i]) * dt;
      offsetX[i] += speedX[i] * dt;
      offsetY[i] += speedY[i] * dt;
    }

    if (hold > 0) {
      hold -= dt;
      if (hold <= 0 && looping) {
        clock = phase == 0
            ? _M.resumeSplash
            : (phase == 1 ? _M.resumeBoard : _M.exitAt + .01);
      }
      return;
    }
    if (!looping) return;
    final t0 = clock;
    final t = (t0 + dt) % _M.loop;
    clock = t;
    bool passed(double at) =>
        (t0 < at && t >= at) || (t < t0 && (at > t0 || at <= t));
    if (passed(_M.peekAt)) _peek(0);
    if (passed(_M.riseAt)) _commit(user: false, velocity: 0);
    for (var i = 0; i < _M.coinAt.length; i++) {
      if (passed(_M.coinAt[i]) && phase == 1 && board.value > .9)
        _drop(_M.coinJar[i], user: false);
    }
    if (passed(_M.pressAt) && phase == 1) {
      press.timing(
        1,
        duration: .11,
        now: now,
        curve: _M.standard,
        then: () =>
            press.timing(0, duration: .2, now: time, curve: _M.standard),
      );
    }
    if (passed(_M.exitAt)) _leave(user: false);
  }

  void _peek(double delay) {
    if (phase != 0) return;
    s.timing(
      _M.peek,
      duration: reduced ? 0 : _M.peekTime,
      delay: delay,
      now: time,
      curve: _M.easeOut,
    );
  }

  void _startBoard() {
    board.timing(
      1,
      duration: reduced ? .5 : _M.boardTime,
      delay: _M.boardDelay,
      now: time,
      curve: _M.linear,
    );
  }

  void _commit({required bool user, required double velocity}) {
    if (phase != 0) return;
    phase = 1;
    if (user) haptics++;
    if (reduced) {
      s.timing(
        1,
        duration: .42,
        now: time,
        curve: _M.standard,
        then: _startBoard,
      );
    } else if (user) {
      s.spring(
        1,
        velocity: velocity,
        duration: 1.3,
        dampingRatio: 1,
        clamp: true,
        then: _startBoard,
      );
    } else {
      s.timing(
        1,
        duration: _M.riseTime,
        now: time,
        curve: _M.riseEase,
        then: _startBoard,
      );
    }
  }

  void _reset() {
    s.set(0);
    board.set(0);
    exit.set(0);
    phase = 0;
    for (final c in coins) {
      c.t0 = -100;
      c.jar = 0;
      c.dx = 0;
      c.user = false;
    }
    for (var i = 0; i < 3; i++) {
      offsetX[i] = offsetY[i] = speedX[i] = speedY[i] = 0;
    }
    logoIn.set(0);
    logoIn.timing(1, duration: _M.logoTime, now: time, curve: _M.easeOut);
    if (!looping || hold > 0) _peek(_M.logoTime + .4);
  }

  void _leave({required bool user}) {
    if (phase != 1 || board.value < .9) return;
    phase = 2;
    if (user) {
      haptics++;
      getStarted++;
    }
    exit.timing(
      1,
      duration: reduced ? .3 : _M.exitTime,
      now: time,
      curve: reduced ? _M.standard : _M.exitEase,
      then: _reset,
    );
  }

  void _drop(int jar, {required bool user}) {
    final slot = _nextSlot;
    _nextSlot = (slot + 1) % _J.coinSlots;
    coins[slot]
      ..t0 = time
      ..jar = jar
      ..dx = _M.coinDX[slot]
      ..user = user;
  }

  int _jarAt(Offset point, double reach) {
    var best = -1;
    var bestD = reach;
    final jars = layout.jars;
    for (var i = 0; i < jars.length; i++) {
      final d =
          (point - Offset(jars[i].x + offsetX[i], jars[i].mid + offsetY[i]))
              .distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  // MARK: touches. One recogniser stands in for a pan (after 6 pt of travel) and a tap.

  Offset _startAt = Offset.zero;

  void touchDown(Offset at) {
    touching = true;
    _startAt = at;
    _panning = false;
    _panMode = 0;
    onCta = phase == 1 && layout.ctaRect.contains(at);
    if (onCta) press.timing(1, duration: .11, now: time, curve: _M.standard);
  }

  void touchMove(Offset at, Offset velocity) {
    if (!touching) return;
    final translation = at - _startAt;
    if (!_panning && translation.distance >= _M.dragSlop) {
      _panning = true;
      _panStart(at);
    }
    if (_panning) _panUpdate(translation, velocity);
  }

  /// [held] is the touch's length in seconds; [lost] when the system cancelled it.
  void touchUp(Offset at, Offset velocity, double held, {bool lost = false}) {
    if (!touching) return;
    if (_panning) {
      _panEnd(lost ? Offset.zero : velocity);
    } else if (lost) {
      // A tap never happened.
    } else if (onCta) {
      if (held <= _M.ctaTapMax) {
        hold = _M.userHold;
        _leave(user: true);
      }
    } else if (held <= _M.tapMax) {
      _tap(at);
    }
    if (onCta) press.timing(0, duration: .18, now: time, curve: _M.standard);
    touching = false;
    _panning = false;
    _panMode = 0;
    grabbed = -1;
    onCta = false;
  }

  void _panStart(Offset at) {
    hold = _M.userHold;
    if (onCta) {
      onCta = false;
      press.timing(0, duration: .18, now: time, curve: _M.standard);
    }
    if (phase == 0 && !reduced) {
      s.stop();
      _grabS = s.value;
      _panMode = 1;
    } else if (phase == 1 && board.value > .9) {
      final j = _jarAt(at, _M.jarGrab * layout.k + 20);
      if (j < 0) return;
      grabbed = j;
      _grabX = offsetX[j];
      _grabY = offsetY[j];
      _panMode = 2;
    }
  }

  void _panUpdate(Offset translation, Offset velocity) {
    if (_panMode == 1) {
      final raw = _grabS - translation.dy / (layout.height * _M.dragSpan);
      s.set(
        raw < _M.peek
            ? _M.peek - _M.rubber(_M.peek - raw, 0) * .35
            : math.min(raw, .97),
      );
    } else if (_panMode == 2 && grabbed >= 0) {
      final j = grabbed;
      offsetX[j] = _M.rubber(_grabX + translation.dx, _M.rubberLimit);
      offsetY[j] = _M.rubber(_grabY + translation.dy, _M.rubberLimit);
      speedX[j] = velocity.dx;
    }
  }

  void _panEnd(Offset fling) {
    if (_panMode == 1) {
      final velocity = -fling.dy / (layout.height * _M.dragSpan);
      if (s.value + velocity * _M.throwTime > _M.commitAt) {
        _commit(user: true, velocity: velocity);
      } else {
        s.spring(_M.peek, velocity: velocity, duration: .45, dampingRatio: .8);
      }
    } else if (_panMode == 2 && grabbed >= 0) {
      speedX[grabbed] = fling.dx;
      speedY[grabbed] = fling.dy;
    }
  }

  void _tap(Offset at) {
    hold = _M.userHold;
    if (phase == 0) {
      _commit(user: true, velocity: 0);
    } else if (phase == 1 &&
        board.value > .9 &&
        at.dy > layout.stageTop &&
        at.dy < layout.stageBottom) {
      final j = _jarAt(at, 1000);
      if (j >= 0) _drop(j, user: true);
    }
  }

  /// The accessibility action: open the board from the splash, or press the button on it.
  void primaryAction() {
    if (phase == 0) {
      hold = _M.userHold;
      _commit(user: true, velocity: 0);
    } else if (phase == 1) {
      hold = _M.userHold;
      _leave(user: true);
    }
  }
}
