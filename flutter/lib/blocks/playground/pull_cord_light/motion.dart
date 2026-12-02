import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Swift's `PullCordLightMetrics`: the lamp, the cord, the light and the script.
abstract final class PullCordLightMetrics {
  // The lamp hangs from a ceiling point just above the screen on a wire `wireShare` of the screen's
  // height long, and swings about that point as a damped pendulum.
  static const pivotY = -24.0;
  static const wireShare = .27;
  static const gravity = 1800.0;
  static const swingDamping = 1.7;
  static const holdStiffness = 260.0;
  static const holdDamping = 26.0;
  static const maxTilt = .55;

  static const shadeRim = 76.0;
  static const shadeDepth = 84.0;
  static const bulbR = 15.0;

  static const segments = 15;
  static const cord = 190.0;
  static const cordX = 26.0;
  static const cordY = shadeDepth + 2;
  static const beadWeight = 2.6;
  static const substeps = 3;
  static const iterations = 14;
  static const air = .9955;
  static const maxStretch = 1.32;
  static const recoil = 6.0;
  static const pullToClick = 62.0;
  static const grabRadius = 38.0;
  static const tug = .02;
  static const clickKick = .09;

  static const lightOn = 9.0;
  static const lightOff = 5.5;
  static const filamentOff = 2.4;
  static const coneSpread = 1.05;
  static const coneLength = 1.05;

  /// Night and lamp grading of the photo: 4x5 colour matrices, the offsets in 0...1.
  static const night = <double>[
    .11, .15, .03, 0, .004, //
    .11, .17, .05, 0, .008, //
    .14, .22, .15, 0, .02, //
    0, 0, 0, 1, 0,
  ];
  static const lamp = <double>[
    1.12, .07, 0, 0, -.03, //
    .03, .97, .02, 0, -.03, //
    0, .03, .72, 0, -.04, //
    0, 0, 0, 1, 0,
  ];

  // autoPlay (seconds into `loop`): pull the cord on, push the lamp into a swing, pull it off, rest.
  static const loop = 10.0;
  static const pullOn = [.7, 1.55, 1.75];
  static const swing = [3.2, 3.8];
  static const pullOff = [5.9, 6.75, 6.95];
  static const pullByX = 7.0, pullByY = 96.0;
  static const swingTo = .3;
  static const settle = .9;
  static const userHold = 4.0;

  static const easeInOut = Cubic(.65, 0, .35, 1);

  static double rubber(double over, double limit) =>
      limit * (1 - 1 / (1 + over / limit));

  static double bump(double t, double at, double width) {
    final k = (t - at) / width;
    return math.exp(-k * k);
  }

  /// The light's level `since` s after it was switched on: three quick dips, then a faint shimmer.
  static double flicker(double since, double now) {
    final dips =
        .62 * bump(since, .09, .045) +
        .4 * bump(since, .24, .04) +
        .2 * bump(since, .43, .05);
    final shimmer = .012 * math.sin(now * 13.1) * math.sin(now * 3.7);
    return math.max(0, 1 - dips + shimmer);
  }
}

typedef _M = PullCordLightMetrics;

/// Haptics the engine asks for, drained by the widget.
enum PullCordLightHaptic { click, detent }

/// The lamp, its cord and its light, stepped once a frame like the RN frame callback, and the
/// touches that move them (Swift's `PullCordLightEngine`).
class PullCordLightEngine {
  PullCordLightEngine({this.initiallyOn = false});

  final bool initiallyOn;

  double width = 0, height = 0;
  bool autoPlay = false;
  bool reducedMotion = false;

  /// Called (through the widget) when a pull switches the light.
  final haptics = <PullCordLightHaptic>[];
  final toggles = <bool>[];

  double angle = 0, spin = 0;
  bool lampHeld = false;
  double _lampTarget = 0, _lampGrabFrom = 0, _lampAngleFrom = 0;
  final rope = Float64List((_M.segments + 1) * 4);
  int grabbed = -1;
  double _goalX = 0, _goalY = 0, _offsetX = 0, _offsetY = 0;
  double stretch = 1;
  bool armed = false;
  bool on = false;
  double level = 0, glow = 0, filament = 0;
  double _switchedAt = -10;
  double time = 0;
  bool byUser = false;
  double loopClock = 0;
  double _takenX = 0, _takenY = 0;
  bool looping = false;
  double hold = 0;
  bool? _lastAuto;
  bool _started = false;
  double _measuredW = -1, _measuredH = -1;
  bool _touching = false;

  double get pivotX => width / 2;
  double get wire => height * _M.wireShare;
  double get link => _M.cord / _M.segments;
  double get _arm => wire + _M.shadeDepth * .6;
  bool get hasRope => _measuredW > 0;

  /// Sets the screen and the flags before a step (Swift's `step(to:settings:)` preamble).
  void configure(
    double w,
    double h, {
    required bool autoPlay,
    required bool reduced,
  }) {
    width = w;
    height = h;
    this.autoPlay = autoPlay;
    reducedMotion = reduced;
    if (!_started) {
      _started = true;
      on = initiallyOn;
      level = on ? 1 : 0;
      glow = level;
      filament = level;
    }
    if (_lastAuto != autoPlay) {
      _lastAuto = autoPlay;
      looping = autoPlay;
      loopClock = 0;
      hold = 0;
    }
    if (w > 0 && (w != _measuredW || h != _measuredH)) {
      _measuredW = w;
      _measuredH = h;
      for (var i = 0; i <= _M.segments; i++) {
        final x = pivotX + _M.cordX;
        final y = _M.pivotY + wire + _M.cordY + i * link;
        rope[i * 4] = x;
        rope[i * 4 + 1] = y;
        rope[i * 4 + 2] = x;
        rope[i * 4 + 3] = y;
      }
    }
  }

  /// One frame of [raw] seconds (clamped as Swift does).
  void step(double raw) {
    final dt = math.min(raw, .04);
    if (dt > 0 && hasRope) _advance(dt);
  }

  /// Nothing will change without a touch: the clock may sleep.
  bool get still {
    if (looping || hold > 0 || grabbed >= 0 || lampHeld) return false;
    if (on && !reducedMotion) return false; // the shimmer
    if (angle.abs() > 1e-5 || spin.abs() > 1e-5 || (stretch - 1).abs() > 1e-4)
      return false;
    final want = on ? 1.0 : 0.0;
    if ((level - want).abs() > 1e-4 || (filament - want).abs() > 1e-3)
      return false;
    for (var i = 0; i < rope.length; i += 4) {
      if ((rope[i] - rope[i + 2]).abs() > 1e-3 ||
          (rope[i + 1] - rope[i + 3]).abs() > 1e-3)
        return false;
    }
    return true;
  }

  double _anchorX(double a) =>
      pivotX + _M.cordX * math.cos(a) - (wire + _M.cordY) * math.sin(a);
  double _anchorY(double a) =>
      _M.pivotY + _M.cordX * math.sin(a) + (wire + _M.cordY) * math.cos(a);

  void _flip(bool user) {
    final next = !on;
    on = next;
    if (next) _switchedAt = time;
    if (!reducedMotion) spin += next ? _M.clickKick : -_M.clickKick;
    if (user) {
      haptics.add(PullCordLightHaptic.click);
      toggles.add(next);
    }
  }

  void _grabCord(int index, double fingerX, double fingerY, bool user) {
    byUser = user;
    grabbed = index;
    _offsetX = rope[index * 4] - fingerX;
    _offsetY = rope[index * 4 + 1] - fingerY;
    _goalX = rope[index * 4];
    _goalY = rope[index * 4 + 1];
    armed = false;
  }

  void _moveCord(double fingerX, double fingerY) {
    _goalX = fingerX + _offsetX;
    _goalY = fingerY + _offsetY;
  }

  void _releaseCord() {
    if (grabbed < 0) return;
    grabbed = -1;
    if (armed) _flip(byUser);
    armed = false;
  }

  double _fingerAngle(double x, double y) =>
      math.atan2(-(x - pivotX), math.max(1, y - _M.pivotY));

  void _grabLamp(double x, double y, bool user) {
    byUser = user;
    lampHeld = true;
    _lampGrabFrom = _fingerAngle(x, y);
    _lampAngleFrom = angle;
    _lampTarget = angle;
  }

  void _moveLamp(double x, double y) {
    final raw = _lampAngleFrom + _fingerAngle(x, y) - _lampGrabFrom;
    final over = raw.abs() - _M.maxTilt;
    _lampTarget = over > 0
        ? (raw < 0 ? -1 : 1) * (_M.maxTilt + _M.rubber(over, .2))
        : raw;
  }

  bool _crossed(double before, double t, double at) => before < at && t >= at;

  void _advance(double dt) {
    final now = time + dt;
    time = now;

    // The script, while nobody is touching.
    var settle = 0.0;
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0 && looping) {
        loopClock = 0;
        // A light left on by hand is switched off by the next pull of the loop.
        if (on) loopClock = _M.pullOff[0] - .4;
      }
    } else if (looping && !(grabbed >= 0 && byUser) && !(lampHeld && byUser)) {
      final before = loopClock;
      var t = before + dt;
      if (t >= _M.loop) t -= _M.loop;
      loopClock = t;
      for (var k = 0; k < 2; k++) {
        final pull = k == 0 ? _M.pullOn : _M.pullOff;
        if (_crossed(before, t, pull[0])) {
          const o = _M.segments * 4;
          _takenX = rope[o];
          _takenY = rope[o + 1];
          _grabCord(_M.segments, rope[o], rope[o + 1], false);
        }
        if (t >= pull[0] && t < pull[2] && grabbed == _M.segments && !byUser) {
          final p = ease(
            _M.easeInOut,
            math.min(1, (t - pull[0]) / (pull[1] - pull[0])),
          );
          _moveCord(_takenX + _M.pullByX * p, _takenY + _M.pullByY * p);
        }
        if (_crossed(before, t, pull[2])) _releaseCord();
      }
      // A push on the lamp, let go mid-swing.
      if (_crossed(before, t, _M.swing[0])) {
        lampHeld = true;
        byUser = false;
        _lampTarget = angle;
      }
      if (lampHeld && !byUser && t >= _M.swing[0] && t < _M.swing[1]) {
        _lampTarget =
            _M.swingTo *
            ease(_M.easeInOut, (t - _M.swing[0]) / (_M.swing[1] - _M.swing[0]));
      }
      if (_crossed(before, t, _M.swing[1])) lampHeld = false;
      if (t > _M.loop - _M.settle)
        settle = (t - (_M.loop - _M.settle)) / _M.settle;
      if (t < before) {
        // The seam: everything has come to rest; clear what is left so each loop starts the same.
        angle = 0;
        spin = 0;
        settle = 1;
      }
    }

    // The light.
    final wantOn = on ? 1.0 : 0.0;
    final rate = on ? _M.lightOn : _M.lightOff;
    level +=
        (wantOn - level) * (1 - math.exp(-dt * (reducedMotion ? 6 : rate)));
    final fl = reducedMotion || !on ? 1.0 : _M.flicker(now - _switchedAt, now);
    glow = level * fl;
    final fRate = on ? _M.lightOn * 1.4 : _M.filamentOff;
    filament += (wantOn * fl - filament) * (1 - math.exp(-dt * fRate));

    final link = this.link;
    // The lamp: a damped pendulum, pulled toward the finger while held and tugged by the cord.
    final a = angle;
    var accel =
        -(_M.gravity / _arm) * math.sin(a) -
        _M.swingDamping * (1 + settle * 6) * spin;
    if (reducedMotion) accel = -(_M.gravity / _arm) * math.sin(a) - 9 * spin;
    if (lampHeld)
      accel = _M.holdStiffness * (_lampTarget - a) - _M.holdDamping * spin;

    final g = grabbed;
    final ax0 = _anchorX(a), ay0 = _anchorY(a);
    var tx = _goalX, ty = _goalY;
    if (g > 0) {
      final dx = tx - ax0, dy = ty - ay0;
      final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
      final natural = g * link;
      final limit = natural * _M.maxStretch;
      if (d > limit) {
        final reach = limit + _M.rubber(d - limit, 46);
        tx = ax0 + dx / d * reach;
        ty = ay0 + dy / d * reach;
      }
      stretch = math.max(1, math.min(_M.maxStretch, d / natural));
      final pulled = ty - (ay0 + g * link);
      if (!armed && pulled > _M.pullToClick) {
        armed = true;
        if (byUser) haptics.add(PullCordLightHaptic.detent);
      } else if (armed && pulled < _M.pullToClick - 10) {
        armed = false;
      }
      final pull = (stretch - 1) * 1.6;
      final fx = dx / d * pull, fy = dy / d * pull;
      final rx = ax0 - pivotX, ry = ay0 - _M.pivotY;
      accel += (fy * rx - fx * ry) * _M.tug * (reducedMotion ? .3 : 1);
    } else {
      stretch = 1 + (stretch - 1) * math.exp(-dt * _M.recoil);
    }
    spin += accel * dt;
    angle = a + spin * dt;

    // The rope, in substeps: verlet integration, then the links pulled back to their lengths.
    final ax1 = _anchorX(angle), ay1 = _anchorY(angle);
    final h = dt / _M.substeps;
    final keep = _M.air - settle * .03 - (reducedMotion ? .02 : 0);
    final s = stretch;
    const n = _M.segments + 1;
    final p = rope;
    for (var step = 1; step <= _M.substeps; step++) {
      final f = step / _M.substeps;
      final topX = ax0 + (ax1 - ax0) * f, topY = ay0 + (ay1 - ay0) * f;
      for (var i = 1; i < n; i++) {
        if (i == g) continue;
        final o = i * 4;
        final vx = (p[o] - p[o + 2]) * keep, vy = (p[o + 1] - p[o + 3]) * keep;
        p[o + 2] = p[o];
        p[o + 3] = p[o + 1];
        p[o] += vx;
        p[o + 1] += vy + _M.gravity * h * h;
      }
      p[0] = topX;
      p[1] = topY;
      p[2] = topX;
      p[3] = topY;
      if (g > 0) {
        final o = g * 4;
        p[o + 2] = p[o];
        p[o + 3] = p[o + 1];
        p[o] += (tx - p[o]) * f;
        p[o + 1] += (ty - p[o + 1]) * f;
      }
      for (var it = 0; it < _M.iterations; it++) {
        for (var i = 0; i < n - 1; i++) {
          final a0 = i * 4, b0 = a0 + 4;
          final wa = i == 0 || i == g ? 0.0 : 1.0;
          final wb = i + 1 == g
              ? 0.0
              : (i + 1 == n - 1 ? 1 / _M.beadWeight : 1.0);
          final sum = wa + wb;
          if (sum == 0) continue;
          final dx = p[b0] - p[a0], dy = p[b0 + 1] - p[a0 + 1];
          final d = math.max(.0001, math.sqrt(dx * dx + dy * dy));
          final rest = link * (g > 0 && i >= g ? 1 : s);
          final k = (d - rest) / d / sum;
          p[a0] += dx * k * wa;
          p[a0 + 1] += dy * k * wa;
          p[b0] -= dx * k * wb;
          p[b0 + 1] -= dy * k * wb;
        }
      }
    }
    if (settle >= 1) {
      // At the seam: hang the rope straight, at rest.
      for (var i = 0; i < n; i++) {
        final o = i * 4;
        p[o] = ax1;
        p[o + 1] = ay1 + i * link;
        p[o + 2] = p[o];
        p[o + 3] = p[o + 1];
      }
    }
  }

  // MARK: touches

  void _touched() {
    hold = _M.userHold;
    if (grabbed >= 0 && !byUser) grabbed = -1;
    if (lampHeld && !byUser) lampHeld = false;
    armed = false;
  }

  void touchBegan(double x, double y) {
    _touching = true;
    if (!hasRope) return;
    var best = -1;
    var bestDistance = _M.grabRadius;
    for (var i = _M.segments; i >= 3; i--) {
      final dx = rope[i * 4] - x, dy = rope[i * 4 + 1] - y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < bestDistance - (i == _M.segments ? 8 : 0)) {
        best = i;
        bestDistance = d;
      }
    }
    if (best > 0) {
      _touched();
      _grabCord(best, x, y, true);
      return;
    }
    final a = angle;
    final dx = x - pivotX, dy = y - _M.pivotY;
    final lx = dx * math.cos(a) + dy * math.sin(a);
    final ly = -dx * math.sin(a) + dy * math.cos(a) - wire;
    if (lx.abs() < _M.shadeRim + 18 && ly > -40 && ly < _M.shadeDepth + 40) {
      _touched();
      _grabLamp(x, y, true);
    }
  }

  void touchMoved(double x, double y) {
    if (grabbed >= 0 && byUser) {
      _moveCord(x, y);
    } else if (lampHeld && byUser) {
      _moveLamp(x, y);
    }
  }

  void touchEnded() {
    if (!_touching) return;
    _touching = false;
    if (!byUser) return;
    if (grabbed >= 0) _releaseCord();
    if (lampHeld) lampHeld = false;
  }

  /// The accessibility action: switches the light as a pull would.
  void toggle() {
    _touched();
    _flip(true);
  }
}

/// Reanimated's `interpolateColor` as the Swift port does it: each channel mixed in gamma 2.2.
int pullCordMix(int from, int to, double t) {
  final k = clamp01(t);
  var out = 0xFF000000;
  for (final shift in const [16, 8, 0]) {
    final a = math.pow(((from >> shift) & 0xff) / 255, 2.2);
    final b = math.pow(((to >> shift) & 0xff) / 255, 2.2);
    final c = (math.pow(a + (b - a) * k, 1 / 2.2) * 255).round().clamp(0, 255);
    out |= c << shift;
  }
  return out;
}

/// The same over three stops at 0, [middle] and 1.
int pullCordMix3(int a, int b, int c, double middle, double t) => t <= middle
    ? pullCordMix(a, b, t / middle)
    : pullCordMix(b, c, (t - middle) / (1 - middle));

/// An alpha rounded to thousandths, as the RN version prints it into a colour string.
double pullCordAlpha(double v) => (clamp01(v) * 1000).round() / 1000;
