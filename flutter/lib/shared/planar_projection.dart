import 'package:flutter/widgets.dart';

/// Projects an untransformed rectangle onto four ordered corners.
Matrix4 projectQuad(List<Offset> corners, Size size, {double tolerance = 0}) {
  final [a, b, c, d] = corners;
  final horizontal = b - c, vertical = d - c;
  final delta = a - b + c - d;
  final det = horizontal.dx * vertical.dy - vertical.dx * horizontal.dy;
  final collapsed = det.abs() <= tolerance;
  final g = collapsed
      ? 0.0
      : (delta.dx * vertical.dy - vertical.dx * delta.dy) / det;
  final h = collapsed
      ? 0.0
      : (horizontal.dx * delta.dy - delta.dx * horizontal.dy) / det;
  return Matrix4.identity()
    ..setEntry(0, 0, (b.dx - a.dx + g * b.dx) / size.width)
    ..setEntry(0, 1, (d.dx - a.dx + h * d.dx) / size.height)
    ..setEntry(0, 3, a.dx)
    ..setEntry(1, 0, (b.dy - a.dy + g * b.dy) / size.width)
    ..setEntry(1, 1, (d.dy - a.dy + h * d.dy) / size.height)
    ..setEntry(1, 3, a.dy)
    ..setEntry(3, 0, g / size.width)
    ..setEntry(3, 1, h / size.height);
}
