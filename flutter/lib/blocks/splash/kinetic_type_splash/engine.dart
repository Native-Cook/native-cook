import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'motion.dart';

typedef _M = KineticTypeSplashMetrics;

/// A number driven like a Reanimated shared value by a (delayed) timing, stepped by the block's
/// clock; a finished timing hands back its callback, an interrupted one never calls it.
class KineticTypeSplashValue {
  KineticTypeSplashValue(this.value);
  double value;
  double? _from;
  double _to = 0, _start = 0, _duration = 0;
  double Function(double) _curve = _M.linear;
  bool running = false;
  void Function()? _done;

  void set(double v) {
    value = v;
    running = false;
    _done = null;
  }

  void timing(
    double target,
    double duration,
    double now, {
    double delay = 0,
    double Function(double) curve = _M.linear,
    void Function()? then,
  }) {
    _from = delay > 0 ? null : value;
    _to = target;
    _start = now + delay;
    _duration = duration;
    _curve = curve;
    running = true;
    _done = then;
  }

  void Function()? step(double now) {
    if (!running || now < _start) return null;
    final origin = _from ?? value;
    _from = origin;
    final p = _duration <= 0
        ? 1.0
        : ((now - _start) / _duration).clamp(0.0, 1.0);
    value = origin + (_to - origin) * _curve(p);
    if (p < 1) return null;
    running = false;
    final callback = _done;
    _done = null;
    return callback;
  }
}

/// The splash's state, stepped once a frame like the RN frame callback (Swift
/// `KineticTypeSplashEngine`), and the touches that drive it.
class KineticTypeSplashEngine {
  KineticTypeSplashEngine({this.haptics = true});

  /// Off for the silent replays a still frame is made from.
  final bool haptics;

  // Seconds into the lines' entrance and exit, the reel (in words), the reveal's steps, the way out.
  final intro = KineticTypeSplashValue(0);
  final outro = KineticTypeSplashValue(0);
  double reel = 0;
  final cols = List.filled(_M.columns, 0.0);
  final _colVel = List.filled(_M.columns, 0.0);
  final fill = KineticTypeSplashValue(0);
  final zoom = KineticTypeSplashValue(0);
  final finale = KineticTypeSplashValue(0);
  final exit = KineticTypeSplashValue(0);
  final press = KineticTypeSplashValue(0);
  late final _values = [intro, outro, fill, zoom, finale, exit, press];

  /// 0 lines, 1 rolling, 2 revealing, 3 welcome, 4 leaving.
  int stage = 0;
  bool dragging = false;
  double _dragFrom = 0;
  double time = 0;
  double clock = 0;
  bool looping = false;
  double hold = 0;
  int _lastWhole = 0;

  bool? _auto;
  bool reduced = false;
  int words = 3;
  double windowHeight = 100;
  double ctaTop = 0;
  void Function()? onGetStarted;

  bool _touching = false, _panning = false;

  int get _last => words - 1;

  /// Whether a frame still changes anything.
  bool get busy {
    if (_auto == null || looping || hold > 0 || dragging) return true;
    for (final v in _values) {
      if (v.running) return true;
    }
    for (var j = 0; j < cols.length; j++) {
      if ((cols[j] - reel).abs() > 1e-4 || _colVel[j].abs() > 1e-3) return true;
    }
    return false;
  }

  /// Takes the block's settings; a change of autoplay restarts the script (Swift `step(to:)`).
  void configure({
    required bool autoPlay,
    required bool reducedMotion,
    required int words,
    required double windowHeight,
    required double ctaTop,
  }) {
    reduced = reducedMotion;
    this.words = words;
    this.windowHeight = windowHeight;
    this.ctaTop = ctaTop;
    final auto = autoPlay && !reducedMotion;
    if (_auto != auto) {
      _auto = auto;
      looping = auto;
      clock = 0;
      hold = 0;
      if (!auto) _startIntro(_M.introAt, fast: false);
    }
  }

  void advance(double dt) {
    time += dt;
    final now = time;
    List<void Function()>? callbacks;
    for (final v in _values) {
      final c = v.step(now);
      if (c != null) (callbacks ??= []).add(c);
    }
    callbacks?.forEach((c) => c());

    // The reel's columns: the first chases the reel (or sits under the finger), the rest chase it.
    if (!reel.isFinite) reel = 0;
    final target = reel;
    final steps = math.max(1, (dt / _M.maxStep).ceil());
    final h = dt / steps;
    for (var j = 0; j < cols.length; j++) {
      if (reduced) {
        cols[j] += (target - cols[j]) * math.min(1.0, dt * 14);
        if ((cols[j] - target).abs() < 1e-4) cols[j] = target;
        _colVel[j] = 0;
        continue;
      }
      if (j == 0 && dragging) {
        _colVel[0] = (target - cols[0]) / dt;
        cols[0] = target;
        continue;
      }
      final lead = j == 0 ? target : cols[j - 1];
      final k = j == 0 ? _M.leadK : _M.chainK;
      final damp = j == 0 ? _M.leadC : _M.chainC;
      for (var s = 0; s < steps; s++) {
        _colVel[j] += (k * (lead - cols[j]) - damp * _colVel[j]) * h;
        cols[j] += _colVel[j] * h;
      }
      if (!cols[j].isFinite || !_colVel[j].isFinite) {
        cols[j] = target;
        _colVel[j] = 0;
      }
      // Settled to well under a hundredth of a point: rest exactly, so still frames repeat.
      if ((cols[j] - lead).abs() < 1e-5 &&
          _colVel[j].abs() < 1e-4 &&
          lead == target) {
        cols[j] = target;
        _colVel[j] = 0;
      }
    }
    // A tick each time a word reaches the window under the finger.
    final whole = cols[0].isFinite ? cols[0].round() : _lastWhole;
    if (whole != _lastWhole && dragging && haptics)
      HapticFeedback.selectionClick();
    _lastWhole = whole;

    if (hold > 0) {
      hold -= dt;
      if (hold <= 0 && looping) {
        clock = stage <= 1
            ? (intro.value > 0 ? _M.introEnd + _M.introAt - .2 : 0)
            : stage <= 3
            ? _M.pressAt - .5
            : _M.exitAt + .01;
      }
      return;
    }
    if (!looping) return;
    final t0 = clock;
    final t = (t0 + dt) % _M.loop;
    clock = t;
    bool passed(double at) =>
        (t0 < at && t >= at) || (t < t0 && (at > t0 || at <= t));
    if (passed(_M.introAt) && stage == 0 && intro.value == 0) {
      _startIntro(0, fast: false);
    }
    for (final at in _M.rollAt) {
      if (passed(at) && stage <= 1 && reel < _last) {
        _roll(reel.roundToDouble() + 1);
      }
    }
    if (passed(_M.revealAt)) _reveal(0);
    if (passed(_M.pressAt) && stage == 3) _pulse(.11, .2);
    if (passed(_M.exitAt)) _leave(user: false);
  }

  // MARK: moves

  void _startIntro(double delay, {required bool fast}) {
    final left = math.max(0.0, _M.introEnd - intro.value);
    intro.timing(_M.introEnd, fast ? .26 : left, time, delay: delay);
  }

  void _roll(double word) {
    if (stage > 1) return;
    stage = 1;
    reel = word.clamp(0.0, _last.toDouble());
  }

  void _reveal(double delay) {
    if (stage > 1) return;
    stage = 2;
    reel = _last.toDouble();
    fill.timing(1, _M.fillTime, time, delay: delay);
    outro.timing(_M.outEnd, _M.outEnd, time, delay: delay);
    zoom.timing(
      1,
      reduced ? .5 : _M.zoomTime,
      time,
      delay: delay + _M.fillTime + .2,
      then: () {
        stage = 3;
        finale.timing(1, _M.finalTime, time);
      },
    );
  }

  void _reset() {
    intro.set(0);
    outro.set(0);
    reel = 0;
    cols.fillRange(0, cols.length, 0);
    _colVel.fillRange(0, _colVel.length, 0);
    fill.set(0);
    zoom.set(0);
    finale.set(0);
    exit.set(0);
    stage = 0;
    if (!looping || hold > 0) _startIntro(.4, fast: false);
  }

  void _leave({required bool user}) {
    if (stage != 3 || finale.value < .9) return;
    stage = 4;
    if (user) {
      if (haptics) HapticFeedback.lightImpact();
      onGetStarted?.call();
    }
    exit.timing(
      1,
      reduced ? .35 : _M.exitTime,
      time,
      curve: _M.easeInOut,
      then: _reset,
    );
  }

  /// The button scales down and back, like `withSequence` of two timings.
  void _pulse(double down, double up) {
    press.timing(
      1,
      down,
      time,
      curve: _M.standard,
      then: () => press.timing(0, up, time, curve: _M.standard),
    );
  }

  // MARK: touches

  // One recogniser stands in for the race of a vertical pan (after 8 pt up or down) and a tap (a
  // touch lifted within 400 ms that never travelled that far).

  void touchDown() {
    _touching = true;
    _panning = false;
  }

  void touchChanged(double dy) {
    if (!_touching) return;
    if (!_panning && dy.abs() >= _M.dragSlop) {
      _panning = true;
      _panStart();
    }
    if (_panning && dragging) {
      final raw = _dragFrom - dy / windowHeight;
      // Past the first or last word the reel gives less and less.
      final over = raw < 0 ? raw : (raw > _last ? raw - _last : 0.0);
      reel = raw - over + over / (1 + over.abs() * 2.5);
    }
  }

  void touchEnded(double y, double velocityY, double held) {
    if (!_touching) return;
    if (_panning) {
      if (dragging) {
        dragging = false;
        final speed = -velocityY / windowHeight;
        _colVel[0] = speed;
        final to = (reel + speed * _M.throwTime).roundToDouble().clamp(
          0.0,
          _last.toDouble(),
        );
        reel = to;
        if (to.toInt() == _last) _reveal(.7);
      }
    } else if (held <= _M.tapMax) {
      _tap(y);
    }
    dragging = false;
    _touching = false;
    _panning = false;
  }

  /// A touch the system cancelled: the reel is let go where it is.
  void touchLost() {
    if (!_touching) return;
    dragging = false;
    _touching = false;
    _panning = false;
  }

  void _panStart() {
    hold = _M.userHold;
    if (stage > 1 || intro.value < _M.introEnd - .3 || reduced) return;
    stage = 1;
    _dragFrom = cols[0];
    dragging = true;
  }

  void _tap(double y) {
    hold = _M.userHold;
    if (stage <= 1 && intro.value < _M.introEnd - .05) {
      _startIntro(0, fast: true);
      if (haptics) HapticFeedback.selectionClick();
    } else if (stage <= 1 && reel < _last) {
      _roll(reel.roundToDouble() + 1);
      if (haptics) HapticFeedback.selectionClick();
    } else if (stage <= 1) {
      _reveal(0);
      if (haptics) HapticFeedback.selectionClick();
    } else if (stage == 3 && y > ctaTop - 8 && y < ctaTop + 64) {
      _pulse(.09, .18);
      _leave(user: true);
    }
  }
}
