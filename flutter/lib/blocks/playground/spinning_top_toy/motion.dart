import 'dart:math' as math;
import 'dart:typed_data';

/// One frame of the top: its tip (screen points), lean angle, spin phase and speed, the band's
/// glow, the photo's alpha, how far it has fallen, 24 past band positions (x, y, strength), the
/// seconds shown, whether it is down, the pill's press, the best time and its pop.
class SpinningTopToyFrame {
  double x = 203.7, y = 603.5, angle = 0, spin = 0, speed = 0, glow = .35;
  double alpha = 1, fall = 0, seconds = 0, best = 5.4, bestPop = 1;
  final trail = Float64List(72);
  bool down = false, pill = false;
}

/// The same state machine and analytic poses as the RN reference (stt-motion.ts), ported from the
/// Swift and Kotlin twins. Times are seconds; touch velocity is points/second.
class SpinningTopToyMotion {
  static const loop = 7.6;
  static final fallSpeed = 70 * math.exp(-.32 * 5.2);

  static double clamp(double x) => math.min(1.0, math.max(0.0, x));
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double io(double x) =>
      x < .5 ? 2 * x * x : 1 - (-2 * x + 2) * (-2 * x + 2) / 2;
  static double durationOf(double w) =>
      math.log(math.max(w, fallSpeed) / fallSpeed) / .32;

  static double speedAt(double t, double w, double d) {
    if (t < 0) return 0;
    if (t < d) return w * math.exp(-.32 * t);
    return t < d + .35 ? fallSpeed * (1 - seg(t, d, d + .35)) : 0;
  }

  static double spinAt(double t, double w, double d) {
    if (t < 0) return 0;
    var a = w / .32 * (1 - math.exp(-.32 * math.min(t, d)));
    if (t > d) {
      final u = math.min(t, d + .35) - d;
      a += fallSpeed * (u - u * u / .7);
    }
    return a;
  }

  static final _pose = Float64List(3);

  /// (x, y, angle) of the tip at t, in a shared scratch list.
  static Float64List pose(double t, double d, bool still) {
    final p = _pose;
    if (t < 0 || still) {
      p[0] = 203.7;
      p[1] = 603.5;
      p[2] = 0;
      return p;
    }
    // wander
    final tw = math.min(t, d);
    final tt = math.min(math.max(tw, 0.0), d);
    final r = 14 + 58 * clamp(tw / d);
    final wa = 1.3 * tt + .9;
    final x = r * (math.cos(wa) - math.cos(.9));
    final y = .28 * r * (math.sin(wa) - math.sin(.9));
    if (t < d) {
      final c = clamp(t / d);
      final m = .035 + .3 * c * c * c;
      final psi = 2 * math.pi * (1.1 * t + .55 * t * t / d);
      p[0] = 203.7 + x;
      p[1] = 603.5 + y;
      p[2] = m * math.sin(psi);
      return p;
    }
    final k = (d - .001) / d;
    final a0 =
        (.035 + .3 * k * k * k) * math.sin(2 * math.pi * (1.1 * d + .55 * d));
    final f = seg(t, d, d + .42);
    var a = a0 + (-.745 - a0) * f * f;
    if (t > d + .42) {
      final u = t - d - .42;
      a = -.745 + .07 * math.exp(-u * 7) * math.cos(u * 24);
    }
    p[0] = 203.7 + x + 46 * io(f);
    p[1] = 603.5 + y;
    p[2] = a;
    return p;
  }

  static double glowAt(double t, double w, double d) {
    if (t < 0) return .35;
    if (t < d) {
      return math.min(
        1.0,
        .35 +
            .65 * math.min(1.0, t / .15) * (.55 + .45 * speedAt(t, w, d) / 70),
      );
    }
    if (t < d + .42) return .7;
    return .7 - .52 * io(seg(t, d + .42, d + 1.02));
  }

  static void run(
    SpinningTopToyFrame f,
    double t,
    double w,
    double d,
    bool still, [
    double alpha = 1,
    double trailFade = 1,
    double nudge = 0,
  ]) {
    final p = pose(t, d, still);
    f.x = p[0];
    f.y = p[1];
    f.angle = still ? 0 : p[2] + (t >= 0 && t < d ? nudge : 0);
    f.spin = still ? 0 : spinAt(t, w, d);
    f.speed = still ? 0 : speedAt(t, w, d);
    f.glow = glowAt(t, w, d);
    f.alpha = alpha;
    f.fall = t >= d && !still ? clamp(f.angle / -.745) * alpha : 0;
    f.seconds = t < 0 ? 0 : math.min(t, d);
    f.down = t >= d;
    f.pill = false;
    f.best = 5.4;
    f.bestPop = 1;
    final tr = f.trail;
    for (var i = 0; i < 24; i++) {
      final ta = t - (i + 1) * .09;
      if (ta >= 0 && trailFade > 0 && !still) {
        final pa = pose(math.min(ta, d), d, false);
        tr[i * 3] = pa[0];
        tr[i * 3 + 1] = pa[1];
        tr[i * 3 + 2] =
            (1 - i / 24) * math.min(1.0, speedAt(ta, w, d) / 20) * trailFade;
      } else {
        tr[i * 3] = tr[i * 3 + 1] = tr[i * 3 + 2] = 0;
      }
    }
  }

  static void loopFrame(SpinningTopToyFrame f, double t) {
    final tr = t >= 7.35 ? 0.0 : t;
    final alpha = t < 7
        ? 1.0
        : t < 7.25
        ? 1 - seg(t, 7, 7.25)
        : seg(t, 7.35, 7.6);
    final fade = tr >= 7.25
        ? 0.0
        : tr < 7
        ? 1.0
        : 1 - seg(tr, 7, 7.25);
    run(f, tr - .4, 70, 5.2, false, alpha, fade);
    f.down = tr >= .4 + 5.2 && tr < 7.25;
    f.pill = t > .25 && t < .45;
  }

  int mode = 0, phase = 0;
  double last = -1, start = -1;
  bool still = false;
  double w0 = 70, duration = 5.2, tau = -1, nudge = 0, resetTime = 0;
  double flickAfter = 0;
  bool pill = false;
  double best = 5.4, bestAge = 1000, idle = 0;
  int touches = 0, flicks = 0, lands = 0;
  bool landed = false;
  final frame = SpinningTopToyFrame();

  void takeOver() {
    if (mode != 0) return;
    final t = start < 0 ? 0.0 : (last - start) % loop;
    mode = 1;
    w0 = 70;
    duration = 5.2;
    nudge = 0;
    landed = false;
    if (t < .4 || t >= 7.35) {
      phase = 0;
      tau = -1;
    } else if (t < 7) {
      phase = 1;
      tau = t - .4;
      landed = tau >= duration + .42;
    } else {
      phase = 2;
      tau = math.min(t, 7.25) - .4;
      resetTime = t - 7;
    }
  }

  void flick(double w) {
    phase = 1;
    w0 = w.clamp(40.0, 90.0);
    duration = durationOf(w0);
    tau = 0;
    nudge = 0;
    landed = false;
    flicks++;
  }

  void spin({double speed = 0, bool onTop = false}) {
    takeOver();
    idle = 0;
    final w = speed > 0 ? speed * .05 : 70.0;
    if (phase == 0) {
      flick(w);
    } else if (phase == 1 && tau < duration) {
      if (onTop && speed <= 0) nudge += .05;
    } else if (phase == 1) {
      phase = 2;
      resetTime = 0;
      flickAfter = w;
    } else {
      flickAfter = w;
    }
  }

  void touchDown({bool onPill = false}) {
    takeOver();
    touches++;
    idle = 0;
    if (onPill) pill = true;
  }

  void touchUp() {
    touches = math.max(0, touches - 1);
    pill = false;
    idle = 0;
  }

  void liveFrame() {
    final f = frame;
    if (phase == 2) {
      final r = resetTime, standing = r >= .35;
      final alpha = r < .25
          ? 1 - r / .25
          : standing
          ? clamp((r - .35) / .25)
          : 0.0;
      run(
        f,
        standing ? -1 : tau,
        w0,
        duration,
        still,
        alpha,
        standing ? 0 : 1 - clamp(r / .25),
      );
      f.down = !standing;
    } else {
      run(f, tau, w0, duration, still, 1, 1, nudge);
    }
    f.pill = pill;
    f.best = best;
    f.bestPop = bestAge < .3 ? 1 + .12 * math.sin(math.pi * bestAge / .3) : 1;
  }

  /// One frame at [now] seconds on the block's clock.
  void step(double now, bool auto) {
    final dt = last < 0 ? 0.0 : (now - last).clamp(0.0, .05);
    last = now;
    if (mode == 0) {
      if (auto && !still) {
        if (start < 0) start = now;
        loopFrame(frame, (now - start) % loop);
        return;
      }
      takeOver();
    }
    bestAge += dt;
    nudge *= math.exp(-3 * dt);
    if (phase == 1) {
      tau += dt;
      if (!landed && tau >= duration + .42) {
        landed = true;
        lands++;
        if (duration > best) {
          best = (duration * 10).round() / 10;
          bestAge = 0;
        }
      }
    } else if (phase == 2) {
      resetTime += dt;
      if (resetTime >= .6) {
        phase = 0;
        tau = -1;
        if (flickAfter > 0) {
          final w = flickAfter;
          flickAfter = 0;
          flick(w);
        } else if (auto && !still) {
          mode = 0;
          start = now;
          loopFrame(frame, 0);
          return;
        }
      }
    }
    liveFrame();
    final settled = phase == 0 || (phase == 1 && tau >= duration + 1.02);
    if (touches > 0 || !settled) {
      idle = 0;
      return;
    }
    idle += dt;
    if (!auto || idle < 2) return;
    if (phase == 1) {
      phase = 2;
      resetTime = 0;
    } else if (!still) {
      mode = 0;
      start = now;
      loopFrame(frame, 0);
    }
  }

  void setStill(bool value) {
    if (value == still) return;
    still = value;
    if (value) {
      takeOver();
    } else if (mode == 1) {
      idle = 2;
    }
  }

  /// Swift pauses its display link once the authored rock has decayed and nothing is pending.
  bool resting(bool auto) =>
      mode == 1 &&
      (still || !auto) &&
      touches == 0 &&
      (phase == 0 ||
          (!auto && phase == 1 && tau >= duration + 2.2 && bestAge >= .3));
}
