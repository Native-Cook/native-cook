import 'dart:math' as math;

import 'package:flutter/animation.dart';

import 'motion.dart';

// The carousel's live state, stepped once a frame by one clock (HabitatMotionState.kt and
// HabitatAnim.kt of the Kotlin twin, the Swift build's HabitatSpecimenCarouselModel).

const _pressIn = Cubic(.23, 1, .32, 1);

enum _Mode { still, timing, durationSpring, physicalSpring }

/// A value that can be set, or moved by `withTiming` / `withSpring` like Reanimated's shared
/// values, and is stepped once a frame. A spring started over a running spring keeps its velocity.
class HscAnim {
  HscAnim([this.value = 0]) : _target = value;

  double value;
  double velocity = 0;
  _Mode _mode = _Mode.still;
  double _target,
      _from = 0,
      _elapsed = 0,
      _duration = 1,
      _zeta = 1,
      _omega0 = 0,
      _stiffness = 0,
      _energy = 0;
  double _x0 = 0, _v0 = 0;
  Curve _easing = Curves.linear;

  bool get running => _mode != _Mode.still;

  void cancel() {
    _mode = _Mode.still;
    velocity = 0;
  }

  void set(double next) {
    _mode = _Mode.still;
    velocity = 0;
    value = next;
    _target = next;
  }

  void timing(double to, double ms, [Curve easing = Curves.linear]) {
    _mode = _Mode.timing;
    _from = value;
    _target = to;
    _elapsed = 0;
    _duration = ms / 1000;
    _easing = easing;
    velocity = 0;
  }

  /// `withSpring(to, { duration, dampingRatio })`: the stiffness puts the energy at the threshold
  /// after 1.5 x the duration.
  void springFor(double to, double ms, double ratio, {bool always = false}) {
    if (always) return set(to);
    final carried =
        _mode == _Mode.durationSpring || _mode == _Mode.physicalSpring
        ? velocity
        : 0.0;
    _x0 = value - to;
    _v0 = carried;
    _target = to;
    _zeta = ratio;
    _duration = ms / 1000;
    _stiffness = hscStiffnessFor(_x0, _v0, _duration, _zeta);
    _omega0 = math.sqrt(_stiffness);
    _energy = .5 * _stiffness * _x0 * _x0 + .5 * _v0 * _v0;
    _elapsed = 0;
    velocity = _v0;
    if (_energy > 0) {
      _mode = _Mode.durationSpring;
    } else {
      set(to);
    }
  }

  /// `withSpring(to, { damping, mass, stiffness, velocity })`.
  void springPhysical(
    double to, {
    required double damping,
    required double mass,
    required double stiffness,
    double velocity = 0,
    bool always = false,
  }) {
    if (always) return set(to);
    final carried =
        _mode == _Mode.durationSpring || _mode == _Mode.physicalSpring
        ? this.velocity
        : 0.0;
    _x0 = value - to;
    _v0 = carried + velocity;
    _target = to;
    _omega0 = math.sqrt(stiffness / mass);
    _zeta = damping / (2 * math.sqrt(stiffness * mass));
    _stiffness = stiffness / mass;
    _elapsed = 0;
    this.velocity = _v0;
    _mode = _Mode.physicalSpring;
  }

  void step(double dt) {
    switch (_mode) {
      case _Mode.still:
        return;
      case _Mode.timing:
        _elapsed += dt;
        final p = hscClamp(_elapsed / _duration);
        value = _from + (_target - _from) * _easing.transform(p);
        if (p >= 1) {
          value = _target;
          _mode = _Mode.still;
        }
      case _Mode.durationSpring:
      case _Mode.physicalSpring:
        _elapsed += dt;
        final t = _elapsed;
        if (_zeta < 1) {
          final omega1 = _omega0 * math.sqrt(1 - _zeta * _zeta);
          final envelope = math.exp(-_zeta * _omega0 * t);
          final a = (_v0 + _zeta * _omega0 * _x0) / omega1;
          final fragment =
              envelope *
              (_x0 * math.cos(omega1 * t) + a * math.sin(omega1 * t));
          value = _target + fragment;
          velocity =
              -_zeta * _omega0 * fragment +
              envelope *
                  (a * omega1 * math.cos(omega1 * t) -
                      _x0 * omega1 * math.sin(omega1 * t));
        } else {
          final envelope = math.exp(-_omega0 * t);
          final b = _v0 + _omega0 * _x0;
          value = _target + envelope * (_x0 + b * t);
          velocity = -_omega0 * envelope * (_x0 + b * t) + envelope * b;
        }
        final dx = _target - value;
        final rest = _mode == _Mode.durationSpring
            ? (.5 * _stiffness * dx * dx + .5 * velocity * velocity) /
                      _energy <=
                  6e-9
            : dx.abs() < .01 && velocity.abs() < .01;
        if (rest) {
          value = _target;
          velocity = 0;
          _mode = _Mode.still;
        }
    }
  }
}

/// Reanimated's duration spring: the stiffness whose energy falls to 6e-9 after 1.5 x the duration.
double hscStiffnessFor(double x0, double v0, double durationS, double zeta) {
  if (x0 == 0 && v0 == 0) return 0;
  final settling = durationS * 1.5;
  double diff(double k) {
    final omega = math.sqrt(k) * zeta;
    final a = x0 + (v0 + x0 * omega) * settling;
    final e = math.exp(-omega * settling);
    final xt = a * e;
    final vt = a * e * -omega + (v0 + x0 * omega) * e;
    final e0 = .5 * k * x0 * x0 + .5 * v0 * v0;
    final et = .5 * k * xt * xt + .5 * vt * vt;
    return et / e0 - 6e-9;
  }

  var lo = 2.220446049250313e-16, hi = 8e3;
  final rising = diff(hi) >= diff(lo);
  var k = (lo + hi) / 2;
  for (var left = 100; diff(k).abs() > 6e-12 && left > 0; left--) {
    if ((diff(k) < 0) == rising) {
      lo = k;
    } else {
      hi = k;
    }
    k = (lo + hi) / 2;
  }
  return k.isFinite ? k : 170;
}

const double _never = double.maxFinite;
const double _lookMs = 520, _lookRatio = .9;

/// Everything the carousel's motion is made of (HabitatMotion of the Kotlin twin). Times are ms.
class HscDriver {
  HscDriver({required this.autoPlay, required this.gap, required this.width});

  bool autoPlay;
  double gap, width;
  bool reduced = false;
  void Function() onSignature = _none, onLand = _none, onPet = _none;

  final rawPosition = HscAnim(0);

  /// The demo timeline and the ambient loop for idle life, both 0..1.
  double timeline = 0, time = 0;
  final influence = HscAnim(0);
  double get position => hscWrap(rawPosition.value);
  bool _dragging = false;
  bool manual = false, touchedOnce = false;
  double _dragOrigin = 0, now = 0, _resumeAt = 0;
  bool _resumePending = false;
  int selectedIndex = 0;

  final power = HscAnim(0);
  int powerIndex = 0;
  final fx = HscAnim(-1);
  bool _fxHeld = false;
  int autoTab = 0;
  final press = HscAnim(0);
  final look = HscAnim(0);
  final pet = HscAnim(0);
  double petClock = 0, petUntil = -1;
  final landing = HscAnim(1);
  int landingIndex = 0, _landed = 0;

  /// The finger on the stage (x, y, vx, vy, down) and the last tap (x, y, ms).
  final touch = [-999.0, -999.0, 0.0, 0.0, 0.0];
  final tapAt = [0.0, 0.0, -1.0];
  double _touchClock = 0;
  final light = [-.5, -.6, 1.0];

  double get frontPhase {
    final p = position;
    return p - p.floorToDouble() > .0005 && !reduced
        ? math.pi * 2 * (time % 1)
        : 0;
  }

  late final List<HscAnim> _anims = [
    rawPosition,
    influence,
    power,
    fx,
    press,
    look,
    pet,
    landing,
  ];

  bool get dragging => _dragging;

  /// Whether anything still moves without the loop (springs, a pet, the hearts' tail).
  bool get settling =>
      _anims.any((a) => a.running) ||
      pet.value > 0 ||
      (petUntil >= 0 && petClock < petUntil + 1.4) ||
      manual;

  void applyReduced(bool next) {
    reduced = next;
    if (next) influence.set(0);
  }

  /// Back to the loop's first frame (a fresh start, or the block's return after a touch).
  void reset() {
    for (final a in _anims) {
      a.cancel();
    }
    rawPosition.set(0);
    influence.set(0);
    power.set(0);
    fx.set(-1);
    press.set(0);
    look.set(0);
    pet.set(0);
    landing.set(1);
    timeline = 0;
    time = 0;
    manual = false;
    _dragging = false;
    _fxHeld = false;
    selectedIndex = 0;
    powerIndex = 0;
    landingIndex = 0;
    _landed = 0;
    autoTab = 0;
    petClock = 0;
    petUntil = -1;
    _updateLight();
  }

  /// One frame: [timestampMs] since the start, [dtMs] since the previous frame.
  void frame(double timestampMs, double dtMs) {
    final dt = math.min(dtMs, 100.0) / 1000;
    for (final a in _anims) {
      a.step(dt);
    }
    _tick(timestampMs, dtMs);
    _updateLight();
    _react();
  }

  void _tick(double timestamp, double sincePrevious) {
    final elapsed = math.min(sincePrevious, 64.0) / (hscLoop * 1000);
    if (!reduced) time = (time + elapsed) % 1;
    now = timestamp;
    final seconds = math.min(sincePrevious, 250.0) / 1000;
    if (pet.value > 0 || petClock < petUntil + 1.4) petClock += seconds;
    if (!autoPlay) return;
    if (_resumePending) {
      _resumePending = false;
      if (manual) _resumeAt = timestamp + 2000;
      return;
    }
    if (manual) {
      if (_dragging || timestamp < _resumeAt) return;
      final index = hscNearest(rawPosition.value);
      rawPosition.set(index.toDouble());
      timeline = hscSnapTimes[index] + 2.4 / hscLoop;
      manual = false;
      _fxHeld = true;
      return;
    }
    final p = (timeline + elapsed) % 1;
    timeline = p;
    rawPosition.set(hscTimelinePosition(p));
    autoTab = hscTimelineTab(p);
    if (reduced) {
      power.set(0);
      fx.set(-1);
      return;
    }
    power.set(hscTimelineSignature(p));
    final effect = hscTimelineEffect(p);
    if (_fxHeld) {
      if (effect < 0) _fxHeld = false;
    } else {
      if (effect != fx.value) fx.set(effect);
      powerIndex = hscTimelinePerformer(p);
    }
  }

  void _react() {
    selectedIndex = hscNearest(rawPosition.value);
    final p = rawPosition.value;
    final near = hscNearest(p);
    final landedNow = hscDistance(near, p).abs() < .08 ? near : -1;
    if (landedNow >= 0 && landedNow != _landed) {
      _landed = landedNow;
      if (reduced) return;
      landingIndex = landedNow;
      landing
        ..set(0)
        ..timing(1, hscLandMs);
      if (manual) onLand();
    }
  }

  void _updateLight() {
    final drift = reduced ? 0.0 : math.sin(time * math.pi * 2 * 2);
    light[0] = -.5 + drift * .12;
    light[1] = -.6;
    light[2] = 1;
  }

  double _lookAt(double x) => hscClamp((x - width / 2) / (width * .4), -1, 1);

  // ---- Gestures: a pan, a tap and a hold race for each touch ----

  void touchDown(double x, double y) {
    touch
      ..[0] = x
      ..[1] = y
      ..[2] = 0
      ..[3] = 0
      ..[4] = 1;
    _touchClock = now;
    rawPosition.cancel();
    influence.cancel();
    _setManual();
    _dragging = true;
    _dragOrigin = rawPosition.value;
    _resumeAt = _never;
    if (!reduced) {
      press.timing(1, 140, _pressIn);
      look.springFor(_lookAt(x), _lookMs, _lookRatio);
    }
  }

  void touchMove(double x, double y) {
    final elapsed = math.max(8.0, now - _touchClock) / 1000;
    final vx = touch[2] + ((x - touch[0]) / elapsed - touch[2]) * .5;
    final vy = touch[3] + ((y - touch[1]) / elapsed - touch[3]) * .5;
    touch
      ..[0] = x
      ..[1] = y
      ..[2] = vx
      ..[3] = vy
      ..[4] = 1;
    _touchClock = now;
  }

  void touchUp() => touch[4] = 0;

  void panUpdate(double translationX, double velocityX, double x) {
    if (!_dragging) return;
    final home = hscRound(_dragOrigin);
    final drift = _dragOrigin - translationX / gap - home;
    final over = drift.abs() - hscPanReach;
    rawPosition.set(
      over <= 0
          ? home + drift
          : home +
                drift.sign * (hscPanReach + over / (1 + over * hscPanResist)),
    );
    influence.set(reduced ? 0 : hscInfluence(translationX, velocityX, gap));
    if (!reduced) look.springFor(_lookAt(x), _lookMs, _lookRatio);
  }

  void panEnd(double velocityX) {
    if (!_dragging) return;
    final velocity = -velocityX / gap;
    final home = hscRound(_dragOrigin);
    final projected = rawPosition.value + velocity * hscFlingProjection;
    final target = hscRound(
      math.max(home - hscPanReach, math.min(home + hscPanReach, projected)),
    );
    rawPosition.springPhysical(
      target,
      damping: 18,
      mass: 1,
      stiffness: 130,
      velocity: velocity,
      always: reduced,
    );
    influence.springFor(0, 650, 1, always: reduced);
    _dragging = false;
    _resumeAt = now + 2000;
  }

  void panFinalize() {
    look.springFor(0, _lookMs, _lookRatio);
    if (!_dragging) return;
    rawPosition.springFor(hscRound(rawPosition.value), 400, 1, always: reduced);
    influence.springFor(0, 650, 1, always: reduced);
    _dragging = false;
    _resumeAt = now + 2000;
  }

  void tapFinalize() {
    press.timing(0, 200, _pressIn);
    if (pet.value == 0) look.springFor(0, _lookMs, _lookRatio);
  }

  void tapEnd(double x, double y) {
    if (reduced) return;
    tapAt
      ..[0] = x
      ..[1] = y
      ..[2] = now;
    final current = rawPosition.value;
    final index = hscNearest(current);
    if (hscDistance(index, current).abs() > .04) return;
    final running = power.value;
    if (running > 0 && running < .72) return;
    rawPosition
      ..cancel()
      ..set(hscRound(current));
    _setManual();
    _dragging = false;
    _resumeAt = now + hscSignatureMs + 2000;
    powerIndex = index;
    power
      ..set(0)
      ..timing(1, hscSignatureMs);
    fx
      ..set(0)
      ..timing(hscFxS, hscFxS * 1000);
    onSignature();
  }

  void holdStart() {
    final current = rawPosition.value;
    if (hscDistance(hscNearest(current), current).abs() > .04) return;
    rawPosition
      ..cancel()
      ..set(hscRound(current));
    _setManual();
    _dragging = false;
    _resumeAt = _never;
    petClock = 0;
    petUntil = double.maxFinite;
    pet.timing(1, 220, _pressIn);
    onPet();
  }

  void holdFinalize() {
    if (petUntil <= 1e9) return;
    petUntil = petClock;
    pet.timing(0, 260, _pressIn);
    look.springFor(0, _lookMs, _lookRatio);
    _resumeAt = now + 2000;
  }

  /// Any other control the person touches keeps the demo paused for [ms].
  void hold(double ms) {
    if (!manual) {
      rawPosition
        ..cancel()
        ..set(hscRound(rawPosition.value));
    }
    _setManual();
    _resumeAt = now + ms;
  }

  /// Go to specimen [index] by the shortest way round.
  void select(int index) {
    rawPosition.cancel();
    final current = rawPosition.value;
    final target = current + hscDistance(index, current);
    influence.springFor(0, 650, 1, always: reduced);
    _setManual();
    _dragging = false;
    _resumeAt = now + 2000;
    rawPosition.springPhysical(
      target,
      damping: 18,
      mass: 1,
      stiffness: 130,
      always: reduced,
    );
  }

  void _setManual() {
    manual = true;
    touchedOnce = true;
  }

  /// A frozen loop moment: everything set from the timeline at loop time [t] seconds.
  void freeze(double t) {
    final p = (t % hscLoop) / hscLoop;
    timeline = p;
    time = reduced ? 0 : p;
    rawPosition.set(hscTimelinePosition(p));
    autoTab = hscTimelineTab(p);
    power.set(reduced ? 0 : hscTimelineSignature(p));
    fx.set(reduced ? -1 : hscTimelineEffect(p));
    powerIndex = hscTimelinePerformer(p);
    selectedIndex = hscNearest(rawPosition.value);
    // The landing squash of the specimen that arrived last.
    final position = hscWrap(rawPosition.value);
    final near = hscNearest(position);
    landingIndex = near;
    landing.set(1);
    if (!reduced && hscDistance(near, position).abs() < .08) {
      final since = hscLandedSince(t);
      if (since >= 0) landing.set(hscClamp(since / (hscLandMs / 1000)));
    }
    _updateLight();
  }
}

/// Seconds since the specimen resting at loop time [t] landed (its hop crossed 8% of a slot), or -1.
double hscLandedSince(double t) {
  final loopT = t % hscLoop;
  for (var back = 0.0; back < .7; back += 1 / 120) {
    var at = loopT - back;
    if (at < 0) at += hscLoop;
    var prev = at - 1 / 120;
    if (prev < 0) prev += hscLoop;
    final p = hscTimelinePosition(at / hscLoop),
        q = hscTimelinePosition(prev / hscLoop);
    final near = hscNearest(p);
    if (hscDistance(near, p).abs() < .08 &&
        !(hscDistance(hscNearest(q), q).abs() < .08 && hscNearest(q) == near)) {
      return back;
    }
  }
  return -1;
}

void _none() {}
