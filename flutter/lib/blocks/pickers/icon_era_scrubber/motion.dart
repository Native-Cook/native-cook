import 'dart:math' as math;

/// The year, the icon's lean and the demo finger (Swift's IconEraScrubberMotion.Frame).
class IconEraScrubberFrame {
  double year = IconEraScrubberMotion.first, lean = 0, finger = 0, fingerX = 0;

  void set(
    double year, [
    double lean = 0,
    double finger = 0,
    double fingerX = 0,
  ]) {
    this.year = year;
    this.lean = lean;
    this.finger = finger;
    this.fingerX = fingerX;
  }
}

/// Swift's IconEraScrubberMotion: the autoPlay script (a finger scrubbing 2008 → 2026 and flicking back).
abstract final class IconEraScrubberMotion {
  static const double loop = 10, first = 2008, last = 2026, step = 28;
  static const keys = [first, 2011.5, 2013, 2018, 2019.5, 2023.5, 2025, last];
  static const eras = [0.0, 0, 1, 1, 2, 2, 3, 3];
  static const moves = [
    (1.0, 2.0, 2012.3),
    (2.5, 3.3, 2016.0),
    (3.6, 4.6, 2020.0),
    (4.9, 5.8, 2024.3),
    (6.3, 6.9, last),
    (7.8, 9.4, first),
  ];

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();

  static double eraOf(double year) {
    if (year <= keys[0]) return 0;
    for (var i = 1; i < keys.length; i++) {
      if (year <= keys[i]) {
        final u = (year - keys[i - 1]) / (keys[i] - keys[i - 1]);
        return eras[i - 1] + (eras[i] - eras[i - 1]) * u;
      }
    }
    return 3;
  }

  static double yearAt(double t) {
    var y = first;
    for (var i = 0; i < moves.length; i++) {
      final m = moves[i];
      if (t < m.$1) continue;
      final k = i == moves.length - 1
          ? easeOut(seg(t, m.$1, m.$2))
          : easeInOut(seg(t, m.$1, m.$2));
      y += (m.$3 - y) * k;
    }
    return y;
  }

  static void frameAt(double t, IconEraScrubberFrame f) {
    final year = yearAt(t);
    final v = (yearAt(t + .03) - yearAt(t - .03)) / .06;
    f.set(year, (v * .18).clamp(-1.0, 1.0));
    for (var i = 0; i < moves.length; i++) {
      final m = moves[i];
      final b = i == moves.length - 1 ? m.$1 + .25 : m.$2;
      final p =
          easeOut(seg(t, m.$1 - .12, m.$1)) * (1 - easeOut(seg(t, b, b + .12)));
      if (p > 0) {
        f.finger = p;
        final from = i == 0 ? first : moves[i - 1].$3;
        f.fingerX = i == moves.length - 1
            ? -2.5 * easeOut(seg(t, m.$1, m.$1 + .25))
            : year - from;
      }
    }
  }

  /// Easing.bezier(0.77, 0, 0.175, 1), used by reduced motion and the return glide.
  static double timingEase(double x) {
    x = clamp01(x);
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 30; i++) {
      final u = (lo + hi) / 2, v = 1 - u;
      final bx = 3 * v * v * u * .77 + 3 * v * u * u * .175 + u * u * u;
      if (bx < x) {
        lo = u;
      } else {
        hi = u;
      }
    }
    final u = (lo + hi) / 2;
    return u * u * (3 - 2 * u);
  }
}

/// Reanimated's duration spring (mass 4, energy threshold 6e-9, 1.5 × perceptual duration), sampled
/// analytically; also a plain timing curve. Swift's IconEraScrubberAnimation.
class IconEraScrubberAnimation {
  IconEraScrubberAnimation.constant(double value)
    : from = value,
      to = value,
      start = 0,
      duration = 0;

  IconEraScrubberAnimation.timing(
    this.from,
    this.to,
    this.start,
    this.duration, {
    this.quadratic = false,
  });

  IconEraScrubberAnimation.glide(
    this.from,
    this.to,
    this.start,
    double duration,
    this.damping, [
    double velocity = 0,
  ]) : duration = 0 {
    final v = (to - from) * velocity < 0 ? 0.0 : velocity;
    final x = from - to, settle = duration * 1.5;
    if (x == 0 && v == 0) return;
    double energyFraction(double stiffness) {
      final w = math.sqrt(stiffness / 4) * damping;
      final ex = math.exp(-w * settle);
      final xt = (x + (v + x * w) * settle) * ex;
      final vt = -w * xt + (v + x * w) * ex;
      return (stiffness * xt * xt + 4 * vt * vt) /
              (stiffness * x * x + 4 * v * v) -
          6e-9;
    }

    var lo = 2.220446049250313e-16, hi = 8000.0;
    for (var i = 0; i < 100; i++) {
      final mid = (lo + hi) / 2;
      final e = energyFraction(mid);
      if (e.abs() <= 6e-12) {
        lo = hi = mid;
        break;
      }
      if (e > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    velocity = v;
    omega = math.sqrt((lo + hi) / 8);
    spring = true;
    this.duration = settle;
    // A callback fires on the first display frame below the energy threshold.
    final n = math.max(1, (settle * 240).ceil());
    final norm = x * x + math.pow(v / omega, 2);
    for (var i = 1; i <= n; i++) {
      final t = i / 240;
      final d = _raw(t, false), s = _raw(t, true);
      if ((d * d + math.pow(s / omega, 2)) / norm <= 6e-9) {
        this.duration = t;
        break;
      }
    }
  }

  final double from, to, start;
  double duration, damping = 1, velocity = 0, omega = 0;
  bool spring = false, quadratic = false;

  double _raw(double t, bool speed) {
    final x = from - to, w = omega, z = damping;
    final ex = math.exp(-z * w * t), wd = w * math.sqrt(math.max(0, 1 - z * z));
    if (wd > 0) {
      final c = math.cos(wd * t),
          s = math.sin(wd * t),
          b = (velocity + z * w * x) / wd;
      final displacement = ex * (x * c + b * s);
      return speed
          ? -z * w * displacement + ex * (-x * wd * s + b * wd * c)
          : displacement;
    }
    final displacement = ex * (x + (velocity + w * x) * t);
    return speed ? -w * displacement + ex * (velocity + w * x) : displacement;
  }

  double value(double now) {
    final t = math.max(0.0, now - start);
    if (duration <= 0 || t >= duration) return to;
    if (spring) return to + _raw(t, false);
    final u = t / duration;
    final k = quadratic
        ? (u < .5 ? 2 * u * u : 1 - math.pow(-2 * u + 2, 2) / 2)
        : IconEraScrubberMotion.timingEase(u);
    return from + (to - from) * k;
  }

  double speed(double now) => spring && now - start < duration
      ? _raw(math.max(0, now - start), true)
      : 0;

  double get end => start + duration;
}

/// Screen layout (Swift's IconEraScrubberTheme.Layout).
class IconEraScrubberLayout {
  const IconEraScrubberLayout(this.w, this.h, this.top, this.bottom);
  final double w, h, top, bottom;
  static const iconHalf = 110.0;
  double get titleTop => top + 12;
  double get iconX => w / 2;
  double get iconY => (top + (h - top - bottom) * .36 + .5).floorToDouble();
  double get yearTop => iconY + iconHalf + 44;
  double get rulerTop => h - math.max(bottom, 16) - 96;
}

/// Swift's IconEraScrubberDriver: the loop, a touch taking over, the glides and the idle return. Every frame,
/// including the 2 s idle return, is sampled from the time without writing state.
class IconEraScrubberDriver {
  bool autoPlay = true, reduced = false;
  bool manual = false, held = false, dragging = false, _rulerTouch = false;
  IconEraScrubberAnimation year = IconEraScrubberAnimation.constant(
    IconEraScrubberMotion.first,
  );
  IconEraScrubberAnimation lean = IconEraScrubberAnimation.constant(0);
  double _grabbedYear = IconEraScrubberMotion.first,
      lastTouch = -100,
      _touchStarted = 0,
      _pressedAt = 0;
  double _caughtFinger = 0,
      _caughtFingerX = 0,
      _autoStart = 0,
      _phaseBase = 0,
      _phaseStart = 0;

  /// The light phase of the last [sample].
  double phase = 0;

  /// Whether the last [sample] came from a touch (selection haptics play only then).
  bool sampledManual = false;

  void configure(bool auto, bool reduced, double t) {
    autoPlay = auto;
    this.reduced = reduced;
    manual = held = dragging = false;
    _autoStart = t;
    _phaseBase = 0;
    _phaseStart = t;
    year = IconEraScrubberAnimation.constant(IconEraScrubberMotion.first);
    lean = IconEraScrubberAnimation.constant(0);
    lastTouch = -100;
  }

  final _scratch = IconEraScrubberFrame();

  void preferences(bool auto, bool reduced, double t) {
    sample(t, _scratch);
    _phaseBase = phase;
    _phaseStart = t;
    autoPlay = auto;
    this.reduced = reduced;
    year = IconEraScrubberAnimation.constant(_scratch.year);
    lean = IconEraScrubberAnimation.constant(reduced ? 0 : _scratch.lean);
    _caughtFinger = 0;
    held = dragging = false;
    manual = !auto || reduced;
    _autoStart = t;
    lastTouch = t;
  }

  void sample(double t, IconEraScrubberFrame f) {
    const m = IconEraScrubberMotion.loop;
    final auto = autoPlay && !reduced;
    phase = _phaseBase + (reduced ? 0 : 2 * math.pi * (t - _phaseStart) / m);
    if (!manual) {
      sampledManual = !auto;
      if (auto) {
        IconEraScrubberMotion.frameAt((t - _autoStart) % m, f);
      } else {
        f.set(year.value(t));
      }
      return;
    }
    final resume = math.max(lastTouch, year.end) + 2;
    if (auto && !held && t >= resume) {
      final y = year.value(resume);
      final back = (y - IconEraScrubberMotion.first).abs() > .001 ? 1.2 : 0.0;
      if (t >= resume + back) {
        sampledManual = false;
        IconEraScrubberMotion.frameAt((t - resume - back) % m, f);
        return;
      }
      sampledManual = true;
      final k = IconEraScrubberMotion.timingEase((t - resume) / back);
      f.set(y + (IconEraScrubberMotion.first - y) * k, lean.value(t));
      return;
    }
    sampledManual = true;
    final fade = IconEraScrubberMotion.clamp01((t - _touchStarted) / .15);
    final eased = fade < .5
        ? 2 * fade * fade
        : 1 - math.pow(-2 * fade + 2, 2) / 2;
    f.set(
      year.value(t),
      reduced ? 0 : lean.value(t),
      _caughtFinger * (1 - eased),
      _caughtFingerX,
    );
  }

  /// Whether a frame later than [t] can differ from it.
  bool moving(double t) {
    if (held || t < math.max(year.end, lean.end)) return true;
    if (reduced) return false;
    return true; // the lights drift and the loop runs
  }

  void _takeOver(double t) {
    sample(t, _scratch);
    // A resumed loop can be running even while the earlier manual event is retained.
    if (!sampledManual) {
      year = IconEraScrubberAnimation.constant(_scratch.year);
      lean = IconEraScrubberAnimation.timing(
        _scratch.lean,
        0,
        t,
        .3,
        quadratic: true,
      );
      _caughtFinger = _scratch.finger;
      _caughtFingerX = _scratch.fingerX;
      _touchStarted = t;
    }
    manual = true;
    lastTouch = t;
  }

  void began(double t, double x, double y, IconEraScrubberLayout l) {
    sample(t, _scratch);
    final caught = _scratch.year;
    _takeOver(t);
    held = true;
    dragging = false;
    _pressedAt = t;
    _rulerTouch = y >= l.rulerTop - 24 && y <= l.rulerTop + 72;
    if (_rulerTouch) year = IconEraScrubberAnimation.constant(caught);
    _grabbedYear = year.value(t);
  }

  void changed(double t, double dx, double dy, double vx) {
    const first = IconEraScrubberMotion.first,
        last = IconEraScrubberMotion.last;
    lastTouch = t;
    if (!_rulerTouch || !(dragging || math.sqrt(dx * dx + dy * dy) >= 2))
      return;
    dragging = true;
    var y = _grabbedYear - dx / IconEraScrubberMotion.step;
    if (y < first) y = first - .6 * (1 - math.exp((y - first) / .6));
    if (y > last) y = last + .6 * (1 - math.exp(-(y - last) / .6));
    year = IconEraScrubberAnimation.constant(y);
    if (!reduced) {
      final k = (-vx / IconEraScrubberMotion.step / 30).clamp(-1.0, 1.0);
      // Reanimated continues an already-running spring when its target is unchanged.
      if (lean.to != k || t >= lean.end) {
        lean = IconEraScrubberAnimation.glide(
          lean.value(t),
          k,
          t,
          .3,
          .8,
          lean.speed(t),
        );
      }
    }
  }

  void ended(
    double t,
    double x,
    double vx,
    IconEraScrubberLayout l, {
    required bool cancelled,
  }) {
    held = false;
    lastTouch = t;
    if (_rulerTouch) {
      lean = reduced
          ? IconEraScrubberAnimation.constant(0)
          : IconEraScrubberAnimation.glide(
              lean.value(t),
              0,
              t,
              .5,
              .7,
              lean.speed(t),
            );
      if (dragging) {
        final v = -vx / IconEraScrubberMotion.step;
        _glide((year.value(t) + .3 * v + .5).floorToDouble(), v, t);
      } else if (!cancelled && t - _pressedAt <= .5) {
        _glide(
          (year.value(t) + (x - l.w / 2) / IconEraScrubberMotion.step + .5)
              .floorToDouble(),
          0,
          t,
        );
      }
    }
    dragging = false;
  }

  void _glide(double to, double velocity, double t) {
    to = to.clamp(IconEraScrubberMotion.first, IconEraScrubberMotion.last);
    final y = year.value(t);
    year = reduced
        ? IconEraScrubberAnimation.timing(y, to, t, .3)
        : IconEraScrubberAnimation.glide(
            y,
            to,
            t,
            .7,
            .85,
            velocity + year.speed(t),
          );
  }

  /// One year on (the adjustable semantic action).
  void step(int direction, double t) {
    sample(t, _scratch);
    final caught = _scratch.year;
    _takeOver(t);
    year = IconEraScrubberAnimation.constant(caught);
    _glide((year.value(t) + .5).floorToDouble() + direction, 0, t);
  }
}
