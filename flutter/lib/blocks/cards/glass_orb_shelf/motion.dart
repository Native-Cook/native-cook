import 'dart:math' as math;

/// The 9.6 s loop of Glass Orb Shelf (GlassOrbShelfMotion.swift): the pager's offset, its snap,
/// the rubber band and Reanimated's duration spring, all closed forms.
abstract final class GlassOrbShelfMotion {
  static const loop = 9.6;

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double snap(double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    final e = easeInOut(math.min(1, x / .82));
    return e + (x > .82 ? math.sin((x - .82) / .18 * math.pi) * .025 : 0);
  }

  static const _moves = <(double, double, double, double)>[
    (1.2, 2, 0, 1),
    (3.4, 4.2, 1, 2),
    (5.6, 6.4, 2, 3),
    (7.6, 8.9, 3, 0),
  ];

  /// The pager's page offset (0...3) at loop time [t].
  static double offsetAt(double t) {
    var o = 0.0;
    for (var i = 0; i < _moves.length; i++) {
      final m = _moves[i];
      if (t < m.$1) continue;
      final x = seg(t, m.$1, m.$2);
      o = m.$3 + (m.$4 - m.$3) * (i == 3 ? easeInOut(x) : snap(x));
    }
    return o;
  }

  static double rubber(double value) {
    if (value < 0) return -(-value / (1 - value * 1.6)) * .6;
    if (value > 3) return 3 + (value - 3) / (1 + (value - 3) * 1.6) * .6;
    return value;
  }

  /// Reanimated's cubic Bezier with its non-linear time axis, solved by bisection.
  static double bezier(double x, double x1, double y1, double x2, double y2) {
    double b(double t, double a, double c) =>
        3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * c + t * t * t;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (b(mid, x1, x2) < x) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return b((lo + hi) / 2, y1, y2);
  }

  /// Reanimated 4's duration spring: mass 4, relative energy 6e-9, stiffness bisected against the
  /// critically damped envelope at duration * 1.5.
  static double spring(
    double t, {
    required double from,
    required double to,
    double velocity = 0,
    required double duration,
    required double damping,
  }) {
    if (t <= 0) return from;
    final delta = from - to;
    final v = (to > from && velocity < 0) || (to < from && velocity > 0)
        ? 0.0
        : velocity;
    if (delta == 0 && v == 0) return to;
    const mass = 4.0, threshold = 6e-9;
    final settling = duration * 1.5;
    double energyFraction(double stiffness) {
      final omega = math.sqrt(stiffness / mass) * damping;
      final envelope = math.exp(-omega * settling);
      final x = (delta + (v + delta * omega) * settling) * envelope;
      final vel = x * -omega + (v + delta * omega) * envelope;
      return (stiffness * x * x + mass * vel * vel) /
              (stiffness * delta * delta + mass * v * v) -
          threshold;
    }

    var lo = 2.220446049250313e-16, hi = 8000.0, stiffness = 4000.0;
    for (var i = 0; i < 100; i++) {
      final f = energyFraction(stiffness);
      if (f.abs() <= threshold * 1e-3) break;
      if (f > 0) {
        lo = stiffness;
      } else {
        hi = stiffness;
      }
      stiffness = (lo + hi) / 2;
    }
    final omega = math.sqrt(stiffness / mass),
        wd = omega * math.sqrt(1 - damping * damping);
    final e = math.exp(-damping * omega * t),
        a = (v + damping * omega * delta) / wd;
    final fragment = e * (delta * math.cos(wd * t) + a * math.sin(wd * t));
    final vel =
        -damping * omega * fragment +
        e *
            ((v + damping * omega * delta) * math.cos(wd * t) -
                wd * delta * math.sin(wd * t));
    final ratio =
        (stiffness * fragment * fragment + mass * vel * vel) /
        (stiffness * delta * delta + mass * velocity * velocity);
    return ratio <= threshold ? to : to + fragment;
  }

  /// The contents' lean in the loop: Swift filters the pager's speed once a frame
  /// (`aim += (aim' - aim) * dt * 9`); replayed here at 60 Hz over the last 0.8 s so the loop
  /// frame is a pure function of [t] and closes at the seam.
  static double leanAt(double t) {
    const dt = 1 / 60;
    var filtered = 0.0;
    var previous = offsetAt((t - 48 * dt) % loop);
    for (var i = 47; i >= 0; i--) {
      final value = offsetAt((t - i * dt) % loop);
      final aim = (-(value - previous) / dt * .16).clamp(-.5, .5);
      filtered += (aim - filtered) * math.min(1, dt * 9);
      previous = value;
    }
    return filtered;
  }
}
