import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Sizes and timings of the bar, the same numbers as the Swift and Kotlin versions.
abstract final class FoldingMessageBarMetrics {
  static const panelWidth = 370.0;
  static const panelHeight = 330.0;
  static const panelRadius = 34.0;
  static const margin = 12.0;
  static const barHeight = 58.0;
  static const barRadius = 16.0;
  static const barPadding = 10.0;
  static const fieldHeight = 38.0;
  static const fieldRadius = 10.0;
  static const gap = 10.0;
  static const textLeft = 39.0;
  static const toolGap = 14.0;
  static const avatar = 22.0;
  static const bubbleRadius = 12.0;
  static const bubbleInset = 56.0;
  static const threadGap = 16.0;
  static const sentGap = 14.0;
  static const lift = 101.0;
  static const sentDrop = 44.0;
  static const foldShift = 14.0;
  static const fold = .26;
  static const foldStagger = .08;
  static const unfoldStagger = .09;
  static const micDelay = .3;
  static const placeholderDelay = .18;
  static const fade = .22;
  static const dropDelay = .16;
  static const blink = .53;

  // autoPlay loop, in seconds from its start.
  static const focusAt = .8;
  static const typeAt = 1.3;
  static const typeSpan = 2.6;
  static const pressAt = 4.2;
  static const sendAt = 4.4;
  static const clearAt = 6.7;
  static const loop = 8.0;
  static const resume = 3.0;

  /// Milliseconds before each key, used in turn: uneven like a hand, the same in every loop.
  static const rhythm = [
    90.0,
    60,
    110,
    70,
    50,
    130,
    80,
    60,
    100,
    70,
    150,
    60,
    90,
  ];

  /// The moment each letter of the script lands.
  static List<double> keyTimes(int count) {
    var total = 0.0;
    final sums = <double>[];
    for (var i = 0; i < count; i++) {
      total += rhythm[i % rhythm.length] / 1000;
      sums.add(total);
    }
    final pace = total > typeSpan ? typeSpan / total : 1.0;
    return [for (final s in sums) typeAt + s * pace];
  }
}

/// One animated value: a SwiftUI animation retargeted from where it stands, as a closed form of
/// the time since it started (timing curve or `interpolatingSpring`), with an optional delay.
class FoldingMessageBarSlot {
  FoldingMessageBarSlot(double value) : from = value, to = value;

  double from, to, start = -1e9;
  bool _spring = false;
  Curve _curve = Curves.linear;
  double _duration = 1, _stiffness = 1, _damping = 1;

  double at(double now) {
    if (from == to) return to;
    final time = now - start;
    if (time <= 0) return from;
    if (_spring) {
      return spring(from, to, time, stiffness: _stiffness, damping: _damping);
    }
    return from + (to - from) * _curve.transform(clamp01(time / _duration));
  }

  /// Seconds after [start] when the value is taken as arrived.
  double get _span => _spring
      ? springSettleTime(stiffness: _stiffness, damping: _damping)
      : _duration;

  bool settled(double now) => from == to || now - start >= _span;

  void jump(double value) {
    from = value;
    to = value;
  }

  void timing(
    double target,
    double now,
    Curve curve,
    double duration, [
    double delay = 0,
  ]) {
    if (target == to) return;
    from = at(now);
    to = target;
    start = now + delay;
    _spring = false;
    _curve = curve;
    _duration = duration;
  }

  /// `interpolatingSpring(mass: 1, stiffness:, damping:)` (damping as SwiftUI's coefficient).
  void springTo(
    double target,
    double now,
    double stiffness,
    double damping, [
    double delay = 0,
  ]) {
    if (target == to) return;
    from = at(now);
    to = target;
    start = now + delay;
    _spring = true;
    _stiffness = stiffness;
    _damping = damping / (2 * math.sqrt(stiffness));
  }
}
