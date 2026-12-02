import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Swift's `Metrics`: the capsule's numbers, the kick, the springs and the autoPlay script.
abstract final class JellyAttachCapsuleMetrics {
  static const width = 262.0;
  static const height = 64.0;
  static const pad = 12.0;
  static const button = 40.0;

  /// The shadow overflows the capsule by this much on every side.
  static const bleed = 64.0;
  static const fieldX = pad + button + 10;
  static const fieldWidth = width - fieldX - pad;
  static const sheenWidth = 70.0;

  /// Centre of the plus (0) and of the three buttons spread evenly to its right.
  static double slot(int index) =>
      pad + button / 2 + index * (width - 2 * pad - button) / 3;

  // The kick: a sine that dies away. The tilt peaks near 5 degrees a fifth of a second in.
  static const tilt = 10.5;
  static const tiltOmega = 5.24;
  static const tiltDecay = 3.0;
  static const squash = 0.1;
  static const squashOmega = 15.0;
  static const squashDecay = 6.5;

  // interpolatingSpring(mass: 1, stiffness: 260, damping: 23) and (300, 34): damping as a ratio.
  static const openStiffness = 260.0;
  static final openDamping = 23 / (2 * math.sqrt(260));
  static const closeStiffness = 300.0;
  static final closeDamping = 34 / (2 * math.sqrt(300));
  static const fadeSeconds = 0.16;
  static const wipeDelay = 0.22;
  static const wipeSeconds = 0.34;
  static const sheenSeconds = 0.52;
  static const pulse = 0.22;
  static const pulseSeconds = 0.28;
  static const pickSeconds = 0.3;

  /// Frames stop this long after the last change.
  static const settleSeconds = 1.8;
  static const pressSeconds = 0.12;
  static const pressCurve = Cubic(0.23, 1, 0.32, 1);

  // autoPlay (seconds): open, look, pick the camera, close, rest.
  static const loop = 5.0;
  static const openAt = 0.8;
  static const pickAt = 2.5;
  static const scriptPick = 2;

  /// After a touch the script waits this long, then starts again from rest.
  static const resumeAfter = 4.0;
}

typedef _K = JellyAttachCapsuleMetrics;

/// A kick that swings out and dies away: 0 before it, and back to 0 after a second or so.
double jellyWobble(double t, double omega, double decay) =>
    t <= 0 ? 0 : math.sin(omega * t) * math.exp(-decay * t);

enum _Kind { open, close, quick, press }

/// One animated value: from where it was when its target changed, towards [to].
class _Anim {
  _Anim(double value) : from = value, to = value;
  double from, to;
  double start = -1e9;
  _Kind kind = _Kind.quick;

  double at(double now) {
    final t = now - start;
    if (t <= 0) return from;
    switch (kind) {
      case _Kind.open:
        return spring(
          from,
          to,
          t,
          stiffness: _K.openStiffness,
          damping: _K.openDamping,
        );
      case _Kind.close:
        return spring(
          from,
          to,
          t,
          stiffness: _K.closeStiffness,
          damping: _K.closeDamping,
        );
      case _Kind.quick:
        return from + (to - from) * ease(Curves.easeOut, t / 0.15);
      case _Kind.press:
        return from + (to - from) * ease(_K.pressCurve, t / 0.13);
    }
  }

  void retarget(double target, double now, _Kind how, {double delay = 0}) {
    if (target == to) return;
    from = at(now);
    to = target;
    kind = how;
    start = now + delay;
  }
}

/// The capsule's state on the block's clock: what is open, the last two kicks and every value
/// SwiftUI animates. Closed forms of time, so the loop, a finger and `previewTime` share it.
class JellyAttachCapsuleModel {
  JellyAttachCapsuleModel({this.reduced = false});

  bool reduced;
  bool open = false;
  double kickAt = -1e9, kickTurn = 0, earlierAt = -1e9, earlierTurn = 0;
  double openAt = -1e9, closeAt = -1e9, pickAt = -1e9;
  int picked = 0;

  /// When the picked button's pulse ends and the capsule closes.
  double? closeDue;
  double lastChange = -1e9;

  /// The plus (0) and the three buttons: press scale; plus turn; travel, open scale, opacity.
  final press = List.generate(4, (_) => _Anim(1));
  final held = List.filled(4, false);
  final turn = _Anim(0);
  final travel = List.generate(3, (i) => _Anim(_K.slot(0)));
  final grow = List.generate(3, (_) => _Anim(0.4));
  final shown = List.generate(3, (_) => _Anim(0));

  /// Opens or closes, and kicks the jelly: the right end swings up to open and dips to close.
  void setOpen(bool next, double now) {
    if (next == open) return;
    earlierAt = kickAt;
    earlierTurn = kickTurn;
    kickAt = now;
    kickTurn = next ? -1 : 1;
    if (next) {
      openAt = now;
    } else {
      closeAt = now;
    }
    open = next;
    final how = reduced ? _Kind.quick : (next ? _Kind.open : _Kind.close);
    turn.retarget(next ? 1 : 0, now, how);
    for (var i = 0; i < 3; i++) {
      final index = i + 1;
      // They leave one after another, and come home in the opposite order.
      final delay = reduced
          ? 0.0
          : (next ? 0.06 + 0.08 * (index - 1) : 0.07 * (3 - index));
      travel[i].retarget(
        next ? _K.slot(index) : _K.slot(0),
        now,
        how,
        delay: delay,
      );
      grow[i].retarget(next ? 1 : 0.4, now, how, delay: delay);
      shown[i].retarget(next ? 1 : 0, now, how, delay: delay);
    }
    lastChange = now;
  }

  /// The picked button pulses, then the capsule closes.
  void pick(int index, double now) {
    picked = index;
    pickAt = now;
    closeDue = now + _K.pickSeconds;
    lastChange = now;
  }

  void setHeld(int index, bool down, double now) {
    if (held[index] == down) return;
    held[index] = down;
    press[index].retarget(down ? 0.88 : 1, now, _Kind.press);
    lastChange = now;
  }

  void releaseAll(double now) {
    for (var i = 0; i < 4; i++) {
      setHeld(i, false, now);
    }
  }

  /// Runs what is due at [now] (the close after a pick).
  void tick(double now) {
    final due = closeDue;
    if (due != null && now >= due) {
      closeDue = null;
      setOpen(false, due);
    }
  }

  bool settled(double now) =>
      closeDue == null && now - lastChange > _K.settleSeconds + 0.3;

  // MARK: values

  double tilt(double now) => reduced
      ? 0
      : _K.tilt *
            (kickTurn * jellyWobble(now - kickAt, _K.tiltOmega, _K.tiltDecay) +
                earlierTurn *
                    jellyWobble(now - earlierAt, _K.tiltOmega, _K.tiltDecay));

  double squash(double now) => reduced
      ? 0
      : _K.squash *
            (jellyWobble(now - kickAt, _K.squashOmega, _K.squashDecay) +
                jellyWobble(now - earlierAt, _K.squashOmega, _K.squashDecay));

  double fade(double now) =>
      open ? 1 - clamp01((now - openAt) / _K.fadeSeconds) : 1;

  double _sinceClose(double now) => now - closeAt - _K.wipeDelay;

  double wipe(double now) {
    if (open || reduced) return 1;
    final p = clamp01(_sinceClose(now) / _K.wipeSeconds);
    return 1 - math.pow(1 - p, 3).toDouble();
  }

  double sheen(double now) =>
      open || reduced ? 1 : clamp01(_sinceClose(now) / _K.sheenSeconds);

  double pulse(int index, double now) =>
      picked == index ? clamp01((now - pickAt) / _K.pulseSeconds) : 1;

  /// Centre x of button [index] (0 is the plus).
  double centerX(int index, double now) =>
      index == 0 || reduced ? _K.slot(index) : travel[index - 1].at(now);

  // MARK: the script

  /// Fires the autoPlay script's steps with loop time in (a, b], each at `base + its time`.
  void playBetween(double a, double b, double base) {
    void at(double t, void Function(double now) step) {
      if (t > a && t <= b) step(base + t);
    }

    at(_K.openAt, (n) => setHeld(0, true, n));
    at(_K.openAt + _K.pressSeconds, (n) {
      tick(n);
      setHeld(0, false, n);
      setOpen(true, n);
    });
    at(_K.pickAt, (n) {
      tick(n);
      setHeld(_K.scriptPick, true, n);
    });
    at(_K.pickAt + _K.pressSeconds, (n) {
      setHeld(_K.scriptPick, false, n);
      pick(_K.scriptPick, n);
    });
  }

  /// A fresh model played from rest to loop time [t]: the frame `previewTime` shows.
  factory JellyAttachCapsuleModel.at(double t, {bool reduced = false}) {
    final m = JellyAttachCapsuleModel(reduced: reduced);
    if (!reduced) {
      m
        ..playBetween(-1, t, 0)
        ..tick(t);
    }
    return m;
  }
}
