import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Layout, timeline and poses of the Postcard Stamp Cancel, plus the small animation tracks the
/// finger drives. Every frame of the loop is a pure function of the loop time.
abstract final class PostcardStampCancelMotion {
  static const loop = 9.0;

  /// The design box (393 x 759); the screen scales it to fit.
  static const designW = 393.0, designH = 759.0;

  /// The postcard (writing side up), in design points.
  static const card = Rect.fromLTWH(24, 116, 345, 230);

  /// The ink of the cancellation lives in this box on the card (card points).
  static const inkBox = Rect.fromLTWH(196, 6, 146, 104);

  /// Centre of the date ring, in ink-box points; the wavy bars run to its right, over the stamp.
  static const ringX = 56.0, ringY = 52.0, ringR = 33.0, ringInner = 22.0;

  /// The duplex handstamp's rubber block and knob (design points, centred on the tool).
  static const toolW = 112.0, toolH = 72.0, knob = 26.0, toolPad = 6.0;

  /// The ink pad's centre: the tool rests here.
  static const padX = 116.0, padY = 522.0, padR = 70.0;

  /// Where the tool's centre sits when it prints.
  static const target = Offset(24 + 196 + 76, 116 + 6 + ringY);

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// A damped wobble starting at t0: 0 before it, settling to 0 after about `len` seconds.
  static double kick(double t, double t0, double len, double freq) {
    if (t < t0 || t > t0 + len) return 0;
    final u = t - t0;
    return math.exp(-u * 5 / len) *
        math.sin(u * freq) *
        (1 - seg(t, t0 + len * .7, t0 + len));
  }

  /// Rest 0–1.4 s; lift 1.4–1.75 s and carry over the stamp 1.6–2.4 s; press 2.4–3.2 s; lift
  /// 3.2–3.55 s; carry home 3.6–4.5 s and set down 4.5–4.85 s; the card turns to its photo and
  /// back as a fresh card 5.8–7.6 s; rest.
  static void autoPose(double t, PostcardStampCancelPose out) {
    final go = easeInOutCubic(seg(t, 1.6, 2.4));
    final back = easeInOutCubic(seg(t, 3.6, 4.5));
    final u = go * (1 - back);
    final arc = math.sin(math.pi * (go < 1 ? go : back)) * 46;
    var h = easeOutCubic(seg(t, 1.4, 1.75));
    h += .1 * math.sin(math.pi * seg(t, 2.4, 2.52));
    h -= easeInOutCubic(seg(t, 2.5, 2.72));
    h += easeOutCubic(seg(t, 3.2, 3.55));
    h -= easeInOutCubic(seg(t, 4.5, 4.85));
    final turn =
        easeInOutCubic(seg(t, 5.8, 6.5)) + easeInOutCubic(seg(t, 6.9, 7.6));
    out
      ..x = padX + (target.dx - padX) * u
      ..y = padY + (target.dy - padY) * u - arc
      ..h = h
      ..squash =
          math.sin(math.pi * seg(t, 2.72, 3.2)) * .9 +
          .35 * math.sin(math.pi * seg(t, 4.85, 5.1))
      ..ink = easeOutCubic(seg(t, 2.72, 3.15))
      ..fade = t < 6.5 ? 1 : 0
      ..flip = 180 * turn
      ..tilt = -1.6 * kick(t, 2.72, 1.1, 16)
      ..count =
          easeInOutCubic(seg(t, 3.6, 3.95)) *
          (1 - easeInOutCubic(seg(t, 6.55, 6.85)));
  }

  /// Reduced motion: the card stamped, the tool back on its pad.
  static void stillPose(PostcardStampCancelPose out) => out
    ..x = padX
    ..y = padY
    ..h = 0
    ..squash = 0
    ..ink = 1
    ..fade = 1
    ..flip = 0
    ..tilt = 0
    ..count = 1;
}

class PostcardStampCancelPose {
  /// Tool centre (design points) and height above the paper, 0 (resting) … 1 (carried).
  double x = PostcardStampCancelMotion.padX,
      y = PostcardStampCancelMotion.padY,
      h = 0;

  /// Squash of the rubber while it presses (0 … 1).
  double squash = 0;

  /// Ink transferred (0 … 1) and its opacity.
  double ink = 0, fade = 1;

  /// Card flip in degrees (0 writing side, 180 photo side, 360 back) and its tilt at the press.
  double flip = 0, tilt = 0;

  /// The trip counter: 0 shows 12, 1 shows 13 (fractional while rolling).
  double count = 0;

  void copy(PostcardStampCancelPose p) {
    x = p.x;
    y = p.y;
    h = p.h;
    squash = p.squash;
    ink = p.ink;
    fade = p.fade;
    flip = p.flip;
    tilt = p.tilt;
    count = p.count;
  }
}

// MARK: Tracks (the finger's animations, evaluated against the clock)

class _InOutQuad extends Curve {
  const _InOutQuad();
  @override
  double transformInternal(double x) =>
      x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;
}

class _OutQuad extends Curve {
  const _OutQuad();
  @override
  double transformInternal(double x) => 1 - (1 - x) * (1 - x);
}

const pscInOutQuad = _InOutQuad();
const pscOutQuad = _OutQuad();
const pscInOut = Cubic(.65, 0, .35, 1);
const pscOut = Cubic(.2, .8, .2, 1);

/// One step of a track: a timing ([duration] with [curve]) or a physical spring (Reanimated's
/// damping, stiffness, mass) with an optional start velocity.
class PscStep {
  const PscStep.timing(
    this.to,
    this.duration, [
    this.curve = pscInOutQuad,
    this.delay = 0,
  ]) : spring = false,
       damping = 0,
       stiffness = 0,
       mass = 1,
       velocity = null;
  const PscStep.spring(
    this.to, {
    this.damping = 10,
    this.stiffness = 100,
    this.mass = 1,
    this.velocity,
    this.delay = 0,
  }) : spring = true,
       duration = 0,
       curve = Curves.linear;
  final double to, duration, delay, damping, stiffness, mass;
  final Curve curve;
  final bool spring;
  final double? velocity;
}

class _Seg {
  _Seg(this.start, this.end, this.from, this.to, this.v0, this.step);
  final double start, end, from, to, v0;
  final PscStep? step;
}

/// A value animated in steps from a moment on (a sequence of timings, springs and delays).
class PscTrack {
  PscTrack(double v)
    : _segs = [
        _Seg(double.negativeInfinity, double.negativeInfinity, v, v, 0, null),
      ];
  List<_Seg> _segs;

  double get end => _segs.last.end;
  double get target => _segs.last.to;

  double value(double t) {
    for (var i = _segs.length - 1; i >= 0; i--) {
      if (_segs[i].start <= t) return _eval(_segs[i], t);
    }
    return _segs.first.from;
  }

  double velocity(double t) => (value(t + .001) - value(t - .001)) / .002;

  void set(double v) => _segs = [
    _Seg(double.negativeInfinity, double.negativeInfinity, v, v, 0, null),
  ];

  /// Replaces whatever runs with [steps], starting from the value (and speed) at [now].
  void run(List<PscStep> steps, double now) {
    final v = value(now), vel = velocity(now);
    final list = [_Seg(double.negativeInfinity, now, v, v, 0, null)];
    var at = now, from = v;
    for (var i = 0; i < steps.length; i++) {
      final step = steps[i];
      final start = at + step.delay;
      if (step.delay > 0) list.add(_Seg(at, start, from, from, 0, null));
      var v0 = 0.0, end = start;
      if (step.spring) {
        v0 = step.velocity ?? (i == 0 && step.delay == 0 ? vel : 0);
        end =
            start +
            _settle(
              from - step.to,
              v0,
              step.damping,
              step.stiffness,
              step.mass,
            );
      } else {
        end = start + step.duration;
      }
      list.add(_Seg(start, end, from, step.to, v0, step));
      from = step.to;
      at = end;
    }
    _segs = list;
  }

  void timing(
    double to,
    double d,
    double now, {
    Curve curve = pscInOutQuad,
    double delay = 0,
  }) => run([PscStep.timing(to, d, curve, delay)], now);

  void spring(
    double to,
    double now, {
    double damping = 10,
    double stiffness = 100,
    double mass = 1,
  }) => run([
    PscStep.spring(to, damping: damping, stiffness: stiffness, mass: mass),
  ], now);

  static double _settle(double x0, double v0, double c, double k, double m) {
    final w0 = math.sqrt(k / m), z = c / (2 * math.sqrt(k * m));
    final rate = z < 1 ? z * w0 : w0 * (z - math.sqrt(z * z - 1));
    final amp = x0.abs() + v0.abs() / w0;
    if (amp < 1e-4 || rate <= 0) return 0;
    return math.min(6, math.max(0, math.log(amp / .0005) / rate));
  }

  static double _eval(_Seg s, double t) {
    final step = s.step;
    if (step == null || t >= s.end) return s.to;
    final u = t - s.start;
    if (!step.spring) {
      final d = step.duration;
      final x = d > 0 ? (u / d).clamp(0.0, 1.0) : 1.0;
      return s.from + (s.to - s.from) * step.curve.transform(x);
    }
    final c = step.damping, k = step.stiffness, m = step.mass;
    final x0 = s.from - s.to, v0 = s.v0;
    final w0 = math.sqrt(k / m), z = c / (2 * math.sqrt(k * m));
    double x;
    if (z < .999) {
      final wd = w0 * math.sqrt(1 - z * z);
      x =
          math.exp(-z * w0 * u) *
          (x0 * math.cos(wd * u) + (v0 + z * w0 * x0) / wd * math.sin(wd * u));
    } else if (z <= 1.001) {
      x = math.exp(-w0 * u) * (x0 + (v0 + w0 * x0) * u);
    } else {
      final r = math.sqrt(z * z - 1);
      final r1 = -w0 * (z - r), r2 = -w0 * (z + r);
      final b = (v0 - r1 * x0) / (r2 - r1);
      final a = x0 - b;
      x = a * math.exp(r1 * u) + b * math.exp(r2 * u);
    }
    return s.to + x;
  }
}
