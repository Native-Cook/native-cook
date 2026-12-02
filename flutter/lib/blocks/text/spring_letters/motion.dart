import 'dart:math' as math;
import 'dart:ui';

import 'sim.dart';

/// A pastel stage: a lilac wall, a peach floor, candy letters with a chunky extruded side.
abstract final class SpringLettersStyle {
  static const wallTop = 0xefe8fb;
  static const wallLow = 0xe4daf6;
  static const floorNear = 0xf9dccf;
  static const floorFar = 0xfdeee6;
  static const hint = 0x9a88ab;
  static const faces = [
    0xff6b5b,
    0xffa13a,
    0xffcf3d,
    0x3fc98d,
    0x4b8cff,
    0xa26cff,
    0xff7fb3,
    0x2fc4d6,
  ];

  /// The extruded side darkens towards this plum.
  static const sideShade = 0x3b1d48;
  static const shadow = 0x5b3a6b;

  /// Type: a heavy condensed sans from the system, sized so the widest word fits.
  static const fontName = 'AvenirNextCondensed-Heavy';
  static const maxSize = 150.0;
  static const sideMargin = 22.0;

  /// Gap between letters at rest (share of the type size).
  static const gap = 0.05;

  /// The extruded side: layers, and each layer's step down and to the right (pt).
  static const depth = 8;
  static const stepX = 0.75;
  static const stepY = 1.05;

  /// The floor line, as a share of the screen's height, and the wall's foot just behind it.
  static const floorAt = 0.6;
  static const horizonBehind = 0.36;

  /// Each letter's outline box at 100 pt in AvenirNextCondensed-Heavy, measured once with CoreText
  /// (`CTFontCreatePathForGlyph(...).boundingBoxOfPath`, baseline at y = 0, y down):
  /// (minX, minY, width, height). Flutter cannot report glyph ink, so the physics' boxes come from here.
  static const ink = <String, (double, double, double, double)>{
    'B': (5.2, -70.8, 49.6, 70.8),
    'O': (2.4, -72.8, 59.2, 74.8),
    'U': (3.7, -70.8, 52.6, 72.8),
    'N': (5.2, -70.8, 52.6, 70.8),
    'C': (2.4, -72.8, 50.5, 74.8),
    'E': (5.2, -70.8, 39.1, 70.8),
    'S': (-0.3, -72.6, 47.5, 74.4),
    'P': (5.2, -70.8, 49.3, 70.8),
    'R': (5.2, -70.8, 53.0, 70.8),
    'I': (5.2, -70.8, 22.0, 70.8),
    'G': (2.4, -72.8, 51.6, 74.5),
    'W': (0.4, -70.8, 83.6, 70.8),
    'L': (5.2, -70.8, 40.1, 70.8),
    'J': (-2.0, -70.8, 45.6, 72.4),
  };

  /// Two colours mixed per channel and rounded, like the RN `mix`.
  static Color mix(int a, int b, double t) {
    int channel(int shift) {
      final x = (a >> shift) & 0xff;
      final y = (b >> shift) & 0xff;
      return (x + (y - x) * t + 0.5).floor().clamp(0, 255);
    }

    return Color.fromARGB(255, channel(16), channel(8), channel(0));
  }
}

typedef _S = SpringLettersStyle;

/// The letters of every word at the size that fits [width]: their boxes for the physics and the
/// middle of each outline (relative to the pen and baseline) for drawing.
class SpringLettersGlyphs {
  SpringLettersGlyphs(this.width) {
    var widest = 0.0;
    for (final word in SpringLettersPhysics.words) {
      var total = _S.gap * 100 * (word.length - 1);
      for (final letter in word.split('')) {
        total += _S.ink[letter]!.$3;
      }
      widest = math.max(widest, total);
    }
    size = widest > 0
        ? math.max(
            8.0,
            math.min(_S.maxSize, (100 * (width - _S.sideMargin * 2)) / widest),
          )
        : _S.maxSize;
    gap = size * _S.gap;
    final k = size / 100;
    boxes = [
      for (final word in SpringLettersPhysics.words)
        [
          for (final letter in word.split('')) ...[
            _S.ink[letter]!.$3 * k,
            _S.ink[letter]!.$4 * k,
          ],
        ],
    ];
    centres = [
      for (final word in SpringLettersPhysics.words)
        [
          for (final letter in word.split('')) ...[
            (_S.ink[letter]!.$1 + _S.ink[letter]!.$3 / 2) * k,
            (_S.ink[letter]!.$2 + _S.ink[letter]!.$4 / 2) * k,
          ],
        ],
    ];
  }

  final double width;
  late final double size;
  late final double gap;
  late final List<List<double>> boxes;
  late final List<List<double>> centres;

  static SpringLettersGlyphs? _cache;

  static SpringLettersGlyphs shared(double width) {
    final cached = _cache;
    if (cached != null && cached.width == width) return cached;
    return _cache = SpringLettersGlyphs(width);
  }
}
