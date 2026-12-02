import 'dart:math' as math;

import 'motion.dart';

typedef _M = TextEffectKeysMotion;

/// The Swift/Kotlin `TextEffectKeysEngine`: plays the scripted film while untouched, hands the
/// letters to a live model on the first touch, and returns to the film 2 s after the last touch
/// once everything has settled at a cycle boundary.
class TextEffectKeysEngine {
  TextEffectKeysEngine(this.geo) : frame = _M.frameAt(0, geo);

  TekGeo geo;
  bool autoPlay = true, reduced = false;

  /// Freezes the film at this time (the native `pin`).
  double? pin;

  /// 0 tick, 1 key down, 2 burst, 3 send.
  void Function(int kind)? onHaptic;
  TekFrame frame;

  TekLive _live = _M.blankLive();
  bool _auto = true;
  double phase = 0, _now = 0, _n0 = 0, _lastTouch = 0;
  double _downX = 0, _downY = 0, _travel = 0;

  bool get auto => _auto;
  bool get liveActive => !_auto && pin == null;

  void configure({required bool autoPlay, required bool reduced}) {
    if (this.autoPlay != autoPlay || this.reduced != reduced)
      _auto = autoPlay && !reduced;
    this.autoPlay = autoPlay;
    this.reduced = reduced;
    if (reduced) _auto = false;
    _ensureLive();
    _publish();
  }

  void _ensureLive() {
    if (_live.x.isEmpty) _load(_M.frameAt(0, geo), 0);
  }

  void _load(TekFrame f, double t) {
    final l = _M.blankLive();
    for (var i = 0; i < geo.n.toInt(); i++) {
      final h = f.hero[i];
      final th = _M.THROWS[i];
      l.x.add(h.x);
      l.y.add(h.y);
      l.vx.add(h.vx);
      l.vy.add(h.vy);
      l.rot.add(_wrap(h.rot + 180, 360) - 180);
      l.s.add(h.s);
      l.lime.add(h.lime);
      l.home.add(h.home);
      l.font.add(h.font);
      l.mode.add(
        t >= th.launch && t < _M.RESEAT + .035 * i
            ? 2.0
            : (t >= 3.23 && t < 6.05 ? 4.0 : 0.0),
      );
      l.wait.add(0);
      l.rest.add(0);
      l.drag.add(.1);
    }
    l.target = t >= .28 && t < 6.7 ? 1 : 0;
    l.rise = f.rise;
    l.body = f.body;
    l.depth = f.depth.copy();
    l.active = -1;
    if (t >= 3.23 && t < 6.05) {
      for (var k = 0; k < 8; k++) {
        if (f.active[k] > .5) l.active = k.toDouble();
      }
    }
    l.sendS = f.sendS;
    _live = l;
    _n0 = _now - t;
  }

  static double _wrap(double t, double span) => ((t % span) + span) % span;

  void _publish() {
    final p = pin;
    frame = _auto || p != null
        ? _M.frameAt(p ?? phase, geo)
        : _M.liveFrame(_live, geo, _now, _n0, reduced);
    frame.still = reduced ? 1 : 0;
  }

  /// Whether the live model still has something to do (the film always does while it plays).
  bool get moving {
    if (pin != null) return false;
    if (_auto) return true;
    final l = _live;
    if (l.finger != 0 || l.held >= 0) return true;
    if (l.mode.contains(1.0) ||
        l.mode.contains(2.0) ||
        l.mode.contains(3.0) ||
        l.mode.contains(4.0))
      return true;
    if (autoPlay && !reduced)
      return true; // waits for the next cycle boundary to resume the film
    if ((l.rise - l.target).abs() > .002 || l.riseV.abs() > .01) return true;
    if ((l.body - l.target).abs() > .002 || l.bodyV.abs() > .01) return true;
    if ((l.sendS - 1).abs() > .002 || l.sendV.abs() > .01) return true;
    if (l.amp < .998 || l.active >= 0 || l.target != 0) return true;
    for (var k = 0; k < 8; k++) {
      if (l.depth[k] > .002 ||
          l.depthV[k].abs() > .01 ||
          l.kick[k] >= 0 ||
          l.effW[k] > .002)
        return true;
    }
    for (var i = 0; i < l.x.items.length; i++) {
      if (_hypot(
            l.x[i] - (l.target == 1 ? geo.bubbleX[i] : geo.fieldX[i]),
            l.y[i] - _base(l.target),
          ) >
          .2)
        return true;
      if (l.vx[i].abs() + l.vy[i].abs() > .5 ||
          (l.s[i] - 1).abs() > .005 ||
          l.wait[i] > 0)
        return true;
    }
    return false;
  }

  static double _base(double target) =>
      target == 1 ? _M.BUBBLE_BASE : _M.FIELD_BASE;
  static double _hypot(double x, double y) => math.sqrt(x * x + y * y);

  void advance(double dt) {
    _now += dt;
    if (pin != null) return;
    if (_auto) {
      phase = _wrap(phase + dt, 8);
      _publish();
      return;
    }
    _ensureLive();
    final l = _live;
    final previous = l.hapticT;
    _M.stepLive(l, math.min(dt, 1 / 30), geo, _now);
    if (l.hapticT != previous) onHaptic?.call(0);
    final busy = l.mode.contains(2.0) || l.mode.contains(3.0);
    final staged = l.mode.contains(4.0);
    if (l.finger == 0 && _now - _lastTouch > 2 && !busy) {
      if (l.target != 0 || l.active >= 0 || staged) {
        l.active = -1;
        l.target = 0;
        for (var i = 0; i < l.mode.items.length; i++) {
          if (l.mode[i] != 0) {
            l.mode[i] = 0;
            l.wait[i] = .045 * i;
          }
        }
      }
      var rest = l.rise < .004 && l.body < .004 && l.held < 0;
      for (var i = 0; i < l.x.items.length; i++) {
        if (_hypot(l.x[i] - geo.fieldX[i], l.y[i] - _M.FIELD_BASE) > .4 ||
            (l.s[i] - 1).abs() > .01 ||
            l.home[i] > .02) {
          rest = false;
        }
      }
      final kp = _wrap(_now - _n0, 2) / 2;
      if (rest && autoPlay && !reduced && (kp < .04 || kp > .975)) {
        phase = kp > .5 ? (kp - 1) * 2 + 8 : kp * 2;
        _auto = true;
      }
    }
    _publish();
  }

  void _takeOver() {
    if (_auto || pin != null) {
      final t = pin ?? phase;
      _load(_M.frameAt(t, geo), t);
      _auto = false;
    }
    pin = null;
    _lastTouch = _now;
  }

  int? keyAt(double x, double y) {
    for (var k = 0; k < 8; k++) {
      final xx = const [15.0, 206.0][k % 2],
          yy = const [606.0, 665.0, 724.0, 783.0][k ~/ 2];
      if (x >= xx - 4 && x <= xx + 185 && y >= yy - 5 && y <= yy + 52) return k;
    }
    return null;
  }

  static bool isSend(double x, double y) => _hypot(x - 366.5, y - 522.5) < 22;

  void _press(int k) {
    final l = _live;
    if (l.held == k) return;
    l.held = k.toDouble();
    l.active = k.toDouble();
    for (var i = 0; i < l.mode.items.length; i++) {
      l.mode[i] = 4;
      l.wait[i] = 0;
    }
    l.returning = 0;
  }

  void begin(double x, double y) {
    _takeOver();
    _ensureLive();
    final l = _live;
    _downX = x;
    _downY = y;
    _travel = 0;
    l.fx = x;
    l.fy = y;
    l.fvx = 0;
    l.fvy = 0;
    final k = keyAt(x, y);
    if (isSend(x, y)) {
      l.finger = 3;
      l.sendS = .88;
      l.sendV = 0;
    } else if (k != null) {
      l.finger = 2;
      _press(k);
      onHaptic?.call(1);
    } else if (y < 554 && !reduced) {
      l.finger = 1;
      for (var i = 0; i < l.mode.items.length; i++) {
        l.mode[i] = 1;
        l.wait[i] = 0;
      }
      l.active = -1;
      l.returning = 0;
    }
    _publish();
  }

  void move(double x, double y, double vx, double vy) {
    final l = _live;
    l.fx = x;
    l.fy = y;
    l.fvx = vx;
    l.fvy = vy;
    _travel = math.max(_travel, _hypot(x - _downX, y - _downY));
    final k = keyAt(x, y);
    if (l.finger == 2 && k != null && l.held != k) {
      _press(k);
      if (_now - l.hapticT >= .1) {
        l.hapticT = _now;
        onHaptic?.call(0);
      }
    }
    _lastTouch = _now;
  }

  void _burst() {
    final l = _live;
    for (var i = 0; i < l.x.items.length; i++) {
      final h = _M.THROWS[i];
      l.drag[i] = h.ta / _M.XK;
      l.vx[i] = (h.xa - l.x[i]) / l.drag[i];
      l.vy[i] = -h.vy0;
      l.mode[i] = 2;
      l.rest[i] = 0;
    }
    l.returning = 0;
    onHaptic?.call(2);
  }

  void end(double x, double y, {bool cancelled = false}) {
    final l = _live;
    if (l.finger == 1) {
      if (cancelled) {
        for (var i = 0; i < l.mode.items.length; i++) {
          l.mode[i] = 0;
          l.wait[i] = .035 * i;
        }
      } else {
        final speed = _hypot(l.fvx, l.fvy);
        final k = speed > 1400 ? 1400 / speed : 1.0;
        for (var i = 0; i < l.mode.items.length; i++) {
          l.mode[i] = 2;
          l.drag[i] = .3;
          if (i == 0) {
            l.vx[i] = l.fvx * k;
            l.vy[i] = l.fvy * k;
          } else {
            final v = _hypot(l.vx[i], l.vy[i]);
            if (v > 1400) {
              l.vx[i] *= 1400 / v;
              l.vy[i] *= 1400 / v;
            }
          }
        }
        if (speed > 300) onHaptic?.call(2);
      }
    } else if (l.finger == 3 && !cancelled && _travel <= 10 && isSend(x, y)) {
      if (l.target == 0) {
        l.target = 1;
        for (var i = 0; i < l.mode.items.length; i++) {
          l.mode[i] = 0;
          l.wait[i] = .018 * i;
          l.vx[i] = 0;
          l.vy[i] = 0;
        }
        onHaptic?.call(3);
      } else if (!reduced) {
        _burst();
      }
      l.sendV = 6;
    }
    l.held = -1;
    l.finger = 0;
    _lastTouch = _now;
    _publish();
  }

  void choose(int k) {
    begin(
      const [105.5, 296.5][k % 2],
      const [627.5, 686.5, 745.5, 804.5][k ~/ 2],
    );
    end(0, 0);
  }

  void send() {
    begin(366.5, 522.5);
    end(366.5, 522.5);
  }
}
