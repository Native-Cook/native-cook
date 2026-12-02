import 'dart:math' as math;

import 'motion.dart';

typedef _M = PerfumeInkBloomMotion;

/// The block's clock (PerfumeInkBloomClock): the film while it plays, then the finger's model (press,
/// spray age, tilt spring, slosh) until everything has settled two seconds after the last touch.
/// The Swift build's spray and slosh sounds are left out; the spray's haptic is [onSpray].
class PerfumeInkBloomDriver {
  final frame = PerfumeInkBloomFrame();
  final controls = List.generate(4, (_) => PerfumeInkBloomControl());
  void Function()? onSpray;

  bool auto = false, reduced = false, holding = false;
  int _mode = 0;
  double now = 0, _autoStart = 0, _lastTouch = -100, _sprayAt = -100;
  double _pressAt = -100, _pressFrom = 0, _fingerFrom = 0, _fingerAt = -100;
  double frozenFingerPress = 0;
  bool _pressAnimating = false;
  double _sloshV = 0, _prevTilt = 0, _prevTiltV = 0;
  PerfumeInkBloomSpring? _spring;

  bool get autoPlaying => _mode == 0 && auto;

  void reset(bool autoPlay, bool reducedMotion) {
    auto = autoPlay && !reducedMotion;
    reduced = reducedMotion;
    _mode = auto ? 0 : 1;
    _autoStart = now;
    frame.clear();
    _sprayAt = _pressAt = -100;
    _pressAnimating = false;
    _sloshV = _prevTilt = _prevTiltV = 0;
    _spring = null;
    holding = false;
  }

  double controlPress(int id) => controls[id].at(now);

  void setControl(int id, bool down) {
    final c = controls[id];
    c.from = controlPress(id);
    c.to = down ? 1 : 0;
    c.start = now;
  }

  void takeOver() {
    _lastTouch = now;
    if (_mode != 0) return;
    _mode = 1;
    _fingerFrom = frame.finger;
    _fingerAt = now;
    frame.press2 = 0;
    _sprayAt = frame.age >= 0 ? now - frame.age : -100;
    _pressFrom = frame.press;
    _pressAnimating = false;
    frozenFingerPress = frame.press;
    _spring = PerfumeInkBloomSpring(frame.tilt, .7, .45);
  }

  void spray() {
    takeOver();
    _pressAt = now;
    _pressFrom = frame.press;
    _sprayAt = now;
    _pressAnimating = true;
    onSpray?.call();
  }

  void beginDrag() {
    if (!reduced) holding = true;
  }

  void drag(double dx, double scale) {
    _lastTouch = now;
    if (reduced) return;
    holding = true;
    _spring = null;
    frame.tilt = .38 * _tanh(dx / (160 * scale));
  }

  void release(double dx, double velocityX, double scale) {
    _lastTouch = now;
    if (!holding) return;
    holding = false;
    final u = 160 * scale, sech = 1 / _cosh(dx / u);
    _spring = PerfumeInkBloomSpring(
      frame.tilt,
      .9,
      .35,
      .38 * sech * sech / u * velocityX,
    );
  }

  /// One frame of [elapsed] seconds (already capped at 0.5 s).
  void step(double elapsed) {
    now += elapsed;
    if (_mode == 0 && auto) {
      _M.frameAt((now - _autoStart) % _M.loop, frame);
      return;
    }
    final dt = math.min(.05, elapsed);
    final spring = _spring;
    if (spring != null) {
      frame.tilt = spring.step(math.min(.064, elapsed));
      if (spring.done) _spring = null;
    }
    final p = now - _pressAt;
    if (_pressAnimating) {
      frame.press = reduced
          ? 0
          : p < .12
          ? _pressFrom + (1 - _pressFrom) * _M.out(_M.clamp(p / .12))
          : 1 - _M.out(_M.clamp((p - .12) / .26));
    }
    frame.finger =
        _fingerFrom * (1 - _M.timing(_M.clamp((now - _fingerAt) / .15)));
    frame.press2 = 0;
    final a = now - _sprayAt, on = a >= 0 && a < 6.9;
    frame.age = on ? (reduced ? 2.6 : a) : -1;
    frame.condense = on ? _M.ease(_M.clamp((a - 1.15) / 1.3)) : 0;
    frame.evaporate = on ? _M.clamp((a - 4.85) / 1.2) : 0;
    final v = dt > 0 ? (frame.tilt - _prevTilt) / dt : 0.0;
    final acc = dt > 0 ? (v - _prevTiltV) / dt : 0.0;
    _prevTilt = frame.tilt;
    _prevTiltV = v;
    _sloshV +=
        (-81 * frame.slosh -
            2 * .16 * 9 * _sloshV -
            acc.clamp(-400.0, 400.0) * .12) *
        dt;
    frame.slosh = reduced ? 0 : frame.slosh + _sloshV * dt;
    if (auto &&
        !holding &&
        now - _lastTouch >= 2 &&
        frame.age < 0 &&
        frame.tilt.abs() < .002 &&
        frame.slosh.abs() < .004 &&
        frame.press < .001) {
      _autoStart = now;
      frame.slosh = 0;
      _sloshV = 0;
      _mode = 0;
    }
  }

  bool get moving =>
      auto ||
      holding ||
      frame.age >= 0 ||
      _spring != null ||
      frame.slosh.abs() > .00001 ||
      _sloshV.abs() > .0001 ||
      now - _pressAt < .38 ||
      now - _fingerAt < .15 ||
      controls.any((c) => now - c.start < .15);

  static double _tanh(double x) {
    final e = math.exp(2 * x.clamp(-20.0, 20.0));
    return (e - 1) / (e + 1);
  }

  static double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
}
