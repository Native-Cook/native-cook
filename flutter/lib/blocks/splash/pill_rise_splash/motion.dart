import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart';

/// Swift's `PillRiseSplashMetrics`: sizes, timings and the autoplay script.
abstract final class PillRiseMotion {
  // The capsule: `pillWidth` wide, its top a half circle. The splash's progress `s` runs 0 (hidden
  // under the bottom edge) → `peek` → 0.48 (risen to 30 % of the screen) → 0.68 (touching the top)
  // → 1 (the whole screen).
  static const pillWidth = 68.0;
  static const peek = 0.12;
  static const buttonRadius = 24.0;
  static const peekLift = 64.0;
  static const dragSpan = 0.85;
  static const commitAt = 0.42;
  static const throwTime = 0.22;
  static const dragSlop = 6.0;
  static const tapMax = 0.4;
  static const ctaTapMax = 0.6;
  static const peekTime = 0.52;
  static const riseTime = 1.5;
  static const boardDelay = 0.12;
  static const boardTime = 1.4;
  static const exitTime = 0.65;
  static const logoTime = 0.52;

  static const rubberLimit = 160.0;
  static const jarK = 220.0;
  static const jarC = 13.0;
  static const jarGrab = 90.0;
  static const coinLine = 34.0;
  static const coinDX = [-14.0, 11.0, -7.0, 16.0, -10.0];

  // The autoplay script (s). One loop starts and ends on the resting splash.
  static const loop = 11.0;
  static const peekAt = 0.6;
  static const riseAt = 1.4;
  static const coinAt = [4.5, 5.25, 5.95, 6.7, 7.4];
  static const coinJar = [0, 2, 1, 0, 2];
  static const pressAt = 9.0;
  static const exitAt = 9.15;
  static const userHold = 4.0;
  static const resumeSplash = peekAt - 0.2;
  static const resumeBoard = 8.2;

  static const headlineSize = 42.0;
  static const headlineLine = 41.0;

  static const stageRefWidth = 402.0;
  static const stageRefHeight = 470.0;

  // An invented mark: two slanted bars passing each other, like a transfer.
  static const markSize = 64.0;
  static const markScale = 1.35;
  static const markSkew = -0.22;

  static const ctaHeight = 56.0;
  static const ctaLeft = 20.0;

  static const easeOutCurve = Cubic(.23, 1, .32, 1);
  static const riseCurve = Cubic(.6, 0, .3, 1);
  static const exitCurve = Cubic(.77, 0, .175, 1);
  static const easeInOutCurve = Cubic(.65, 0, .35, 1);

  static double easeOut(double p) => _ends(easeOutCurve, p);
  static double riseEase(double p) => _ends(riseCurve, p);
  static double exitEase(double p) => _ends(exitCurve, p);
  static double easeInOut(double p) => _ends(easeInOutCurve, p);
  static double linear(double p) => p;

  static double _ends(Curve c, double p) =>
      p <= 0 ? 0 : (p >= 1 ? 1 : c.transform(p));

  static double seg(double v, double a, double b) =>
      math.min(1, math.max(0, (v - a) / (b - a)));

  /// Past [limit], a pull gives less and less.
  static double rubber(double d, double limit) {
    final a = d.abs();
    final sign = d > 0 ? 1.0 : (d < 0 ? -1.0 : 0.0);
    return sign * (a < limit ? a : limit + (a - limit) * .3);
  }

  /// Piecewise linear interpolation, clamped at both ends.
  static double lerp(double x, List<double> input, List<double> output) {
    if (x <= input[0]) return output[0];
    for (var i = 1; i < input.length; i++) {
      if (x <= input[i]) {
        final p = (x - input[i - 1]) / (input[i] - input[i - 1]);
        return output[i - 1] + (output[i] - output[i - 1]) * p;
      }
    }
    return output[output.length - 1];
  }

  /// Reanimated's default timing curve, ease in and out (quadratic).
  static double standard(double p) =>
      p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
}

typedef _M = PillRiseMotion;

/// Reanimated's `withSpring` with a duration and a damping ratio, stepped a frame at a time.
class PillRiseSpring {
  PillRiseSpring({
    required double from,
    required this.target,
    required double velocity,
    required double duration,
    required this.dampingRatio,
    required this.clamp,
  }) {
    var v = velocity;
    if ((target > from && v < 0) || (target < from && v > 0)) v = 0;
    this.velocity = v;
    final x0 = from - target;
    final zeta = dampingRatio;
    final settling = duration * 1.5;
    double energy(double x, double v, double k) => .5 * k * x * x + .5 * v * v;
    double difference(double k) {
      final w = math.sqrt(k) * zeta;
      final e = math.exp(-w * settling);
      final xt = (x0 + (v + x0 * w) * settling) * e;
      final vt = (x0 + (v + x0 * w) * settling) * e * -w + (v + x0 * w) * e;
      return energy(xt, vt, k) / energy(x0, v, k) - _threshold;
    }

    var low = 2.220446049250313e-16;
    var high = 8e3;
    final rising = difference(high) >= difference(low);
    var k = (low + high) / 2;
    var left = 100;
    while ((difference(k)).abs() > _threshold * 1e-3 && left > 0) {
      left -= 1;
      if ((difference(k) < 0) == rising) {
        low = k;
      } else {
        high = k;
      }
      k = (low + high) / 2;
    }
    if (!k.isFinite) k = 170;
    _stiffness = k;
    _omega0 = math.sqrt(k);
    _omega1 = zeta < 1 ? _omega0 * math.sqrt(1 - zeta * zeta) : 0;
    _initialEnergy = energy(x0, v, k);
  }

  static const _threshold = 6e-9;
  final double target, dampingRatio;
  final bool clamp;
  double velocity = 0;
  late final double _stiffness, _omega0, _omega1, _initialEnergy;

  /// The value [dt] seconds on from [value], and whether the spring has come to rest.
  (double, bool) step(double value, double dt) {
    if (_initialEnergy == 0 || !_initialEnergy.isFinite) return (target, true);
    final start = value;
    final zeta = dampingRatio;
    final x0 = value - target;
    final v0 = velocity;
    double next;
    if (zeta < 1) {
      final sin1 = math.sin(_omega1 * dt), cos1 = math.cos(_omega1 * dt);
      final envelope = math.exp(-zeta * _omega0 * dt);
      final frag =
          envelope *
          (sin1 * ((v0 + zeta * _omega0 * x0) / _omega1) + x0 * cos1);
      next = target + frag;
      velocity =
          -zeta * _omega0 * frag +
          envelope * (cos1 * (v0 + zeta * _omega0 * x0) - _omega1 * x0 * sin1);
    } else {
      final envelope = math.exp(-_omega0 * dt);
      next = target + envelope * (x0 + (v0 + _omega0 * x0) * dt);
      velocity =
          envelope * -_omega0 * (x0 + (v0 + _omega0 * x0) * dt) +
          envelope * (v0 + _omega0 * x0);
    }
    if (clamp && (start - target) * (next - target) < 0) {
      velocity = 0;
      return (target, true);
    }
    final energy =
        .5 * _stiffness * (target - next) * (target - next) +
        .5 * velocity * velocity;
    if (energy / _initialEnergy <= _threshold) {
      velocity = 0;
      return (target, true);
    }
    return (next, false);
  }
}

/// A number driven like a Reanimated shared value: set outright, or animated by a (delayed) timing
/// curve or a spring, stepped by the block's clock. A finished animation hands back its callback.
class PillRiseValue {
  PillRiseValue(this.value);

  double value;
  PillRiseSpring? _spring;
  bool _timing = false;
  double? _from;
  double _to = 0, _start = 0, _duration = 0;
  double Function(double) _curve = _M.linear;
  void Function()? _done;

  bool get isAnimating => _spring != null || _timing;

  void set(double v) {
    value = v;
    stop();
  }

  void stop() {
    _spring = null;
    _timing = false;
    _done = null;
  }

  void timing(
    double target, {
    required double duration,
    double delay = 0,
    required double now,
    required double Function(double) curve,
    void Function()? then,
  }) {
    _spring = null;
    _timing = true;
    _from = delay > 0 ? null : value;
    _to = target;
    _start = now + delay;
    _duration = duration;
    _curve = curve;
    _done = then;
  }

  void spring(
    double target, {
    required double velocity,
    required double duration,
    required double dampingRatio,
    bool clamp = false,
    void Function()? then,
  }) {
    _timing = false;
    _spring = PillRiseSpring(
      from: value,
      target: target,
      velocity: velocity,
      duration: duration,
      dampingRatio: dampingRatio,
      clamp: clamp,
    );
    _done = then;
  }

  /// Steps the value to block time [now]; returns the callback of an animation that just finished.
  void Function()? step(double dt, double now) {
    var finished = false;
    final spring = _spring;
    if (spring != null) {
      final (next, done) = spring.step(value, dt);
      value = next;
      finished = done;
      if (done) _spring = null;
    } else if (_timing) {
      if (now < _start) return null;
      final origin = _from ??= value;
      final p = _duration <= 0
          ? 1.0
          : ((now - _start) / _duration).clamp(0.0, 1.0);
      value = origin + (_to - origin) * _curve(p);
      if (p >= 1) {
        finished = true;
        _timing = false;
      }
    } else {
      return null;
    }
    if (!finished) return null;
    final callback = _done;
    _done = null;
    return callback;
  }
}

/// One jar of the scene, in pt for a 402 pt wide screen (scaled by the layout).
class PillRiseJarSpec {
  const PillRiseJarSpec(
    this.x,
    this.y,
    this.body,
    this.height,
    this.mouth,
    this.tilt,
    this.period,
    this.phase,
  );
  final double x, y, body, height, mouth, tilt, period, phase;
}

/// Swift's `PillRiseSplashJars` constants.
abstract final class PillRiseJars {
  static const specs = [
    PillRiseJarSpec(8, -150, 82, 120, 48, .1, 3.1, .4),
    PillRiseJarSpec(96, -58, 96, 142, 58, .17, 3.6, 2.1),
    PillRiseJarSpec(-92, -30, 116, 168, 66, -.21, 3.3, 4.0),
  ];

  static const coinSlots = 5;
  static const coinHover = .32;
  static const coinSink = 8.0;
  static const coinGravity = 1900.0;
  static const coinRadius = 12.0;
  static const coinEdge = 2.4;
  static const spin = 7.0;
  static const spinFall = 9.0;
  static const lip = 4.0;
  static const rimSquash = .34;
  static const glazeZoom = 1.7;
  static const dip = 7.0;
  static const dipFreq = 19.0;
  static const dipDecay = 6.0;
  static const bob = 6.0;
  static const wobble = .025;
  static const appearFrom = .2;
  static const appearSpan = .4;
  static const appearLag = .09;
  static const tiltPerSpeed = .00035;
  static const tiltMax = .4;

  /// Seconds from a coin's appearance to the moment it drops through the rim of a jar [drop] pt below.
  static double landingTime(double drop) =>
      coinHover + math.sqrt(2 * math.max(0, drop - coinSink) / coinGravity);
}

/// The jar's outline in its own space: the origin is the centre of the mouth.
class PillRiseJarGeometry {
  PillRiseJarGeometry(PillRiseJarSpec spec, double k) {
    final rin = spec.mouth / 2 * k;
    final rout = rin + PillRiseJars.lip * k;
    final ry = rin * PillRiseJars.rimSquash;
    final ryo = rout * PillRiseJars.rimSquash;
    final bw = spec.body / 2 * k;
    final h = spec.height * k;
    final neck = rout * .9;
    final neckY = h * .14;
    final collar = 7 * k;
    opening = Rect.fromLTWH(-rin, -ry, rin * 2, ry * 2);
    back = Rect.fromLTWH(-rout, -ryo, rout * 2, ryo * 2);
    body = Path()
      ..moveTo(-rout, 0)
      ..lineTo(-rin, 0)
      ..arcTo(opening, math.pi, -math.pi, false)
      ..lineTo(rout, 0)
      ..lineTo(rout, collar)
      ..lineTo(neck, collar + 3 * k)
      ..lineTo(neck, neckY)
      ..cubicTo(neck, neckY + h * .1, bw, neckY + h * .04, bw, neckY + h * .24)
      ..cubicTo(bw * 1.03, h * .62, bw, h * .86, bw * .84, h - 4 * k)
      ..quadraticBezierTo(0, h + ry * 1.5, -bw * .84, h - 4 * k)
      ..cubicTo(-bw, h * .86, -bw * 1.03, h * .62, -bw, neckY + h * .24)
      ..cubicTo(-bw, neckY + h * .04, -neck, neckY + h * .1, -neck, neckY)
      ..lineTo(-neck, collar + 3 * k)
      ..lineTo(-rout, collar)
      ..close();
    rimFront = Path()..arcTo(opening, math.pi, -math.pi, true);
    lipFront = Path()
      ..arcTo(back, 172 * math.pi / 180, -164 * math.pi / 180, true);
    bounds = Rect.fromLTWH(-bw * 1.05, -ryo, bw * 2.1, h + ryo + ry * 1.5);
    half = bw;
    height = h;
  }

  late final Path body, rimFront, lipFront;
  late final Rect back, opening, bounds;
  late final double half, height;
}

/// A jar placed on screen: the centre of its mouth at rest and the fall a coin makes to its rim.
class PillRisePlacedJar {
  PillRisePlacedJar(this.spec, this.geometry, this.x, this.y, this.drop);
  final PillRiseJarSpec spec;
  final PillRiseJarGeometry geometry;
  final double x, y, drop;
  double get mid => y + geometry.height / 2;
}

/// Where everything sits for a screen size: the splash's capsule and the board, bottom up.
class PillRiseLayout {
  PillRiseLayout(this.width, this.height, this.top, this.bottom, this.lines);
  final double width, height, top, bottom;
  final int lines;

  double get ctaTop => height - math.max(bottom, 16) - 8 - _M.ctaHeight;
  double get ctaWidth => width - _M.ctaLeft * 2;
  double get linkTop => ctaTop - 52;
  double get headlineTop => linkTop - 18 - _M.headlineLine * lines - 6;
  double get barTop => top + 14;
  double get stageTop => barTop + 24;
  double get stageBottom => headlineTop - 16;
  double get stageMid => (stageTop + stageBottom) / 2;
  double get k => math.min(
    math.min(
      width / _M.stageRefWidth,
      (stageBottom - stageTop) / _M.stageRefHeight,
    ),
    1.25,
  );
  double get peekTop =>
      height - math.max(bottom, 12) - _M.peekLift - _M.buttonRadius - 10;
  Rect get ctaRect => Rect.fromLTWH(_M.ctaLeft, ctaTop, ctaWidth, _M.ctaHeight);

  late final List<PillRisePlacedJar> jars = [
    for (final spec in PillRiseJars.specs)
      () {
        final x = width / 2 + spec.x * k;
        final y = stageMid + spec.y * k;
        return PillRisePlacedJar(
          spec,
          PillRiseJarGeometry(spec, k),
          x,
          y,
          y - (stageTop + _M.coinLine),
        );
      }(),
  ];

  bool same(double w, double h, double t, double b, int l) =>
      w == width && h == height && t == top && b == bottom && l == lines;
}

/// A coin in flight: when it appeared (block time, s), the jar it falls into and its sideways offset.
class PillRiseCoin {
  double t0 = -100, dx = 0;
  int jar = 0;
  bool user = false;
}
