import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Numbers of Kinetic Type Splash (Swift `KineticTypeSplashMetrics`).
abstract final class KineticTypeSplashMetrics {
  // Huge condensed capitals, sized so the widest word fills the width between `margin` and the edge.
  static const fontName = 'AvenirNextCondensed-Heavy';
  static const fontFallback = ['Avenir Next Condensed', 'sans-serif-condensed'];
  static const margin = 22.0;
  static const maxSize = 168.0;
  // Each line is a window as tall as a capital plus `pad` of its size above and below; letters rise
  // into it from below the baseline. Lines sit `leading` of a capital apart.
  static const pad = .12;
  static const leading = 1.2;
  // The rolling word glows like a neon tube: a copy blurred by `glowBlur` pt under it.
  static const glowBlur = 9.0;
  // Letters: each rises over `letterTime` s, `letterLag` s after the one before; lines `lineLag` apart.
  static const letterTime = .55;
  static const letterLag = .045;
  static const lineLag = .38;
  static const introEnd = 2 * lineLag + 5 * letterLag + letterTime;
  static const outEnd = 4 * letterLag + letterTime;
  static const easeOutCurve = Cubic(.16, 1, .3, 1);
  static const easeInOutCurve = Cubic(.76, 0, .24, 1);
  static double easeOut(double p) => easeOutCurve.transform(clamp(p));
  static double easeInOut(double p) => easeInOutCurve.transform(clamp(p));

  // The rolling word's columns: the first follows the reel on a lively spring, each next one
  // follows its neighbour on a stiffer one, so the letters land one after another like a slot machine.
  static const leadK = 230.0;
  static const leadC = 21.0;
  static const chainK = 420.0;
  static const chainC = 37.0;
  static const columns = 8;
  // The columns' springs are stepped at most this long (s) at a time.
  static const maxStep = .025;
  // A flick throws the reel this many seconds ahead before it snaps to a word.
  static const throwTime = .12;
  static const dragSlop = 8.0;
  static const tapMax = .4;

  // Reveal: the photo fills the last word, then the word grows from a point in its first stem
  // until the photo is the whole screen.
  static const fillTime = .5;
  static const zoomTime = 1.15;
  static const zoomMax = 70.0;
  static const finalTime = .85;
  static const exitTime = .65;

  // autoPlay script (s).
  static const loop = 9.6;
  static const introAt = .25;
  static const rollAt = [2.2, 3.1];
  static const revealAt = 3.8;
  static const pressAt = 8.3;
  static const exitAt = 8.45;
  static const userHold = 4.0;

  static const background = 0x0A0A0B;
  static const type = 0xF3EDE3;
  static const accent = 0xFF3D7F;

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double v, double a, double b) => clamp((v - a) / (b - a));

  /// Reanimated's default timing curve, ease in and out (quadratic).
  static double standard(double p) =>
      p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2).toDouble() / 2;

  static double linear(double p) => p;
}
