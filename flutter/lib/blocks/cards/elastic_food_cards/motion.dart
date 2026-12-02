import 'dart:math' as math;
import 'dart:typed_data';

import 'tracks.dart';

/// The reference's maths helpers.
abstract final class EfcMath {
  static double clamp(double x, [double a = 0, double b = 1]) =>
      x < a ? a : (x > b ? b : x);
  static double mix(double a, double b, double u) => a + (b - a) * u;
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double smoother(double x) {
    final u = clamp(x);
    return u * u * u * (10 + u * (-15 + 6 * u));
  }

  static double smootherSlope(double x) {
    final u = clamp(x);
    return 30 * u * u * (1 - u) * (1 - u);
  }

  /// Linear through the measured hover range, with C2 joins into the two flat limits.
  static double softClamp(double x) {
    final u = clamp(x);
    const edge = .15;
    double end(double t) => t * t * t * (6 + t * (-8 + 3 * t));
    if (u < edge) return edge * end(u / edge);
    if (u > 1 - edge) return 1 - edge * end((1 - u) / edge);
    return u;
  }

  static (double, double) rotated(double x, double y, double degrees) {
    final a = degrees * math.pi / 180;
    return (
      x * math.cos(a) - y * math.sin(a),
      x * math.sin(a) + y * math.cos(a),
    );
  }

  /// Position and velocity of a unit-mass underdamped follower after a retarget.
  static (double, double) oscillator(
    double x,
    double v, {
    required double target,
    required double time,
    required double damping,
    required double omega,
  }) {
    if (time <= 0) return (x, v);
    final a = damping * omega,
        d = omega * math.sqrt(1 - damping * damping),
        b = (v + a * (x - target)) / d;
    final c = math.cos(d * time),
        s = math.sin(d * time),
        e = math.exp(-a * time);
    final f = (x - target) * c + b * s;
    return (target + e * f, e * (-a * f - (x - target) * d * s + b * d * c));
  }

  static (double, double) hermite(
    double x,
    double v,
    double y,
    double w,
    double elapsed,
    double duration,
  ) {
    final u = clamp(elapsed / duration), u2 = u * u, u3 = u2 * u;
    final position =
        (2 * u3 - 3 * u2 + 1) * x +
        (u3 - 2 * u2 + u) * duration * v +
        (-2 * u3 + 3 * u2) * y +
        (u3 - u2) * duration * w;
    final velocity =
        ((6 * u2 - 6 * u) * x +
            (3 * u2 - 4 * u + 1) * duration * v +
            (-6 * u2 + 6 * u) * y +
            (3 * u2 - 2 * u) * duration * w) /
        duration;
    return (position, velocity);
  }

  static double rubber(double q) {
    if (q >= 0 && q <= 1) return q;
    final edge = q < 0 ? 0.0 : 1.0, over = (q - edge) * 148;
    return edge + .55 * over / (1 + over.abs() / 120) / 148;
  }
}

/// One frame: the six band offsets (q, in 148 pt units) and the hand / relief values, with velocities.
class EfcFrame {
  EfcFrame();

  final q = Float64List(6);
  final qVel = Float64List(6);

  /// handBX, handBY, handAngle, handAlpha, grip, gatherX, gatherY, reliefAmplitude, fanWidth, tailY.
  final values = Float64List.fromList([198, -90, 0, 0, 0, 190, -90, 0, 0, 120]);
  final scalarVel = Float64List(10);

  double get handBX => values[0];
  set handBX(double v) => values[0] = v;
  double get handBY => values[1];
  set handBY(double v) => values[1] = v;
  double get handAngle => values[2];
  set handAngle(double v) => values[2] = v;
  double get handAlpha => values[3];
  set handAlpha(double v) => values[3] = v;
  double get grip => values[4];
  set grip(double v) => values[4] = v;
  double get gatherX => values[5];
  set gatherX(double v) => values[5] = v;
  double get gatherY => values[6];
  set gatherY(double v) => values[6] = v;
  double get reliefAmplitude => values[7];
  set reliefAmplitude(double v) => values[7] = v;
  double get fanWidth => values[8];
  set fanWidth(double v) => values[8] = v;
  double get tailY => values[9];
  set tailY(double v) => values[9] = v;

  EfcFrame copy() {
    final f = EfcFrame();
    f.q.setAll(0, q);
    f.qVel.setAll(0, qVel);
    f.values.setAll(0, values);
    f.scalarVel.setAll(0, scalarVel);
    return f;
  }

  EfcFrame mixed(EfcFrame other, double u) {
    final f = EfcFrame();
    for (var i = 0; i < 6; i++) {
      f.q[i] = EfcMath.mix(q[i], other.q[i], u);
      f.qVel[i] = EfcMath.mix(qVel[i], other.qVel[i], u);
    }
    for (var i = 0; i < 10; i++) {
      f.values[i] = EfcMath.mix(values[i], other.values[i], u);
      f.scalarVel[i] = EfcMath.mix(scalarVel[i], other.scalarVel[i], u);
    }
    return f;
  }

  EfcFrame bridged(EfcFrame other, double elapsed, double duration) {
    final f = copy();
    for (var i = 0; i < 6; i++) {
      final p = EfcMath.hermite(
        q[i],
        qVel[i],
        other.q[i],
        other.qVel[i],
        elapsed,
        duration,
      );
      f.q[i] = p.$1;
      f.qVel[i] = p.$2;
    }
    for (var i = 0; i < 10; i++) {
      final p = EfcMath.hermite(
        values[i],
        scalarVel[i],
        other.values[i],
        other.scalarVel[i],
        elapsed,
        duration,
      );
      f.values[i] = p.$1;
      f.scalarVel[i] = p.$2;
    }
    return f;
  }

  /// The menu pulled to [q] (0 closed, 1 fully down) with the hand holding it.
  static EfcFrame open(double q, {double angle = 0}) {
    final f = EfcFrame();
    f.q.fillRange(0, 6, q);
    f.handBX = 204;
    f.handBY = -90 + 286 * q;
    f.handAngle = angle;
    f.handAlpha = EfcMath.smoother((f.handBY - 20) / 26);
    final contact = EfcMath.rotated(4, 16, angle);
    f.gatherX = f.handBX - contact.$1;
    f.gatherY = f.handBY - contact.$2;
    f.tailY = 263;
    return f;
  }
}

/// The 16/3 s film from the measured keys, and the recovery after a touch.
abstract final class ElasticFoodCardsMotion {
  static const double loop = 16 / 3;

  static (double, double) _sample(Float64List keys, double t) {
    final n = keys.length ~/ 3;
    if (t <= keys[0]) return (keys[1], keys[2]);
    if (t >= keys[(n - 1) * 3])
      return (keys[(n - 1) * 3 + 1], keys[(n - 1) * 3 + 2]);
    var lo = 0, hi = n - 1;
    while (hi - lo > 1) {
      final m = (lo + hi) ~/ 2;
      if (keys[m * 3] <= t) {
        lo = m;
      } else {
        hi = m;
      }
    }
    return EfcMath.hermite(
      keys[lo * 3 + 1],
      keys[lo * 3 + 2],
      keys[hi * 3 + 1],
      keys[hi * 3 + 2],
      t - keys[lo * 3],
      keys[hi * 3] - keys[lo * 3],
    );
  }

  static Float64List _pchip(List<List<double>> points) {
    final out = Float64List(points.length * 3);
    for (var i = 0; i < points.length; i++) {
      out[i * 3] = points[i][0];
      out[i * 3 + 1] = points[i][1];
    }
    for (var i = 1; i < points.length - 1; i++) {
      final h0 = points[i][0] - points[i - 1][0],
          h1 = points[i + 1][0] - points[i][0];
      final a = (points[i][1] - points[i - 1][1]) / h0,
          b = (points[i + 1][1] - points[i][1]) / h1;
      if (a * b > 0) {
        final w0 = 2 * h1 + h0, w1 = h1 + 2 * h0;
        out[i * 3 + 2] = (w0 + w1) / (w0 / a + w1 / b);
      }
    }
    return out;
  }

  static final _tail = _pchip(const [
    [0, 263],
    [.8, 263],
    [.9, 260],
    [1, 255],
    [1.1, 251],
    [1.2, 253],
    [1.3, 255],
    [1.4, 205],
    [1.5, 160],
    [1.6, 120],
    [3.4, 120],
    [3.8, 263],
    [16 / 3, 263],
  ]);

  /// The frame at the measured source's own time (rephased by 2.2 s).
  static EfcFrame source(double time) {
    var native = (time - 2.2) % loop;
    if (native < 0) native += loop;
    return frame(native);
  }

  static EfcFrame frame(double time) {
    final t = math.max(0.0, time) % loop;
    final tracks = elasticFoodCardsTracks;
    final f = EfcFrame();
    for (var i = 0; i < 5; i++) {
      final s = _sample(tracks[i], t);
      f.q[i] = s.$1;
      f.qVel[i] = s.$2;
    }
    f.q[5] = f.q[4];
    f.qVel[5] = f.qVel[4];
    // Tracks 5...12 -> values 0, 1, 2, 4, 5, 6, 7, 8.
    const slots = [0, 1, 2, 4, 5, 6, 7, 8];
    for (var k = 0; k < 8; k++) {
      final s = _sample(tracks[5 + k], t);
      f.values[slots[k]] = s.$1;
      f.scalarVel[slots[k]] = s.$2;
    }
    // During the last 15 % of finger closure, lock the visible fingertip landmark to the gather.
    final u = EfcMath.clamp((f.grip - .85) / .15), lock = EfcMath.smoother(u);
    final lockV = EfcMath.smootherSlope(u) * f.scalarVel[4] / .15;
    final r = EfcMath.rotated(4, 16, f.handAngle);
    final angleV = f.scalarVel[2] * math.pi / 180;
    final bx = f.gatherX + r.$1, by = f.gatherY + r.$2;
    final bxV = f.scalarVel[5] - r.$2 * angleV,
        byV = f.scalarVel[6] + r.$1 * angleV;
    f.scalarVel[0] =
        (1 - lock) * f.scalarVel[0] + lock * bxV + lockV * (bx - f.handBX);
    f.scalarVel[1] =
        (1 - lock) * f.scalarVel[1] + lock * byV + lockV * (by - f.handBY);
    f.handBX = EfcMath.mix(f.handBX, bx, lock);
    f.handBY = EfcMath.mix(f.handBY, by, lock);
    final visibility = EfcMath.clamp((f.handBY - 20) / 26);
    f.handAlpha = EfcMath.smoother(visibility);
    f.scalarVel[3] = EfcMath.smootherSlope(visibility) / 26 * f.scalarVel[1];
    final reach = _sample(_tail, (t + 2.2) % loop);
    f.tailY = reach.$1;
    f.scalarVel[9] = reach.$2;
    return f;
  }

  static double _recoveryPhase(EfcFrame origin) =>
      .55 + .25 * EfcMath.clamp(origin.grip);
  static double recoveryDuration(EfcFrame origin) =>
      .2 + 2.2 - _recoveryPhase(origin);

  static EfcFrame recovery(double elapsed, EfcFrame origin) {
    final phase = _recoveryPhase(origin),
        first = source(phase),
        duration = recoveryDuration(origin);
    if (elapsed >= duration) return frame(0);
    EfcFrame mapped(double sourceTime) {
      final f = source(sourceTime);
      for (var i = 0; i < 6; i++) {
        f.q[i] *= origin.q[i];
        f.qVel[i] *= origin.q[i];
      }
      final amplitude = EfcMath.clamp(
        math.max(origin.q[0], origin.reliefAmplitude / 24),
        0,
        1.2,
      );
      f.reliefAmplitude *= amplitude;
      f.scalarVel[7] *= amplitude;
      // Relative motion preserves hidden/partial hands; no hand re-enters just to recover.
      final u = EfcMath.clamp((sourceTime - 1.6) / .6);
      final fade = 1 - (u * u * u * (10 + u * (-15 + 6 * u)));
      final fadeV = u > 0 && u < 1 ? -30 * u * u * (1 - u) * (1 - u) / .6 : 0.0;
      final dx = origin.handBX - first.handBX,
          dy = math.min(0.0, origin.handBY - first.handBY);
      f.handBX += dx * fade;
      f.handBY += dy * fade;
      f.gatherX += dx * fade;
      f.gatherY += dy * fade;
      f.scalarVel[0] += dx * fadeV;
      f.scalarVel[1] += dy * fadeV;
      f.scalarVel[5] += dx * fadeV;
      f.scalarVel[6] += dy * fadeV;
      final startBY = math.min(origin.handBY, first.handBY);
      final startVisibility = EfcMath.smoother((startBY - 20) / 26);
      final uVisibility = EfcMath.clamp((f.handBY - 20) / 26);
      final visibility = EfcMath.smoother(uVisibility);
      final visibilityV =
          EfcMath.smootherSlope(uVisibility) / 26 * f.scalarVel[1];
      final ratio = startVisibility > .00001
          ? EfcMath.clamp(visibility / startVisibility)
          : 0.0;
      f.handAlpha = origin.handAlpha * EfcMath.smoother(ratio);
      f.scalarVel[3] = ratio > 0 && ratio < 1
          ? origin.handAlpha *
                EfcMath.smootherSlope(ratio) *
                visibilityV /
                startVisibility
          : 0;
      return f;
    }

    final target = mapped(phase);
    if (elapsed < .2) return origin.bridged(target, elapsed, .2);
    return mapped(phase + elapsed - .2);
  }
}

class _EfcEvent {
  _EfcEvent(this.time, this.target, this.expanding);
  final double time;
  final EfcFrame target;
  final bool expanding;
}

/// Retarget events are only written by input. Every displayed position/velocity is analytic.
class EfcDrive {
  EfcDrive(this.initial, this.origin);

  EfcFrame initial;
  double origin;
  final _events = <_EfcEvent>[];

  EfcFrame frame(double now) {
    final result = initial.copy();
    for (var i = 0; i < 16; i++) {
      final isBand = i < 6, j = isBand ? i : i - 6;
      var x = isBand ? initial.q[j] : initial.values[j];
      var v = isBand ? initial.qVel[j] : initial.scalarVel[j];
      var target = x, date = origin, z = .69, omega = 5.0;
      for (final event in _events) {
        final delay = isBand
            ? math.min(j, 4) * (event.expanding ? 1 / 30 : 2 / 30)
            : 0.0;
        final arrival = event.time + delay;
        if (arrival > now) break;
        final p = EfcMath.oscillator(
          x,
          v,
          target: target,
          time: math.max(0, arrival - date),
          damping: z,
          omega: omega,
        );
        x = p.$1;
        v = p.$2;
        date = arrival;
        target = isBand ? event.target.q[j] : event.target.values[j];
        z = event.expanding ? .69 : .64;
        omega = event.expanding ? 5 : 7.1;
      }
      final p = EfcMath.oscillator(
        x,
        v,
        target: target,
        time: math.max(0, now - date),
        damping: z,
        omega: omega,
      );
      if (isBand) {
        result.q[j] = p.$1;
        result.qVel[j] = p.$2;
      } else {
        result.values[j] = p.$1;
        result.scalarVel[j] = p.$2;
      }
    }
    result.q[5] = result.q[4];
    result.qVel[5] = result.qVel[4];
    return result;
  }

  void append(EfcFrame target, double time, {required bool expanding}) {
    if (_events.length >= 96) {
      initial = frame(time);
      origin = time;
      _events.clear();
    }
    _events.add(_EfcEvent(time, target, expanding));
  }
}
