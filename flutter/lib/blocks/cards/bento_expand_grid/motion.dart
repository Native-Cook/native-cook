import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// The numbers of the block, the same as the Swift and React Native versions'.
abstract final class BentoMetrics {
  // The grid.
  static const margin = 16.0, gap = 10.0, tileRadius = 22.0, titleBlock = 92.0;
  static const narrow = 130.0;

  // The page.
  static const headerShare = .48, overlap = 28.0, parallax = .45;
  static const faceGrow = 1.75;

  // Opening and closing.
  static const openDuration = .8, openDamping = .88;
  static const closeDuration = .68, closeDamping = .9;
  static const push = 44.0, shrink = .1, stagger = .07;
  static const revealFrom = .42, revealStep = .06, revealSpan = .3;
  static const revealRise = 18.0;
  static const sheetFrom = .22, sheetTo = .42;
  static const headerGiveFrom = .2, headerGiveTo = .8;
  static const fadeTime = .22;

  // Closing by hand.
  static const dismissSpan = .5, dismissShrink = .34, dismissRadius = 36.0;
  static const dismissDistance = 110.0, dismissSpeed = 800.0;
  static const followX = .6, followY = .75, peek = .8, peekSpan = .25;
  static const dragBackDuration = .42, dragBackDamping = .82;
  static const dismissSlop = 10.0, dismissFailX = 24.0;
  static const pressScale = .97, pressTime = .12;

  // autoPlay (seconds): the big photo opens, scrolls, is dragged down and closes; the stat
  // opens, scrolls and closes from its button; a rest.
  static const loop = 14.0;
  static const openA = 1.0,
      scrollA = 2.3,
      backA = 3.9,
      dragA = 5.0,
      closeA = 5.5;
  static const openB = 7.1, scrollB = 8.5, backB = 10.0, closeB = 11.0;
  static const noteA = 0, noteB = 1;
  static const scrollDepth = 240.0, scrollTime = 1.1, backTime = .8;
  static const dragPull = 150.0;
  static const userHold = 3.0, pageHold = 7.0;

  static const easeInOut = Cubic(.77, 0, .175, 1);

  /// UIScrollView's normal deceleration, per millisecond.
  static const deceleration = .998;
}

double bentoClamp(double x) => math.min(1, math.max(0, x));

double bentoSmooth(double from, double to, double x) {
  final u = bentoClamp((x - from) / (to - from));
  return u * u * (3 - 2 * u);
}

double bentoMix(double a, double b, double t) => a + (b - a) * t;

double _quadInOut(double t) => t < .5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);

enum _Mode { still, spring, timing }

/// A number moved a frame at a time the way Reanimated moves a shared value: set at once, by
/// `withSpring({ duration, dampingRatio, velocity })`, or by `withTiming({ duration, easing })`.
class BentoDriven {
  BentoDriven(this.value);

  double value;
  double velocity = 0;
  _Mode _mode = _Mode.still;
  double _target = 0, _zeta = 0, _omega0 = 0, _omega1 = 0, _stiffness = 0;
  double _energy = 0;
  double _from = 0, _time = 0, _duration = 1;
  double Function(double) _curve = _quadInOut;
  static const _threshold = 6e-9;

  bool get isMoving => _mode != _Mode.still;

  void set(double next) {
    value = next;
    velocity = 0;
    _mode = _Mode.still;
  }

  /// Stiffness solved so the energy falls to the threshold after 1.5 × [duration]; a spring
  /// under way hands its speed on.
  void spring(
    double next,
    double duration,
    double dampingRatio, [
    double extra = 0,
  ]) {
    var v = extra;
    if (_mode == _Mode.spring) v += velocity;
    final x0 = value - next;
    _target = next;
    velocity = v;
    _zeta = dampingRatio;
    _stiffness = _solve(x0, v, duration, dampingRatio);
    _omega0 = math.sqrt(_stiffness);
    _omega1 = _zeta < 1 ? _omega0 * math.sqrt(1 - _zeta * _zeta) : 0;
    _energy = .5 * _stiffness * x0 * x0 + .5 * v * v;
    _mode = _Mode.spring;
  }

  void timing(double next, double duration, [double Function(double)? curve]) {
    _target = next;
    velocity = 0;
    _from = value;
    _time = 0;
    _duration = math.max(duration, .0001);
    _curve = curve ?? _quadInOut;
    _mode = _Mode.timing;
  }

  /// Moves on by [dt]; true on the frame the motion comes to rest on its target.
  bool step(double dt) {
    switch (_mode) {
      case _Mode.still:
        return false;
      case _Mode.timing:
        _time += dt;
        final p = math.min(math.max(_time / _duration, 0.0), 1.0);
        value = _from + (_target - _from) * _curve(p);
        if (p >= 1) {
          _mode = _Mode.still;
          return true;
        }
        return false;
      case _Mode.spring:
        if (_energy == 0) {
          value = _target;
          _mode = _Mode.still;
          return true;
        }
        final x0 = value - _target, v0 = velocity;
        if (_zeta < 1) {
          final s = math.sin(_omega1 * dt), c = math.cos(_omega1 * dt);
          final envelope = math.exp(-_zeta * _omega0 * dt);
          final frag =
              envelope * (s * ((v0 + _zeta * _omega0 * x0) / _omega1) + x0 * c);
          value = _target + frag;
          velocity =
              -_zeta * _omega0 * frag +
              envelope * (c * (v0 + _zeta * _omega0 * x0) - _omega1 * x0 * s);
        } else {
          final envelope = math.exp(-_omega0 * dt);
          value = _target + envelope * (x0 + (v0 + _omega0 * x0) * dt);
          velocity =
              envelope * -_omega0 * (x0 + (v0 + _omega0 * x0) * dt) +
              envelope * (v0 + _omega0 * x0);
        }
        final x = _target - value;
        final energy = .5 * _stiffness * x * x + .5 * velocity * velocity;
        if (energy / _energy <= _threshold) {
          value = _target;
          velocity = 0;
          _mode = _Mode.still;
          return true;
        }
        return false;
    }
  }

  static final _solved = <(double, double, double, double), double>{};

  static double _solve(double x0, double v0, double duration, double zeta) {
    if (x0 == 0 && v0 == 0) return 0;
    if (_solved.length > 64) _solved.clear();
    return _solved[(x0, v0, duration, zeta)] ??= () {
      final settling = duration * 1.5;
      double difference(double k) {
        final w = math.sqrt(k) * zeta;
        final a = x0 + (v0 + x0 * w) * settling;
        final e = math.exp(-w * settling);
        final xt = a * e;
        final vt = a * e * -w + (v0 + x0 * w) * e;
        final e0 = .5 * k * x0 * x0 + .5 * v0 * v0;
        final et = .5 * k * xt * xt + .5 * vt * vt;
        return et / e0 - _threshold;
      }

      var low = 2.220446049250313e-16, high = 8e3;
      final rising = difference(high) >= difference(low);
      var k = (low + high) / 2;
      var left = 100;
      while (difference(k).abs() > _threshold * 1e-3 && left > 0) {
        left--;
        if ((difference(k) < 0) == rising) {
          low = k;
        } else {
          high = k;
        }
        k = (low + high) / 2;
      }
      return k.isFinite ? k : 170.0;
    }();
  }
}
