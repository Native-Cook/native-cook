import 'dart:math' as math;

/// One frame of the block: which tint is poured into which lens, the carried drop, the glare.
class EltFrame {
  int from = 0, to = 0, lens = 1, carryTint = 0, manualCarryTint = 0;
  double pour = 0, carry = -1, glare = 0, finger = 0, time = 0;

  /// Manual carry state; auto-play uses [carry] / [carryTint] and the art derives its arc.
  double carryOn = 0, carryX = -100, carryY = -100, stretch = 0, heading = 0;

  /// The tint the lenses read as.
  int get shown => pour > .5 ? to : from;
}

/// The deterministic 10 second loop shared with the Swift and Kotlin blocks.
abstract final class EyewearLensTintMotion {
  static const double loop = 10, pourSeconds = 1.4, carrySeconds = .8;

  /// (at, tint, lens)
  static const _drops = [(.5, 1, 1), (3.7, 3, 0), (6.7, 0, 1)];

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double segment(double t, double start, double end) =>
      clamp01((t - start) / (end - start));

  static double easeInOut(double v) {
    final x = clamp01(v);
    return x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  static double easeOut(double v) {
    final x = 1 - clamp01(v);
    return 1 - x * x * x;
  }

  /// Fills [out] without allocating.
  static EltFrame frameAt(double time, EltFrame out) {
    out
      ..from = 0
      ..to = 0
      ..pour = 0
      ..lens = 1
      ..carry = -1
      ..carryTint = 0
      ..glare = 0
      ..finger = 0
      ..carryOn = 0
      ..carryX = -100
      ..carryY = -100
      ..manualCarryTint = 0;
    for (var index = 0; index < _drops.length; index++) {
      final (at, tint, lens) = _drops[index];
      if (time < at - .15) continue;
      out.from = index == 0 ? 0 : _drops[index - 1].$2;
      out.to = tint;
      out.lens = lens;
      final carryEnd = at + carrySeconds;
      if (time < carryEnd) {
        out.carry = easeInOut(segment(time, at, carryEnd));
        out.carryTint = tint;
        out.pour = 0;
      } else {
        out.pour = segment(time, carryEnd, carryEnd + pourSeconds);
      }
      final fingerIn = easeOut(segment(time, at - .15, at));
      final fingerOut = easeOut(segment(time, carryEnd, carryEnd + .16));
      out.finger = math.max(out.finger, fingerIn * (1 - fingerOut));
    }
    if (out.pour >= 1) {
      out.from = out.to;
      out.pour = 0;
    }
    out.glare = math.sin(math.pi * 2 * easeInOut(segment(time, 9, 9.9))) * .8;
    return out;
  }
}

/// Reanimated's duration spring, including its velocity-dependent stiffness and energy stop.
class EltSpring {
  EltSpring(
    double from,
    this.target,
    double velocity,
    double duration,
    this._damping,
  ) : value = from {
    _speed = (from - target) * velocity > 0 ? 0 : velocity;
    final x = from - target, settling = duration * 1.5;
    double fraction(double stiffness) {
      final w = math.sqrt(stiffness / 4) * _damping;
      final envelope = math.exp(-w * settling);
      final p = (x + (_speed + x * w) * settling) * envelope;
      final v = -w * p + (_speed + x * w) * envelope;
      return (stiffness * p * p + 4 * v * v) /
              (stiffness * x * x + 4 * _speed * _speed) -
          6e-9;
    }

    var lo = 2.220446049250313e-16, hi = 8000.0, stiffness = 4000.0;
    final direction = fraction(hi) >= fraction(lo) ? 1.0 : -1.0;
    var iterations = 0;
    while (fraction(stiffness).abs() > 6e-12 && iterations++ < 100) {
      if (fraction(stiffness) * direction < 0) {
        lo = stiffness;
      } else {
        hi = stiffness;
      }
      stiffness = (lo + hi) / 2;
    }
    _frequency = math.sqrt(stiffness / 4);
    _initialEnergy = x * x + velocity * velocity / (_frequency * _frequency);
  }

  final double target, _damping;
  double value;
  late double _speed;
  late final double _frequency, _initialEnergy;

  bool step(double dt) {
    final t = math.min(.064, math.max(0.0, dt));
    final w = _frequency, wd = w * math.sqrt(1 - _damping * _damping);
    final x = value - target;
    final envelope = math.exp(-_damping * w * t);
    final sine = math.sin(wd * t), cosine = math.cos(wd * t);
    final p = envelope * (sine * (_speed + _damping * w * x) / wd + x * cosine);
    _speed =
        -_damping * w * p +
        envelope * (cosine * (_speed + _damping * w * x) - wd * x * sine);
    value = target + p;
    final done =
        _initialEnergy == 0 ||
        (p * p + _speed * _speed / (w * w)) / _initialEnergy <= 6e-9;
    if (done) {
      value = target;
      _speed = 0;
    }
    return done;
  }
}

/// Coordinates measured against the 402 x 874 reference device.
class EltLayout {
  EltLayout(this.w, this.h, this.safeTop, this.safeBottom)
    : top = math.max(safeTop, 44),
      bottom = math.max(safeBottom, 20),
      sx = w / 402 {
    _k = (h - top - bottom) / (874 - 62 - 34);
  }

  final double w, h, safeTop, safeBottom, top, bottom, sx;
  late final double _k;

  double y(double v) => v < 62 ? v * top / 62 : top + (v - 62) * _k;

  double get photoX => -73.7 * sx;
  double get photoY => y(303) - (303 + 126) * sx;
  double get photoW => 536 * sx;
  double get photoH => 800 * sx;

  double get lensAX => 130 * sx;
  double get lensAY => y(303);
  double get lensBX => 274.3 * sx;
  double get lensBY => y(303);
  double get lensR => 52 * sx;

  double get dropX => 370 * sx;
  double dropY(int i) => y(400 + i * 44.0);

  double pourX(int i) => i == 0 ? lensAX - .45 * lensR : lensBX + .45 * lensR;
  double pourY(int i) => i == 0 ? lensAY - .55 * lensR : lensBY - .55 * lensR;

  double get cardTop => y(600);
  double get downX => 200 * sx;
  double get downY => y(562);
  static const double downR = 24;
  double get cardX => 20 * sx;
  double get cardW => 362 * sx;
  double get titleX => 56 * sx;
  double get priceRight => 345 * sx;
  double get bodyX => 56 * sx;
  double get bodyW => 290 * sx;
  double get bagX => 56 * sx;
  double get bagW => 122 * sx;
  static const double bagH = 37;
  double get wishRight => 345 * sx;

  bool same(double w2, double h2, double t2, double b2) =>
      w == w2 && h == h2 && safeTop == t2 && safeBottom == b2;
}
