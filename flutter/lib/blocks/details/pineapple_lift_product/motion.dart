import 'dart:math' as math;

/// What the art needs for one frame (PineappleLiftProductMotion.Frame). Reused between frames.
class PineappleLiftFrame {
  double open = 0, rise = 0, squash = 0, glow = 0, drift = 0, sheen = -1;
  static const maxBursts = 6;
  final burstAge = List<double>.filled(maxBursts, 0);
  final burstStrength = List<double>.filled(maxBursts, 0);
  int bursts = 0;

  void clear() {
    open = rise = squash = glow = drift = 0;
    sheen = -1;
    bursts = 0;
  }

  void addBurst(double age, double strength) {
    if (bursts == maxBursts) return;
    burstAge[bursts] = age;
    burstStrength[bursts] = strength;
    bursts++;
  }
}

/// Timing of Pineapple Lift Product: every value is a pure function of the loop time.
abstract final class PineappleLiftProductMotion {
  static const loop = 7.0;
  static const burstAt = 1.45, landAt = 5.75;
  static const dropCount = 54, globCount = 7, gravity = 1300.0;

  static double mod(double a, double b) {
    final r = a % b;
    return r < 0 ? r + b : r;
  }

  static double clamp(double v, [double lo = 0, double hi = 1]) =>
      math.min(math.max(v, lo), hi);
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInCubic(double x) => x * x * x;
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeInOutSine(double x) => -(math.cos(math.pi * x) - 1) / 2;
  static double smoothstep(double x) => x * x * (3 - 2 * x);

  /// A released spring's remaining share of its start value (zero start velocity).
  static double springDecay(double tau, double z, double response) {
    if (tau <= 0) return 1;
    final w = 2 * math.pi / response;
    final wd = w * math.sqrt(1 - z * z);
    return math.exp(-z * w * tau) *
        (math.cos(wd * tau) + z * w / wd * math.sin(wd * tau));
  }

  static double springStep(double tau, double z, double response) =>
      tau <= 0 ? 0 : 1 - springDecay(tau, z, response);

  static double hash(double x) {
    final s = math.sin(x * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// Rest → press and lift → the bottle rises in a ring of drops → hovers → sinks → the top lands.
  static PineappleLiftFrame loopFrame(double t, PineappleLiftFrame f) {
    f.clear();
    final press =
        easeInOutSine(seg(t, 1.0, 1.15)) *
        (1 - easeOutCubic(seg(t, 1.15, 1.35)));
    final up = springStep(t - 1.15, .62, .62);
    f.open = up * (1 - easeInCubic(seg(t, 5.0, 5.75)));
    final lift = springStep(t - 1.3, .55, .7);
    f.rise = lift * (1 - easeInOutCubic(seg(t, 4.6, 5.5)));
    f.squash = 5 * press - hop(t - landAt) * (1 - smoothstep(seg(t, 6.2, 6.6)));
    f.glow =
        easeOutCubic(seg(t, 1.3, 2.2)) * (1 - easeInOutCubic(seg(t, 4.6, 5.4)));
    f.drift =
        easeOutCubic(seg(t, 1.3, 2.6)) * (1 - easeInOutCubic(seg(t, 4.6, 6.0)));
    if (t > 2.7 && t < 3.6) f.sheen = easeInOutSine(seg(t, 2.7, 3.6));
    final a = t - burstAt;
    if (a >= 0 && a < 1.9) f.addBurst(a, 1);
    final b = t - landAt;
    if (b >= 0 && b < 1.2) f.addBurst(b, .45);
    return f;
  }

  /// The landing hop of the top half, in pt.
  static double hop(double tau) => tau < 0 || tau > .9
      ? 0
      : 7 * math.exp(-7 * tau) * math.sin(11 * tau).abs();
}

typedef _M = PineappleLiftProductMotion;

/// The finger: drag up to lift (the bottle follows), release to spring back, tap for a hop and a
/// splash. Two seconds after the last touch the loop starts again from rest (PineappleLiftProductTouch).
class PineappleLiftTouch {
  static const idle = 2.0, dragSpan = 200.0;

  bool touching = false;
  double _base = 0, _startOpen = 0, dragOpen = 0;
  bool _armed = true;
  double _releaseClock = -100, _releaseOpen = 0, _releaseRise = 0;
  double _landClock = -100, _tapClock = -100, _lastClock = -100;
  final _burstClock = <double>[], _burstStrength = <double>[];
  final _hapticDue = <double>[];

  double get restsAfter => _lastClock + idle;

  double? loopTime(double clock, bool autoPlay) {
    if (touching || clock < _lastClock + idle) return null;
    if (!autoPlay) return 0;
    if (_lastClock > -50) _base = _lastClock + idle;
    return _M.mod(clock - _base, _M.loop);
  }

  PineappleLiftFrame frame(double clock, bool autoPlay, PineappleLiftFrame f) {
    final t = loopTime(clock, autoPlay);
    if (t != null) {
      if (autoPlay) return _M.loopFrame(t, f);
      return f..clear();
    }
    f.clear();
    final tap = _tapPulse(clock - _tapClock);
    if (touching) {
      f.open = dragOpen;
      f.rise = math.max(0, dragOpen);
    } else {
      final tau = clock - _releaseClock;
      f.open = _releaseOpen * _M.springDecay(tau, .78, .5) + tap;
      f.rise = _releaseRise * _M.springDecay(tau, .62, .62) + .55 * tap;
    }
    f.squash = -_M.hop(clock - _landClock) * .8;
    f.glow = _M.clamp(f.rise);
    f.drift = _M.clamp(f.open);
    for (var i = 0; i < _burstClock.length; i++) {
      final c = _burstClock[i];
      if (clock >= c && clock - c < 1.9)
        f.addBurst(clock - c, _burstStrength[i]);
    }
    return f;
  }

  static double _tapPulse(double tau) =>
      tau < 0 || tau > .42 ? 0 : .3 * math.sin(math.pi * tau / .42);

  final _carry = PineappleLiftFrame();

  void begin(double clock, bool autoPlay) {
    // Carry the scene as it is on screen into the drag.
    final now = frame(clock, autoPlay, _carry);
    _burstClock.clear();
    _burstStrength.clear();
    for (var i = 0; i < now.bursts; i++) {
      _burstClock.add(clock - now.burstAge[i]);
      _burstStrength.add(now.burstStrength[i]);
    }
    _startOpen = _M.clamp(now.open, 0, 1.2);
    dragOpen = _startOpen;
    _armed = _startOpen < .55;
    touching = true;
    _lastClock = clock;
  }

  /// [dy] is the finger's vertical travel in pt (negative = up).
  void drag(double clock, double dy) {
    if (!touching) return;
    final raw = _startOpen - dy / dragSpan;
    if (raw > 1) {
      final over = raw - 1;
      dragOpen = 1 + over / (1 + over / .35);
    } else if (raw < 0) {
      dragOpen = raw / (1 - raw / .04);
    } else {
      dragOpen = raw;
    }
    if (_armed && dragOpen > .55) {
      _armed = false;
      _addBurst(clock, 1);
    } else if (dragOpen < .3) {
      _armed = true;
    }
    _lastClock = clock;
  }

  void end(double clock, bool tapped) {
    if (!touching) return;
    touching = false;
    _releaseClock = clock;
    _releaseOpen = dragOpen;
    _releaseRise = math.max(0, dragOpen);
    _lastClock = clock;
    if (tapped) {
      _tapClock = clock;
      _addBurst(clock + .08, .7);
      _landClock = clock + .42;
      _hapticDue.add(clock + .42);
      _lastClock = clock + .42;
    } else if (_releaseOpen > .3) {
      // When the closing spring reaches the fruit: a hop, a few drops and a light tap.
      var tau = 0.0;
      while (tau < 1.5 && _releaseOpen * _M.springDecay(tau, .78, .5) > .03) {
        tau += 1 / 120;
      }
      _landClock = clock + tau;
      _addBurst(_landClock, .45);
    }
  }

  void _addBurst(double clock, double strength) {
    for (var i = _burstClock.length - 1; i >= 0; i--) {
      if (clock - _burstClock[i] > 2) {
        _burstClock.removeAt(i);
        _burstStrength.removeAt(i);
      }
    }
    _burstClock.add(clock);
    _burstStrength.add(strength);
    _hapticDue.add(clock);
  }

  /// True once per due haptic.
  bool takeHaptic(double clock) {
    if (!_hapticDue.any((d) => d <= clock)) return false;
    _hapticDue.removeWhere((d) => d <= clock);
    return true;
  }
}
