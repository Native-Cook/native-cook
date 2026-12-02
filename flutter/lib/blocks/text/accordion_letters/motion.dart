import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Named numbers and pure functions of time for Accordion Letters (from the Swift `M`).
abstract final class AccordionMotion {
  static const beat = 1.2;
  static const loop = beat * 6;
  static const flipAt = .15;
  static const flip = .7;
  static const rowLag = .07;
  static const rows = 4;
  static const count = 5;
  static const gain = .8;
  static const gap = 5.0;
  static const margin = 16.0;
  static const rowHeight = 110.0;
  static const rowGap = 14.0;
  static const bulge = 2.4;
  static const bulgeWidth = 1.1;
  static const blendIn = .25;
  static const blendOut = .5;
  static const idle = 2.0;
  static const blockHeight = rows * rowHeight + (rows - 1) * rowGap;

  /// SwiftUI's `.easeInOut`.
  static const easeInOut = Cubic(.42, 0, .58, 1);

  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// Log-widths of a row's letters for beat [b] at [tau], written into [out].
  static void loopShape(int b, double tau, int row, List<double> out) {
    final sigma = b.isEven ? 1.0 : -1.0;
    final p = easeInOutCubic(clamp01((tau - flipAt - rowLag * row) / flip));
    final s = sigma * (1 - 2 * p);
    const centre = (count - 1) / 2;
    for (var j = 0; j < count; j++) {
      out[j] = gain * s * (centre - j);
    }
  }

  /// The finger's place along a row, in letters (0 ... 4).
  static double fingerIndex(double x, double width) {
    final fraction = (x - margin) / (width - 2 * margin);
    return clamp01(fraction) * count - .5;
  }
}

/// A palette: background and ink.
typedef AccordionPalette = ({Color back, Color ink});

final accordionPalettes = <AccordionPalette>[
  (back: rgb(0x0a47e8), ink: rgb(0xdcdcdc)),
  (back: rgb(0x0d0d0d), ink: rgb(0xfadb0a)),
  (back: rgb(0xff4a1c), ink: rgb(0x111111)),
];

/// Swift's `Tween`: a number easing to a target, sampled at any time of the block's clock.
class AccordionTween {
  AccordionTween(double value) : _from = value, _to = value;

  double _from, _to, _start = 0, _duration = 0;
  Curve _curve = Curves.linear;

  double value(double at) {
    if (_duration <= 0) return _to;
    return _from + (_to - _from) * ease(_curve, (at - _start) / _duration);
  }

  /// Whether the value still changes after [at].
  bool active(double at) => _duration > 0 && at - _start < _duration;

  void retarget(double target, double at, double duration, Curve curve) {
    _from = value(at);
    _to = target;
    _start = at;
    _duration = duration;
    _curve = curve;
  }
}

/// The finger's place along a row over the last second, so lower rows can follow a little later.
class AccordionTrail {
  final _times = <double>[];
  final _values = <double>[];

  void add(double value, double at) {
    _times.add(at);
    _values.add(value);
    var drop = 0;
    while (drop < _times.length && at - _times[drop] > 1) {
      drop++;
    }
    if (drop > 0) {
      _times.removeRange(0, drop);
      _values.removeRange(0, drop);
    }
  }

  /// The place at [at], interpolated between samples (the oldest before them, the newest after).
  double value(double at) {
    if (_times.isEmpty) return 0;
    if (at <= _times.first) return _values.first;
    if (at >= _times.last) return _values.last;
    for (var i = 1; i < _times.length; i++) {
      if (_times[i] >= at) {
        final span = _times[i] - _times[i - 1];
        return span > 0
            ? _values[i - 1] +
                  (_values[i] - _values[i - 1]) * (at - _times[i - 1]) / span
            : _values[i];
      }
    }
    return _values.last;
  }
}
