import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

typedef _M = FbdMotion;

/// The Swift `FilamentBulbDimmerClock`: the autoplay film (mode 0) or the live lamp (mode 1) with its
/// pendulum (four substeps a frame), heat, tweens and UI springs, and the touch rules. [buzz] gets 0
/// (selection), 1 (light) or 2 (medium). The sound cues of the source are left out.
class FbdClock {
  FbdClock(this.buzz);
  final void Function(int kind) buzz;

  final frame = FbdFrame();
  final _film = FbdFrame();
  double now = 0, _start = 0, _lastTouch = -100, _switchedAt = -100;
  int mode = 0, target = 0, _lastStep = 16;
  double _thV = 0, _sV = 0, _twV = 0;
  bool _held = false, _clicked = false, _resuming = false, _scrubbing = false;

  /// Something moves under Reduce Motion (the clock sleeps otherwise).
  bool running = false;
  Offset _hold = Offset.zero, _grab = Offset.zero;
  double _grabAcross = 0, _maxTravel = 0;
  int _touchStarted = 0;
  FbdTween? _tLevel, _tLead, _tTrail, _tFinger;
  FbdSpring? _togSpring, _pctSpring, _knobSpring, _trailSpring;
  double _uiOn = 1,
      _uiPct = 78,
      _uiTog = 1,
      _pctTarget = 78,
      _togTarget = 1,
      _knob = 0,
      _knobTarget = 0;
  double _trailTarget = 2;
  final _pose = List<double>.filled(5, 0);

  bool get _tweening =>
      _tLevel != null || _tLead != null || _tTrail != null || _tFinger != null;

  void reset(bool auto, bool reduced) {
    frame.reset();
    mode = auto && !reduced ? 0 : 1;
    _start = now;
    running = false;
    _lastTouch = -100;
    _switchedAt = -100;
    _thV = _sV = _twV = 0;
    _held = _clicked = _resuming = _scrubbing = false;
    target = 0;
    _lastStep = 16;
    _trailTarget = 2;
    _tLevel = _tLead = _tTrail = _tFinger = null;
    _togSpring = _pctSpring = _knobSpring = _trailSpring = null;
    _uiOn = 1;
    _uiPct = 78;
    _uiTog = 1;
    _pctTarget = 78;
    _togTarget = 1;
    _knob = 0;
    _knobTarget = 0;
  }

  void configure(bool auto, bool reduced) {
    _start = now;
    mode = auto && !reduced ? 0 : 1;
    if (mode == 1) {
      _tLevel = _tLead = _tTrail = _tFinger = null;
      _trailSpring = _togSpring = _pctSpring = _knobSpring = null;
      _held = _scrubbing = false;
      target = 0;
      frame
        ..on = frame.heat > .35 ? 1 : 0
        ..heat = frame.on == 1 ? frame.level : 0
        ..th = 0
        ..tw = 0
        ..s = 0
        ..lead = frame.trail.roundToDouble()
        ..trail = frame.lead
        ..finger = 0;
      _thV = _sV = _twV = 0;
    }
  }

  /// One frame of [wall] seconds.
  void sample(double wall, bool auto, bool reduced, FbdLayout l) {
    wall = wall.clamp(0.0, .5);
    now += wall;
    final dt = math.min(.05, wall);
    if (mode == 0 && auto && !reduced) {
      final t = (now - _start) % _M.loop;
      _M.frameAt(t, _film);
      if (dt > 0) {
        _thV = (_film.th - frame.th) / dt;
        _sV = (_film.s - frame.s) / dt;
        _twV = (_film.tw - frame.tw) / dt;
      }
      frame.setFrom(_film);
    } else {
      final tl = _tLevel, td = _tLead, tt = _tTrail, tf = _tFinger;
      if (tl != null) {
        frame.level = tl.value(now);
        if (_over(tl)) _tLevel = null;
      }
      if (td != null) {
        frame.lead = td.value(now);
        if (_over(td)) _tLead = null;
      }
      if (tt != null) {
        frame.trail = tt.value(now);
        if (_over(tt)) _tTrail = null;
      }
      if (tf != null) {
        frame.finger = tf.value(now);
        if (_over(tf)) _tFinger = null;
      }
      final ts = _trailSpring;
      if (ts != null) {
        frame.trail = _trailTarget + ts.step(dt);
        if (ts.done) _trailSpring = null;
      }
      if (!reduced) {
        final h = dt / 4, calm = _resuming ? 4.0 : 1.0;
        for (var i = 0; i < 4; i++) {
          double a, ss;
          if (_held) {
            final dx = _hold.dx - _grab.dx - l.anchorX,
                dy = _hold.dy - _grab.dy - l.anchorY;
            final tt = math.atan2(dx, math.max(1.0, dy)).clamp(-1.0, 1.0);
            var st = math.sqrt(dx * dx + dy * dy) - l.cord;
            if (st > 30) st = 30 + (st - 30) * .2;
            st = st.clamp(-44.0, 42.0);
            a = 1600 * (tt - frame.th) - 80 * _thV;
            ss = 1600 * (st - frame.s) - 80 * _sV;
            _twV += _grabAcross * a * h * .9;
          } else {
            a =
                -_M.swingW * _M.swingW * math.sin(frame.th) -
                2 * _M.swingZ * calm * _M.swingW * _thV;
            ss = frame.s < -.5
                ? _M.grav * math.cos(frame.th)
                : -_M.pullW * _M.pullW * frame.s -
                      2 * _M.pullZ * _M.pullW * _sV;
          }
          final ta =
              -_M.twistW * _M.twistW * frame.tw -
              2 * _M.twistZ * calm * _M.twistW * _twV;
          _thV += a * h;
          frame.th += _thV * h;
          _sV += ss * h;
          frame.s += _sV * h;
          _twV += ta * h;
          frame.tw += _twV * h;
        }
        if (_held && !_clicked && frame.s > 16) {
          _clicked = true;
          toggle();
        }
        if (_clicked && frame.s < 6) _clicked = false;
      }
      var heatTarget = frame.on == 1 ? frame.level : 0.0;
      final since = now - _switchedAt;
      if (frame.on == 1 && since < _M.warm && !reduced)
        heatTarget *= _M.warmUp(since / _M.warm);
      final tau = reduced ? .07 : (heatTarget > frame.heat ? .09 : .22);
      frame
        ..heat += (heatTarget - frame.heat) * (1 - math.exp(-dt / tau))
        ..time = now % _M.loop;
      if (auto && !reduced && !_held && !_scrubbing && now - _lastTouch >= 2) {
        if (!_resuming) {
          _resuming = true;
          if (frame.on == 0) {
            frame.on = 1;
            _switchedAt = now;
          }
          _tLevel = FbdTween(frame.level, .78, now, .7);
          _tLead = FbdTween(frame.lead, 2, now, .5, out: true);
          _tTrail = FbdTween(frame.trail, 2, now, .75);
        } else if (frame.th.abs() < .004 &&
            _thV.abs() < .02 &&
            frame.s.abs() < .4 &&
            _sV.abs() < 2 &&
            frame.tw.abs() < .02 &&
            _twV.abs() < .05 &&
            (frame.heat - .78).abs() < .002 &&
            (frame.level - .78).abs() < .001 &&
            (frame.trail - 2).abs() < .001) {
          _resuming = false;
          frame
            ..th = 0
            ..s = 0
            ..tw = 0;
          _start = now;
          mode = 0;
        }
      }
    }
    if (frame.on != _uiOn) {
      _uiOn = frame.on;
      _togTarget = _uiOn;
      _togSpring = FbdSpring(
        value: _uiTog - _togTarget,
        duration: .42,
        ratio: .72,
        velocity: _togSpring?.velocity ?? 0,
      );
    }
    final pct = (frame.level * 100).roundToDouble();
    if (pct != _pctTarget) {
      _pctTarget = pct;
      _pctSpring = FbdSpring(
        value: _uiPct - pct,
        duration: .26,
        ratio: 1,
        velocity: _pctSpring?.velocity ?? 0,
      );
    }
    final tog = _togSpring, ps = _pctSpring, ks = _knobSpring;
    if (tog != null) {
      _uiTog = _togTarget + tog.step(dt);
      if (tog.done) _togSpring = null;
    } else {
      _uiTog = _togTarget;
    }
    if (ps != null) {
      _uiPct = _pctTarget + ps.step(dt);
      if (ps.done) _pctSpring = null;
    } else {
      _uiPct = _pctTarget;
    }
    if (ks != null) {
      _knob = _knobTarget + ks.step(dt);
      if (ks.done) _knobSpring = null;
    }
    frame
      ..tog = reduced ? frame.on : _uiTog
      ..shownPct = reduced ? pct : _uiPct
      ..knobPress = reduced ? (target == 2 ? 1 : 0) : _knob;
    if (reduced &&
        (frame.heat - (frame.on == 1 ? frame.level : 0)).abs() < .0001 &&
        !_tweening &&
        running) {
      running = false;
    }
  }

  bool _over(FbdTween a) => now >= a.at + a.duration;

  void takeOver() {
    running = true;
    _lastTouch = now;
    _resuming = false;
    if (mode == 0) {
      mode = 1;
      _switchedAt = -100;
      _tFinger = FbdTween(frame.finger, 0, now, .15)..quad = true;
      frame.fingerPress = 0;
    }
  }

  void toggle() {
    frame.on = frame.on == 1 ? 0 : 1;
    _switchedAt = now;
    buzz(2);
  }

  void choose(double i, bool reduced) {
    takeOver();
    _trailSpring = null;
    final value = i.clamp(0.0, 4.0);
    if (reduced) {
      frame
        ..lead = value
        ..trail = value;
    } else {
      _tLead = FbdTween(frame.lead, value, now, .34, out: true);
      _tTrail = FbdTween(frame.trail, value, now, .6);
    }
    buzz(0);
  }

  void adjust(double by) {
    takeOver();
    _tLevel = FbdTween(frame.level, (frame.level + by).clamp(0.0, 1.0), now, .2)
      ..quad = true;
  }

  void powerSwitch(bool reduced) {
    takeOver();
    toggle();
    if (!reduced) _twV += frame.on == 1 ? .25 : -.25;
  }

  void _setLevel(Offset p, FbdLayout l) {
    frame.level = l.levelAt(p);
    _tLevel = null;
    final s = (frame.level * 20).round();
    if (s != _lastStep) {
      _lastStep = s;
      buzz(s == 0 || s == 20 ? 1 : 0);
    }
  }

  /// [state]: 0 began, 1 changed, 2 ended, 3 cancelled. [timeMs] is the pointer's timestamp.
  void touch(
    int state,
    Offset point,
    Offset translation,
    FbdLayout l,
    bool reduced,
    int timeMs,
  ) {
    double swatch(double x) =>
        ((x - 62 * l.sx) / (278 * l.sx) * 4).clamp(0.0, 4.0);
    switch (state) {
      case 0:
        _touchStarted = timeMs;
        target = 0;
        _maxTravel = 0;
        _scrubbing = false;
        if (l.toggle.contains(point)) {
          target = 4;
        } else if (Rect.fromLTWH(
          l.cx - l.rOut - 10,
          l.cy - l.rOut - 10,
          l.rOut * 2 + 20,
          l.rOut + l.leg + (l.rOut - l.rIn) / 2 + 20,
        ).contains(point)) {
          target = 2;
        } else if (Rect.fromLTWH(
          62 * l.sx - 26,
          l.dotsY - 24,
          278 * l.sx + 52,
          48,
        ).contains(point)) {
          target = 3;
        } else if (Rect.fromLTWH(
          l.anchorX - 130,
          l.restY - 12,
          260,
          3.74 * l.r + 8,
        ).contains(point)) {
          target = 1;
        }
        if (target == 0) return;
        takeOver();
        if (target == 1) {
          l.pose(frame, _pose);
          _grab = Offset(point.dx - _pose[0], point.dy - _pose[1]);
          _hold = point;
          _grabAcross =
              ((_grab.dx * math.cos(frame.th) - _grab.dy * math.sin(frame.th)) /
                      l.r)
                  .clamp(-1.0, 1.0);
          _held = true;
          buzz(1);
        }
        if (target == 2) {
          _setLevel(point, l);
          _knobTarget = 1;
          _knobSpring = FbdSpring(value: _knob - 1, duration: .22, ratio: .7);
        }
      case 1:
        if (target <= 0) return;
        _lastTouch = now;
        _maxTravel = math.max(_maxTravel, translation.distance);
        if (target == 1) _hold = point;
        if (target == 2) _setLevel(point, l);
        if (target == 3 && (_maxTravel >= 8 || _scrubbing)) {
          _scrubbing = true;
          final s = swatch(point.dx);
          frame.lead = s;
          _tLead = null;
          _tTrail = null;
          if (s.round() != frame.trail.round()) buzz(0);
          if (reduced) {
            frame.trail = s;
            _trailSpring = null;
          } else {
            _trailTarget = s;
            _trailSpring = FbdSpring(
              value: frame.trail - _trailTarget,
              duration: .38,
              ratio: .9,
              velocity: _trailSpring?.velocity ?? 0,
            );
          }
        }
      default:
        if (target <= 0) return;
        _lastTouch = now;
        _maxTravel = math.max(_maxTravel, translation.distance);
        final isTap = state == 2 && timeMs - _touchStarted <= 500;
        if (target == 1) {
          _held = false;
          if (isTap && _maxTravel <= 6) {
            toggle();
            if (!reduced) {
              _sV += 170;
              _twV += .5;
            }
          }
        }
        if (target == 2) {
          _knobTarget = 0;
          _knobSpring = FbdSpring(value: _knob, duration: .3, ratio: .7);
        }
        if (target == 3) {
          if (_scrubbing) {
            choose(frame.lead.roundToDouble(), reduced);
          } else if (isTap && _maxTravel <= 8) {
            choose(swatch(point.dx).roundToDouble(), reduced);
          }
          _scrubbing = false;
        }
        if (target == 4 && state == 2 && l.toggle.inflate(20).contains(point))
          powerSwitch(reduced);
        target = 0;
    }
  }
}
