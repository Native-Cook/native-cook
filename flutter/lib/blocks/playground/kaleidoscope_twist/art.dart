import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'sim.dart';

typedef _K = KtConst;

/// Metrics of the view (KaleidoscopeTwistMetrics).
abstract final class KtMetrics {
  static const glass = [
    0xff2d55,
    0xffab1f,
    0x19d08f,
    0x2f6bff,
    0xa04dff,
    0x2fd7ff,
    0xff5fb0,
    0xffe03a,
  ];
  static const pale = [
    0xffd0da,
    0xfff0c8,
    0xd2ffef,
    0xd6e3ff,
    0xecd9ff,
    0xd9f8ff,
    0xffe0f0,
    0xfffbd6,
  ];
  static const deep = [
    0x5c0018,
    0x6a3300,
    0x00442c,
    0x0a1a66,
    0x2e0866,
    0x003f55,
    0x5e0a38,
    0x5f4a00,
  ];
  static const viewMax = 158.0;
  static const centerAt = .47;
  static const apexX = 0.0;
  static const apexY = .05 * _K.cellR;
  static const span = .95 * _K.cellR;
  static const swirl = .55;
  static const bezel = 10.0;
  static const ring = 22.0;
  static const knurls = 132;
  static const blades = 9;
  static const lightX = -.55;
  static const lightY = -.83;
  static const maxSpin = 9.0;
  static const grabMin = 18.0;
  static const pinchPower = 1.4;
  static const rubber = .3;
  static const userHold = 4.0;
  static const panSlop = 4.0;
  static const tapTime = .3;
  static const ink = 0xe9dcc0;
  static const muted = 0x8a7d66;
  static const faint = 0x5d5446;
  static const cellHalf = _K.cellR * 1.05;
}

typedef _M = KtMetrics;

/// Where the eyepiece sits on this screen.
class KtLayout {
  KtLayout(this.size, this.top, this.bottom)
    : viewR = math.max(
        1,
        math.min(_M.viewMax, size.width / 2 - _M.bezel - _M.ring - 16),
      ),
      cx = size.width / 2,
      cy = top + (size.height - top - bottom) * _M.centerAt {
    outerR = viewR + _M.bezel + _M.ring;
  }

  final Size size;
  final double top, bottom, viewR, cx, cy;
  late final double outerR;

  bool same(Size s, double t, double b) => s == size && t == top && b == bottom;
}

/// Two even counts either side of the morph, blended, with a swirl that peaks halfway.
(double, double, double) ktSegments(KtSim st, bool reduced) {
  final seg = math.max(_K.segMin - 1.5, math.min(_K.segMax + 1.5, st.seg));
  final lower = math.max(4.0, (seg / 2).floorToDouble() * 2);
  final t = (seg - lower) / 2;
  return (lower, t, reduced ? 0.0 : _M.swirl * math.sin(math.pi * t));
}

/// A hash of two integers to [0, 1), with JavaScript's 32-bit wrapping maths.
double ktHash(int a, int b) {
  var h = (a * 374761393 + b * 668265263) & 0xFFFFFFFF;
  h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
  h ^= h >> 16;
  return h / 4294967296;
}

/// The soft glow a Skia blur mask gives a disc of radius `ratio` σ: (location, strength) stops.
List<(double, double)> _blurredDisc(double ratio) {
  final outer = ratio + 3;
  const samples = 12, rings = 36, spokes = 48;
  final out = <(double, double)>[];
  for (var k = 0; k <= samples; k++) {
    final d = outer * k / samples;
    var sum = 0.0;
    for (var i = 0; i < rings; i++) {
      final rho = ratio * (i + .5) / rings;
      for (var j = 0; j < spokes; j++) {
        final th = 2 * math.pi * (j + .5) / spokes;
        final dx = rho * math.cos(th) - d;
        final dy = rho * math.sin(th);
        sum += math.exp(-(dx * dx + dy * dy) / 2) * rho;
      }
    }
    final v = sum * (ratio / rings) * (2 * math.pi / spokes) / (2 * math.pi);
    out.add((k / samples, math.min(1.0, v)));
  }
  return out;
}

/// Pieces are drawn in their own unit space (translate, rotate to the light, scale by the radius),
/// so every gradient is made once per tone and stroke widths are divided by the radius.
class _PieceShaders {
  _PieceShaders() {
    final beadProfile = _blurredDisc(1.3 / .55);
    final shardProfile = _blurredDisc(.87 / .5);
    const beadOuter = 1.3 + 3 * .55, shardOuter = .87 + 3 * .5;
    for (var t = 0; t < _K.tones; t++) {
      beadGlow.add(
        ui.Gradient.radial(
          Offset.zero,
          beadOuter,
          [for (final s in beadProfile) rgb(_M.glass[t], .32 * s.$2)],
          [for (final s in beadProfile) s.$1],
        ),
      );
      shardGlow.add(
        ui.Gradient.radial(
          Offset.zero,
          shardOuter,
          [for (final s in shardProfile) rgb(_M.glass[t], .26 * s.$2)],
          [for (final s in shardProfile) s.$1],
        ),
      );
      beadBody.add(
        ui.Gradient.radial(
          const Offset(light * .35, 0),
          1.25,
          [rgb(_M.pale[t], .94), rgb(_M.glass[t], .94), rgb(_M.deep[t], .94)],
          [0, .45, 1],
        ),
      );
      shardBody.add(
        ui.Gradient.linear(
          const Offset(light, 0),
          const Offset(-light, 0),
          [rgb(_M.pale[t], .82), rgb(_M.glass[t], .82), rgb(_M.deep[t], .82)],
          [0, .5, 1],
        ),
      );
    }
  }

  /// The light vector's length (the metrics' direction is not quite a unit vector).
  static const light = .99574;
  static const beadOuter = 1.3 + 3 * .55, shardOuter = .87 + 3 * .5;
  final beadGlow = <Shader>[],
      shardGlow = <Shader>[],
      beadBody = <Shader>[],
      shardBody = <Shader>[];
}

/// Draws the room, the object cell, the iris, the brass and the type.
class KtArt {
  static _PieceShaders? _shadersCache;
  static _PieceShaders get _shaders => _shadersCache ??= _PieceShaders();

  ui.Image? _backdrop;
  double _backdropScale = 0;
  ui.Picture? _room, _glass, _brass;
  KtLayout? _layout;
  ui.Image? _cell;
  final _fill = Paint();
  final _plus = Paint()..blendMode = BlendMode.plus;
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _arc = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _path = Path();
  final _knurlDark = Float32List(_M.knurls * 4),
      _knurlLight = Float32List(_M.knurls * 4);
  final _darkPaint = Paint()
    ..color = rgb(0x2a1a06, .55)
    ..strokeWidth = 1.3;
  final _lightPaint = Paint()
    ..color = rgb(0xfff2c8, .35)
    ..strokeWidth = .8;

  void dispose() {
    _backdrop?.dispose();
    _cell?.dispose();
    _dropLayout();
  }

  void _dropLayout() {
    _room?.dispose();
    _glass?.dispose();
    _brass?.dispose();
    _room = _glass = _brass = null;
  }

  // MARK: static layers

  static Rect _square(double x, double y, double r) =>
      Rect.fromCircle(center: Offset(x, y), radius: r);

  /// The frosted diffuser behind the pieces, baked once per scale.
  ui.Image _backdropAt(double scale) {
    if (_backdrop != null && _backdropScale == scale) return _backdrop!;
    _backdrop?.dispose();
    const half = _M.cellHalf, R = _K.cellR;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)
      ..scale(scale)
      ..translate(half, half);
    c.drawRect(
      const Rect.fromLTWH(-R * 1.5, -R * 1.5, R * 3, R * 3),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          R * 1.4,
          [rgb(0x22184a), rgb(0x100c2a), rgb(0x06050f)],
          [0, .55, 1],
        ),
    );
    for (final (fx, fy, fr, col) in const [
      (-.4, -.5, .5, 0x4a2a8a),
      (.5, -.2, .42, 0x123f6a),
      (-.1, .45, .55, 0x3a1450),
      (.35, .6, .3, 0x0f4a52),
    ]) {
      c.drawCircle(
        Offset(fx * R, fy * R),
        fr * R,
        Paint()
          ..color = rgb(col, .35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, fr * R * .6),
      );
    }
    final pic = rec.endRecording();
    final side = (2 * half * scale).ceil();
    _backdrop = pic.toImageSync(side, side);
    pic.dispose();
    _backdropScale = scale;
    return _backdrop!;
  }

  void _ensureLayout(KtLayout layout) {
    if (identical(layout, _layout)) return;
    _dropLayout();
    _layout = layout;
    final size = layout.size;
    final cx = layout.cx, cy = layout.cy, viewR = layout.viewR;

    var rec = ui.PictureRecorder();
    var c = Canvas(rec);
    c.drawRect(Offset.zero & size, Paint()..color = rgb(0x0b090d));
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx, cy - 20),
          math.max(size.width, size.height) * .75,
          [rgb(0x241c22), rgb(0x120e13), rgb(0x070608)],
          [0, .4, 1],
        ),
    );
    c.drawCircle(
      Offset(cx, cy + 16),
      layout.outerR + 6,
      Paint()
        ..color = rgb(0, .6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    _room = rec.endRecording();

    // The window's fall-off and the glass's catchlight.
    rec = ui.PictureRecorder();
    c = Canvas(rec);
    c.drawCircle(
      Offset(cx, cy),
      viewR + 1,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx, cy),
          viewR,
          [rgb(0, 0), rgb(0, 0), rgb(0, .45), rgb(0, .92)],
          [0, .6, .88, 1],
        ),
    );
    c.drawArc(
      _square(cx, cy, viewR * .82),
      198 * math.pi / 180,
      52 * math.pi / 180,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = rgb(0xffffff, .07)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    _glass = rec.endRecording();

    // The brass bezel and ring (the knurls and the index turn with the chamber).
    rec = ui.PictureRecorder();
    c = Canvas(rec);
    final center = Offset(cx, cy);
    Shader brass(double deg) {
      final m = Float64List(16)
        ..[10] = 1
        ..[15] = 1;
      final a = deg * math.pi / 180, co = math.cos(a), si = math.sin(a);
      m[0] = co;
      m[1] = si;
      m[4] = -si;
      m[5] = co;
      m[12] = cx - co * cx + si * cy;
      m[13] = cy - si * cx - co * cy;
      return ui.Gradient.sweep(
        center,
        _brassColors,
        _brassStops,
        TileMode.clamp,
        0,
        math.pi * 2,
        m,
      );
    }

    final stroke = Paint()..style = PaintingStyle.stroke;
    c.drawCircle(
      center,
      viewR + _M.bezel / 2,
      stroke
        ..shader = brass(-30)
        ..strokeWidth = _M.bezel,
    );
    final ringR = viewR + _M.bezel + _M.ring / 2;
    c.drawCircle(
      center,
      ringR,
      stroke
        ..shader = brass(-20)
        ..strokeWidth = _M.ring,
    );
    stroke.shader = null;
    c.drawCircle(center, ringR, stroke..color = rgb(0, .22));
    c.drawCircle(
      center,
      viewR + _M.bezel,
      stroke
        ..color = rgb(0x1d1206, .9)
        ..strokeWidth = 1.4,
    );
    c.drawCircle(
      center,
      viewR + .5,
      stroke
        ..color = rgb(0x120b03)
        ..strokeWidth = 1.6,
    );
    c.drawCircle(
      center,
      viewR + _M.bezel + _M.ring,
      stroke
        ..color = rgb(0x1d1206, .9)
        ..strokeWidth = 1.4,
    );
    final outer = viewR + _M.bezel + _M.ring + .4;
    c.drawArc(
      _square(cx, cy, outer),
      200 * math.pi / 180,
      70 * math.pi / 180,
      false,
      stroke
        ..color = rgb(0xfff4d0, .55)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
    _brass = rec.endRecording();
  }

  static final _brassColors = [
    rgb(0x5b3d15),
    rgb(0xc99a45),
    rgb(0xfff0c0),
    rgb(0xb8862f),
    rgb(0x4a3010),
    rgb(0xa9782a),
    rgb(0xf4d690),
    rgb(0x7b5620),
    rgb(0x5b3d15),
  ];
  static const _brassStops = [0.0, .12, .2, .32, .5, .64, .72, .86, 1.0];

  static final _irisColors = [
    rgb(0x26262c),
    rgb(0x4b4b54),
    rgb(0x1b1b20),
    rgb(0x3d3d45),
    rgb(0x26262c),
  ];
  static const _irisStops = [0.0, .25, .5, .75, 1.0];

  // MARK: the cell

  /// The object cell this frame: the diffuser and every piece, as an image 2 cellHalf pt square.
  ui.Image cellImage(KtSim st, double scale) {
    const half = _M.cellHalf;
    final backdrop = _backdropAt(scale);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)
      ..scale(scale)
      ..translate(half, half);
    const box = Rect.fromLTWH(-half, -half, 2 * half, 2 * half);
    c
      ..clipRect(box)
      ..drawImageRect(
        backdrop,
        Rect.fromLTWH(
          0,
          0,
          backdrop.width.toDouble(),
          backdrop.height.toDouble(),
        ),
        box,
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..filterQuality = FilterQuality.low,
      );
    final ca = math.cos(st.angle), sa = math.sin(st.angle);
    final lx = ca * _M.lightX + sa * _M.lightY;
    final ly = -sa * _M.lightX + ca * _M.lightY;
    final phi = math.atan2(ly, lx);
    for (final kind in const [_K.shard, _K.bead, _K.seed]) {
      for (var i = 0; i < st.count; i++) {
        if (st.kind[i] != kind) continue;
        final r = st.grownRadius(i);
        c
          ..save()
          ..translate(st.x[i], st.y[i])
          ..rotate(phi)
          ..scale(r);
        if (kind == _K.shard) {
          _shard(c, r, st.ang[i] - phi, st.tone[i], st.shape[i]);
        } else if (kind == _K.bead) {
          _bead(c, r, st.tone[i]);
        } else {
          c
            ..drawCircle(
              Offset.zero,
              1,
              _fill..color = rgb(_M.glass[st.tone[i]], .95),
            )
            ..drawCircle(
              const Offset(.4 * _PieceShaders.light, 0),
              .35,
              _fill..color = rgb(0xffffff, .85),
            );
        }
        c.restore();
      }
    }
    final pic = rec.endRecording();
    final side = (2 * half * scale).ceil();
    final image = pic.toImageSync(side, side);
    pic.dispose();
    return image;
  }

  void _bead(Canvas c, double r, int tone) {
    final s = _shaders;
    c.drawCircle(
      Offset.zero,
      _PieceShaders.beadOuter,
      _plus..shader = s.beadGlow[tone],
    );
    _fill.color = const Color(0xFFFFFFFF);
    c.drawCircle(Offset.zero, 1, _fill..shader = s.beadBody[tone]);
    _fill.shader = null;
    // Light focused through the bead lands on its far side (the light is along +x here).
    c.drawArc(
      const Rect.fromLTWH(-.66, -.66, 1.32, 1.32),
      (180 - 38) * math.pi / 180,
      76 * math.pi / 180,
      false,
      _arc
        ..color = rgb(_M.pale[tone], .75)
        ..strokeWidth = .16,
    );
    c.drawCircle(
      const Offset(.42 * _PieceShaders.light, 0),
      .2,
      _fill..color = rgb(0xffffff, .9),
    );
    c.drawCircle(
      Offset.zero,
      1 - .4 / r,
      _stroke
        ..color = rgb(_M.deep[tone], .6)
        ..strokeWidth = .8 / r,
    );
  }

  void _shard(Canvas c, double r, double ang, int tone, int shape) {
    final s = _shaders;
    final n = 5 + shape % 2;
    _path.reset();
    for (var k = 0; k < n; k++) {
      final a = ang + (k + (ktHash(shape, k) - .5) * .55) * 2 * math.pi / n;
      final d = .72 + .3 * ktHash(shape, k + 9);
      if (k == 0) {
        _path.moveTo(math.cos(a) * d, math.sin(a) * d);
      } else {
        _path.lineTo(math.cos(a) * d, math.sin(a) * d);
      }
    }
    _path.close();
    c.drawCircle(
      Offset.zero,
      _PieceShaders.shardOuter,
      _plus..shader = s.shardGlow[tone],
    );
    _fill.color = const Color(0xFFFFFFFF);
    c.drawPath(_path, _fill..shader = s.shardBody[tone]);
    _fill.shader = null;
    c.drawPath(
      _path,
      _stroke
        ..color = rgb(_M.pale[tone], .7)
        ..strokeWidth = .9 / r,
    );
  }

  // MARK: frame

  /// The whole frame; [window] draws the mirrored cell (the shader) in the window.
  void paint(Canvas canvas, KtLayout layout, KtSim st, void Function() window) {
    _ensureLayout(layout);
    canvas.drawPicture(_room!);
    window();
    canvas.drawPicture(_glass!);
    _iris(canvas, layout, st.iris);
    canvas.drawPicture(_brass!);
    _knurls(canvas, layout, st.angle);
    _type(canvas, layout, st.facets);
  }

  void _iris(Canvas c, KtLayout layout, double open) {
    if (open >= .999) return;
    final cx = layout.cx, cy = layout.cy, viewR = layout.viewR;
    final a = viewR * 1.02 * open;
    final turn = (1 - open) * .9;
    _path
      ..reset()
      ..fillType = PathFillType.evenOdd
      ..addOval(_square(cx, cy, viewR + 1));
    for (var k = 0; k <= _M.blades; k++) {
      final t = turn + k * 2 * math.pi / _M.blades;
      if (k == 0) {
        _path.moveTo(cx + math.cos(t) * a, cy + math.sin(t) * a);
      } else {
        _path.lineTo(cx + math.cos(t) * a, cy + math.sin(t) * a);
      }
    }
    _path.close();
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.sweep(Offset(cx, cy), _irisColors, _irisStops);
    c.drawPath(_path, _fill);
    _fill.shader = null;
    _path.fillType = PathFillType.nonZero;
    for (var k = 0; k < _M.blades; k++) {
      final t = turn + k * 2 * math.pi / _M.blades;
      final t1 = t + 1.25;
      final mid = a + (viewR - a) * .75;
      _path
        ..reset()
        ..moveTo(cx + math.cos(t) * a, cy + math.sin(t) * a)
        ..quadraticBezierTo(
          cx + math.cos(t + .55) * mid,
          cy + math.sin(t + .55) * mid,
          cx + math.cos(t1) * (viewR + 1),
          cy + math.sin(t1) * (viewR + 1),
        );
      c.drawPath(
        _path,
        _stroke
          ..color = rgb(0x0b0b0e, .9)
          ..strokeWidth = 1.2,
      );
      c
        ..save()
        ..translate(.6, .6)
        ..drawPath(
          _path,
          _stroke
            ..color = rgb(0x9a9aa6, .5)
            ..strokeWidth = .6,
        )
        ..restore();
    }
  }

  void _knurls(Canvas c, KtLayout layout, double angle) {
    final cx = layout.cx, cy = layout.cy, viewR = layout.viewR;
    final r0 = viewR + _M.bezel + 3, r1 = viewR + _M.bezel + _M.ring - 3;
    for (var k = 0; k < _M.knurls; k++) {
      final t = angle + k * 2 * math.pi / _M.knurls;
      final u = t + .012;
      final ct = math.cos(t),
          st = math.sin(t),
          cu = math.cos(u),
          su = math.sin(u);
      _knurlDark
        ..[k * 4] = cx + ct * r0
        ..[k * 4 + 1] = cy + st * r0
        ..[k * 4 + 2] = cx + ct * r1
        ..[k * 4 + 3] = cy + st * r1;
      _knurlLight
        ..[k * 4] = cx + cu * r0
        ..[k * 4 + 1] = cy + su * r0
        ..[k * 4 + 2] = cx + cu * r1
        ..[k * 4 + 3] = cy + su * r1;
    }
    c
      ..drawRawPoints(ui.PointMode.lines, _knurlDark, _darkPaint)
      ..drawRawPoints(ui.PointMode.lines, _knurlLight, _lightPaint);
    final ringR = viewR + _M.bezel + _M.ring / 2;
    final tick = angle - math.pi / 2;
    final ix = cx + math.cos(tick) * ringR, iy = cy + math.sin(tick) * ringR;
    c
      ..drawCircle(Offset(ix, iy), 3.2, _fill..color = rgb(0x2a1a06, .85))
      ..drawCircle(
        Offset(ix - .6, iy - .6),
        1.4,
        _fill..color = rgb(0xfff2c8, .5),
      );
  }

  static TextStyle _avenir(
    double size,
    int color, {
    required bool demi,
    double kerning = 0,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: demi ? 'AvenirNext-DemiBold' : 'AvenirNext-Medium',
    fontFamilyFallback: const ['Avenir Next', 'Avenir'],
    fontWeight: demi ? FontWeight.w600 : FontWeight.w500,
    fontSize: size,
    letterSpacing: kerning,
    color: rgb(color),
    fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
  );

  static final _label = _avenir(12, _M.muted, demi: true, kerning: 3.2);
  static final _count = _avenir(
    40,
    _M.ink,
    demi: true,
    kerning: 2,
    tabular: true,
  );
  static final _caption = _avenir(12, _M.muted, demi: false, kerning: 1.6);
  static final _hint = _avenir(13, _M.faint, demi: false);

  void _type(Canvas c, KtLayout layout, int facets) {
    final w = layout.size.width;
    final label = textPainter('KALEIDOSCOPE', _label);
    label.paint(c, Offset((w - label.width) / 2, layout.top + 18));
    final count = textPainter(facets < 10 ? '0$facets' : '$facets', _count);
    final caption = textPainter('MIRROR SEGMENTS', _caption);
    final y = layout.cy + layout.outerR + 30;
    count.paint(c, Offset((w - count.width) / 2, y));
    caption.paint(c, Offset((w - caption.width) / 2, y + count.height + 2));
    final hint = textPainter(
      'Drag to turn · Pinch for mirrors · Tap to drop a bead',
      _hint,
      width: w - 48,
      align: TextAlign.center,
    );
    hint.paint(
      c,
      Offset(24, layout.size.height - layout.bottom - 22 - hint.height),
    );
  }

  /// Keeps this frame's cell image (the previous one is disposed).
  void keepCell(ui.Image image) {
    _cell?.dispose();
    _cell = image;
  }

  ui.Image? get cell => _cell;
}
