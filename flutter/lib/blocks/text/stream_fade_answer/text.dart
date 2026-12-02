import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = StreamFadeAnswerMotion;

/// The system text face as the reference draws its stream (the 12 pt optical size at every size, no
/// tracking), with glyph advances only: kerning and ligatures off, as CoreText's raw advances are.
TextStyle streamStyle(
  double size,
  FontWeight weight,
  double lineHeight,
  Color color,
) =>
    typeStyle(
      size,
      color,
      weight: weight,
      lineHeight: lineHeight,
      family: 'CupertinoSystemText',
    ).copyWith(
      fontFeatures: const [
        ui.FontFeature.disable('kern'),
        ui.FontFeature.disable('liga'),
        ui.FontFeature.disable('calt'),
      ],
    );

/// A text wrapped and measured once: where every word sits and when it starts. A line break starts a new line.
/// The paragraph is final before anything shows, so a word never moves sideways when it appears.
class StreamFadeAnswerTextLayout {
  StreamFadeAnswerTextLayout(
    this.text, {
    required this.width,
    this.fontSize = 16,
    this.weight = FontWeight.normal,
    double? lineHeight,
    double rate = _M.wordRate,
    double seed = 0,
  }) : lineHeight = lineHeight ?? (fontSize * 1.42).roundToDouble() {
    final probe = streamStyle(
      fontSize,
      weight,
      this.lineHeight,
      const Color(0xFF000000),
    );
    final bar = textPainter('|', probe).width;
    final space = textPainter(' |', probe).width - bar;
    var line = 0;
    var travelled = 0.0;
    var wide = 0.0;
    for (final paragraph in text.split('\n')) {
      final parts = paragraph.split(' ').where((p) => p.isNotEmpty).toList();
      var x = 0.0;
      for (final part in parts) {
        final w = textPainter(part, probe).width;
        if (x > 0 && x + w > width) {
          line += 1;
          x = 0;
        }
        if (lineFirst.length <= line) lineFirst.add(words.length);
        words.add(part);
        xs.add(x);
        lineOf.add(line);
        wide = math.max(wide, x + w);
        x += w + space;
        travelled += w + space;
      }
      if (parts.isNotEmpty) line += 1;
    }
    lineCount = math.max(1, line);
    while (lineFirst.length <= lineCount) {
      lineFirst.add(words.length);
    }
    height = lineCount * this.lineHeight;
    widest = wide;
    starts = _M.wordStarts(words.length, rate: rate, seed: seed);
    frontSpeed = words.isEmpty ? 0 : travelled / words.length * rate;
    duration = (starts.isEmpty ? 0 : starts.last) + _M.wordDur;
  }

  final String text;
  final double width;
  final double fontSize;
  final FontWeight weight;
  final double lineHeight;
  final words = <String>[];
  final xs = <double>[];
  final lineOf = <int>[];
  final lineFirst = <int>[];
  late final int lineCount;
  late final double height;
  late final double widest;
  late final List<double> starts;

  /// How fast the front of the stream runs along a line, pt/s.
  late final double frontSpeed;

  /// From the first word starting to the last word having arrived, s.
  late final double duration;

  /// When the last word begins, which is where the next text on the same clock can follow.
  double get lastStart => duration - _M.wordDur;

  final _styles = <int, TextStyle>{};
  TextStyle style(Color color) => _styles[color.toARGB32()] ??= streamStyle(
    fontSize,
    weight,
    lineHeight,
    color,
  );
}

/// Room around the text for the blur and the rise.
const _pad = 12.0;
final _layerPaint = Paint();
final _maskPaint = Paint()..blendMode = BlendMode.dstIn;

void _word(
  Canvas canvas,
  StreamFadeAnswerTextLayout l,
  TextStyle style,
  int w,
  double dy,
) {
  textPainter(
    l.words[w],
    style,
  ).paint(canvas, Offset(l.xs[w], l.lineOf[w] * l.lineHeight + dy));
}

/// Draws [l] at [origin] as it stands [s] seconds after its first word started (`infinity`: all of it).
/// Arrived lines are plain text; the dozen or so words still arriving fade up from a blur and a few points
/// below, and the newest line fades toward the front of the stream.
void paintStreamText(
  Canvas canvas,
  StreamFadeAnswerTextLayout l,
  double s,
  Color color,
  Offset origin,
) {
  final n = l.starts.length;
  if (s <= 0 || n == 0) return;
  final style = l.style(color);
  canvas.save();
  canvas.translate(origin.dx, origin.dy);
  if (s >= l.duration + 0.12) {
    for (var w = 0; w < n; w++) {
      _word(canvas, l, style, w, 0);
    }
    canvas.restore();
    return;
  }
  var a = 0;
  while (a < n && s - l.starts[a] >= _M.wordDur) {
    a += 1;
  }
  var b = a;
  while (b < n && l.starts[b] < s) {
    b += 1;
  }
  final settled = a < n ? a : n;
  for (var w = 0; w < settled; w++) {
    _word(canvas, l, style, w, 0);
  }
  if (b > a) {
    final bounds = Rect.fromLTWH(
      -_pad,
      -_pad,
      l.width + _pad * 2,
      l.height + _pad * 2,
    );
    canvas.saveLayer(bounds, _layerPaint);
    for (var w = a; w < b; w++) {
      final q = (s - l.starts[w]) / _M.wordDur;
      final e = _M.easeOutCubic(q);
      final alpha = _M.easeOutQuad(q).clamp(0.0, 1.0);
      final blur = _M.wordBlur * (1 - e);
      final top = l.lineOf[w] * l.lineHeight;
      final box = Rect.fromLTWH(
        l.xs[w] - _pad,
        top - _pad,
        l.width + _pad * 2,
        l.lineHeight + _pad * 2,
      );
      canvas.saveLayer(
        box,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, alpha)
          ..imageFilter = blur > 0.05
              ? ui.ImageFilter.blur(
                  sigmaX: blur,
                  sigmaY: blur,
                  tileMode: TileMode.decal,
                )
              : null,
      );
      _word(canvas, l, style, w, _M.wordRise * (1 - e));
      canvas.restore();
    }
    // The newest line fades toward the front, which keeps running at the pace of the stream.
    final k = b - 1;
    final front = l.xs[k] + (s - l.starts[k]) * l.frontSpeed;
    final top = l.lineOf[k] * l.lineHeight;
    _maskPaint.shader = ui.Gradient.linear(
      Offset(front - _M.feather, 0),
      Offset(front + 8, 0),
      const [Color(0xFF000000), Color(0x00000000)],
    );
    canvas.drawRect(
      Rect.fromLTWH(
        -_pad,
        top,
        l.width + _pad * 2,
        l.lineHeight + _M.wordRise + 4,
      ),
      _maskPaint,
    );
    canvas.restore();
  }
  canvas.restore();
}
