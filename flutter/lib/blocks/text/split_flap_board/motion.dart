import 'dart:math' as math;

/// The board's timings and alphabet (Swift's `SplitFlapBoardMotion`).
///   0.0-0.6 rest on the first message · 0.6 flips to the second (settled by about 2.2 s) · 3.6 to the third ·
///   6.6 back to the first (settled by about 8.2 s); rest until 9.0.
abstract final class SplitFlapBoardMotion {
  static const loop = 9.0;
  static const switchAt = [0.6, 3.6, 6.6];
  static const switchTo = [1, 2, 0];

  /// One flip: the top flap folds down for half of it, the bottom flap falls for the other half.
  static const flip = 0.13;
  static const columnDelay = 0.06;
  static const rowDelay = 0.05;
  static const userHold = 2.0;

  /// Under reduced motion a message cross-fades over this long instead.
  static const fade = 0.25;

  static const alphabet = ' ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:';

  /// The most flips a cell makes, 3 to 8, fixed per cell so neighbours never move in step.
  static int cap(int row, int column) => 3 + (row * 7 + column * 3) % 6;

  /// The characters a cell shows on its way from [a] to [b]: [a], then the last few letters before [b] in
  /// alphabet order, ending on [b].
  static List<String> sequence(String a, String b, int cap) {
    final ia = alphabet.indexOf(a), ib = alphabet.indexOf(b);
    if (a == b || ia < 0 || ib < 0) return [b];
    const n = alphabet.length;
    final distance = (ib - ia + n) % n;
    final flips = math.min(distance, cap);
    return [
      a,
      for (var i = 0; i < flips; i++) alphabet[(ib - flips + 1 + i + n) % n],
    ];
  }

  static double delay(int row, int column) =>
      column * columnDelay + row * rowDelay;
}
