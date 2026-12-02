import 'dart:math' as math;
import 'dart:ui';

import '../../../shared/paint_kit.dart';

/// The numbers of the pattern lock, value for value from the Swift `PatternLockInputMetrics`.
abstract final class PatternLockInputMetrics {
  /// A "Z": along the top, down the diagonal, along the bottom.
  static const patternZ = [0, 1, 2, 4, 6, 7, 8];

  /// The wrong guess autoPlay draws first: an "L".
  static const patternL = [0, 3, 6, 7, 8];
  static const minDots = 4;

  // Grid (pt): dots `spacingShare` of the width apart, at most `spacingMax`; the grid's centre at
  // `gridAt` of the height. A finger within `hit` of a dot's centre (share of the spacing) picks it.
  static const spacingShare = .27;
  static const spacingMax = 110.0;
  static const gridAt = .53;
  static const hit = .34;

  // The line: a wide soft glow, a narrower one and a bright core.
  static const glowWidth = 16.0;
  static const coreWidth = 3.5;

  // The open end follows the finger on a spring; a dot it snaps onto springs home, overshooting.
  static const tailStiffness = 650.0;
  static const tailDamping = .72;
  static const snapStiffness = 420.0;
  static const snapDamping = .42;
  static const bow = .04;
  static const bowMax = 46.0;

  // A wrong pattern shakes the grid and holds red, then fades.
  static const shake = 18.0;
  static const shakeHz = 6.0;
  static const shakeDecay = 4.0;
  static const shakeTime = 1.1;
  static const wrongHold = .65;
  static const fadeTime = .3;

  // The right pattern: pulse, collapse, padlock, open, check; the grid comes back after `resetAfter`.
  static const pulseIn = .14;
  static const pulseOut = .34;
  static const collapseAt = .38;
  static const collapseSpring = (duration: .62, ratio: .82);
  static const lockAt = .76;
  static const lockSpring = (duration: .7, ratio: .68);
  static const openAt = 1.38;
  static const openSpring = (duration: .52, ratio: .5);
  static const checkAt = 1.48;
  static const checkTime = .34;
  static const resetAfter = 3.0;
  static const expandSpring = (duration: .7, ratio: .8);

  // autoPlay loop (s): the "L" is drawn and rejected, then the "Z" unlocks and the grid comes back.
  static const loop = 10.0;
  static const wrongAt = .6;
  static const rightAt = 3.7;
  static const segment = .27;
  static const liftAfter = .12;

  /// A touch pauses the loop this long; then it starts over from the empty grid.
  static const userHold = 4.0;

  static double clamp(double x, double lo, double hi) =>
      math.min(hi, math.max(lo, x));

  /// Reanimated's default timing curve, ease in and out (quadratic).
  static double inOutQuad(double t) =>
      t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;

  /// `UnitCurve.bezier(0.23, 1, 0.32, 1)`.
  static double out(double t) => ease(easeOutStrong, t);

  static bool passed(double before, double now, double at) =>
      now >= before ? before < at && now >= at : at > before || at <= now;

  /// The dot halfway between two dots, if the line between them crosses one, else null.
  static int? between(int a, int b) {
    final ra = a ~/ 3, ca = a % 3, rb = b ~/ 3, cb = b % 3;
    if ((ra + rb) % 2 != 0 || (ca + cb) % 2 != 0) return null;
    return (ra + rb) ~/ 2 * 3 + (ca + cb) ~/ 2;
  }
}

/// A point on a spring: position and velocity (semi-implicit Euler step, as the RN frame callback).
class PatternLockInputPoint {
  double x = 0, y = 0, vx = 0, vy = 0;

  void set(double nx, double ny, [double nvx = 0, double nvy = 0]) {
    x = nx;
    y = ny;
    vx = nvx;
    vy = nvy;
  }

  bool get isZero => x == 0 && y == 0 && vx == 0 && vy == 0;

  void step(double gx, double gy, double k, double ratio, double dt) {
    final c = 2 * math.sqrt(k) * ratio;
    vx = vx + (k * (gx - x) - c * vx) * dt;
    vy = vy + (k * (gy - y) - c * vy) * dt;
    x += vx * dt;
    y += vy * dt;
  }
}

/// Where the grid sits on this screen.
class PatternLockInputGrid {
  PatternLockInputGrid(this.width, this.height)
    : spacing = math.min(
        PatternLockInputMetrics.spacingMax,
        width * PatternLockInputMetrics.spacingShare,
      ),
      centre = Offset(width / 2, height * PatternLockInputMetrics.gridAt) {
    for (var k = 0; k < 9; k++) {
      dots.add(centre + Offset((k % 3 - 1) * spacing, (k ~/ 3 - 1) * spacing));
    }
  }

  final double width, height, spacing;
  final Offset centre;
  final dots = <Offset>[];

  bool same(double w, double h) => w == width && h == height;

  /// Where the virtual finger is at `u` (0...1) along a pattern: each stroke eased into its dot.
  Offset along(List<int> pattern, double u) {
    if (pattern.length < 2 || pattern.any((d) => d < 0 || d > 8) || !u.isFinite)
      return centre;
    final strokes = pattern.length - 1;
    final at = PatternLockInputMetrics.clamp(u, 0, 1) * strokes;
    final k = math.min(strokes - 1, at.floor());
    final f = at - k;
    final eased = .45 * f + .55 * f * f * (3 - 2 * f);
    final a = dots[pattern[k]], b = dots[pattern[k + 1]];
    return Offset(a.dx + (b.dx - a.dx) * eased, a.dy + (b.dy - a.dy) * eased);
  }
}

/// Reanimated's `withSpring` with a duration and a damping ratio: the stiffness is solved so the
/// spring's energy falls to the threshold after 1.5 x the duration; each frame moves along the
/// exact solution from where the last one left it.
class PatternLockInputSpring {
  PatternLockInputSpring({
    required double from,
    required this.target,
    required this.velocity,
    required double duration,
    required this.dampingRatio,
  }) {
    final x0 = from - target;
    final v = velocity;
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
    _initialEnergy = energy(x0, velocity, k);
  }

  static const _threshold = 6e-9;
  final double target, dampingRatio;
  double velocity;
  late final double _omega0, _omega1, _stiffness, _initialEnergy;

  /// The value moved on by [dt] from [value], and whether the spring has come to rest.
  (double, bool) step(double value, double dt) {
    if (_initialEnergy == 0 || !_initialEnergy.isFinite) {
      velocity = 0;
      return (target, true);
    }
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
    final now =
        .5 * _stiffness * (target - next) * (target - next) +
        .5 * velocity * velocity;
    if (now / _initialEnergy <= _threshold) {
      velocity = 0;
      return (target, true);
    }
    return (next, false);
  }
}

/// One step of a [PatternLockInputValue] animation.
sealed class PatternLockInputStep {
  const PatternLockInputStep(this.to);
  final double to;
}

class PatternLockInputTiming extends PatternLockInputStep {
  const PatternLockInputTiming(super.to, this.duration, this.curve);
  final double duration;
  final double Function(double) curve;
}

class PatternLockInputSpringStep extends PatternLockInputStep {
  const PatternLockInputSpringStep(super.to, this.duration, this.ratio);
  final double duration, ratio;
}

class _Entry {
  _Entry(this.start, this.steps, this.done);
  final double start;
  final List<PatternLockInputStep> steps;
  final void Function()? done;
}

/// A number driven like a Reanimated shared value: set outright, or animated by timings and
/// duration springs, each optionally delayed. As with `withDelay`, whatever was moving the value
/// keeps moving it until the delay is up; a callback runs when an animation finishes unreplaced.
class PatternLockInputValue {
  PatternLockInputValue(this.value);

  double value;
  // The motion in progress: a timing (from, t) or a spring.
  PatternLockInputStep? _step;
  double _from = 0, _t = 0;
  PatternLockInputSpring? _spring;
  _Entry? _current;
  final _pending = <_Entry>[];

  /// Whether anything is moving the value or waiting to.
  bool get busy => _step != null || _pending.isNotEmpty;

  void set(double next) {
    value = next;
    _step = null;
    _spring = null;
    _current = null;
    _pending.clear();
  }

  /// Starts [steps] (a sequence) after [delay] s from [now]; [done] runs if they finish unreplaced.
  void animate(
    List<PatternLockInputStep> steps, {
    double delay = 0,
    required double now,
    void Function()? done,
  }) {
    final start = now + delay;
    _pending.removeWhere((e) => e.start >= start);
    _pending.add(_Entry(start, List.of(steps), done));
    if (delay <= 0) _begin(_pending.removeLast());
  }

  void _begin(_Entry entry) {
    _pending.removeWhere((e) => e.start <= entry.start);
    _current = entry;
    _next();
  }

  void _next() {
    final entry = _current;
    if (entry == null || entry.steps.isEmpty) {
      _step = null;
      _spring = null;
      return;
    }
    final step = entry.steps.removeAt(0);
    _step = step;
    _from = value;
    _t = 0;
    _spring = switch (step) {
      PatternLockInputSpringStep(:final duration, :final ratio) =>
        PatternLockInputSpring(
          from: value,
          target: step.to,
          velocity: 0,
          duration: duration,
          dampingRatio: ratio,
        ),
      PatternLockInputTiming() => null,
    };
  }

  /// Advances to [now] by [dt] s; returns the callback of an animation that just finished.
  void Function()? step(double now, double dt) {
    if (_pending.isNotEmpty) {
      var first = _pending.first;
      for (final e in _pending) {
        if (e.start < first.start) first = e;
      }
      if (now >= first.start) _begin(first);
    }
    final m = _step;
    if (m == null) return null;
    var finished = false;
    switch (m) {
      case PatternLockInputTiming(:final duration, :final curve):
        _t += dt;
        final p = duration > 0 ? math.min(1.0, _t / duration) : 1.0;
        value = _from + (m.to - _from) * curve(p);
        finished = p >= 1;
      case PatternLockInputSpringStep():
        final r = _spring!.step(value, dt);
        value = r.$1;
        finished = r.$2;
    }
    if (!finished) return null;
    final entry = _current;
    if (entry != null && entry.steps.isNotEmpty) {
      _next();
      return null;
    }
    final done = entry?.done;
    _current = null;
    _step = null;
    _spring = null;
    return done;
  }
}

enum PatternLockInputStatus {
  idle('Connect at least four dots'),
  wrong('Wrong pattern. Try again.'),
  right('Unlocked');

  const PatternLockInputStatus(this.copy);
  final String copy;
}

/// Colours mixed as Reanimated's `interpolateColor`: each channel in linear light (gamma 2.2).
abstract final class PatternLockInputColor {
  static (double, double, double) rgb3(int hex) =>
      (((hex >> 16) & 255) / 255, ((hex >> 8) & 255) / 255, (hex & 255) / 255);

  static double channel(double x, double y, double t) {
    final lx = math.pow(x, 2.2).toDouble(), ly = math.pow(y, 2.2).toDouble();
    return math.pow(lx + (ly - lx) * t, 1 / 2.2).toDouble();
  }

  static (double, double, double) mix(
    (double, double, double) a,
    (double, double, double) b,
    double t,
  ) {
    final k = PatternLockInputMetrics.clamp(t, 0, 1);
    return (
      channel(a.$1, b.$1, k),
      channel(a.$2, b.$2, k),
      channel(a.$3, b.$3, k),
    );
  }
}
