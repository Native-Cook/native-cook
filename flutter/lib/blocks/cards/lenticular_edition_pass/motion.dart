import 'dart:math' as math;
import 'dart:ui';

/// Yaw, pitch and roll of the card in degrees.
class LepPose {
  const LepPose(this.yaw, this.pitch, this.roll);
  final double yaw, pitch, roll;
  static const zero = LepPose(0, 0, 0);
  static const rest = LepPose(-9, 3, -2);
  LepPose operator +(LepPose b) =>
      LepPose(yaw + b.yaw, pitch + b.pitch, roll + b.roll);
  LepPose operator -(LepPose b) =>
      LepPose(yaw - b.yaw, pitch - b.pitch, roll - b.roll);
  LepPose operator *(double b) => LepPose(yaw * b, pitch * b, roll * b);
}

/// One drawn frame: the pose, its rate, an explicit view (buttons, reduced motion) and the
/// "Collected" mix of the button.
class LepFrame {
  const LepFrame(
    this.pose, {
    this.velocity = LepPose.zero,
    this.explicitViewB,
    this.collectionMix = 0,
  });
  final LepPose pose;
  final LepPose velocity;
  final double? explicitViewB;
  final double collectionMix;

  LepFrame copyWith({LepPose? velocity, double? collectionMix}) => LepFrame(
    pose,
    velocity: velocity ?? this.velocity,
    explicitViewB: explicitViewB,
    collectionMix: collectionMix ?? this.collectionMix,
  );
}

/// LenticularEditionPassGeometry: the card in its design points.
abstract final class LepGeometry {
  static const width = 333.0, height = 211.0, focal = 800.0;
  static const center = Offset(196.5, 366.5);
  static const bounds = Rect.fromLTWH(21.5, 242.5, 350, 265);
  static const localCorners = [
    Offset(-166.5, -105.5),
    Offset(166.5, -105.5),
    Offset(166.5, 105.5),
    Offset(-166.5, 105.5),
  ];
  static final List<double> ridgeTerms = List.generate(230, (j) {
    final u = (j + .5) * 1.45 - 166.5;
    return .035 * u + .8 * math.sin(2 * math.pi * u / 333);
  });

  /// Row-major Rz * Rx * Ry; local x right, y down, z toward the viewer.
  static List<double> rotation(LepPose pose) {
    final y = pose.yaw * math.pi / 180,
        p = pose.pitch * math.pi / 180,
        r = pose.roll * math.pi / 180;
    final cy = math.cos(y),
        sy = math.sin(y),
        cp = math.cos(p),
        sp = math.sin(p),
        cr = math.cos(r),
        sr = math.sin(r);
    return [
      cr * cy - sr * sp * sy, -sr * cp, cr * sy + sr * sp * cy, //
      sr * cy + cr * sp * sy, cr * cp, sr * sy - cr * sp * cy, //
      -cp * sy, sp, cp * cy,
    ];
  }

  static double bow(Offset p) {
    final a = 2 * p.dx / width, b = 2 * p.dy / height;
    return 3.5 * (1 - a * a) * (1 - b * b);
  }

  static Offset project(Offset local, LepPose pose, {double? depth}) {
    final m = rotation(pose), z = depth ?? bow(local);
    final x = m[0] * local.dx + m[1] * local.dy + m[2] * z;
    final y = m[3] * local.dx + m[4] * local.dy + m[5] * z;
    final wz = m[6] * local.dx + m[7] * local.dy + m[8] * z;
    final s = focal / (focal - wz);
    return Offset(center.dx + x * s, center.dy + y * s);
  }

  static bool valid(LepPose pose) {
    for (final c in localCorners) {
      final p = project(c, pose, depth: 0);
      if (!p.dx.isFinite || !p.dy.isFinite) return false;
      if (p.dx < bounds.left ||
          p.dx > bounds.right ||
          p.dy < bounds.top ||
          p.dy > bounds.bottom)
        return false;
    }
    return true;
  }

  static LepPose constrain(LepPose desired) {
    if (valid(desired)) return desired;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 12; i++) {
      final q = (low + high) / 2;
      if (valid(LepPose.rest + (desired - LepPose.rest) * q)) {
        low = q;
      } else {
        high = q;
      }
    }
    return LepPose.rest + (desired - LepPose.rest) * low;
  }

  static LepPose actualVelocity(LepPose desired, LepPose velocity) {
    if (valid(desired)) return velocity;
    const h = .0001;
    return (constrain(desired + velocity * h) -
            constrain(desired - velocity * h)) *
        (1 / (2 * h));
  }

  /// The card point under [screen], or null when the finger misses the card.
  static Offset? inverseHit(Offset screen, LepPose pose) {
    final m = rotation(pose),
        px = (screen.dx - center.dx) / focal,
        py = (screen.dy - center.dy) / focal;
    final c0 = m[6] * focal, c1 = m[7] * focal, c2 = m[8] * focal;
    final d0 = m[0] * px + m[3] * py - m[6],
        d1 = m[1] * px + m[4] * py - m[7],
        d2 = m[2] * px + m[5] * py - m[8];
    if (d2.abs() <= .0001) return null;
    final plane = -c2 / d2;
    var t = plane;
    for (var i = 0; i < 6; i++) {
      final x = c0 + t * d0, y = c1 + t * d1, z = c2 + t * d2;
      final ax = 2 * x / width, ay = 2 * y / height;
      final a = 1 - ax * ax, b = 1 - ay * ay;
      final surface = 3.5 * a * b;
      final bx = -28 * x / (width * width) * b,
          by = -28 * y / (height * height) * a;
      final derivative = d2 - bx * d0 - by * d1;
      if (derivative.abs() <= .0001) return null;
      t = math.min(
        plane + 8,
        math.max(plane - 8, t - (z - surface) / derivative),
      );
    }
    final point = Offset(c0 + t * d0, c1 + t * d1);
    final qx = point.dx.abs() - (width / 2 - 6),
        qy = point.dy.abs() - (height / 2 - 6);
    final distance =
        math.sqrt(
          math.pow(math.max(qx, 0.0), 2) + math.pow(math.max(qy, 0.0), 2),
        ) +
        math.min(math.max(qx, qy), 0.0) -
        6;
    return t > 0 && distance <= 0 ? point : null;
  }

  static double meanViewB(LepFrame frame) {
    final o = frame.explicitViewB;
    if (o != null) return LepMath.clamp(o);
    var sum = 0.0;
    for (final r in ridgeTerms) {
      sum += LepMath.smooth((frame.pose.yaw + r + .7) / 1.4);
    }
    return sum / 230;
  }
}

class LepSupportSample {
  const LepSupportSample(
    this.latent,
    this.latentVelocity,
    this.angle,
    this.velocity,
  );
  final double latent, latentVelocity, angle, velocity;
  static const zero = LepSupportSample(0, 0, 0, 0);
}

/// Exact cubic-forced latent ODE (LenticularEditionPassVelocitySupport): no frame accumulation.
class LepVelocitySupport {
  const LepVelocitySupport([this.q0 = 0, this.dq0 = 0, this.k = 0]);
  final double q0, dq0, k;

  static const _omega = 2 * math.pi / .4, _c = .78 * _omega;
  static final _beta = _omega * math.sqrt(1 - .78 * .78);

  (double, double) _forced(double a) {
    const w2 = _omega * _omega, amp = .12;
    final b3 = 2 * k / (amp * amp * amp),
        b2 = -3 * k / (amp * amp) - 6 * _c * b3 / w2;
    final b1 = -(4 * _c * b2 + 6 * b3) / w2,
        b0 = k - (2 * _c * b1 + 2 * b2) / w2;
    final cc = q0 - b0, d = (dq0 - b1 + _c * cc) / _beta, e = math.exp(-_c * a);
    final co = math.cos(_beta * a), si = math.sin(_beta * a);
    final q = ((b3 * a + b2) * a + b1) * a + b0 + e * (cc * co + d * si);
    final v =
        (3 * b3 * a + 2 * b2) * a +
        b1 +
        e * ((-_c * cc + _beta * d) * co + (-_c * d - _beta * cc) * si);
    return (q, v);
  }

  LepSupportSample sample(double age) {
    if (age >= .6) return LepSupportSample.zero;
    double q, v;
    if (age <= 0) {
      q = q0;
      v = dq0;
    } else if (age <= .12) {
      final f = _forced(age);
      q = f.$1;
      v = f.$2;
    } else {
      final start = _forced(.12), s = age - .12;
      final cc = start.$1,
          d = (start.$2 + _c * cc) / _beta,
          e = math.exp(-_c * s);
      final co = math.cos(_beta * s), si = math.sin(_beta * s);
      q = e * (cc * co + d * si);
      v = e * ((-_c * cc + _beta * d) * co + (-_c * d - _beta * cc) * si);
    }
    final u = LepMath.clamp((age - .4) / .2);
    final envelope = 1 - u * u * (3 - 2 * u),
        rate = age > .4 ? -6 * u * (1 - u) / .2 : 0.0;
    final latent = q * envelope, derivative = v * envelope + q * rate;
    final t = _tanh(latent);
    return LepSupportSample(
      latent,
      derivative,
      2 * t,
      2 * (1 - t * t) * derivative,
    );
  }

  LepVelocitySupport retarget(double velocity, double elapsed) {
    final current = sample(elapsed);
    return LepVelocitySupport(
      current.latent,
      current.latentVelocity,
      LepMath.clamp(velocity, -1200, 1200) / 600,
    );
  }

  static double _tanh(double x) {
    if (x > 20) return 1;
    if (x < -20) return -1;
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }
}

/// LenticularEditionPassMath: the 8 s film and every settle, as functions of time.
abstract final class LepMath {
  static const loop = 8.0;
  static double clamp(double x, [double low = 0, double high = 1]) =>
      math.min(high, math.max(low, x));
  static double smooth(double x) {
    final q = clamp(x);
    return q * q * (3 - 2 * q);
  }

  static double smoothRate(double x) => x > 0 && x < 1 ? 6 * x * (1 - x) : 0;
  static double ease(double x) => curve(x, .2, .8, .2, 1).$1;

  static LepFrame frame(
    LepPose desired, {
    LepPose velocity = LepPose.zero,
    double? explicitViewB,
    double collectionMix = 0,
  }) => LepFrame(
    LepGeometry.constrain(desired),
    velocity: LepGeometry.actualVelocity(desired, velocity),
    explicitViewB: explicitViewB,
    collectionMix: collectionMix,
  );

  static LepFrame rest() => const LepFrame(LepPose.rest);

  static const _anticipated = LepPose(-10.5, 3, -2);
  static const _b = LepPose(14, -4, 2),
      _a = LepPose(-14, 6, -3),
      _home = LepPose(-9.35, 3, -2);

  static LepFrame authored(double time) {
    final t = math.max(0.0, time) % loop;
    if (t <= 1.10 || t >= 7.26) return rest();
    LepFrame seg(
      double a,
      double b,
      LepPose start,
      LepPose end, [
      bool anticipation = false,
    ]) {
      final q = anticipation
          ? curve((t - a) / (b - a), .2, .8, .2, 1)
          : curve((t - a) / (b - a), .65, 0, .35, 1);
      return frame(
        start + (end - start) * q.$1,
        velocity: (end - start) * (q.$2 / (b - a)),
      );
    }

    if (t < 1.23) return seg(1.10, 1.23, LepPose.rest, _anticipated, true);
    if (t < 2.80) return seg(1.23, 2.80, _anticipated, _b);
    if (t < 3.38) return frame(_b);
    if (t < 5.16) return seg(3.38, 5.16, _b, _a);
    if (t < 5.70) return frame(_a);
    if (t < 7.08) return seg(5.70, 7.08, _a, _home);
    final s = finiteSpring(-9.35, 0, -9, t - 7.08, .22, .86, .18, 0);
    return frame(LepPose(s.$1, 3, -2), velocity: LepPose(s.$2, 0, 0));
  }

  static double rubber(double x, double limit) {
    if (x.abs() <= limit) return x;
    final over = x.abs() - limit;
    return (x < 0 ? -1 : 1) * (limit + over * .35 / (1 + over / 8));
  }

  static double rubberRate(double x, double limit) {
    if (x.abs() <= limit) return 1;
    final k = 1 + (x.abs() - limit) / 8;
    return .35 / (k * k);
  }

  static double _dragAxis(double value, double delta, double limit) =>
      rubber(value + delta, limit) +
      (value - rubber(value, limit)) * (1 - smooth(delta.abs() / 8));

  static double _dragAxisRate(double value, double delta, double limit) {
    final direction = delta == 0 ? 0.0 : (delta < 0 ? -1.0 : 1.0);
    return rubberRate(value + delta, limit) -
        (value - rubber(value, limit)) *
            smoothRate(delta.abs() / 8) *
            direction /
            8;
  }

  static LepPose _dragDesired(
    LepFrame base,
    Offset translation,
    double yawExtra,
    double pitchExtra,
  ) => LepPose(
    _dragAxis(base.pose.yaw, .13 * translation.dx, 18) + yawExtra,
    _dragAxis(base.pose.pitch, -.08 * translation.dy, 10) + pitchExtra,
    _dragAxis(base.pose.roll, .02 * translation.dx, 4),
  );

  static LepFrame dragged(
    LepFrame base,
    Offset translation,
    LepVelocitySupport yaw,
    LepVelocitySupport pitch,
    double age,
  ) {
    final sy = yaw.sample(age), sp = pitch.sample(age);
    final desired = _dragDesired(base, translation, sy.angle, sp.angle);
    return frame(
      desired,
      velocity: LepPose(sy.velocity, sp.velocity, 0),
      explicitViewB: base.explicitViewB,
      collectionMix: base.collectionMix,
    );
  }

  static LepPose releaseVelocity({
    required LepFrame base,
    required Offset translation,
    required Offset pointer,
    required double candidateAge,
    required LepPose? inherited,
    required LepVelocitySupport yaw,
    required LepVelocitySupport pitch,
    required double supportAge,
  }) {
    final age = 1 - smooth(candidateAge / .12),
        sy = yaw.sample(supportAge),
        sp = pitch.sample(supportAge);
    final px = clamp(pointer.dx, -1200, 1200),
        py = clamp(pointer.dy, -1200, 1200);
    var user =
        inherited ??
        LepPose(
          .13 * px * _dragAxisRate(base.pose.yaw, .13 * translation.dx, 18),
          -.08 * py * _dragAxisRate(base.pose.pitch, -.08 * translation.dy, 10),
          .02 * px * _dragAxisRate(base.pose.roll, .02 * translation.dx, 4),
        );
    user = user * age;
    final candidate = user + LepPose(sy.velocity, sp.velocity, 0);
    final desired = _dragDesired(base, translation, sy.angle, sp.angle);
    return LepGeometry.actualVelocity(desired, candidate);
  }

  static int targetView(LepFrame frame, Offset pointer) {
    final px = clamp(pointer.dx, -1200, 1200),
        py = clamp(pointer.dy, -1200, 1200);
    final requested =
        frame.pose + LepPose(.13 * px * .08, -.08 * py * .08, .02 * px * .08);
    final projected = LepGeometry.constrain(requested);
    if (projected.yaw > 0) return 1;
    if (projected.yaw < 0) return 0;
    return LepGeometry.meanViewB(frame) > .5 ? 1 : 0;
  }

  static LepFrame released(LepFrame from, int view, double elapsed) {
    if (elapsed <= 0) return from;
    final target = LepPose(view == 0 ? -12 : 12, 3, -2);
    if (elapsed >= .75)
      return frame(
        target,
        explicitViewB: from.explicitViewB,
        collectionMix: from.collectionMix,
      );
    final y = finiteSpring(
      from.pose.yaw,
      from.velocity.yaw,
      target.yaw,
      elapsed,
      .45,
      .82,
      .75,
      .55,
    );
    final p = finiteSpring(
      from.pose.pitch,
      from.velocity.pitch,
      target.pitch,
      elapsed,
      .45,
      .82,
      .75,
      .55,
    );
    final r = finiteSpring(
      from.pose.roll,
      from.velocity.roll,
      target.roll,
      elapsed,
      .45,
      .82,
      .75,
      .55,
    );
    return frame(
      LepPose(y.$1, p.$1, r.$1),
      velocity: LepPose(y.$2, p.$2, r.$2),
      explicitViewB: from.explicitViewB,
      collectionMix: from.collectionMix,
    );
  }

  static LepFrame cancelled(LepFrame from, LepFrame base, double elapsed) {
    if (elapsed <= 0) return from;
    if (elapsed >= .24) return base.copyWith(velocity: LepPose.zero);
    final u = elapsed / .24,
        q = smooth(u),
        rate = smoothRate(u) / .24,
        delta = base.pose - from.pose;
    return frame(
      from.pose + delta * q,
      velocity: delta * rate,
      explicitViewB: from.explicitViewB,
      collectionMix: from.collectionMix,
    );
  }

  static LepFrame recovering(LepFrame from, double elapsed) {
    if (elapsed <= 0) return from;
    if (elapsed >= .65) return rest();
    final q = curve(elapsed / .65, .65, 0, .35, 1),
        delta = LepPose.rest - from.pose;
    final v = from.explicitViewB;
    return frame(
      from.pose + delta * q.$1,
      velocity: delta * (q.$2 / .65),
      explicitViewB: v == null ? null : v * (1 - q.$1),
      collectionMix: from.collectionMix * (1 - q.$1),
    );
  }

  static LepFrame collecting(LepFrame from, double elapsed) {
    if (elapsed <= 0) return from;
    return from.copyWith(
      velocity: LepPose.zero,
      collectionMix:
          from.collectionMix + (1 - from.collectionMix) * ease(elapsed / .18),
    );
  }

  static LepFrame reduced(LepFrame from, double view, double elapsed) {
    final q = ease(elapsed / .18), b = from.explicitViewB ?? 0;
    return LepFrame(
      LepPose.zero,
      explicitViewB: b + (view - b) * q,
      collectionMix: from.collectionMix,
    );
  }

  static (double, double) finiteSpring(
    double start,
    double velocity,
    double target,
    double time,
    double response,
    double damping,
    double end,
    double tailStart,
  ) {
    if (time <= 0) return (start, velocity);
    if (time >= end) return (target, 0);
    final omega = 2 * math.pi / response,
        c = damping * omega,
        beta = omega * math.sqrt(1 - damping * damping);
    final cc = start - target, d = (velocity + c * cc) / beta;
    final e = math.exp(-c * time),
        co = math.cos(beta * time),
        si = math.sin(beta * time),
        raw = e * (cc * co + d * si);
    final v = e * ((-c * cc + beta * d) * co + (-c * d - beta * cc) * si),
        u = clamp((time - tailStart) / (end - tailStart));
    final g = 1 - smooth(u), dg = -smoothRate(u) / (end - tailStart);
    return (target + raw * g, v * g + raw * dg);
  }

  /// A cubic bezier ease and its rate, by bisection as in Swift.
  static (double, double) curve(
    double x,
    double x1,
    double y1,
    double x2,
    double y2,
  ) {
    double value(double t, double a, double b) {
      final s = 1 - t;
      return 3 * s * s * t * a + 3 * s * t * t * b + t * t * t;
    }

    double rate(double t, double a, double b) =>
        3 * (1 - t) * (1 - t) * a +
        6 * (1 - t) * t * (b - a) +
        3 * t * t * (1 - b);
    if (x <= 0) return (0.0, y1 / x1);
    if (x >= 1) return (1.0, (1 - y2) / (1 - x2));
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 26; i++) {
      final m = (lo + hi) / 2;
      if (value(m, x1, x2) < x) {
        lo = m;
      } else {
        hi = m;
      }
    }
    final t = (lo + hi) / 2;
    return (value(t, y1, y2), rate(t, y1, y2) / rate(t, x1, x2));
  }
}
