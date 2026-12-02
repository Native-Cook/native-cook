import 'dart:math' as math;

/// The cradle's motion, as one "folded" pendulum.
///
/// An ideal Newton's cradle behaves like a single pendulum angle ψ folded at the vertical: while
/// ψ < 0 the left group of n balls hangs at ψ (the rest at 0), while ψ > 0 the right group of n
/// balls hangs at ψ. Each zero crossing is a collision.
///
/// autoPlay (loop = 8 s), every frame a pure function of t:
///   0.0 – 1.2   rest; a fingertip fades in on the left ball from 1.0.
///   1.2 – 2.0   the finger pulls ball 1 out to −15° (ease-in-out).
///   2.0 – 6.0   released: ψ = −A(s)·cos(ωs), period 1.02 s, amplitude × 0.97 per collision.
///   6.0 – 7.4   the amplitude eases to 0, the swing dies down.
///   7.4 – 8.0   rest. t = 8 is the frame at t = 0.
///
/// Touch: the same folded pendulum, integrated (ψ'' = −ω²·sin ψ, a little air drag, velocity
/// × 0.97 at every crossing), from the angle and angular velocity the finger leaves it with.
abstract final class NewtonCradleSwingMotion {
  static const loop = 8.0;
  static const period = 1.02;
  static const omega = 2 * math.pi / period;

  /// The scripted pull, in radians.
  static const pull = 15 * math.pi / 180;

  /// Furthest a finger may pull before the rubber band, and the band's softness (radians).
  static const pullLimit = 16 * math.pi / 180;
  static const pullSoft = 2.5 * math.pi / 180;

  /// Amplitude kept at each collision.
  static const keep = 0.97;
  static const balls = 5;

  static const _pullStart = 1.2;
  static const _release = 2.0;
  static const _fadeStart = 6.0;
  static const _fadeEnd = 7.4;

  static double seg(double t, double a, double b) =>
      math.min(math.max((t - a) / (b - a), 0.0), 1.0);

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();

  /// The loop's folded angle ψ at loop time t (radians, n = 1).
  static double loopPsi(double t) {
    if (t < _pullStart) return 0;
    if (t < _release) return -pull * easeInOut(seg(t, _pullStart, _release));
    final s = t - _release;
    final amp =
        pull *
        math.pow(keep, 2 * s / period) *
        (1 - easeInOut(seg(t, _fadeStart, _fadeEnd)));
    return -amp * math.cos(omega * s);
  }

  /// Collisions so far in the loop.
  static int loopHits(double t) {
    if (t < _release + period / 4 || t > _fadeEnd - .35) return 0;
    return ((t - _release - period / 4) / (period / 2)).floor() + 1;
  }

  /// 0 → 1 while the scripted fingertip is on the left ball.
  static double loopFinger(double t) =>
      easeOut(seg(t, 1.0, 1.2)) *
      (1 - easeOut(seg(t, _release, _release + .22)));

  /// How full the energy meter is (1 = the pull, 0 = still), for the loop.
  static double loopEnergy(double t) {
    if (t < _release) return easeInOut(seg(t, _pullStart, _release));
    final s = t - _release;
    return math.pow(keep, 2 * s / period) *
        (1 - easeInOut(seg(t, _fadeStart, _fadeEnd)));
  }

  /// Each ball's angle (radians) for a folded angle ψ and a group of n balls, into [out].
  static void ballAngles(double psi, int n, List<double> out) {
    for (var i = 0; i < balls; i++) {
      out[i] = 0;
    }
    if (psi < 0) {
      for (var i = 0; i < n; i++) {
        out[i] = psi;
      }
    } else if (psi > 0) {
      for (var i = balls - n; i < balls; i++) {
        out[i] = psi;
      }
    }
  }

  /// Past pullLimit the pull gets stiffer: limit + soft·(1 − e^(−over/soft)).
  static double rubberBand(double theta) {
    final a = theta.abs();
    if (a <= pullLimit) return theta;
    final over = a - pullLimit;
    return (theta < 0 ? -1 : 1) *
        (pullLimit + pullSoft * (1 - math.exp(-over / pullSoft)));
  }

  /// The touch simulation. Returns true when a collision happened.
  static bool step(NewtonCradleSwingSim sim, double dt) {
    var hit = false;
    final sub = math.max(1, (dt / (1.0 / 240)).ceil());
    final h = dt / sub;
    for (var k = 0; k < sub; k++) {
      final before = sim.psi;
      sim.vel += -omega * omega * math.sin(sim.psi) * h;
      sim.vel *= math.exp(-.06 * h);
      sim.psi += sim.vel * h;
      if ((before < 0 && sim.psi >= 0) || (before > 0 && sim.psi <= 0)) {
        sim.vel *= keep;
        sim.hits += 1;
        hit = true;
      }
    }
    // Too small to see: stop.
    if (sim.amplitude < .004) {
      sim.psi = 0;
      sim.vel = 0;
    }
    return hit;
  }
}

/// ψ, ψ', the size of the moving group and the collisions so far.
class NewtonCradleSwingSim {
  NewtonCradleSwingSim({this.psi = 0, this.vel = 0, this.n = 1, this.hits = 0});

  double psi;
  double vel;
  int n;
  int hits;

  /// The swing's amplitude (radians).
  double get amplitude {
    final w = vel / NewtonCradleSwingMotion.omega;
    return math.sqrt(psi * psi + w * w);
  }
}
