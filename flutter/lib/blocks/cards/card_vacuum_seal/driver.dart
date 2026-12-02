import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'motion.dart';

typedef _M = CardVacuumSealMotion;
typedef _A = CardVacuumSealChannel;
typedef _S = CardVacuumSealStep;

/// The RN controller's autonomous and finger modes (CardVacuumSealDriver): one scalar p and the film's
/// uniforms. [tick] runs once per frame; the painter reads the public fields.
class CardVacuumSealDriver {
  // What the painter reads.
  final look = CardVacuumSealLook();
  double label = 1,
      ambient = 0,
      dimpleK = 0,
      fingerK = 0,
      stretchV = 0,
      fadeV = 1,
      shown = 0;
  Offset dimple = Offset.zero, finger = Offset.zero;
  double seed = 0, amp = 1, extra = 0;
  bool sealed = true;

  /// False once the frame is still: the clock may sleep until [wake].
  bool active = true;
  void Function(bool sealed)? onSealed;

  bool _autoPlay = false,
      _reduced = false,
      _autoMode = false,
      _resuming = false,
      _userDriven = false;
  double _clock = 0, _loopTime = 0, _ambientOffset = 0;
  double _lastTouch = -1e9, _started = 0, _direction = -1, _p0 = 1;
  bool _onTile = true, _ready = true;
  double _offset = 0,
      _sqTarget = 1,
      _lastP = 1,
      _velocity = 0,
      _v1 = 0,
      _v2 = 0,
      _peakSpeed = 0;
  double _target = 1, _lastAir = -1;
  bool _labelOn = true, _lockArmed = false;
  bool fingerDown = false;
  int _kind = 0;
  final _p = _A(1),
      _press = _A(0),
      _flash = _A(0),
      _settle = _A(1),
      _glint = _A(0),
      _discGlint = _A(0);
  final _tug = _A(0),
      _tugSide = _A(0),
      _label = _A(1),
      _dimpleK = _A(0),
      _fingerK = _A(0),
      _stretch = _A(0);
  final _fade = _A(1);
  late final _channels = [
    _p,
    _press,
    _flash,
    _settle,
    _glint,
    _discGlint,
    _tug,
    _tugSide,
    _label,
    _dimpleK,
    _fingerK,
    _stretch,
    _fade,
  ];

  void configure({required bool autoPlay, required bool reduced}) {
    _autoPlay = autoPlay;
    _reduced = reduced;
    _autoMode = autoPlay && !reduced;
    _resuming = _userDriven = false;
    _clock = _loopTime = ambient = _ambientOffset = 0;
    fingerDown = false;
    _lastTouch = -1e9;
    _lastP = _target = 1;
    _labelOn = true;
    _lockArmed = false;
    seed = 0;
    amp = 1;
    extra = _peakSpeed = 0;
    _lastAir = -1;
    for (final c in _channels) {
      c.set(c == _p || c == _settle || c == _label || c == _fade ? 1 : 0);
    }
    look.reset();
    label = 1;
    dimpleK = fingerK = stretchV = 0;
    fadeV = 1;
    shown = reduced ? 1 : 0;
    sealed = true;
    active = true;
  }

  /// A frozen moment of the loop (the `-cardVacuumSealTime` pin).
  void pin(double time) {
    final t = _M.wrap(time);
    _M.lookAt(t, look);
    label = _M.labelAt(t);
    ambient = t;
    shown = 1;
    dimpleK = fingerK = stretchV = 0;
    fadeV = 1;
    seed = 0;
    amp = 1;
    extra = 0;
  }

  void wake() => active = true;

  void tick(double rawDt) {
    final dt = math.min(math.max(0.0, rawDt), .05);
    _clock += dt;
    shown = _reduced ? 1 : _M.easeOut(_M.clamp(_clock / .42));
    if (_autoMode && !_reduced) {
      // The loop adds the raw frame time, so a test's quarter pump lands on the quarter.
      _loopTime = _M.wrap(_loopTime + rawDt);
      ambient = _loopTime + _ambientOffset;
      _M.lookAt(_loopTime, look);
      _p.set(look.p);
      _lastP = look.p;
      _label.set(_M.labelAt(_loopTime));
      _labelOn = _label.value > .5;
      label = _label.value;
      dimpleK = fingerK = stretchV = 0;
      fadeV = 1;
      return;
    }
    final prev = _lastP;
    for (final c in _channels) {
      c.sample(_clock);
    }
    if (!_reduced) {
      if (_userDriven || _resuming || _autoPlay) ambient += dt;
      if (fingerDown && _kind == 0 && _onTile) {
        _p.set(
          _M.clamp(_p.value + _direction * (_direction > 0 ? .8 : 1 / .9) * dt),
        );
      } else if (fingerDown && _kind == 1) {
        if (!_ready && _p.value >= .295) {
          _ready = true;
          _offset = _p.value - _M.fingerP(finger.dx - 177, finger.dy - 111.5);
          _sqTarget = _p.value;
        } else if (_ready) {
          _p.set(math.min(1, math.max(.3, _sqTarget)));
        }
      }
      final v = dt > 0 ? (_p.value - prev) / dt : 0.0;
      _velocity = (v + _v1 + _v2) / 3;
      _v2 = _v1;
      _v1 = v;
      if (fingerDown &&
          _kind != 2 &&
          _p.value > .3 &&
          _p.value < .95 &&
          _velocity.abs() > _peakSpeed) {
        _peakSpeed = _velocity.abs();
        amp = _M.creaseAmp(_peakSpeed);
        extra = _peakSpeed > 2.2 ? 1 : 0;
      }
      if (fingerDown && _kind != 2) {
        const detents = [.45, .6, .75, .9];
        for (var i = 0; i < 4; i++) {
          final k = detents[i];
          if ((prev < k && _p.value >= k) || (prev > k && _p.value <= k)) {
            i == 3
                ? HapticFeedback.heavyImpact()
                : HapticFeedback.selectionClick();
          }
        }
        if (_p.value > .02 && _p.value < .985 && _velocity.abs() > .05) {
          if (ambient - _lastAir > .07) _lastAir = ambient;
        } else if (_lastAir > 0) {
          _lastAir = -1;
        }
      } else if (_lastAir > 0) {
        _lastAir = -1;
      }
      _syncLabel();
      if (_p.value < .9) _lockArmed = true;
      if (_lockArmed && _p.value >= .999) {
        _lockArmed = false;
        if (_userDriven) HapticFeedback.mediumImpact();
        _announce(true);
        _settle.animate(const [
          _S.timing(1.03, .06, CardVacuumSealCurve.standard),
          _S.spring(1, 12, 120, 0),
        ], _clock);
        _glint.animate([
          _S.timing(1 + .6 * extra, .07, CardVacuumSealCurve.standard),
          const _S.timing(0, .26, CardVacuumSealCurve.standard),
        ], _clock);
        _discGlint.animate(const [
          _S.delay(.06),
          _S.timing(1, .04, CardVacuumSealCurve.standard),
          _S.timing(0, .08, CardVacuumSealCurve.standard),
        ], _clock);
        _tug.animate(const [
          _S.timing(1, .07, CardVacuumSealCurve.standard),
          _S.spring(0, 14, 260, 0),
        ], _clock);
        _tugSide.animate(const [
          _S.delay(.04),
          _S.timing(1, .07, CardVacuumSealCurve.standard),
          _S.spring(0, 14, 260, 0),
        ], _clock);
      }
      if (prev > .001 && _p.value <= .001) {
        if (_userDriven) HapticFeedback.lightImpact();
        _announce(false);
        _peakSpeed = 0;
        amp = 1;
        extra = 0;
        seed = (seed + 1).remainder(3);
      }
    }
    _lastP = _p.value;
    look.reset();
    look.p = _reduced ? 1 : _p.value;
    look.press = _reduced ? 0 : _press.value;
    look.flash = _reduced ? 0 : _flash.value;
    look.settle = _settle.value;
    look.glint = _glint.value;
    look.discGlint = _discGlint.value;
    look.tug = _tug.value;
    look.tugSide = _tugSide.value;
    label = _label.value;
    dimpleK = _dimpleK.value;
    fingerK = _fingerK.value;
    stretchV = _stretch.value;
    fadeV = _fade.value;
    if (_reduced) {
      active = false;
      return;
    }
    if (_autoPlay &&
        !fingerDown &&
        ambient - _lastTouch > 2 &&
        _dimpleK.value < .01 &&
        _fingerK.value < .01) {
      if (!_resuming) {
        _resuming = true;
        _userDriven = false;
        _target = 1;
        if (_p.value < .999)
          _p.animate(const [_S.spring(1, 22.1, 157.9, 0)], _clock);
      } else if ((_p.value - 1).abs() < .002) {
        _resuming = false;
        _loopTime = 0;
        _ambientOffset = _M.wrap(ambient);
        seed = 0;
        _autoMode = true;
      }
    }
    var moving = false;
    for (final c in _channels) {
      moving = moving || c.moving;
    }
    if (!fingerDown && !moving && shown >= 1 && !(_autoPlay && !_reduced))
      active = false;
  }

  void _syncLabel() {
    if (!_labelOn && _p.value >= .999) {
      _labelOn = true;
      _label.animate(const [
        _S.timing(1, .38, CardVacuumSealCurve.label),
      ], _clock);
    } else if (_labelOn && _p.value < .97) {
      _labelOn = false;
      _label.animate(const [
        _S.timing(0, .38, CardVacuumSealCurve.label),
      ], _clock);
    }
  }

  void _announce(bool value) {
    if (sealed == value) return;
    sealed = value;
    onSealed?.call(value);
  }

  void _takeOver() {
    active = true;
    _userDriven = true;
    _velocity = _v1 = _v2 = 0;
    if (_autoMode) {
      _target = look.p >= .5 ? 1 : 0;
      _lockArmed = look.p < .9;
      _autoMode = false;
    }
    _resuming = false;
  }

  void beginHold() {
    if (fingerDown) return;
    _takeOver();
    fingerDown = true;
    _kind = 0;
    _press.animate(const [_S.spring(1, 18, 400, 0)], _clock);
    _flash.animate(const [
      _S.timing(1, .09, CardVacuumSealCurve.standard),
      _S.timing(0, .32, CardVacuumSealCurve.standard),
    ], _clock);
    HapticFeedback.lightImpact();
    _started = ambient;
    _p0 = _p.value;
    _direction = _target > .5 ? -1 : 1;
    _onTile = true;
    _p.set(_p.value);
    if (_reduced) {
      _press.set(1);
      _flash.set(0);
    }
  }

  /// [point] in the tile's own points; [scale] points per design unit.
  void moveHold(Offset point, double scale) {
    if (!fingerDown || _kind != 0) return;
    final on =
        point.dx > -16 &&
        point.dy > -16 &&
        point.dx < 112 * scale + 16 &&
        point.dy < 112 * scale + 16;
    if (on != _onTile) {
      _onTile = on;
      _press.animate([_S.spring(on ? 1 : .45, 18, 400, 0)], _clock);
    }
  }

  /// [point] in the card's design units.
  void beginFilm(Offset point) {
    if (_reduced || fingerDown) return;
    _takeOver();
    fingerDown = true;
    _lastTouch = ambient;
    _p0 = _p.value;
    _p.set(_p.value);
    final qx = point.dx - 177, qy = point.dy - 111.5;
    if (_p0 >= .95 && point.dy <= 223 - 28 && point.dx <= 354 - 28) {
      _kind = 2;
      dimple = point;
      _dimpleK.animate(const [_S.spring(1, 14, 260, 0)], _clock);
      HapticFeedback.lightImpact();
      return;
    }
    _kind = 1;
    _started = ambient;
    finger = point;
    _fingerK.animate(const [
      _S.timing(1, .09, CardVacuumSealCurve.standard),
    ], _clock);
    if (_p0 >= .95) {
      _ready = true;
      _offset = 1 - _M.fingerP(qx, qy);
      _sqTarget = 1;
    } else {
      _peakSpeed = 0;
      amp = 1;
      extra = 0;
      _ready = _p0 >= .295;
      if (!_ready) _p.animate(const [_S.spring(.3, 22, 210, 0)], _clock);
      _target = 1;
      _offset = _ready ? _p0 - _M.fingerP(qx, qy) : 0;
      _sqTarget = _ready ? _p0 : _M.fingerP(qx, qy);
    }
    HapticFeedback.lightImpact();
  }

  void moveFilm(Offset point) {
    if (!fingerDown) return;
    if (_kind == 2) {
      dimple = point;
      return;
    }
    if (_kind != 1) return;
    final qx = point.dx - 177, qy = point.dy - 111.5;
    _sqTarget = math.min(1, math.max(.3, _M.fingerP(qx, qy) + _offset));
    if (_ready) _p.set(_sqTarget);
    finger = Offset(math.min(point.dx, 354), math.min(point.dy, 223));
    _stretch.set(math.min(8, math.max(0, qy - 111.5) * .3));
  }

  void end() {
    if (!fingerDown) return;
    fingerDown = false;
    _lastTouch = ambient;
    if (_kind == 0) {
      _press.animate(const [_S.spring(0, 18, 400, 0)], _clock);
      if (_reduced) {
        _press.set(0);
        _target = _target > .5 ? 0 : 1;
        _p.set(_target);
        _fade.set(_target);
        _labelOn = _target == 1;
        _label.set(_target);
        _target == 1
            ? HapticFeedback.mediumImpact()
            : HapticFeedback.lightImpact();
        _announce(_target == 1);
        active = true;
        return;
      }
      final sealing = _direction > 0;
      if (ambient - _started < .2 && (_p.value - _p0).abs() < .2) {
        _target = sealing ? 1 : 0;
        _p.animate([
          _S.timing(
            _target,
            (_target - _p.value).abs() * (sealing ? 1.25 : .9),
            CardVacuumSealCurve.toggle,
          ),
        ], _clock);
      } else {
        final commit = sealing ? _p.value >= .62 : _p.value < .62;
        _target = commit == sealing ? 1 : 0;
        _p.animate([
          _target == 1
              ? _S.spring(1, 26, 180, sealing ? .8 : 0)
              : _S.spring(0, 20, 140, sealing ? 0 : -1 / .9),
        ], _clock);
      }
    } else if (_kind == 2) {
      _dimpleK.animate(const [_S.spring(0, 14, 260, 0)], _clock);
    } else {
      _fingerK.animate(const [
        _S.timing(0, .16, CardVacuumSealCurve.standard),
      ], _clock);
      _stretch.animate(const [_S.spring(0, 14, 260, 0)], _clock);
      _target = _p.value + .12 * _velocity >= .62 ? 1 : 0;
      _p.animate([
        _target == 1
            ? _S.spring(1, 26, 180, _velocity)
            : _S.spring(0, 20, 140, _velocity),
      ], _clock);
    }
    active = true;
  }

  /// The reference's accessibility action: a 220 ms timing, not marked userDriven.
  void toggleAccessible() {
    active = true;
    _autoMode = false;
    _target = sealed ? 0 : 1;
    if (_reduced) {
      _p.set(_target);
      _fade.set(_target);
      _labelOn = _target == 1;
      _label.set(_target);
    } else {
      _p.animate([
        _S.timing(_target, .22, CardVacuumSealCurve.standard),
      ], _clock);
    }
    _lastTouch = ambient;
    _announce(_target == 1);
  }
}
