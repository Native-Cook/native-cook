import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// The wall's numbers: the wave, the touch's stone and the blends.
abstract final class WeightWaveWallMotion {
  /// Two wave periods of [period] seconds.
  static const loop = 7.0;
  static const period = 3.5;
  static const groupRows = 4;
  static const rowSlant = .06;
  static const groupPhase = .9;

  /// Weight steps 100 … 900 (25 apart).
  static const levels = 33;

  static const touchRadius = 80.0;
  static const ringLength = 140.0;
  static const ringPeriod = 1.0;
  static const ringFade = 220.0;
  static const blendIn = .35;
  static const blendOut = .6;
  static const idle = 2.0;

  /// Epilogue's x-height per em (OS/2 sxHeight 1062 of 2000).
  static const xHeight = 1062 / 2000;

  static const easeInOut = Cubic(.42, 0, .58, 1);

  /// The wave's raw strength (0 … 1) of a letter at [u] along [row] at loop time [t].
  static double wave(double u, int row, double t) {
    final group = row ~/ groupRows;
    final direction = group.isEven ? 1.0 : -1.0;
    return .5 +
        .5 *
            math.sin(
              2 * math.pi * (direction * (u + rowSlant * row) - t / period) +
                  groupPhase * group,
            );
  }

  /// The touch's strength at distance [d] from the finger, [since] seconds after it went down.
  static double touch(double d, double since) {
    final ring =
        (.5 +
            .5 *
                math.cos(2 * math.pi * (d / ringLength - since / ringPeriod))) *
        math.exp(-d / ringFade);
    final g = d / touchRadius;
    return math.max(math.exp(-g * g), ring);
  }

  /// The weight step of a strength.
  static int level(double s) {
    final x = clamp01((s - .18) / (.82 - .18));
    return (x * x * (3 - 2 * x) * (levels - 1)).round();
  }

  static double weightOf(int level) => 100 + 800 * level / (levels - 1);
  static double opacityOf(int level) => .42 + .58 * level / (levels - 1);
}

/// A value eased from where it is to a target over a duration (Swift's `Tween.retarget`).
class WeightWaveWallTween {
  double _from = 0, _to = 0, _start = 0, _duration = 0;
  Curve _curve = Curves.linear;

  double value(double now) {
    if (_duration <= 0 || now - _start >= _duration) return _to;
    return _from + (_to - _from) * ease(_curve, (now - _start) / _duration);
  }

  bool settled(double now) => _duration <= 0 || now - _start >= _duration;

  void retarget(double now, double to, double duration, Curve curve) {
    _from = value(now);
    _to = to;
    _start = now;
    _duration = duration;
    _curve = curve;
  }
}
