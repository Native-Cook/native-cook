import 'dart:math' as math;

/// The film's look at one moment (CardVacuumSealMotion.Look).
class CardVacuumSealLook {
  double p = 1, press = 0, flash = 0, puff = 0, settle = 1;
  double glint = 0, sweep = -1, sweepK = 0, tug = 0, tugSide = 0, discGlint = 0;

  void reset() {
    p = 1;
    press = flash = puff = 0;
    settle = 1;
    glint = 0;
    sweep = -1;
    sweepK = tug = tugSide = discGlint = 0;
  }
}

/// The reference's analytic timeline; all values remain in its 402 × 874 design space.
abstract final class CardVacuumSealMotion {
  static const loop = 6.0;
  static const lightAzimuth = 315 * math.pi / 180;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double wrap(double t) {
    final m = t.remainder(loop);
    return m < 0 ? m + loop : m;
  }

  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double smooth(double v) {
    final x = clamp(v);
    return x * x * (3 - 2 * x);
  }

  static double band(double a, double b, double x) => smooth(seg(x, a, b));

  static double bezier(double x1, double y1, double x2, double y2, double x) {
    final v = clamp(x);
    var t = v;
    for (var i = 0; i < 6; i++) {
      final it = 1 - t;
      final fx = 3 * it * it * t * x1 + 3 * it * t * t * x2 + t * t * t - v;
      final dx =
          3 * it * it * x1 + 6 * it * t * (x2 - x1) + 3 * t * t * (1 - x2);
      if (dx.abs() < 1e-6) break;
      t = clamp(t - fx / dx);
    }
    final it = 1 - t;
    return 3 * it * it * t * y1 + 3 * it * t * t * y2 + t * t * t;
  }

  static double easeOut(double v) => bezier(.2, .8, .2, 1, v);
  static double easeInOut(double v) => bezier(.65, 0, .35, 1, v);

  static double springAt(double t, double response, double zeta) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / response;
    if (zeta >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(1 - zeta * zeta);
    return 1 -
        math.exp(-zeta * w * t) *
            (math.cos(wd * t) + zeta * w / wd * math.sin(wd * t));
  }

  static double bump(double t, double a, double b) =>
      math.sin(math.pi * seg(t, a, b));

  static double labelAt(double t) => t < 3.45
      ? 1 - easeInOut(seg(t, .24, .62))
      : easeInOut(seg(t, 3.45, 3.83));

  static double fingerP(double x, double y) {
    final ux = math.min(1.3, math.max(-1.3, x / 177)) * .5 + .5;
    final uy = math.min(1.3, math.max(-1.3, y / 111.5)) * .5 + .5;
    return .3 + .7 * clamp(clamp(.42 * ux + .58 * uy) + .1);
  }

  static double creaseAmp(double speed) =>
      .8 + .45 * smooth((speed - .9) / (2.2 - .9));

  static double tugAt(double t) => t <= 0
      ? 0
      : smooth(t / .07) * (1 - springAt(math.max(t - .07, 0), .39, .434));

  static double pAt(double t) {
    if (t < .2) return 1;
    if (t < .73) return 1 - .7 * bezier(.45, 0, .55, 1, seg(t, .2, .73));
    if (t < 1) return .3 * (1 - bezier(.32, 0, .67, 0, seg(t, .73, 1)));
    if (t < 1.25) return 0;
    if (t < 1.6) return .3 * seg(t, 1.25, 1.6);
    if (t < 2.05) return .3 + .36 * seg(t, 1.6, 2.05);
    if (t < 3.05) {
      final tau = t - 2.05,
          env = smooth(tau / .12) * (1 - smooth((tau - .88) / .12));
      return .66 + .02 * env * math.sin(2 * math.pi * 1.2 * tau);
    }
    if (t < 3.45) return .66 + .34 * seg(t, 3.05, 3.45);
    return 1;
  }

  /// Writes the film's look at loop time [t] into [l] (no allocation per frame).
  static void lookAt(double t, CardVacuumSealLook l) {
    final hold = smooth(seg(t, 1.2, 1.28)) * (1 - smooth(seg(t, 3.45, 3.57)));
    final off =
        smooth(seg(t, 2.05, 2.2)) * (1 - smooth(seg(t, 2.85, 3.05))) * .55;
    l.reset();
    l.p = pAt(t);
    l.press = math.max(bump(t, .12, .4), hold * (1 - off));
    l.flash = bump(t, 1.2, 1.52) + .6 * bump(t, .12, .42);
    l.puff = bump(t, .58, .88);
    l.settle = t >= 3.45
        ? 1 + .03 * (1 - springAt(t - 3.45, .42, .55))
        : 1 + .03 * smooth(seg(t, 3.05, 3.45));
    l.glint = bump(t, 3.45, 3.7);
    if (t < .9) {
      l.sweep = -1 + 2 * easeInOut(seg(t, 0, .9));
      l.sweepK = .8 * bump(t, 0, .9);
    } else if (t >= 2.05 && t < 3.05) {
      l.sweep = -.6 + .9 * easeInOut(seg(t, 2.05, 3.05));
      l.sweepK = .6 * bump(t, 2.05, 3.05);
    } else if (t >= 4 && t < 5) {
      l.sweep = -1 + 2 * easeInOut(seg(t, 4, 5));
      l.sweepK = .8 * bump(t, 4, 5);
    }
    l.tug = tugAt(t - 3.45);
    l.tugSide = tugAt(t - 3.45 - .04);
    l.discGlint = bump(t, 3.51, 3.63);
  }

  static double lightDrift(double t) =>
      .06 * math.sin(2 * math.pi * t / loop) +
      .025 * math.sin(4 * math.pi * t / loop + 1.3);
}

enum CardVacuumSealCurve { standard, label, toggle }

/// One step of a channel's script: a timing, a spring (target, damping, stiffness, velocity) or a delay.
class CardVacuumSealStep {
  const CardVacuumSealStep.timing(this.target, this.duration, this.curve)
    : kind = 0,
      damping = 0,
      stiffness = 0,
      velocity = 0;
  const CardVacuumSealStep.spring(
    this.target,
    this.damping,
    this.stiffness,
    this.velocity,
  ) : kind = 1,
      duration = 0,
      curve = CardVacuumSealCurve.standard;
  const CardVacuumSealStep.delay(this.duration)
    : kind = 2,
      target = 0,
      damping = 0,
      stiffness = 0,
      velocity = 0,
      curve = CardVacuumSealCurve.standard;
  final int kind;
  final double target, duration, damping, stiffness, velocity;
  final CardVacuumSealCurve curve;
}

/// Interruptible scalar channel with the reference's mass/stiffness/damping and timing curves
/// (CardVacuumSealAnimation): closed forms of the time since the step started.
class CardVacuumSealChannel {
  CardVacuumSealChannel(this.value);
  double value;
  double _startValue = 0, _started = 0, _springSpeed = 0, _inheritedSpeed = 0;
  final _steps = <CardVacuumSealStep>[];
  bool get moving => _steps.isNotEmpty;

  void set(double x) {
    value = x;
    _steps.clear();
    _springSpeed = 0;
    _inheritedSpeed = 0;
  }

  void animate(List<CardVacuumSealStep> steps, double at) {
    value = sample(at);
    _inheritedSpeed = _springSpeed;
    _startValue = value;
    _started = at;
    _steps
      ..clear()
      ..addAll(steps);
  }

  double sample(double time) {
    while (_steps.isNotEmpty) {
      final s = _steps.first;
      final t = math.max(0.0, time - _started);
      switch (s.kind) {
        case 2:
          if (t < s.duration) return value;
          _started = time;
        case 0:
          _springSpeed = 0;
          _inheritedSpeed = 0;
          final x = CardVacuumSealMotion.clamp(t / math.max(s.duration, 1e-9));
          final k = switch (s.curve) {
            CardVacuumSealCurve.standard =>
              x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2,
            CardVacuumSealCurve.label => CardVacuumSealMotion.easeInOut(x),
            CardVacuumSealCurve.toggle => CardVacuumSealMotion.bezier(
              .4,
              0,
              .3,
              1,
              x,
            ),
          };
          value = _startValue + (s.target - _startValue) * k;
          if (t < s.duration) return value;
          value = s.target;
          _started = time;
        default:
          final supplied = s.velocity + _inheritedSpeed;
          final initialSpeed =
              (s.target > _startValue && supplied < 0) ||
                  (s.target < _startValue && supplied > 0)
              ? 0.0
              : supplied;
          final a = s.damping / 2,
              w2 = s.stiffness - a * a,
              d = _startValue - s.target;
          double displacement, speed;
          if (w2 > 0) {
            final w = math.sqrt(w2), b = (initialSpeed + a * d) / w;
            final wave = d * math.cos(w * t) + b * math.sin(w * t);
            displacement = math.exp(-a * t) * wave;
            speed =
                math.exp(-a * t) *
                (-a * wave + w * (-d * math.sin(w * t) + b * math.cos(w * t)));
          } else if (w2.abs() < 1e-9) {
            final b = initialSpeed + a * d;
            displacement = math.exp(-a * t) * (d + b * t);
            speed = math.exp(-a * t) * (b - a * (d + b * t));
          } else {
            final w = math.sqrt(-w2), r1 = -a + w, r2 = -a - w;
            final c1 = (initialSpeed - r2 * d) / (r1 - r2), c2 = d - c1;
            displacement = c1 * math.exp(r1 * t) + c2 * math.exp(r2 * t);
            speed = r1 * c1 * math.exp(r1 * t) + r2 * c2 * math.exp(r2 * t);
          }
          value = s.target + displacement;
          _springSpeed = speed;
          // Reanimated's initial energy uses the supplied config velocity (not inherited inertia).
          final energy =
              speed * speed + s.stiffness * displacement * displacement;
          final initial = s.velocity * s.velocity + s.stiffness * d * d;
          if (initial > 0 && energy / initial > 6e-9) return value;
          value = s.target;
          _started = time;
      }
      _steps.removeAt(0);
      _startValue = value;
      _inheritedSpeed = 0;
      _springSpeed = 0;
    }
    return value;
  }
}
