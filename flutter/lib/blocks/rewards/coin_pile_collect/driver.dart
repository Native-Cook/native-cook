import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'buffer.dart';
import 'config.dart';
import 'motion.dart';

typedef _M = CoinPileCollectMotion;

/// cpc-hook's accumulator, UI modes, touch inputs and cue gates (CoinPileCollectDriver). The device's
/// tilt and the sounds of the reference are left out (no sensor or audio package here).
class CoinPileCollectDriver {
  CoinPileCollectDriver() {
    _M.initState(cfg, a, _total);
  }

  final cfg = CoinPileCollectConfig();
  final a = _M.makeState();
  final inp = _M.makeInputs();
  final ev = _M.makeEvents();
  double _acc = 0, _idleT = 0, _restoreT = 0, _th0 = 0, _th1 = 0, theta = 0;
  int _mode = 1;
  double _slide = 0, _fx = 0, _fy = 0, _command = 0;
  double _cueClock = 0, _lastCue = 0, _coinSeq = 0;
  double? _pinned;
  int fingerDown = 0;
  double _total = 22034;
  bool autoPlay = false, reduce = false, haptics = true;
  void Function()? onEmpty, onRefill;

  void reset(double total, {required bool autoPlay, required bool reduce}) {
    _total = total;
    this.autoPlay = autoPlay;
    this.reduce = reduce;
    _M.initState(cfg, a, total);
    _M.resetInputs(inp);
    ev.values.fillRange(0, ev.values.length, 0);
    _acc = 0;
    _idleT = 0;
    _restoreT = 0;
    theta = 0;
    _pinned = null;
    _mode = autoPlay && !reduce ? 0 : 1;
    fingerDown = 0;
    _slide = 0;
  }

  /// The state replayed to loop time [pin] (the pinned previews).
  void pin(double pin) {
    if (_pinned == pin) return;
    _M.replayTo(cfg, a, inp, ev, pin, _total);
    theta = _M.xcoinAngle(_M.clockOf(a), a[_M.CTL + _M.C_KICKAT]);
    _pinned = pin;
  }

  void step(double rawDt) {
    final dt = math.min(rawDt, .05);
    _acc += dt;
    final whole = (_acc / _M.DT).floor();
    final steps = math.min(whole, 8);
    _acc -= whole * _M.DT;
    if (steps <= 0) return;
    final uiMode = _mode;
    final cmd = _command;
    _command = 0;
    var collected = 0.0,
        impact = 0.0,
        flick = 0.0,
        emptied = 0.0,
        refilled = 0.0,
        latch = 0.0;
    for (var k = 0; k < steps; k++) {
      if (uiMode == 0) {
        if (a[_M.CTL + _M.C_STEP] >= (_M.LOOP / _M.DT).roundToDouble()) {
          _M.initState(cfg, a, _total);
          ev.values.fillRange(0, ev.values.length, 0);
        }
        _M.autoStep(cfg, a, inp, ev);
      } else {
        inp[_M.IN_HOLD] = fingerDown == 1 ? 1 : 0;
        inp[_M.IN_SLIDE] = _slide;
        inp[_M.IN_FINGER] = fingerDown == 2 ? 1 : 0;
        inp[_M.IN_FX] = _fx;
        inp[_M.IN_FY] = _fy;
        inp[_M.IN_FR] = CpcGESTURE.fingerRadius;
        inp[_M.IN_GX] = 0;
        inp[_M.IN_REDUCED] = reduce ? 1 : 0;
        inp[_M.IN_CMD] = k == 0 ? cmd : 0;
        reduce
            ? _M.reducedStep(cfg, a, inp, ev)
            : _M.engineStep(cfg, a, inp, ev);
      }
      collected += ev[_M.EV_COLLECTED];
      impact = math.max(impact, ev[_M.EV_IMPACT]);
      flick += ev[_M.EV_FLICK];
      emptied += ev[_M.EVX_EMPTY];
      refilled += ev[_M.EVX_REFILLED];
      if (ev[_M.EVX_LATCH] != 0) latch = ev[_M.EVX_LATCH];
    }
    final clock = _M.clockOf(a), kick = a[_M.CTL + _M.C_KICKAT];
    if (uiMode == 0) {
      theta = reduce ? 0 : _M.xcoinAngle(clock, kick);
    } else if (uiMode == 1) {
      theta = reduce ? 0 : _M.xcoinAngle(clock, kick);
      _idleT = fingerDown == 0 ? _idleT + dt : 0;
      final quiet =
          a[_M.CTL + _M.C_MODE] == _M.MODE_LIVE &&
          a[_M.CTL + _M.C_EMPTYT] < 0 &&
          a[_M.CTL + _M.C_VALVE] < .01 &&
          a[_M.CTL + _M.C_LATCH] < .5;
      if (autoPlay && !reduce && _idleT >= _M.RESTORE_IDLE && quiet) {
        _M.beginReturn(cfg, a, false);
        _th0 = _M.xcoinAngle(clock, kick);
        _th1 = _M.xcoinTarget(_th0, 2 * math.pi / CpcXCOIN.turn);
        _restoreT = 0;
        _mode = 2;
      }
    } else {
      _restoreT += dt;
      theta = _M.xcoinEase(
        _th0,
        _th1,
        2 * math.pi / CpcXCOIN.turn,
        _restoreT / CpcXCOIN.restWindow,
      );
      if (a[_M.CTL + _M.C_MODE] == _M.MODE_LIVE && _restoreT > .2) {
        _M.initState(cfg, a, _total);
        theta = 0;
        _mode = 0;
        _acc = 0;
        _idleT = 0;
      }
    }
    if (uiMode != 0 && !reduce) {
      _cueClock += dt;
      if (collected > 0) {
        _coinSeq += collected;
        if (_coinSeq.remainder(CpcGESTURE.coinTick) < collected &&
            _cueClock - _lastCue > CpcGESTURE.hapticGap) {
          _lastCue = _cueClock;
          _cue(2);
        }
      }
      if (flick > 0) _cue(2);
      if (impact > CpcGESTURE.impactMin &&
          _cueClock - _lastCue > CpcGESTURE.clickGap) {
        _lastCue = _cueClock;
        _cue(3);
      }
      if (latch > 0) _cue(6);
      if (emptied > 0) _cue(4);
      if (refilled > 0) _cue(5);
    } else if (uiMode == 0) {
      _coinSeq = 0;
    }
  }

  /// Finger down at [x], [y] (points inside the teal tile).
  void begin(double x, double y) {
    final onPill = x >= 16 && x <= 182 && y >= 260 && y <= 336;
    fingerDown = onPill ? 1 : 2;
    move(x, y);
    _idleT = 0;
    _mode = 1;
    if (onPill &&
        a[_M.CTL + _M.C_MODE] == _M.MODE_LIVE &&
        a[_M.CTL + _M.C_EMPTYT] < 0)
      _cue(1);
  }

  void move(double x, double y) {
    _fx = x;
    _fy = y;
    _slide = math.sqrt((x - 99) * (x - 99) + (y - 298) * (y - 298));
  }

  void end() {
    fingerDown = 0;
    _slide = 0;
    _idleT = 0;
  }

  void pour() => _command = 1;

  bool get isEmpty => a[_M.CTL + _M.C_EMPTYT] >= 0;

  void _cue(int kind) {
    if (haptics) {
      switch (kind) {
        case 1:
          HapticFeedback.mediumImpact();
        case 2 || 6:
          HapticFeedback.lightImpact();
        case 3:
          HapticFeedback.selectionClick();
        case 4:
          HapticFeedback.heavyImpact();
      }
    }
    if (kind == 4) onEmpty?.call();
    if (kind == 5) onRefill?.call();
  }
}

/// Packs the coins for the pile shader: per coin (x, y, z, glow + 2·face) and (ax, ay, phi, alive).
void coinPileCollectPack(
  CoinPileCollectBuffer a,
  void Function(int i, double v) set,
) {
  final v = a.values;
  for (var i = 0; i < 26; i++) {
    final o = i * 32;
    set(i * 4, v[o]);
    set(i * 4 + 1, v[o + 1]);
    set(i * 4 + 2, v[o + 4]);
    set(i * 4 + 3, v[o + 8] + 2 * v[o + 12]);
    set(104 + i * 4, v[o + 5]);
    set(104 + i * 4 + 1, v[o + 6]);
    set(104 + i * 4 + 2, v[o + 7]);
    set(104 + i * 4 + 3, v[o + 9]);
  }
}
