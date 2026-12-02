import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// Named numbers and pure functions of loop time for Blur Edge Type-In (Swift's
/// `BlurEdgeTypeInMotion`).
abstract final class BlurEdgeMotion {
  static const loop = 8.0;

  /// Characters behind the front that are still blurred.
  static const edge = 4.0;
  static const typeStart = .5;
  static const typeEnd = 3.4;
  static const eraseStart = 6.4;
  static const eraseEnd = 7.6;
  static const pulse = 1.0;
  static const caretFade = .08;

  /// Points of drag per character.
  static const dragStep = 8.0;
  static const userHold = 2.0;
  static const settle = .9;

  /// In ems of the headline size.
  static const maxBlur = .16;
  static const maxShift = .3;

  /// SwiftUI's `.easeOut` and `.easeInOut`.
  static const easeOut = Cubic(0, 0, .58, 1);
  static const easeInOut = Cubic(.42, 0, .58, 1);

  /// The front [t] seconds into the loop, for a headline whose last front is [full].
  static double front(double t, double full) {
    if (t < eraseStart) {
      return full * clamp01((t - typeStart) / (typeEnd - typeStart));
    }
    return full * (1 - clamp01((t - eraseStart) / (eraseEnd - eraseStart)));
  }

  /// The caret's opacity [t] seconds into the loop.
  static double caret(double t) {
    if (t > typeEnd && t < eraseStart) {
      return .55 + .45 * math.cos(2 * math.pi * (t - typeEnd) / pulse);
    }
    if (t < typeStart || t > eraseEnd) {
      final r = t > eraseEnd ? t - eraseEnd : t + loop - eraseEnd;
      return .55 +
          .45 * math.cos(2 * math.pi * r / (loop - eraseEnd + typeStart));
    }
    return 1;
  }
}

/// Swift's `Tween`: a number easing to a target, sampled at any time of the block's clock.
class BlurEdgeTween {
  BlurEdgeTween(double value) : _from = value, _to = value;

  double _from, _to, _start = 0, _duration = 0;
  Curve _curve = Curves.linear;

  double value(double at) {
    if (_duration <= 0) return _to;
    return _from + (_to - _from) * ease(_curve, (at - _start) / _duration);
  }

  bool active(double at) => _duration > 0 && at - _start < _duration;

  void set(double value) {
    _from = _to = value;
    _duration = 0;
  }

  void retarget(double target, double at, double duration, Curve curve) {
    _from = value(at);
    _to = target;
    _start = at;
    _duration = duration;
    _curve = curve;
  }
}

/// One character of the headline: its pen x on its line, advance, line and index.
typedef BlurEdgeGlyph = ({
  String character,
  double x,
  double advance,
  int line,
  int index,
});

/// The headline set at the size that makes its widest line span the width (at most 104 pt).
class BlurEdgeLayout {
  BlurEdgeLayout(List<String> lines, double width, double limit)
    : lineCount = lines.length {
    var widest = 1.0;
    for (final line in lines) {
      widest = math.max(widest, _painter(line, 100).width);
    }
    size = math.min(limit, (100 * width / widest).floorToDouble());
    for (var row = 0; row < lines.length; row++) {
      final text = lines[row];
      final painter = _painter(text, size);
      final lineWidth = painter.width;
      for (var i = 0; i < text.length; i++) {
        final x = painter
            .getOffsetForCaret(TextPosition(offset: i), Rect.zero)
            .dx;
        final next = i + 1 < text.length
            ? painter
                  .getOffsetForCaret(TextPosition(offset: i + 1), Rect.zero)
                  .dx
            : lineWidth;
        glyphs.add((
          character: text[i],
          x: x,
          advance: next - x,
          line: row,
          index: glyphs.length,
        ));
      }
      if (row < lines.length - 1) {
        glyphs.add((
          character: '',
          x: lineWidth,
          advance: 0,
          line: row,
          index: glyphs.length,
        ));
      }
      painter.dispose();
    }
  }

  static const family = 'BlurEdgeTypeInBebasNeueRegular';

  static TextStyle style(double size, Color color) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: color,
    fontFeatures: const [FontFeature.disable('liga')],
  );

  static TextPainter _painter(String text, double size) => TextPainter(
    text: TextSpan(text: text, style: style(size, const Color(0xFFFFFFFF))),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  late final double size;
  final glyphs = <BlurEdgeGlyph>[];
  final int lineCount;

  /// Distance between baselines, and from the caps' top to the first baseline.
  double get step => size * .86;
  double get cap => size * .7;
  double get height => cap + (lineCount - 1) * step;
  double get full => glyphs.length + BlurEdgeMotion.edge;

  /// Where the front [f] is: the line it is on and its x.
  (int, double) caret(double f) {
    if (glyphs.isEmpty) return (0, 0);
    final k = math.min(glyphs.length - 1, math.max(0, f.floor()));
    final g = glyphs[k];
    final frac = clamp01(f - k);
    return (g.line, g.x + frac * g.advance);
  }

  /// How many words are complete with the front at [f].
  int words(double f) {
    var n = 0;
    for (final g in glyphs) {
      if ((g.character == ' ' ||
              g.character.isEmpty ||
              g.index == glyphs.length - 1) &&
          g.index < f - BlurEdgeMotion.edge + 1) {
        n++;
      }
    }
    return n;
  }
}
