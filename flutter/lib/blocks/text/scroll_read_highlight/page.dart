import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ScrollReadHighlightMotion;

final readInk = rgb(0xF1ECE2);
final readDim = rgb(0xF1ECE2, .26);
final readSoft = rgb(0x9A988F);

/// One paragraph laid out once, in ink and in dim (its own painters, rebuilt when fonts change).
class ScrollReadBlock {
  ScrollReadBlock(
    this.y,
    this.height,
    this.first,
    this.last,
    this.ink,
    this.dim,
  );
  final double y;
  final double height;
  final int first;
  final int last;
  final TextPainter ink;
  final TextPainter dim;
}

TextPainter _layout(
  String text,
  double width,
  double size,
  FontWeight weight,
  double leading,
  double spacing,
  Color color,
) => TextPainter(
  text: TextSpan(
    text: text,
    style: TextStyle(
      fontFamily: 'CupertinoSystemText',
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      height: leading / size,
      leadingDistribution: TextLeadingDistribution.even,
      // Swift sets glyphs by their advances: no kerning, no ligatures.
      fontFeatures: const [
        ui.FontFeature.disable('kern'),
        ui.FontFeature.disable('liga'),
      ],
    ),
  ),
  textDirection: TextDirection.ltr,
  textScaler: TextScaler.noScaling,
)..layout(maxWidth: width);

/// The article laid out once (Swift's `ScrollReadHighlightPage`): the head (title, byline, drawn cover), each
/// paragraph and a table of every word and line, in article coordinates.
class ScrollReadHighlightPage {
  ScrollReadHighlightPage({
    required String titleText,
    required String bylineText,
    required List<String> paragraphs,
    required this.x,
    required this.width,
    required double bodySize,
    required double bodyLeading,
  }) {
    final titleSize = bodySize >= 19 ? 34.0 : 30.0;
    title = _layout(
      titleText,
      width,
      titleSize,
      FontWeight.w700,
      titleSize * 1.12,
      -0.5,
      readInk,
    );
    byline = _layout(bylineText, width, 15, FontWeight.w500, 20, 0, readSoft);
    titleY = 16;
    bylineY = titleY + title.height + 8;
    coverY = bylineY + 20 + 18;
    coverHeight = (math.min(width * 0.5, 210) + 0.5).floorToDouble();
    headHeight = coverY + coverHeight + 24;

    var y = headHeight;
    for (final text in paragraphs) {
      final ink = _layout(
        text,
        width,
        bodySize,
        FontWeight.w400,
        bodyLeading,
        -0.1,
        readInk,
      );
      final dim = _layout(
        text,
        width,
        bodySize,
        FontWeight.w400,
        bodyLeading,
        -0.1,
        readDim,
      );
      final first = wordX.length;
      var rowTop = double.negativeInfinity;
      final chars = text.codeUnits;
      var k = 0;
      while (k < chars.length) {
        if (chars[k] == 32) {
          k++;
          continue;
        }
        var end = k;
        while (end < chars.length && chars[end] != 32) {
          end++;
        }
        final boxes = ink.getBoxesForSelection(
          TextSelection(baseOffset: k, extentOffset: end),
        );
        if (boxes.isNotEmpty) {
          // The word's first rect, as Skia's getRectsForRange(...)[0]; a line is `bodyLeading` tall.
          final box = boxes.first;
          final line = ((box.top + box.bottom) / 2 / bodyLeading).floor();
          final top = y + line * bodyLeading;
          if ((top - rowTop).abs() > 2) {
            rowTop = top;
            lineTop.add(top);
            lineHeight.add(bodyLeading);
            lineFirst.add(wordX.length);
            lineCount.add(0);
          }
          lineCount[lineCount.length - 1]++;
          wordX.add(x + box.left);
          wordY.add(top);
          wordW.add(box.right - box.left);
          wordH.add(bodyLeading);
        }
        k = end;
      }
      blocks.add(
        ScrollReadBlock(y, ink.height, first, wordX.length - 1, ink, dim),
      );
      y += ink.height + (bodyLeading * 0.62 + 0.5).floorToDouble();
    }
    height = y + 40;
    wordCount = wordX.length;
    firstBodyTop = lineTop.isEmpty ? headHeight : lineTop.first;
    lastBottom = lineTop.isEmpty ? y : lineTop.last + lineHeight.last;
  }

  final double x;
  final double width;
  late final TextPainter title, byline;
  late final double titleY,
      bylineY,
      coverY,
      coverHeight,
      headHeight,
      height,
      firstBodyTop,
      lastBottom;
  late final int wordCount;
  final blocks = <ScrollReadBlock>[];
  final wordX = <double>[],
      wordY = <double>[],
      wordW = <double>[],
      wordH = <double>[];
  final lineTop = <double>[], lineHeight = <double>[];
  final lineFirst = <int>[], lineCount = <int>[];

  /// The reading front in words (fractional), from the article's y of the reading line.
  double frontAt(double y) {
    final line = _M.lineAt(y, lineTop);
    if (line < 0) return 0;
    final along = math.min(
      math.max((y - lineTop[line]) / lineHeight[line], 0.0),
      1.0,
    );
    return lineFirst[line] + along * lineCount[line];
  }

  // The cover: a dusk over water, drawn.

  static Path _hill(
    double x,
    double y,
    double w,
    double h,
    double a,
    double b,
  ) => Path()
    ..moveTo(x, y + h)
    ..lineTo(x, y + h * a)
    ..cubicTo(
      x + w * 0.28,
      y + h * (a - 0.2),
      x + w * 0.52,
      y + h * (b + 0.16),
      x + w,
      y + h * b,
    )
    ..lineTo(x + w, y + h)
    ..close();

  ui.Picture? _cover;

  void drawCover(Canvas canvas) {
    canvas.drawPicture(_cover ??= _recordCover());
  }

  ui.Picture _recordCover() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final y = coverY, w = width, h = coverHeight;
    final rect = Rect.fromLTWH(x, y, w, h);
    c.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)));
    c.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x, y),
          Offset(x, y + h),
          [rgb(0x2B3346), rgb(0xB0705A), rgb(0xEDB27C)],
          [0, 0.56, 1],
        ),
    );
    c.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(x + w * 0.66, y + h * 0.56),
          h * 0.5,
          [
            const Color.fromRGBO(255, 221, 170, 0.95),
            const Color.fromRGBO(244, 190, 130, 0),
          ],
          [0.08, 1],
        ),
    );
    c.drawPath(
      _hill(x, y + h * 0.4, w, h * 0.3, 0.72, 0.38),
      Paint()..color = rgb(0x3A3A48),
    );
    c.drawPath(
      _hill(x, y + h * 0.52, w * 0.62, h * 0.2, 0.3, 1),
      Paint()..color = rgb(0x262A35),
    );
    c.drawRect(
      Rect.fromLTWH(x, y + h * 0.7, w, h * 0.3),
      Paint()..color = rgb(0x20262E),
    );
    final glint = Paint()..color = const Color.fromRGBO(247, 201, 150, 0.3);
    for (var i = 0; i < 6; i++) {
      final seed = (math.sin(i * 12.9898) * 43758.5453).abs().remainder(1.0);
      final spread = (i + 1) * 3.4;
      final gw = 10 + i * 5 + seed * 10;
      final r = Rect.fromLTWH(
        x + w * 0.66 - gw / 2 + (seed - 0.5) * spread * 2,
        y + h * 0.74 + i * h * 0.042,
        gw,
        1.2,
      );
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(1)), glint);
    }
    return recorder.endRecording();
  }

  void dispose() {
    title.dispose();
    byline.dispose();
    for (final b in blocks) {
      b.ink.dispose();
      b.dim.dispose();
    }
    _cover?.dispose();
  }
}
