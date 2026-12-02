import 'dart:math' as math;

/// The coin's pose: one set of values for the finger and the demo clock alike (Swift's
/// `AuricRedeemPointsMintPose`).
class AuricMintPose {
  AuricMintPose({
    this.offsetX = 0,
    this.lift = 0,
    this.yaw = 0,
    this.pitch = 0,
    this.roll = 0,
    this.scaleX = 1,
    this.scaleY = 1,
    this.sweep = -1,
    this.light = 0,
    this.morph = 0,
    this.streak = 0,
    this.eventAge = -1,
  });

  double offsetX, lift, yaw, pitch, roll, scaleX, scaleY;
  double sweep, light, morph, streak, eventAge;

  AuricMintPose copy() => AuricMintPose(
    offsetX: offsetX,
    lift: lift,
    yaw: yaw,
    pitch: pitch,
    roll: roll,
    scaleX: scaleX,
    scaleY: scaleY,
    sweep: sweep,
    light: light,
    morph: morph,
    streak: streak,
    eventAge: eventAge,
  );

  bool get atRest =>
      offsetX == 0 &&
      lift == 0 &&
      yaw == 0 &&
      pitch == 0 &&
      roll == 0 &&
      scaleX == 1 &&
      scaleY == 1 &&
      light == 0 &&
      morph == 0 &&
      streak == 0;
}

/// Velocities the finger hands to the release spring.
class AuricMintVelocity {
  const AuricMintVelocity({
    this.offsetX = 0,
    this.lift = 0,
    this.yaw = 0,
    this.pitch = 0,
    this.roll = 0,
    this.scaleX = 0,
    this.scaleY = 0,
  });
  final double offsetX, lift, yaw, pitch, roll, scaleX, scaleY;
}

abstract final class AuricRedeemPointsMotion {
  static const loop = 8.0;

  /// Seconds after the last touch before the demo loop starts again at t = 0.
  static const resume = 2.0;

  static double clamp(double x, [double a = 0, double b = 1]) =>
      math.min(b, math.max(a, x));

  static double smooth(double value) {
    final x = clamp(value);
    return x * x * (3 - 2 * x);
  }

  static double pulse(double t, double start, double duration) {
    final x = (t - start) / duration;
    if (x <= 0 || x >= 1) return 0;
    final s = math.sin(math.pi * x);
    return s * s;
  }

  static double rubber(double value, double limit) {
    final excess = math.max(0.0, value.abs() - limit);
    final r = math.min(value.abs(), limit) + 4 * excess / (excess + 20);
    return value < 0 ? -r : r;
  }

  static double rubberDerivative(double value, double limit) {
    final excess = value.abs() - limit;
    return excess <= 0 ? 1 : 80 / math.pow(excess + 20, 2);
  }

  static double dragAngle(
    double origin,
    double displacement,
    double limit,
    double hardLimit,
  ) => clamp(
    origin + rubber(origin + displacement, limit) - rubber(origin, limit),
    -hardLimit,
    hardLimit,
  );

  static double dragVelocity(
    double origin,
    double displacement,
    double velocity,
    double limit,
    double hardLimit,
  ) {
    final raw =
        origin + rubber(origin + displacement, limit) - rubber(origin, limit);
    return raw.abs() >= hardLimit
        ? 0
        : velocity * rubberDerivative(origin + displacement, limit);
  }

  /// The analytic underdamped spring back to 0 (ω 16, ζ 0.8), at rest after 1.2 s.
  static double spring(double t, double from, [double velocity = 0]) {
    if (t >= 1.2) return 0;
    const omega = 16.0, damping = .8;
    const decay = omega * damping;
    final frequency = omega * math.sqrt(1 - damping * damping);
    return math.exp(-decay * t) *
        (from * math.cos(frequency * t) +
            (velocity + decay * from) / frequency * math.sin(frequency * t));
  }

  static AuricMintPose release(
    double t,
    AuricMintPose origin,
    AuricMintVelocity velocity,
    bool celebrate,
  ) {
    final time = math.max(0.0, t);
    final flash = celebrate ? pulse(time, .04, .38) : 0.0;
    final liftPulse = celebrate ? pulse(time, 0, .66) : 0.0;
    final expansion = celebrate ? .055 * pulse(time, .04, .48) : 0.0;
    return AuricMintPose(
      offsetX: spring(time, origin.offsetX, clamp(velocity.offsetX, -240, 240)),
      lift:
          spring(time, origin.lift, clamp(velocity.lift, -160, 160)) -
          16 * liftPulse,
      yaw: clamp(
        spring(time, origin.yaw, clamp(velocity.yaw, -280, 280)),
        -24,
        24,
      ),
      pitch: clamp(
        spring(time, origin.pitch, clamp(velocity.pitch, -160, 160)),
        -14,
        14,
      ),
      roll: spring(time, origin.roll, clamp(velocity.roll, -160, 160)),
      scaleX: 1 + spring(time, origin.scaleX - 1, velocity.scaleX) + expansion,
      scaleY: 1 + spring(time, origin.scaleY - 1, velocity.scaleY) + expansion,
      sweep: origin.sweep + (1 - origin.sweep) * smooth(time / .38),
      light: math.max(origin.light * (1 - smooth(time / .42)), .45 * flash),
      morph: origin.morph * (1 - smooth(time / .42)) + .65 * flash,
      streak: origin.streak * (1 - smooth(time / .48)) + .8 * flash,
      eventAge: celebrate ? time : -1,
    );
  }

  /// The demo loop: a press at 0.8 s, a celebrated release at 0.96 s, then a slow turn
  /// that shows the gold from both sides, back at rest by 6.8 s.
  static AuricMintPose preview(double time) {
    final t = math.max(0.0, time) % loop;
    if (t < .8) return AuricMintPose();
    final compressed = AuricMintPose(
      offsetX: -4,
      lift: 2,
      yaw: -10,
      roll: -8,
      scaleX: 1.045,
      scaleY: .9,
      morph: .7,
      streak: .4,
    );
    if (t < .96) {
      final p = smooth((t - .8) / .16);
      return compressed
        ..offsetX *= p
        ..lift *= p
        ..yaw *= p
        ..roll *= p
        ..scaleX = 1 + .045 * p
        ..scaleY = 1 - .1 * p
        ..morph *= p
        ..streak *= p;
    }
    if (t < 2.16) {
      return release(
        t - .96,
        compressed,
        const AuricMintVelocity(offsetX: 120, yaw: 240, roll: 120),
        true,
      );
    }
    if (t < 6.8) {
      final u = (t - 2.16) / 4.64;
      final s = math.sin(math.pi * u);
      final envelope = s * s;
      final turn = math.sin(2 * math.pi * u) * envelope;
      return AuricMintPose(
        offsetX: 18 * turn,
        lift: -10 * envelope,
        yaw: 24 * turn,
        pitch: 5 * envelope,
        roll: 12 * turn,
        scaleX: 1 + .025 * envelope,
        scaleY: 1 + .025 * envelope,
        sweep: turn,
        light: .34 * envelope,
        morph: .65 * envelope,
        streak: .35 * envelope,
      );
    }
    return AuricMintPose();
  }

  /// The pose under a finger that went down [held] seconds ago with [origin] and has moved
  /// ([dx], [dy]) points.
  static AuricMintPose pressed(
    AuricMintPose origin,
    double held,
    double dx,
    double dy,
  ) {
    final c = 1 - clamp(held / .1);
    final progress = 1 - c * c * c;
    final p = origin.copy();
    p.scaleX += (1.045 - p.scaleX) * progress;
    p.scaleY += (.9 - p.scaleY) * progress;
    p.offsetX = dragAngle(origin.offsetX, dx * .28, 20, 24);
    p.lift = dragAngle(origin.lift, dy * .18, 14, 18);
    p.yaw = dragAngle(origin.yaw, dx * .32, 20, 24);
    p.pitch = dragAngle(origin.pitch, -dy * .13, 10, 14);
    p.roll = dragAngle(origin.roll, dx * .08, 8, 12);
    p.sweep += (p.yaw / 24 - p.sweep) * progress;
    p.light += (.3 - p.light) * progress;
    p.morph += (.65 - p.morph) * progress;
    p.streak += (.4 - p.streak) * progress;
    // A glint already in flight completes instead of restarting.
    p.eventAge = origin.eventAge >= 0 ? origin.eventAge + held : -1;
    return p;
  }

  static AuricMintVelocity pressedVelocity(
    AuricMintPose origin,
    double held,
    double dx,
    double dy,
    double vx,
    double vy,
  ) {
    final u = clamp(held / .1);
    final compression = u < 1 ? 30 * (1 - u) * (1 - u) : 0.0;
    return AuricMintVelocity(
      offsetX: dragVelocity(origin.offsetX, dx * .28, vx * .28, 20, 24),
      lift: dragVelocity(origin.lift, dy * .18, vy * .18, 14, 18),
      yaw: dragVelocity(origin.yaw, dx * .32, vx * .32, 20, 24),
      pitch: dragVelocity(origin.pitch, -dy * .13, -vy * .13, 10, 14),
      roll: dragVelocity(origin.roll, dx * .08, vx * .08, 8, 12),
      scaleX: (1.045 - origin.scaleX) * compression,
      scaleY: (.9 - origin.scaleY) * compression,
    );
  }
}
