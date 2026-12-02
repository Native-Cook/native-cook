import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// Slinky Stairs — the drawing. Static, recorded once per layout: a slate wall lit by a warm desk
/// lamp from the upper left, a three-step maple staircase standing on a walnut desk (top faces,
/// front faces, grain, lit edges, a vignette and grain) and the bottom panel's plate. Per frame:
/// soft contact shadows, then the 40 rings as five batched strokes — the far half of every ring in
/// dark steel, the near halves in steel, a cool highlight where the lamp catches them, a thin warm
/// rim and a dark edge.
class SlinkyStairsArt {
  SlinkyStairsArt(this.geo) : scene = _scene(geo);

  final SlinkyStairsGeo geo;
  final ui.Picture scene;

  void dispose() => scene.dispose();

  // MARK: helpers

  static Paint _linear(
    double x0,
    double y0,
    double x1,
    double y1,
    List<Color> colors, [
    List<double>? stops,
  ]) => Paint()
    ..shader = ui.Gradient.linear(
      Offset(x0, y0),
      Offset(x1, y1),
      colors,
      stops ?? _even(colors.length),
    );

  static Paint _radial(
    double x,
    double y,
    double r,
    List<Color> colors, [
    List<double>? stops,
  ]) => Paint()
    ..shader = ui.Gradient.radial(
      Offset(x, y),
      math.max(.1, r),
      colors,
      stops ?? _even(colors.length),
    );

  static List<double> _even(int n) => [for (var i = 0; i < n; i++) i / (n - 1)];

  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static void _stroke(
    Canvas c,
    Path path,
    int color,
    double width, [
    double alpha = 1,
  ]) {
    c.drawPath(
      path,
      _line
        ..color = rgb(color, alpha)
        ..strokeWidth = width,
    );
  }

  static void _segment(
    Canvas c,
    double x0,
    double y0,
    double x1,
    double y1,
    int color,
    double width, [
    double alpha = 1,
  ]) {
    c.drawLine(
      Offset(x0, y0),
      Offset(x1, y1),
      _line
        ..color = rgb(color, alpha)
        ..strokeWidth = width,
    );
  }

  static double _hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  static ui.Image? _grainTile;

  /// The 96 px noise tile Swift makes from an LCG, shown at 3 px per point.
  static ui.Image get grainTile {
    final cached = _grainTile;
    if (cached != null) return cached;
    const side = 96, levels = 32;
    final buckets = List.generate(levels, (_) => <double>[]);
    var seed = 0x6C8E9CF5;
    for (var i = 0; i < side * side; i++) {
      seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF;
      final v = seed >> 24;
      buckets[v * levels ~/ 256]
        ..add(i % side + .5)
        ..add(i ~/ side + .5);
    }
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final dot = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square
      ..isAntiAlias = false;
    for (var l = 0; l < levels; l++) {
      final grey = ((l + .5) * 256 / levels).round().clamp(0, 255);
      c.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(buckets[l]),
        dot..color = Color.fromARGB(255, grey, grey, grey),
      );
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(side, side);
    picture.dispose();
    return _grainTile = image;
  }

  static final _third = Float64List(16)
    ..[0] = 1 / 3
    ..[5] = 1 / 3
    ..[10] = 1
    ..[15] = 1;

  static void _grain(Canvas c, Rect r, double alpha) {
    c.drawRect(
      r,
      Paint()
        ..blendMode = BlendMode.overlay
        ..color = rgb(0xFFFFFF, alpha)
        ..shader = ImageShader(
          grainTile,
          TileMode.repeated,
          TileMode.repeated,
          _third,
        ),
    );
  }

  /// Wood grain: long, slightly wavy strokes inside a rect.
  static void _woodGrain(
    Canvas c,
    double x,
    double y,
    double w,
    double h,
    double seed, {
    required bool vertical,
  }) {
    c.save();
    c.clipRect(Rect.fromLTWH(x, y, w, h));
    final count = ((vertical ? w : h) / 5).round();
    for (var i = 0; i < count; i++) {
      final di = i.toDouble();
      final b = Path();
      final off = (di + _hash(seed + di) * .8) * 5;
      final amp = 1 + 2 * _hash(seed + di * 3);
      final len = vertical ? h : w;
      for (var s = 0; s <= 12; s++) {
        final a = s / 12 * len;
        final wv =
            math.sin(s / 12 * math.pi * (1 + _hash(seed + di * 5) * 2) + di) *
            amp;
        final px = vertical ? x + off + wv : x + a;
        final py = vertical ? y + a : y + off + wv;
        if (s == 0) {
          b.moveTo(px, py);
        } else {
          b.lineTo(px, py);
        }
      }
      _stroke(
        c,
        b,
        i % 3 == 0 ? 0x5A3618 : 0x7A4F28,
        .7,
        .18 + .12 * _hash(seed + di * 7),
      );
    }
    c.restore();
  }

  // MARK: static scene

  static ui.Picture _scene(SlinkyStairsGeo g) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final w = g.w, h = g.h, top = g.top;
    final all = Rect.fromLTWH(0, 0, w, h);
    c.drawRect(
      all,
      _linear(
        0,
        0,
        0,
        h,
        [rgb(0x344241), rgb(0x2A3635), rgb(0x212B2A), rgb(0x1A2221)],
        [0, .4, .75, 1],
      ),
    );
    c.drawRect(
      all,
      _radial(
        w * .08,
        top + 40,
        w * 1.25,
        [rgb(0xFFD696, .42), rgb(0xF0B46E, .16), rgb(0xC8965A, 0)],
        [0, .45, 1],
      ),
    );
    _grain(c, all, .06);
    final y3 = g.stepY[3];
    // The desk: a walnut top that runs towards us from under the stairs, then its front edge.
    final e = g.deskEdge;
    final desk = Rect.fromLTWH(0, y3 - 18, w, e - y3 + 18);
    c.drawRect(
      desk,
      _linear(
        0,
        y3 - 18,
        0,
        e,
        [rgb(0x5E412C), rgb(0x6E4D34), rgb(0x7A563A)],
        [0, .5, 1],
      ),
    );
    _woodGrain(c, 0, y3 - 18, w, e - y3 + 18, 40, vertical: false);
    c.drawRect(
      desk,
      _radial(w * .3, y3 + 10, w * .7, [rgb(0xFFD296, .16), rgb(0xFFD296, 0)]),
    );
    c.drawRect(
      Rect.fromLTWH(0, e, w, h - e),
      _linear(0, e, 0, h, [rgb(0x3A271A), rgb(0x2B1C12), rgb(0x1E140D)]),
    );
    _segment(c, 0, e + .5, w, e + .5, 0xD9A47A, 1.2, .5);
    _segment(c, 0, y3 - 18, w, y3 - 18, 0x2A1A0E, 1, .4);
    // Shadow the stairs cast to the right on the desk.
    final sx = g.left + g.tread * 3;
    c.drawRect(
      Rect.fromLTWH(sx - 6, y3 - 16, 40, 14),
      _linear(sx, 0, sx + 40, 0, [rgb(0x0A0603, .45), rgb(0x0A0603, 0)]),
    );
    // Three steps, each a maple block from its tread down to the desk.
    const tones = [0xC8915A, 0xBD8650, 0xB27C47];
    for (var k = 0; k < 3; k++) {
      final x = g.left + g.tread * k;
      final yk = g.stepY[k];
      c.drawRect(
        Rect.fromLTWH(x, yk, g.tread, y3 - yk),
        _linear(
          x,
          yk,
          x,
          y3,
          [rgb(tones[k]), rgb(0x9A6838), rgb(0x7E522A)],
          [0, .6, 1],
        ),
      );
      _woodGrain(c, x, yk, g.tread, y3 - yk, 10 + k * 7.0, vertical: true);
      // Top face (seen from a little above), lit by the lamp.
      c.drawRect(
        Rect.fromLTWH(x, yk - 16, g.tread, 16),
        _linear(x, yk - 16, x + g.tread, yk, [
          rgb(0xF0C48C),
          rgb(0xDDAA70),
          rgb(0xC99459),
        ]),
      );
      _woodGrain(
        c,
        x,
        yk - 16,
        g.tread,
        16,
        30 + k.toDouble(),
        vertical: false,
      );
      _segment(c, x, yk + .5, x + g.tread, yk + .5, 0xFFE4BC, 1.2, .7);
      _segment(c, x, yk - 16, x + g.tread, yk - 16, 0x4A2E16, 1, .35);
      // The crease where this block meets the next, lower one.
      c.drawRect(
        Rect.fromLTWH(x + g.tread - 10, yk, 10, y3 - yk),
        _linear(x + g.tread - 10, 0, x + g.tread, 0, [
          rgb(0x281408, 0),
          rgb(0x281408, .45),
        ]),
      );
      _segment(c, x + .5, yk - 16, x + .5, y3, 0xFFE2B8, 1, k == 0 ? .5 : .18);
    }
    // Ambient occlusion where the steps meet the desk.
    c.drawRect(
      Rect.fromLTWH(g.left, y3 - 24, g.tread * 3, 24),
      _linear(0, y3 - 24, 0, y3, [rgb(0x140A04, 0), rgb(0x140A04, .35)]),
    );
    // The panel's plate.
    const px = 16.0;
    final pw = w - 32;
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(px, g.panelY + 10, pw, g.panelH),
        const Radius.circular(22),
      ),
      Paint()
        ..color = rgb(0x0A0705, .5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(px, g.panelY, pw, g.panelH),
        const Radius.circular(22),
      ),
      _linear(0, g.panelY, 0, g.panelY + g.panelH, [
        rgb(0x2E2A27),
        rgb(0x24201D),
        rgb(0x1D1A17),
      ]),
    );
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(px + .5, g.panelY + .5, pw - 1, g.panelH - 1),
        const Radius.circular(21.5),
      ),
      _line
        ..color = rgb(0xFFEBD2, .1)
        ..strokeWidth = 1,
    );
    c.drawRect(
      all,
      _radial(
        w / 2,
        h * .45,
        math.sqrt(w * w + h * h) * .62,
        [rgb(0x080A0A, 0), rgb(0x080A0A, .25), rgb(0x060808, .6)],
        [0, .6, 1],
      ),
    );
    return recorder.endRecording();
  }

  // MARK: per frame

  final _path = Path();
  final _cos = Float64List(11), _sin = Float64List(11);

  /// The arc of every ring between angles a0 and a1, in one path.
  Path _arcs(SlinkyStairsPose p, double a0, double a1, int steps) {
    final b = _path..reset();
    final r = geo.r;
    final m = geo.r * geo.tilt;
    for (var s = 0; s <= steps; s++) {
      final a = a0 + (a1 - a0) * s / steps;
      _cos[s] = math.cos(a);
      _sin[s] = math.sin(a);
    }
    final rings = p.rings;
    for (var i = 0; i < p.ringCount; i++) {
      final x = rings[i * 4], y = rings[i * 4 + 1];
      final nx = rings[i * 4 + 2], ny = rings[i * 4 + 3];
      for (var s = 0; s <= steps; s++) {
        final ca = _cos[s], sa = _sin[s];
        final px = x + nx * r * ca, py = y + ny * r * ca - m * sa;
        if (s == 0) {
          b.moveTo(px, py);
        } else {
          b.lineTo(px, py);
        }
      }
    }
    return b;
  }

  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
  static final _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  /// Contact shadows, the rings, and the touch marker (x, y, strength).
  void frame(Canvas c, SlinkyStairsPose p, double tx, double ty, double touch) {
    final g = geo;
    for (var i = 0; i < p.shadowCount; i++) {
      final sx = p.shadows[i * 4], sy = p.shadows[i * 4 + 1];
      final r = p.shadows[i * 4 + 2], alpha = p.shadows[i * 4 + 3];
      if (alpha < .01) continue;
      c.drawOval(
        Rect.fromLTWH(
          sx - r * 1.08 + 3,
          sy - r * g.tilt * .7 + 2,
          r * 2.16,
          r * g.tilt * 1.6,
        ),
        _shadow..color = rgb(0x120905, .5 * alpha),
      );
    }
    const pi = math.pi;
    _stroke(c, _arcs(p, 0, pi, 10), 0x68727A, 2.6);
    _stroke(c, _arcs(p, pi, 2 * pi, 10), 0xA6B0B9, 3);
    _stroke(c, _arcs(p, pi * 1.18, pi * 1.62, 5), 0xEEF3F7, 1.4, .9);
    _stroke(c, _arcs(p, pi * 1.04, pi * 1.2, 3), 0xF3C88E, 1.1, .65);
    _stroke(c, _arcs(p, pi * 1.8, pi * 1.95, 3), 0x2E343A, 1.2, .5);
    if (touch > .01) {
      c.drawOval(
        Rect.fromCircle(center: Offset(tx, ty), radius: 26),
        _glow..color = rgb(0xFFFFFF, .14 * touch),
      );
      c.drawOval(
        Rect.fromCircle(center: Offset(tx, ty), radius: 22),
        _line
          ..color = rgb(0xFFFFFF, .3 * touch)
          ..strokeWidth = 1.2,
      );
    }
  }
}
