import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Sizes and times of the Swift `Metrics` (points, seconds).
abstract final class FscMetrics {
  static const size = 340.0, radius = 28.0;
  static const photoW = 400.0,
      photoH = 267.0,
      photoY = -60.0,
      drift = 16.0,
      zoom = .05,
      fadeY = 166.0;
  static const panelW = 324.0, panelH = 160.0, panelY = 172.0;
  static const lineX = 98.0, lineW = 128.0, lineY = 44.0, badge = 11.0;
  static const airborne = .04,
      flipOut = .16,
      flipIn = .22,
      fadeTime = .2,
      greenIn = .25,
      greenOut = .2;
  static const bounceKick = 5.0, bounceStiffness = 260.0, bounceDamping = 12.0;
  static const takeOffAt = .8,
      flightTime = 4.6,
      rewindAt = 7.2,
      rewindTime = .7,
      loop = 9.0,
      resumeAfter = 2.0;
  static const flightCurve = Cubic(.45, 0, .55, 1);
  static const rewindCurve = Cubic(.5, 0, .2, 1);

  /// 0 at the gate, 1 in the air, 2 landed.
  static int statusAt(double p) => p >= .999 ? 2 : (p > airborne ? 1 : 0);

  /// The knocked spring's distance from rest [t] s after the landing.
  static double kick(double t) {
    if (t <= 0) return 0;
    const decay = bounceDamping / 2;
    final ring = math.sqrt(bounceStiffness - decay * decay);
    return bounceKick / ring * math.exp(-decay * t) * math.sin(ring * t);
  }
}

typedef _M = FscMetrics;

/// The flight's state on its own clock: the progress tween, the chip's flip, the landing, the
/// autoplay script (take off at 0.8 s, land, rewind at 7.2 s, a 9 s loop) and the finger.
class FscModel {
  FscModel({this.onLand});

  void Function()? onLand;
  double now = 0;
  double _from = 0, _to = 0, _start = -1e9, _duration = 0;
  Cubic _curve = _M.flightCurve;
  int statusFrom = 0, status = 0;
  double flipStart = -1e9, landedAt = -1e9, leftAt = -1e9;
  bool landed = false;

  /// The script runs (autoPlay without Reduce Motion); `loopStart` is its t = 0.
  bool auto = false;
  double _loopStart = 0;

  /// A finger holds the badge; after it lifts the script waits, rewinds, then starts again.
  bool touching = false;
  double _resumeAt = -1;
  double? _dragFrom;

  double progressAt(double t) {
    final s = t - _start;
    if (_duration <= 0 || s >= _duration) return _to;
    return _from +
        (_to - _from) *
            _curve.transform((math.max(0.0, s) / _duration).clamp(0.0, 1.0));
  }

  double get progress => progressAt(now);

  bool get flying => _duration > 0 && now - _start < _duration;

  void _fly(double target, double duration, Cubic curve) {
    _from = progressAt(now);
    _to = target;
    _start = now;
    _duration = duration;
    _curve = curve;
  }

  void _hold(double v) {
    _to = v;
    _duration = 0;
  }

  void start(bool auto) {
    this.auto = auto;
    _loopStart = now;
    _resumeAt = -1;
  }

  /// Advances the clock by [dt], firing the script's beats it crosses.
  void tick(double dt) {
    final before = now;
    now += dt;
    if (auto && !touching) {
      if (_resumeAt >= 0) {
        if (before < _resumeAt && now >= _resumeAt) {
          final at = now;
          now = _resumeAt;
          _fly(0, _M.rewindTime, _M.rewindCurve);
          now = at;
        }
        if (now >= _resumeAt + _M.rewindTime) {
          _loopStart = _resumeAt + _M.rewindTime;
          _resumeAt = -1;
        }
      }
      if (_resumeAt < 0) {
        while (true) {
          final a = before - _loopStart, b = now - _loopStart;
          bool crossed(double at) => a < at && b >= at;
          if (crossed(_M.takeOffAt))
            _at(
              _loopStart + _M.takeOffAt,
              () => _fly(1, _M.flightTime, _M.flightCurve),
            );
          if (crossed(_M.takeOffAt + _M.flightTime)) onLand?.call();
          if (crossed(_M.rewindAt))
            _at(
              _loopStart + _M.rewindAt,
              () => _fly(0, _M.rewindTime, _M.rewindCurve),
            );
          if (b >= _M.loop) {
            _loopStart += _M.loop;
            continue;
          }
          break;
        }
      }
    }
    follow();
  }

  void _at(double t, void Function() f) {
    final at = now;
    now = t;
    f();
    now = at;
  }

  /// Keeps the chip and the landing in step with the flight.
  void follow() {
    final p = progress, s = _M.statusAt(p);
    if (s != status) {
      statusFrom = status;
      status = s;
      flipStart = now;
    }
    if ((s == 2) != landed) {
      landed = s == 2;
      if (landed) {
        landedAt = now;
      } else {
        leftAt = now;
      }
    }
  }

  /// Something still moves: the script, a tween, the chip, the colour or the bounce.
  bool get animating =>
      (auto && !touching) ||
      flying ||
      now - flipStart < _M.flipOut + _M.flipIn + .05 ||
      now - landedAt < 1.2 ||
      now - leftAt < _M.greenOut + .05;

  void grab() {
    touching = true;
    _dragFrom = progress;
    _hold(progress);
  }

  /// The finger moved [dx] along the line; true when that landed the plane.
  bool scrub(double dx) {
    final before = progress;
    final next = ((_dragFrom ?? 0) + dx / (_M.lineW - _M.badge * 2)).clamp(
      0.0,
      1.0,
    );
    _hold(next);
    follow();
    return _M.statusAt(next) == 2 && _M.statusAt(before) != 2;
  }

  void release() {
    touching = false;
    _dragFrom = null;
    _resumeAt = now + _M.resumeAfter;
  }

  /// 0 black .. 1 green.
  double get green => landed
      ? ((now - landedAt) / _M.greenIn).clamp(0.0, 1.0)
      : 1 - ((now - leftAt) / _M.greenOut).clamp(0.0, 1.0);

  double get bounce => landed ? _M.kick(now - landedAt) : 0;

  /// Angle (degrees) and opacity of chip [k]: the old status tips back out, then the new one tips in.
  (double, double) chipLook(int k, bool reduced) {
    final flip = now - flipStart;
    if (reduced) {
      final seen = (flip / _M.fadeTime).clamp(0.0, 1.0);
      return (0, k == status ? seen : (k == statusFrom ? 1 - seen : 0));
    }
    if (k == status) {
      final turn = ((flip - _M.flipOut) / _M.flipIn).clamp(0.0, 1.0);
      return (-90 * (1 - turn) * (1 - turn), flip >= _M.flipOut ? 1 : 0);
    }
    if (k == statusFrom) {
      final turn = (flip / _M.flipOut).clamp(0.0, 1.0);
      return (90 * turn * turn, flip < _M.flipOut ? 1 : 0);
    }
    return (0, 0);
  }

  /// A fresh film model at loop time [t] (stepped at 60 Hz, then once at t).
  static FscModel at(double t) {
    final m = FscModel()..start(true);
    final n = (t * 60).floor();
    for (var i = 0; i < n; i++) {
      m.tick(1 / 60);
    }
    m.tick(math.max(0.0, t - m.now));
    return m;
  }
}
