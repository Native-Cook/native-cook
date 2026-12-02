import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

// The small drawing and motion vocabulary every painted block needs. Top-level functions, no state
// but the text cache.

/// `rgb(0xRRGGBB)` or `rgb(0xRRGGBB, .4)`: the colour notation of the React Native and Swift sources.
Color rgb(int hex, [double alpha = 1]) => Color(hex & 0xFFFFFF | (alpha.clamp(0.0, 1.0) * 255).round() << 24);

/// SwiftUI's `.opacity()` / `.blur(radius:)` on a group: [draw] as one layer at [opacity], out of
/// focus by [blur]. The layer is only paid for while 0 < opacity < 1 or blurred; at 0 nothing is drawn.
void paintGroup(Canvas canvas, Rect bounds, double opacity, void Function() draw, {double blur = 0}) {
  if (opacity <= .001) return;
  final layered = opacity < .999 || blur > .01;
  if (layered) {
    final paint = Paint()..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    if (blur > .01) paint.imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal);
    canvas.saveLayer(bounds.inflate(blur * 3), paint);
  }
  draw();
  if (layered) canvas.restore();
}

/// `.scaleEffect` / `.rotationEffect` (radians) about [center] around [draw].
void paintAbout(Canvas canvas, Offset center, void Function() draw, {double scale = 1, double rotation = 0}) {
  canvas
    ..save()
    ..translate(center.dx, center.dy);
  if (rotation != 0) canvas.rotate(rotation);
  if (scale != 1) canvas.scale(scale);
  canvas.translate(-center.dx, -center.dy);
  draw();
  canvas.restore();
}

// MARK: text

/// The system font as iOS picks it: Display from 20 pt, Text below (other platforms fall back).
String systemFamily(double size) => size >= 20 ? 'CupertinoSystemDisplay' : 'CupertinoSystemText';

/// A text style with React Native's / SwiftUI's exact line height ([lineHeight] in points, centred
/// leading). [kerning] is in points; [family] null means the system font. Scale [size] yourself.
TextStyle typeStyle(
  double size,
  Color color, {
  FontWeight? weight,
  double? lineHeight,
  double kerning = 0,
  String? family,
  bool tabular = false,
}) => TextStyle(
  fontFamily: family ?? systemFamily(size),
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: kerning,
  height: lineHeight == null ? null : lineHeight / size,
  leadingDistribution: TextLeadingDistribution.even,
  fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
);

final _painters = <Object, TextPainter>{};
bool _watchingFonts = false;

/// A laid-out `TextPainter`, cached by text + style + box. With [width] the text wraps in exactly
/// that width (use `align: TextAlign.center` to centre lines). The user's text size is not applied.
TextPainter textPainter(
  String text,
  TextStyle style, {
  double? width,
  TextAlign align = TextAlign.left,
  int? maxLines,
}) {
  if (!_watchingFonts) {
    _watchingFonts = true;
    // A font that arrives later (a test's FontLoader, a block's own files) changes every measure.
    PaintingBinding.instance.systemFonts.addListener(clearTextPainters);
  }
  if (_painters.length > 600) clearTextPainters();
  return _painters[(text, style, width, align, maxLines)] ??= TextPainter(
    text: TextSpan(text: text, style: style),
    textAlign: align,
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    maxLines: maxLines,
    ellipsis: maxLines == null ? null : '…',
  )..layout(minWidth: width ?? 0, maxWidth: width ?? double.infinity);
}

/// Drops every cached painter (the cache does this itself when fonts change or it grows large).
void clearTextPainters() {
  for (final painter in _painters.values) {
    painter.dispose();
  }
  _painters.clear();
}

/// Draws [painter] with its first baseline at [baseline] and its [anchor] (0 left, .5 centre,
/// 1 right) at [x]: how a type sheet (anchor x, baseline) places text.
void paintBaseline(Canvas canvas, TextPainter painter, double x, double baseline, {double anchor = 0}) {
  final ascent = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  painter.paint(canvas, Offset(x - anchor * painter.width, baseline - ascent));
}

// MARK: eases

double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

/// The progress of [t] through [start]...[end], clamped to 0...1.
double segment(double t, double start, double end) => clamp01((t - start) / (end - start));

/// Hermite 3x² − 2x³ of the clamped value.
double smoothstep(double x) {
  final c = clamp01(x);
  return c * c * (3 - 2 * c);
}

/// The strong ease-out of entrances (`cubic-bezier(.23, 1, .32, 1)`).
const easeOutStrong = Cubic(.23, 1, .32, 1);

/// `UnitCurve.bezier` / `timingCurve` / `Easing.bezier`: `ease(const Cubic(a, b, c, d), t)`.
/// Clamps first, because `Curve.transform` asserts 0...1.
double ease(Curve curve, double t) => curve.transform(clamp01(t));

/// Piecewise-linear samples (Reanimated's `interpolate` with clamp, a measured curve).
double interpolate(double x, List<double> input, List<double> output) {
  if (x <= input.first) return output.first;
  final last = input.length - 1;
  if (x >= input[last]) return output[last];
  var upper = 1;
  while (upper < last && x > input[upper]) {
    upper++;
  }
  final span = input[upper] - input[upper - 1];
  final fraction = span == 0 ? 0.0 : (x - input[upper - 1]) / span;
  return output[upper - 1] + (output[upper] - output[upper - 1]) * fraction;
}

// MARK: springs

/// Stiffness (mass 1) of SwiftUI's `.spring(response:dampingFraction:)`; the damping fraction is
/// [spring]'s `damping`.
double springStiffness(double response) => math.pow(2 * math.pi / response, 2).toDouble();

/// Closed form of a mass-1 spring [time] seconds after it left [from] for [target] with
/// [velocity] (units per second): no per-frame state, so tests and pauses cannot disturb it.
/// [damping] is the ratio (< 1 bounces, 1 critical, > 1 creeps).
double spring(
  double from,
  double target,
  double time, {
  double velocity = 0,
  required double stiffness,
  double damping = 1,
}) {
  if (time <= 0) return from;
  final w0 = math.sqrt(stiffness), x0 = from - target;
  if (damping < 1) {
    final w1 = w0 * math.sqrt(1 - damping * damping);
    final b = (velocity + damping * w0 * x0) / w1;
    return target + math.exp(-damping * w0 * time) * (x0 * math.cos(w1 * time) + b * math.sin(w1 * time));
  }
  if (damping == 1) return target + math.exp(-w0 * time) * (x0 + (velocity + w0 * x0) * time);
  final root = w0 * math.sqrt(damping * damping - 1);
  final r1 = -damping * w0 + root, r2 = -damping * w0 - root;
  final a = (velocity - r2 * x0) / (r1 - r2);
  return target + a * math.exp(r1 * time) + (x0 - a) * math.exp(r2 * time);
}

/// Seconds after which a spring's envelope is within [epsilon] of its start distance: when to
/// stop asking for frames and take the target as reached.
double springSettleTime({required double stiffness, double damping = 1, double epsilon = .001}) {
  final w0 = math.sqrt(stiffness);
  final rate = damping <= 1 ? damping * w0 : w0 * (damping - math.sqrt(damping * damping - 1));
  return -math.log(epsilon) / rate;
}

// MARK: seeded noise

/// A fixed pseudo-random number in 0..<1 for ([seed], [index]): the same on every run and
/// platform, for star fields, confetti and jitter. Never `Random()` in a loop that must close.
double hash01(int seed, [int index = 0]) {
  var h = (seed * 0x9E3779B1 + index * 0x85EBCA6B + 0x165667B1) & 0xFFFFFFFF;
  h = ((h ^ (h >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF;
  h = ((h ^ (h >> 12)) * 0x297A2D39) & 0xFFFFFFFF;
  h ^= h >> 15;
  return h / 4294967296.0;
}

/// [hash01] spread over [lower]..<[upper].
double hashRange(int seed, int index, double lower, double upper) => lower + (upper - lower) * hash01(seed, index);
