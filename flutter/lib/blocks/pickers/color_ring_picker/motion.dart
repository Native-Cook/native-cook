import 'dart:math' as math;

import '../../../shared/paint_kit.dart';

/// Numbers of the Swift `ColorRingPicker` (`Metrics`, `travelSpring`).
abstract final class ColorRingPickerMetrics {
  static const double width = 340;

  /// The square the ring is drawn in; the slots sit on a circle of [radius] around its centre.
  static const double box = 240, radius = 98;

  // A circle's width across and its line, on the ring and in the middle.
  static const double small = 26, smallLine = 2.5, large = 100, largeLine = 10;

  /// A finger this close to a slot's centre picks it.
  static const double reach = 22;
  static const double buttonW = 146, buttonH = 36;

  // autoPlay (seconds): the first pick, then one every [stepTime].
  static const double loop = 8, firstAt = 1, stepTime = 1.15;

  /// Where each pick is, in turns of the ring clockwise from the resting colour.
  static const turns = [0.125, 0.5, 0.25, 0.875, 0.4375, 0.0];

  /// After a touch the loop waits this long before it starts over.
  static const double resumeAfter = 2;

  // `Spring(mass: 1, stiffness: 220, damping: 21)`.
  static const double stiffness = 220;
  static final double dampingRatio = 21 / (2 * math.sqrt(stiffness));

  static const samples = [
    0xe5383b, 0x3ddc97, 0x8e9196, 0xf06a8c, //
    0x1b1e22, 0x1b8db8, 0x1fa463, 0xf3c1ae,
    0x2456e0, 0xc6f221, 0xf0743e, 0xa9a2d6,
    0x5fa8a8, 0xb58a93, 0xf2e14c, 0x6a2fbf,
  ];
}

typedef _K = ColorRingPickerMetrics;

enum ColorRingPickerKind { jump, spring, pulse }

/// A number moving towards a target, sampled against the block's clock (Swift's private `Track`).
class ColorRingPickerTrack {
  ColorRingPickerTrack(double value) : from = value, to = value;

  double from, to, speed = 0, start = -1e9;
  ColorRingPickerKind kind = ColorRingPickerKind.jump;

  void set(double value) {
    from = to = value;
    speed = 0;
    start = -1e9;
    kind = ColorRingPickerKind.jump;
  }

  double value(double now) {
    final t = now - start;
    // A jump lands on the frame it was made, also while the clock is asleep (Reduce Motion).
    if (kind == ColorRingPickerKind.jump) return t >= 0 ? to : from;
    if (t <= 0) return from;
    switch (kind) {
      case ColorRingPickerKind.jump:
        return to;
      case ColorRingPickerKind.spring:
        // Settled: exactly the target, so the loop's last frame equals its first.
        if (t >= 1.6) return to;
        return spring(
          from,
          to,
          t,
          velocity: speed,
          stiffness: _K.stiffness,
          damping: _K.dampingRatio,
        );
      case ColorRingPickerKind.pulse:
        // Up to the target in 80 ms, a 40 ms hold, back to 0 in 180 ms: a tap.
        return to *
            (t < .08
                ? t / .08
                : t < .12
                ? 1
                : math.max(0.0, 1 - (t - .12) / .18));
    }
  }

  double _velocity(double now) {
    final t = now - start;
    if (t <= 0 || kind != ColorRingPickerKind.spring) return 0;
    const h = 1e-4;
    return (value(now + h) - value(now - math.min(h, t))) /
        (h + math.min(h, t));
  }

  /// Heads for [target] from where it is now, keeping its speed.
  void retarget(double target, ColorRingPickerKind next, double now) {
    final v = value(now);
    speed = _velocity(now);
    from = next == ColorRingPickerKind.pulse ? 0 : v;
    to = target;
    start = now;
    kind = next;
  }

  /// Whether it still changes after [now].
  bool moving(double now) {
    final t = now - start;
    switch (kind) {
      case ColorRingPickerKind.jump:
        return false;
      case ColorRingPickerKind.pulse:
        return t < .3;
      case ColorRingPickerKind.spring:
        return t < 1.6;
    }
  }
}

/// Every colour's place and swell, and the button's press.
class ColorRingPickerModel {
  ColorRingPickerModel(this.count, this.rest)
    : lift = List.generate(count, (i) => ColorRingPickerTrack(0)),
      swell = List.generate(count, (i) => ColorRingPickerTrack(0)) {
    reset();
  }

  final int count, rest;
  final List<ColorRingPickerTrack> lift, swell;
  final press = ColorRingPickerTrack(0);
  int selected = 0;

  void reset() {
    selected = rest;
    for (var i = 0; i < count; i++) {
      lift[i].set(i == rest ? 1 : 0);
      swell[i].set(0);
    }
    press.set(0);
  }

  /// Picks colour [i]: it travels to the middle while the one that was there goes back to its slot.
  bool select(int i, double now, {bool reduced = false}) {
    if (i < 0 || i >= count || i == selected) return false;
    final kind = reduced
        ? ColorRingPickerKind.jump
        : ColorRingPickerKind.spring;
    lift[selected].retarget(0, kind, now);
    lift[i].retarget(1, kind, now);
    if (!reduced) swell[i].retarget(1, ColorRingPickerKind.pulse, now);
    selected = i;
    return true;
  }

  bool moving(double now) {
    if (press.moving(now)) return true;
    for (var i = 0; i < count; i++) {
      if (lift[i].moving(now) || swell[i].moving(now)) return true;
    }
    return false;
  }

  /// The loop at time [t]: a fresh model and the picks made before it, each at its own time.
  void film(double t) {
    reset();
    for (var n = 0; n < _K.turns.length; n++) {
      final at = _K.firstAt + n * _K.stepTime;
      if (at > t) break;
      select((rest + (_K.turns[n] * count).round()) % count, at);
    }
  }
}
