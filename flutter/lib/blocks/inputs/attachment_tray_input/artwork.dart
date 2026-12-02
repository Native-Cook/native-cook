import 'dart:ui';

import '../../../shared/paint_kit.dart';

/// Swift's `Glyph` outlines (20 pt boxes for the toolbar, 18 pt for file icons, 12 pt for the cross
/// and the spark), parsed once.
abstract final class TrayGlyphs {
  static final note = parse(
    'M 16.4 9.4 L 16.4 13.4 C 16.4 15.06 15.06 16.4 13.4 16.4 L 6.6 16.4 C 4.94 16.4 3.6 15.06 3.6 13.4 L 3.6 6.6 C 3.6 4.94 4.94 3.6 6.6 3.6 L 10.6 3.6 M 15.2 2.4 L 15.2 7.2 M 12.8 4.8 L 17.6 4.8',
  );
  static final wand = parse(
    'M 4 16 L 11.4 8.6 M 14.4 2.2 C 14.4 4.58 15.42 5.6 17.8 5.6 C 15.42 5.6 14.4 6.62 14.4 9 C 14.4 6.62 13.38 5.6 11 5.6 C 13.38 5.6 14.4 4.58 14.4 2.2 Z M 7.2 4.6 L 7.21 4.6 M 15.8 12.4 L 15.81 12.4',
  );
  static final lasso = dashed(
    parse(
      'M 16.4 10 C 16.4 13.53 13.53 16.4 10 16.4 C 6.47 16.4 3.6 13.53 3.6 10 C 3.6 6.47 6.47 3.6 10 3.6 C 13.53 3.6 16.4 6.47 16.4 10 Z',
    ),
  );
  static final marquee = dashed(
    parse(
      'M 10.2 3.8 L 6.2 3.8 C 4.87 3.8 3.8 4.87 3.8 6.2 L 3.8 10.2 M 3.8 13.2 C 3.8 14.53 4.87 15.6 6.2 15.6 L 8.4 15.6 M 13.2 3.8 C 14.53 3.8 15.6 4.87 15.6 6.2 L 15.6 8.4',
    ),
  );
  static final cursor = parse('M 10.2 10.2 L 17.2 12.6 L 14 14 L 12.6 17.2 Z');
  static final mark = parse(
    'M 12.2 10 C 12.2 12.54 10.14 14.6 7.6 14.6 C 5.06 14.6 3 12.54 3 10 C 3 7.46 5.06 5.4 7.6 5.4 C 10.14 5.4 12.2 7.46 12.2 10 Z M 17 10 C 17 12.54 14.94 14.6 12.4 14.6 C 9.86 14.6 7.8 12.54 7.8 10 C 7.8 7.46 9.86 5.4 12.4 5.4 C 14.94 5.4 17 7.46 17 10 Z',
  );
  static final arrow = parse('M 10 15.2 L 10 5 M 5.8 9.2 L 10 5 L 14.2 9.2');
  static final cross = parse('M 3.2 3.2 L 8.8 8.8 M 8.8 3.2 L 3.2 8.8');
  static final spark = parse(
    'M 5 2.8 C 5 5.88 6.32 7.2 9.4 7.2 C 6.32 7.2 5 8.52 5 11.6 C 5 8.52 3.68 7.2 0.6 7.2 C 3.68 7.2 5 5.88 5 2.8 Z M 9.8 0.8 C 9.8 2.34 10.46 3 12 3 C 10.46 3 9.8 3.66 9.8 5.2 C 9.8 3.66 9.14 3 7.6 3 C 9.14 3 9.8 2.34 9.8 0.8 Z',
  );

  static final pdfPage = parse(
    'M 5.4 1.6 L 10.4 1.6 L 14.6 5.8 L 14.6 14.4 C 14.6 15.5 13.7 16.4 12.6 16.4 L 5.4 16.4 C 4.3 16.4 3.4 15.5 3.4 14.4 L 3.4 3.6 C 3.4 2.5 4.3 1.6 5.4 1.6 Z',
  );
  static final pdfFold = parse(
    'M 10.4 1.6 L 14.6 5.8 L 11.8 5.8 C 11.03 5.8 10.4 5.17 10.4 4.4 Z',
  );
  static final pdfLines = parse('M 6.2 9.6 L 11.8 9.6 M 6.2 12.6 L 9.8 12.6');
  static final imageTile = parse(
    'M 6.2 2.2 L 11.8 2.2 C 14.01 2.2 15.8 3.99 15.8 6.2 L 15.8 11.8 C 15.8 14.01 14.01 15.8 11.8 15.8 L 6.2 15.8 C 3.99 15.8 2.2 14.01 2.2 11.8 L 2.2 6.2 C 2.2 3.99 3.99 2.2 6.2 2.2 Z',
  );
  static final imageHills = parse(
    'M 4.8 12.4 L 7.6 9 L 9.8 11.4 L 11.4 9.8 L 13.4 12.4 M 11.6 6.2 L 11.61 6.2',
  );
  static final folderTab = parse(
    'M 1.8 8 L 1.8 4.4 C 1.8 3.52 2.52 2.8 3.4 2.8 L 6.6 2.8 L 8.4 4.8 L 14.6 4.8 C 15.48 4.8 16.2 5.52 16.2 6.4 L 16.2 8 Z',
  );
  static final folderBody = parse(
    'M 4 6 L 14 6 C 15.22 6 16.2 6.98 16.2 8.2 L 16.2 13.6 C 16.2 14.82 15.22 15.8 14 15.8 L 4 15.8 C 2.78 15.8 1.8 14.82 1.8 13.6 L 1.8 8.2 C 1.8 6.98 2.78 6 4 6 Z',
  );

  /// The three selection tools: the part drawn dashed, the part drawn solid.
  static final tools = <(Path?, Path?, String)>[
    (null, wand, 'Magic select'),
    (lasso, null, 'Lasso'),
    (marquee, cursor, 'Marquee'),
  ];

  /// "M x y L x y C x1 y1 x2 y2 x y Z", absolute commands separated by spaces.
  static Path parse(String d) {
    final path = Path();
    var command = 'M';
    final numbers = <double>[];
    for (final token in d.split(' ')) {
      final number = double.tryParse(token);
      if (number == null) {
        command = token;
        numbers.clear();
        if (command == 'Z') path.close();
        continue;
      }
      numbers.add(number);
      if ((command == 'M' || command == 'L') && numbers.length == 2) {
        command == 'M'
            ? path.moveTo(numbers[0], numbers[1])
            : path.lineTo(numbers[0], numbers[1]);
      } else if (command == 'C' && numbers.length == 6) {
        path.cubicTo(
          numbers[0],
          numbers[1],
          numbers[2],
          numbers[3],
          numbers[4],
          numbers[5],
        );
      }
    }
    return path;
  }

  /// SwiftUI `dash: [2.3, 2.5]`, cut once.
  static Path dashed(Path source) {
    final out = Path();
    for (final metric in source.computeMetrics()) {
      var at = 0.0;
      while (at < metric.length) {
        out.addPath(metric.extractPath(at, at + 2.3), Offset.zero);
        at += 4.8;
      }
    }
    return out;
  }
}

final _line = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _fill = Paint();

/// A stroked outline in a [size] pt box at [origin].
void strokeGlyph(
  Canvas canvas,
  Path path,
  Offset origin,
  Color color, {
  double width = 1.5,
}) {
  canvas
    ..save()
    ..translate(origin.dx, origin.dy)
    ..drawPath(
      path,
      _line
        ..color = color
        ..strokeWidth = width,
    )
    ..restore();
}

/// A red page, a blue picture or a yellow folder in an 18 pt box at [origin].
void paintFileIcon(Canvas canvas, int kind, Offset origin, {double alpha = 1}) {
  canvas
    ..save()
    ..translate(origin.dx, origin.dy);
  void fill(Path p, int hex) =>
      canvas.drawPath(p, _fill..color = rgb(hex, alpha));
  void line(Path p) => canvas.drawPath(
    p,
    _line
      ..color = rgb(0xFFFFFF, alpha)
      ..strokeWidth = 1.3,
  );
  switch (kind) {
    case 0:
      fill(TrayGlyphs.pdfPage, 0xFF5B4F);
      fill(TrayGlyphs.pdfFold, 0xFFC2BD);
      line(TrayGlyphs.pdfLines);
    case 1:
      fill(TrayGlyphs.imageTile, 0x8ECBFF);
      line(TrayGlyphs.imageHills);
    default:
      fill(TrayGlyphs.folderTab, 0xF5A623);
      fill(TrayGlyphs.folderBody, 0xFFC83D);
  }
  canvas.restore();
}
