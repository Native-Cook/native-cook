import 'dart:math' as math;

/// Atelier timeline (FrostHeartRewardsMotion): every pose is sampled from seconds, so a frame and a
/// loop agree.
abstract final class FrostHeartRewardsMotion {
  static const loop = 10.0;

  /// Only 25 and 50 are claimed by the demonstration; the other three remain touchable.
  static const claims = [1000.0, 1000.0, 1000.0, .6, .95];
  static const values = [10, 15, 20, 25, 50];

  static double clamp(double x, [double a = 0, double b = 1]) =>
      math.max(a, math.min(b, x));
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double mix(double a, double b, double t) => a + (b - a) * t;
  static double smooth(double a, double b, double x) {
    final u = clamp((x - a) / (b - a));
    return u * u * (3 - 2 * u);
  }

  /// Inverts Bezier x with bounded bisection, as the reference does.
  static double _bezier(double x0, double x1, double y1, double x2, double y2) {
    final x = clamp(x0);
    if (x == 0 || x == 1) return x;
    var lo = 0.0, hi = 1.0, u = x;
    for (var i = 0; i < 12; i++) {
      final v = 1 - u;
      final bx = 3 * v * v * u * x1 + 3 * v * u * u * x2 + u * u * u;
      if (bx < x) {
        lo = u;
      } else {
        hi = u;
      }
      u = (lo + hi) * .5;
    }
    return 3 * (1 - u) * (1 - u) * u * y1 +
        3 * (1 - u) * u * u * y2 +
        u * u * u;
  }

  static double ease(double x) => _bezier(x, .77, 0, .175, 1);
  static double out(double x) => _bezier(x, .23, 1, .32, 1);
  static double outCubic(double x) {
    final u = 1 - clamp(x);
    return 1 - u * u * u;
  }

  static double inOutCubic(double x) {
    final u = clamp(x);
    if (u < .5) return 4 * u * u * u;
    final v = -2 * u + 2;
    return 1 - v * v * v / 2;
  }

  static double hash(double i) {
    final n = math.sin(i * 127.1 + 311.7) * 43758.5453;
    return n - n.floorToDouble();
  }

  /// 0.82 damping ratio: one small magnetic overshoot, then a clean lock.
  static double magnetic(double age) {
    if (age <= 0) return 1;
    return math.exp(-11.5 * age) *
        (math.cos(8 * age) + 11.5 / 8 * math.sin(8 * age));
  }

  /// Per display piece spread: staggered 40 ms close after 5.4 s.
  static double spread(double t, double display, int group) {
    if (t < 5.4) return display;
    final age = math.max(0.0, t - 5.4 - group * .04);
    return math.exp(-14 * age) *
        (math.cos(10 * age) + 1.4 * math.sin(10 * age));
  }

  static void sceneAt(double seconds, FrostHeartScene s) {
    final loopT = ((seconds % loop) + loop) % loop;
    final t = math.min(loopT, 8.9);
    var balance = 1650.0;
    for (var i = 3; i < 5; i++) {
      balance += values[i] * out(seg(t - claims[i] - .65, 0, .1));
    }
    final cut = ease(seg(t, 2.4, 3.6));
    final display = t < 5.4 ? out(seg(t, 3.9, 5.05)) : magnetic(t - 5.4);
    var core = 0.0;
    for (var i = 0; i < 12; i++) {
      core += out(seg(t, 2.48 + i * .105, 2.60 + i * .105));
    }
    s
      ..t = t
      ..charge = clamp((balance - 1650) / 75)
      ..gem = cut
      ..hue = ease(seg(t, 6.4, 7.4))
      ..flip = ease(seg(t, 6.65, 7.25))
      ..reset = ease(seg(loopT, 8.9, 10))
      ..balance = balance
      ..balanceFrom = balance
      ..balanceTo = balance
      ..numberFade = 1
      ..remaining = math.max(0, 65 - (balance - 1650))
      ..level = t >= 6.95 ? 4 : 3
      ..spotlight = ease(seg(t, 1.7, 2.4))
      ..cut = cut
      ..display = t >= 3.9 && t < 6.4 ? display : 0
      ..polish = 0
      ..polishX = 0
      ..breath = ease(seg(t, 1.75, 1.98)) * (1 - ease(seg(t, 2.06, 2.3)))
      ..breathX = 133
      ..breathY = 258
      ..core = core / 12;
  }

  /// True when the 24 sectors form one closed union (the shader's `assembled()`).
  static bool assembled(double t, double display) =>
      display < .004 && (t <= 3.9 || t >= 6.35);
}

class FrostHeartScene {
  double t = 0, charge = 0, gem = 0, hue = 0, flip = 0, reset = 0;
  double balance = 1650, balanceFrom = 1650, balanceTo = 1650, numberFade = 1;
  double remaining = 65, spotlight = 0, cut = 0, display = 0, polish = 0;
  double polishX = 0, breath = 0, breathX = 133, breathY = 258, core = 0;
  int level = 3;
}

typedef _M = FrostHeartRewardsMotion;

class _Tween {
  _Tween(this.value);
  double value;
  double _from = 0, _to = 0, _start = 0, _duration = 0;
  double Function(double) _curve = _linear;
  void Function()? _done;
  static double _linear(double u) => u;
  bool get running => _duration > 0;

  void animate(
    double target,
    double seconds,
    double now,
    double Function(double) easing, [
    void Function()? then,
  ]) {
    _from = value;
    _to = target;
    _start = now;
    _duration = seconds;
    _curve = easing;
    _done = then;
    if (seconds <= 0) {
      value = target;
      _duration = 0;
      then?.call();
    }
  }

  void set(double v) {
    value = v;
    _duration = 0;
  }

  void step(double now) {
    if (_duration <= 0) return;
    final u = _M.clamp((now - _start) / _duration);
    value = _from + (_to - _from) * _curve(u);
    if (u >= 1) {
      _duration = 0;
      final d = _done;
      _done = null;
      d?.call();
    }
  }
}

class _Spring {
  _Spring(this.damping, this.stiffness);
  final double damping, stiffness;
  double value = 0, velocity = 0;
  bool active = false;

  void step(double dt) {
    if (!active) return;
    var left = dt;
    while (left > 0) {
      final h = math.min(left, 1 / 240);
      velocity += (-stiffness * value - damping * velocity) * h;
      value += velocity * h;
      left -= h;
    }
    if (value.abs() < .0005 && velocity.abs() < .005) {
      value = 0;
      velocity = 0;
      active = false;
    }
  }
}

/// The frame callback and gesture handlers on one thread (FrostHeartRewardsDriver).
/// Modes: 0 demo, 1 manual polish/claim, 2 the Atelier sequence, 3 the blurred return.
class FrostHeartRewardsDriver {
  FrostHeartRewardsDriver(this.autoPlay, this.reduced) {
    computeScene();
  }

  final bool autoPlay;
  bool reduced;

  /// Cue names: claim0..3, frost, tinkle, cutComplete, level, snap, impact.
  void Function(String) cue = (_) {};

  static const never = -1000.0;
  static double _quad(double u) =>
      u < .5 ? 2 * u * u : 1 - (-2 * u + 2) * (-2 * u + 2) / 2;
  static double _cubicOut(double u) => _M.outCubic(u);

  double time = 0, local = 0, _clock = 0;
  bool interactive = false;
  int mode = 0;
  double _touchedAt = -10000;
  final _claims = List<double>.filled(5, never);
  bool _finger = false, _moved = false;
  double _holdAt = 0, _polishX = 0;
  final _breath = _Tween(0);
  double _breathX = 133, _breathY = 258;
  int _target = 0;
  final _charge = _Tween(0);
  final _dragX = _Spring(16, 130), _dragY = _Spring(16, 130);
  final _jelly = _Spring(20, 230);
  double ring = 0, _ringVelocity = 0, _reset = 0;
  final _lowMotion = _Tween(0);
  bool touchSession = false;

  double get jelly => _jelly.value;
  double get tiltX => reduced ? 0 : _M.clamp(_dragX.value, -8, 8);
  double get tiltY => reduced ? 0 : _M.clamp(_dragY.value, -8, 8);

  final scene = FrostHeartScene();
  final rest = FrostHeartScene();

  void computeScene() {
    final s = scene;
    _M.sceneAt(time, s);
    if (!interactive) return;
    var balance = 1650.0;
    for (var i = 0; i < 5; i++) {
      if (_claims[i] < 0) continue;
      final age = local - _claims[i] - (reduced ? 0 : .65);
      balance += _M.values[i] * _M.ease(_M.seg(age, 0, reduced ? .16 : .18));
    }
    s
      ..balance = balance
      ..balanceFrom = balance
      ..balanceTo = balance
      ..remaining = math.max(0, 65 - (balance - 1650))
      ..polish = reduced ? 0 : _charge.value
      ..polishX = _polishX
      ..breath = time < 2.4 ? _breath.value : 0
      ..breathX = _breathX
      ..breathY = _breathY;
    if (mode == 3) s.reset = _reset;
    if (reduced) {
      var from = 1650.0, to = 1650.0, blend = 1.0;
      for (var i = 0; i < 5; i++) {
        if (_claims[i] < 0) continue;
        final age = local - _claims[i];
        if (age >= .16) {
          from += _M.values[i];
          to += _M.values[i];
        } else if (age >= 0) {
          to += _M.values[i];
          blend = math.min(blend, _M.ease(_M.clamp(age / .16)));
        }
      }
      final lm = _lowMotion.value;
      s
        ..balanceFrom = from
        ..balanceTo = to
        ..numberFade = blend
        ..balance = to
        ..remaining = math.max(0, 65 - (to - 1650))
        ..gem = lm
        ..hue = lm
        ..flip = lm
        ..level = lm > .5 ? 4 : 3
        ..charge = 0
        ..core = 0
        ..display = 0
        ..spotlight = lm
        ..cut = lm;
    }
  }

  /// Ages of the seven daily chips for their fill, press and check (the first two are claimed).
  double chipAge(int i, FrostHeartScene s, bool live) {
    if (i < 2) return 1000;
    if (live && interactive) {
      return _claims[i - 2] < 0 ? -1000 : local - _claims[i - 2];
    }
    return s.t - _M.claims[i - 2];
  }

  /// Ages of the five claimable pearls; reduced motion shows none.
  double pearlAge(int i, FrostHeartScene s) {
    if (interactive) {
      return _claims[i] >= 0 ? (reduced ? 0 : local) - _claims[i] : -1000;
    }
    if (i == 3) return s.t - .6;
    if (i == 4) return s.t - .95;
    return -1000;
  }

  bool claimed(int i) => i < 2 || (interactive && _claims[i - 2] >= 0);

  void _takeOver() {
    if (!interactive) {
      for (var i = 0; i < 5; i++) {
        _claims[i] = time < 9.9 && time >= _M.claims[i]
            ? local - (time - _M.claims[i])
            : never;
      }
      mode = time >= 1.7 && time < 8.9 ? 2 : 1;
      if (mode == 1) time = 0;
      touchSession = true;
    }
    if (mode == 3) {
      mode = 1;
      time = 0;
      _charge.set(0);
    }
    interactive = true;
    _touchedAt = local;
    _reset = 0;
  }

  void claim(int i) {
    _takeOver();
    if (_claims[i] >= 0) return;
    _claims[i] = local;
    cue('claim${math.min(i, 3)}');
    computeScene();
  }

  /// Accessibility: reveal the next level from the heart, as the custom action does.
  void reveal() {
    _takeOver();
    if (reduced) {
      _lowMotion.animate(1, .22, _clock, _quad);
    } else {
      time = 1.7;
      mode = 2;
    }
    cue('frost');
  }

  void bounceBear() {
    _takeOver();
    _jelly
      ..value = 1
      ..velocity = 0
      ..active = true;
    cue('impact');
  }

  void down(double x, double y) {
    _takeOver();
    _finger = true;
    _moved = false;
    _holdAt = _clock;
    _ringVelocity = 0;
    _polishX = _M.clamp((x - 175) / 105, -1.2, 1.2);
    _target = x > 75 && x < 283 && y > 225 && y < 367 ? 1 : 2;
    if (_target == 1 && time < 2.4) {
      _breathX = x;
      _breathY = y;
      _breath.animate(1, reduced ? .22 : .30, _clock, _cubicOut);
    }
    computeScene();
  }

  /// [tx]/[ty] are the finger's translation in points.
  void move(double x, double y, double tx, double ty) {
    _touchedAt = local;
    if (_target == 1 && time < 2.4) {
      _breathX = x;
      _breathY = y;
    }
    _polishX = _M.clamp((x - 175) / 105, -1.2, 1.2);
    if (math.sqrt(tx * tx + ty * ty) > 8) _moved = true;
    if (!_moved || reduced) return;
    _dragX
      ..value = 8 * _tanh(tx / 95)
      ..velocity = 0
      ..active = false;
    _dragY
      ..value = 8 * _tanh(ty / 95)
      ..velocity = 0
      ..active = false;
    ring = .61 * _tanh(tx / 105);
    if (mode == 1 && !_charge.running && _charge.value > 0) {
      _charge.animate(0, .4, _clock, _quad);
    }
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  /// [velocityX] in points per second.
  void up(double velocityX, bool cancelled) {
    if (_moved && !reduced && !cancelled) _ringVelocity = velocityX * .003;
    if (!cancelled && !_moved && _clock - _holdAt < .25) {
      if (_target == 2) {
        _jelly
          ..value = 1
          ..velocity = 0
          ..active = true;
        cue('impact');
      } else if (reduced) {
        _lowMotion.animate(_lowMotion.value > .5 ? 0 : 1, .22, _clock, _quad);
        cue('level');
      }
    }
    _finger = false;
    _breath.animate(0, 1.2, _clock, _cubicOut);
    _touchedAt = local;
    _dragX.active = true;
    _dragY.active = true;
    _charge.animate(0, reduced ? .16 : .24, _clock, _quad);
  }

  /// Whether the frame loop has anything to do.
  bool get running => (!reduced && autoPlay) || touchSession;

  void step(double dt) {
    _clock += dt;
    _breath.step(_clock);
    _charge.step(_clock);
    _lowMotion.step(_clock);
    _dragX.step(dt);
    _dragY.step(dt);
    _jelly.step(dt);
    if (_ringVelocity != 0) {
      ring += _ringVelocity * dt;
      _ringVelocity *= math.exp(-(1 - .985) * dt * 1000);
      if (ring <= -.61 || ring >= .61) {
        ring = _M.clamp(ring, -.61, .61);
        _ringVelocity = 0;
      }
      if (_ringVelocity.abs() < 1e-4) _ringVelocity = 0;
    }
    local += dt;
    final before = time;
    if (!interactive) {
      time = autoPlay && !reduced ? (before + dt) % _M.loop : 0;
      computeScene();
      return;
    }
    if (_finger && !_moved && _target == 1 && !reduced) {
      final age = _clock - _holdAt - .18;
      if (age > 0) _charge.set(_M.ease(_M.clamp(age / .8)));
    }
    if (mode == 1 && time == 0 && !_finger) {
      computeScene();
      if (scene.remaining <= 0) {
        if (reduced) {
          time = 8.9;
          _lowMotion.animate(1, .22, _clock, _quad);
          cue('level');
        } else {
          time = 1.7;
          mode = 2;
          cue('frost');
        }
      }
    }
    if (mode == 2) {
      final playing = time;
      if (!_finger) time = math.min(8.9, playing + dt);
      final after = time;
      if (!reduced && playing < 3.8 && after >= 3.8) cue('cutComplete');
      if (playing < 2.4 && after >= 2.4) cue('frost');
      for (var k = 0; k < 12; k += 3) {
        final at = 5.8 + k * .04;
        if (playing < at && after >= at) cue('snap');
      }
      if (playing < 6.95 && after >= 6.95) cue('level');
      if (after >= 8.9) mode = 1;
    }
    for (var i = 0; i < 5; i++) {
      if (_claims[i] < 0) continue;
      final age = local - _claims[i];
      if (age >= .65 && age - dt < .65 && !reduced) cue('tinkle');
    }
    if (!_finger && mode != 3 && local - _touchedAt > 2) {
      mode = 3;
      _reset = 0;
    }
    if (mode == 3) {
      _reset = math.min(1, _reset + dt / (reduced ? .25 : 1.1));
      if (_reset >= 1) {
        interactive = false;
        mode = 0;
        time = 0;
        _charge.set(0);
        _lowMotion.set(0);
        for (var i = 0; i < 5; i++) {
          _claims[i] = never;
        }
        ring = 0;
        _ringVelocity = 0;
        touchSession = false;
      }
    }
    computeScene();
  }

  /// A preview frame: the loop at [t], untouched.
  void preview(double t) {
    time = ((t % _M.loop) + _M.loop) % _M.loop;
    computeScene();
  }

  /// The resting scene the return cross-fades to.
  FrostHeartScene get restScene {
    _M.sceneAt(0, rest);
    return rest;
  }
}
