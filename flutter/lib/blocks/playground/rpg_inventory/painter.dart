import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'model.dart';
import 'resources.dart';
import 'native_physics.dart';
import 'native_effects.dart';
import 'magic_painter.dart';

const _text = Color(0xFFEAF6FF),
    _muted = Color(0xFF8FAEC4),
    _gold = Color(0xFFF6C453);
const _azure = [Color(0xFF5CCBFF), Color(0xFF2EA8FF), Color(0xFF1A84E4)];
double _mix(double a, double b, double t) => a + (b - a) * t;

/// Retains decoded artwork, fragment shader instances and cached text between frames.
class RpgRenderer {
  RpgRenderer(this.resources) {
    _meterShader = resources.programs['meter']!.fragmentShader();
    _magicPainter = RpgMagicPainter(resources.programs['magic_gradient']!);
    for (final name in ['haze', 'sheen', 'seal']) {
      auras[name] = resources.programs[name]!.fragmentShader();
    }
  }
  final RpgResources resources;
  late final ui.FragmentShader _meterShader;
  final _liquidPrograms = <RpgLiquidState, RpgBottleShaders>{};
  final _native = RpgNativeEffects();
  late final RpgMagicPainter _magicPainter;
  final _liquidBody = Path(),
      _liquidLens = Path(),
      _liquidRim = Path(),
      _glintPath = Path();
  final _liquidPoints = Float32List(72),
      _liquidUniforms = Float32List(22),
      _glassUniforms = Float32List(9),
      _auraUniforms = Float32List(22);
  final _layerPaint = Paint();
  final auras = <String, ui.FragmentShader>{};
  final Paint _paint = Paint()
    ..isAntiAlias = true
    ..filterQuality = FilterQuality.low;
  void dispose() {
    _meterShader.dispose();
    _magicPainter.dispose();
    for (final p in _liquidPrograms.values) {
      p.dispose();
    }
    for (final p in auras.values) {
      p.dispose();
    }
  }

  void art(Canvas c, String name, Rect r, [double alpha = 1]) {
    final image = resources.images[name]!;
    _paint
      ..shader = null
      ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0, 1))
      ..blendMode = BlendMode.srcOver;
    c.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      r,
      _paint,
    );
    _paint.color = const Color(0xFFFFFFFF);
  }

  double textWidth(String value, double size, {bool bold = false}) =>
      textPainter(
        value,
        typeStyle(
          size,
          _text,
          family: bold ? 'RpgInventoryBold' : 'RpgInventoryRegular',
        ),
      ).width.ceilToDouble();

  void odometer(
    Canvas c,
    String value,
    double x,
    double y,
    double size,
    Color color,
  ) {
    final widths = [
      for (final char in value.split(''))
        int.tryParse(char) != null
            ? (size * .62).roundToDouble()
            : textWidth(char, size, bold: true),
    ];
    var left = x - widths.fold(0.0, (a, b) => a + b) / 2;
    for (var i = 0; i < widths.length; i++) {
      text(
        c,
        value[i],
        left + widths[i] / 2,
        y,
        size: size,
        color: color,
        bold: true,
      );
      left += widths[i];
    }
  }

  void paragraph(
    Canvas c,
    String value,
    Rect bounds,
    double size,
    Color color, {
    bool bold = false,
    int maxLines = 2,
  }) {
    final p = textPainter(
      value,
      typeStyle(
        size,
        color,
        family: bold ? 'RpgInventoryBold' : 'RpgInventoryRegular',
      ),
      width: bounds.width,
      align: TextAlign.center,
      maxLines: maxLines,
    );
    p.paint(c, bounds.topLeft);
  }

  // Chapter.tsx uses separately measured words in a wrapping row with 4-point gaps.
  void quote(Canvas c, Rect bounds) {
    const value =
        '“The magical seal hums beneath your hand. It could be broken — but at a cost.”';
    final rows = <List<String>>[[]], rowWidths = <double>[0];
    for (final word in value.split(' ')) {
      final width = textWidth(word, 16), gap = rows.last.isEmpty ? 0.0 : 4.0;
      if (rowWidths.last + gap + width > bounds.width && rows.last.isNotEmpty) {
        rows.add([]);
        rowWidths.add(0);
      }
      rowWidths[rowWidths.length - 1] += (rows.last.isEmpty ? 0 : 4) + width;
      rows.last.add(word);
    }
    final line = textPainter(
      'Hg',
      typeStyle(16, _text, family: 'RpgInventoryRegular'),
    ).height;
    for (var row = 0; row < rows.length; row++) {
      var x = bounds.center.dx - rowWidths[row] / 2;
      final y = bounds.center.dy + (row - (rows.length - 1) / 2) * line;
      for (final word in rows[row]) {
        final width = textWidth(word, 16);
        text(
          c,
          word,
          x,
          y,
          size: 16,
          color: const Color(0xFFE3EEF6),
          align: TextAlign.left,
        );
        x += width + 4;
      }
    }
  }

  void text(
    Canvas c,
    String s,
    double x,
    double y, {
    double size = 15,
    Color color = _text,
    bool bold = false,
    TextAlign align = TextAlign.center,
  }) {
    final p = textPainter(
      s,
      typeStyle(
        size,
        color,
        family: bold ? 'RpgInventoryBold' : 'RpgInventoryRegular',
      ),
      align: align,
    );
    p.paint(
      c,
      Offset(
        x -
            (align == TextAlign.left
                ? 0
                : align == TextAlign.right
                ? p.width
                : p.width / 2),
        y - p.height / 2,
      ),
    );
  }

  void glyph(Canvas c, String s, double x, double y, [double size = 18]) {
    final p = textPainter(
      s,
      typeStyle(size, _text, family: 'RpgInventoryIcons'),
    );
    p.paint(c, Offset(x - p.width / 2, y - p.height / 2));
  }

  void fill(
    Canvas c,
    Rect r,
    List<Color> colors, [
    double radius = 0,
    Color? stroke,
    List<double>? positions,
    bool diagonal = false,
  ]) {
    final start = diagonal ? Offset(r.left + r.width * .3, r.top) : r.topCenter;
    final projection = diagonal
        ? 1.16 / (.16 / (r.width * r.width) + 1 / (r.height * r.height))
        : 0.0;
    final end = diagonal
        ? start + Offset(.4 / r.width, 1 / r.height) * projection
        : r.bottomCenter;
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.srcOver
      ..shader = ui.Gradient.linear(
        start,
        end,
        colors,
        positions ??
            (colors.length == 2
                ? null
                : colors.length == 3
                ? const [0, .5, 1]
                : List<double>.generate(
                    colors.length,
                    (i) => i / (colors.length - 1),
                  )),
      );
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), _paint);
    _paint.shader = null;
    if (stroke != null) {
      _paint
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), _paint);
      _paint.style = PaintingStyle.fill;
    }
  }

  void glow(
    Canvas c,
    double x,
    double y,
    double radius,
    Color tint, [
    double alpha = .35,
  ]) {
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..blendMode = BlendMode.srcOver
      ..shader = ui.Gradient.radial(Offset(x, y), radius, [
        tint.withValues(alpha: alpha),
        tint.withValues(alpha: 0),
      ]);
    c.drawCircle(Offset(x, y), radius, _paint);
    _paint.shader = null;
  }

  void burst(
    Canvas c,
    double x,
    double y,
    double age,
    Color tint,
    double strength,
  ) {
    if (age < 0 || age > 1) return;
    final life = 1 - age;
    glow(c, x, y, 12 + age * 80, tint, life * strength * .35);
    _paint
      ..color = tint.withValues(alpha: life * 100 / 255)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 * life;
    c.drawCircle(
      Offset(x, y),
      (1 - math.pow(1 - age, 3)) * strength * 100,
      _paint,
    );
    _paint.style = PaintingStyle.fill;
    for (var i = 0; i < 24; i++) {
      final a = i * 2.399963, speed = 25 + i * 17 % 43;
      final distance = (1 - math.exp(-age * 4)) * speed * strength;
      _paint.color = tint.withValues(alpha: life * life * 220 / 255);
      c.drawCircle(
        Offset(
          x + math.cos(a) * distance,
          y + math.sin(a) * distance + age * age * 8,
        ),
        (1 + i % 3) * life * .6,
        _paint,
      );
    }
  }

  void button(
    Canvas c,
    Rect r,
    String label, {
    String tone = 'azure',
    double size = 15,
    String? icon,
  }) {
    final colors = tone == 'ember'
        ? [
            const Color(0xFFFF8452),
            const Color(0xFFF04A30),
            const Color(0xFFC92B20),
          ]
        : tone == 'steel'
        ? [const Color(0xFF627F94), const Color(0xFF475F72)]
        : _azure;
    fill(c, r, colors, math.min(14, r.height / 2), null, null, tone != 'steel');
    if (icon == null) {
      text(
        c,
        label,
        r.center.dx,
        r.center.dy,
        size: size,
        color: const Color(0xFFFFFFFF),
        bold: true,
      );
    } else {
      final iconWidth = textPainter(
        icon,
        typeStyle(size + 1, _text, family: 'RpgInventoryIcons'),
      ).width;
      final left =
          r.center.dx -
          (iconWidth + 7 + textWidth(label, size, bold: true)) / 2;
      glyph(c, icon, left + iconWidth / 2, r.center.dy, size + 1);
      text(
        c,
        label,
        left + iconWidth + 7,
        r.center.dy,
        size: size,
        color: const Color(0xFFFFFFFF),
        bold: true,
        align: TextAlign.left,
      );
    }
  }

  void iconButton(
    Canvas c,
    double x,
    double y,
    String icon, [
    bool boxed = true,
  ]) {
    if (boxed)
      fill(
        c,
        rpgRect(x + 2, y + 2, 40, 40),
        [const Color(0xFF0F2232), const Color(0xFF0A1824)],
        20,
        const Color(0xFF11283A),
      );
    glyph(c, icon, x + 22, y + 22, boxed ? 17 : 22);
  }

  // Exact NotchCanvasView path geometry, including the concave shoulders.
  void _tab(
    Path p,
    double cx,
    double width,
    double depth,
    double edge,
    double sign,
    double round,
  ) {
    final half = width / 2;
    if (half < 1 || depth < .5) return;
    final shoulder = math.min(14.0, depth * .85);
    final slant = math.min(depth * .32, half * .3);
    final corner = math.min(round, math.min(depth * .45, half * .4));
    final ax = cx - half, tx = ax + slant, ty = edge + sign * depth;
    final f = math.min(.45, shoulder / depth);
    final px = ax + slant * f, py = edge + sign * depth * f;
    final qx = tx - slant * corner / depth, qy = ty - sign * corner;
    p
      ..lineTo(ax - shoulder, edge)
      ..quadraticBezierTo(ax, edge, px, py)
      ..lineTo(qx, qy)
      ..quadraticBezierTo(tx, ty, tx + corner, ty)
      ..lineTo(2 * cx - tx - corner, ty)
      ..quadraticBezierTo(2 * cx - tx, ty, 2 * cx - qx, qy)
      ..lineTo(2 * cx - px, py)
      ..quadraticBezierTo(2 * cx - ax, edge, 2 * cx - ax + shoulder, edge);
  }

  void _corner(
    Path p,
    double x0,
    double y0,
    double cx,
    double cy,
    double x1,
    double y1,
  ) {
    p.cubicTo(
      x0 + (cx - x0) * .55,
      y0 + (cy - y0) * .55,
      x1 + (cx - x1) * .55,
      y1 + (cy - y1) * .55,
      x1,
      y1,
    );
  }

  void _notchStroke(
    Canvas c,
    Path path,
    double cx,
    double y,
    double width,
    double glow,
    Color stroke,
    double? shimmerTime,
  ) {
    _paint
      ..shader = null
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    c.drawPath(path, _paint);
    const tint = Color(0xFF2EA8FF);
    final sweep = shimmerTime == null
        ? 0.0
        : math.sin(shimmerTime * .7) * math.max(width, 60) * .4;
    final light = ui.Gradient.radial(
      Offset(cx + sweep, y),
      math.max(width * 1.25, 110),
      [
        Color.lerp(tint, const Color(0xFFFFFFFF), .55)!,
        tint.withValues(alpha: .75),
        tint.withValues(alpha: 0),
      ],
      [0, .45, 1],
    );
    _paint.shader = light;
    if (glow > .01) {
      _paint
        ..blendMode = BlendMode.plus
        ..color = Color.fromRGBO(255, 255, 255, glow * .8)
        ..strokeWidth = 5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      c.drawPath(path, _paint);
    }
    _paint
      ..blendMode = BlendMode.srcOver
      ..maskFilter = null
      ..strokeWidth = 1.3
      ..color = Color.fromRGBO(255, 255, 255, (glow * 2.2).clamp(0.0, 1.0));
    c.drawPath(path, _paint);
    _paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFFFFFFF);
  }

  void panel(
    Canvas c,
    Rect rect, {
    double tabWidth = 150,
    double tab = 23,
    double? depth,
    double? center,
    double radius = 18,
    double glow = .07,
    Color top = const Color(0xFF10273A),
    Color bottom = const Color(0xFF0C1D2C),
    Color stroke = const Color(0xFF16324A),
    double? shimmerTime,
  }) {
    final d = depth ?? tab, left = rect.left + .75, right = rect.right - .75;
    final edge = rect.top + tab, base = rect.bottom - .75;
    final r = math.min(radius, math.min((right - left) / 2, (base - edge) / 2));
    final minCenter = left + r + tabWidth / 2 + 14,
        maxCenter = right - r - tabWidth / 2 - 14;
    final cx = right - left < 2 * r + tabWidth + 28
        ? rect.center.dx
        : (center ?? rect.center.dx).clamp(minCenter, maxCenter);
    final p = Path()
      ..moveTo(left, base - r)
      ..lineTo(left, edge + r);
    _corner(p, left, edge + r, left, edge, left + r, edge);
    _tab(p, cx, tabWidth, d, edge, -1, 9);
    p.lineTo(right - r, edge);
    _corner(p, right - r, edge, right, edge, right, edge + r);
    p.lineTo(right, base - r);
    _corner(p, right, base - r, right, base, right - r, base);
    p.lineTo(left + r, base);
    _corner(p, left + r, base, left, base, left, base - r);
    p.close();
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(Offset(0, edge - d), Offset(0, base), [
        top,
        bottom,
      ]);
    c.drawPath(p, _paint);
    _notchStroke(c, p, cx, edge - d * .5, tabWidth, glow, stroke, shimmerTime);
  }

  void bowl(Canvas c, RpgLayout l, bool inventory, {double? shimmerTime}) {
    final depth = l.top + (inventory ? 78 : 53),
        width = inventory ? 254.0 : 262.0;
    const edge = -8.0, top = Color(0xFF0A1825), bottom = Color(0xFF112739);
    final line = Path()..moveTo(-4, edge);
    _tab(line, l.w / 2, width, depth, edge, 1, 64);
    line.lineTo(l.w + 4, edge);
    final body = Path.from(line)
      ..lineTo(l.w + 4, -4)
      ..lineTo(-4, -4)
      ..close();
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, edge + depth),
        [top.withValues(alpha: 0), top, bottom],
        [0, .5, 1],
      );
    c.drawPath(body, _paint);
    _notchStroke(
      c,
      line,
      l.w / 2,
      edge + depth,
      width,
      .05,
      const Color(0xFF0F2334),
      shimmerTime,
    );
  }

  void backdrop(Canvas c, RpgLayout l, double time, bool calm) {
    final image = resources.images['ui2d/backdrop.jpg']!;
    final s = math.max(l.w / image.width, l.h / image.height);
    art(
      c,
      'ui2d/backdrop.jpg',
      rpgRect(
        (l.w - image.width * s) / 2,
        (l.h - image.height * s) / 2,
        image.width * s,
        image.height * s,
      ),
    );
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, l.h),
        [
          const Color(0xD0050F18),
          const Color(0x9A050F18),
          const Color(0x30050F18),
          const Color(0x00050F18),
        ],
        [0, .42, .75, 1],
      );
    c.drawRect(rpgRect(0, 0, l.w, l.h), _paint);
    _paint.shader = null;
  }

  void aura(
    Canvas c,
    Rect r,
    String kind,
    double time,
    double intensity, {
    double flare = 0,
    Color a = const Color(0xFF2E8FE0),
    Color b = const Color(0xFF8AD6FF),
    double radius = 17,
  }) {
    final shader = auras[kind]!;
    final floats = [
      r.width,
      r.height,
      .33,
      time,
      intensity,
      flare,
      a.r,
      a.g,
      a.b,
      a.a,
      if (kind != 'sheen') ...[b.r, b.g, b.b, b.a],
      if (kind != 'seal') ...[radius, 3.6, 0.0, 0.0, 0.0],
    ];
    for (var i = 0; i < floats.length; i++) {
      shader.setFloat(i, floats[i]);
    }
    _paint
      ..shader = shader
      ..color = const Color(0xFFFFFFFF)
      ..blendMode = kind == 'haze' ? BlendMode.srcOver : BlendMode.plus;
    c.save();
    c.translate(r.left, r.top);
    c.drawRect(rpgRect(0, 0, r.width, r.height), _paint);
    c.restore();
    _paint
      ..shader = null
      ..blendMode = BlendMode.srcOver;
  }

  void potion(
    Canvas c,
    RpgPotion p,
    Rect r,
    RpgLiquidState physics, {
    bool calm = false,
  }) {
    final fit = math.min(r.width / 640, r.height / 768) * .9,
        ox = r.center.dx - 320 * fit,
        oy = r.center.dy - 384 * fit,
        b = rpgBottleMeta[p.kind]!;
    final shaders = _liquidPrograms.putIfAbsent(
      physics,
      () => RpgBottleShaders(resources, p),
    );
    shaders.usePotion(resources, p);
    final time = physics.time,
        live = physics.animating && !calm,
        shaderTime = live ? time : 0.0;
    final left = b.left * 640,
        right = b.right * 640,
        span = right - left,
        center = (left + right) / 2;
    final base = (b.empty + (b.full - b.empty) * physics.levelNow) * 768;
    final seed =
        (p.kind == 'round' || p.kind == 'hex'
            ? 30
            : p.kind == 'cone'
            ? 15
            : p.kind == 'drop'
            ? 79
            : 33) /
        97;
    final rx = span / 2 * fit,
        ry = (b.empty - b.full) * 384 * fit,
        cx = center * fit + (r.width - 640 * fit) / 2,
        cy = (b.full + b.empty) * 384 * fit + (r.height - 768 * fit) / 2;
    final a = _auraUniforms;
    a[0] = r.width;
    a[1] = r.height;
    a[2] = 1 / 3;
    a[3] = cx;
    a[4] = cy;
    a[5] = math.max(rx, ry * .8);
    a[6] = math.max(ry, rx * .8);
    a[7] = cx;
    a[8] = (b.empty * 768 + 18) * fit + (r.height - 768 * fit) / 2;
    a[9] = rx;
    a[10] = physics.auraNow;
    a[11] = physics.glowNow;
    a[12] = shaderTime;
    a[13] = seed;
    a[14] = p.tint.r;
    a[15] = p.tint.g;
    a[16] = p.tint.b;
    a[17] = 1;
    a[18] = (p.tint.r + p.base.r) / 2;
    a[19] = (p.tint.g + p.base.g) / 2;
    a[20] = (p.tint.b + p.base.b) / 2;
    a[21] = 1;
    for (var i = 0; i < 22; i++) {
      shaders.aura.setFloat(i, a[i]);
    }
    c.save();
    c.clipRect(r);
    c.translate(r.left, r.top);
    _paint
      ..shader = shaders.aura
      ..color = const Color(0xFFFFFFFF)
      ..blendMode = BlendMode.srcOver;
    c.drawRect(Offset.zero & r.size, _paint);
    c.restore();
    _paint.shader = null;
    c.save();
    c.translate(ox, oy);
    c.scale(fit);
    final x0 = math.max(1.0, left - span * .25),
        width = math.min(right + span * .25, 639.0) - x0,
        slope = math.tan(physics.tilt);
    final body = _liquidBody..reset(),
        lens = _liquidLens..reset(),
        rim = _liquidRim..reset();
    for (var i = 0; i < 36; i++) {
      final x = x0 + width * i / 35,
          idle = live
              ? math.sin(time * 1.9 + i * .45) * 2.2 +
                    math.sin(time * 1.1 - i * .3) * 1.6
              : 0;
      final y = (base + (x - center) * slope + physics.heights[i] + idle).clamp(
        8.0,
        760.0,
      );
      _liquidPoints[i * 2] = x;
      _liquidPoints[i * 2 + 1] = y;
      if (i == 0) {
        body.moveTo(x, y);
        lens.moveTo(x, y);
        rim.moveTo(x, y);
      } else {
        body.lineTo(x, y);
        lens.lineTo(x, y);
        rim.lineTo(x, y);
      }
    }
    body
      ..lineTo(x0 + width, 768)
      ..lineTo(x0, 768)
      ..close();
    for (var i = 35; i >= 0; i--) {
      final u = i / 35 * 2 - 1;
      lens.lineTo(
        _liquidPoints[i * 2],
        _liquidPoints[i * 2 + 1] -
            span * .09 * math.sqrt(math.max(0, 1 - u * u * .45)),
      );
    }
    lens.close();
    c.saveLayer(const Rect.fromLTWH(0, 0, 640, 768), _layerPaint);
    final v = _liquidUniforms;
    v[0] = v[1] = 0;
    v[2] = 640;
    v[3] = 768;
    v[4] = shaderTime;
    v[5] = p.tint.r;
    v[6] = p.tint.g;
    v[7] = p.tint.b;
    v[8] = 1;
    v[9] = p.base.r;
    v[10] = p.base.g;
    v[11] = p.base.b;
    v[12] = 1;
    v[13] = center;
    v[14] = base;
    v[15] = slope;
    v[16] = span;
    v[17] = b.empty * 768;
    v[18] = (physics.tiltSpeed.abs() * .5 + physics.tilt.abs() * 1.5).clamp(
      0.0,
      1.0,
    );
    v[19] = seed;
    v[20] = (physics.glowNow + .35).clamp(0.0, 1.2);
    for (var layer = 0; layer < 2; layer++) {
      final shader = layer == 0 ? shaders.body : shaders.lens;
      v[21] = layer.toDouble();
      for (var i = 0; i < 22; i++) {
        shader.setFloat(i, v[i]);
      }
      _paint
        ..shader = shader
        ..color = const Color(0xFFFFFFFF);
      c.drawPath(layer == 0 ? body : lens, _paint);
    }
    _paint.shader = null;
    final floor = b.empty * 768, depth = math.max(floor - base, 40.0);
    for (var i = 0; i < physics.bubbles.length; i++) {
      final q = physics.bubbles[i],
          rise = (q.y / depth).clamp(0.0, 1.0),
          radius = q.radius * math.min(1.0, q.age / .2) * (.8 + .35 * rise);
      if (radius < .5) continue;
      final x =
              center +
              q.x * span * .3 +
              math.sin(time * 2.6 + q.phase) * (2 + 7 * rise),
          y = floor - q.y,
          cache = shaders.bubbles[i];
      cache[0].setRgb(
        p.tint.r,
        p.tint.g,
        p.tint.b,
        x,
        y,
        radius,
        .04,
        .6,
        middle: .6,
        b: .1,
        whiteB: .6,
        middle2: .86,
        c: .42,
        whiteC: 1,
        d: 0,
        whiteD: 1,
      );
      _paint
        ..shader = cache[0].shader
        ..color = const Color(0xFFFFFFFF)
        ..blendMode = BlendMode.plus
        ..style = PaintingStyle.fill;
      c.drawCircle(Offset(x, y), radius, _paint);
      cache[1].setRgb(
        p.tint.r,
        p.tint.g,
        p.tint.b,
        x,
        y + radius * .42,
        radius * .55,
        .3,
        .7,
      );
      _paint.shader = cache[1].shader;
      c.drawCircle(Offset(x, y + radius * .42), radius * .55, _paint);
      final px = x - radius * .36, py = y - radius * .38;
      cache[2].setRgb(
        p.tint.r,
        p.tint.g,
        p.tint.b,
        px,
        py,
        radius * .34,
        .95,
        1,
        whiteB: 1,
      );
      _paint.shader = cache[2].shader;
      c.drawCircle(Offset(px, py), radius * .34, _paint);
    }
    _paint
      ..shader = null
      ..blendMode = BlendMode.plus
      ..style = PaintingStyle.stroke;
    for (final pop in physics.pops) {
      final ease = 1 - (1 - pop.t) * (1 - pop.t);
      _paint
        ..strokeWidth = 1.8 * (1 - pop.t) + .5
        ..color = Color.lerp(
          p.tint,
          const Color(0xFFFFFFFF),
          .6,
        )!.withValues(alpha: .42 * (1 - pop.t) * (1 - pop.t));
      c.save();
      c.translate(pop.x, pop.y);
      c.scale(1, .4);
      c.drawCircle(Offset.zero, pop.radius * (1 + 2.2 * ease), _paint);
      c.restore();
    }
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = Color.lerp(
        Color.lerp(p.tint, const Color(0xFFFFFFFF), .42)!,
        const Color(0xFFFFFFFF),
        .55,
      )!.withValues(alpha: .8);
    c.drawPath(rim, _paint);
    _paint
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.dstIn
      ..color = const Color(0xFFFFFFFF);
    c.drawImageRect(
      resources.images['potions/${p.kind}-mask.png']!,
      const Rect.fromLTWH(0, 0, 640, 768),
      const Rect.fromLTWH(0, 0, 640, 768),
      _paint,
    );
    _paint.blendMode = BlendMode.srcOver;
    c.restore();
    final g = _glassUniforms;
    g[0] = g[1] = 0;
    g[2] = 640;
    g[3] = 768;
    g[4] = center;
    g[5] = base;
    g[6] = slope;
    g[7] = span;
    g[8] = b.top * 768;
    for (var i = 0; i < 9; i++) {
      shaders.glass.setFloat(i, g[i]);
    }
    _paint
      ..shader = shaders.glass
      ..color = const Color(0xFFFFFFFF);
    c.drawRect(const Rect.fromLTWH(0, 0, 640, 768), _paint);
    _paint.shader = null;
    art(c, 'potions/${p.kind}-glass.png', const Rect.fromLTWH(0, 0, 640, 768));
    for (final glint in physics.glints) {
      final life = glint.t / .9,
          s = math.sin(life * math.pi),
          size = 28 * s,
          x = left + glint.x * span,
          y = (b.full + (b.empty - b.full) * glint.y) * 768;
      final path = _glintPath..reset();
      path
        ..moveTo(x, y - size)
        ..quadraticBezierTo(x, y, x + size * .3, y)
        ..quadraticBezierTo(x, y, x, y + size)
        ..quadraticBezierTo(x, y, x - size * .3, y)
        ..quadraticBezierTo(x, y, x, y - size)
        ..close();
      _paint
        ..shader = null
        ..blendMode = BlendMode.plus
        ..color = Color.fromRGBO(255, 255, 255, .9 * s);
      c.save();
      c.translate(x, y);
      c.rotate(life * 40 * math.pi / 180);
      c.translate(-x, -y);
      c.drawPath(path, _paint);
      c.restore();
    }
    _paint
      ..blendMode = BlendMode.srcOver
      ..shader = null
      ..color = const Color(0xFFFFFFFF);
    c.restore();
  }

  void magic(
    Canvas c,
    RpgEngine e,
    String key, {
    double rays = 1,
    bool fade = false,
  }) {
    _magicPainter.draw(
      c,
      key,
      _native.magic(key),
      _native.magicOptions(key),
      rays: rays,
      fade: fade,
    );
  }

  void draw(Canvas c, RpgEngine e) {
    _native.sync(e);
    final l = e.layout,
        t = e.now,
        screen = rpgRect(0, 0, e.layout.w, e.layout.h);
    final blur = e.modal && !e.reduced ? 8 * e.modalOpacity(t) : 0.0;
    if (blur > .01)
      c.saveLayer(
        screen,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: blur,
            sigmaY: blur,
            tileMode: TileMode.clamp,
          ),
      );
    backdrop(c, l, e.artTime(t), e.reduced);
    if (e.inventory) {
      inventory(c, e);
    } else {
      chapter(c, e);
    }
    if (blur > .01) c.restore();
    if (e.modal) modal(c, e);
    if (e.modal && e.flight != null && e.flightRect != null) {
      potion(
        c,
        rpgPotions[e.flight!],
        e.flightRect!,
        _native.liquid('flyer'),
        calm: e.reduced,
      );
    }
    magic(c, e, 'arrival');
  }

  /// Literal StageFX meter: recessed SDF track, travelling stripes/current,
  /// top gloss and inner rim, a hot growth edge, gain flash, sweep and embers.
  void meter(Canvas c, Rect bar, RpgEngine e) {
    const pad = 22.0;
    final view = bar.inflate(pad), local = Offset.zero & bar.inflate(pad).size;
    final inset = (bar.height * .14).clamp(2.0, 4.0);
    const a = Color(0xFF0479D8),
        b = Color(0xFF2AA6EC),
        track = Color(0xFF081B2A);
    final uniforms = <double>[
      view.width,
      view.height,
      1 / 3,
      pad,
      inset,
      e.meterValue,
      (e.meterSpeed * 2.5).clamp(0.0, 1.0),
      e.artTime(e.now),
      e.meterFlash,
      e.meterGlint,
      24,
      e.reduced ? 0 : 22,
      a.r,
      a.g,
      a.b,
      a.a,
      b.r,
      b.g,
      b.b,
      b.a,
      track.r,
      track.g,
      track.b,
      track.a,
    ];
    for (var i = 0; i < uniforms.length; i++) {
      _meterShader.setFloat(i, uniforms[i]);
    }
    c.save();
    c.translate(view.left, view.top);
    c.clipRect(local);
    c.saveLayer(local, Paint());
    _paint
      ..shader = _meterShader
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.srcOver;
    c.drawRect(local, _paint);
    _paint.shader = null;
    final age = e.meterGainAge;
    if (!e.reduced && age >= 0 && age < 1.1) {
      for (var i = 0; i < 24; i++) {
        final birth = .035 + i * .018, elapsed = age - birth;
        final r1 = hash01(671, i), r2 = hash01(919, i), life = .28 + r2 * .3;
        if (elapsed < 0 || elapsed >= life) continue;
        final decay = math.exp(-3 * elapsed), travel = (1 - decay) / 3;
        final vx0 = 70 + r2 * 130, vy0 = (r1 - .5) * 170, size = .8 + r1 * 1.2;
        final filledWidth = math.max(
          bar.height - 2 * inset,
          (bar.width - 2 * inset) * e.meterGainValueAt(birth),
        );
        final head = Offset(
          pad + inset + filledWidth + 1 + vx0 * travel,
          pad +
              inset +
              r1 * (bar.height - 2 * inset) +
              vy0 * travel +
              70 / 3 * (elapsed - travel),
        );
        final vx = vx0 * decay,
            vy = vy0 * decay + 70 / 3 * (1 - decay),
            speed = math.sqrt(vx * vx + vy * vy);
        final trail = (speed * .06).clamp(size, 14.0),
            unit = speed > .01
                ? Offset(vx / speed, vy / speed)
                : const Offset(1, 0);
        final tail = head - unit * trail, fraction = elapsed / life;
        final alpha = math.sin(fraction * math.pi) * (1 - fraction * .4);
        _paint
          ..blendMode = BlendMode.plus
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = size * .9
          ..shader = ui.Gradient.linear(tail, head, [
            b.withValues(alpha: 0),
            Color.lerp(
              b,
              const Color(0xFFFFFFFF),
              .85,
            )!.withValues(alpha: .95 * alpha),
          ]);
        c.drawLine(tail, head, _paint);
        _paint
          ..style = PaintingStyle.fill
          ..shader = ui.Gradient.radial(head, size * 2.2, [
            b.withValues(alpha: .55 * alpha),
            b.withValues(alpha: 0),
          ]);
        c.drawCircle(head, size * 2.2, _paint);
      }
    }
    // Fade the same 20-point outer margin as the source, including stray embers.
    const fade = pad - 2;
    _paint
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.dstOut
      ..color = const Color(0xFFFFFFFF);
    void edge(Rect r, Offset start, Offset end) {
      _paint.shader = ui.Gradient.linear(start, end, [
        const Color(0xFFFFFFFF),
        const Color(0x00FFFFFF),
      ]);
      c.drawRect(r, _paint);
    }

    edge(rpgRect(0, 0, local.width, fade), Offset.zero, const Offset(0, fade));
    edge(
      rpgRect(0, local.height - fade, local.width, fade),
      Offset(0, local.height),
      Offset(0, local.height - fade),
    );
    edge(rpgRect(0, 0, fade, local.height), Offset.zero, const Offset(fade, 0));
    edge(
      rpgRect(local.width - fade, 0, fade, local.height),
      Offset(local.width, 0),
      Offset(local.width - fade, 0),
    );
    c.restore();
    c.restore();
    _paint
      ..shader = null
      ..blendMode = BlendMode.srcOver
      ..strokeCap = StrokeCap.butt;
  }

  void chapter(Canvas c, RpgEngine e) {
    final l = e.layout, t = e.now;
    bowl(c, l, false, shimmerTime: e.reduced || e.modal ? null : e.artTime(t));
    iconButton(c, 8, l.top - 6, '\ue04c');
    iconButton(c, l.w - 52, l.top - 6, '\ue465');
    magic(c, e, 'chapterHeader', rays: 0, fade: true);
    final levelWidth = textWidth('Level:', 18, bold: true);
    final levelLeft = l.w / 2 - (30 + 8 + levelWidth + 8 + 11) / 2;
    art(c, 'icons3d/bolt.png', rpgRect(levelLeft, l.top + 1, 30, 30));
    text(
      c,
      'Level:',
      levelLeft + 38,
      l.top + 16,
      size: 18,
      bold: true,
      align: TextAlign.left,
    );
    odometer(
      c,
      '4',
      levelLeft + 38 + levelWidth + 8 + 5.5,
      l.top + 16,
      18,
      const Color(0xFF2EA8FF),
    );
    final xp = rpgRect(16, l.top + 73, l.w - 32, 24);
    meter(c, xp, e);
    final ease = e.reduced ? 1.0 : smoothstep((t - e.choiceAt) / .45);
    final chipW = (l.w - 62) / 4;
    const icons = ['orb-heart', 'orb-coin', 'orb-flame', 'orb-drop'];
    for (var i = 0; i < 4; i++) {
      final x = 16 + i * (chipW + 10);
      fill(
        c,
        rpgRect(x, l.top + 122, chipW, 32),
        [const Color(0xFF12293B), const Color(0xFF0B1B29)],
        16,
        const Color(0xFF17354D),
      );
      art(c, 'icons3d/${icons[i]}.png', rpgRect(x - 1, l.top + 121, 34, 34));
      odometer(
        c,
        rpgChoices[e.choice].stats[i],
        x + (chipW + 24) / 2,
        l.top + 138,
        13,
        _text,
      );
    }
    panel(
      c,
      l.chapterCard,
      shimmerTime: e.reduced || e.modal ? null : e.artTime(t),
    );
    aura(
      c,
      rpgRect(15, l.chapterCard.top + 24, l.w - 30, 174),
      'haze',
      e.artTime(t),
      .3,
      a: const Color(0xFF1C6FC0),
      b: const Color(0xFF4FB4FF),
    );
    aura(
      c,
      rpgRect(l.w / 2 - 82, l.chapterCard.top + 29, 164, 164),
      'seal',
      e.artTime(t),
      .15,
      flare: e.reduced || t - e.choiceAt > 1.2
          ? 0
          : math.exp(-(t - e.choiceAt) * 2.4),
    );
    text(
      c,
      'CHAPTER 3',
      l.w / 2,
      l.chapterCard.top + 15.5,
      size: 13,
      bold: true,
    );
    quote(
      c,
      Rect.fromLTRB(
        l.chapterCard.left + 52,
        l.chapterCard.top + 35,
        l.chapterCard.right - 52,
        l.chapterCard.bottom - 14,
      ),
    );
    final selected = Rect.lerp(
      l.choice(e.oldChoice),
      l.choice(e.choice),
      ease,
    )!;
    glow(
      c,
      selected.center.dx,
      selected.center.dy + 10,
      selected.width * .5,
      const Color(0xFF2EA8FF),
      .2,
    );
    fill(c, selected, _azure, 12, const Color(0x669EDCFF), null, true);
    aura(
      c,
      selected,
      'sheen',
      e.artTime(t),
      e.reduced ? 0 : 1,
      a: const Color(0xFFBFE9FF),
      radius: 12,
    );
    for (var i = 0; i < 3; i++) {
      final r = l.choice(i);
      if (i != e.choice && i != e.oldChoice || ease >= .99 && i != e.choice) {
        fill(
          c,
          r,
          [const Color(0xFF0D2132), const Color(0xFF11283B)],
          12,
          const Color(0xFF11293C),
        );
      }
      text(
        c,
        rpgChoices[i].text,
        r.center.dx,
        r.center.dy,
        size: 15,
        color: i == e.choice
            ? const Color(0xFFFFFFFF)
            : const Color(0xFFE4EEF6),
        bold: true,
      );
    }
    magic(c, e, 'strike');
    for (var i = 0; i < 3; i++) {
      final r = l.slot(i);
      fill(
        c,
        r,
        [const Color(0xFF0F2437), const Color(0xFF0B1C2A)],
        16,
        const Color(0xFF10263A),
      );
      if (i == 0) {
        glow(c, r.center.dx, r.center.dy, 34, const Color(0xFFFF5A2E), .3);
        art(
          c,
          'icons3d/shield.png',
          Rect.fromCenter(center: r.center, width: 52, height: 52),
        );
      }
      if (i == 2) {
        glow(c, r.center.dx, r.center.dy, 34, const Color(0xFF5E8BFF), .3);
        art(
          c,
          'icons3d/drop.png',
          Rect.fromCenter(center: r.center, width: 48, height: 48),
        );
      }
      if (i == 1 && e.equipped == null)
        glyph(c, '\ue141', r.center.dx, r.center.dy, 24);
    }
    final equipped = e.equipped;
    if (equipped != null && !(e.modal && e.lifted == equipped))
      potion(
        c,
        rpgPotions[equipped],
        l.slotBottle,
        _native.liquid('slot'),
        calm: e.reduced,
      );
    tabs(c, e);
  }

  void tabs(Canvas c, RpgEngine e) {
    final l = e.layout, y = l.h - l.bottom - 42, column = (l.w - 16) / 5;
    final cx = 8 + column * (e.tab + .5), edge = e.tab == 0 || e.tab == 4;
    panel(
      c,
      rpgRect(0, y, l.w, l.bottom + 42),
      tabWidth: 92,
      tab: 15,
      depth: edge ? 0 : 15,
      center: cx,
      radius: 26,
      glow: .1,
      top: const Color(0xFF0C1E2D),
      bottom: const Color(0xFF07111A),
      stroke: const Color(0xFF122C40),
    );
    fill(
      c,
      rpgRect(cx - 35, y + (edge ? 18 : 3), 70, edge ? 48 : 63),
      [
        const Color(0xFF1E4A6C),
        const Color(0xFF12324B),
        const Color(0x000B1E2E),
      ],
      18,
      null,
      const [0, .55, 1],
    );
    const names = ['you', 'talents', 'history', 'voyage', 'diary'];
    for (var i = 0; i < 5; i++) {
      final x = 8 + column * (i + .5), name = names[i];
      art(
        c,
        'ui2d/tab-$name${i == e.tab ? '-on' : ''}.png',
        rpgRect(x - 13, y + 19, 26, 26),
      );
      text(
        c,
        name[0].toUpperCase() + name.substring(1),
        x,
        y + 52,
        size: 11,
        color: i == e.tab ? _text : _muted,
        bold: i == e.tab,
      );
    }
  }

  void inventory(Canvas c, RpgEngine e) {
    final l = e.layout, t = e.now;
    magic(c, e, 'inventoryAir');
    bowl(c, l, true, shimmerTime: e.reduced || e.modal ? null : e.artTime(t));
    magic(c, e, 'inventoryHeader', rays: 0, fade: true);
    text(c, 'INVENTORY', l.w / 2, l.top + 30, size: 15, bold: true);
    iconButton(c, 8, l.top + 8, '\ue04c');
    iconButton(c, l.w - 52, l.top + 8, '\ue465');
    fill(
      c,
      rpgRect(12, l.top + 92, l.w - 24, 3 * l.inventoryHeight + 64),
      [const Color(0xFF0B1C2A), const Color(0xFF091621)],
      18,
      const Color(0xFF12293B),
    );
    final order = e.order,
        u = e.reduced ? 1.0 : smoothstep((t - e.sortAt) / .54);
    for (var i = 0; i < 5; i++) {
      final p = rpgPotions[i],
          r = Rect.lerp(
            l.inventoryCard(e.oldOrder.indexOf(i)),
            l.inventoryCard(order.indexOf(i)),
            u,
          )!;
      fill(
        c,
        r,
        [const Color(0xFF0E2232), const Color(0xFF0A1825)],
        14,
        e.equipped == i ? const Color(0x883FB6FF) : const Color(0xFF142D41),
      );
      if (!(e.modal && e.lifted == i))
        potion(
          c,
          p,
          rpgRect(r.left + 2, r.top + 1, l.inventoryWidth - 2, r.height - 44),
          _native.liquid('inventory$i'),
          calm: e.reduced,
        );
      final quantity = 'x ${p.qty}',
          nameWidth = textWidth(p.name, 13, bold: true);
      final quantityWidth = textWidth(quantity, 13, bold: true);
      final nameLeft = r.center.dx - (nameWidth + 4 + quantityWidth) / 2;
      text(
        c,
        p.name,
        nameLeft,
        r.bottom - 39,
        size: 13,
        bold: true,
        align: TextAlign.left,
      );
      text(
        c,
        quantity,
        nameLeft + nameWidth + 4,
        r.bottom - 39,
        size: 13,
        color: _gold,
        bold: true,
        align: TextAlign.left,
      );
      paragraph(
        c,
        p.effect,
        rpgRect(r.left + 5, r.bottom - 27, r.width - 12, 20),
        10,
        _muted,
        maxLines: 1,
      );
      if (e.equipped == i) {
        fill(
          c,
          rpgRect(r.right - 31, r.top + 9, 22, 22),
          _azure,
          11,
          null,
          null,
          true,
        );
        glyph(c, '\ue070', r.right - 20, r.top + 20, 13);
      }
    }
  }

  void modal(Canvas c, RpgEngine e) {
    final l = e.layout, t = e.now, amount = e.modalOpacity(e.now);
    _paint
      ..shader = null
      ..color = const Color(0xFF020A12).withValues(alpha: .38 * amount);
    c.drawRect(rpgRect(0, 0, l.w, l.h), _paint);
    magic(c, e, 'modal');
    _group(c, rpgRect(0, 0, l.w, l.h), amount, () {
      final s = .94 + .06 * amount;
      c.save();
      c.translate(l.w / 2, l.h / 2);
      c.scale(s);
      c.translate(-l.w / 2, -l.h / 2 + (1 - amount) * 36);
      panel(
        c,
        l.modalPanel,
        tabWidth: e.reduced
            ? 140
            : 36 + 104 * smoothstep((t - e.openAt - .22) / .3),
        tab: 28,
        radius: 24,
        glow: .5,
        top: const Color(0xFF0F2435),
        bottom: const Color(0xFF0A1824),
        stroke: const Color(0xFF1B3E57),
        shimmerTime: e.reduced || e.closing ? null : e.artTime(t),
      );
      text(c, 'Potions', l.w / 2, l.modalTop + 16, size: 15, bold: true);
      c.save();
      c.clipRect(l.carousel);
      final trackIndex = _mix(
        e.oldIndex.toDouble(),
        e.index.toDouble(),
        e.reduced ? 1 : smoothstep((t - e.carouselAt) / .4),
      );
      for (var i = 0; i < 5; i++) {
        final p = rpgPotions[i],
            signed = i - trackIndex - e.drag / l.modalStride;
        final d = math.min(signed.abs(), 2.0),
            ease = math.pow(math.min(d, 1), 1.6).toDouble();
        final scale = 1 - .08 * ease - .04 * math.max(0, d - 1);
        final opacity = (1 - .42 * ease - .45 * math.max(0, d - 1)).clamp(
          0.0,
          1.0,
        );
        final r = rpgRect(
          l.modalCard.left + (i - trackIndex) * l.modalStride + e.drag,
          l.modalCard.top,
          l.modalWidth,
          372,
        );
        if (r.right < 0 || r.left > l.w) continue;
        _group(c, r.inflate(35), opacity, () {
          c.save();
          c.translate(r.center.dx, r.center.dy);
          c.scale(scale);
          c.translate(-r.center.dx, -r.center.dy);
          fill(
            c,
            r,
            [const Color(0xFF11283A), const Color(0xFF0B1B29)],
            18,
            e.pending == i ? const Color(0x995CC4FF) : const Color(0xFF1A3A52),
          );
          final well = rpgRect(r.left + 7, r.top + 7, r.width - 12, 156);
          fill(c, well, [const Color(0xFF0A1724), const Color(0xFF0C1D2C)], 13);
          if (!(e.flight == i && (e.closing || t - e.openAt < .76))) {
            c.save();
            c.clipRRect(
              RRect.fromRectAndRadius(well, const Radius.circular(13)),
            );
            potion(
              c,
              p,
              rpgRect(
                well.left - signed.clamp(-1.4, 1.4) * 18,
                r.top - 20,
                well.width,
                187,
              ),
              _native.liquid('modal$i'),
              calm: e.reduced,
            );
            c.restore();
          }
          paragraph(
            c,
            p.name,
            rpgRect(r.left + 13, r.top + 172, r.width - 26, 20),
            15,
            _text,
            bold: true,
            maxLines: 1,
          );
          paragraph(
            c,
            p.desc,
            rpgRect(r.left + 15, r.top + 194, r.width - 30, 30),
            11,
            _muted,
          );
          final stats = [
            ('orb-attack', 'Attack', p.attack),
            ('orb-defense', 'Defense', p.defense),
            ('orb-magic', 'Magic', p.magic),
          ];
          for (var k = 0; k < 3; k++) {
            final v = stats[k], x = r.center.dx - 58, y = r.top + 232 + k * 27;
            art(c, 'icons3d/${v.$1}.png', rpgRect(x, y, 22, 22));
            text(c, v.$2, x + 28, y + 11, size: 13, align: TextAlign.left);
            text(
              c,
              '+ ${v.$3}',
              x + 28 + textWidth(v.$2, 13) + 6,
              y + 11,
              size: 13,
              color: _gold,
              bold: true,
              align: TextAlign.left,
            );
          }
          button(
            c,
            rpgRect(r.left + 13, r.bottom - 53, r.width - 26, 40),
            e.pending == i ? 'UnEquip Item' : 'Equip Item',
            tone: e.pending == i ? 'ember' : 'azure',
            size: 14,
            icon: e.pending == i ? '\ue1b2' : '\ue070',
          );
          c.restore();
        });
      }
      c.restore();
      final by = l.modalCard.bottom + 20,
          available = l.w - 60,
          cancel = (available - 12) / 2.45;
      button(c, rpgRect(30, by, cancel, 52), 'Cancel', tone: 'steel');
      button(
        c,
        rpgRect(42 + cancel, by, available - cancel - 12, 52),
        'Save Changes',
      );
      magic(c, e, 'flash');
      c.restore();
    });
    iconButton(c, l.w - 54, l.top + 2, '\ue1b2', false);
  }
}

// ColorFilter opacity avoids Impeller applying a saveLayer alpha to each child.
void _group(Canvas c, Rect bounds, double opacity, VoidCallback draw) {
  if (opacity <= .001) return;
  final layered = opacity < .999;
  if (layered)
    c.saveLayer(
      bounds,
      Paint()
        ..colorFilter = ColorFilter.matrix([
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          opacity,
          0,
        ]),
    );
  draw();
  if (layered) c.restore();
}

class RpgInventoryPainter extends CustomPainter {
  RpgInventoryPainter({
    required this.engine,
    required this.renderer,
    required this.scale,
    required this.revision,
    this.interactive = true,
  }) : super(repaint: engine);
  final RpgEngine engine;
  final RpgRenderer renderer;
  final double scale;
  final int revision;
  final bool interactive;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    renderer.draw(canvas, engine);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant RpgInventoryPainter oldDelegate) =>
      oldDelegate.engine != engine ||
      oldDelegate.renderer != renderer ||
      oldDelegate.scale != scale ||
      oldDelegate.revision != revision;
  @override
  bool shouldRebuildSemantics(covariant RpgInventoryPainter oldDelegate) =>
      shouldRepaint(oldDelegate);
  @override
  SemanticsBuilderCallback get semanticsBuilder => (Size size) {
    final nodes = [...engine.readouts, ...engine.targets];
    return [
      for (var i = 0; i < nodes.length; i++)
        CustomPainterSemantics(
          key: ValueKey('rpg-inventory-$i-${nodes[i].label}'),
          rect: Rect.fromLTRB(
            nodes[i].rect.left * scale,
            nodes[i].rect.top * scale,
            nodes[i].rect.right * scale,
            nodes[i].rect.bottom * scale,
          ),
          properties: SemanticsProperties(
            label: nodes[i].label,
            textDirection: TextDirection.ltr,
            button: nodes[i].action != null,
            onTap: interactive ? nodes[i].action : null,
          ),
        ),
    ];
  };
}
