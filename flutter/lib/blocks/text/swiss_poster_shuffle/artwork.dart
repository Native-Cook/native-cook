import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// Helvetica Neue as the Swift version names it (`HelveticaNeue-Medium` / `HelveticaNeue`).
const swissFamily = 'Helvetica Neue';
const _fallback = ['HelveticaNeue', '.SF UI Text', 'Roboto', 'Arial'];

TextStyle swissStyle(
  double size,
  Color color, {
  required bool medium,
  double? lineHeight,
  double tracking = 0,
}) => typeStyle(
  size,
  color,
  weight: medium ? FontWeight.w500 : FontWeight.w400,
  lineHeight: lineHeight,
  kerning: tracking,
  family: swissFamily,
).copyWith(fontFamilyFallback: _fallback);

class _Panel {
  const _Panel(this.bg, this.fg, this.word, this.turn, this.size, this.end);
  final int bg, fg;
  final String word;
  final double turn, size;

  /// The text sits at the panel's (turned) bottom edge instead of its top.
  final bool end;
}

/// The two strips of six panels: each repeats its first two panels at the end, and the right one
/// is reversed. Recorded once per panel size as pictures.
class SwissPosterStrips {
  SwissPosterStrips._(this.width, this.height, this.left, this.right);
  final double width, height;
  final List<ui.Picture> left, right;

  static const _left = [
    _Panel(0x0B0B0B, 0xF6F5F0, 'Typo', 0, 76, true),
    _Panel(0xF6F5F0, 0x0B0B0B, 'Week', -90, 80, true),
    _Panel(0xE8261C, 0xF6F5F0, 'Seminar', 90, 60, false),
    _Panel(0x0B0B0B, 0xF6F5F0, '2026', 180, 74, true),
  ];
  static const _right = [
    _Panel(0xF6F5F0, 0x0B0B0B, 'in\nMotion', 0, 46, false),
    _Panel(0xE8261C, 0xF6F5F0, 'Monday\n13:30–16:30\nRoom H4.07', 0, 19, false),
    _Panel(0x0B0B0B, 0xF6F5F0, 'Typo', 90, 76, true),
    _Panel(0xF6F5F0, 0x0B0B0B, 'Week', 180, 76, false),
  ];

  static SwissPosterStrips make(double width, double height) {
    final l = [for (final p in _left) _record(p, width, height)];
    final r = [for (final p in _right) _record(p, width, height)];
    return SwissPosterStrips._(width, height, [
      ...l,
      l[0],
      l[1],
    ], [...r, r[0], r[1]].reversed.toList());
  }

  void dispose() {
    for (final p in {...left, ...right}) {
      p.dispose();
    }
  }

  static ui.Picture _record(_Panel p, double width, double height) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = rgb(p.bg),
    );
    final sideways = p.turn.abs() == 90;
    final w = sideways ? height : width;
    final h = sideways ? width : height;
    final large = p.size > 30;
    final lineHeight = p.size * (large ? .95 : 1.2);
    final tracking = large ? -p.size * .04 : 0.0;
    final lines = p.word.split('\n').length;
    final room = w - 20;

    TextPainter layout(double size) => TextPainter(
      text: TextSpan(
        text: p.word,
        style: swissStyle(
          size,
          rgb(p.fg),
          medium: true,
          lineHeight: lineHeight,
          tracking: tracking,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();

    // Fit only when a line would not fit, keeping the line height and tracking (as Swift does).
    var painter = layout(p.size);
    if (painter.width > room + .01) {
      var lower = .02, upper = 1.0;
      for (var i = 0; i < 10; i++) {
        final ratio = (lower + upper) / 2;
        final probe = layout(math.max(4, p.size * ratio));
        if (probe.width <= room + .01) {
          lower = ratio;
        } else {
          upper = ratio;
        }
        probe.dispose();
      }
      painter.dispose();
      painter = layout(math.max(4, p.size * lower));
    }
    final textHeight = (lines * lineHeight * 3).ceilToDouble() / 3;
    canvas
      ..translate(width / 2, height / 2)
      ..rotate(p.turn * math.pi / 180);
    painter.paint(
      canvas,
      Offset(-w / 2 + 10, p.end ? h / 2 - 10 - textHeight : -h / 2 + 10),
    );
    painter.dispose();
    return recorder.endRecording();
  }
}
