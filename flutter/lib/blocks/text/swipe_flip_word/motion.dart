import 'dart:math' as math;

/// What the shader needs from a roll: q = clamp(a - u·b), the turn's sign, the overshoot and the direction.
class SwipeFlipRoll {
  const SwipeFlipRoll({
    this.a = 0,
    this.b = 1,
    this.sign = 1,
    this.overshoot = 0,
    this.direction = 1,
  });
  final double a, b, sign, overshoot, direction;
  static const rest = SwipeFlipRoll();
}

/// A roll: column u (0 at the side the roll starts from, 1 at the other) turns by ±90° · ease(q), where
/// q = clamp(a - u·b), and ease is easeInOutBack with overshoot k (a small wind-up and overshoot).
///   autoPlay roll: a = T / 0.9 s, b = 0.35 / 0.9, k = 1.0: each column turns in 0.9 s, the last one
///   starting 0.35 s after the first, so a roll takes 1.25 s and the whole word twists at once.
///
/// autoPlay timeline (loop = 4.8 s):
///   0.00 ... 0.60  rest.
///   0.60 ... 1.85  roll up, travelling left to right (a swipe to the right).
///   1.85 ... 3.00  rest.
///   3.00 ... 4.25  roll down, travelling right to left (a swipe to the left).
///   4.25 ... 4.80  rest; t = 4.8 is the same frame as t = 0.
abstract final class SwipeFlipWordMotion {
  static const loop = 4.8;
  static const rolls = <(double, double)>[(0.6, 1), (3.0, -1)];
  static const turn = 0.9;
  static const stagger = 0.35;
  static const overshoot = 1.0;
  static const scrubWidth = 0.4;
  static const focal = 320.0;
  static const settle = 0.4;
  static const resume = 2.0;

  static SwipeFlipRoll autoRoll(double elapsed, double sign) {
    if (elapsed >= turn + stagger) return SwipeFlipRoll.rest;
    return SwipeFlipRoll(
      a: elapsed / turn,
      b: stagger / turn,
      sign: sign,
      overshoot: overshoot,
      direction: sign,
    );
  }

  static SwipeFlipRoll scrubRoll(double sign, double progress) {
    final p = progress - progress.floorToDouble();
    if (p <= 0) return SwipeFlipRoll.rest;
    return SwipeFlipRoll(
      a: p * (1 + scrubWidth),
      b: scrubWidth,
      sign: sign,
      overshoot: 0,
      direction: sign,
    );
  }

  /// The loop's roll [e] seconds in.
  static SwipeFlipRoll loopRoll(double e) {
    for (final (start, sign) in rolls.reversed) {
      if (e >= start) return autoRoll(e - start, sign);
    }
    return SwipeFlipRoll.rest;
  }

  static double easeOutCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
}
