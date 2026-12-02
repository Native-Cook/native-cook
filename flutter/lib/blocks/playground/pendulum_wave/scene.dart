import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

typedef _T = PendulumWaveTuning;

/// Swift `PendulumWaveDrawing`: the studio, the walnut table and frame (shaded boxes), the
/// V-strung brass bobs with light trails, their shadows and the comb, painted back to front
/// (faces and bobs sorted by depth every frame) and lit by one light from above, front left.
class PendulumWaveScene {
  static const double tableX = 14, tableZ = 16;
  static const double postZ = (_T.count - 1) / 2 * _T.spacing + 1.3;
  static final double _lLen = math.sqrt(.35 * .35 + 1 + .3 * .3);
  static final double lightX = -.35 / _lLen,
      lightY = 1 / _lLen,
      lightZ = .3 / _lLen;
  static const double woodR = .42, woodG = .25, woodB = .14;

  // The frame's boxes: centre and size (x, y, z); box 0 is the beam.
  static const _boxC = [
    0.0, _T.beamY + .3, 0.0, //
    0.0, (_T.beamY + .6) / 2, -postZ, //
    0.0, (_T.beamY + .6) / 2, postZ, //
    0.0, .2, -postZ, //
    0.0, .2, postZ,
  ];
  static const _boxS = [
    .6, .6, postZ * 2 + .5, //
    .5, _T.beamY + .6, .5, //
    .5, _T.beamY + .6, .5, //
    5.4, .4, .9, //
    5.4, .4, .9,
  ];

  // The six faces of a unit box: outward normal, then the two in-face axes.
  static const _faces = [
    1.0, 0, 0, 0, 1, 0, 0, 0, 1, //
    -1.0, 0, 0, 0, 1, 0, 0, 0, 1, //
    0.0, 1, 0, 1, 0, 0, 0, 0, 1, //
    0.0, -1, 0, 1, 0, 0, 0, 0, 1, //
    0.0, 0, 1, 1, 0, 0, 0, 1, 0, //
    0.0, 0, -1, 1, 0, 0, 0, 1, 0,
  ];

  static Color rgba(double r, double g, double b, double a) => Color.fromRGBO(
    (math.min(1.0, r) * 255).round(),
    (math.min(1.0, g) * 255).round(),
    (math.min(1.0, b) * 255).round(),
    a.clamp(0.0, 1.0),
  );

  final v = PendulumWaveView();
  final _path = Path();
  final _fill = Paint();
  final _shadow = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _comb = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _bob = Paint();
  final _rim = Paint()..style = PaintingStyle.stroke;
  final _glint = Paint();

  // Bob gradients in the bob's unit space (radius 1), made once.
  static final _bobShader = ui.Gradient.radial(
    const Offset(-.35, -.42),
    1.45,
    [
      rgba(1, .96, .8, 1),
      rgba(.89, .7, .33, 1),
      rgba(.55, .37, .12, 1),
      rgba(.2, .12, .03, 1),
    ],
    [0, .22, .62, 1],
  );
  static final _rimShader = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, 1),
    [rgba(1, .7, .4, 0), rgba(1, .72, .42, .45)],
  );
  static final _glintShader = _glintGradient(.16, .1);

  /// The highlight: a small disc blurred by [sigma], as the radial falloff such a blur gives.
  static ui.Gradient _glintGradient(double sr, double sigma) {
    final reach = sr + 2.5 * sigma;
    return ui.Gradient.radial(
      const Offset(-.38, -.44),
      reach,
      [
        rgba(1, 1, 1, .9 * math.min(1, sr / (1.6 * sigma))),
        rgba(1, 1, 1, .45),
        rgba(1, 1, 1, 0),
      ],
      [0, sr / reach, 1],
    );
  }

  // Scratch: face corners (4 x xyz), comb points (17 x yz), the depth-sorted items.
  final _corners = Float64List(12);
  final _combY = Float64List(_T.count + 2);
  final _depth = Float64List(64);
  final _kind = Int32List(64);
  final _index = Int32List(64);

  void _projectTo(double x, double y, double z) => v.project(x, y, z);

  void _moveTo(double x, double y, double z) {
    v.project(x, y, z);
    _path.moveTo(v.px, v.py);
  }

  void _lineTo(double x, double y, double z) {
    v.project(x, y, z);
    _path.lineTo(v.px, v.py);
  }

  void _segment(
    Canvas canvas,
    double x0,
    double y0,
    double z0,
    double x1,
    double y1,
    double z1,
    Paint paint,
  ) {
    v.project(x0, y0, z0);
    final ax = v.px, ay = v.py;
    v.project(x1, y1, z1);
    canvas.drawLine(Offset(ax, ay), Offset(v.px, v.py), paint);
  }

  /// Corners of face [j] of box [i] into [_corners]; returns nothing, sets [_fcx] etc.
  double _fcx = 0, _fcy = 0, _fcz = 0;
  double _ax = 0, _ay = 0, _az = 0, _dx = 0, _dy = 0, _dz = 0;

  void _face(int i, int j) {
    final hx = _boxS[i * 3] / 2, hy = _boxS[i * 3 + 1] / 2;
    final hz = _boxS[i * 3 + 2] / 2;
    final f = j * 9;
    _fcx = _boxC[i * 3] + _faces[f] * hx;
    _fcy = _boxC[i * 3 + 1] + _faces[f + 1] * hy;
    _fcz = _boxC[i * 3 + 2] + _faces[f + 2] * hz;
    _ax = _faces[f + 3] * hx;
    _ay = _faces[f + 4] * hy;
    _az = _faces[f + 5] * hz;
    _dx = _faces[f + 6] * hx;
    _dy = _faces[f + 7] * hy;
    _dz = _faces[f + 8] * hz;
    final c = _corners;
    c[0] = _fcx - _ax - _dx;
    c[1] = _fcy - _ay - _dy;
    c[2] = _fcz - _az - _dz;
    c[3] = _fcx + _ax - _dx;
    c[4] = _fcy + _ay - _dy;
    c[5] = _fcz + _az - _dz;
    c[6] = _fcx + _ax + _dx;
    c[7] = _fcy + _ay + _dy;
    c[8] = _fcz + _az + _dz;
    c[9] = _fcx - _ax + _dx;
    c[10] = _fcy - _ay + _dy;
    c[11] = _fcz - _az + _dz;
  }

  void _drawFace(Canvas canvas, int i, int j, double alpha) {
    _face(i, j);
    final f = j * 9;
    final lit =
        .32 +
        .68 *
            math.max(
              0.0,
              _faces[f] * lightX +
                  _faces[f + 1] * lightY +
                  _faces[f + 2] * lightZ,
            );
    final top = _faces[f + 1] > .5 ? 1.12 : 1.0;
    final c = _corners;
    _path
      ..reset()
      ..fillType = PathFillType.nonZero;
    _moveTo(c[0], c[1], c[2]);
    _lineTo(c[3], c[4], c[5]);
    _lineTo(c[6], c[7], c[8]);
    _lineTo(c[9], c[10], c[11]);
    _path.close();
    _fill
      ..shader = null
      ..maskFilter = null
      ..color = rgba(
        woodR * lit * top,
        woodG * lit * top,
        woodB * lit * top,
        alpha,
      );
    canvas.drawPath(_path, _fill);
    // Grain: a few darker lines along the face's longer axis.
    final la = math.sqrt(_ax * _ax + _ay * _ay + _az * _az);
    final ld = math.sqrt(_dx * _dx + _dy * _dy + _dz * _dz);
    final alX = la > ld ? _ax : _dx, alY = la > ld ? _ay : _dy;
    final alZ = la > ld ? _az : _dz;
    final acX = la > ld ? _dx : _ax, acY = la > ld ? _dy : _ay;
    final acZ = la > ld ? _dz : _az;
    _line
      ..strokeWidth = .7
      ..color = rgba(.12, .06, .03, .22 * alpha);
    for (var g = 1; g <= 3; g++) {
      final t = -.7 + g * .37;
      final ox = _fcx + acX * t, oy = _fcy + acY * t, oz = _fcz + acZ * t;
      _segment(
        canvas,
        ox - alX * .98,
        oy - alY * .98,
        oz - alZ * .98,
        ox + alX * .98,
        oy + alY * .98,
        oz + alZ * .98,
        _line,
      );
    }
    // A light catch along the top edge.
    _line
      ..strokeWidth = .8
      ..color = rgba(1, .86, .66, .12 * alpha * lit);
    _segment(canvas, c[9], c[10], c[11], c[6], c[7], c[8], _line);
  }

  void _drawBob(Canvas canvas, PendulumWaveSim s, int k, double stringAlpha) {
    final bx = s.bobX(k, s.x[k]), by = s.bobY(k, s.x[k]);
    final z = _T.rowZ(k);
    v.project(bx, by, z);
    final px = v.px, py = v.py, pz = v.pz;
    // The trail: newest sample first, fading and thinning with age.
    final head = s.trailHead;
    var prevX = px, prevY = py;
    for (var i = 1; i < _T.trail; i++) {
      final x = s.trail[k * _T.trail + (head - i + _T.trail * 2) % _T.trail];
      v.project(s.bobX(k, x), s.bobY(k, x), z);
      final age = i / _T.trail;
      final dx = v.px - prevX, dy = v.py - prevY;
      if (dx * dx + dy * dy > .09) {
        _line
          ..strokeWidth = 2.2 * (1 - age) + .4
          ..color = rgba(1, .86, .6, .5 * (1 - age) * (1 - age));
        canvas.drawLine(Offset(prevX, prevY), Offset(v.px, v.py), _line);
      }
      prevX = v.px;
      prevY = v.py;
    }
    // The strings.
    _line
      ..strokeWidth = .75
      ..color = rgba(.92, .9, .85, .5 * stringAlpha);
    v.project(0, _T.beamY, z - _T.vHalf);
    canvas.drawLine(Offset(v.px, v.py), Offset(px, py), _line);
    v.project(0, _T.beamY, z + _T.vHalf);
    canvas.drawLine(Offset(v.px, v.py), Offset(px, py), _line);
    // The bob, in its unit space so the gradients are made once.
    final r = v.f * _T.bobR / pz;
    canvas
      ..save()
      ..translate(px, py)
      ..scale(r);
    _bob.shader = _bobShader;
    canvas.drawCircle(Offset.zero, 1, _bob);
    _rim
      ..shader = _rimShader
      ..strokeWidth = math.max(.6, r * .18) / r;
    canvas.drawCircle(Offset.zero, .9, _rim);
    final sigma = math.max(.4, r * .1);
    _glint.shader = sigma > r * .1 + 1e-9
        ? _glintGradient(.16, sigma / r)
        : _glintShader;
    final reach = .16 + 2.5 * sigma / r;
    canvas.drawCircle(const Offset(-.38, -.44), reach, _glint);
    canvas.restore();
  }

  void _drawComb(Canvas canvas, PendulumWaveSim s) {
    final shown = s.combShown;
    if (shown <= .01) return;
    final sink = (1 - shown) * .8;
    _path.reset();
    for (var k = -1; k <= _T.count; k++) {
      final kk = math.min(_T.count - 1, math.max(0, k));
      final y = s.bobY(kk, s.combX) - sink;
      final z = k < 0
          ? _T.rowZ(0) - .9
          : k >= _T.count
          ? _T.rowZ(_T.count - 1) + .9
          : _T.rowZ(k);
      _combY[k + 1] = y;
      k < 0 ? _moveTo(s.combX, y, z) : _lineTo(s.combX, y, z);
    }
    _projectTo(s.combX, 5, 0);
    final w = v.f * .09 / v.pz;
    _comb
      ..strokeWidth = w + 1.6
      ..color = rgba(.16, .1, .04, .5 * shown);
    canvas.drawPath(_path, _comb);
    _comb
      ..strokeWidth = w
      ..color = rgba(.86, .66, .32, shown);
    canvas.drawPath(_path, _comb);
    _comb
      ..strokeWidth = w * .3
      ..color = rgba(1, .95, .8, .55 * shown);
    canvas.drawPath(_path, _comb);
    _line
      ..strokeWidth = math.max(1, w * .55)
      ..color = rgba(.8, .6, .28, shown);
    for (var k = 0; k < _T.count - 1; k++) {
      final y = (_combY[k + 1] + _combY[k + 2]) / 2;
      final z = _T.rowZ(k) + _T.spacing / 2;
      _segment(canvas, s.combX, y - .5, z, s.combX, y + .5, z, _line);
    }
  }

  double _sx = 0, _sz = 0;

  /// Where a world point's shadow falls on the table, into [_sx], [_sz].
  void _shadowAt(double x, double y, double z) {
    _sx = x - lightX * y / lightY;
    _sz = z - lightZ * y / lightY;
  }

  void _drawShadows(
    Canvas canvas,
    PendulumWaveSim s,
    double beamAlpha,
    double scale,
  ) {
    _path.reset();
    const r = _T.bobR * 1.25;
    for (var k = 0; k < _T.count; k++) {
      final bx = s.bobX(k, s.x[k]), by = s.bobY(k, s.x[k]);
      _shadowAt(bx, by, _T.rowZ(k));
      final cx = _sx, cz = _sz;
      for (var i = 0; i < 10; i++) {
        final a = i / 10 * math.pi * 2;
        final x = cx + math.cos(a) * r, z = cz + math.sin(a) * r;
        i == 0 ? _moveTo(x, .001, z) : _lineTo(x, .001, z);
      }
      _path.close();
    }
    _shadow
      ..color = rgba(.02, .01, 0, .42)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3.5 / scale);
    canvas.drawPath(_path, _shadow);

    _path.reset();
    for (final side in const [-1.0, 1.0]) {
      final z = side * postZ;
      _shadowAt(0, _T.beamY, z);
      _moveTo(-.25, .001, z);
      _lineTo(.25, .001, z);
      _lineTo(_sx + .25, .001, _sz);
      _lineTo(_sx - .25, .001, _sz);
      _path.close();
    }
    _shadow
      ..color = rgba(.02, .01, 0, .32)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 / scale);
    canvas.drawPath(_path, _shadow);

    _path.reset();
    _shadowAt(0, _T.beamY, -postZ);
    final b0x = _sx, b0z = _sz;
    _shadowAt(0, _T.beamY, postZ);
    _moveTo(b0x - .3, .001, b0z);
    _lineTo(b0x + .3, .001, b0z);
    _lineTo(_sx + .3, .001, _sz);
    _lineTo(_sx - .3, .001, _sz);
    _path.close();
    _shadow.color = rgba(.02, .01, 0, .32 * beamAlpha);
    canvas.drawPath(_path, _shadow);
  }

  /// The whole scene; [topness] (0…1) fades the beam for the view from above.
  void draw(
    Canvas canvas,
    PendulumWaveSim s,
    Size size,
    double topness,
    double scale,
  ) {
    final height = size.height;
    final all = Offset.zero & size;
    // The studio: a dark warm wall with a pool of light behind the frame.
    _fill
      ..maskFilter = null
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, height),
        [
          rgba(.05, .055, .065, 1),
          rgba(.085, .075, .07, 1),
          rgba(.03, .025, .022, 1),
        ],
        [0, .55, 1],
      );
    canvas.drawRect(all, _fill);
    v.project(0, PendulumWaveView.targetY, 0);
    _fill.shader = ui.Gradient.radial(Offset(v.px, v.py), height * .55, [
      rgba(.32, .24, .16, .5),
      rgba(.32, .24, .16, 0),
    ]);
    canvas.drawRect(all, _fill);

    // The table: walnut, lit in a pool under the frame.
    _path.reset();
    _moveTo(-tableX, 0, -tableZ);
    _lineTo(tableX, 0, -tableZ);
    _lineTo(tableX, 0, tableZ);
    _lineTo(-tableX, 0, tableZ);
    _path.close();
    v.project(0, 0, 0);
    _fill.shader = ui.Gradient.radial(
      Offset(v.px, v.py),
      v.f * 15 / v.pz,
      [rgba(.3, .19, .11, 1), rgba(.17, .1, .055, 1), rgba(.06, .035, .02, 1)],
      [0, .55, 1],
    );
    canvas.drawPath(_path, _fill);
    _fill.shader = null;
    _line
      ..strokeWidth = .8
      ..color = rgba(.05, .025, .01, .18);
    for (var i = -8; i <= 8; i++) {
      final d = i.toDouble();
      final x = d * 1.05 + math.sin(d * 3.7) * .2;
      _segment(
        canvas,
        x,
        0,
        -tableZ,
        x + math.sin(d * 1.3) * .3,
        0,
        tableZ,
        _line,
      );
    }
    final beamAlpha = 1 - .78 * topness;
    _drawShadows(canvas, s, beamAlpha, scale);

    // Everything standing on the table, back to front.
    var n = 0;
    for (var i = 0; i < 5; i++) {
      for (var j = 0; j < 6; j++) {
        _face(i, j);
        final f = j * 9;
        final tx = v.cX - _fcx, ty = v.cY - _fcy, tz = v.cZ - _fcz;
        if (tx * _faces[f] + ty * _faces[f + 1] + tz * _faces[f + 2] <= 0) {
          continue;
        }
        // The beam's faces sort as if at the beam's middle line nearest the camera.
        v.project(
          _fcx,
          _fcy,
          i == 0 ? math.max(-postZ, math.min(postZ, v.cZ)) : _fcz,
        );
        _depth[n] = v.pz;
        _kind[n] = 0;
        _index[n] = i * 6 + j;
        n++;
      }
    }
    var farthest = 0.0;
    for (var k = 0; k < _T.count; k++) {
      v.project(s.bobX(k, s.x[k]), s.bobY(k, s.x[k]), _T.rowZ(k));
      farthest = math.max(farthest, v.pz);
      _depth[n] = v.pz;
      _kind[n] = 1;
      _index[n] = k;
      n++;
    }
    _depth[n] = farthest + .05;
    _kind[n] = 2;
    _index[n] = 0;
    n++;
    // Farthest first (insertion sort, stable like the source).
    for (var i = 1; i < n; i++) {
      final d = _depth[i], kd = _kind[i], ix = _index[i];
      var j = i - 1;
      while (j >= 0 && _depth[j] < d) {
        _depth[j + 1] = _depth[j];
        _kind[j + 1] = _kind[j];
        _index[j + 1] = _index[j];
        j--;
      }
      _depth[j + 1] = d;
      _kind[j + 1] = kd;
      _index[j + 1] = ix;
    }
    final stringAlpha = 1 - .55 * topness;
    for (var i = 0; i < n; i++) {
      switch (_kind[i]) {
        case 0:
          final b = _index[i] ~/ 6;
          _drawFace(canvas, b, _index[i] % 6, b == 0 ? beamAlpha : 1);
        case 1:
          _drawBob(canvas, s, _index[i], stringAlpha);
        default:
          _drawComb(canvas, s);
      }
    }
  }
}
