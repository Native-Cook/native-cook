import 'dart:math' as math;

/// Swift's `LensVolumeSliderMetrics`: the 402-wide design canvas and the track at its bottom.
abstract final class LensVolumeSliderMetrics {
  static const width = 402.0;
  static const pointsPerUnit = 2.5;
  static const loop = 8.0;

  static ({double left, double top, double width, double height}) track(
    double canvasHeight,
  ) => (left: 24, top: canvasHeight - 181, width: 354, height: 104);

  /// The fill: left edge, right edge and height of the glass rod.
  static ({double minX, double maxX, double height}) fill(
    double value,
    double lift,
    double stretch,
  ) {
    const x = 32.0;
    final h = 88 + 8 * lift;
    final w = math.max(
      88.0,
      math.min(338.0, 88 + pointsPerUnit * value + stretch),
    );
    return (minX: x, maxX: x + w, height: h);
  }
}

/// Every value one frame of the slider shows (Swift's `LensVolumeSliderFrame`).
class LensVolumeSliderFrame {
  const LensVolumeSliderFrame({
    required this.time,
    required this.value,
    required this.zoomValue,
    required this.lift,
    required this.stretch,
    required this.trackStretch,
    required this.flash,
    required this.marble,
    required this.dim,
    required this.squash,
    required this.arcOne,
    required this.arcTwo,
    required this.slashed,
    required this.caustic,
  });

  final double time, value, zoomValue, lift, stretch, trackStretch, flash;
  final double marble, dim, squash, arcOne, arcTwo, slashed, caustic;

  static const _loop = LensVolumeSliderMetrics.loop;

  static LensVolumeSliderFrame blend(
    LensVolumeSliderFrame a,
    LensVolumeSliderFrame b,
    double amount,
  ) {
    final k = amount * amount * (3 - 2 * amount);
    double mix(double x, double y) => x + (y - x) * k;
    return LensVolumeSliderFrame(
      time: a.time,
      value: b.value,
      zoomValue: mix(a.zoomValue, b.zoomValue),
      lift: mix(a.lift, b.lift),
      stretch: mix(a.stretch, b.stretch),
      trackStretch: mix(a.trackStretch, b.trackStretch),
      flash: mix(a.flash, b.flash),
      marble: mix(a.marble, b.marble),
      dim: mix(a.dim, b.dim),
      squash: mix(a.squash, b.squash),
      arcOne: mix(a.arcOne, b.arcOne),
      arcTwo: mix(a.arcTwo, b.arcTwo),
      slashed: mix(a.slashed, b.slashed),
      caustic: mix(a.caustic, b.caustic),
    );
  }

  factory LensVolumeSliderFrame.manual(
    double value,
    double time, {
    required bool holding,
  }) {
    final muted = value < 0.5 ? 1.0 : 0.0;
    return LensVolumeSliderFrame(
      time: time,
      value: value,
      zoomValue: value,
      lift: holding ? 1 : 0,
      stretch: 0,
      trackStretch: 0,
      flash: 0,
      marble: muted,
      dim: muted,
      squash: 1,
      arcOne: 1 - muted,
      arcTwo: value >= 34 ? 1 : 0,
      slashed: muted,
      caustic: 0.8,
    );
  }

  /// The autoPlay film at [rawTime]: nudge, swipe up with a spring, slide to mute, flick to the
  /// end with a flash, spring back to 52.
  factory LensVolumeSliderFrame.at(double rawTime) {
    final t = _wrap(rawTime);
    final current = _value(t);
    final previous = _value(t - 0.08);
    final speed = (current - previous) / 0.08;
    final stretch = _lead(speed);
    final marble =
        _smooth(_segment(t, 4.10, 4.26)) *
        (1 - _smooth(_segment(t, 5.25, 5.60)));
    final dim =
        _smooth(_segment(t, 4.10, 4.60)) *
        (1 - _smooth(_segment(t, 5.20, 5.70)));
    final squashing = t > 4.1 && t < 5.3
        ? 1 +
              0.045 *
                  math.sin((t - 4.1) * math.pi * 3) *
                  math.exp(-(t - 4.1) * 3)
        : 1.0;
    final flash = t > 6.55
        ? math.exp(-(t - 6.55) / 0.16) * _segment(t, 6.55, 6.58)
        : 0.0;
    final lift =
        _press(t, 0.2, 1.12) +
        _press(t, 2.6, 3.32) +
        _press(t, 5.0, 6.52) +
        _press(t, 6.96, 7.1);
    final muted = marble > 0.5 ? 1.0 : 0.0;
    double a0 = 1, a1 = 1, a2 = 0;
    if (t >= 2.75 && t < 5.2) {
      a0 = current > 0.5 ? 1 : 0;
      a1 = current >= 34 ? 1 : 0;
      a2 = current < 0.5 ? 1 : 0;
    }
    return LensVolumeSliderFrame(
      time: t,
      value: current,
      zoomValue: _zoomValue(t),
      lift: math.min(lift, 1),
      stretch: stretch,
      trackStretch: flash * 10,
      flash: flash,
      marble: marble,
      dim: dim,
      squash: squashing,
      arcOne: a0 * (1 - muted),
      arcTwo: a1,
      slashed: math.max(a2, muted),
      caustic: 0.8 + 0.4 * math.min(speed.abs() / 40, 1),
    );
  }

  /// The plate's slow drift (design points), one turn per loop.
  static (double, double) drift(double t) {
    final a = 2 * math.pi * t / _loop;
    return (8 * math.sin(a), 5 * math.sin(2 * a + 1));
  }

  static double _value(double raw) {
    final t = _wrap(raw);
    if (t < 0.34) return 52;
    if (t < 0.55) return 52 - 2 * _easeOut(_segment(t, 0.34, 0.55));
    if (t < 1.12) {
      final k = _segment(t, 0.55, 1.12);
      final h01 = -2 * k * k * k + 3 * k * k;
      final h11 = k * k * k - k * k;
      return 50 + 30 * h01 + 24 * h11;
    }
    if (t < 2.75) return _spring(t - 1.12, 80, 85, 42.1, 5.5, 170);
    if (t < 4.37) {
      return math.max(
        0,
        85 * (1 - 1.06 * _easeInOutQuad(_segment(t, 2.75, 4.37))),
      );
    }
    if (t < 7.1) {
      return math.min(100, 108 * _easeInOutCubic(_segment(t, 5.2, 6.7)));
    }
    return _spring(t - 7.1, 100, 52, 0, 22.1, 157.9);
  }

  static const _weights = [
    0.04,
    0.10,
    0.16,
    0.18,
    0.17,
    0.14,
    0.10,
    0.07,
    0.04,
  ];

  /// A short causal kernel: the reference's 400 ms critically damped camera response.
  static double _zoomValue(double t) {
    var sum = 0.0;
    for (var i = 0; i < _weights.length; i++) {
      sum += _weights[i] * _value(t - i * 0.05);
    }
    return sum;
  }

  static double _wrap(double t) {
    final r = t.remainder(_loop);
    return r < 0 ? r + _loop : r;
  }

  static double _segment(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double _smooth(double x) => x * x * (3 - 2 * x);
  static double _easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double _easeInOutQuad(double x) =>
      x < 0.5 ? 2 * x * x : 1 - 2 * (1 - x) * (1 - x);
  static double _easeInOutCubic(double x) =>
      x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double _lead(double speed) {
    final x = speed * LensVolumeSliderMetrics.pointsPerUnit * 0.06;
    return x / math.pow(1 + math.pow(x.abs() / 16, 4), 0.25);
  }

  static double _press(double t, double start, double end) {
    if (t < start) return 0;
    if (t < start + 0.12) return _easeOut(_segment(t, start, start + 0.12));
    if (t < end) return 1;
    return math.max(0, _spring(t - end, 1, 0, 0, 12, 220));
  }

  /// Swift's spring: [damping] is a coefficient (mass 1).
  static double _spring(
    double t,
    double from,
    double to,
    double velocity,
    double damping,
    double stiffness,
  ) {
    if (t <= 0) return from;
    final x0 = from - to, w0 = math.sqrt(stiffness), zeta = damping / (2 * w0);
    if (zeta < 1) {
      final wd = w0 * math.sqrt(1 - zeta * zeta), e = math.exp(-zeta * w0 * t);
      return to +
          e *
              (x0 * math.cos(wd * t) +
                  ((velocity + zeta * w0 * x0) / wd) * math.sin(wd * t));
    }
    final e = math.exp(-w0 * t);
    return to + e * (x0 + (velocity + w0 * x0) * t);
  }
}
