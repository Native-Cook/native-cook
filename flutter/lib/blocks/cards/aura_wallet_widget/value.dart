import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

// Reanimated 4.5.1 timing and duration springs, as the Kotlin build's `AuraValue` steps them.
// MIT, Copyright (c) 2016 Software Mansion. Queues are filled at interaction time; a frame only
// steps them, so nothing is allocated per frame.

class AuraValue {
  AuraValue(double initial) : value = initial, _from = initial;

  static const linear = 0, easeOut = 1, easeInOut = 2;
  static const _spring = 4, _clampedSpring = 5, _capacity = 5;

  double value;
  double velocity = 0;

  final _targets = Float64List(_capacity);
  final _durations = Float64List(_capacity);
  final _ratios = Float64List(_capacity);
  final _delays = Float64List(_capacity);
  final _modes = Int32List(_capacity);
  int _length = 0, _slot = 0;
  bool _active = false;
  double _start = 0, _last = 0, _from, _configuredVelocity = 0;
  double _omega = 0, _stiffness = 0, _energy = 0, _startOffset = 0;

  bool get running => _slot < _length;
  double get target => running ? _targets[_length - 1] : value;

  void set(double next) {
    _length = 0;
    _slot = 0;
    _active = false;
    velocity = 0;
    _configuredVelocity = 0;
    value = next;
  }

  AuraValue timing(
    double to,
    double duration,
    double now, {
    double delay = 0,
    int curve = easeOut,
  }) {
    _length = 0;
    _slot = 0;
    _active = false;
    velocity = 0;
    _configuredVelocity = 0;
    _start = now;
    return _append(to, duration, 0, delay, curve);
  }

  AuraValue spring(
    double to,
    double duration,
    double dampingRatio,
    double now, {
    double delay = 0,
    double initialVelocity = 0,
    bool clamp = false,
  }) {
    // Reanimated's isTriggeredTwice: an identical active spring keeps its displacement and clock.
    if (delay == 0 &&
        running &&
        _active &&
        _modes[_slot] >= _spring &&
        _targets[_slot] == to &&
        _durations[_slot] == duration &&
        _ratios[_slot] == dampingRatio) {
      _length = _slot + 1;
      _modes[_slot] = clamp ? _clampedSpring : _spring;
      if ((to - value) * velocity < 0) velocity = 0;
      _configuredVelocity = initialVelocity;
      _stiffness = 900;
      _energy =
          .5 * _stiffness * _startOffset * _startOffset +
          2 * initialVelocity * initialVelocity;
      return this;
    }
    _configuredVelocity = initialVelocity;
    final initialSpeed = velocity + initialVelocity;
    _length = 0;
    _slot = 0;
    _active = false;
    _start = now;
    velocity = (to - value) * initialSpeed < 0 ? 0 : initialSpeed;
    return _append(
      to,
      duration,
      dampingRatio,
      delay,
      clamp ? _clampedSpring : _spring,
    );
  }

  AuraValue _append(
    double to,
    double duration,
    double ratio,
    double delay,
    int mode,
  ) {
    assert(_length < _capacity);
    _targets[_length] = to;
    _durations[_length] = duration;
    _ratios[_length] = ratio;
    _delays[_length] = delay;
    _modes[_length] = mode;
    _length++;
    return this;
  }

  void step(double now) {
    if (!running || (!_active && now - _start < _delays[_slot])) return;
    if (!_active) _startSegment(now);
    final to = _targets[_slot];
    final duration = _durations[_slot];
    final mode = _modes[_slot];
    bool done;
    if (mode < _spring) {
      final t = duration == 0 ? 1.0 : auraClamp((now - _start) / duration);
      final progress = switch (mode) {
        linear => t,
        easeInOut => auraBezier(t, inOut: true),
        _ => auraBezier(t),
      };
      value = _from + (to - _from) * progress;
      done = t >= 1;
    } else {
      done = _stepSpring(now, to, mode);
    }
    _last = now;
    if (done) {
      value = to;
      velocity = 0;
      _slot++;
      _active = false;
      _start = now;
      if (running && _delays[_slot] <= 0) step(now);
    }
  }

  void _startSegment(double now) {
    _active = true;
    if (_delays[_slot] > 0) _start = now;
    _last = _start;
    _from = value;
    _startOffset = value - _targets[_slot];
    if (_modes[_slot] >= _spring) {
      _stiffness = _stiffnessFor(
        _startOffset,
        velocity,
        _durations[_slot],
        _ratios[_slot],
      );
      _omega = math.sqrt(_stiffness / 4);
      _energy =
          .5 * _stiffness * _startOffset * _startOffset +
          2 * _configuredVelocity * _configuredVelocity;
    }
  }

  bool _stepSpring(double now, double to, int mode) {
    final dt = auraClamp(now - _last, 0, 64) / 1000;
    final damping = _ratios[_slot];
    final x = value - to;
    final v0 = velocity;
    if (damping < 1) {
      final frequency = _omega * math.sqrt(1 - damping * damping);
      final sine = math.sin(frequency * dt);
      final cosine = math.cos(frequency * dt);
      final decay = math.exp(-damping * _omega * dt);
      final part =
          decay * (sine * (v0 + damping * _omega * x) / frequency + x * cosine);
      value = to + part;
      velocity =
          -damping * _omega * part +
          decay * (cosine * (v0 + damping * _omega * x) - frequency * x * sine);
    } else {
      final decay = math.exp(-_omega * dt);
      final progress = x + (v0 + _omega * x) * dt;
      value = to + decay * progress;
      velocity = decay * (-_omega * progress + v0 + _omega * x);
    }
    final offset = value - to;
    return _energy == 0 ||
        (.5 * _stiffness * offset * offset + 2 * velocity * velocity) /
                _energy <=
            6e-9 ||
        (mode == _clampedSpring &&
            (value < math.min(to, to + _startOffset) ||
                value > math.max(to, to + _startOffset)));
  }

  // The stiffness whose remaining energy reaches 6e-9 (mass four) after 1.5 × the duration.
  static double _stiffnessFor(
    double x,
    double v0,
    double duration,
    double damping,
  ) {
    if (x == 0 && v0 == 0) return 900;
    final t = duration * 1.5 / 1000;
    var lower = 2.220446049250313e-16, upper = 8000.0;
    var guess = (lower + upper) / 2;
    for (var i = 0; i < 100; i++) {
      final frequency = math.sqrt(guess / 4) * damping;
      final decay = math.exp(-frequency * t);
      final envelope = x + (v0 + x * frequency) * t;
      final displacement = envelope * decay;
      final speed = decay * (-frequency * envelope + v0 + x * frequency);
      final error =
          (.5 * guess * displacement * displacement + 2 * speed * speed) /
              (.5 * guess * x * x + 2 * v0 * v0) -
          6e-9;
      if (error.abs() <= 6e-12) break;
      if (error > 0) {
        lower = guess;
      } else {
        upper = guess;
      }
      guess = (lower + upper) / 2;
    }
    return guess;
  }
}
