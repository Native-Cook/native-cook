import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'theme.dart';

/// A text line's box: font size and line height (pt), the box's top and its baseline inside it.
typedef PpiLineBox = ({
  double fontSize,
  double lineHeight,
  double top,
  double baselineInside,
});

/// A chip's own layout, pt, chip-local: size, the pin emoji's centre x and the label's left x.
typedef PpiChipSize = ({
  double width,
  double height,
  double pinCenterX,
  double labelX,
});

TextStyle ppiText(
  double size,
  Color color, {
  double tracking = 0,
  bool extra = false,
}) => TextStyle(
  fontFamily: extra ? PpiTheme.extraFont : PpiTheme.textFont,
  fontSize: size,
  color: color,
  letterSpacing: tracking,
);

/// `PastePlacesImportLayout.swift`: reference pixels to points. The view starts below the status bar
/// and runs to the screen's bottom edge; reference y 186 px (the status bar) is its top.
class PpiLayout {
  PpiLayout(Size view)
    : unit = view.width / PpiTheme.referenceWidth,
      pointScale = view.width / PpiTheme.referencePoints,
      size = Size(
        view.width,
        view.height >
                (2622 - PpiTheme.referenceInset) *
                    view.width /
                    PpiTheme.referenceWidth
            ? view.height
            : (2622 - PpiTheme.referenceInset) *
                  view.width /
                  PpiTheme.referenceWidth,
      ) {
    deltaY = -PpiTheme.referenceInset * unit;
    _measure();
  }

  final Size size;
  final double unit;
  final double pointScale;
  late final double deltaY;

  late final List<Rect> noteWords;
  late final List<double> notePrefixes;
  late final List<double> noteSuffixes;
  late final List<PpiChipSize> chips;

  double px(double v) => v * unit;
  double y(double v) => v * unit + deltaY;

  PpiLineBox lineBox(
    double size,
    double baseline, {
    double ascent = PpiTheme.anybodyAscent,
    double descent = PpiTheme.anybodyDescent,
  }) {
    final fontSize = size * pointScale;
    final lineHeight = (fontSize * 1.4).roundToDouble();
    final inset = (lineHeight - (ascent + descent) * fontSize) / 2;
    final baselineInside = inset + ascent * fontSize;
    return (
      fontSize: fontSize,
      lineHeight: lineHeight,
      top: y(baseline) - baselineInside,
      baselineInside: baselineInside,
    );
  }

  Rect get cardRect => Rect.fromLTWH(
    px(PpiTheme.card.x),
    y(PpiTheme.card.y),
    px(PpiTheme.card.width),
    px(PpiTheme.card.height),
  );

  static double width(String text, TextStyle style) =>
      text.isEmpty ? 0 : textPainter(text, style).width;

  void _measure() {
    final note = ppiText(PpiTheme.noteSize * pointScale, PpiTheme.noteInk);
    final words = <Rect>[];
    for (var i = 0; i < PpiTheme.noteLines.length; i++) {
      final line = PpiTheme.noteLines[i];
      final box = lineBox(
        PpiTheme.noteSize,
        PpiTheme.noteFirstBaseline + i * PpiTheme.notePitch,
      );
      words.add(
        Rect.fromLTWH(
          px(PpiTheme.noteLeft) + width(line.prefix, note),
          box.top,
          width(line.place, note),
          box.lineHeight,
        ),
      );
    }
    noteWords = words;
    notePrefixes = [for (final l in PpiTheme.noteLines) width(l.prefix, note)];
    noteSuffixes = [for (final l in PpiTheme.noteLines) width(l.suffix, note)];

    final label = ppiText(PpiTheme.chipSize * pointScale, PpiTheme.ink);
    final pinWidth = width(
      PpiTheme.pin.text,
      pinStyle(PpiTheme.chipPinSize * pointScale),
    );
    final labelX =
        px(PpiTheme.chipPadLeft) + pinWidth + px(PpiTheme.chipPinGap);
    chips = [
      for (final l in PpiTheme.noteLines.skip(1))
        (
          width: labelX + width(l.place, label) + px(PpiTheme.chipPadRight),
          height: px(PpiTheme.chipHeight),
          pinCenterX: px(PpiTheme.chipPadLeft) + pinWidth / 2,
          labelX: labelX,
        ),
    ];
  }

  /// The pin emoji in the system font.
  static TextStyle pinStyle(double size) =>
      typeStyle(size, const Color(0xFF000000));
}
