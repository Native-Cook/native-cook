import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// The isometric house. Its faces are recorded once per screen size (as the Swift version
/// rasterises them); a frame only moves and fades whole layers.
class DollhouseFloorsArt {
  DollhouseFloorsArt(this.size)
    : s = (size.width * .074).roundToDouble(),
      cx = size.width / 2 + 6,
      base = (size.height * .63).roundToDouble() {
    plate = _record((c) {
      final p = point(2, 1.5, -.3);
      _fill.color = rgb(0xE7DCCB);
      c.drawOval(
        Rect.fromLTWH(p.dx - s * 4.2, p.dy - s * 1.6, s * 8.4, s * 3.6),
        _fill,
      );
      _fill.color = rgb(0x3A2E22, .08);
      c.drawOval(
        Rect.fromLTWH(p.dx - s * 3.2, p.dy - s, s * 6.4, s * 2.4),
        _fill,
      );
    });
    storeys = [
      for (var i = 0; i < 2; i++) _record((c) => _storey(c, i * 2.65, i)),
    ];
    roof = _record((c) => _roof(c, 5.3));
  }

  final Size size;
  final double s, cx, base;
  late final ui.Picture plate, roof;
  late final List<ui.Picture> storeys;

  final _fill = Paint()..isAntiAlias = true;
  final _layer = Paint();
  final _shadow = Paint();
  static final _shadowShape = const Rect.fromLTWH(-2.6, -.9, 5.2, 1.8);

  Offset point(double x, double y, double z) =>
      Offset(cx + (x - y) * s * .866, base - (x + y) * s * .5 - z * s);

  ui.Picture _record(void Function(Canvas) body) {
    final recorder = ui.PictureRecorder();
    body(Canvas(recorder));
    return recorder.endRecording();
  }

  void _polygon(Canvas c, List<List<double>> pts, int color) {
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final q = point(pts[i][0], pts[i][1], pts[i][2]);
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    path.close();
    _fill.color = rgb(color);
    c.drawPath(path, _fill);
  }

  void _box(
    Canvas c,
    double x,
    double y,
    double z,
    double w,
    double d,
    double h,
    int top,
    int left,
    int right,
  ) {
    _polygon(c, [
      [x, y, z],
      [x + w, y, z],
      [x + w, y, z + h],
      [x, y, z + h],
    ], left);
    _polygon(c, [
      [x, y, z],
      [x, y + d, z],
      [x, y + d, z + h],
      [x, y, z + h],
    ], right);
    _polygon(c, [
      [x, y, z + h],
      [x + w, y, z + h],
      [x + w, y + d, z + h],
      [x, y + d, z + h],
    ], top);
  }

  void _quad(
    Canvas c,
    double x0,
    double y0,
    double x1,
    double y1,
    double z0,
    double z1,
    int color, {
    bool flat = false,
  }) {
    // A wall from (x0, y0) to (x1, y1) between heights z0 and z1, or with [flat] a floor patch.
    _polygon(
      c,
      flat
          ? [
              [x0, y0, z0],
              [x1, y0, z0],
              [x1, y1, z0],
              [x0, y1, z0],
            ]
          : [
              [x0, y0, z0],
              [x1, y1, z0],
              [x1, y1, z1],
              [x0, y0, z1],
            ],
      color,
    );
  }

  void _storey(Canvas c, double z, int kind) {
    _box(c, 0, 0, z - .25, 4, 3, .25, 0xE9C99B, 0xC9A574, 0xD8B585);
    _quad(c, 0, 3, 4, 3, z, z + 2.4, 0xF6EFE4);
    _quad(c, 4, 0, 4, 3, z, z + 2.4, 0xEDE3D4);
    _quad(c, 0, 3 - .12, 4, 3, z + 2.4, 0, 0xD9CBB6, flat: true);
    _quad(c, 4 - .12, 0, 4, 3, z + 2.4, 0, 0xD9CBB6, flat: true);
    _quad(c, 1.3, 3 - .01, 2.4, 3 - .01, z + .9, z + 1.9, 0xBFE3F2);
    _quad(c, 4 - .01, .8, 4 - .01, 1.8, z + .9, z + 1.9, 0xBFE3F2);
    if (kind == 0) {
      _quad(c, .4, .4, 2, 1.8, z + .01, 0, 0xF2B8A2, flat: true);
      _box(c, .5, 2.1, z, 1.8, .7, .45, 0x5FA8A0, 0x4C8E86, 0x56998F);
      _box(c, .5, 2.6, z + .45, 1.8, .2, .4, 0x5FA8A0, 0x4C8E86, 0x56998F);
      _box(c, .9, .8, z, .8, .6, .35, 0xB07A4A, 0x8E5E35, 0x9D6A3E);
      _box(c, 4 - .7, .3, z, .6, 2.4, .9, 0xF4F6F8, 0xD5DBE2, 0xE3E8EE);
      _box(c, 4 - .7, .3, z + .9, .6, 2.4, .06, 0x7C8898, 0x66717F, 0x707C8B);
      _box(c, 2.4, .5, z, .7, .7, .7, 0x5DBB6B, 0x46A65A, 0x52B062);
    } else {
      _box(c, .3, 1.4, z, 1.6, 1.4, .4, 0xF7F9FC, 0xD6DEE8, 0xE4EAF2);
      _box(c, .3, 1.4, z + .4, 1.6, .6, .12, 0x7E9CFF, 0x6A86E6, 0x7590F2);
      _box(c, .3, 2.7, z + .4, 1.6, .25, .5, 0xB98BFF, 0x9D72E6, 0xAA7EF2);
      _box(c, 2.1, 2.3, z, .5, .5, .5, 0xB07A4A, 0x8E5E35, 0x9D6A3E);
      _box(c, 4 - 1.2, .3, z, 1, 1.6, .55, 0xFFFFFF, 0xDCE3EA, 0xE8EDF2);
      _quad(c, 4 - 1.1, .4, 4 - .3, 1.8, z + .56, 0, 0xBFE3F2, flat: true);
    }
  }

  void _roof(Canvas c, double z) {
    const h = 1.7;
    _box(c, 0, 0, z - .2, 4, 3, .2, 0xD9CBB6, 0xBCAE98, 0xC9BBA5);
    _polygon(c, [
      [0, 0, z],
      [0, 3, z],
      [0, 1.5, z + h],
    ], 0xF0E6D8);
    _polygon(c, [
      [-.15, -.15, z],
      [4.15, -.15, z],
      [4.15, 1.5, z + h],
      [-.15, 1.5, z + h],
    ], 0x5B6475);
    final line = Paint()
      ..color = rgb(0x4A5262)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < 5; i++) {
      final k = i / 5;
      c.drawLine(
        point(-.15, -.15 + 1.65 * k, z + h * k),
        point(4.15, -.15 + 1.65 * k, z + h * k),
        line,
      );
    }
    _box(
      c,
      4 - 1.1,
      1.5 - .2,
      z + h * .5,
      .45,
      .45,
      1.2,
      0xC97B5A,
      0xA9624A,
      0xB86D51,
    );
    _polygon(c, [
      [.6, 0, z + .6],
      [1.4, 0, z + .6],
      [1.4, .4, z + .98],
      [.6, .4, z + .98],
    ], 0x7FB4E8);
  }

  void draw(Canvas c, DollhouseFloorsFrame f, bool reduced) {
    final (l1, l2) = DollhouseFloorsMotion.lifts(f.e, reduced);
    c.drawPicture(plate);
    _layerAt(c, storeys[0], 0, 1 - .62 * f.selK[0]);
    if (l1 > .05) _shadowAt(c, 2.42, l1);
    _layerAt(c, storeys[1], l1, 1 - .62 * f.selK[1]);
    if (l2 - l1 > .05) _shadowAt(c, 2.65 + l1 + 2.42, l2 - l1);
    _layerAt(c, roof, l2, reduced ? 1 - f.e * .9 : 1 - .62 * f.selK[2]);
  }

  void _layerAt(Canvas c, ui.Picture picture, double lift, double alpha) {
    if (alpha <= .001) return;
    c.save();
    c.translate(0, -lift * s);
    if (alpha < .999) {
      _layer.color = Color.fromRGBO(0, 0, 0, alpha);
      c.saveLayer(Offset.zero & size, _layer);
      c.drawPicture(picture);
      c.restore();
    } else {
      c.drawPicture(picture);
    }
    c.restore();
  }

  void _shadowAt(Canvas c, double z, double amount) {
    final p = point(2, 1.5, z);
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(s);
    _shadow.color = rgb(0x3A2E22, .1 * (amount < 1 ? amount : 1));
    c.drawOval(_shadowShape, _shadow);
    c.restore();
  }

  void dispose() {
    plate.dispose();
    roof.dispose();
    for (final p in storeys) {
      p.dispose();
    }
  }
}
