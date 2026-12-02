import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

typedef _M = IngotCoinSwitchMotion;

/// The Swift `IngotCoinSwitchDriver`: turns the clock and the finger into frames, the loop or the
/// touch state and its way back to rest. [frame] moves phases on: call it once per tick.
class IngotCoinSwitchDriver {
  static const decay = .31;
  static const returnDur = 1.4;
  static const pointsPerRadian = 150.0;

  double? _autoStart;
  bool manual = false, dragging = false;
  double _lastTouch = -1e9;

  double _phiAnchor = 0, _anchorAt = 0, _release = 0, _dragPhi0 = 0;

  int _target = 0;
  double _switchAt = -1e9;
  final _m0 = Float64List(_M.count), _delays = Float64List(_M.count);

  double _selAt = -1e9, _sel0 = 0, _selV0 = 0;
  int _copyFrom = 0;
  double _copyAt = -1e9;

  double? _returnAt;
  double _retPhi0 = 0, _retV0 = 0, _retPhi1 = 0;

  final _cur = IngotFrame(), _ahead = IngotFrame();

  int get target => _target;

  void reset() {
    _autoStart = null;
    manual = dragging = false;
    _returnAt = null;
    _target = 0;
    _switchAt = -1e9;
    _m0.fillRange(0, _M.count, 0);
    _sel0 = 0;
    _selAt = -1e9;
    _copyFrom = 0;
    _copyAt = -1e9;
    _phiAnchor = 0;
    _release = 0;
  }

  void frame(
    double now,
    IngotFrame f, {
    required bool auto,
    required bool reduced,
  }) {
    if (auto && manual && !dragging) {
      if (_returnAt == null && now >= _lastTouch + _M.idleBeforeBack)
        _goHome(now);
      final r = _returnAt;
      if (r != null && now >= r + returnDur) {
        manual = false;
        _returnAt = null;
        _autoStart = now;
      }
    }
    if (auto && !manual) {
      final start = _autoStart ??= now;
      _M.autoFrame((now - start).remainder(_M.loop), f);
    } else {
      _manualFrame(now, f, auto: auto, reduced: reduced);
    }
    f.reduced = reduced;
    if (reduced) f.phi = 0;
  }

  double _omega(bool auto) => auto ? _M.omega : 0;

  double _phi(double now, bool auto) {
    final r = _returnAt;
    if (r != null) {
      // Cubic Hermite from the current angle and speed to home, arriving at the loop's speed.
      const t = returnDur;
      final u = _M.clamp01((now - r) / t);
      final u2 = u * u, u3 = u2 * u;
      return (2 * u3 - 3 * u2 + 1) * _retPhi0 +
          (u3 - 2 * u2 + u) * t * _retV0 +
          (-2 * u3 + 3 * u2) * _retPhi1 +
          (u3 - u2) * t * _M.omega;
    }
    if (dragging) return _phiAnchor;
    final d = math.max(0.0, now - _anchorAt);
    return _phiAnchor +
        _release * decay * (1 - math.exp(-d / decay)) +
        _omega(auto) * d;
  }

  double _phiVelocity(double now, bool auto) {
    if (dragging) return 0;
    final d = math.max(0.0, now - _anchorAt);
    return _release * math.exp(-d / decay) + _omega(auto);
  }

  void _manualFrame(
    double now,
    IngotFrame f, {
    required bool auto,
    required bool reduced,
  }) {
    f.clear();
    f.phi = _phi(now, auto);
    final dur = reduced ? .3 : _M.morphDur;
    for (var i = 0; i < _M.count; i++) {
      f.m[i] = _M.morph(
        now - _switchAt,
        delay: reduced ? 0 : _delays[i],
        from: _m0[i],
        to: _target.toDouble(),
        duration: dur,
      );
    }
    f.sel = _M.spring(
      now - _selAt,
      x0: _sel0,
      v0: _selV0,
      target: _target.toDouble(),
    );
    f.copyFrom = _copyFrom;
    f.copyTo = _target;
    f.copyU = now - _copyAt;
  }

  /// Takes over from the loop at its current frame.
  void _capture(double now, {required bool auto, required bool reduced}) {
    if (manual) return;
    frame(now, _cur, auto: auto, reduced: reduced);
    manual = true;
    _phiAnchor = _cur.phi.remainder(_M.home);
    _anchorAt = now;
    _release = 0;
    _target = _cur.copyTo;
    _m0.setAll(0, _cur.m);
    _switchAt = now;
    _delays.fillRange(0, _M.count, 0);
    _sel0 = _cur.sel;
    _selV0 = 0;
    _selAt = now;
    _copyFrom = _cur.copyFrom;
    _copyAt = now - _cur.copyU;
  }

  void _cancelReturn(double now, bool auto) {
    if (_returnAt == null) return;
    final p = _phi(now, auto);
    _returnAt = null;
    _phiAnchor = p;
    _anchorAt = now;
    _release = 0;
  }

  void _goHome(double now) {
    _retPhi0 = _phi(now, true);
    _retV0 = _phiVelocity(now, true);
    final guess = _retPhi0 + _M.omega * returnDur + (_retV0 - _M.omega) * decay;
    _retPhi1 = (guess / _M.home).roundToDouble() * _M.home;
    if (_target != 0) _switchTo(0, now, auto: true, reduced: false);
    _returnAt = now;
  }

  void _switchTo(
    int mode,
    double now, {
    required bool auto,
    required bool reduced,
  }) {
    _manualFrame(now, _cur, auto: auto, reduced: reduced);
    _manualFrame(now + .01, _ahead, auto: auto, reduced: reduced);
    _m0.setAll(0, _cur.m);
    _selV0 = (_ahead.sel - _cur.sel) / .01;
    _sel0 = _cur.sel;
    _selAt = now;
    _copyFrom = _target;
    _copyAt = now;
    _target = mode;
    _switchAt = now + (reduced ? 0 : _M.morphLag);
    for (var i = 0; i < _M.count; i++) {
      _delays[i] = _M.delay(i, _cur.phi);
    }
  }

  /// A tap on a pill. Returns true when it changed the mode.
  bool tap(int mode, double now, {required bool auto, required bool reduced}) {
    _capture(now, auto: auto, reduced: reduced);
    _cancelReturn(now, auto);
    _lastTouch = now;
    if (mode == _target) return false;
    _switchTo(mode, now, auto: auto, reduced: reduced);
    return true;
  }

  void beginDrag(double now, {required bool auto, required bool reduced}) {
    _capture(now, auto: auto, reduced: reduced);
    _cancelReturn(now, auto);
    _dragPhi0 = _phi(now, auto);
    _phiAnchor = _dragPhi0;
    _anchorAt = now;
    _release = 0;
    dragging = true;
    _lastTouch = now;
  }

  void drag(double dx, double now) {
    if (!dragging) return;
    _phiAnchor = _dragPhi0 + dx / pointsPerRadian;
    _anchorAt = now;
    _lastTouch = now;
  }

  void endDrag(double velocity, double now) {
    if (!dragging) return;
    dragging = false;
    _anchorAt = now;
    _release = (velocity / pointsPerRadian).clamp(-7.0, 7.0);
    _lastTouch = now;
  }
}
