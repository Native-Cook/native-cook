import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

// The tunnel, the coin and the glint, drawn in a 393-wide design space (Swift `WarpCoinWelcomeArt`).
// The 340 streaks (a soft halo and a core each, both fading toward the tail) are one additive
// `Vertices` mesh per depth layer: a quad per stroke with the gradient in its vertex colours and a
// fan for the round cap.

const warpBackground = Color(0xFF05060B);

Color _c(int hex, [double alpha = 1]) =>
    Color((hex & 0xFFFFFF) | ((alpha.clamp(0.0, 1.0) * 255).round() << 24));

int _argb(int hex, double alpha) =>
    (hex & 0xFFFFFF) | ((alpha.clamp(0.0, 1.0) * 255).round() << 24);

typedef _V3 = (double, double, double);

_V3 _norm(_V3 v) {
  final l = math.sqrt(v.$1 * v.$1 + v.$2 * v.$2 + v.$3 * v.$3);
  return (v.$1 / l, v.$2 / l, v.$3 / l);
}

double _dot(_V3 a, _V3 b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;

abstract final class WarpArt {
  static const count = 340;
  static const focal = 393.0;
  static const radius = 134.0;
  static const thickness = 30.0;
  static const segments = 120;

  /// Direction to the light (upper left, in front) and the half vector with the view direction.
  static final _V3 light = _norm((-.35, -.85, -.40));
  static final _V3 half = _norm((light.$1, light.$2, light.$3 - 1));

  static double hash(double x) {
    final v = math.sin(x * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  static int lighten(int hex) {
    int ch(int shift) {
      final v = ((hex >> shift) & 255).toDouble();
      return (v + (255 - v) * .35).round() << shift;
    }

    return ch(16) | ch(8) | ch(0);
  }

  // Particles: angle, r, phase, size, cos, sin; colours.
  static final Float64List pr = Float64List(count * 6);
  static final Int32List hexes = Int32List(count), cores = Int32List(count);

  static bool _built = false;
  static void _build() {
    if (_built) return;
    _built = true;
    for (var i = 0; i < count; i++) {
      final fi = i.toDouble();
      final h1 = hash(fi * 1.37 + .11),
          h2 = hash(fi * 2.71 + 3.3),
          h3 = hash(fi * .913 + 7.7);
      final h4 = hash(fi * 5.17 + 1.9), h5 = hash(fi * 3.33 + 9.1);
      final hex = h4 < .40
          ? 0x4A66FF
          : h4 < .54
          ? 0x8A5CFF
          : h4 < .78
          ? 0xE8EEFF
          : h4 < .87
          ? 0x4FD8FF
          : h4 < .95
          ? 0xB4FF5A
          : 0xFF5AD8;
      final angle = 2 * math.pi * h1;
      pr[i * 6] = angle;
      pr[i * 6 + 1] = .05 + .70 * h2;
      pr[i * 6 + 2] = h3;
      pr[i * 6 + 3] = h5;
      pr[i * 6 + 4] = math.cos(angle);
      pr[i * 6 + 5] = math.sin(angle);
      hexes[i] = hex;
      cores[i] = lighten(hex);
    }
  }

  static const _half = [
    (0xF4F5F7, 0.0),
    (0xC9CCD2, .08),
    (0x9599A1, .18),
    (0x8A8E96, .25),
    (0xA3A7AE, .32),
    (0xD2D5DA, .42),
  ];
  static final List<Color> faceColors = [
    for (final s in _half) _c(s.$1),
    for (final s in _half) _c(s.$1),
    _c(0xF4F5F7),
  ];
  static final List<double> faceStops = [
    for (final s in _half) s.$2,
    for (final s in _half) s.$2 + .5,
    1,
  ];

  /// The Arcwell mark in unit coordinates: an arch with a bar, like a rounded A.
  static final Path markArch = () {
    final p = Path()
      ..moveTo(-.40, .48)
      ..lineTo(-.40, .03);
    for (var j = 1; j <= 32; j++) {
      final a = math.pi + math.pi * j / 32;
      p.lineTo(.40 * math.cos(a), .03 + .40 * math.sin(a));
    }
    p.lineTo(.40, .48);
    return p;
  }();
  static final Path markBar = Path()
    ..moveTo(-.40, .19)
    ..lineTo(.40, .19);

  static final _archPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .2
    ..strokeCap = StrokeCap.butt
    ..strokeJoin = StrokeJoin.round;
  static final _barPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .12
    ..strokeCap = StrokeCap.butt;

  /// The mark with a colour or a shader.
  static void strokeMark(
    Canvas canvas, {
    Color color = const Color(0xFFFFFFFF),
    Shader? shader,
  }) {
    _archPaint
      ..color = shader == null ? color : const Color(0xFFFFFFFF)
      ..shader = shader;
    _barPaint
      ..color = shader == null ? color : const Color(0xFFFFFFFF)
      ..shader = shader;
    canvas
      ..drawPath(markArch, _archPaint)
      ..drawPath(markBar, _barPaint);
  }

  static void drawLogo(Canvas canvas, Offset center, double size) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(size);
    strokeMark(canvas);
    canvas.restore();
  }
}

/// A growing additive triangle mesh of coloured strokes.
class _Mesh {
  _Mesh(int maxVertices)
    : pos = Float32List(maxVertices * 2),
      col = Int32List(maxVertices);

  final Float32List pos;
  final Int32List col;
  int n = 0;

  static final _cs = Float64List.fromList([
    for (var i = 0; i <= 10; i++) math.cos(math.pi * i / 10),
  ]);
  static final _sn = Float64List.fromList([
    for (var i = 0; i <= 10; i++) math.sin(math.pi * i / 10),
  ]);

  void _v(double x, double y, int c) {
    pos[n * 2] = x;
    pos[n * 2 + 1] = y;
    col[n] = c;
    n++;
  }

  void _tri(
    double x1,
    double y1,
    int c1,
    double x2,
    double y2,
    int c2,
    double x3,
    double y3,
    int c3,
  ) {
    if (n + 3 > col.length) return;
    _v(x1, y1, c1);
    _v(x2, y2, c2);
    _v(x3, y3, c3);
  }

  /// Half a disc of radius [r] at (cx, cy) bulging along (dx, dy).
  void _cap(double cx, double cy, double dx, double dy, double r, int c) {
    // Normal (-dy, dx); points at angle a from the normal through the direction to the other side.
    var px = cx - dy * r, py = cy + dx * r;
    for (var j = 2; j <= 10; j += 2) {
      final ca = _cs[j], sa = _sn[j];
      final qx = cx + (-dy * ca + dx * sa) * r,
          qy = cy + (dx * ca + dy * sa) * r;
      _tri(cx, cy, c, px, py, c, qx, qy, c);
      px = qx;
      py = qy;
    }
  }

  /// A round-capped stroke from tail to head, coloured [ct] at the tail and [ch] at the head
  /// (a linear gradient along it). The tail cap is drawn only when [tailCap].
  void stroke(
    double tx,
    double ty,
    double hx,
    double hy,
    double width,
    int ct,
    int ch, {
    bool tailCap = false,
  }) {
    var dx = hx - tx, dy = hy - ty;
    final l = math.sqrt(dx * dx + dy * dy);
    if (l < 1e-6) {
      dx = 1;
      dy = 0;
    } else {
      dx /= l;
      dy /= l;
    }
    final r = width / 2;
    final nx = -dy * r, ny = dx * r;
    _tri(tx + nx, ty + ny, ct, hx + nx, hy + ny, ch, hx - nx, hy - ny, ch);
    _tri(tx + nx, ty + ny, ct, hx - nx, hy - ny, ch, tx - nx, ty - ny, ct);
    _cap(hx, hy, dx, dy, r, ch);
    if (tailCap) _cap(tx, ty, -dx, -dy, r, ct);
  }

  void disc(double cx, double cy, double r, int c) {
    _cap(cx, cy, 1, 0, r, c);
    _cap(cx, cy, -1, 0, r, c);
  }

  ui.Vertices? vertices() => n == 0
      ? null
      : ui.Vertices.raw(
          ui.VertexMode.triangles,
          Float32List.sublistView(pos, 0, n * 2),
          colors: Int32List.sublistView(col, 0, n),
        );
}

/// Draws one frame. Keeps its buffers and paints; one per painter.
class WarpRenderer {
  WarpRenderer() {
    WarpArt._build();
  }

  final _back = _Mesh(WarpArt.count * 66), _front = _Mesh(WarpArt.count * 66);
  final _frontIdx = Int32List(WarpArt.count);
  ui.Vertices? _vBack, _vFront;
  final _plus = Paint()..blendMode = BlendMode.plus;
  final _fill = Paint();
  final _shadow = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _rim = Path();
  final _disc = Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: 1));
  final _m = Float64List(16);
  double _scrimHeight = -1;
  Shader? _topScrim, _bottomScrim;

  void dispose() {
    _vBack?.dispose();
    _vFront?.dispose();
  }

  void paint(Canvas canvas, double height, WarpFrame s) {
    final vp = Offset(196.5 + s.vanishShift, WarpMotion.vanishY(height));
    final warp = s.warp;
    final full = Rect.fromLTWH(0, 0, 393, height);

    // Backdrop: near black with a deep blue light at the end of the tunnel that brightens with speed.
    canvas.drawRect(full, _fill..color = warpBackground);
    _fill
      ..shader = ui.Gradient.radial(vp, 260, [
        _c(0x1B2A8F, .10 + .14 * warp),
        _c(0x1B2A8F, 0),
      ])
      ..color = const Color(0xFFFFFFFF);
    canvas.drawRect(full, _fill);
    _fill.shader = ui.Gradient.radial(vp, 140, [
      _c(0x2B3FD0, .03 + .05 * warp),
      _c(0x2B3FD0, 0),
    ]);
    canvas.drawRect(full, _fill);
    _fill.shader = null;

    // Coin placement and its depth in the tunnel.
    final coin = _Coin(s.pose, vp, s.hover, s.phase);
    final coinDepth = .115 * coin.z;
    final splits = coinDepth > .2;

    _back.n = 0;
    _front.n = 0;
    var fronts = 0;
    final trail = (s.speed.abs() * .24).clamp(.006, .85);
    final forward = s.speed >= 0;
    final shift = s.travel - s.travel.floorToDouble();
    final twinkleT = 2 * math.pi * s.phase / warpLoop;
    final pr = WarpArt.pr;
    for (var i = 0; i < WarpArt.count; i++) {
      var u = pr[i * 6 + 2] + shift;
      u -= u.floorToDouble();
      final z = 1.04 - u;
      if (splits && z < coinDepth) {
        _frontIdx[fronts++] = i;
        continue;
      }
      _streak(_back, i, z, trail, forward, vp, warp, twinkleT);
    }
    _vBack?.dispose();
    _vBack = _back.vertices();
    if (_vBack != null) canvas.drawVertices(_vBack!, BlendMode.dst, _plus);

    // Scrims keep the headline and the buttons legible over the streaks.
    if (_scrimHeight != height) {
      _scrimHeight = height;
      _topScrim = ui.Gradient.linear(Offset.zero, const Offset(0, 300), [
        _c(0x05060B, .78),
        _c(0x05060B, 0),
      ]);
      _bottomScrim = ui.Gradient.linear(
        Offset(0, height - 230),
        Offset(0, height),
        [_c(0x05060B, 0), _c(0x05060B, .7)],
      );
    }
    _fill.shader = _topScrim;
    canvas.drawRect(const Rect.fromLTWH(0, 0, 393, 300), _fill);
    _fill.shader = _bottomScrim;
    canvas.drawRect(Rect.fromLTWH(0, height - 230, 393, 230), _fill);
    _fill.shader = null;

    _drawCoin(canvas, coin, warp);

    for (var j = 0; j < fronts; j++) {
      final i = _frontIdx[j];
      var u = pr[i * 6 + 2] + shift;
      u -= u.floorToDouble();
      _streak(_front, i, 1.04 - u, trail, forward, vp, warp, twinkleT);
    }
    _vFront?.dispose();
    _vFront = _front.vertices();
    if (_vFront != null) canvas.drawVertices(_vFront!, BlendMode.dst, _plus);

    if (s.glint > .01) {
      final c = coin.center;
      final g = s.glint;
      final p = Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(c, 16, [
          _c(0xFFFFFF, .8 * g),
          _c(0x9FB2FF, 0),
        ]);
      canvas.drawCircle(c, 16, p);
      final line = Paint()
        ..blendMode = BlendMode.plus
        ..color = _c(0xFFFFFF, .9 * g);
      canvas.drawOval(
        Rect.fromCenter(center: c, width: 68 * g, height: 2.4),
        line,
      );
      canvas.drawOval(
        Rect.fromCenter(center: c, width: 2.4, height: 44 * g),
        line,
      );
    }
  }

  void _streak(
    _Mesh mesh,
    int i,
    double z,
    double trail,
    bool forward,
    Offset vp,
    double warp,
    double twinkleT,
  ) {
    final pr = WarpArt.pr;
    final tailZ = forward
        ? math.min(1.04, z + trail)
        : math.max(.04, z - trail);
    final reach = WarpArt.focal * pr[i * 6 + 1];
    final rho = reach / z, rhoTail = reach / tailZ;
    if (math.min(rho, rhoTail) > 560) return;
    final size = pr[i * 6 + 3];
    final fade = WarpMotion.smooth((1.04 - z) / .24);
    final twinkle = .78 + .22 * math.sin(twinkleT * (3 + i % 4) + 6.28 * size);
    final alpha = math.min(
      1.0,
      (.35 + .65 * size) * fade * (.8 + .45 * warp) * twinkle,
    );
    if (alpha < .01) return;
    var width = math.max(.9, (.5 + 1.4 * size) * (.4 + .6 * (1.04 - z)));
    if (size > .94) width *= 2.4;
    final cs = pr[i * 6 + 4], sn = pr[i * 6 + 5];
    final hx = vp.dx + cs * rho, hy = vp.dy + sn * rho;
    final tx = vp.dx + cs * rhoTail, ty = vp.dy + sn * rhoTail;
    final hex = WarpArt.hexes[i], core = WarpArt.cores[i];
    final length = (rho - rhoTail).abs();
    if (length > 3) {
      mesh.stroke(
        tx,
        ty,
        hx,
        hy,
        width * 2.6 + 1.2,
        _argb(hex, 0),
        _argb(hex, alpha * .16),
      );
      mesh.stroke(tx, ty, hx, hy, width, _argb(hex, 0), _argb(core, alpha));
    } else {
      if (size > .75) mesh.disc(hx, hy, width * 2, _argb(hex, alpha * .2));
      final c = _argb(core, alpha);
      mesh.stroke(tx, ty, hx, hy, width, c, c, tailCap: true);
    }
  }

  void _drawCoin(Canvas canvas, _Coin c, double warp) {
    final k = WarpArt.radius * c.scale, n = WarpArt.thickness / 2 * c.scale;
    final bounds = Rect.fromCircle(
      center: c.center,
      radius: k * 1.3 + n * 3 + 70 * c.scale + 10,
    );
    final layered = c.opacity < .999;
    if (c.opacity <= .001) return;
    if (layered)
      canvas.saveLayer(
        bounds,
        Paint()..color = Color.fromRGBO(255, 255, 255, c.opacity),
      );
    final front = c.e3.$3 < 0;
    final _V3 normal = front ? c.e3 : (-c.e3.$1, -c.e3.$2, -c.e3.$3);

    // Soft ambient shadow under the coin.
    _affine(
      c.e1.$1 * k * 1.1,
      c.e1.$2 * k * 1.1,
      c.e2.$1 * k * 1.1,
      c.e2.$2 * k * 1.1,
      c.center.dx - c.e3.$1 * n * 2,
      c.center.dy - c.e3.$2 * n * 2 + 10 * c.scale,
    );
    _shadow
      ..color = const Color(0x80000000)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        math.max(.1, 11 * c.scale),
      );
    canvas.drawPath(_disc.transform(_m), _shadow);

    // Reeded rim: one quad per facet on the side facing the camera.
    final ux = c.e1.$1 * k,
        uy = c.e1.$2 * k,
        vx = c.e2.$1 * k,
        vy = c.e2.$2 * k;
    final nx = c.e3.$1 * n, ny = c.e3.$2 * n;
    const step = 2 * math.pi / WarpArt.segments;
    for (var i = 0; i < WarpArt.segments; i++) {
      final a0 = i * step, mid = a0 + step / 2;
      final cm = math.cos(mid), sm = math.sin(mid);
      final _V3 radial = (
        cm * c.e1.$1 + sm * c.e2.$1,
        cm * c.e1.$2 + sm * c.e2.$2,
        cm * c.e1.$3 + sm * c.e2.$3,
      );
      if (radial.$3 > .02) continue;
      final lambert = math.max(0.0, _dot(radial, WarpArt.light));
      final spec = math
          .pow(math.max(0.0, _dot(radial, WarpArt.half)), 24)
          .toDouble();
      final ridge = i % 2 == 0 ? 1.0 : .74;
      final facing = math.max(0.0, -radial.$3);
      final g = math.min(
        1.0,
        (.40 + .42 * lambert + .22 * facing) * ridge * .92 + .55 * spec,
      );
      final cool = .14 * warp * (1 - lambert);
      _fill.color = Color.fromRGBO(
        ((g * .98 + cool * .3).clamp(0.0, 1.0) * 255).round(),
        ((g * .99 + cool * .45).clamp(0.0, 1.0) * 255).round(),
        ((g * 1.02 + cool).clamp(0.0, 1.0) * 255).round(),
        1,
      );
      final b0 = a0 - step * .3, b1 = a0 + step * 1.3;
      final p0x = c.center.dx + math.cos(b0) * ux + math.sin(b0) * vx;
      final p0y = c.center.dy + math.cos(b0) * uy + math.sin(b0) * vy;
      final p1x = c.center.dx + math.cos(b1) * ux + math.sin(b1) * vx;
      final p1y = c.center.dy + math.cos(b1) * uy + math.sin(b1) * vy;
      _rim
        ..reset()
        ..moveTo(p0x + nx, p0y + ny)
        ..lineTo(p1x + nx, p1y + ny)
        ..lineTo(p1x - nx, p1y - ny)
        ..lineTo(p0x - nx, p0y - ny)
        ..close();
      canvas.drawPath(_rim, _fill);
    }

    // The face, drawn in its own unit-circle coordinates.
    final side = front ? 1.0 : -1.0;
    _affine(
      side * c.e1.$1 * k,
      side * c.e1.$2 * k,
      c.e2.$1 * k,
      c.e2.$2 * k,
      c.center.dx + side * c.e3.$1 * n,
      c.center.dy + side * c.e3.$2 * n,
    );
    final _V3 e1 = (side * c.e1.$1, side * c.e1.$2, side * c.e1.$3);
    final hx = _dot(WarpArt.half, e1), hy = _dot(WarpArt.half, c.e2);
    final phi = math.atan2(hy, hx);
    var lx = _dot(WarpArt.light, e1), ly = _dot(WarpArt.light, c.e2);
    final ll = math.max(.0001, math.sqrt(lx * lx + ly * ly));
    lx /= ll;
    ly /= ll;
    final lambert = math.max(0.0, _dot(normal, WarpArt.light));
    canvas
      ..save()
      ..transform(_m);
    _drawFace(canvas, phi, lx, ly, lambert, warp);
    canvas.restore();
    if (layered) canvas.restore();
  }

  void _affine(double a, double b, double c, double d, double tx, double ty) {
    _m
      ..fillRange(0, 16, 0)
      ..[0] = a
      ..[1] = b
      ..[4] = c
      ..[5] = d
      ..[10] = 1
      ..[12] = tx
      ..[13] = ty
      ..[15] = 1;
  }

  static final _r1 = Matrix4Storage.rotation(0);

  Shader _conic(double angle) {
    Matrix4Storage.setRotation(_r1, angle);
    return ui.Gradient.sweep(
      Offset.zero,
      WarpArt.faceColors,
      WarpArt.faceStops,
      TileMode.clamp,
      0,
      2 * math.pi,
      _r1,
    );
  }

  void _ring(Canvas canvas, double r, Paint p) =>
      canvas.drawOval(Rect.fromCircle(center: Offset.zero, radius: r), p);

  void _drawFace(
    Canvas canvas,
    double phi,
    double lx,
    double ly,
    double lambert,
    double warp,
  ) {
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _conic(phi);
    canvas.drawPath(_disc, _fill);
    _fill.shader = null;
    // Lathe lines.
    _stroke
      ..shader = null
      ..strokeWidth = .012;
    for (var j = 0; j < 10; j++) {
      _stroke.color = j % 2 == 0
          ? const Color(0x0FFFFFFF)
          : const Color(0x0D000000);
      _ring(canvas, .12 + .085 * j, _stroke);
    }
    // Raised lip and the groove inside it.
    _stroke
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = .1
      ..shader = ui.Gradient.linear(
        Offset(lx * .95, ly * .95),
        Offset(-lx * .95, -ly * .95),
        const [Color(0x80FFFFFF), Color(0x00FFFFFF), Color(0x59000000)],
        const [0, .5, 1],
      );
    _ring(canvas, .95, _stroke);
    _stroke
      ..shader = null
      ..strokeWidth = .014
      ..color = const Color(0x4D000000);
    _ring(canvas, .888, _stroke);
    _stroke
      ..strokeWidth = .01
      ..color = const Color(0x59FFFFFF);
    _ring(canvas, .872, _stroke);

    // Embossed mark: a dark copy away from the light, a light copy toward it, then the mark itself.
    const d = .026;
    canvas
      ..save()
      ..translate(-lx * d, -ly * d);
    WarpArt.strokeMark(canvas, color: _c(0x2A2D33, .6));
    canvas
      ..restore()
      ..save()
      ..translate(lx * d, ly * d);
    WarpArt.strokeMark(canvas, color: const Color(0x8CFFFFFF));
    canvas.restore();
    WarpArt.strokeMark(canvas, shader: _conic(phi + math.pi / 2));

    // Shade by how much the face turns from the light; the warp's blue on the far edge.
    _fill.color = Color.fromRGBO(0, 0, 0, .5 * (1 - lambert));
    canvas.drawPath(_disc, _fill);
    if (warp > .01) {
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.radial(const Offset(0, -1), 1.3, [
          _c(0x6E86FF, .30 * warp),
          _c(0x6E86FF, 0),
        ]);
      canvas.drawPath(_disc, _fill);
      _fill.shader = null;
    }
    _stroke
      ..strokeWidth = .012
      ..color = const Color(0x80FFFFFF);
    _ring(canvas, .995, _stroke);
  }
}

/// A rotation about z as a column-major 4x4, reused.
abstract final class Matrix4Storage {
  static Float64List rotation(double a) {
    final m = Float64List(16);
    setRotation(m, a);
    return m;
  }

  static void setRotation(Float64List m, double a) {
    final c = math.cos(a), s = math.sin(a);
    m
      ..fillRange(0, 16, 0)
      ..[0] = c
      ..[1] = s
      ..[4] = -s
      ..[5] = c
      ..[10] = 1
      ..[15] = 1;
  }
}

/// Coin placement (weak perspective) and axes (Swift `CoinGeometry`).
class _Coin {
  _Coin(WarpPose pose, Offset vp, double hover, double phase) {
    final w = 2 * math.pi * phase / warpLoop;
    final y = pose.y + hover * 3 * math.sin(w);
    final roll = pose.roll + hover * .03 * math.sin(w + 1.3);
    final pitch = pose.pitch + hover * .02 * math.sin(2 * w);
    z = math.exp(pose.lnZ);
    scale = 1 / z;
    center = Offset(
      vp.dx + pose.x * scale,
      vp.dy + y * scale - pose.hop * scale,
    );
    _V3 rotate(_V3 v) {
      var (x, yy, zz) = v;
      // Twist about the face normal.
      (x, yy) = (
        x * math.cos(pose.twist) - yy * math.sin(pose.twist),
        x * math.sin(pose.twist) + yy * math.cos(pose.twist),
      );
      // Spin about the face's vertical axis.
      (x, zz) = (
        x * math.cos(pose.spin) + zz * math.sin(pose.spin),
        -x * math.sin(pose.spin) + zz * math.cos(pose.spin),
      );
      // Pitch: the top edge tips away from the camera.
      (yy, zz) = (
        yy * math.cos(pitch) + zz * math.sin(pitch),
        -yy * math.sin(pitch) + zz * math.cos(pitch),
      );
      // Roll about the view axis.
      (x, yy) = (
        x * math.cos(roll) - yy * math.sin(roll),
        x * math.sin(roll) + yy * math.cos(roll),
      );
      return (x, yy, zz);
    }

    e1 = rotate((1, 0, 0));
    e2 = rotate((0, 1, 0));
    e3 = rotate((0, 0, -1));
    opacity = 1 - .75 * WarpMotion.smooth((z - 3) / 6);
  }

  late final Offset center;
  late final double z, scale, opacity;
  late final _V3 e1, e2, e3;
}
