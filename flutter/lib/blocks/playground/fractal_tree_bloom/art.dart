import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'sim.dart';

typedef _S = FractalTreeBloomSimTuning;

/// The sprite sheet, drawn once at 3x: two blossoms, a leaf, a petal and a snowflake, 64 pt cells.
/// The leaf and the petal are grey, so the atlas colour multiplies them by their tint.
abstract final class FractalTreeBloomSprites {
  static const cell = 64.0;
  static const scale = 3.0;
  static const blossomA = 0, blossomB = 1, leaf = 2, petal = 3, snow = 4;
  static ui.Image? _sheet;

  static ui.Image get sheet => _sheet ??= _draw();

  static ui.Image _draw() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    const c = cell / 2;
    void at(int index, void Function() draw) {
      canvas
        ..save()
        ..translate(index * cell, 0);
      draw();
      canvas.restore();
    }

    at(blossomA, () => _blossom(canvas, 0xfbe6ee, 0xffffff, 0xc2486c));
    at(blossomB, () => _blossom(canvas, 0xf3a9c0, 0xfcd9e4, 0x9c2f55));
    // The leaf: an almond with a midrib, in greys so it can be tinted.
    at(leaf, () {
      final path = Path()
        ..moveTo(c, c - 28)
        ..cubicTo(c + 17, c - 14, c + 15, c + 14, c, c + 28)
        ..cubicTo(c - 15, c + 14, c - 17, c - 14, c, c - 28)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(c - 16, c),
            const Offset(c + 16, c),
            [rgb(0xffffff), rgb(0xb8b8b8)],
          ),
      );
      canvas.drawLine(
        const Offset(c, c - 24),
        const Offset(c, c + 27),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color.fromRGBO(80, 80, 80, 0.55),
      );
    });
    // A single petal, white, to be tinted.
    at(petal, () {
      canvas.drawOval(
        const Rect.fromLTWH(c - 13, c - 18, 26, 36),
        Paint()
          ..shader = ui.Gradient.radial(const Offset(c, c + 8), 22, [
            rgb(0xffffff),
            rgb(0xe9e9e9),
          ]),
      );
    });
    // A snowflake: a soft round flake.
    at(snow, () {
      canvas.drawCircle(
        const Offset(c, c),
        20,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(c, c),
            20,
            [const Color(0xFFFFFFFF), const Color(0x00FFFFFF)],
            [0.35, 1],
          ),
      );
    });
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (cell * 5 * scale).round(),
      (cell * scale).round(),
    );
    picture.dispose();
    return image;
  }

  /// Blossoms: five rounded petals around a deep centre with stamens.
  static void _blossom(Canvas canvas, int outer, int inner, int heart) {
    const c = cell / 2;
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(c, c),
        30,
        [rgb(inner), rgb(outer)],
        [0.15, 1],
      );
    for (var k = 0; k < 5; k++) {
      final a = k / 5 * math.pi * 2 - math.pi / 2;
      final m = Matrix4.translationValues(
        c + math.cos(a) * 13,
        c + math.sin(a) * 13,
        0,
      )..rotateZ(a + math.pi / 2);
      final petal = Path()..addOval(const Rect.fromLTWH(-10, -14, 20, 27));
      canvas.drawPath(petal.transform(m.storage), paint);
    }
    canvas.drawCircle(const Offset(c, c), 5.5, Paint()..color = rgb(heart));
    final stamen = Paint()..color = rgb(0xf6d36b);
    for (var k = 0; k < 7; k++) {
      final a = k / 7 * math.pi * 2;
      canvas.drawCircle(
        Offset(c + math.cos(a) * 7.5, c + math.sin(a) * 7.5),
        1.6,
        stamen,
      );
    }
  }
}

/// Draws one frame: the backdrop, the branches, the foliage, what falls, the seed and the type.
class FractalTreeBloomPainter extends CustomPainter {
  FractalTreeBloomPainter(
    this.engine,
    this.insets,
    this.seedLabel,
    Listenable repaint,
  ) : super(repaint: repaint);

  /// The engine to draw (the live one or a frozen preview), read at paint time.
  final FractalTreeBloomEngine? Function() engine;
  final EdgeInsets insets;
  final String seedLabel;

  // Colours by season (spring, summer, autumn, winter): sky top and bottom, hills, ground, bark.
  static const skyTop = [
    [0.96, 0.84, 0.82],
    [0.72, 0.86, 0.9],
    [0.93, 0.66, 0.47],
    [0.47, 0.55, 0.66],
  ];
  static const skyLow = [
    [0.99, 0.94, 0.89],
    [0.97, 0.95, 0.85],
    [0.99, 0.88, 0.74],
    [0.8, 0.85, 0.9],
  ];
  static const hills = [
    [0.82, 0.86, 0.74],
    [0.6, 0.74, 0.6],
    [0.82, 0.6, 0.42],
    [0.78, 0.82, 0.88],
  ];
  static const groundColors = [
    [0.56, 0.7, 0.45],
    [0.38, 0.56, 0.32],
    [0.62, 0.45, 0.27],
    [0.93, 0.95, 0.97],
  ];
  static const bark = [
    [0.3, 0.22, 0.2],
    [0.27, 0.21, 0.17],
    [0.28, 0.19, 0.15],
    [0.22, 0.2, 0.21],
  ];
  // Leaves: summer greens, then autumn gold, orange and crimson.
  static const greenA = [0.36, 0.6, 0.3];
  static const greenB = [0.2, 0.46, 0.27];
  static const gold = [0.93, 0.68, 0.18];
  static const orange = [0.89, 0.42, 0.13];
  static const crimson = [0.72, 0.16, 0.14];

  static const seasons = ['Spring', 'Summer', 'Autumn', 'Winter'];
  // Reanimated's default timing curve for the season's name.
  static const _fade = Cubic(0.455, 0.03, 0.515, 0.955);

  // Scratch colour triples (no lists per site or sprite).
  static final _a = Float64List(3), _b = Float64List(3), _c = Float64List(3);
  static final _d = Float64List(3), _e = Float64List(3);

  static void mix3(List<double> a, List<double> b, double t, Float64List out) {
    final a0 = a[0], a1 = a[1], a2 = a[2];
    out[0] = a0 + (b[0] - a0) * t;
    out[1] = a1 + (b[1] - a1) * t;
    out[2] = a2 + (b[2] - a2) * t;
  }

  /// A colour from a four-season table at season s (0…4, wrapping), eased between seasons.
  static void seasonal(List<List<double>> table, double s, Float64List out) {
    if (!s.isFinite) {
      mix3(table[0], table[0], 0, out);
      return;
    }
    final w = s - 4 * (s / 4).floorToDouble();
    final i = w.floor() % 4;
    final f = w - w.floorToDouble();
    final e = f * f * (3 - 2 * f);
    mix3(table[i], table[(i + 1) % 4], e, out);
  }

  static double smooth(double a, double b, double x) {
    final t = math.min(1.0, math.max(0.0, (x - a) / (b - a)));
    return t * t * (3 - 2 * t);
  }

  static int _byte(double v) => (v.clamp(0.0, 1.0) * 255).round();

  /// Each channel rounded to a byte, as RN's `css`.
  static Color color(List<double> c, [double a = 1]) =>
      Color.fromARGB(_byte(a), _byte(c[0]), _byte(c[1]), _byte(c[2]));

  static int argb(List<double> c, double a) =>
      _byte(a) << 24 | _byte(c[0]) << 16 | _byte(c[1]) << 8 | _byte(c[2]);

  /// The autumn colour of a site or a falling leaf.
  static void autumn(double hue, Float64List out) {
    if (hue < 0.34) return mix3(gold, orange, hue / 0.34 * 0.5, out);
    if (hue < 0.7) return mix3(orange, gold, (hue - 0.34) * 0.6, out);
    mix3(crimson, orange, (hue - 0.7) * 1.2, out);
  }

  // Paths that only depend on the size; paints and buffers reused every frame.
  static Size? _pathsFor;
  static double _pathsBase = 0;
  static final _hill0 = Path(), _hill1 = Path(), _mound = Path();
  static final _fill = Paint();
  static final _shade = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  static final _seedShadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  static final _mesh = Paint();
  static final _atlas = Paint()..filterQuality = FilterQuality.low;
  static final _layer = Paint();
  static const _maxSprites = 900 * 2 + _S.maxParticles;
  static final _xf = Float32List(_maxSprites * 4);
  static final _rects = Float32List(_maxSprites * 4);
  static final _colors = Int32List(_maxSprites);
  static Float32List? _pos;
  static Int32List? _vcol;
  static Uint16List? _idx;
  static ui.Vertices? _vertices;
  static int _sprites = 0;

  void _paths(Size size, FractalTreeBloomGround ground) {
    if (_pathsFor == size && _pathsBase == ground.base) return;
    _pathsFor = size;
    _pathsBase = ground.base;
    final width = size.width, height = size.height;
    for (var layer = 0; layer < 2; layer++) {
      final path = layer == 0 ? _hill0 : _hill1;
      path
        ..reset()
        ..moveTo(0, height);
      final top = ground.base - (layer == 0 ? 120 : 70);
      for (var k = 0; k <= 24; k++) {
        final x = k / 24 * width;
        final y =
            top -
            (layer == 0 ? 38 : 26) *
                math.sin(
                  k / 24 * math.pi * (layer == 0 ? 1.3 : 2.1) +
                      (layer == 0 ? 0.6 : 2.4),
                );
        path.lineTo(x, y);
      }
      path
        ..lineTo(width, height)
        ..close();
    }
    _mound
      ..reset()
      ..moveTo(0, height);
    for (var k = 0; k <= 40; k++) {
      final x = k / 40 * width;
      _mound.lineTo(x, ground.y(x));
    }
    _mound
      ..lineTo(width, height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = engine();
    canvas.drawColor(rgb(0xf6e6df), BlendMode.src);
    if (e == null || e.tree == null) return;
    final sea = e.season;
    _backdrop(canvas, size, e, sea);
    _branches(canvas, e, sea);
    _sprites = 0;
    _foliage(e, sea);
    _particles(e);
    if (_sprites > 0) {
      canvas.drawRawAtlas(
        FractalTreeBloomSprites.sheet,
        Float32List.sublistView(_xf, 0, _sprites * 4),
        Float32List.sublistView(_rects, 0, _sprites * 4),
        Int32List.sublistView(_colors, 0, _sprites),
        BlendMode.modulate,
        null,
        _atlas,
      );
    }
    _seed(canvas, e);
    _type(canvas, size, e);
  }

  /// Sky, sun, far hills, the mound and the tree's shade on it.
  void _backdrop(
    Canvas canvas,
    Size size,
    FractalTreeBloomEngine e,
    double sea,
  ) {
    final width = size.width, height = size.height;
    final ground = e.ground;
    _paths(size, ground);
    final full = Offset.zero & size;
    seasonal(skyTop, sea, _a);
    seasonal(skyLow, sea, _b);
    canvas.drawRect(
      full,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, ground.base), [
          color(_a),
          color(_b),
        ]),
    );
    // A low, soft sun behind the crown.
    canvas.drawRect(
      full,
      _fill
        ..shader = ui.Gradient.radial(
          Offset(width * 0.72, height * 0.3),
          width * 0.55,
          [color(_b, 0.85), color(_b, 0)],
        ),
    );
    // Two far hills, paler with distance.
    seasonal(hills, sea, _c);
    _fill.shader = null;
    canvas
      ..drawPath(_hill0, _fill..color = color(_c, 0.42))
      ..drawPath(_hill1, _fill..color = color(_c, 0.7));
    // The mound, with a lit crest.
    seasonal(groundColors, sea, _a);
    _d
      ..[0] = _a[0] * 0.72
      ..[1] = _a[1] * 0.72
      ..[2] = _a[2] * 0.74;
    canvas.drawPath(
      _mound,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(
          Offset(0, ground.base - ground.bump),
          Offset(0, height),
          [color(_a), color(_d)],
        ),
    );
    _fill.shader = null;
    // The crown's shade on the ground, as wide as the crown.
    final g = math.min(1.0, e.growth / (_S.maxDepth + 1));
    if (g > 0.05) {
      final r = width * 0.36 * g;
      canvas.drawOval(
        Rect.fromLTWH(e.rootX - r + 14, e.rootY - 9, r * 2, 22),
        _shade..color = Color.fromRGBO(30, 24, 20, 0.22 * g),
      );
    }
  }

  /// The branches: tapered quads lit on one side (colours across each), with snow on top in winter.
  void _branches(Canvas canvas, FractalTreeBloomEngine e, double sea) {
    final tree = e.tree!;
    if (e.growth <= 0.001) return;
    if (_pos == null || _pos!.length != tree.count * 8) {
      _pos = Float32List(tree.count * 8);
      _vcol = Int32List(tree.count * 4);
      final idx = _idx = Uint16List(tree.count * 6);
      for (var i = 0; i < tree.count; i++) {
        final v = i * 4, n = i * 6;
        idx[n] = v;
        idx[n + 1] = v + 1;
        idx[n + 2] = v + 2;
        idx[n + 3] = v + 1;
        idx[n + 4] = v + 3;
        idx[n + 5] = v + 2;
      }
    }
    final pos = _pos!, cols = _vcol!;
    seasonal(bark, sea, _a);
    final w = sea - 4 * (sea / 4).floorToDouble();
    final snow = smooth(2.75, 3.2, w) * (1 - smooth(3.6, 4, w));
    for (var i = 0; i < tree.count; i++) {
      final v = i * 4;
      final bx = tree.bx[i], by = tree.by[i];
      var dx = tree.tx[i] - bx, dy = tree.ty[i] - by;
      final len = math.sqrt(dx * dx + dy * dy);
      if (len < 0.2) {
        for (var k = 0; k < 4; k++) {
          pos[(v + k) * 2] = bx;
          pos[(v + k) * 2 + 1] = by;
        }
        continue;
      }
      dx /= len;
      dy /= len;
      // Normal to the left of the branch.
      final nx = dy, ny = -dx;
      final h0 = tree.w0[i] / 2, h1 = tree.w1[i] / 2;
      // Reach back into the parent a little so joints close up.
      final back = tree.depth[i] == 0 ? 0.0 : h0 * 0.9;
      pos[v * 2] = bx - dx * back + nx * h0;
      pos[v * 2 + 1] = by - dy * back + ny * h0;
      pos[v * 2 + 2] = bx - dx * back - nx * h0;
      pos[v * 2 + 3] = by - dy * back - ny * h0;
      pos[v * 2 + 4] = tree.tx[i] + nx * h1;
      pos[v * 2 + 5] = tree.ty[i] + ny * h1;
      pos[v * 2 + 6] = tree.tx[i] - nx * h1;
      pos[v * 2 + 7] = tree.ty[i] - ny * h1;
      // Light from the upper left: the side facing it is lighter. Snow lies on the side facing up.
      for (var side = 0; side < 2; side++) {
        final sx = side == 0 ? nx : -nx;
        final sy = side == 0 ? ny : -ny;
        final lit = 0.78 + 0.42 * math.max(0.0, -0.62 * sx - 0.78 * sy);
        final up =
            math.max(0.0, -sy) * snow * (tree.depth[i] < _S.maxDepth ? 1 : 0.5);
        final col =
            0xFF000000 |
            _byte(_a[0] * lit * (1 - up) + 0.97 * up) << 16 |
            _byte(_a[1] * lit * (1 - up) + 0.98 * up) << 8 |
            _byte(_a[2] * lit * (1 - up) + 1 * up);
        cols[v + side] = col;
        cols[v + side + 2] = col;
      }
    }
    _vertices?.dispose();
    _vertices = ui.Vertices.raw(
      VertexMode.triangles,
      pos,
      colors: cols,
      indices: _idx,
    );
    canvas.drawVertices(_vertices!, BlendMode.dst, _mesh);
  }

  /// Queues a sprite with the atlas transform (scos, ssin, tx, ty) of the RN version.
  static void _sprite(
    int cell,
    double cs,
    double sn,
    double tx,
    double ty,
    int argb,
  ) {
    if (_sprites >= _maxSprites) return;
    const k = 1 / FractalTreeBloomSprites.scale;
    const px = FractalTreeBloomSprites.cell * FractalTreeBloomSprites.scale;
    final n = _sprites * 4;
    _xf[n] = cs * k;
    _xf[n + 1] = sn * k;
    _xf[n + 2] = tx;
    _xf[n + 3] = ty;
    _rects[n] = cell * px;
    _rects[n + 1] = 0;
    _rects[n + 2] = cell * px + px;
    _rects[n + 3] = px;
    _colors[_sprites] = argb;
    _sprites += 1;
  }

  /// Blossoms and leaves at their sites, each reading the season a little late.
  void _foliage(FractalTreeBloomEngine e, double sea) {
    final tree = e.tree!;
    if (e.growth < _S.maxDepth - 1) return;
    final bl = e.bloom;
    // Drawing back into the seed, the foliage goes first.
    final keep = math.min(1.0, (e.growth - (_S.maxDepth - 1)) / 1.5);
    for (var i = 0; i < tree.sites; i++) {
      final b = tree.siteBranch[i];
      if (tree.shown[b] < 0.6) continue;
      final lag = tree.siteLag[i];
      final local = FractalTreeBloomTree.localSeason(sea, lag);
      final x = tree.bx[b] + (tree.tx[b] - tree.bx[b]) * tree.siteAt[i];
      final y = tree.by[b] + (tree.ty[b] - tree.by[b]) * tree.siteAt[i];
      final sway = tree.abs[b];
      // Blossoms open after the tree is grown, each a little after the last, and give way to leaves.
      final open = FractalTreeBloomEase.outBack((bl - lag * 1.6) / 0.45) * keep;
      final blossom =
          open * (1 - smooth(0.45, 0.95, local) + smooth(3.4, 3.95, local));
      if (blossom > 0.02) {
        final k = tree.siteSize[i] * 0.33 * blossom;
        final a = tree.siteSpin[i] + sway * 0.5;
        final cs = math.cos(a) * k, sn = math.sin(a) * k;
        _sprite(
          tree.siteKind[i] == 0
              ? FractalTreeBloomSprites.blossomA
              : FractalTreeBloomSprites.blossomB,
          cs,
          sn,
          x - (cs * 32 - sn * 32),
          y - (sn * 32 + cs * 32),
          _byte(math.min(1, blossom * 1.5)) << 24 | 0xFFFFFF,
        );
      }
      // Leaves: in with summer, coloured in autumn, gone at their moment.
      final fall = tree.siteFall[i];
      final wither = e.reduced || !tree.leafFalls(i) ? 0.22 : 0.03;
      final on =
          smooth(0.4, 0.95, local) *
          (1 - smooth(fall - wither, fall, local)) *
          open;
      if (on > 0.02 && local < 3.5) {
        final hue = tree.siteHue[i];
        final green = hue < 0.5 ? 0.0 : 1.0;
        mix3(greenA, greenB, green * 0.8 + hue * 0.2, _b);
        autumn(hue, _c);
        mix3(_b, _c, smooth(1.4, 1.95, local), _e);
        final k = tree.siteSize[i] * 0.28 * on;
        final side = tree.siteSide[i] < 0 ? -1.0 : 1.0;
        final a = sway + side * 0.95 + tree.siteSpin[i] * 0.15;
        final cs = math.cos(a) * k, sn = math.sin(a) * k;
        // The leaf hangs from its stalk end (the sprite's bottom centre) at the site.
        _sprite(
          FractalTreeBloomSprites.leaf,
          cs,
          sn,
          x - (cs * 32 - sn * 60),
          y - (sn * 32 + cs * 60),
          argb(_e, math.min(1, on * 1.4)),
        );
      }
    }
  }

  /// Falling petals, leaves and snow.
  void _particles(FractalTreeBloomEngine e) {
    final ps = e.particles;
    if (ps.count == 0) return;
    // Drawing back into the seed, whatever is still falling fades away with the tree.
    final away = e.growing < 0
        ? math.min(1.0, e.growth / (_S.maxDepth + 1))
        : 1.0;
    // Each kind belongs to its season.
    final sea = e.season - 4 * (e.season / 4).floorToDouble();
    final petals = 1 - smooth(1.5, 1.95, sea);
    final leaves = smooth(1.2, 1.6, sea) * (1 - smooth(3.5, 3.95, sea));
    final flakes = smooth(2.6, 2.9, sea) * (1 - smooth(3.7, 3.98, sea));
    for (var i = 0; i < ps.count; i++) {
      final kind = ps.kind[i];
      final isSnow = kind == _S.snow, isLeaf = kind == _S.leaf;
      final restFade =
          away *
          (isSnow ? flakes : (isLeaf ? leaves : petals)) *
          (ps.rest[i] < 0
              ? 1
              : math.max(0.0, 1 - ps.rest[i] / (isSnow ? 1.2 : 2)));
      if (restFade <= 0) continue;
      final k = ps.size[i] * (isSnow ? 0.17 : (isLeaf ? 0.26 : 0.22));
      // A tumbling flake turns in depth too: its width breathes with the turn.
      final tumble = isSnow
          ? 1.0
          : 0.55 + 0.45 * math.cos(ps.rot[i] * 1.7).abs();
      final a = ps.rot[i];
      final cs = math.cos(a) * k, sn = math.sin(a) * k;
      final tx = ps.x[i] - (cs * tumble * 32 - sn * 32);
      final ty = ps.y[i] - (sn * tumble * 32 + cs * 32);
      if (isSnow) {
        _sprite(
          FractalTreeBloomSprites.snow,
          cs * tumble,
          sn * tumble,
          tx,
          ty,
          _byte(restFade) << 24 | 0xFFFFFF,
        );
      } else if (isLeaf) {
        autumn(ps.hue[i], _c);
        _sprite(
          FractalTreeBloomSprites.leaf,
          cs * tumble,
          sn * tumble,
          tx,
          ty,
          argb(_c, restFade),
        );
      } else {
        _c
          ..[0] = 0.98
          ..[1] = 0.8 + 0.12 * ps.hue[i]
          ..[2] = 0.86;
        _sprite(
          FractalTreeBloomSprites.petal,
          cs * tumble,
          sn * tumble,
          tx,
          ty,
          argb(_c, restFade),
        );
      }
    }
  }

  static final _seedBody = Paint()
    ..shader = ui.Gradient.radial(
      const Offset(-3, -3),
      12,
      [rgb(0xb7835a), rgb(0x6b4329), rgb(0x3d2414)],
      [0, 0.6, 1],
    );

  /// The seed on the mound, until the sprout has taken over.
  void _seed(Canvas canvas, FractalTreeBloomEngine e) {
    final g = e.growth;
    if (g > 0.6) return;
    final alpha = 1 - g / 0.6;
    canvas
      ..save()
      ..translate(e.rootX, e.rootY - 5)
      ..rotate(-18 * math.pi / 180)
      ..drawOval(
        const Rect.fromLTWH(-9, 1, 20, 8),
        _seedShadow..color = Color.fromRGBO(40, 28, 20, 0.3 * alpha),
      )
      ..drawOval(
        const Rect.fromLTWH(-10, -6, 20, 12),
        _seedBody..color = Color.fromRGBO(0, 0, 0, alpha),
      )
      ..drawOval(
        const Rect.fromLTWH(-6, -4.5, 7, 3),
        _fill..color = Color.fromRGBO(255, 240, 220, 0.55 * alpha),
      )
      ..restore();
  }

  /// The seed's number, the season's name (the old one fades out, the new one in) and the hint.
  void _type(Canvas canvas, Size size, FractalTreeBloomEngine e) {
    final left = 24.0, top = insets.top + 22;
    final label = textPainter(
      seedLabel,
      typeStyle(
        11,
        const Color.fromRGBO(52, 38, 34, 0.62),
        weight: FontWeight.w700,
        kerning: 1.6,
      ),
    );
    label.paint(canvas, Offset(left, top));
    final style = typeStyle(
      30,
      rgb(0x33241f),
      weight: FontWeight.w600,
      kerning: -0.3,
    );
    final since = e.time - e.seasonChangedAt;
    void name(int index, double alpha) {
      if (alpha <= 0) return;
      final p = textPainter(seasons[index.clamp(0, 3)], style);
      final at = Offset(left, top + 18);
      if (alpha >= 1) {
        p.paint(canvas, at);
        return;
      }
      canvas.saveLayer(
        (at & p.size).inflate(4),
        _layer..color = Color.fromRGBO(255, 255, 255, alpha),
      );
      p.paint(canvas, at);
      canvas.restore();
    }

    name(e.previousSeason, 1 - ease(_fade, since / 0.15));
    name(e.shownSeason, ease(_fade, (since - 0.16) / 0.38));
    final hint = textPainter(
      'Drag to bend the wind · tap for the next season',
      typeStyle(
        13,
        const Color.fromRGBO(40, 30, 26, 0.7),
        weight: FontWeight.w500,
        kerning: 0.2,
      ),
      width: size.width - 32,
      align: TextAlign.center,
    );
    hint.paint(
      canvas,
      Offset(16, size.height - insets.bottom - 18 - hint.height),
    );
  }

  @override
  bool shouldRepaint(FractalTreeBloomPainter old) =>
      old.insets != insets || old.seedLabel != seedLabel;
}
