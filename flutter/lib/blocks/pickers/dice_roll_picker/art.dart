import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'math.dart';
import 'motion.dart';

typedef _D = DiceMath;

/// The dice table's baked art (Swift's DiceRollPickerArt + the tiles of DiceRollPickerPaint): the
/// dark games-room background, the walnut tray with its green felt, the players' names, and one
/// picture per player's avatar at rest. Recorded once per layout as `ui.Picture`s.
abstract final class DiceRollPickerArt {
  static ui.Image? grain, brush;
  static Future<void>? _loading;

  /// The grain and brushed-wood tiles (decoded once; the room is drawn without them until then).
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    grain = await _decode(128, 128, _grainBytes());
    brush = await _decode(256, 64, _brushBytes());
  }

  static Future<ui.Image> _decode(int w, int h, Uint8List grey) {
    final rgba = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      rgba[i * 4] = rgba[i * 4 + 1] = rgba[i * 4 + 2] = grey[i];
      rgba[i * 4 + 3] = 255;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  static int _xorshift(int s) {
    s ^= (s << 13) & 0xFFFFFFFF;
    s ^= s >> 17;
    s ^= (s << 5) & 0xFFFFFFFF;
    return s & 0xFFFFFFFF;
  }

  /// A 128 px tile of soft grey noise.
  static Uint8List _grainBytes() {
    const n = 128;
    final bytes = Uint8List(n * n);
    var s = 0x9E3779B9;
    for (var i = 0; i < n * n; i++) {
      s = _xorshift(s);
      final v = (s % 1000) / 1000;
      bytes[i] = (128 + (v - .5) * 200).clamp(0, 255).toInt();
    }
    return bytes;
  }

  /// A 256 × 64 px tile of brushed streaks: noise that changes fast across and slowly along.
  static Uint8List _brushBytes() {
    const w = 256, h = 64;
    final rows = Float64List(h * 9);
    var s = 0x12345677;
    for (var i = 0; i < rows.length; i++) {
      s = _xorshift(s);
      rows[i] = (s % 1000) / 1000;
    }
    final bytes = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final u = x / w * 8;
        final k = u.floor();
        final f = u - k;
        final e = f * f * (3 - 2 * f);
        final a = rows[y * 9 + k % 8], b = rows[y * 9 + (k + 1) % 8];
        bytes[y * w + x] = ((a + (b - a) * e) * 255).clamp(0, 255).toInt();
      }
    }
    return bytes;
  }

  static Path _quad(DiceGeo g, List<(double, double, double)> pts) {
    final p = Path();
    for (var i = 0; i < pts.length; i++) {
      final (x, y, z) = pts[i];
      if (i == 0) {
        p.moveTo(g.sx(x, y, z), g.sy(x, y, z));
      } else {
        p.lineTo(g.sx(x, y, z), g.sy(x, y, z));
      }
    }
    return p..close();
  }

  static Paint _blurred(int hex, double a, double sigma) => Paint()
    ..color = rgb(hex, a)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

  static void _grain(Canvas c, Rect r, double alpha, int seed) {
    final tile = grain;
    if (tile == null) return;
    final off = ((seed * 37) % 128).toDouble();
    c.drawRect(
      r,
      Paint()
        ..shader = ImageShader(
          tile,
          TileMode.repeated,
          TileMode.repeated,
          (Float64List(16)
                ..[0] = 1
                ..[5] = 1
                ..[10] = 1
                ..[15] = 1
                ..[12] = r.left - off
                ..[13] = r.top - off)
              .buffer
              .asFloat64List(),
          filterQuality: FilterQuality.none,
        )
        ..blendMode = BlendMode.softLight
        ..color = Color.fromRGBO(255, 255, 255, alpha),
    );
  }

  static final name = typeStyle(13, rgb(0xF3EADB, .6), weight: FontWeight.w600);
  static final range = typeStyle(
    11,
    rgb(0xF3EADB, .38),
    weight: FontWeight.w500,
  );
  static final initials = typeStyle(
    18,
    rgb(0xFFFAF2, .95),
    weight: FontWeight.w700,
  );

  /// The room, the tray and the names, for one layout.
  static ui.Picture room(DiceGeo g) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final all = Rect.fromLTWH(0, 0, g.w, g.h);
    c.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, g.h),
          [rgb(0x231C17), rgb(0x1A1512), rgb(0x110E0C)],
          const [0, .5, 1],
        ),
    );
    c.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(g.cx, g.cy - 40),
          g.w * 1.1,
          [rgb(0x6A5236, .35), rgb(0x3B2C1F, .12), rgb(0x000000, 0)],
          const [0, .55, 1],
        ),
    );
    const x0 = _D.tableX0, x1 = _D.tableX1, y0 = _D.tableY0, y1 = _D.tableY1;
    const rim = _D.tableRim, wall = _D.tableWall;
    // Tray: outer top surface at the wall's height, then the inner walls, then the felt.
    final nearY = g.sy(0, y0 - rim, 0);
    final front = _quad(g, [
      (x0 - rim, y0 - rim, 0),
      (x1 + rim, y0 - rim, 0),
      (x1 + rim, y0 - rim, wall),
      (x0 - rim, y0 - rim, wall),
    ]);
    c.drawPath(front, _blurred(0x000000, .5, 22));
    c.drawOval(
      Rect.fromLTWH(g.cx - g.w * .48, nearY - 6, g.w * .96, 30),
      _blurred(0x000000, .55, 14),
    );
    // Front face of the tray (its outer side, toward the player).
    c.drawPath(
      front,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, nearY - 18),
          Offset(0, nearY),
          [rgb(0x6B3F22), rgb(0x4A2A15), rgb(0x2E1A0C)],
          const [0, .5, 1],
        ),
    );
    final topP = _quad(g, [
      (x0 - rim, y0 - rim, wall),
      (x1 + rim, y0 - rim, wall),
      (x1 + rim, y1 + rim, wall),
      (x0 - rim, y1 + rim, wall),
    ]);
    final ot = g.sy(x0 - rim, y1 + rim, wall),
        ob = g.sy(x0 - rim, y0 - rim, wall);
    c.drawPath(
      topP,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, ot),
          Offset(0, ob),
          [rgb(0x8A5530), rgb(0x6E3F20), rgb(0x8F5A33), rgb(0x5A3218)],
          const [0, .35, .7, 1],
        ),
    );
    // Wood grain along the rails.
    final b = brush;
    if (b != null) {
      final r = Rect.fromLTWH(0, ot - 20, g.w, ob - ot + 40);
      c.save();
      c.clipPath(topP);
      c.clipRect(r);
      c.drawRect(
        r,
        Paint()
          ..shader = ImageShader(
            b,
            TileMode.repeated,
            TileMode.repeated,
            (Float64List(16)
              ..[0] = 1
              ..[5] = .5
              ..[10] = 1
              ..[15] = 1
              ..[12] = r.left
              ..[13] = r.top),
            filterQuality: FilterQuality.low,
          )
          ..color = const Color.fromRGBO(255, 255, 255, .16),
      );
      c.restore();
    }
    // Inner walls (far and sides), shaded, then the felt.
    final farTop = g.sy(0, y1, wall), farBottom = g.sy(0, y1, 0);
    c.drawPath(
      _quad(g, [(x0, y1, 0), (x1, y1, 0), (x1, y1, wall), (x0, y1, wall)]),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, farTop), Offset(0, farBottom), [
          rgb(0x5A3519),
          rgb(0x3A210F),
        ]),
    );
    c.drawPath(
      _quad(g, [(x0, y0, 0), (x0, y1, 0), (x0, y1, wall), (x0, y0, wall)]),
      Paint()..color = rgb(0x4D2D15),
    );
    c.drawPath(
      _quad(g, [(x1, y0, 0), (x1, y1, 0), (x1, y1, wall), (x1, y0, wall)]),
      Paint()..color = rgb(0x2F1B0C),
    );
    final felt = _quad(g, [(x0, y0, 0), (x1, y0, 0), (x1, y1, 0), (x0, y1, 0)]);
    c.drawPath(
      felt,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(g.sx(0, 20, 0), g.sy(0, 20, 0)),
          g.w * .62,
          [rgb(0x2F7A59), rgb(0x22634A), rgb(0x174433)],
          const [0, .55, 1],
        ),
    );
    c.save();
    c.clipPath(felt);
    _grain(c, all, .3, 21);
    // Shade along the walls: the felt meets the rail in a soft shadow.
    c.drawPath(
      felt,
      _blurred(0x0A1F16, .5, 9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    c.restore();
    // Rail highlights: the inner and outer lips catch the lamp.
    void lip(
      double ax,
      double ay,
      double bx,
      double by,
      int col,
      double alpha,
    ) {
      c.drawLine(
        Offset(g.sx(ax, ay, wall), g.sy(ax, ay, wall)),
        Offset(g.sx(bx, by, wall), g.sy(bx, by, wall)),
        Paint()
          ..color = rgb(col, alpha)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round,
      );
    }

    lip(x0, y1, x1, y1, 0xF2C08A, .5);
    lip(x0 - rim, y0 - rim, x1 + rim, y0 - rim, 0xF2C08A, .45);
    lip(x0, y0, x1, y0, 0x1A0D05, .6);
    _grain(c, all, .06, 4);
    c.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(g.cx, g.h * .45),
          g.h * .72,
          [rgb(0x000000, 0), rgb(0x000000, .08), rgb(0x000000, .5)],
          const [0, .65, 1],
        ),
    );
    // The players' names and their sums under the avatars (the chosen name brightens live).
    for (var i = 0; i < DicePlayer.all.length; i++) {
      final p = DicePlayer.all[i];
      final x = 16 + g.cell * (i + .5);
      final base = g.avatarY + g.avatarR;
      paintBaseline(c, textPainter(p.name, name), x, base + 20, anchor: .5);
      paintBaseline(c, textPainter(p.range, range), x, base + 36, anchor: .5);
    }
    return rec.endRecording();
  }

  /// One player's avatar at rest (with its shadow), centred on the origin.
  static ui.Picture avatar(int i, double r) {
    final p = DicePlayer.all[i];
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawCircle(const Offset(0, 3), r, _blurred(0x000000, .35, 4));
    c.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-r * .3, -r * .4),
          r * 1.4,
          [rgb(p.colors[0]), rgb(p.colors[1]), rgb(p.colors[2])],
          const [0, .55, 1],
        ),
    );
    c.drawCircle(
      Offset.zero,
      r - .5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .25),
    );
    paintBaseline(c, textPainter(p.initials, initials), 0, 6.5, anchor: .5);
    return rec.endRecording();
  }
}
