import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// One line's share of a phrase: left and right edge and baseline, in screen points.
class ScribbleBand {
  const ScribbleBand(this.x0, this.x1, this.base);
  final double x0;
  final double x1;
  final double base;
}

/// The paragraph laid out once with its own `TextPainter`, and every word measured, so the marks sit on
/// real text (Swift's `ScribbleEmphasisNotesPage`, CoreText there). The painter is owned here, not taken
/// from paint_kit's cache, and the page is rebuilt when system fonts change.
class ScribbleEmphasisNotesPage {
  ScribbleEmphasisNotesPage({
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.fontSize,
    required double lineHeight,
    required Color color,
  }) : painter = TextPainter(
         text: TextSpan(
           text: text,
           style: TextStyle(
             fontFamily: 'CupertinoSystemText',
             fontSize: fontSize,
             color: color,
             letterSpacing: -0.15,
             height: lineHeight / fontSize,
             leadingDistribution: TextLeadingDistribution.even,
           ),
         ),
         textDirection: TextDirection.ltr,
         textScaler: TextScaler.noScaling,
       ) {
    painter.layout(maxWidth: width);
    final metrics = painter.computeLineMetrics();
    height = metrics.length * lineHeight;
    lineBase = [for (final m in metrics) y + m.baseline];
    lineLeft = List.filled(metrics.length, double.infinity);
    lineRight = List.filled(metrics.length, double.negativeInfinity);
    _lineHeight = lineHeight;

    // Words (runs without spaces) and sentences (a word ending in . ! or ? closes one).
    final chars = text.codeUnits;
    var sentence = 0;
    var i = 0;
    while (i < chars.length) {
      if (chars[i] == 32) {
        i++;
        continue;
      }
      var j = i;
      while (j < chars.length && chars[j] != 32) {
        j++;
      }
      final box = _span(i, j);
      if (box != null) {
        final line = _lineOf(box.top + box.height / 2);
        final index = wordX.length;
        wordX.add(x + box.left);
        wordW.add(box.width);
        wordLine.add(line);
        wordSentence.add(sentence);
        lineLeft[line] = math.min(lineLeft[line], x + box.left);
        lineRight[line] = math.max(lineRight[line], x + box.right);
        final end = chars[j - 1];
        if (end == 46 || end == 33 || end == 63) {
          sentenceLast.add(index);
          sentence++;
          sentenceFirst.add(index + 1);
        }
      }
      i = j;
    }
    if (sentenceLast.length < sentenceFirst.length)
      sentenceLast.add(wordX.length - 1);
    if (sentenceFirst.isNotEmpty && sentenceFirst.last >= wordX.length) {
      sentenceFirst.removeLast();
      sentenceLast.removeRange(sentenceFirst.length, sentenceLast.length);
    }
    for (var n = 0; n < metrics.length; n++) {
      if (!lineLeft[n].isFinite) {
        lineLeft[n] = x;
        lineRight[n] = x + metrics[n].width;
      }
    }
  }

  final String text;
  final double x;
  final double y;
  final double width;
  final double fontSize;
  final TextPainter painter;
  late final double height;
  late final double _lineHeight;

  final wordX = <double>[];
  final wordW = <double>[];
  final wordLine = <int>[];
  final wordSentence = <int>[];
  final sentenceFirst = <int>[0];
  final sentenceLast = <int>[];
  late final List<double> lineBase;
  late final List<double> lineLeft;
  late final List<double> lineRight;

  int _lineOf(double midY) =>
      (midY / _lineHeight).floor().clamp(0, lineBase.length - 1);

  /// The union of a one-line range's boxes, in the painter's coordinates.
  Rect? _span(int a, int b) {
    Rect? out;
    for (final box in painter.getBoxesForSelection(
      TextSelection(baseOffset: a, extentOffset: b),
    )) {
      final r = box.toRect();
      out = out == null ? r : out.expandToInclude(r);
    }
    return out;
  }

  /// The bands (one per line) a character range covers.
  List<ScribbleBand> bands(int start, int end) {
    final left = List.filled(lineBase.length, double.infinity);
    final right = List.filled(lineBase.length, double.negativeInfinity);
    for (final box in painter.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
    )) {
      final line = _lineOf((box.top + box.bottom) / 2);
      left[line] = math.min(left[line], box.left);
      right[line] = math.max(right[line], box.right);
    }
    return [
      for (var n = 0; n < lineBase.length; n++)
        if (left[n].isFinite && right[n] - left[n] >= 0.5)
          ScribbleBand(x + left[n], x + right[n], lineBase[n]),
    ];
  }

  List<ScribbleBand> bandsOf(String phrase) {
    final found = text.indexOf(phrase);
    final start = found < 0 ? 0 : found;
    return bands(start, start + phrase.length);
  }

  /// The bands words a…b cover, from the measured words and lines.
  List<ScribbleBand> wordBands(int a, int b) {
    if (a < 0 || b < 0 || a >= wordLine.length || b >= wordLine.length)
      return const [];
    final first = wordLine[a], last = wordLine[b];
    if (first > last) return const [];
    return [
      for (var line = first; line <= last; line++)
        ScribbleBand(
          line == first ? wordX[a] : lineLeft[line],
          line == last ? wordX[b] + wordW[b] : lineRight[line],
          lineBase[line],
        ),
    ];
  }

  /// The word under a point, or the nearest one on the nearest line.
  int wordAt(double px, double py) {
    var line = 0;
    var near = double.infinity;
    for (var i = 0; i < lineBase.length; i++) {
      final d = (lineBase[i] - fontSize * 0.32 - py).abs();
      if (d < near) {
        near = d;
        line = i;
      }
    }
    var word = -1;
    near = double.infinity;
    for (var i = 0; i < wordX.length; i++) {
      if (wordLine[i] != line) continue;
      final d = px < wordX[i]
          ? wordX[i] - px
          : (px > wordX[i] + wordW[i] ? px - wordX[i] - wordW[i] : 0.0);
      if (d < near) {
        near = d;
        word = i;
      }
    }
    return word;
  }

  void paint(Canvas canvas) => painter.paint(canvas, Offset(x, y));

  void dispose() => painter.dispose();
}
