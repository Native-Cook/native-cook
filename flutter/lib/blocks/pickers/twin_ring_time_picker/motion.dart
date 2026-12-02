import 'dart:math' as math;

/// Twin Ring Time Picker: the 9 s script and the touch driver (a port of TwinRingTimePickerMotion.swift
/// and the driver in TwinRingTimePicker.swift). Positions are in the reference's 402 × 874 points.
abstract final class TwinRingTimePickerMotion {
  static const double loop = 9;

  static const detent = TwinRingSpring(40.4, 503.5);
  static const pop = TwinRingSpring(19, 195);
  static const weighty = TwinRingSpring(15.1, 93.4);
  static const snap = TwinRingSpring(30.5, 322.3);
  static const glide = TwinRingSpring(22.1, 157.9);

  static double seg(double t, double a, double b) =>
      math.min(math.max((t - a) / (b - a), 0.0), 1.0);
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double easeIn(double k) => k * k * k;
  static double easeOut(double k) => 1 - math.pow(1 - k, 3).toDouble();
  static double easeInOut(double k) =>
      k < .5 ? 4 * k * k * k : 1 - math.pow(-2 * k + 2, 3) / 2;

  static double springAt(
    double t,
    double from,
    double to,
    double v0,
    TwinRingSpring s, {
    double mass = 1,
  }) {
    if (t <= 0) return from;
    final x0 = from - to,
        w0 = math.sqrt(s.stiffness / mass),
        z = s.damping / (2 * math.sqrt(s.stiffness * mass));
    if (z < 1) {
      final wd = w0 * math.sqrt(1 - z * z), e = math.exp(-z * w0 * t);
      return to +
          e *
              (x0 * math.cos(wd * t) +
                  (v0 + z * w0 * x0) / wd * math.sin(wd * t));
    }
    final e = math.exp(-w0 * t);
    return to + e * (x0 + (v0 + w0 * x0) * t);
  }

  static double hour(double t) {
    if (t < 1.85) return 8;
    if (t < 3) return springAt(t - 1.85, 8, 9, 0, weighty);
    if (t < 3.7) return mix(9, 11, easeInOut(seg(t, 3, 3.7)));
    if (t < 3.85) return 11;
    if (t < 4.55) return mix(11, 13, easeInOut(seg(t, 3.85, 4.55)));
    if (t < 7.15) return 13;
    if (t < 8.45) return mix(13, 8, easeInOut(seg(t, 7.15, 8.45)));
    return 8;
  }

  static double minute(double t) {
    if (t < .6) return 6;
    if (t < .7) return mix(6, 5.85, easeIn(seg(t, .6, .7)));
    if (t < 2.1) {
      final k = math.min(t - .7, 1.4);
      final raw =
          5.85 + 6.15 * (1 - math.exp(-3 * k)) / (1 - math.exp(-3 * 1.4));
      return raw -
          .22 / (2 * math.pi) * math.sin(2 * math.pi * raw) * math.exp(-3 * k);
    }
    if (t < 7) return 12;
    if (t < 8.3) return mix(12, 6, easeInOut(seg(t, 7, 8.3)));
    return 6;
  }

  /// The scripted frame at [input] (wrapped into the loop), written into [f].
  static TwinRingFrame frame(double input, [TwinRingFrame? into]) {
    final f = into ?? TwinRingFrame();
    final t = (input % loop + loop) % loop;
    final h = hour(t), m = minute(t);
    const dt = 1.0 / 120;
    f
      ..h = h
      ..m = m
      ..hSpeed = (hour(math.min(t + dt, loop - .001)) - h).abs() / dt
      ..mSpeed = (minute(math.min(t + dt, loop - .001)) - m).abs() / dt
      ..open = 0;
    if (t >= 5.4 && t < 7) {
      f.open = math.min(springAt(t - 5.4, 0, 1, 0, glide), 1.04);
    } else if (t >= 7 && t < 8.3) {
      f.open = 1 - easeInOut(seg(t, 7, 8.3));
    }
    f.fill = t < 5.6
        ? 0
        : t < 6.3
        ? easeOut(seg(t, 5.6, 6.3))
        : t < 7
        ? 1
        : t < 8.3
        ? 1 - easeInOut(seg(t, 7, 8.3))
        : 0;
    f.cta = t >= 5.3 && t < 5.4
        ? 1 - .03 * easeIn(seg(t, 5.3, 5.4))
        : t >= 5.4 && t < 5.8
        ? springAt(t - 5.4, .97, 1, 0, pop)
        : 1;
    f.kick = t >= 1.85 && t < 2.3 ? math.sin(math.pi * seg(t, 1.85, 2.25)) : 0;
    f.flash = t >= 1.85 && t < 1.97 ? 1 - seg(t, 1.85, 1.97) : 0;
    f.ampm = scriptMeridiem(t);
    return f;
  }

  /// JavaScript's Math.round, including negative values.
  static double rounded(double x) => (x + .5).floorToDouble();
  static String hourLabel(int v) {
    final n = ((v - 1) % 12 + 12) % 12 + 1;
    return n < 10 ? '0$n' : '$n';
  }

  static String minuteLabel(int v) {
    final n = ((v * 5) % 60 + 60) % 60;
    return n < 10 ? '0$n' : '$n';
  }

  static double meridiem(double h) {
    final hour = (rounded(h).toInt() % 24 + 24) % 24;
    return hour >= 12 ? 1 : 0;
  }

  /// When the script's rounded hour turns PM (rising) and back to AM (falling).
  static final (double, double) _flips = () {
    double find(double a, double b, double want) {
      var lo = a, hi = b;
      for (var i = 0; i < 60; i++) {
        final mid = (lo + hi) / 2;
        if (meridiem(hour(mid)) == want) {
          hi = mid;
        } else {
          lo = mid;
        }
      }
      return hi;
    }

    return (find(3.85, 4.55, 1), find(7.15, 8.45, 0));
  }();

  /// The AM/PM label's blend as the driver's snap spring (mass 4) carries it, a pure function of t.
  static double scriptMeridiem(double t) {
    final (up, down) = _flips;
    if (t >= down) return springAt(t - down, 1, 0, 0, snap, mass: 4);
    if (t >= up) return springAt(t - up, 0, 1, 0, snap, mass: 4);
    return springAt(t + loop - down, 1, 0, 0, snap, mass: 4);
  }
}

class TwinRingSpring {
  const TwinRingSpring(this.damping, this.stiffness);
  final double damping, stiffness;
}

class TwinRingFrame {
  double h = 8, m = 6, open = 0, fill = 0, cta = 1;
  double kick = 0, flash = 0, hSpeed = 0, mSpeed = 0, ampm = 0;
}

typedef _M = TwinRingTimePickerMotion;

/// One animated value: Reanimated's `withSpring` (mass 4) or `withTiming` (ease-in-out quad).
class TwinRingChannel {
  TwinRingChannel(this.value);

  double value, velocity = 0;
  double _start = 0, _from = 0, _target = 0, _v0 = 0, _duration = 0;
  TwinRingSpring? _spring;
  bool animating = false;

  void set(double v) {
    value = v;
    velocity = 0;
    animating = false;
  }

  void animate(
    double to,
    double at,
    TwinRingSpring spring, {
    double velocity = 0,
    required bool reduced,
  }) {
    if (reduced) {
      set(to);
      return;
    }
    if (animating && _spring != null && _target == to) return;
    _from = value;
    _target = to;
    _start = at;
    _v0 = (animating ? this.velocity : 0) + velocity;
    if ((to > value && _v0 < 0) || (to < value && _v0 > 0)) _v0 = 0;
    _spring = spring;
    animating = true;
  }

  void timing(double to, double at, double duration, {required bool reduced}) {
    if (reduced) {
      set(to);
      return;
    }
    _from = value;
    _target = to;
    _start = at;
    _duration = duration;
    _spring = null;
    animating = true;
  }

  void advance(double now) {
    if (!animating) return;
    final t = now - _start;
    final spring = _spring;
    if (spring != null) {
      value = _M.springAt(t, _from, _target, _v0, spring, mass: 4);
      const epsilon = .00001;
      velocity =
          (_M.springAt(t + epsilon, _from, _target, _v0, spring, mass: 4) -
              value) /
          epsilon;
      final d0 = _from - _target, d = value - _target;
      final initial = .5 * spring.stiffness * d0 * d0 + 2 * _v0 * _v0;
      final energy = .5 * spring.stiffness * d * d + 2 * velocity * velocity;
      if (initial == 0 || energy / math.max(initial, 1e-9) < 6e-9) set(_target);
    } else {
      final k = math.min(math.max(t / _duration, 0.0), 1.0);
      final eased = k < .5 ? 2 * k * k : 1 - math.pow(-2 * k + 2, 2) / 2;
      value = _M.mix(_from, _target, eased);
      if (k >= 1) set(_target);
    }
  }
}

/// The haptics the driver asks for.
enum TwinRingHaptic { light, selection, rigid, success }

/// The touch driver: the script while it plays, channels once a finger takes over, the drift home
/// 2 s after the last touch.
class TwinRingTimePickerDriver {
  TwinRingTimePickerDriver({this.onHaptic});

  void Function(TwinRingHaptic kind)? onHaptic;
  final frame = TwinRingFrame();
  int held = 0;
  double now = 0, _t = 0;
  bool auto = true, _autoPlay = true, _reduced = false, _configured = false;
  final _h = TwinRingChannel(8), _m = TwinRingChannel(6);
  final _open = TwinRingChannel(0), _fill = TwinRingChannel(0);
  final _pm = TwinRingChannel(0);
  bool touching = false;
  double _lastTouch = 0, _start = 0, _lastTick = 0, _lastCarry = 0;
  double _lastDetent = 8006;
  double _hPrev = 8, _mPrev = 6, _hSpeed = 0, _mSpeed = 0, _pmTarget = 0;
  bool _homing = false;
  double? _successAt;

  void configure(bool autoPlay, bool reduced) {
    if (!_configured || _autoPlay != autoPlay || _reduced != reduced) {
      auto = autoPlay && !reduced;
      if (auto) {
        _t = 0;
        _M.frame(0, frame);
      } else {
        _h.set(8);
        _m.set(6);
        _open.set(0);
        _fill.set(0);
        _pm.set(0);
        _pmTarget = 0;
        _publish();
      }
    }
    _configured = true;
    _autoPlay = autoPlay;
    _reduced = reduced;
  }

  /// Whether the next frame is needed (Swift pauses its display link otherwise).
  bool get moving =>
      auto ||
      touching ||
      _h.animating ||
      _m.animating ||
      _open.animating ||
      _fill.animating ||
      _pm.animating ||
      _successAt != null ||
      (_autoPlay && !_reduced && _open.value < .01);

  void tick(double rawDt) {
    final dt = math.min(math.max(rawDt, 0.0), .05);
    now += dt;
    if (dt > 0) {
      _hSpeed = _M.mix(_hSpeed, (_h.value - _hPrev).abs() / dt, .5);
      _mSpeed = _M.mix(_mSpeed, (_m.value - _mPrev).abs() / dt, .5);
    }
    _hPrev = _h.value;
    _mPrev = _m.value;
    _h.advance(now);
    _m.advance(now);
    _open.advance(now);
    _fill.advance(now);
    _pm.advance(now);
    if (auto) {
      _t = (_t + dt) % _M.loop;
      _M.frame(_t, frame);
      return;
    }
    _reactions();
    if (!_reduced &&
        _autoPlay &&
        !touching &&
        _open.value < .01 &&
        now - _lastTouch > 2) {
      final homed =
          (_h.value - 8).abs() < .01 &&
          (_m.value - 6).abs() < .01 &&
          _hSpeed < .15 &&
          _mSpeed < .15;
      if (homed && _fill.value < .01) {
        _h.set(8);
        _m.set(6);
        _fill.set(0);
        _hSpeed = _mSpeed = 0;
        _hPrev = 8;
        _mPrev = 6;
        _t = 0;
        _homing = false;
        auto = true;
        _M.frame(0, frame);
        return;
      } else if (!homed && !_homing) {
        _homing = true;
        _h.animate(8, now, _M.glide, reduced: _reduced);
        _m.animate(6, now, _M.glide, reduced: _reduced);
      }
    }
    final next = _M.meridiem(_h.value);
    if (next != _pmTarget) {
      _pmTarget = next;
      _pm.animate(next, now, _M.snap, reduced: _reduced);
    }
    final at = _successAt;
    if (at != null && now >= at) {
      onHaptic?.call(TwinRingHaptic.success);
      _successAt = null;
    }
    _publish();
  }

  void _publish() {
    frame
      ..h = _h.value
      ..m = _m.value
      ..open = _open.value
      ..fill = _fill.value
      ..cta = 1
      ..kick = 0
      ..flash = 0
      ..hSpeed = _hSpeed
      ..mSpeed = _mSpeed
      ..ampm = _pm.value;
  }

  void _takeOver() {
    if (_homing) {
      _h.set(_h.value);
      _m.set(_m.value);
      _homing = false;
    }
    if (auto) {
      final f = _M.frame(_t);
      _h.set(_M.rounded(f.h * 1000) / 1000);
      _m.set(f.m);
      _open.set(f.open);
      _fill.set(f.fill);
      _pm.set(f.ampm);
      _pmTarget = _M.meridiem(f.h);
      if (_pm.value != _pmTarget)
        _pm.animate(_pmTarget, now, _M.snap, reduced: _reduced);
      auto = false;
    }
    _hPrev = _h.value;
    _mPrev = _m.value;
    touching = true;
    _lastTouch = now;
    _lastCarry = ((_m.value + .5) / 12).floorToDouble();
    _lastDetent = _M.rounded(_m.value) * 1000 + _M.rounded(_h.value);
  }

  void begin(bool left) {
    _takeOver();
    if (_open.value > .05) {
      _close();
      _publish();
      return;
    }
    held = left ? 1 : 2;
    _start = left ? _h.value : _m.value;
    if (left) {
      _h.set(_h.value);
    } else {
      _m.set(_m.value);
    }
    onHaptic?.call(TwinRingHaptic.light);
    _publish();
  }

  void drag(double translation) {
    if (held == 0) return;
    final per = (held == 1 ? 155.0 : 150.0) * math.pi * 18 / 180;
    if (held == 1) {
      _h.set(_start + translation / per);
    } else {
      _m.set(_start + translation / per);
    }
    _reactions();
    _publish();
  }

  void end(double velocity) {
    if (held != 0) {
      final per = (held == 1 ? 155.0 : 150.0) * math.pi * 18 / 180;
      final v = math.max(-14.0, math.min(14.0, velocity / per));
      final c = held == 1 ? _h : _m;
      c.animate(
        _M.rounded(c.value + v * .3),
        now,
        _M.detent,
        velocity: v,
        reduced: _reduced,
      );
    }
    _release();
  }

  void _release() {
    touching = false;
    held = 0;
    _lastTouch = now;
  }

  void _reactions() {
    if (_homing) {
      _lastCarry = ((_m.value + .5) / 12).floorToDouble();
      return;
    }
    final detent = _M.rounded(_m.value) * 1000 + _M.rounded(_h.value);
    if (detent != _lastDetent && now - _lastTick >= .1) {
      onHaptic?.call(TwinRingHaptic.selection);
      _lastTick = now;
    }
    _lastDetent = detent;
    final carry = ((_m.value + .5) / 12).floorToDouble();
    if (carry != _lastCarry) {
      _h.animate(
        _M.rounded(_h.value) + carry - _lastCarry,
        now,
        _M.weighty,
        reduced: _reduced,
      );
      onHaptic?.call(TwinRingHaptic.rigid);
    }
    _lastCarry = carry;
  }

  void _close() {
    _open.animate(0, now, _M.glide, reduced: _reduced);
    _fill.timing(0, now, .5, reduced: _reduced);
  }

  /// The Continue button: opens the success state (or closes it again).
  void confirm() {
    _takeOver();
    if (_open.value > .5) {
      _close();
    } else {
      _open.animate(1, now, _M.glide, reduced: _reduced);
      _fill.timing(1, now, .7, reduced: _reduced);
    }
    if (_open.value < .5) _successAt = now + .65;
    _release();
    _publish();
  }
}
