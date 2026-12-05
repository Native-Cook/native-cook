import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'native_physics.dart';

/// Mutable shader uniforms replace per-particle Gradient/Path/Paint allocation.
class RpgCachedGradient {
  RpgCachedGradient(ui.FragmentProgram program)
    : shader = program.fragmentShader();
  final ui.FragmentShader shader;
  final values = Float32List(24);
  void set(
    RpgMagicState state,
    double x,
    double y,
    double radius,
    double a,
    double white, {
    double middle = 0,
    double b = 0,
    double whiteB = 0,
    double c = 0,
    double whiteC = 0,
    bool linear = false,
    double endX = 0,
    double endY = 0,
  }) => setRgb(
    state.color[0],
    state.color[1],
    state.color[2],
    x,
    y,
    radius,
    a,
    white,
    middle: middle,
    b: b,
    whiteB: whiteB,
    c: c,
    whiteC: whiteC,
    linear: linear,
    endX: endX,
    endY: endY,
  );
  void setRgb(
    double red,
    double green,
    double blue,
    double x,
    double y,
    double radius,
    double a,
    double white, {
    double middle = 0,
    double b = 0,
    double whiteB = 0,
    double c = 0,
    double whiteC = 0,
    double middle2 = 0,
    double d = 0,
    double whiteD = 0,
    bool linear = false,
    double endX = 0,
    double endY = 0,
  }) {
    values[0] = x;
    values[1] = y;
    values[2] = endX;
    values[3] = endY;
    values[4] = radius;
    values[5] = linear ? 1 : 0;
    values[6] = middle;
    values[19] = middle2;
    void stop(int at, double mix, double alpha) {
      values[at] = red + (1 - red) * mix;
      values[at + 1] = green + (1 - green) * mix;
      values[at + 2] = blue + (1 - blue) * mix;
      values[at + 3] = alpha;
    }

    stop(7, white, a);
    stop(11, whiteB, b);
    stop(15, whiteC, c);
    stop(20, whiteD, d);
    for (var i = 0; i < 24; i++) {
      shader.setFloat(i, values[i]);
    }
  }

  void dispose() => shader.dispose();
}

class _MagicPalette {
  _MagicPalette(ui.FragmentProgram program)
    : particles = List.generate(
        128,
        (_) => List.generate(5, (_) => RpgCachedGradient(program)),
      ),
      rings = List.generate(
        32,
        (_) => List.generate(3, (_) => RpgCachedGradient(program)),
      ),
      rays = List.generate(12, (_) => RpgCachedGradient(program)),
      edges = List.generate(4, (_) => RpgCachedGradient(program)),
      bloom = RpgCachedGradient(program);
  final List<List<RpgCachedGradient>> particles, rings;
  final List<RpgCachedGradient> rays, edges;
  final RpgCachedGradient bloom;
  void dispose() {
    for (final a in particles) {
      for (final g in a) {
        g.dispose();
      }
    }
    for (final a in rings) {
      for (final g in a) {
        g.dispose();
      }
    }
    for (final g in rays) {
      g.dispose();
    }
    for (final g in edges) {
      g.dispose();
    }
    bloom.dispose();
  }
}

class RpgMagicPainter {
  RpgMagicPainter(ui.FragmentProgram program) {
    for (final key in const [
      'chapterAir',
      'chapterHeader',
      'inventoryAir',
      'inventoryHeader',
      'modal',
      'strike',
      'arrival',
      'flash',
    ]) {
      _palettes[key] = _MagicPalette(program);
    }
  }
  final _palettes = <String, _MagicPalette>{};
  final _paint = ui.Paint()..isAntiAlias = true;
  final _layer = ui.Paint();
  final _path = ui.Path();
  void dispose() {
    for (final p in _palettes.values) {
      p.dispose();
    }
  }

  void _circle(
    ui.Canvas c,
    RpgCachedGradient g,
    double x,
    double y,
    double radius,
  ) {
    if (radius <= 0) return;
    _paint
      ..shader = g.shader
      ..color = const ui.Color(0xFFFFFFFF)
      ..style = ui.PaintingStyle.fill
      ..blendMode = ui.BlendMode.plus
      ..maskFilter = null;
    c.drawCircle(ui.Offset(x, y), radius, _paint);
  }

  void _spike(double x, double y, double len, double thick) {
    _path.reset();
    _path
      ..moveTo(x, y - len)
      ..quadraticBezierTo(x, y, x + thick, y)
      ..quadraticBezierTo(x, y, x, y + len)
      ..quadraticBezierTo(x, y, x - thick, y)
      ..quadraticBezierTo(x, y, x, y - len)
      ..close();
  }

  void draw(
    ui.Canvas c,
    String key,
    RpgMagicState s,
    RpgMagicOptions o, {
    double rays = 1,
    bool fade = false,
  }) {
    final palette = _palettes[key]!,
        w = o.width,
        h = o.height,
        ox = w * o.originX,
        oy = h * o.originY,
        I = s.intensity,
        t = o.calm ? 0.0 : s.time,
        reach = o.reach;
    c.save();
    c.clipRect(ui.Rect.fromLTWH(0, 0, w, h));
    c.saveLayer(ui.Rect.fromLTWH(0, 0, w, h), _layer);
    if (I > .01) {
      final g = palette.bloom
        ..set(s, ox, oy, reach, .7 * I, .6, middle: .35, b: .28 * I, c: 0);
      _circle(c, g, ox, oy, reach);
      if (rays > .01) {
        for (var i = 0; i < 12; i++) {
          final a = i * .5236 + t * .06 * (i.isOdd ? 1 : -1),
              spread = .035 + .025 * math.sin(t * .9 + i * 1.7),
              len = reach * (1 + .4 * math.sin(t * .6 + i * 2.3));
          final g = palette.rays[i]
            ..set(
              s,
              ox,
              oy,
              reach * 1.5,
              .5 * I * (.45 + .35 * math.sin(t * 1.3 + i * .9)) * rays,
              .7,
            );
          _path.reset();
          _path
            ..moveTo(ox, oy)
            ..lineTo(
              ox + math.cos(a - spread) * len,
              oy + math.sin(a - spread) * len,
            )
            ..lineTo(
              ox + math.cos(a + spread) * len,
              oy + math.sin(a + spread) * len,
            )
            ..close();
          _paint
            ..shader = g.shader
            ..color = const ui.Color(0xFFFFFFFF)
            ..style = ui.PaintingStyle.fill
            ..blendMode = ui.BlendMode.plus
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4);
          c.drawPath(_path, _paint);
        }
      }
    }
    for (var i = 0; i < s.rings.length; i++) {
      final r = s.rings[i];
      if (r.age < 0) continue;
      final t = r.age / r.life,
          radius = r.radius * (1 - math.pow(1 - t, 3)),
          fade = math.pow(1 - t, 1.6).toDouble(),
          cache = palette.rings[i % 32];
      if (t < .35) {
        final f = 1 - t / .35;
        cache[0].set(
          s,
          r.x,
          r.y,
          r.radius * .55,
          .85 * f,
          .7,
          middle: .4,
          b: .3 * f,
        );
        _circle(c, cache[0], r.x, r.y, r.radius * .55);
      }
      cache[1].set(s, 0, 0, 1, .55 * fade, 0, b: .55 * fade);
      _paint
        ..shader = cache[1].shader
        ..color = const ui.Color(0xFFFFFFFF)
        ..blendMode = ui.BlendMode.plus
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 10 * (1 - t) + 2
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6);
      c.drawCircle(ui.Offset(r.x, r.y), radius.toDouble(), _paint);
      cache[2].set(s, 0, 0, 1, .9 * fade, .65, b: .9 * fade, whiteB: .65);
      _paint
        ..shader = cache[2].shader
        ..strokeWidth = 2.2 * (1 - t) + .6
        ..maskFilter = null;
      c.drawCircle(ui.Offset(r.x, r.y), radius.toDouble(), _paint);
    }
    for (var i = 0; i < s.sparks.length; i++) {
      final p = s.sparks[i],
          cache = palette.particles[i % 128],
          life = p.age / p.life;
      var a = math.sin(life * math.pi);
      if (p.kind == 2) {
        final twinkle = .55 + .45 * math.sin(t * 2.4 + p.spin * 3);
        cache[0].set(s, p.x, p.y, p.size * 3, .5 * a * twinkle, .5);
        _circle(c, cache[0], p.x, p.y, p.size * 3);
        continue;
      }
      if (p.kind == 0) {
        cache[3].set(s, 0, 0, 1, .7 * a, .6, b: .7 * a, whiteB: .6);
        _circle(c, cache[3], p.x, p.y, p.size);
        continue;
      }
      a *= p.vx == 0 ? .72 + .28 * math.sin(t * 17 + p.spin * 7) : 1;
      final radius = p.size * (.4 + .6 * a),
          speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
      if (speed > 60) {
        final trail = math.min(speed * .045, 18.0),
            tx = p.x - p.vx / speed * trail,
            ty = p.y - p.vy / speed * trail;
        cache[1].set(
          s,
          tx,
          ty,
          1,
          0,
          0,
          b: .8 * a,
          whiteB: .6,
          linear: true,
          endX: p.x,
          endY: p.y,
        );
        _paint
          ..shader = cache[1].shader
          ..color = const ui.Color(0xFFFFFFFF)
          ..blendMode = ui.BlendMode.plus
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = radius * .7
          ..strokeCap = ui.StrokeCap.round
          ..maskFilter = null;
        c.drawLine(ui.Offset(tx, ty), ui.Offset(p.x, p.y), _paint);
      }
      cache[0].set(s, p.x, p.y, radius * 2.6, .45 * a, 0);
      _circle(c, cache[0], p.x, p.y, radius * 2.6);
      c.save();
      c.translate(p.x, p.y);
      c.rotate((p.spin * 30 + life * 50) * math.pi / 180);
      c.translate(-p.x, -p.y);
      cache[3].set(s, 0, 0, 1, a, .75, b: a, whiteB: .75);
      _paint
        ..shader = cache[3].shader
        ..style = ui.PaintingStyle.fill
        ..blendMode = ui.BlendMode.plus
        ..maskFilter = null;
      _spike(p.x, p.y, radius * 2.1, radius * 1.5);
      c.drawPath(_path, _paint);
      c.translate(p.x, p.y);
      c.rotate(math.pi / 4);
      c.translate(-p.x, -p.y);
      cache[4].set(s, 0, 0, 1, .55 * a, .5, b: .55 * a, whiteB: .5);
      _paint.shader = cache[4].shader;
      _spike(p.x, p.y, radius * .95, radius * .8);
      c.drawPath(_path, _paint);
      cache[2].set(s, p.x, p.y, radius * .6, a, 1, whiteB: 1);
      _circle(c, cache[2], p.x, p.y, radius * .6);
      c.restore();
    }
    if (fade && w > 28 && h > 28) {
      void edge(int i, double x, double y, double ex, double ey, ui.Rect r) {
        palette.edges[i].set(
          s,
          x,
          y,
          1,
          1,
          1,
          b: 0,
          whiteB: 1,
          linear: true,
          endX: ex,
          endY: ey,
        );
        _paint
          ..shader = palette.edges[i].shader
          ..color = const ui.Color(0xFFFFFFFF)
          ..style = ui.PaintingStyle.fill
          ..maskFilter = null
          ..blendMode = ui.BlendMode.dstOut;
        c.drawRect(r, _paint);
      }

      edge(0, 0, 0, 0, 14, ui.Rect.fromLTWH(0, 0, w, 14));
      edge(1, 0, h, 0, h - 14, ui.Rect.fromLTWH(0, h - 14, w, 14));
      edge(2, 0, 0, 14, 0, ui.Rect.fromLTWH(0, 0, 14, h));
      edge(3, w, 0, w - 14, 0, ui.Rect.fromLTWH(w - 14, 0, 14, h));
    }
    c.restore();
    c.restore();
    _paint
      ..shader = null
      ..maskFilter = null
      ..style = ui.PaintingStyle.fill
      ..blendMode = ui.BlendMode.srcOver
      ..strokeCap = ui.StrokeCap.butt;
  }
}
