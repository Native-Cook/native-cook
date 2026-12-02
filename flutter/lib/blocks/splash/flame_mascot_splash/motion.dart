import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../../shared/paint_kit.dart';

/// One frame of the launch (Swift's `FlameMascotSplashMotion.Stage`).
class FlameStage {
  /// The flame's size in points (3000 fills the screen).
  double size = 3000;

  /// The flame's centre as a fraction of the screen height.
  double y = .5;

  /// 0...1 of the welcome page.
  double page = 0;
  double blink = 0;
  double gaze = 0;
}

/// The numbers of Ember's launch (Swift's `FlameMascotSplashMotion`), pure functions of loop time.
/// 0–1 orange rest; 1–1.8 logarithmic shrink; 1.8–3 flicker and gaze; 3–3.6 back-eased rise and
/// staggered welcome; 3.6–6.5 hold; 6.5–7 sink and fade; 7–7.8 logarithmic swell; 7.8–8 rest.
abstract final class FlameMotion {
  static const loop = 8.0;

  /// The frame shown under Reduce Motion and without autoplay.
  static const restTime = 4.5;

  static double time(double elapsed) => math.max(0.0, elapsed) % loop;

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double easeOutBack(double x) =>
      1 + 2.5 * math.pow(x - 1, 3) + 1.5 * math.pow(x - 1, 2);

  static double logLerp(double a, double b, double u) =>
      math.exp(math.log(a) + (math.log(b) - math.log(a)) * u);

  static const _blinks = [.55, 2.4, 4.8];

  /// Writes the frame at [t] into [st].
  static void stage(double t, FlameStage st) {
    st
      ..size = 3000
      ..y = .5
      ..blink = 0;
    if (t >= 1 && t < 3) {
      st.size = logLerp(3000, 150, easeInOut(segment(t, 1, 1.8)));
    } else if (t >= 3 && t < 6.5) {
      final u = easeOutBack(segment(t, 3, 3.6));
      st
        ..size = 150 + 40 * u
        ..y = .5 - .16 * u;
    } else if (t >= 6.5 && t < 7) {
      final u = easeInOut(segment(t, 6.5, 7));
      st
        ..size = 190 - 40 * u
        ..y = .34 + .16 * u;
    } else if (t >= 7) {
      st.size = logLerp(150, 3000, math.pow(segment(t, 7, 7.8), 3).toDouble());
    }
    st.page = segment(t, 3, 3.6) * (1 - segment(t, 6.5, 6.8));
    for (final at in _blinks) {
      final x = t - at;
      if (x > 0 && x < .16) st.blink = math.sin(math.pi * x / .16);
    }
    st.gaze =
        math.sin(math.pi * 2 * segment(t, 1.9, 3)) * .6 +
        math.sin(math.pi * 2 * segment(t, 4, 5.6)) * .4;
  }

  /// The flame's outline in unit space at [t], written into [p] (reset first).
  static void flamePath(double t, ui.Path p) {
    const w = math.pi * 2 / loop;
    final a = .05 * math.sin(5 * w * t);
    final b = .06 * math.sin(7 * w * t + 1.3);
    final c = .05 * math.sin(6 * w * t + 2.1);
    final sway = .04 * math.sin(4 * w * t);
    p
      ..reset()
      ..moveTo(0, .66)
      ..cubicTo(-.36, .66, -.53, .4, -.5, .1)
      ..cubicTo(-.48, -.1, -.42, -.24, -.34 + sway, -.4 + a)
      ..cubicTo(-.26, -.28, -.18, -.22, -.13, -.24)
      ..cubicTo(-.12, -.46, -.02, -.64, .08 + sway, -.82 + b)
      ..cubicTo(.12, -.62, .2, -.5, .31 + sway, -.5 + c)
      ..cubicTo(.44, -.34, .53, -.12, .5, .1)
      ..cubicTo(.53, .4, .36, .66, 0, .66)
      ..close();
  }

  /// A blurred disk's alpha profile, sampled into 129 stops (Swift's `auroraBlob`: the
  /// reference's 70 pt blur, capped by Skia at 128 px on the 3x phone). Returns the radius the
  /// profile reaches and the stops' alphas.
  static (double extent, List<double> alphas) auroraProfile(double radius) {
    const sigma = 128 / 3;
    final extent = radius + 3 * sigma;
    const samples = 256;
    final dx = 2 * radius / samples;
    final xs = List<double>.filled(samples + 1, 0);
    final weights = List<double>.filled(samples + 1, 0);
    for (var i = 0; i <= samples; i++) {
      final px = -radius + i * dx;
      final half = math.sqrt(math.max(0.0, radius * radius - px * px));
      final simpson = i == 0 || i == samples ? 1.0 : (i.isEven ? 2.0 : 4.0);
      xs[i] = px;
      weights[i] = simpson * _erf(half / (math.sqrt2 * sigma));
    }
    final alphas = List<double>.filled(129, 0);
    for (var i = 0; i < 128; i++) {
      final distance = extent * i / 128;
      var sum = 0.0;
      for (var j = 0; j <= samples; j++) {
        final q = (xs[j] - distance) / sigma;
        sum += weights[j] * math.exp(-.5 * q * q);
      }
      alphas[i] = sum * dx / (3 * math.sqrt(2 * math.pi) * sigma);
    }
    return (extent, alphas);
  }

  /// Abramowitz–Stegun 7.1.26 (error under 1.5e-7).
  static double _erf(double x) {
    final s = x < 0 ? -1.0 : 1.0;
    final ax = x.abs();
    final t = 1 / (1 + .3275911 * ax);
    final y =
        1 -
        (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t -
                        .284496736) *
                    t +
                .254829592) *
            t *
            math.exp(-ax * ax);
    return s * y;
  }
}
