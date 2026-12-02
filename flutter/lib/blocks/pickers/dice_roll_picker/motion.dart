import 'dart:math' as math;

import 'math.dart';

typedef _D = DiceMath;

// Dice Roll Picker — the autoPlay timeline (loop = 8 s), Swift's DiceRollPickerMotion:
//   0.0 – 1.2   rest: the dice show 3 and 4 (sum 7), the line reads "Flick the dice to pick who starts".
//   1.2 – 1.6   pick up: both dice lift 34 pt and come toward the player, tipping back 10°.
//   1.6 – 3.8   the throw (die B 0.05 s behind); they land on 5 and 6.
//   3.75 – 4.05 the line rolls to "11 · Priya starts"; Priya's avatar pops.
//   5.6 – 7.2   the dice slide home to 3 and 4; the line and the avatar settle back (5.6 – 6.0).
//   7.2 – 8.0   rest.

class DiceSpot {
  const DiceSpot(this.face, this.yaw, this.x, this.y);
  final int face;
  final double yaw, x, y;
}

abstract final class DiceRollPickerMotion {
  static const loop = 8.0;
  static const rimY = _D.tableY1 - _D.half - 6;

  static const rest = [DiceSpot(3, .34, -50, -6), DiceSpot(4, -.24, 50, 8)];
  static const pick = [(-36.0, -76.0), (36.0, -70.0)];
  static const fin = [DiceSpot(5, -.46, -38, 44), DiceSpot(6, .38, 42, 26)];
  static const turns = [2.0, 3.0];
  static const delay = [0.0, .05];

  static final restM = [for (final s in rest) _D.faceUp(s.face, s.yaw)];
  static final finalM = [for (final s in fin) _D.faceUp(s.face, s.yaw)];
  static final flights = [
    for (var i = 0; i < 2; i++)
      _D.makeThrow(
        restM[i],
        finalM[i],
        pick[i].$1,
        pick[i].$2,
        fin[i].x,
        fin[i].y,
        h0: 34,
        k: turns[i],
        rimY: rimY,
      ),
  ];
  static final restPoses = [
    for (var i = 0; i < 2; i++) DicePose(restM[i], rest[i].x, rest[i].y, 0),
  ];
  static final _held = [
    for (var i = 0; i < 2; i++) DicePose(restM[i], pick[i].$1, pick[i].$2, 34),
  ];

  static const autoSum = 11;

  /// A die's pose at loop time [t].
  static DicePose autoPose(int i, double t) {
    if (t < 1.2 || t >= 7.2) return restPoses[i];
    if (t < 1.6) {
      final u = _D.seg(t, 1.2, 1.6);
      final e = _D.easeOut(u);
      final tip = _D.axisAngle(1, 0, 0, -.18 * math.sin(math.pi * u));
      return DicePose(
        tip * restM[i],
        _D.mix(rest[i].x, pick[i].$1, _D.easeInOut(u)),
        _D.mix(rest[i].y, pick[i].$2, _D.easeInOut(u)),
        34 * e,
      );
    }
    final s = t - 1.6 - delay[i];
    if (t < 5.6) {
      if (s <= 0) return _held[i];
      return _D.throwPose(flights[i], math.min(s, _D.throwEnd));
    }
    return _D.slidePose(
      finalM[i],
      restM[i],
      fin[i].x,
      fin[i].y,
      rest[i].x,
      rest[i].y,
      _D.seg(t, 5.6, 7.2),
    );
  }

  /// A spring-like pop from 0 to 1, ~20 % overshoot, after time [x] ≥ 0.
  static double springIn(double x) =>
      x <= 0 ? 0 : 1 - math.exp(-6 * x) * math.cos(12 * x);

  /// (result line roll 0 … 1, the chosen avatar's pop).
  static (double, double) autoResult(double t) {
    final out = _D.easeInOut(_D.seg(t, 5.6, 6.0));
    final k = _D.easeInOut(_D.seg(t, 3.75, 4.05)) * (1 - out);
    return (k, springIn(t - 3.85) * (1 - out));
  }
}

class DicePlayer {
  const DicePlayer(
    this.name,
    this.initials,
    this.range,
    this.sums,
    this.colors,
  );
  final String name, initials, range;
  final List<int> sums, colors;

  static const all = [
    DicePlayer('Tomás', 'T', '2–3', [2, 3], [0x7EC4CF, 0x3F8EA0, 0x245766]),
    DicePlayer('June', 'J', '4–5', [4, 5], [0xF3B6A0, 0xD77A62, 0x8F4433]),
    DicePlayer('Kofi', 'K', '6', [6], [0xC9D98A, 0x8FA64A, 0x56682A]),
    DicePlayer('Mira', 'M', '7', [7], [0xD3B8F0, 0x9A7CC8, 0x5E4686]),
    DicePlayer('Elias', 'E', '8–9', [8, 9], [0xF2D58A, 0xD0A23F, 0x8A6620]),
    DicePlayer(
      'Priya',
      'P',
      '10–12',
      [10, 11, 12],
      [0xF5A9C4, 0xD9668F, 0x8E3258],
    ),
  ];

  static int forSum(int sum) {
    final i = all.indexWhere((p) => p.sums.contains(sum));
    return i < 0 ? 0 : i;
  }
}

/// The screen's layout (Swift's `DiceRollPickerGeo`).
class DiceGeo {
  DiceGeo(this.w, this.h, this.top, double bottom)
    : ctaTop = h - math.max(bottom, 16) - 8 - 56,
      cx = w / 2 {
    avatarsTop = ctaTop - 20 - 92;
    resultBase = avatarsTop - 22;
    // The tray's centre sits midway between the header and the result line, nudged down a little.
    cy = (top + 112 + resultBase - 30) / 2 + 26;
  }

  final double w, h, top, ctaTop, cx;
  late final double avatarsTop, resultBase, cy;

  double get cell => (w - 32) / DicePlayer.all.length;
  double get avatarR => math.min(24, cell * .4);
  double get avatarY => avatarsTop + avatarR + 14;

  double sx(double x, double y, double z) => _D.px(cx, x, y, z);
  double sy(double x, double y, double z) => _D.py(cy, x, y, z);

  @override
  bool operator ==(Object other) =>
      other is DiceGeo &&
      other.w == w &&
      other.h == h &&
      other.top == top &&
      other.ctaTop == ctaTop;

  @override
  int get hashCode => Object.hash(w, h, top, ctaTop);
}
