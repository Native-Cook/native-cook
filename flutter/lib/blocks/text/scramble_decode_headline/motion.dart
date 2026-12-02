import 'dart:math' as math;

/// A window of letters that scrambles and decodes left to right (Swift's `ScrambleDecodeHeadlineWindow`).
class ScrambleDecodeHeadlineWindow {
  const ScrambleDecodeHeadlineWindow(
    this.start,
    this.first,
    this.last, {
    this.hold = .32,
    this.settle = .055,
  });

  /// Seconds into the loop.
  final double start;

  /// First and last letter, counted without spaces.
  final int first, last;
  final double hold, settle;
  static const onset = .014;
}

/// Letter k at a moment: scrambled or not, its flicker step, and how long ago it settled.
class ScrambleDecodeHeadlineLetter {
  bool scrambled = false;
  int step = 0;
  double settledAgo = double.infinity;
}

/// The film (8 s): 0.5 "Always", 1.6 "ething", 2.7 "ng" + "new.", 3.6 / 3.75 "ipping" then "som", 5.0 the whole
/// headline (clean at 6.52), then clean until 8, identical to t = 0.
abstract final class ScrambleDecodeHeadlineMotion {
  static const loop = 8.0;
  static const flicker = .05;
  static const cool = .15;
  static const scrubRadius = 36.0;
  static const scrubLinger = .35;
  static const userHold = 2.0;
  static const windows = [
    ScrambleDecodeHeadlineWindow(.5, 0, 5),
    ScrambleDecodeHeadlineWindow(1.6, 17, 22),
    ScrambleDecodeHeadlineWindow(2.7, 21, 26),
    ScrambleDecodeHeadlineWindow(3.6, 8, 13),
    ScrambleDecodeHeadlineWindow(3.75, 14, 16),
    ScrambleDecodeHeadlineWindow(5.0, 0, 26, hold: .35, settle: .045),
  ];

  /// A tap's whole-headline decode.
  static const tapWindow = ScrambleDecodeHeadlineWindow(
    0,
    0,
    1 << 30,
    hold: .35,
    settle: .045,
  );

  static const charset =
      r'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789@#$%&!?*+=<>/';

  /// Letter [k] under [windows], [e] seconds into their timeline, written into [out].
  static void state(
    int k,
    List<ScrambleDecodeHeadlineWindow> windows,
    double e,
    int step,
    ScrambleDecodeHeadlineLetter out,
  ) {
    out
      ..step = step
      ..scrambled = false
      ..settledAgo = double.infinity;
    for (final w in windows) {
      if (k < w.first || k > w.last) continue;
      final j = (k - w.first).toDouble();
      final on = w.start + j * ScrambleDecodeHeadlineWindow.onset;
      final off = w.start + w.hold + j * w.settle;
      if (e >= on && e < off) {
        out
          ..scrambled = true
          ..settledAgo = 0;
        return;
      }
      if (e >= off) out.settledAgo = math.min(out.settledAgo, e - off);
    }
  }

  /// A seeded number in 0..<1 (the same 32-bit integer hash in every stack).
  static double hash(int i, int salt) {
    var x = (i * 374761393 + salt * 668265263) & 0xFFFFFFFF;
    x = ((x ^ (x >> 13)) * 1274126177) & 0xFFFFFFFF;
    x = x ^ (x >> 16);
    return x / 4294967296;
  }

  /// The seeded glyph letter [k] shows at a flicker step.
  static String glyph(int k, int step) =>
      charset[(hash(k, step) * charset.length).floor()];
}

/// Space Grotesk Medium's advances (units per em 1000) for ASCII 32...126, read from the bundled font:
/// Swift lays the headline out from glyph advances at 1 pt.
abstract final class ScrambleDecodeHeadlineFont {
  static const family = 'ScrambleDecodeHeadlineSpaceGroteskMedium';
  static const _ascii = <int>[
    255,
    276,
    470,
    632,
    610,
    765,
    598,
    273,
    389,
    383,
    530,
    620,
    273,
    443,
    276,
    379,
    645,
    435,
    598,
    606,
    630,
    599,
    615,
    559,
    611,
    615,
    276,
    276,
    620,
    620,
    620,
    579,
    1020,
    632,
    663,
    643,
    665,
    559,
    537,
    661,
    656,
    254,
    602,
    618,
    544,
    874,
    667,
    673,
    603,
    673,
    632,
    610,
    588,
    669,
    619,
    887,
    641,
    617,
    577,
    347,
    379,
    347,
    620,
    620,
    288,
    577,
    641,
    592,
    641,
    584,
    439,
    640,
    615,
    256,
    258,
    551,
    256,
    857,
    615,
    615,
    641,
    641,
    387,
    525,
    458,
    614,
    544,
    792,
    593,
    614,
    519,
    449,
    249,
    449,
    620,
  ];

  /// The advance of [ch] at 1 pt (0.6 for a character outside ASCII, as Swift's fallback).
  static double advance(String ch) {
    final c = ch.codeUnitAt(0);
    return c >= 32 && c < 127 ? _ascii[c - 32] / 1000 : .6;
  }
}
