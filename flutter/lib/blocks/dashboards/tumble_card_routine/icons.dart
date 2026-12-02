import 'package:flutter/painting.dart';

/// The block's SVG icons (20 x 20 boxes, `plus` 18 x 18): fill or round stroke, one colour each.
class TcrIconLayer {
  TcrIconLayer(String d, this.color, {this.stroke = 0, bool evenOdd = false})
    : path = tcrSvgPath(d) {
    if (evenOdd) path.fillType = PathFillType.evenOdd;
  }
  final Path path;
  final int color;
  final double stroke;
}

abstract final class TcrIcons {
  static final forkKnife = [
    TcrIconLayer(
      'M4.25 2.75v5.1M6.75 2.75v5.1M9.25 2.75v5.1M4.25 7.85c0 1.42 1.12 2.45 2.5 2.45s2.5-1.03 2.5-2.45M6.75 10.3v6.95',
      0x3A1606,
      stroke: 1.75,
    ),
    TcrIconLayer(
      'M13.15 2.75c1.85 1.3 2.6 3.16 2.6 5.35 0 1.47-.77 2.24-2.6 2.24v6.91',
      0x3A1606,
      stroke: 1.75,
    ),
  ];
  static final droplet = [
    TcrIconLayer(
      'M10 2.3C8.28 5.1 4.8 8.28 4.8 12.02a5.2 5.2 0 0 0 10.4 0C15.2 8.28 11.72 5.1 10 2.3Z',
      0xFFFFFF,
    ),
  ];
  static final scale = [
    TcrIconLayer(
      'M5 2.25h10A2.75 2.75 0 0 1 17.75 5v10A2.75 2.75 0 0 1 15 17.75H5A2.75 2.75 0 0 1 2.25 15V5A2.75 2.75 0 0 1 5 2.25Zm5 2.9a4 4 0 0 0-4 4v1.05h8V9.15a4 4 0 0 0-4-4Z',
      0xFFFFFF,
      evenOdd: true,
    ),
    TcrIconLayer('m10 9.55 2.15-2.2.62.62-2.15 2.2Z', 0xFFFFFF),
  ];
  static final bolt = [
    TcrIconLayer(
      'm11.45 2.2-5.9 8.22h3.6l-.7 7.38 5.95-9.02h-3.58l.63-6.58Z',
      0xFFFFFF,
    ),
  ];
  static final flame = [
    TcrIconLayer(
      'M10.75 2.25c.78 3.05-1.4 4.22-1.32 6.58.05 1.25.77 2.1 1.95 2.5-.02-1.3.57-2.42 1.66-3.5 1.32 1.14 2.16 2.94 2.16 4.94A5.2 5.2 0 0 1 4.8 12.77c0-2.55 1.4-4.66 3.42-6.52.02 1.1.4 1.85 1.05 2.3-.1-2.13.46-4.35 1.48-6.3Z',
      0xFFFFFF,
    ),
  ];
  static final chart = [
    TcrIconLayer(
      'M3 12.2c0-.7.57-1.25 1.25-1.25h.9c.69 0 1.25.55 1.25 1.25v3.55c0 .69-.56 1.25-1.25 1.25h-.9C3.57 17 3 16.44 3 15.75V12.2Zm5.35-3.7c0-.7.56-1.25 1.25-1.25h.8c.7 0 1.25.55 1.25 1.25v7.25c0 .69-.55 1.25-1.25 1.25h-.8c-.69 0-1.25-.56-1.25-1.25V8.5Zm5.25-3.05c0-.7.56-1.25 1.25-1.25h.9c.69 0 1.25.55 1.25 1.25v10.3c0 .69-.56 1.25-1.25 1.25h-.9c-.69 0-1.25-.56-1.25-1.25V5.45Z',
      0x111113,
    ),
  ];
  static final plus = [TcrIconLayer('M9 3v12M3 9h12', 0xFFFFFF, stroke: 1.75)];
  static final microphone = [
    TcrIconLayer(
      'M10 3.15a2.7 2.7 0 0 0-2.7 2.7v3.95a2.7 2.7 0 0 0 5.4 0V5.85a2.7 2.7 0 0 0-2.7-2.7Z',
      0xD0D0D4,
      stroke: 1.75,
    ),
    TcrIconLayer(
      'M4.75 9.4a5.25 5.25 0 0 0 10.5 0M10 14.65v2.2M7.45 16.85h5.1',
      0xD0D0D4,
      stroke: 1.75,
    ),
  ];

  static final _paint = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  /// Draws [layers] with its box's top-left at ([x], [y]), [size] points wide ([box] in SVG units).
  static void paint(
    Canvas canvas,
    List<TcrIconLayer> layers,
    double x,
    double y,
    double size, {
    double box = 20,
    int? tint,
    double alpha = 1,
  }) {
    canvas
      ..save()
      ..translate(x, y)
      ..scale(size / box);
    for (final l in layers) {
      _paint
        ..color = Color(
          (tint ?? l.color) & 0xFFFFFF | ((alpha * 255).round() << 24),
        )
        ..style = l.stroke > 0 ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = l.stroke;
      canvas.drawPath(l.path, _paint);
    }
    canvas.restore();
  }
}

/// SVG path data (M L H V C S A Z, absolute and relative) as a [Path].
Path tcrSvgPath(String d) {
  final tokens = RegExp(
    r'[MLHVCSAZmlhvcsaz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?',
  ).allMatches(d).map((m) => m.group(0)!).toList();
  final path = Path();
  var i = 0, cmd = 'M';
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, cx = 0.0, cy = 0.0;
  double n() => double.parse(tokens[i++]);
  bool isCmd(String s) => RegExp('[A-Za-z]').hasMatch(s);
  while (i < tokens.length) {
    if (isCmd(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase() && cmd != 'z';
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + n();
        y = oy + n();
        path.moveTo(x, y);
        sx = cx = x;
        sy = cy = y;
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = ox + n();
        y = oy + n();
        path.lineTo(x, y);
        cx = x;
        cy = y;
      case 'H':
        x = ox + n();
        path.lineTo(x, y);
        cx = x;
        cy = y;
      case 'V':
        y = oy + n();
        path.lineTo(x, y);
        cx = x;
        cy = y;
      case 'C':
        final x1 = ox + n(), y1 = oy + n(), x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
      case 'S':
        final x1 = 2 * x - cx, y1 = 2 * y - cy, x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
      case 'A':
        final rx = n(),
            ry = n(),
            rotation = n(),
            large = n() != 0,
            sweep = n() != 0;
        x = ox + n();
        y = oy + n();
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: large,
          clockwise: sweep,
        );
        cx = x;
        cy = y;
      case 'Z':
        path.close();
        x = cx = sx;
        y = cy = sy;
      default:
        throw StateError('Unsupported path command $cmd');
    }
  }
  return path;
}
