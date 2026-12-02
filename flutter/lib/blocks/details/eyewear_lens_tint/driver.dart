import 'dart:math' as math;

import 'motion.dart';

typedef _M = EyewearLensTintMotion;

/// Owns the loop and touch state (the reference's `EyewearLensTintDriver`), stepped by the ticker.
class EyewearLensTintDriver {
  EyewearLensTintDriver({required this.autoRequested, required this.reduced})
    : running = autoRequested,
      _autoMode = autoRequested;

  final bool autoRequested, reduced;
  final frame = EltFrame();
  bool running;

  double _now = 0, _autoStart = 0, _lastTouch = -100;
  bool _autoMode, _resumeAsked = false, _dragging = false;
  bool _pouring = false;
  double _pourStart = -1, _pourDuration = _M.pourSeconds;
  bool _glareAnimation = false;
  double _glareStart = 0, _glareFrom = 0;
  EltSpring? _glareSpring, _xSpring, _ySpring;
  bool _returnCarry = false;
  double _carryAt = -1, _carryFrom = 0, _carryTarget = 0, _carryDuration = 0;
  double _prevX = -100, _prevY = -100;

  bool get autoMode => _autoMode;

  /// The auto-play arc of the carried drop at loop time [u] (0..1 of the carry).
  static double arcX(EltLayout l, EltFrame f, double u) =>
      l.dropX + (l.pourX(f.lens) - l.dropX) * u;
  static double arcY(EltLayout l, EltFrame f, double u) {
    final startY = l.dropY(f.carryTint);
    return startY + (l.pourY(f.lens) - startY) * u - math.sin(math.pi * u) * 60;
  }

  void step(double deltaSeconds, EltLayout layout) {
    final dt = math.min(.05, math.max(0.0, deltaSeconds));
    _now += dt;
    frame.time = _now % 600;

    if (_autoMode) {
      var t = (_now - _autoStart) % _M.loop;
      if (t < 0) t += _M.loop;
      _M.frameAt(t, frame);
      frame.time = _now % 600;
      if (frame.carry >= 0) {
        frame
          ..carryX = arcX(layout, frame, frame.carry)
          ..carryY = arcY(layout, frame, frame.carry)
          ..carryOn = 1;
      } else {
        frame.carryX = _prevX;
        frame.carryY = _prevY;
      }
      _updateStretch(dt);
      running = true;
      return;
    }

    frame.carry = -1;
    frame.finger = 0;
    if (_pouring) {
      final progress = _M.clamp01((_now - _pourStart) / _pourDuration);
      frame.pour = reduced && progress > 0 ? 1 : progress;
      if (progress >= 1) {
        frame.from = frame.to;
        frame.pour = 0;
        _pouring = false;
      }
    }
    if (_glareAnimation) {
      final progress = _M.clamp01((_now - _glareStart) / .4);
      frame.glare = _glareFrom * (1 - progress);
      if (progress >= 1) {
        frame.glare = 0;
        _glareAnimation = false;
      }
    }
    final glare = _glareSpring;
    if (glare != null) {
      final done = glare.step(dt);
      frame.glare = glare.value;
      if (done) _glareSpring = null;
    }
    if (_carryAt >= 0) {
      final p = _M.clamp01((_now - _carryAt) / _carryDuration);
      final eased = p < .5 ? 2 * p * p : 1 - (-2 * p + 2) * (-2 * p + 2) / 2;
      frame.carryOn = _carryFrom + (_carryTarget - _carryFrom) * eased;
      if (p >= 1) _carryAt = -1;
    }
    final xs = _xSpring;
    if (xs != null) {
      final done = xs.step(dt);
      frame.carryX = xs.value;
      if (done) _xSpring = null;
    }
    final ys = _ySpring;
    if (ys != null) {
      final done = ys.step(dt);
      frame.carryY = ys.value;
      if (done) {
        _ySpring = null;
        _animateCarry(0, .14);
      }
    }
    _returnCarry = _xSpring != null || _ySpring != null;
    _updateStretch(dt);

    if (autoRequested &&
        !_dragging &&
        !_pouring &&
        !_returnCarry &&
        _now - _lastTouch >= 2) {
      if (!_resumeAsked) {
        _resumeAsked = true;
        _animateGlareToZero();
        if (frame.from != 0) _startPour(0, 1);
      } else if (frame.pour == 0 &&
          frame.from == 0 &&
          frame.glare.abs() < .001 &&
          _now - _lastTouch > 3.6) {
        _resumeAsked = false;
        _autoStart = _now;
        _autoMode = true;
      }
    }

    running =
        _dragging ||
        _pouring ||
        _glareAnimation ||
        _glareSpring != null ||
        _returnCarry ||
        _carryAt >= 0 ||
        (autoRequested &&
            (!_resumeAsked || _now - _lastTouch < 4.5 || frame.pour > 0));
  }

  void _takeOver() {
    _lastTouch = _now;
    _resumeAsked = false;
    _glareAnimation = false;
    _glareSpring = null;
    running = true;
    if (!_autoMode) return;
    _autoMode = false;
    frame
      ..carry = -1
      ..carryOn = 0
      ..finger = 0;
    if (frame.pour > 0) {
      _pouring = true;
      _pourDuration = _M.pourSeconds;
      _pourStart = _now - frame.pour * _pourDuration;
    }
  }

  void _markTouch() {
    _lastTouch = _now;
    _resumeAsked = false;
    running = true;
  }

  void beginDrag() {
    _takeOver();
    _dragging = true;
    _returnCarry = false;
    _xSpring = null;
    _ySpring = null;
  }

  void endDrag() {
    _dragging = false;
    _lastTouch = _now;
    running = true;
  }

  void setGlare(double value) {
    _markTouch();
    frame.glare = value.clamp(-1.0, 1.0);
  }

  void springGlare(double velocityX) {
    _markTouch();
    if (reduced) {
      _glareSpring = null;
      frame.glare = 0;
    } else {
      _glareSpring = EltSpring(
        frame.glare,
        0,
        frame.glare.abs() < 1 ? velocityX / 140 : 0,
        .9,
        .6,
      );
    }
    _glareAnimation = false;
    running = true;
  }

  void setCarry(int index, double x, double y, {bool begin = false}) {
    _markTouch();
    frame
      ..manualCarryTint = index
      ..carryX = x
      ..carryY = y;
    if (begin) _animateCarry(1, .12);
    _returnCarry = false;
  }

  void releaseCarry(
    int index,
    int? targetLens,
    double targetX,
    double targetY,
    double vx,
    double vy,
  ) {
    _markTouch();
    frame.manualCarryTint = index;
    if (targetLens != null) {
      _animateCarry(0, .16);
      pourInto(index, targetLens);
    } else {
      if (reduced) {
        frame
          ..carryX = targetX
          ..carryY = targetY
          ..carryOn = 0;
        _carryAt = -1;
      } else {
        _returnCarry = true;
        _xSpring = EltSpring(frame.carryX, targetX, vx, .52, .62);
        _ySpring = EltSpring(frame.carryY, targetY, vy, .52, .62);
      }
      running = true;
    }
  }

  void pourInto(int tint, int targetLens) {
    _takeOver();
    _startPour(tint, targetLens);
  }

  void _startPour(int tint, int targetLens) {
    final current = frame.shown;
    frame
      ..from = frame.pour > 0 ? current : frame.to
      ..to = tint
      ..lens = targetLens
      ..pour = 0;
    _pouring = true;
    _pourDuration = reduced ? .25 : _M.pourSeconds;
    _pourStart = _now;
    running = true;
  }

  void chooseByAccessibility(int delta) =>
      pourInto((frame.shown + delta + 4) % 4, 1);

  void _animateGlareToZero() {
    _glareAnimation = true;
    _glareStart = _now;
    _glareFrom = frame.glare;
    _glareSpring = null;
  }

  void _animateCarry(double target, double duration) {
    _carryFrom = frame.carryOn;
    _carryTarget = target;
    _carryDuration = duration;
    _carryAt = _now;
    if (reduced) {
      frame.carryOn = target;
      _carryAt = -1;
    }
  }

  void _updateStretch(double dt) {
    if (dt > 0 && !reduced) {
      final vx = (frame.carryX - _prevX) / dt,
          vy = (frame.carryY - _prevY) / dt;
      final speed = math.sqrt(vx * vx + vy * vy);
      final want = frame.carryOn > .5 && speed < 6000
          ? math.min(.4, speed / 2400)
          : 0.0;
      frame.stretch += (want - frame.stretch) * math.min(1.0, dt * 16);
      if (speed > 60) frame.heading = math.atan2(vy, vx);
    } else if (reduced) {
      frame.stretch = 0;
    }
    _prevX = frame.carryX;
    _prevY = frame.carryY;
  }

  /// A still frame at loop time [t] for `previewTime`: the stretch and heading come from the arc's
  /// velocity a sixteenth of a second earlier (the low-pass filter's lag), so no history is needed.
  static void preview(double t, EltLayout l, EltFrame out) {
    _M.frameAt(t, out);
    out.time = t;
    out.stretch = 0;
    if (out.carry < 0) return;
    out
      ..carryX = arcX(l, out, out.carry)
      ..carryY = arcY(l, out, out.carry)
      ..carryOn = 1;
    final start = _start(out), lag = t - 1 / 16;
    const h = 1 / 120;
    final u0 = _M.easeInOut(
      _M.segment(lag - h, start, start + _M.carrySeconds),
    );
    final u1 = _M.easeInOut(
      _M.segment(lag + h, start, start + _M.carrySeconds),
    );
    final vx = (arcX(l, out, u1) - arcX(l, out, u0)) / (2 * h);
    final vy = (arcY(l, out, u1) - arcY(l, out, u0)) / (2 * h);
    final speed = math.sqrt(vx * vx + vy * vy);
    out.stretch = speed < 6000 ? math.min(.4, speed / 2400) : 0;
    if (speed > 60) out.heading = math.atan2(vy, vx);
  }

  static double _start(EltFrame f) =>
      f.carryTint == 1 ? .5 : (f.carryTint == 3 ? 3.7 : 6.7);
}
