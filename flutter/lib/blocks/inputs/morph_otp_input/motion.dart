import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Sizes, timings and colours, the same numbers as the Swift and Kotlin versions.
abstract final class MorphOtpInputMetrics {
  static const length = 6;

  // Cells (pt).
  static const cellMaxW = 48.0;
  static const cellH = 64.0;
  static const cellGap = 9.0;
  static const cellRadius = 15.0;
  static const border = 1.0;
  static const caretW = 2.5;
  static const caretH = 28.0;
  static const caretBreath = 1.1;
  static const caretGlow = 6.0;
  static const focusDuration = .42, focusRatio = 1.0;
  static const focusIn = .18;
  static const caretLeave = .2;
  static const activeBorder = MorphOtpInputColor(0x7cf2c5, .34);

  // Digits.
  static const digitSize = 30.0;
  static const rollFrom = 10.0;
  static const rollOut = 10.0;
  static const rollBlur = 1.2;
  static const rollInTime = .34;
  static const rollOutTime = .22;
  static const checkDelay = .28;

  // Wrong code.
  static const shakeAmplitude = 16.0;
  static const shakeFrequency = 6.5;
  static const shakeDecay = .16;
  static const shakeLength = .75;
  static const errorHold = .75;
  static const clearStagger = .03;

  // Right code.
  static const mergeTime = .46;
  static const circleTime = .38;
  static const mergedSpacing = .62;
  static const checkAt = mergeTime + circleTime - .04;
  static const checkTime = .38;
  static const burstTime = .62;
  static const ringReach = 1.8;
  static const ringLag = .14;
  static const sparks = 12;
  static const burstMax = 64.0;
  static const unmergeTime = .7;

  // autoPlay (seconds).
  static const loop = 10.0;
  static const wrongAt = .7;
  static const rightAt = 4.0;
  static const typeStep = .26;
  static const resetAt = 8.6;
  static const userHold = 4.0;
  static const resendSeconds = 30.0;

  static const easeOut = Cubic(.23, 1, .32, 1);
  static const easeInOut = Cubic(.77, 0, .175, 1);

  static const background = MorphOtpInputColor(0x0c0d10);
  static const accent = MorphOtpInputColor(0x7cf2c5);
  static const error = MorphOtpInputColor(0xff5a5f);
  static const cellFill = MorphOtpInputColor(0x16171c);
  static const cellFilled = MorphOtpInputColor(0x1d1e24);
  static const cellError = MorphOtpInputColor(0x35161a);
  static const ink = MorphOtpInputColor(0x0c0d10);
  static const digitInk = MorphOtpInputColor(0xf4f5f7);
}

double morphOtpInputClamp01(double x) => math.min(1, math.max(0, x));

/// 1 until [from], then down to 0 at 1 on a smoothstep: a fade that holds, then goes.
double morphOtpInputFadeAfter(double t, double from) {
  final k = morphOtpInputClamp01((t - from) / (1 - from));
  return 1 - k * k * (3 - 2 * k);
}

double _ease(Curve c, double t) => c.transform(morphOtpInputClamp01(t));
double morphOtpInputEaseOut(double t) => _ease(MorphOtpInputMetrics.easeOut, t);
double morphOtpInputEaseInOut(double t) =>
    _ease(MorphOtpInputMetrics.easeInOut, t);

/// An sRGB colour that mixes the way Reanimated's `interpolateColor` does: channels in a 2.2 gamma
/// linear space, rounded back to whole values, alpha mixed straight.
class MorphOtpInputColor {
  const MorphOtpInputColor(int hex, [this.a = 1])
    : r = (hex >> 16) & 0xff,
      g = (hex >> 8) & 0xff,
      b = hex & 0xff;
  const MorphOtpInputColor.raw(this.r, this.g, this.b, this.a);

  final int r, g, b;
  final double a;

  static double _channel(int x, int y, double t) {
    final lx = math.pow(x / 255, 2.2), ly = math.pow(y / 255, 2.2);
    return (math.pow(lx + (ly - lx) * t, 1 / 2.2) * 255).roundToDouble();
  }

  MorphOtpInputColor mix(MorphOtpInputColor o, double t) {
    final k = morphOtpInputClamp01(t);
    if (k == 0) return this;
    return MorphOtpInputColor.raw(
      _channel(r, o.r, k).toInt(),
      _channel(g, o.g, k).toInt(),
      _channel(b, o.b, k).toInt(),
      a + (o.a - a) * k,
    );
  }

  Color color([double opacity = 1]) => Color.fromARGB(
    (morphOtpInputClamp01(a * opacity) * 255).round(),
    r,
    g,
    b,
  );
}
