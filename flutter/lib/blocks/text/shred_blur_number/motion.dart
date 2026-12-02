import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// The 6 s timeline (Swift's `ShredBlurNumberMotion`). `amount` 0 is the clean number and 1 every strip
/// shredded; strips start in turn left to right (`lead` 0) or right to left (`lead` 1). `blur` 0-1 is 0-22 pt
/// of Gaussian blur, a 12 % zoom towards the 9 and the grain.
///   0.0-1.2 rest · 1.2-2.1 shred in · 2.5-3.1 blur in (strips fall back to 0.3, 2.8-3.2) · 3.1-3.4 blob ·
///   3.4-3.9 blur out while the strips come back · 3.9 lead flips · 4.4-5.4 resolve, right strips last · rest.
abstract final class ShredBlurNumberMotion {
  static const loop = 6.0;

  /// Points of blur at `blur` 1.
  static const maxBlur = 22.0;
  static const zoom = 0.12;

  /// The grain's strength at rest and at full blur.
  static const grain = 0.08;
  static const blurGrain = 0.45;
  static const userHold = 2.0;
  static const settle = 0.8;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double easeInOutCubic(double t) =>
      t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  static double easeInOutQuad(double t) =>
      t < 0.5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
  static double easeOutCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
  static double span(double t, double a, double b) => clamp((t - a) / (b - a));

  /// The screen `t` seconds into the loop: (amount, lead, blur).
  static (double, double, double) stateAt(double t) {
    final blur = t < 3.4
        ? easeInOutQuad(span(t, 2.5, 3.1))
        : 1 - easeOutCubic(span(t, 3.4, 3.9));
    final double amount;
    if (t < 2.8) {
      amount = easeInOutCubic(span(t, 1.2, 2.1));
    } else if (t < 3.4) {
      amount = 1 - 0.7 * easeInOutCubic(span(t, 2.8, 3.2));
    } else if (t < 4.4) {
      amount = 0.3 + 0.7 * easeInOutCubic(span(t, 3.4, 3.8));
    } else {
      amount = 1 - easeOutCubic(span(t, 4.4, 5.4));
    }
    return (amount, t < 3.9 ? 0.0 : 1.0, blur);
  }
}

/// Swift's shared `Tween`: a number easing to a target over a duration, sampled against the block's clock.
class ShredTween {
  ShredTween(double value) : _from = value, _to = value;
  double _from, _to, _start = 0, _duration = 0;
  Curve _curve = Curves.linear;

  double value(double now) {
    if (_duration <= 0) return _to;
    final t = math.min(math.max((now - _start) / _duration, 0.0), 1.0);
    return _from + (_to - _from) * _curve.transform(t);
  }

  bool done(double now) => _duration <= 0 || now - _start >= _duration;

  void retarget(double target, double now, double duration, Curve curve) {
    _from = value(now);
    _to = target;
    _start = now;
    _duration = duration;
    _curve = curve;
  }
}
