import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

/// A dark room, warm varnished wood, gilt, and strings that glow like filaments.
abstract final class PluckStringHarpPalette {
  static const room = [0x22170f, 0x0e0a07, 0x050403];
  static const wood = 0x5b3419;
  static const woodLight = 0xc98f55;
  static const woodDark = 0x1d0e05;
  static const grain = 0x2a1407;
  static const gilt = 0xd6ad66;
  static const stringIdle = 0xa8804f;
  static const stringHot = 0xfff4df;
  static const glow = 0xffb257;
  static const glowCore = 0xffd49a;
  static const noteInk = 0xffe8c4;
  static const label = 0xb08a5a;
}

typedef _C = PluckStringHarpPalette;

Color _color(int hex, [double alpha = 1]) =>
    Color((hex & 0xFFFFFF) | ((alpha.clamp(0.0, 1.0) * 255).round() << 24));

/// A band of wood: its centre line, a width at each point, and the unit normal there.
class PluckStringHarpRibbon {
  PluckStringHarpRibbon(this.centre, this.width, this.normal, this.path);
  final List<Offset> centre;
  final List<double> width;
  final List<Offset> normal;
  final Path path;
}

/// Where everything is (Swift's `PluckStringHarpLayout`), for one screen size and insets.
class PluckStringHarpLayout {
  PluckStringHarpLayout._(
    this.geometry,
    this.centreX,
    this.centreY,
    this.top,
    this.bottom,
    this.span,
    this.neck,
    this.box,
    this.pillar,
  );

  final PluckStringHarpGeometry geometry;
  final double centreX, centreY, top, bottom, span;
  final PluckStringHarpRibbon neck, box, pillar;

  static Offset cubic(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
    final u = 1 - t;
    return Offset(
      u * u * u * p0.dx +
          3 * u * u * t * p1.dx +
          3 * u * t * t * p2.dx +
          t * t * t * p3.dx,
      u * u * u * p0.dy +
          3 * u * u * t * p1.dy +
          3 * u * t * t * p2.dy +
          t * t * t * p3.dy,
    );
  }

  static Offset offset(Offset p, Offset n, double d) =>
      Offset(p.dx + n.dx * d, p.dy + n.dy * d);

  /// A band along `centre`, `width(t)` wide, with normals turned towards `up` (−1 up, +1 down).
  static PluckStringHarpRibbon ribbon(
    List<Offset> centre,
    double Function(double t) width,
    double up,
  ) {
    final n = centre.length;
    final normal = <Offset>[];
    final widths = <double>[];
    for (var i = 0; i < n; i++) {
      final a = centre[math.max(0, i - 1)];
      final b = centre[math.min(n - 1, i + 1)];
      final dx = b.dx - a.dx, dy = b.dy - a.dy;
      final h = math.sqrt(dx * dx + dy * dy);
      final len = h == 0 ? 1.0 : h;
      var nx = -dy / len, ny = dx / len;
      if (ny * up < 0 || (ny == 0 && nx * up < 0)) {
        nx = -nx;
        ny = -ny;
      }
      normal.add(Offset(nx, ny));
      widths.add(width(i / (n - 1)));
    }
    final path = Path();
    for (var i = 0; i < n; i++) {
      final p = offset(centre[i], normal[i], widths[i] / 2);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    for (var i = n - 1; i >= 0; i--) {
      final p = offset(centre[i], normal[i], -widths[i] / 2);
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    return PluckStringHarpRibbon(centre, widths, normal, path);
  }

  /// y of a polyline at `x` (the polyline runs left to right).
  static double yAt(List<Offset> points, double x) {
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i], b = points[i + 1];
      if ((x >= a.dx && x <= b.dx) || (x <= a.dx && x >= b.dx)) {
        final t = b.dx == a.dx ? 0.0 : (x - a.dx) / (b.dx - a.dx);
        return a.dy + (b.dy - a.dy) * t;
      }
    }
    return points.last.dy;
  }

  // Strings span this share of the width, the lowest on the left.
  static const stringLeft = 0.27;
  static const stringRight = 0.8;

  /// Lays out the harp for a screen of `w` × `height` with the given safe-area insets.
  factory PluckStringHarpLayout(
    double w,
    double height,
    double insetTop,
    double insetBottom,
  ) {
    final top = insetTop + 62;
    final bottom = height - insetBottom - 64;
    final span = bottom - top;

    // The neck: a swan curve from the top of the pillar down to the shoulder.
    final n0 = Offset(w * 0.115, top + span * 0.08);
    final n1 = Offset(w * 0.4, top - span * 0.07);
    final n2 = Offset(w * 0.62, top + span * 0.33);
    final n3 = Offset(w * 0.925, top + span * 0.35);
    final neckLine = [
      for (var i = 0; i <= 80; i++) cubic(n0, n1, n2, n3, i / 80),
    ];
    final neck = ribbon(
      neckLine,
      (t) => 38 - 14 * t + 7 * math.sin(t * math.pi),
      1,
    );

    // The soundbox: a tapered box rising from the foot to the shoulder.
    final b0 = Offset(w * 0.185, bottom - span * 0.035);
    final b1 = Offset(n3.dx - 6, n3.dy + 8);
    final boxLine = <Offset>[
      for (var i = 0; i <= 40; i++)
        () {
          final t = i / 40;
          // A slight belly, so the box is not a ruler.
          final bow = math.sin(t * math.pi) * span * 0.018;
          return Offset(
            b0.dx + (b1.dx - b0.dx) * t + bow * 0.7,
            b0.dy + (b1.dy - b0.dy) * t + bow,
          );
        }(),
    ];
    final box = ribbon(boxLine, (t) => 74 - 46 * t, -1);

    // The pillar: a column from the foot up to the neck, swelling at the base and the crown.
    final p0 = Offset(w * 0.13, bottom + 4);
    final p1 = Offset(w * 0.11, top + span * 0.09);
    final pillarLine = [
      for (var i = 0; i <= 40; i++) Offset.lerp(p0, p1, i / 40)!,
    ];
    final pillar = ribbon(
      pillarLine,
      (t) =>
          22 +
          14 * math.pow(1 - t, 6).toDouble() +
          8 * math.pow(t, 8).toDouble(),
      1,
    );

    // The strings hang from the underside of the neck to the face of the soundbox.
    final neckUnder = [
      for (var i = 0; i < neck.centre.length; i++)
        offset(neck.centre[i], neck.normal[i], neck.width[i] * 0.32),
    ];
    final boxFace = [
      for (var i = 0; i < box.centre.length; i++)
        offset(box.centre[i], box.normal[i], box.width[i] * 0.34),
    ];
    const count = PluckStringHarpPhysics.strings;
    final xs = Float64List(count), tops = Float64List(count);
    final bottoms = Float64List(count);
    for (var i = 0; i < count; i++) {
      final x =
          w * (stringLeft + ((stringRight - stringLeft) * i) / (count - 1));
      xs[i] = x;
      tops[i] = yAt(neckUnder, x);
      bottoms[i] = yAt(boxFace, x);
    }
    return PluckStringHarpLayout._(
      PluckStringHarpGeometry(xs, tops, bottoms),
      (xs[0] + xs[count - 1]) / 2,
      (tops[0] + bottoms[0]) / 2,
      top,
      bottom,
      span,
      neck,
      box,
      pillar,
    );
  }
}

/// The harp's still parts: the room, the carved frame, the pins and eyelets. Recorded once per
/// layout into a `ui.Picture`, under the strings that move.
abstract final class PluckStringHarpFrame {
  static final _paint = Paint()..isAntiAlias = true;

  static Paint _fillPaint(int hex, double alpha, double blur) => _paint
    ..style = PaintingStyle.fill
    ..shader = null
    ..color = _color(hex, alpha)
    ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;

  /// A round-capped stroke; with `blur` > 0 blurred like a Skia normal mask blur of that sigma.
  static void stroke(
    Canvas canvas,
    Path path,
    int hex,
    double width, [
    double alpha = 1,
    double blur = 0,
  ]) {
    canvas.drawPath(
      path,
      _fillPaint(hex, alpha, blur)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  static void fill(
    Canvas canvas,
    Path path,
    int hex, [
    double alpha = 1,
    double blur = 0,
  ]) {
    canvas.drawPath(path, _fillPaint(hex, alpha, blur));
  }

  static Path circle(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  static Path line(double x0, double y0, double x1, double y1) => Path()
    ..moveTo(x0, y0)
    ..lineTo(x1, y1);

  static Paint _radial(
    List<int> colors,
    List<double> stops,
    Offset center,
    double radius,
  ) => Paint()
    ..shader = ui.Gradient.radial(center, radius, [
      for (final c in colors) _color(c),
    ], stops);

  /// A line along the band at `f` (−1 one edge … 1 the other), wobbling by `wave` of the width.
  static Path alongRibbon(
    PluckStringHarpRibbon r,
    double f, {
    double wave = 0,
    double phase = 0,
    double from = 0,
    double to = 1,
  }) {
    final path = Path();
    final n = r.centre.length;
    // JavaScript's Math.round: halves go up.
    final first = (from * (n - 1) + 0.5).floor();
    final last = (to * (n - 1) + 0.5).floor();
    for (var i = first; i <= last; i++) {
      final t = i / (n - 1);
      final g =
          f +
          wave * math.sin(t * 9 + phase) +
          wave * 0.6 * math.sin(t * 23 + phase * 2.3);
      final p = PluckStringHarpLayout.offset(
        r.centre[i],
        r.normal[i],
        (r.width[i] / 2) * g,
      );
      i == first ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path;
  }

  /// One piece of the frame: varnished wood with a lit edge, a shaded edge and grain.
  static void drawWood(Canvas canvas, PluckStringHarpRibbon r, double seed) {
    fill(canvas, r.path, _C.wood);
    canvas
      ..save()
      ..clipPath(r.path);
    // Shade on the far side, light on the near side: the piece reads as round.
    stroke(canvas, alongRibbon(r, 0.85), _C.woodDark, 16, 0.85, 9);
    stroke(canvas, alongRibbon(r, -0.55), _C.woodLight, 9, 0.42, 7);
    // Grain: thin lines that drift across the band like the figure of the wood.
    for (var k = 0; k < 9; k++) {
      final f = -0.85 + (k / 8) * 1.7;
      stroke(
        canvas,
        alongRibbon(r, f, wave: 0.05, phase: seed + k * 1.7),
        _C.grain,
        0.8,
        0.32,
      );
    }
    for (var k = 0; k < 4; k++) {
      final f = -0.6 + k * 0.32;
      stroke(
        canvas,
        alongRibbon(r, f, wave: 0.07, phase: seed * 2 + k),
        _C.woodLight,
        0.6,
        0.12,
      );
    }
    // The varnish: a narrow specular line along the lit side.
    stroke(canvas, alongRibbon(r, -0.42), 0xffe2b8, 1.3, 0.38, 1);
    canvas.restore();
    stroke(canvas, r.path, _C.woodDark, 1, 0.7);
  }

  /// A round carved boss with gilt rings, like the scroll at the top of a harp's column.
  static void drawScroll(Canvas canvas, Offset c, double radius) {
    final disc = circle(c.dx, c.dy, radius);
    canvas.drawPath(
      disc,
      _radial(
        const [0xcf9a60, _C.wood, _C.woodDark],
        const [0, 0.5, 1],
        Offset(c.dx - radius * 0.32, c.dy - radius * 0.36),
        radius * 1.25,
      ),
    );
    stroke(canvas, disc, _C.woodDark, 1, 0.7);
    stroke(canvas, circle(c.dx, c.dy, radius * 0.66), _C.gilt, 1.4, 0.9);
    stroke(canvas, circle(c.dx, c.dy, radius * 0.36), _C.gilt, 1.1, 0.7);
    drawPin(canvas, c.dx, c.dy, math.max(2.4, radius * 0.17));
  }

  /// A brass tuning pin or bridge pin, lit from the top left.
  static void drawPin(Canvas canvas, double x, double y, double radius) {
    fill(canvas, circle(x + 1.2, y + 2, radius + 0.6), 0x000000, 0.55, 2);
    canvas.drawCircle(
      Offset(x, y),
      radius,
      _radial(
        const [0xfff3cf, 0xd9a957, 0x5e3d14],
        const [0, 0.45, 1],
        Offset(x - radius * 0.35, y - radius * 0.4),
        radius * 1.4,
      ),
    );
  }

  /// Records everything that never moves: the room, the frame's shadow, the wood, the pins.
  static ui.Picture record(PluckStringHarpLayout l, Size size) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final w = size.width;
    final top = l.top, bottom = l.bottom, span = l.span;
    canvas.drawRect(
      Offset.zero & size,
      _radial(
        _C.room,
        const [0, 0.5, 1],
        Offset(w * 0.52, top + span * 0.42),
        math.max(size.width, size.height) * 0.78,
      ),
    );

    // One soft shadow for the whole frame, cast down and to the right.
    canvas
      ..save()
      ..translate(10, 18)
      ..save()
      ..clipRect(Rect.fromLTWH(-20, -20, w + 40, bottom - 20));
    fill(canvas, l.box.path, 0x000000, 0.7, 16);
    canvas.restore();
    fill(canvas, l.pillar.path, 0x000000, 0.7, 16);
    fill(canvas, l.neck.path, 0x000000, 0.7, 16);
    canvas.restore();

    // The box is cut flat where it stands on the plinth.
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, w, bottom - 2));
    drawWood(canvas, l.box, 1.3);
    // Gilt along the soundboard, where the strings land.
    stroke(
      canvas,
      alongRibbon(l.box, 0.62, from: 0.04, to: 0.97),
      _C.gilt,
      1.3,
      0.85,
    );
    stroke(
      canvas,
      alongRibbon(l.box, -0.7, from: 0.05, to: 0.95),
      _C.gilt,
      0.8,
      0.35,
    );
    canvas.restore();
    drawWood(canvas, l.pillar, 4.1);
    // Gilt rings on the column.
    for (final t in const [0.07, 0.12, 0.9]) {
      final i = (t * (l.pillar.centre.length - 1) + 0.5).floor();
      final c = l.pillar.centre[i];
      final half = l.pillar.width[i] / 2 + 0.5;
      stroke(
        canvas,
        line(c.dx - half, c.dy, c.dx + half, c.dy),
        _C.gilt,
        2,
        0.9,
      );
    }
    drawWood(canvas, l.neck, 7.7);
    stroke(
      canvas,
      alongRibbon(l.neck, -0.1, from: 0.06, to: 0.96),
      _C.gilt,
      1.1,
      0.8,
    );

    // Carved scrolls where the neck meets the column and the shoulder.
    drawScroll(canvas, l.neck.centre.first, 22);
    drawScroll(canvas, l.neck.centre.last, 14);

    // The plinth the column and the box stand on (SwiftUI's continuous corners).
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(w * 0.045, bottom - 4, w * 0.3, 20),
        const Radius.circular(6),
      ),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, bottom - 4),
          Offset(0, bottom + 16),
          [_color(0x9a6434), _color(_C.wood), _color(_C.woodDark)],
          const [0, 0.45, 1],
        ),
    );
    stroke(
      canvas,
      line(w * 0.045 + 6, bottom - 2.5, w * 0.345 - 6, bottom - 2.5),
      _C.gilt,
      1.2,
      0.8,
    );

    final g = l.geometry;
    for (var i = 0; i < PluckStringHarpPhysics.strings; i++) {
      drawPin(canvas, g.x[i], g.top[i] - 1, 3.6);
      // The eyelet in the soundboard.
      final eyelet = circle(g.x[i], g.bottom[i] + 1, 3.4);
      fill(canvas, eyelet, 0x120904);
      stroke(canvas, eyelet, _C.gilt, 1, 0.75);
    }
    return recorder.endRecording();
  }
}
