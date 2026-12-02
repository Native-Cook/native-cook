import 'dart:math' as math;

import 'package:flutter/painting.dart' show Color;

import '../../../shared/paint_kit.dart';

/// Every number of Swift's GlowDialReminder: the 402 pt design canvas, the ten-second film and the colours.
abstract final class GlowDialReminderMotion {
  static const double loop = 10;
  static const double width = 402;

  /// The value springs: a set while turning, and the return to rest 2 s after the last touch.
  static final setStiffness = springStiffness(.36);
  static const setDamping = .76;
  static final returnStiffness = springStiffness(.6);
  static const returnDamping = .85;
  static const quiet = 2.0, restartAfter = .65;

  static double _smooth(double x) => x * x * (3 - 2 * x);
  static double _hermite(double t, double a, double b, double x, double y) =>
      x + (y - x) * _smooth(segment(t, a, b));

  /// The automatic frame at loop time [raw]: GlowDialReminderFrame.frame(at:).
  static void film(double raw, GlowDialReminderFrame f) {
    var t = raw % loop;
    if (t < 0) t += loop;
    final double value;
    if (t < .25) {
      value = 8;
    } else if (t < 1.65) {
      value = _hermite(t, .25, 1.65, 8, 11);
    } else if (t < 2.4) {
      value = 11 + .10 * math.exp(-(t - 1.65) * 6) * math.sin((t - 1.65) * 15);
    } else if (t < 2.6) {
      value = 11;
    } else if (t < 3.9) {
      value = 11 - 5 * _smooth(segment(t, 2.6, 3.9));
    } else if (t < 6.8) {
      value = 6;
    } else if (t < 8.55) {
      value = 6 + 2.75 * _smooth(segment(t, 6.8, 8.55));
    } else if (t < 9.5) {
      value = 8.75 - .75 * _smooth(segment(t, 8.55, 9.5));
    } else {
      value = 8;
    }
    final drain = segment(t, 4.5, 5.7);
    final bloom = segment(t, 6.05, 7.25);
    final off = t < 5
        ? 0.0
        : t < 6.4
        ? _smooth(segment(t, 5, 5.4))
        : 1 - _smooth(segment(t, 6.4, 6.8));
    final pool = t < 4.5
        ? 1.0
        : t < 5.7
        ? math.sqrt(math.max(0, 1 - drain))
        : t < 6.4
        ? 0.0
        : math.min(1.06, 1.06 * _smooth(bloom));
    final plug = t < 4.5
        ? 0.0
        : t < 6.05
        ? drain
        : math.max(0.0, 1 - bloom);
    final ember = t < 4.7
        ? 0.0
        : t < 6.05
        ? _smooth(segment(t, 4.7, 5.65))
        : math.max(0.0, 1 - _smooth(bloom));
    final moving =
        (t > .1 && t < 2.4) || (t > 2.6 && t < 3.9) || (t > 6.8 && t < 9.5);
    f
      ..time = t
      ..value = value
      ..shear = moving ? 1.1 * math.sin((t - .2) * 3.7) * (t < 4 ? 1 : .65) : 0
      ..pool = pool
      ..plug = plug
      ..ember = ember
      ..off = off
      ..ring = (t > 1.95 && t < 2.6) || (t > 9.35 && t < 9.95) ? 1 : 0
      ..tracking = false
      ..trackingShown = 0;
  }

  /// GlowDialReminderFrame.manual: the values a finger set.
  static void manual(
    GlowDialReminderFrame f, {
    required double value,
    required bool enabled,
    required double transfer,
    required bool tracking,
    required double trackingShown,
  }) {
    f
      ..value = value
      ..shear = 0
      ..pool = math.max(0, 1 - transfer)
      ..plug = transfer
      ..ember = transfer
      ..off = enabled ? 0 : 1
      ..ring = 0
      ..tracking = tracking
      ..trackingShown = trackingShown;
  }

  /// Bedtime for a goal: 06:00 minus the goal, in quarter hours.
  static (int hour, int minute) bedtime(double value) {
    final minutes = (360 - (value * 4).round() * 15 + 1440) % 1440;
    final h = (minutes ~/ 60) % 12;
    return (h == 0 ? 12 : h, minutes % 60);
  }

  /// The dot-matrix digits (5 x 7 cells).
  static const digits = <String, List<int>>{
    '0': [
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      0,
      4,
      1,
      4,
      2,
      4,
      4,
      4,
      5,
      0,
      4,
      0,
      5,
      0,
      6,
      1,
      6,
      2,
      6,
      3,
      6,
    ],
    '1': [2, 0, 2, 1, 2, 2, 2, 3, 2, 4, 2, 5, 2, 6, 1, 1, 1, 6, 3, 6],
    '2': [
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      0,
      4,
      1,
      4,
      2,
      0,
      3,
      1,
      3,
      2,
      3,
      3,
      3,
      0,
      4,
      0,
      5,
      0,
      6,
      1,
      6,
      2,
      6,
      3,
      6,
    ],
    '3': [
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      0,
      4,
      1,
      4,
      2,
      0,
      3,
      1,
      3,
      2,
      3,
      3,
      3,
      4,
      4,
      4,
      5,
      0,
      6,
      1,
      6,
      2,
      6,
      3,
      6,
    ],
    '4': [
      0,
      1,
      0,
      2,
      4,
      1,
      4,
      2,
      0,
      3,
      1,
      3,
      2,
      3,
      3,
      3,
      4,
      3,
      4,
      4,
      4,
      5,
      4,
      6,
    ],
    '5': [
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      1,
      3,
      2,
      3,
      3,
      3,
      4,
      4,
      4,
      5,
      0,
      6,
      1,
      6,
      2,
      6,
      3,
      6,
    ],
    '6': [
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      1,
      3,
      2,
      3,
      3,
      3,
      0,
      4,
      0,
      5,
      4,
      4,
      4,
      5,
      0,
      6,
      1,
      6,
      2,
      6,
      3,
      6,
    ],
    '7': [0, 0, 1, 0, 2, 0, 3, 0, 4, 1, 4, 2, 4, 3, 4, 4, 4, 5, 4, 6],
    '8': [
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      0,
      0,
      1,
      0,
      2,
      4,
      1,
      4,
      2,
      0,
      3,
      1,
      3,
      2,
      3,
      3,
      3,
      0,
      4,
      0,
      5,
      4,
      4,
      4,
      5,
      0,
      6,
      1,
      6,
      2,
      6,
      3,
      6,
    ],
    '9': [
      0,
      0,
      1,
      0,
      2,
      0,
      3,
      0,
      0,
      1,
      0,
      2,
      4,
      1,
      4,
      2,
      0,
      3,
      1,
      3,
      2,
      3,
      3,
      3,
      4,
      4,
      4,
      5,
      0,
      6,
      1,
      6,
      2,
      6,
      3,
      6,
    ],
  };

  static final page = rgb(0x0A090A), title = rgb(0xF2F0F2), ink = rgb(0xFBF3FA);
  static final inkSoft = rgb(0xF6E3F0), inkCold = rgb(0x56314F);
  static final trackOn = rgb(0x865F7D),
      trackOff = rgb(0xA58FA1),
      toggleLabel = rgb(0xF3E6F0),
      thumb = rgb(0xFCF8FB);
  static final marker = rgb(0xF4E84A),
      dot = rgb(0xE9C6DF),
      tick = rgb(0xF3C3DA),
      knobTick = rgb(0xF7E9F3);
  static final tickHold = rgb(0xF2A6CC),
      hourPie = rgb(0xFCF8FB),
      minutePie = rgb(0xE0338A),
      pieCold = rgb(0xB48AAB);
  static final pageDotOff = rgb(0xF1DCEB),
      halo = rgb(0x5A1D45),
      capLight = rgb(0xFBFAFB),
      capShade = rgb(0xE4DDE3);
  static final capShadow = rgb(0x4A1238),
      ember0 = rgb(0xE0338A),
      ember1 = rgb(0x8A1E4F);
  static final slitOn = rgb(0xC12F6E),
      slitHold = rgb(0xFF6FB5),
      cta = rgb(0x80617B),
      ctaOn = rgb(0xB6236A);
  static final ctaDisc = rgb(0xFCF8FB),
      ctaGlyph = rgb(0x3A2436),
      header = rgb(0x1B1B1B);

  static Color mix(Color a, Color b, double k) => Color.lerp(a, b, clamp01(k))!;
}

/// What one frame shows (Swift's GlowDialReminderFrame), filled in place.
class GlowDialReminderFrame {
  double time = 0,
      value = 8,
      shear = 0,
      pool = 1,
      plug = 0,
      ember = 0,
      off = 0,
      ring = 0;
  bool tracking = false;

  /// The CTA's 0.24 s ease between its two looks, 0...1.
  double trackingShown = 0;
}
