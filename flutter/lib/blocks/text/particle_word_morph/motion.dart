import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Every number of the block, as Swift's `ParticleWordMorphMetrics` has it.
abstract final class ParticleWordMorphMetrics {
  // The words and their two colours each, used when the caller passes none.
  static const words = ['SPARK', 'DRIFT', 'BLOOM', 'ORBIT', 'GLOW'];
  static const palettes = <(int, int)>[
    (0xffb36b, 0xff5f7e),
    (0x6be4ff, 0x4f7dff),
    (0xff8ad8, 0xa77bff),
    (0xc9b8ff, 0x6fa8ff),
    (0x9dffcb, 0xe8ff7a),
  ];

  // The night behind the words: deep navy, lifted in the middle and darker at the corners.
  static const night = 0x060a1c;
  static const nightGlow = 0x152255;
  static const nightEdge = 0x020309;

  // Particles: how many, the grid step (pt) they are sampled from inside each word's glyphs, and the
  // sprite each one is drawn with (a soft dot `sprite` wide, drawn at spriteScale × its size).
  static const count = 2600;
  static const sampleStep = 2.1;
  static const sprite = 16.0;
  static const spriteScale = 0.2;
  // A word is set to fit wordMargin pt in from each side, at most wordMax pt tall, its middle at
  // wordAt of the screen height.
  static const wordMargin = 44.0;
  static const wordMax = 128.0;
  static const wordAt = 0.46;

  // A morph: each particle travels for `travel` s, starting up to `spread` s late (left to right,
  // with a little noise), along an arc that bows `swirl` pt off the straight line.
  static const travel = 1.1;
  static const spread = 0.5;
  static const swirl = 70.0;
  static const shimmer = 0.7;
  static const easeInOut = Cubic(.65, 0, .35, 1);
  // Colours shift to the next word's over colorTime s; a halo of glowBlur pt in the word's colour.
  static const colorTime = 1.2;
  static const glowBlur = 5.0;
  // The word indicator.
  static const labelGap = 22.0;
  static const labelSize = 11.0;
  static const markHeight = 1.5;
  static const markBelow = 16.0;
  static const rowAbove = 44.0;
  static const hintAbove = 26.0;
  static const dim = .36;
  static const tracking = 2.4;
  static const markStiffness = 60.0;
  static final markDamping = 2 * math.sqrt(60.0);
  static const ink = 0xeef1ff;
  static const edge = 28.0;

  // The finger.
  static const reach = 92.0;
  static const push = 5200.0;
  static const stiffness = 46.0;
  static const damping = 7.5;
  static const fingerEase = .12;

  // autoPlay (seconds).
  static const loop = 16.0;
  static const wordEvery = 3.2;
  static const firstMorph = 1.2;
  static const ghostFrom = 6.1;
  static const ghostTime = 1.1;
  static const userHold = 4.0;

  /// The small labels' colour.
  static const label = Color.fromRGBO(205, 214, 255, .55);

  static double ease(double t) => easeInOut.transform(t.clamp(0.0, 1.0));

  /// Reanimated's interpolateColor: channels mixed in a 2.2 gamma's linear space, then rounded.
  static Color mixColor(int a, int b, double t) {
    double channel(int shift) {
      final ca = math.pow(((a >> shift) & 0xff) / 255, 2.2).toDouble();
      final cb = math.pow(((b >> shift) & 0xff) / 255, 2.2).toDouble();
      final v = math.pow(math.max(0.0, ca + (cb - ca) * t), 1 / 2.2) * 255;
      return v.roundToDouble().clamp(0, 255) / 255;
    }

    return Color.from(
      alpha: 1,
      red: channel(16),
      green: channel(8),
      blue: channel(0),
    );
  }
}

/// The React Native version's deterministic generator (a 32-bit LCG), so every run samples the same
/// particles.
class ParticleWordMorphRandom {
  ParticleWordMorphRandom(this._s);
  int _s;

  double next() {
    _s = (_s * 1664525 + 1013904223) & 0xffffffff;
    return _s / 4294967296;
  }
}
