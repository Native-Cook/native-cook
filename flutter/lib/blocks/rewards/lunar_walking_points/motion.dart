import 'dart:math' as math;
import 'dart:ui';

/// The orbit's swing (radians) and the runner's lift envelope (0 on the moon, 1 at the top).
class LwpOrbit {
  const LwpOrbit(this.q, this.envelope);
  final double q, envelope;
  static const rest = LwpOrbit(0, 0);
}

/// The orbit field of LunarWalkingPoints as functions of time: the 8 s loop, the rubber band of a
/// drag and the closed-form settle spring.
abstract final class LwpMotion {
  static const loop = 8.0;
  static const center = Offset(196.5, 496);

  static LwpOrbit loopOrbit(double time) {
    final t = time % loop;
    if (t < 1.2 || t >= 5.8) return LwpOrbit.rest;
    final u = (t - 1.2) / 4.6;
    final s = math.sin(math.pi * u);
    final envelope = s * s;
    return LwpOrbit(.10 * math.sin(2 * math.pi * u) * envelope, envelope);
  }

  static const _soft = .045, _range = .020, _hard = .065;

  static double rubber(double value) {
    final m = value.abs();
    if (m <= _soft) return value;
    final compressed = _soft + _range * (1 - math.exp(-(m - _soft) / _range));
    final r = math.min(_hard, compressed);
    return value < 0 ? -r : r;
  }

  static double rubberDerivative(double value) {
    final m = value.abs();
    if (m <= _soft) return 1;
    final compressed = _soft + _range * (1 - math.exp(-(m - _soft) / _range));
    if (compressed >= _hard - 1e-12) return 0;
    return math.exp(-(m - _soft) / _range);
  }

  static double inverseRubber(double value) {
    final m = math.min(_hard - 1e-10, value.abs());
    if (m <= _soft) return value;
    final raw = _soft - _range * math.log(1 - (m - _soft) / _range);
    return value < 0 ? -raw : raw;
  }

  static const _omega = 12.0, _damping = .85;
  static const _decay = _damping * _omega;
  static final _frequency = _omega * math.sqrt(1 - _damping * _damping);

  static double spring(double time, double origin, double velocity) {
    if (time >= 1.2) return 0;
    return math.exp(-_decay * time) *
        (origin * math.cos(_frequency * time) +
            (velocity + _decay * origin) /
                _frequency *
                math.sin(_frequency * time));
  }

  static bool _bounded(
    double velocity,
    double origin,
    double limit,
    bool ceilingOnly,
  ) {
    final sineCoefficient = (velocity + _decay * origin) / _frequency;
    final derivativeSin = -_decay * sineCoefficient - origin * _frequency;
    final phase = math.atan2(derivativeSin, velocity) + math.pi / 2;
    bool ok(double time) {
      final v = spring(time, origin, velocity);
      return (ceilingOnly ? v : v.abs()) <= limit + 1e-10;
    }

    if (!ok(0) || !ok(1.2)) return false;
    for (var turn = -8; turn <= 8; turn++) {
      final time = (phase + turn * math.pi) / _frequency;
      if (time > 0 && time < 1.2 && !ok(time)) return false;
    }
    return true;
  }

  static double boundedVelocity(
    double velocity,
    double origin, {
    double limit = .065,
    bool ceilingOnly = false,
  }) {
    if (_bounded(velocity, origin, limit, ceilingOnly)) return velocity;
    final sign = velocity < 0 ? -1.0 : 1.0;
    var low = 0.0, high = velocity.abs();
    for (var i = 0; i < 40; i++) {
      final middle = (low + high) / 2;
      if (_bounded(sign * middle, origin, limit, ceilingOnly)) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return sign * low;
  }

  static double envelopeReleaseVelocity(
    double q,
    double envelope,
    double velocity,
  ) {
    final direction = q == 0
        ? (velocity < 0 ? -1.0 : 1.0)
        : (q < 0 ? -1.0 : 1.0);
    final requested = direction * velocity / .06495;
    if ((envelope <= 0 && requested < 0) || (envelope >= 1 && requested > 0))
      return 0;
    return boundedVelocity(requested, envelope, limit: 1, ceilingOnly: true);
  }

  /// A friend's place on the tilted orbit, swung by [q].
  static Offset orbitPoint(Offset p, double q) {
    final dx = p.dx - 196.5, dy = p.dy - 496;
    return Offset(
      196.5 + dx * math.cos(q) - dy / .72 * math.sin(q),
      496 + .72 * dx * math.sin(q) + dy * math.cos(q),
    );
  }
}
