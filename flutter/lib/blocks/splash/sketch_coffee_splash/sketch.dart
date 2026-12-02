import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'strokes.dart';

/// A stroke turned into paths for one boil variant: what to fill under it, and the ribbon itself.
class SketchInk {
  const SketchInk(this.fill, this.fillKind, this.line);
  final Path? fill;
  final int fillKind;
  final Path? line;
}

/// Swift's `SketchCoffeeSplashSketch`: strokes as uneven, tapered ink ribbons that wobble a little
/// differently in each of four variants. Deterministic, so every loop draws the same lines.
abstract final class SketchRibbons {
  static const variants = 4;

  static double hash(double n) {
    final v = math.sin(n * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// Points along a Catmull-Rom curve through [c], about [step] apart.
  static List<Offset> spline(
    List<Offset> c, {
    required bool closed,
    double step = 2,
  }) {
    final n = c.length;
    if (n < 2) return c;
    final out = <Offset>[];
    final segs = closed ? n : n - 1;
    for (var i = 0; i < segs; i++) {
      final p0 = closed ? c[(i - 1 + n) % n] : c[math.max(i - 1, 0)];
      final p1 = c[i % n];
      final p2 = c[(i + 1) % n];
      final p3 = closed ? c[(i + 2) % n] : c[math.min(i + 2, n - 1)];
      final d = (p2 - p1).distance;
      final k = math.max(2, (d / step).ceil());
      for (var j = 0; j < k; j++) {
        final u = j / k, u2 = u * u, u3 = u2 * u;
        out.add(
          Offset(
            _cr(p0.dx, p1.dx, p2.dx, p3.dx, u, u2, u3),
            _cr(p0.dy, p1.dy, p2.dy, p3.dy, u, u2, u3),
          ),
        );
      }
    }
    if (!closed) out.add(c[n - 1]);
    return out;
  }

  static double _cr(
    double p0,
    double p1,
    double p2,
    double p3,
    double u,
    double u2,
    double u3,
  ) =>
      .5 *
      (2 * p1 +
          (-p0 + p2) * u +
          (2 * p0 - 5 * p1 + 4 * p2 - p3) * u2 +
          (-p0 + 3 * p1 - 3 * p2 + p3) * u3);

  static SketchInk ink(SketchStroke stroke, int variant) {
    final ctrl = [
      for (var i = 0; i + 1 < stroke.points.length; i += 2)
        Offset(stroke.points[i], stroke.points[i + 1]),
    ];
    final (outline, centre) = ribbon(
      ctrl,
      closed: stroke.closed,
      width: stroke.width,
      seed: stroke.seed,
      variant: variant,
      jitter: stroke.jitter,
    );
    final fill = stroke.fill != 0 && centre.length > 2
        ? (Path()..addPolygon(centre, true))
        : null;
    final line = stroke.width >= .1 && outline.length > 2
        ? (Path()..addPolygon(outline, true))
        : null;
    return SketchInk(fill, stroke.fill, line);
  }

  /// The ribbon's outline and its (wobbled) centre line. A closed stroke carries on a little past its
  /// start, like a pen that overshoots its loop; both ends taper.
  static (List<Offset>, List<Offset>) ribbon(
    List<Offset> ctrl, {
    required bool closed,
    required double width,
    required int seed,
    required int variant,
    required double jitter,
  }) {
    final pts = spline(ctrl, closed: closed);
    final n0 = pts.length;
    if (closed) {
      final over = math.max(3, (n0 * .07).floor());
      pts.addAll(pts.sublist(0, math.min(over, n0 - 1) + 1));
    }
    final s = <double>[0];
    for (var k = 1; k < pts.length; k++) {
      s.add(s[k - 1] + (pts[k] - pts[k - 1]).distance);
    }
    final total = math.max(s.last, .001);
    final b = seed * 7.0 + variant * 131.0;
    final ph = [for (var i = 1; i <= 6; i++) hash(b + i) * 2 * math.pi];
    final jp = <Offset>[];
    for (var k = 0; k < pts.length; k++) {
      final si = s[k];
      final jx =
          jitter *
          (.8 * math.sin(si / 23 + ph[0]) + .45 * math.sin(si / 8.5 + ph[1]));
      final jy =
          jitter *
          (.8 * math.sin(si / 19 + ph[2]) + .45 * math.sin(si / 7.5 + ph[3]));
      jp.add(Offset(pts[k].dx + jx, pts[k].dy + jy));
    }
    final tl = math.min(16.0, total * .3);
    final left = <Offset>[], right = <Offset>[];
    final m = jp.length;
    for (var k = 0; k < m; k++) {
      final a = jp[math.max(k - 1, 0)], c = jp[math.min(k + 1, m - 1)];
      final dx = c.dx - a.dx, dy = c.dy - a.dy;
      var d = math.sqrt(dx * dx + dy * dy);
      if (d == 0) d = 1;
      final nx = -dy / d, ny = dx / d;
      final si = s[k];
      final tin = math.min(1.0, si / tl),
          tout = math.min(1.0, (total - si) / tl);
      final tap = .14 + .86 * math.sin(math.min(tin, tout) * math.pi / 2);
      final w =
          width *
          (.8 +
              .2 * math.sin(si / 11 + ph[4]) +
              .08 * math.sin(si / 4.3 + ph[5])) *
          tap;
      final hw = w / 2;
      left.add(Offset(jp[k].dx + nx * hw, jp[k].dy + ny * hw));
      right.add(Offset(jp[k].dx - nx * hw, jp[k].dy - ny * hw));
    }
    final centre = jp.sublist(0, closed ? n0 : m);
    return ([...left, ...right.reversed], centre);
  }

  /// Each group in every boil variant.
  static List<List<SketchInk>> prepare(List<SketchStroke> strokes) => [
    for (var v = 0; v < variants; v++) [for (final s in strokes) ink(s, v)],
  ];
}

/// The spoon's ribbon between two moving points, rebuilt each frame into one reused [Path] from
/// preallocated buffers (Swift's `ribbon([tip, pinch], width: 4.2, seed: 98, jitter: .35)`).
class SketchSpoon {
  static const _max = 256;
  final _x = Float64List(_max), _y = Float64List(_max), _s = Float64List(_max);
  final _lx = Float64List(_max),
      _ly = Float64List(_max),
      _rx = Float64List(_max),
      _ry = Float64List(_max);
  final path = Path();
  final _ph = Float64List(6);

  Path build(Offset tip, Offset pinch, int variant) {
    const width = 4.2, jitter = .35, seed = 98;
    final d = (pinch - tip).distance;
    final k = math.min(_max - 1, math.max(2, (d / 2).ceil()));
    // A two-point Catmull-Rom with doubled ends is the straight line, eased at both ends.
    for (var j = 0; j < k; j++) {
      final u = j / k, u2 = u * u, u3 = u2 * u;
      final e = .5 * (u + 3 * u2 - 2 * u3);
      _x[j] = tip.dx + (pinch.dx - tip.dx) * e;
      _y[j] = tip.dy + (pinch.dy - tip.dy) * e;
    }
    _x[k] = pinch.dx;
    _y[k] = pinch.dy;
    final m = k + 1;
    _s[0] = 0;
    for (var i = 1; i < m; i++) {
      final dx = _x[i] - _x[i - 1], dy = _y[i] - _y[i - 1];
      _s[i] = _s[i - 1] + math.sqrt(dx * dx + dy * dy);
    }
    final total = math.max(_s[m - 1], .001);
    final b = seed * 7.0 + variant * 131.0;
    for (var i = 0; i < 6; i++) {
      _ph[i] = SketchRibbons.hash(b + i + 1) * 2 * math.pi;
    }
    for (var i = 0; i < m; i++) {
      final si = _s[i];
      _x[i] +=
          jitter *
          (.8 * math.sin(si / 23 + _ph[0]) + .45 * math.sin(si / 8.5 + _ph[1]));
      _y[i] +=
          jitter *
          (.8 * math.sin(si / 19 + _ph[2]) + .45 * math.sin(si / 7.5 + _ph[3]));
    }
    final tl = math.min(16.0, total * .3);
    for (var i = 0; i < m; i++) {
      final a = math.max(i - 1, 0), c = math.min(i + 1, m - 1);
      final dx = _x[c] - _x[a], dy = _y[c] - _y[a];
      var dd = math.sqrt(dx * dx + dy * dy);
      if (dd == 0) dd = 1;
      final nx = -dy / dd, ny = dx / dd;
      final si = _s[i];
      final tin = math.min(1.0, si / tl),
          tout = math.min(1.0, (total - si) / tl);
      final tap = .14 + .86 * math.sin(math.min(tin, tout) * math.pi / 2);
      final hw =
          width *
          (.8 +
              .2 * math.sin(si / 11 + _ph[4]) +
              .08 * math.sin(si / 4.3 + _ph[5])) *
          tap /
          2;
      _lx[i] = _x[i] + nx * hw;
      _ly[i] = _y[i] + ny * hw;
      _rx[i] = _x[i] - nx * hw;
      _ry[i] = _y[i] - ny * hw;
    }
    path
      ..reset()
      ..moveTo(_lx[0], _ly[0]);
    for (var i = 1; i < m; i++) {
      path.lineTo(_lx[i], _ly[i]);
    }
    for (var i = m - 1; i >= 0; i--) {
      path.lineTo(_rx[i], _ry[i]);
    }
    return path..close();
  }
}
