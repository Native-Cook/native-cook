import 'dart:math' as math;

// App Icon Atelier: the glasses, the layout and the film of AppIconAtelierTheme / Motion / Clock
// (Swift), numbers as written there.

class AppIconAtelierGlass {
  const AppIconAtelierGlass(
    this.name,
    this.note,
    this.r,
    this.g,
    this.b,
    this.density,
    this.frost,
    this.film,
    this.glow,
    this.light,
    this.deep,
  );
  final String name, note;
  final double r, g, b, density, frost, film, glow;
  final int light, deep;

  static const all = [
    AppIconAtelierGlass(
      'Lilac Glass',
      'The original. Clear, cool, a touch of violet.',
      .58,
      .4,
      .98,
      1.1,
      0,
      .55,
      0,
      0xE4DAFB,
      0x9B7BEA,
    ),
    AppIconAtelierGlass(
      'Pearl',
      'Milky glass with a mother-of-pearl sheen.',
      .97,
      .95,
      .99,
      .6,
      .75,
      1,
      0,
      0xFFFFFF,
      0xD9D3E6,
    ),
    AppIconAtelierGlass(
      'Mint Frost',
      'Sandblasted glass the colour of sea mist.',
      .6,
      .92,
      .8,
      1,
      .6,
      .3,
      0,
      0xE2F7EE,
      0x7FCDB0,
    ),
    AppIconAtelierGlass(
      'Amber',
      'Warm honey glass, poured thick.',
      1,
      .72,
      .32,
      1.5,
      .05,
      .25,
      0,
      0xFCE6C4,
      0xE39A3B,
    ),
    AppIconAtelierGlass(
      'Smoke',
      'Dark glass, with the heart lit from within.',
      .36,
      .33,
      .46,
      2,
      .1,
      .6,
      .8,
      0x8C849E,
      0x2B2638,
    ),
  ];
}

/// Screen coordinates in points from the full-screen origin, as in Swift's `Layout`.
class AppIconAtelierLayout {
  AppIconAtelierLayout(this.w, this.h, this.top, this.bottom) {
    ctaTop = h - math.max(bottom, 16) - 8 - 56;
    cardY = ctaTop - 24 - 168;
    homeLabelTop = cardY - 12 - 18;
    chipsTop = homeLabelTop - 32 - 52;
    noteTop = chipsTop - 24 - 20;
    nameTop = noteTop - 4 - 42;
    eyebrowTop = nameTop - 4 - 16;
    final room0 = top + 44, room = eyebrowTop - room0;
    heroX = w / 2;
    heroS = math.min(math.min(w * .25, room * .36), 104);
    heroY = room0 + room * .44;
    cardW = w - 32;
    final gap = (cardW - 56 - 240) / 3;
    appX = [for (var i = 0; i < 4; i++) 16 + 28 + 30 + i * (60 + gap)];
    appsY = cardY + 30 + 26 + 30;
    chipsLeft = (w - 324) / 2;
  }

  final double w, h, top, bottom;
  late final double ctaTop,
      cardY,
      homeLabelTop,
      chipsTop,
      noteTop,
      nameTop,
      eyebrowTop;
  late final double heroX, heroY, heroS, cardW, appsY, chipsLeft;
  final double cardX = 16;
  late final List<double> appX;

  double chip(double i) => chipsLeft + 26 + i * 68;

  double flightX(double p) {
    final u = 1 - p;
    return u * u * heroX + 2 * u * p * (heroX + w * .3) + p * p * appX[2];
  }

  double flightY(double p) {
    final u = 1 - p;
    return u * u * heroY + 2 * u * p * (heroY + appsY) * .5 + p * p * appsY;
  }

  bool same(AppIconAtelierLayout o) =>
      o.w == w && o.h == h && o.top == top && o.bottom == bottom;
}

class AppIconAtelierFrame {
  int a = 0, b = 1;
  double dir = 1,
      front = AppIconAtelierMotion.end,
      lean = 0,
      bob = 0,
      press = 0,
      peek = 0,
      land = 0;
  double finger = 0, fingerX = 0, fingerPress = 0, phase = 0, pop = 0;
  int fingerAt = 0, applied = 0;

  int get shown => AppIconAtelierMotion.progress(front, dir) > .5 ? b : a;
  double get sel =>
      a +
      (b - a) *
          AppIconAtelierMotion.ease(AppIconAtelierMotion.progress(front, dir));

  void reset() {
    a = 0;
    b = 1;
    dir = 1;
    front = AppIconAtelierMotion.end;
    lean = bob = press = peek = land = finger = fingerX = fingerPress = phase =
        pop = 0;
    fingerAt = 0;
  }

  double operator [](int k) => switch (k) {
    _K.front => front,
    _K.press => press,
    _K.peek => peek,
    _K.lean => lean,
    _K.bob => bob,
    _K.land => land,
    _K.finger => finger,
    _K.fingerPress => fingerPress,
    _ => pop,
  };

  void operator []=(int k, double v) {
    switch (k) {
      case _K.front:
        front = v;
      case _K.press:
        press = v;
      case _K.peek:
        peek = v;
      case _K.lean:
        lean = v;
      case _K.bob:
        bob = v;
      case _K.land:
        land = v;
      case _K.finger:
        finger = v;
      case _K.fingerPress:
        fingerPress = v;
      default:
        pop = v;
    }
  }
}

abstract final class _K {
  static const front = 0,
      press = 1,
      peek = 2,
      lean = 3,
      bob = 4,
      land = 5,
      finger = 6,
      fingerPress = 7,
      pop = 8;
}

abstract final class AppIconAtelierMotion {
  static const double loop = 10,
      end = 1.45,
      tau = math.pi * 2,
      phaseSpeed = math.pi * 6 / 10;

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double out(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double fling(double x) => x * x * (2 - x);
  static double arrive(double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    return 1 - math.exp(-5.2 * x) * math.cos(6.4 * x) * (1 - x);
  }

  static double progress(double f, double d) =>
      clamp(d > 0 ? (end - f) / (2 * end) : (f + end) / (2 * end));
  static double meniscus(double f) => 1 - clamp((f.abs() - 1) / .4);
  static double tap(double t, double at) =>
      out(seg(t, at - .02, at + .08)) * (1 - out(seg(t, at + .12, at + .26)));

  /// The autoplay film at loop time [t], written into [f] (the applied glass is left as it is).
  static void at(double t, AppIconAtelierFrame f) {
    f.reset();
    if (t < 3.11) {
      final fx = .85 - 1.7 * fling(seg(t, .95, 2));
      f.front = t < 2
          ? end + (fx - end) * out(seg(t, .95, 1.15))
          : -.85 - (end - .85) * out(seg(t, 2, 3.11));
      f.lean =
          -.16 * math.sin(math.pi * seg(t, .95, 2)) +
          .05 * math.sin(math.pi * seg(t, 2, 2.8));
      f.finger = out(seg(t, .8, .95)) * (1 - out(seg(t, 2, 2.2)));
      f.fingerX = fx;
      f.press = out(seg(t, .9, 1.05)) * (1 - out(seg(t, 1.95, 2.15)));
      f.fingerPress = f.press;
    } else if (t < 4.35) {
      f.a = 1;
      f.b = 3;
      f.front = end - 2 * end * ease(seg(t, 3.45, 4.35));
      f.finger = out(seg(t, 3.2, 3.33)) * (1 - out(seg(t, 3.49, 3.65)));
      f.fingerAt = 1;
      f.fingerX = 3;
      f.fingerPress = tap(t, 3.35);
    } else if (t < 8.05) {
      f.a = 3;
      f.b = 3;
      f.press = out(seg(t, 4.95, 5.25)) * (1 - out(seg(t, 5.3, 5.55)));
      f.peek = arrive(seg(t, 5.3, 5.95)) * (1 - arrive(seg(t, 6.95, 7.65)));
      f.land =
          .07 *
          math.sin(math.pi * seg(t, 5.83, 6.23)) *
          (1 - seg(t, 5.83, 6.23));
      f.land +=
          .05 *
          math.sin(math.pi * seg(t, 7.51, 7.91)) *
          (1 - seg(t, 7.51, 7.91));
      f.finger = out(seg(t, 4.8, 4.95)) * (1 - out(seg(t, 6.9, 7.06)));
      f.fingerPress = out(seg(t, 4.95, 5.07)) * (1 - out(seg(t, 6.9, 7.02)));
    } else {
      f.a = 3;
      f.b = 0;
      f.dir = -1;
      f.front = -end + 2 * end * ease(seg(t, 8.35, 9.25));
      if (t >= 9.25) {
        f.a = 0;
        f.b = 1;
        f.dir = 1;
        f.front = end;
      }
      f.finger = out(seg(t, 8.1, 8.23)) * (1 - out(seg(t, 8.39, 8.55)));
      f.fingerAt = 1;
      f.fingerX = 0;
      f.fingerPress = tap(t, 8.25);
    }
    f.bob = .025 * math.sin(tau * t / loop) * (1 - f.peek);
    f.lean += .04 * math.sin(2 * tau * t / loop);
    f.phase = (phaseSpeed * t) % tau;
  }

  /// The glass the film shows at [t] (for the name's cross-fade in a frozen frame).
  static int shownAt(double t, AppIconAtelierFrame scratch) {
    at(t, scratch);
    return scratch.shown;
  }

  /// Reanimated's cubic-bezier timing solver.
  static double bezier(double x, double x1, double y1, double x2, double y2) {
    double value(double t, double a, double b) =>
        3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (value(mid, x1, x2) < x) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return value((lo + hi) / 2, y1, y2);
  }
}

class _Anim {
  _Anim(
    this.from,
    this.to,
    this.start,
    this.duration,
    this.curve, {
    this.velocity = 0,
    this.omega = 0,
    this.damping = 1,
    this.energy = 0,
    this.done,
  });
  final double from, to, start, duration, omega, damping, energy;
  final int curve;
  double velocity;
  final void Function()? done;
}

/// Haptic kinds the driver asks for: a step between glasses, a landing, an icon set.
enum AppIconAtelierBuzz { select, land, success }

/// AppIconAtelierClock (Swift): the autoplay film, and once a finger touches, timed and Reanimated-style
/// springs stepped per frame; 2 s after the last touch it glides back to Lilac Glass and the film restarts.
class AppIconAtelierDriver {
  AppIconAtelierDriver(this.auto);

  /// autoPlay && !reduced.
  bool auto;
  bool reduced = false;
  final f = AppIconAtelierFrame();
  final _anims = <int, _Anim>{};
  double now = 0,
      t = 0,
      _lastTouch = -100,
      _updatedUntil = -100,
      _frontFrom = AppIconAtelierMotion.end;
  bool manual = false, _resumeAsked = false, dragging = false, holding = false;
  int _pending = -1;
  final buzz = <AppIconAtelierBuzz>[];

  bool get updated => now < _updatedUntil;
  // With autoplay the clock always runs: it waits out the 2 s before the return.
  bool get moving =>
      auto || _anims.isNotEmpty || holding || dragging || updated;

  void _timing(
    int key,
    double to,
    double duration, [
    int curve = 0,
    void Function()? done,
  ]) => _anims[key] = _Anim(f[key], to, now, duration, curve, done: done);

  // Duration springs with Reanimated 4's mass, energy threshold and stiffness bisection.
  void _spring(
    int key,
    double to,
    double duration,
    double damping, [
    double velocity = 0,
    void Function()? done,
  ]) {
    final x = f[key] - to;
    var v = (_anims[key]?.velocity ?? 0) + velocity;
    if (to > f[key] && v < 0 || to < f[key] && v > 0) v = 0;
    const mass = 4.0, threshold = 6e-9;
    final settling = duration * 1.5;
    double energy(double k) {
      final omega = math.sqrt(k / mass) * damping,
          e = math.exp(-omega * settling);
      final xt = (x + (v + x * omega) * settling) * e;
      final vt = xt * -omega + (v + x * omega) * e;
      final initial = .5 * k * x * x + .5 * mass * v * v;
      return initial == 0
          ? 0
          : (.5 * k * xt * xt + .5 * mass * vt * vt) / initial;
    }

    var lo = 2.220446049250313e-16, hi = 8000.0;
    for (var i = 0; i < 100; i++) {
      final mid = (lo + hi) / 2, diff = energy(mid) - threshold;
      if (diff.abs() <= threshold * 1e-3) {
        lo = hi = mid;
        break;
      }
      if (diff > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final k = (lo + hi) / 2;
    _anims[key] = _Anim(
      f[key],
      to,
      now,
      duration,
      3,
      velocity: v,
      omega: math.sqrt(k / mass),
      damping: damping,
      energy: .5 * k * x * x + 2 * velocity * velocity,
      done: done,
    );
  }

  void _advance(double dt) {
    for (final key in _anims.keys.toList(growable: false)) {
      final a = _anims[key];
      if (a == null) continue;
      var done = false;
      if (a.curve == 3) {
        final h = math.min(dt, .064),
            x = f[key] - a.to,
            z = a.damping,
            w = a.omega,
            e = math.exp(-z * w * h);
        double next, velocity;
        if (z < 1) {
          final wd = w * math.sqrt(1 - z * z),
              s = math.sin(wd * h),
              c = math.cos(wd * h);
          final frag = e * (s * (a.velocity + z * w * x) / wd + x * c);
          next = a.to + frag;
          velocity =
              -z * w * frag + e * (c * (a.velocity + z * w * x) - wd * x * s);
        } else {
          final q = x + (a.velocity + w * x) * h;
          next = a.to + e * q;
          velocity = e * (-w * q + a.velocity + w * x);
        }
        a.velocity = velocity;
        f[key] = next;
        final energy =
            2 * w * w * (next - a.to) * (next - a.to) + 2 * velocity * velocity;
        done = a.energy == 0 || energy / a.energy <= 6e-9;
      } else {
        final p = AppIconAtelierMotion.clamp((now - a.start) / a.duration);
        final k = switch (a.curve) {
          1 => AppIconAtelierMotion.bezier(p, .23, 1, .32, 1),
          2 => AppIconAtelierMotion.bezier(p, .77, 0, .175, 1),
          4 => p,
          _ => p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2,
        };
        f[key] = a.from + (a.to - a.from) * k;
        done = p >= 1;
      }
      if (done && identical(_anims[key], a)) {
        f[key] = a.to;
        _anims.remove(key);
        a.done?.call();
      }
    }
  }

  void step(double dt) {
    dt = dt.clamp(0.0, .5);
    now += dt;
    if (auto && !manual) {
      t = (t + dt) % AppIconAtelierMotion.loop;
      AppIconAtelierMotion.at(t, f);
      return;
    }
    final wasLanded = f.peek > .96;
    _advance(dt);
    if (!reduced)
      f.phase =
          (f.phase + AppIconAtelierMotion.phaseSpeed * dt) %
          AppIconAtelierMotion.tau;
    if (!wasLanded && f.peek > .96) {
      if (!reduced)
        _timing(_K.land, .07, .09, 1, () => _spring(_K.land, 0, .42, .5));
      buzz.add(AppIconAtelierBuzz.land);
    }
    if (auto && !holding && !dragging && now - _lastTouch >= 2) {
      if (!_resumeAsked) {
        _resumeAsked = true;
        if (f.peek > .001) _spring(_K.peek, 0, .6, .8);
        if (f.a != 0 || _pending >= 0) _goTo(0);
      } else {
        final k = AppIconAtelierMotion.progress(f.front, f.dir);
        if (f.a == 0 &&
            (k < .0005 || k > .9995) &&
            f.peek.abs() < .002 &&
            f.lean.abs() < .003 &&
            f.bob.abs() < .001) {
          _resumeAsked = false;
          t = 0;
          manual = false;
          _anims.clear();
          AppIconAtelierMotion.at(0, f);
        }
      }
    }
  }

  /// Reduce Motion on or off (Swift `configure`).
  void configure(bool reduce, bool autoPlay) {
    reduced = reduce;
    auto = autoPlay && !reduce;
    if (reduce) {
      manual = true;
      final k = AppIconAtelierMotion.progress(f.front, f.dir),
          d = f.dir,
          keep = k > .5;
      if (k > .001 && k < .999) {
        _timing(
          _K.front,
          keep ? -d * AppIconAtelierMotion.end : d * AppIconAtelierMotion.end,
          .2,
          0,
          () {
            if (!keep) return;
            f.a = f.b;
            f.front = d * AppIconAtelierMotion.end;
          },
        );
      }
      for (final key in const [
        _K.peek,
        _K.bob,
        _K.lean,
        _K.press,
        _K.land,
        _K.finger,
        _K.fingerPress,
      ]) {
        if (f[key] != 0) _timing(key, 0, .2);
      }
    } else {
      manual = !auto;
      t = 0;
    }
  }

  void _takeOver() {
    _lastTouch = now;
    _resumeAsked = false;
    if (manual) return;
    manual = true;
    _timing(_K.finger, 0, .15);
    f.fingerPress = 0;
    _timing(_K.bob, 0, .5, 1);
    _spring(_K.lean, 0, .5, .85);
    _timing(_K.press, 0, .15);
    _timing(_K.land, 0, .15);
    if (f.peek > .001 && !holding) _spring(_K.peek, 0, .6, .75);
    final k = AppIconAtelierMotion.progress(f.front, f.dir);
    if (k > .001 && k < .999) {
      final d = f.dir;
      _timing(
        _K.front,
        -d * AppIconAtelierMotion.end,
        .26 + .5 * (1 - k),
        1,
        () {
          f.a = f.b;
          f.front = d * AppIconAtelierMotion.end;
        },
      );
    }
  }

  void _startSweep(int i) {
    if (i == f.a || i < 0 || i > 4) return;
    final d = i > f.a ? 1.0 : -1.0;
    f.dir = d;
    f.b = i;
    f.front = d * AppIconAtelierMotion.end;
    _timing(
      _K.front,
      -d * AppIconAtelierMotion.end,
      reduced ? .22 : .9,
      reduced ? 4 : 2,
      () {
        f.a = i;
        f.front = d * AppIconAtelierMotion.end;
        buzz.add(AppIconAtelierBuzz.select);
      },
    );
  }

  void _goTo(int i) {
    final k = AppIconAtelierMotion.progress(f.front, f.dir);
    if (k > .001 && k < .999) {
      _pending = i;
      final d = f.dir;
      _timing(_K.front, -d * AppIconAtelierMotion.end, .16, 1, () {
        f.a = f.b;
        f.front = d * AppIconAtelierMotion.end;
        final n = _pending;
        _pending = -1;
        if (n >= 0) _startSweep(n);
      });
    } else {
      _startSweep(i);
    }
  }

  void pick(int i) {
    _takeOver();
    _goTo(i);
  }

  void stepBy(int d) => pick((f.shown + d).clamp(0, 4));

  void apply() {
    _takeOver();
    final i = f.shown;
    if (i == f.applied) return;
    f.applied = i;
    _updatedUntil = now + 1.8;
    if (!reduced)
      _timing(_K.pop, 1, .12, 1, () => _spring(_K.pop, 0, .65, .45));
    buzz.add(AppIconAtelierBuzz.success);
  }

  void heroDown() {
    _takeOver();
    if (!reduced) _timing(_K.press, 1, .3, 1);
  }

  void heroDragStart(double dx, double size) {
    dragging = true;
    final k = AppIconAtelierMotion.progress(f.front, f.dir);
    if (k <= .001 || k >= .999) {
      if (k >= .999) f.a = f.b;
      f.dir = dx < 0 ? 1 : -1;
      final target = f.a + f.dir.toInt();
      f.b = target >= 0 && target < 5 ? target : f.a;
      f.front = f.dir * AppIconAtelierMotion.end;
    }
    _anims.remove(_K.front);
    _pending = -1;
    _frontFrom = f.front - dx / size;
  }

  void heroDrag(double dx, double vx, double size) {
    _lastTouch = now;
    final start = f.dir * AppIconAtelierMotion.end;
    var front = _frontFrom + dx / size;
    if (f.a == f.b) {
      final over = (start - front) * f.dir;
      front = start - f.dir * (over > 0 ? over / (1 + over / .35) : 0);
    }
    f.front = front.clamp(-AppIconAtelierMotion.end, AppIconAtelierMotion.end);
    if (!reduced)
      f.lean = f.lean * .8 + .2 * (vx / (size * 22)).clamp(-.22, .22);
  }

  void heroHold() {
    holding = true;
    _timing(_K.press, 0, .2);
    if (reduced) {
      _timing(_K.peek, 1, .2);
    } else {
      _spring(_K.peek, 1, .65, .7);
    }
  }

  void heroUp(double vx, double size, {bool cancel = false}) {
    _lastTouch = now;
    if (dragging && !cancel) {
      final d = f.dir,
          k = AppIconAtelierMotion.progress(f.front, d),
          v = vx / size,
          along = -v * d;
      final commit = f.b != f.a && along > -1.2 && (k > .45 || along > 1.2);
      void done() {
        if (!commit) return;
        f.a = f.b;
        f.front = d * AppIconAtelierMotion.end;
        buzz.add(AppIconAtelierBuzz.select);
      }

      final target = commit
          ? -d * AppIconAtelierMotion.end
          : d * AppIconAtelierMotion.end;
      if (reduced) {
        _timing(_K.front, target, .22, 0, done);
      } else {
        _spring(_K.front, target, .62, .92, v, done);
      }
    }
    dragging = false;
    _timing(_K.press, 0, .16, 1);
    _spring(_K.lean, 0, .65, .6);
    if (holding) {
      holding = false;
      if (reduced) {
        _timing(_K.peek, 0, .2);
      } else {
        _spring(_K.peek, 0, .7, .72);
      }
    }
  }
}
