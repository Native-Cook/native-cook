import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Swift's `Metrics`: the layout (points, in the 350 x 208 box), the script's beats (seconds) and
/// the animations.
abstract final class ImagePromptCardMotion {
  static const width = 350.0;

  /// The box the component is laid out in: the pickers, and the card with its row of images open.
  static const height = 208.0;
  static const headerHeight = 30.0;
  static const cardY = 42.0;

  /// Height of the card without images; the row adds [rowHeight].
  static const restHeight = 110.0;
  static const rowHeight = 56.0;
  static const radius = 24.0;

  static const thumb = 44.0;

  /// Centre of the first thumbnail, and the distance to the next.
  static const thumbX = 38.0;
  static const thumbY = 38.0;
  static const thumbStep = 54.0;

  /// The most thumbnails the row holds.
  static const most = 5;
  static const textX = 18.0;
  static const textY = 15.0;

  /// Centre of the bottom row from the card's bottom edge.
  static const toolY = 30.0;
  static const plusX = 30.0;
  static const sendX = 319.0;
  static const sendSize = 38.0;
  static const peek = 136.0;

  /// Room between the preview and the card's top edge.
  static const peekGap = 8.0;

  // autoPlay (seconds). Keys land `key` apart on average, stretched by `rhythm` in turn.
  static const addAt = [0.8, 1.25, 1.7];
  static const liftAt = 2.6;
  static const dropAt = 3.5;
  static const typeAt = 4.0;

  /// The caret shows in the field this long before the first key.
  static const caretLead = 0.35;
  static const key = 0.048;
  static const rhythm = [1.0, 0.72, 1.3, 0.85, 1.12, 0.64, 1.42, 0.95];

  /// From the last key to the tap on the arrow.
  static const sendAfter = 0.5;
  static const loop = 9.4;

  /// After the last touch, the card empties itself and the script waits this long.
  static const resumeAfter = 4.0;

  /// Time the row takes to close.
  static const rowSettle = 0.5;

  static const blink = 0.53;
  static const press = 0.12;
  static const pop = 0.16;
  static const wipe = 0.18;
  static const holdTime = 0.3;

  // A thumbnail's flight in: from 0.3 scale and a tilt, bulging to the right of a straight path.
  static const flyScale = 0.3;
  static const flyTilt = -20.0;
  static const flyArc = 26.0;
  static const liftScale = 1.1;

  // A send: the thumbnails close up into a fanned pile, then dive into the button one after another.
  static const pileStep = 7.0;
  static const pileTilt = 7.0;
  static const stackTime = 0.26;
  static const sinkTime = 0.42;
  static const sinkStagger = 0.05;
  static const sinkScale = 0.15;
  static const sinkArc = 22.0;

  /// From the first thumbnail diving to the arrow turning into a ring.
  static const ringAfter = 0.3;
  static const spinTime = 0.7;

  static final land = Anim.spring(210, 19);
  static final slide = Anim.spring(320, 26);
  static final row = Anim.spring(260, 24);
  static final lift = Anim.spring(300, 20);
  static final turn = Anim.spring(260, 18);
  static final settle = Anim.spring(420, 14);
  static final sink = Anim.timing(const Cubic(0.5, 0, 0.85, 0.6), sinkTime);

  /// SwiftUI's `.easeOut(duration:)` and `.easeInOut(duration:)`.
  static final popOut = Anim.timing(_easeOut, pop);
  static final pressOut = Anim.timing(_easeOut, press);
  static final wipeOut = Anim.timing(_easeOut, wipe);
  static final sendingOut = Anim.timing(_easeOut, 0.15);
  static final spin = Anim.timing(const Cubic(0.42, 0, 0.58, 1), spinTime);

  /// The buttons' press (`timingCurve(0.23, 1, 0.32, 1, duration: 0.13)`).
  static final tap = Anim.timing(easeOutStrong, 0.13);
  static const easeOut = _easeOut;
}

const _easeOut = Cubic(0, 0, 0.58, 1);

/// One SwiftUI animation: an `interpolatingSpring(mass: 1, stiffness:, damping:)` or a timing curve.
class Anim {
  Anim.spring(this.stiffness, double damping)
    : curve = null,
      ratio = damping / (2 * math.sqrt(stiffness)),
      duration = springSettleTime(
        stiffness: stiffness,
        damping: damping / (2 * math.sqrt(stiffness)),
        epsilon: 1e-5,
      );
  Anim.timing(Curve this.curve, this.duration) : stiffness = 0, ratio = 0;

  final Curve? curve;
  final double stiffness, ratio;

  /// When it counts as arrived (a spring's envelope within 1e-5 of its start).
  final double duration;

  /// Progress 0 -> 1 at [t] seconds after it started; exactly 1 from [duration] on.
  double unit(double t) {
    if (t <= 0) return 0;
    if (t >= duration) return 1;
    final c = curve;
    if (c != null) return c.transform(t / duration);
    return spring(0, 1, t, stiffness: stiffness, damping: ratio);
  }
}

class _Move {
  _Move(this.delta, this.start, this.anim);
  final double delta, start;
  final Anim anim;
}

/// An animated value as SwiftUI keeps it: retargets in flight add up (each change runs its own
/// animation of its own delta), so a spring that is redirected never jumps.
class Track {
  Track(this.target);

  double target;
  final _moves = <_Move>[];

  /// Moves to [value] with [anim] after [delay]; without an animation it jumps there.
  void to(double value, double now, Anim? anim, {double delay = 0}) {
    if (anim == null) {
      _moves.clear();
      target = value;
      return;
    }
    if (value == target) return;
    _moves.add(_Move(value - target, now + delay, anim));
    target = value;
  }

  double at(double now) {
    var v = target;
    for (final m in _moves) {
      v -= m.delta * (1 - m.anim.unit(now - m.start));
    }
    return v;
  }

  /// Drops the moves that have arrived; true when none is left.
  bool settled(double now) {
    _moves.removeWhere((m) => now - m.start >= m.anim.duration);
    return _moves.isEmpty;
  }
}

double lerp(double a, double b, double t) => a + (b - a) * t;
