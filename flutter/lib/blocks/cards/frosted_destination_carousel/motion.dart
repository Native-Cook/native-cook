import 'dart:math' as math;

import '../../../shared/paint_kit.dart';

/// A SwiftUI `Spring(mass: 1, stiffness:, damping:)` heading for a target, restarted from its
/// current value and speed whenever the target changes (FrostedDestinationCarouselSpring).
class FdcSpring {
  FdcSpring(double value, this.stiffness, double damping)
    : zeta = damping / (2 * math.sqrt(stiffness)),
      from = value,
      to = value;

  final double stiffness, zeta;
  double from, to, speed = 0, start = -1e9;

  double value(double now) => spring(
    from,
    to,
    math.max(0, now - start),
    velocity: speed,
    stiffness: stiffness,
    damping: zeta,
  );

  double velocity(double now) {
    final t = math.max(0.0, now - start);
    return (spring(
              from,
              to,
              t + 1e-4,
              velocity: speed,
              stiffness: stiffness,
              damping: zeta,
            ) -
            value(now)) /
        1e-4;
  }

  void head(double target, double now, {double? velocity}) {
    final v = velocity ?? this.velocity(now);
    from = value(now);
    to = target;
    speed = v;
    start = now;
  }

  void hold(double value, double now) {
    from = to = value;
    speed = 0;
    start = now;
  }

  void copy(FdcSpring other, double offset) {
    from = other.from;
    to = other.to;
    speed = other.speed;
    start = other.start + offset;
  }

  bool settled(double now) =>
      (value(now) - to).abs() < 1e-4 && velocity(now).abs() < 1e-3;
}

abstract final class FrostedDestinationCarouselMotion {
  static const width = 350.0, height = 380.0, radius = 30.0;
  static const cardW = 176.0, cardH = 244.0, cardRadius = 16.0;
  static const step = cardW + 14;
  static const cardY = 78.0, lift = 20.0, zoom = .07, dim = .72;
  static const shadowInset = 18.0,
      shadowDrop = 16.0,
      shadowGrow = .1,
      shadowDim = .4,
      shadowFull = .75;
  static const rubber = .35, coast = .18;
  static const autoSteps = 3,
      stepAt = .8,
      stepTime = 1.1,
      backAt = 4.4,
      loop = 8.4,
      resumeAfter = 2.0;
  static const scrollK = 170.0, scrollC = 20.0, liftK = 260.0, liftC = 18.0;
  static const first = 1, count = 5;

  /// The script's steps in loop time: (time, from card, to card).
  static final List<(double, int, int)> events = [
    for (var k = 0; k < autoSteps; k++)
      (stepAt + k * stepTime, first + k, first + k + 1),
    for (var k = 0; k < autoSteps; k++)
      (backAt + k * stepTime, first + autoSteps - k, first + autoSteps - k - 1),
  ];

  /// Seconds after a step starts until the row passes half a card (the lift changes hands then).
  static final double crossing = () {
    final s = FdcSpring(0, scrollK, scrollC)..head(1, 0, velocity: 0);
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 60; i++) {
      final mid = (lo + hi) / 2;
      if (s.value(mid) < .5) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return hi;
  }();

  /// The scripted springs at loop time [t], with start times in loop time.
  static void scriptAt(double t, FdcSpring scroll, List<FdcSpring> lifts) {
    t %= loop;
    scroll.hold(first.toDouble(), -1e9);
    for (var i = 0; i < count; i++) {
      lifts[i].hold(i == first ? 1 : 0, -1e9);
    }
    for (final shift in const [-loop, 0.0]) {
      for (final (at, a, b) in events) {
        final e = at + shift;
        if (e <= t) {
          scroll
            ..from = a.toDouble()
            ..to = b.toDouble()
            ..speed = 0
            ..start = e;
        }
        final c = e + crossing;
        if (c <= t) {
          lifts[a]
            ..from = 1
            ..to = 0
            ..speed = 0
            ..start = c;
          lifts[b]
            ..from = 0
            ..to = 1
            ..speed = 0
            ..start = c;
        }
      }
    }
  }
}
