import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

typedef _S = FoilMonogramSplashScript;

/// The Loaven knot: two long loops (stadiums) crossed at ±tilt, woven over and under at their four
/// crossings like a braided loaf. Everything is in mark units around the knot's centre.
abstract final class FoilMonogramSplashKnot {
  static const loopWidth = 46.0;
  static const loopHeight = 136.0;
  static const tilt = 30.0; // degrees each loop leans from upright
  static const stroke = 8.0; // foil band width
  static const gap =
      2.6; // clear space each side of a strand where it passes over the other
  static const overSpan =
      .06; // share of a loop's length redrawn on top around each crossing
  static const coreOverlap =
      .012; // share the gold core of a woven-over patch runs past its cut

  static const _r = loopWidth / 2;
  static const _half = loopHeight / 2 - _r;
  static const _radians = tilt * math.pi / 180;

  /// The knot's size in mark units, stroke included.
  static final width = 2 * (_half * math.sin(_radians) + _r + stroke / 2);
  static final height = 2 * (_half * math.cos(_radians) + _r + stroke / 2);

  /// Where the loops cross, as a share of the length of the loop that passes over there.
  static const crossings = <(int, double)>[
    (0, .2091),
    (1, .6272),
    (0, .7091),
    (1, .1272),
  ];

  /// One loop, upright, then leaned by [sign] × tilt: it starts at its top tip and runs clockwise.
  static Path loop(double sign) {
    final p = Path()
      ..moveTo(0, -_half - _r)
      ..arcTo(
        Rect.fromCircle(center: const Offset(0, -_half), radius: _r),
        -math.pi / 2,
        math.pi / 2,
        false,
      )
      ..lineTo(_r, _half)
      ..arcTo(
        Rect.fromCircle(center: const Offset(0, _half), radius: _r),
        0,
        math.pi,
        false,
      )
      ..lineTo(-_r, -_half)
      ..arcTo(
        Rect.fromCircle(center: const Offset(0, -_half), radius: _r),
        math.pi,
        math.pi / 2,
        false,
      );
    final c = math.cos(sign * _radians), s = math.sin(sign * _radians);
    return p.transform(
      Float64List.fromList([c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
    );
  }

  /// An arched doorway, unit radius: a half circle over a body that runs 1.5 radii below its centre.
  static Path arch({required bool outline}) {
    final p = Path()
      ..moveTo(-1, 1.5)
      ..lineTo(-1, 0)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: 1),
        math.pi,
        math.pi,
        false,
      )
      ..lineTo(1, 1.5);
    if (!outline) p.close();
    return p;
  }
}

/// The script, in seconds. It starts from a bare splash and comes back to it.
abstract final class FoilMonogramSplashScript {
  static const loop = 9.0;
  static const draw = <(double, double)>[(.3, 1.4), (.55, 1.4)];
  static const sweepAt = 1.95;
  static const sweepTime = .95;
  static const sweepReach = 190.0;
  static const lettersAt = 1.5;
  static const letterStagger = .07;
  static const letterIn = .6;
  static const tagAt = 2.25;
  static const tagIn = .5;
  static const handoffAt = 3.9;
  static const letterOut = .36;
  static const letterOutStagger = .035;
  static const moveAt = 3.98;
  static const moveTime = .9;
  static const archAt = 4.05;
  static const archTime = .9;
  static const appAt = 4.4;
  static const appStagger = .07;
  static const appInTime = .7;
  static const appRise = 18.0;
  static const appRest =
      6.0; // without autoPlay the script holds here, on the app
  static const closeAt = 8.0;
  static const closeTime = .8;
  static const knotOut = .3;
  static const rimFade = 24.0;
  static const skipSpeed = 3.5;
  static const resumeAfter = 1.5;

  static const markScale = 1.15;
  static const headerMark = 36.0;
  static const headerLeft = 20.0;

  static const easeOut = Cubic(.23, 1, .32, 1);
  static const easeInOut = Cubic(.65, 0, .35, 1);
  static const transition = Cubic(.77, 0, .175, 1);

  /// How far [t] is through a step that starts [at] and lasts [time], 0 to 1.
  static double step(double t, double at, double time) =>
      clamp01((t - at) / time);

  static double drawn(double t, int loop, bool reduced) {
    if (reduced) return t >= draw[0].$1 ? 1 : 0;
    return ease(easeInOut, step(t, draw[loop].$1, draw[loop].$2));
  }

  static double knotOpacity(double t, bool reduced) {
    final enter = reduced ? step(t, draw[0].$1, .5) : 1.0;
    final leave = t >= closeAt ? 1 - step(t, closeAt, knotOut) : 1.0;
    final swap = reduced && t >= handoffAt && t < closeAt
        ? (1 - 2 * step(t, handoffAt, .8)).abs()
        : 1.0;
    return enter * leave * swap;
  }

  static double moved(double t, bool reduced) {
    if (reduced) return t >= handoffAt + .4 ? 1 : 0;
    return ease(transition, step(t, moveAt, moveTime));
  }

  static double opened(double t) {
    if (t >= closeAt) return 1 - ease(transition, step(t, closeAt, closeTime));
    return ease(transition, step(t, archAt, archTime));
  }

  /// Where the scripted light is, -0.25 (off to the left) to 1.25 (off to the right).
  static double sweep(double t) =>
      -.25 + 1.5 * ease(easeInOut, step(t, sweepAt, sweepTime));

  static double letterShift(double t, int i) {
    final enter = ease(
      easeOut,
      step(t, lettersAt + i * letterStagger, letterIn),
    );
    final leave = ease(
      transition,
      step(t, handoffAt + i * letterOutStagger, letterOut),
    );
    return 1 - enter - leave;
  }

  static double appIn(double t, int k) =>
      ease(easeOut, step(t, appAt + k * appStagger, appInTime));

  /// Whether the app takes touches (its buttons work).
  static bool appLive(double t) => t >= archAt + archTime * .7 && t < closeAt;
}

/// SwiftUI's `.easeOut` / `.easeInOut`.
const _swiftEaseOut = Cubic(0, 0, .58, 1);
const _swiftEaseInOut = Cubic(.42, 0, .58, 1);

/// The script's clock, stepped once a frame: a tap on the splash speeds it up, a finger on the
/// splash holds it, and without looping it rests on the app.
class FoilMonogramSplashClock {
  double t = 0;
  double _speed = 1, _pause = 0, _lightAt = .5;
  bool looping = false;

  /// A finger on the splash moving the light.
  bool down = false;

  // The follow tween (0 script light, 1 finger light).
  double _fFrom = 0, _fTo = 0, _fStart = -1e9, _fTime = 0;
  Curve _fCurve = Curves.linear;

  double follow(double now) {
    if (_fTime <= 0) return _fTo;
    return _fFrom +
        (_fTo - _fFrom) * _fCurve.transform(clamp01((now - _fStart) / _fTime));
  }

  bool followMoving(double now) => _fTime > 0 && now - _fStart < _fTime;

  void _retarget(double target, double now, double time, Curve curve) {
    _fFrom = follow(now);
    _fTo = target;
    _fStart = now;
    _fTime = time;
    _fCurve = curve;
  }

  /// Whether the clock will move on the next frame.
  bool get advancing {
    if (down) return false;
    if (_pause > 0) return true;
    if (!looping && t >= _S.appRest && t < _S.closeAt) return false;
    return true;
  }

  /// Advances by one frame of [dt] seconds (the Swift clock's 50 ms cap).
  void advance(double dt) {
    dt = math.min(math.max(dt, 0), .05);
    if (dt <= 0 || down) return;
    if (_pause > 0) {
      _pause = math.max(0, _pause - dt);
      return;
    }
    final before = t;
    if (!looping && before >= _S.appRest && before < _S.closeAt) return;
    var next = before + dt * _speed;
    if (before < _S.handoffAt && next >= _S.handoffAt) _speed = 1;
    if (!looping && before < _S.appRest && next > _S.appRest) next = _S.appRest;
    if (next >= _S.loop) next -= _S.loop;
    t = next.isFinite ? next : 0;
  }

  /// The light's position on the screen's x axis, from the script or the finger.
  double shineX(double centre, double now) {
    final f = follow(now);
    final at = _S.sweep(t) * (1 - f) + _lightAt.clamp(-.25, 1.25) * f;
    return centre + (at * 2 - 1) * _S.sweepReach;
  }

  /// A tap on the splash: plays the rest faster (or skips to the hand-off under reduced motion).
  bool tap({required bool reduced}) {
    if (t >= _S.handoffAt) return false;
    if (reduced) {
      t = _S.handoffAt;
    } else {
      _speed = _S.skipSpeed;
    }
    _pause = 0;
    return true;
  }

  void dragChanged(double x, double centre, double now) {
    if (!down) {
      if (t >= _S.handoffAt) return;
      down = true;
      _retarget(1, now, .3, _swiftEaseOut);
    }
    _lightAt = .5 + (x - centre) / (2 * _S.sweepReach);
  }

  void dragEnded(double now) {
    if (!down) return;
    down = false;
    _retarget(0, now, .7, _swiftEaseInOut);
    _pause = looping ? _S.resumeAfter : 0;
  }

  void replay() {
    t = _S.closeAt;
    _speed = 1;
    _pause = 0;
  }

  /// A touch on the open app keeps it open a little longer under autoPlay.
  void holdApp() {
    if (looping && t >= _S.archAt + _S.archTime * .7 && t < _S.closeAt)
      _pause = math.max(_pause, 3);
  }
}
