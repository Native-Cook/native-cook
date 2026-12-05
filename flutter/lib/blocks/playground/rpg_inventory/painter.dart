import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'model.dart';
import 'resources.dart';

const _text = Color(0xFFEAF6FF),
    _muted = Color(0xFF8FAEC4),
    _gold = Color(0xFFF6C453);
const _azure = [Color(0xFF5CCBFF), Color(0xFF2EA8FF), Color(0xFF1A84E4)];
double _mix(double a, double b, double t) => a + (b - a) * t;

/// Retains decoded artwork, fragment shader instances and cached text between frames.
class RpgRenderer {
  RpgRenderer(this.resources) {
    for (final p in rpgPotions) {
      bottles[p.id] = RpgBottleShaders(resources, p);
    }
    _meterShader = resources.programs['meter']!.fragmentShader();
    for (final name in ['haze', 'sheen', 'seal']) {
      auras[name] = resources.programs[name]!.fragmentShader();
    }
  }
  final RpgResources resources;
  late final ui.FragmentShader _meterShader;
  final bottles = <String, RpgBottleShaders>{};
  final auras = <String, ui.FragmentShader>{};
  final Paint _paint = Paint()
    ..isAntiAlias = true
    ..filterQuality = FilterQuality.low;
  void dispose() {
    _meterShader.dispose();
    for (final p in bottles.values) {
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
  ]) {
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.srcOver
      ..shader = ui.Gradient.linear(
        r.topCenter,
        r.bottomCenter,
        colors,
        colors.length == 2
            ? null
            : colors.length == 3
            ? const [0, .5, 1]
            : List<double>.generate(
                colors.length,
                (i) => i / (colors.length - 1),
              ),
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
    fill(c, r, colors, math.min(14, r.height / 2));
    text(
      c,
      label,
      r.center.dx,
      r.center.dy,
      size: size,
      color: const Color(0xFFFFFFFF),
      bold: true,
    );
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

  void panel(
    Canvas c,
    Rect r, {
    double tabWidth = 150,
    double tab = 23,
    double radius = 18,
  }) {
    final edge = r.top + tab, cx = r.center.dx, half = tabWidth / 2;
    final sh = math.min(14.0, tab * .85),
        sl = math.min(tab * .32, half * .3),
        cr = math.min(9.0, tab * .45);
    final p = Path()
      ..moveTo(r.left + radius, edge)
      ..lineTo(cx - half - sh, edge)
      ..quadraticBezierTo(
        cx - half,
        edge,
        cx - half + sl * .45,
        edge - tab * .45,
      )
      ..lineTo(cx - half + sl - sl * cr / tab, r.top + cr)
      ..quadraticBezierTo(cx - half + sl, r.top, cx - half + sl + cr, r.top)
      ..lineTo(cx + half - sl - cr, r.top)
      ..quadraticBezierTo(
        cx + half - sl,
        r.top,
        cx + half - sl + sl * cr / tab,
        r.top + cr,
      )
      ..lineTo(cx + half - sl * .45, edge - tab * .45)
      ..quadraticBezierTo(cx + half, edge, cx + half + sh, edge)
      ..lineTo(r.right - radius, edge)
      ..quadraticBezierTo(r.right, edge, r.right, edge + radius)
      ..lineTo(r.right, r.bottom - radius)
      ..quadraticBezierTo(r.right, r.bottom, r.right - radius, r.bottom)
      ..lineTo(r.left + radius, r.bottom)
      ..quadraticBezierTo(r.left, r.bottom, r.left, r.bottom - radius)
      ..lineTo(r.left, edge + radius)
      ..quadraticBezierTo(r.left, edge, r.left + radius, edge)
      ..close();
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
        const Color(0xFF10273A),
        const Color(0xFF0A1824),
      ]);
    c.drawPath(p, _paint);
    _paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF1B3E57);
    c.drawPath(p, _paint);
    _paint.style = PaintingStyle.fill;
  }

  void bowl(Canvas c, RpgLayout l, bool inventory) {
    final dep = l.top + (inventory ? 78 : 53), bw = inventory ? 254.0 : 262.0;
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(l.w, 0)
      ..lineTo(l.w, -8)
      ..lineTo(l.w / 2 + bw / 2 + 24, -8)
      ..cubicTo(
        l.w / 2 + bw / 2 - 8,
        dep,
        l.w / 2 + bw / 2 - 35,
        dep,
        l.w / 2 + bw / 2 - 64,
        dep,
      )
      ..lineTo(l.w / 2 - bw / 2 + 64, dep)
      ..cubicTo(
        l.w / 2 - bw / 2 + 35,
        dep,
        l.w / 2 - bw / 2 + 8,
        dep,
        l.w / 2 - bw / 2 - 24,
        -8,
      )
      ..lineTo(0, -8)
      ..close();
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, dep), [
        const Color(0xFF0A1825),
        const Color(0xFF112739),
      ]);
    c.drawPath(p, _paint);
    _paint.shader = null;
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
    if (!calm)
      for (var i = 0; i <= 28; i++) {
        final x = i * 83.27 % l.w + math.sin(time * .4 + i) * 8;
        final y = (i * 131.43 - time * (3 + i % 4)) % l.h;
        _paint.color = const Color(
          0xFF7FC8FF,
        ).withValues(alpha: ((22 + 18 * math.sin(time + i)) / 255).clamp(0, 1));
        c.drawCircle(Offset(x, y), i % 4 == 0 ? 1.4 : .7, _paint);
      }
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
    double time, {
    double slosh = 0,
    double aura = .65,
    bool calm = false,
  }) {
    final fit = math.min(r.width / 640, r.height / 768) * .9;
    final ox = r.center.dx - 320 * fit,
        oy = r.center.dy - 384 * fit,
        b = rpgBottleMeta[p.kind]!;
    glow(
      c,
      r.center.dx,
      oy + (b.full + b.empty) * 384 * fit,
      math.max(4, r.width * .48),
      p.tint,
      aura * .28,
    );
    c.save();
    c.translate(ox, oy);
    c.scale(fit);
    final base = (b.empty + (b.full - b.empty) * p.fill) * 768;
    final left = b.left * 640, span = (b.right - b.left) * 640;
    final x0 = math.max(1.0, left - span * .25),
        width = math.min(639.0, left + span * 1.25) - x0;
    final body = Path(), lens = Path(), rim = Path();
    final points = List<Offset>.generate(36, (i) {
      final x = x0 + width * i / 35;
      final idle = calm
          ? 0.0
          : math.sin(time * 1.9 + i * .45) * 2.2 +
                math.sin(time * 1.1 - i * .3) * 1.6;
      return Offset(x, base + (x - 320) * slosh * .08 + idle);
    });
    for (var i = 0; i < 36; i++) {
      final v = points[i];
      for (final path in [body, lens, rim]) {
        if (i == 0) {
          path.moveTo(v.dx, v.dy);
        } else {
          path.lineTo(v.dx, v.dy);
        }
      }
    }
    body
      ..lineTo(x0 + width, 768)
      ..lineTo(x0, 768)
      ..close();
    for (var i = 35; i >= 0; i--) {
      final u = i / 35 * 2 - 1;
      lens.lineTo(
        points[i].dx,
        points[i].dy - span * .09 * math.sqrt(math.max(0, 1 - u * u * .45)),
      );
    }
    lens.close();
    c.saveLayer(rpgRect(0, 0, 640, 768), Paint());
    final shaders = bottles[p.id]!;
    for (var layer = 0; layer < 2; layer++) {
      final shader = layer == 0 ? shaders.body : shaders.lens;
      final floats = [
        0.0,
        0.0,
        640.0,
        768.0,
        calm ? 0.0 : time,
        p.tint.r,
        p.tint.g,
        p.tint.b,
        p.tint.a,
        p.base.r,
        p.base.g,
        p.base.b,
        p.base.a,
        320.0,
        base,
        slosh * .08,
        span,
        b.empty * 768,
        slosh.abs().clamp(0.0, 1.0),
        rpgPotions.indexOf(p) / 5,
        1.0,
        layer.toDouble(),
      ];
      for (var i = 0; i < floats.length; i++) {
        shader.setFloat(i, floats[i]);
      }
      _paint
        ..color = const Color(0xFFFFFFFF)
        ..shader = shader;
      c.drawPath(layer == 0 ? body : lens, _paint);
    }
    _paint
      ..shader = null
      ..color = const Color(0xB4F5F5FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    c.drawPath(rim, _paint);
    _paint.style = PaintingStyle.fill;
    if (!calm)
      for (var i = 0; i <= 6; i++) {
        final rise =
            (time * (16 + i * 2) + i * 37) % math.max(40, b.empty * 768 - base);
        final bx =
            320 + math.sin(i * 9.3) * span * .27 + math.sin(time * 2.6 + i) * 5;
        _paint
          ..color = const Color(0x5FFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        c.drawCircle(Offset(bx, b.empty * 768 - rise), 2.0 + i % 3, _paint);
        _paint.style = PaintingStyle.fill;
      }
    final mask = resources.images['potions/${p.kind}-mask.png']!;
    _paint
      ..shader = null
      ..color = const Color(0xFFFFFFFF)
      ..blendMode = BlendMode.dstIn;
    c.drawImageRect(
      mask,
      rpgRect(0, 0, 640, 768),
      rpgRect(0, 0, 640, 768),
      _paint,
    );
    _paint.blendMode = BlendMode.srcOver;
    c.restore();
    final floats = [
      0.0,
      0.0,
      640.0,
      768.0,
      320.0,
      base,
      slosh * .08,
      span,
      b.top * 768,
    ];
    for (var i = 0; i < floats.length; i++) {
      shaders.glass.setFloat(i, floats[i]);
    }
    _paint
      ..shader = shaders.glass
      ..color = const Color(0xFFFFFFFF);
    c.drawRect(rpgRect(0, 0, 640, 768), _paint);
    _paint.shader = null;
    art(c, 'potions/${p.kind}-glass.png', rpgRect(0, 0, 640, 768));
    c.restore();
  }

  void draw(Canvas c, RpgEngine e) {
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
        e.artTime(t),
        slosh: e.wobble,
        aura: .9,
        calm: e.reduced,
      );
    }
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
    bowl(c, l, false);
    iconButton(c, 8, l.top - 6, '\ue04c');
    iconButton(c, l.w - 52, l.top - 6, '\ue465');
    glow(c, l.w / 2, l.top + 16, 100, const Color(0xFF5CB8FF), .09);
    art(c, 'icons3d/bolt.png', rpgRect(l.w / 2 - 70, l.top + 1, 30, 30));
    text(c, 'Level:', l.w / 2 - 7, l.top + 16, size: 18, bold: true);
    text(
      c,
      '4',
      l.w / 2 + 36,
      l.top + 16,
      size: 18,
      color: const Color(0xFF2EA8FF),
      bold: true,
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
      text(
        c,
        rpgChoices[e.choice].stats[i],
        x + 34 + (chipW - 42) / 2,
        l.top + 138,
        size: 13,
        bold: true,
      );
    }
    panel(c, l.chapterCard);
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
    text(c, 'CHAPTER 3', l.w / 2, l.chapterCard.top + 15, size: 13, bold: true);
    const quote = [
      '“The magical seal hums beneath',
      'your hand. It could be broken —',
      'but at a cost.”',
    ];
    for (var i = 0; i < quote.length; i++) {
      text(
        c,
        quote[i],
        l.w / 2,
        l.chapterCard.top + 88 + i * 22,
        size: 16,
        color: const Color(0xFFE3EEF6),
      );
    }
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
    fill(c, selected, _azure, 12, const Color(0x669EDCFF));
    if (!e.reduced)
      burst(
        c,
        l.choice(e.choice).right - 30,
        l.choice(e.choice).center.dy,
        t - e.choiceAt - .2,
        const Color(0xFF8FD8FF),
        .24,
      );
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
    if (equipped != null && !(e.modal && e.flight == equipped))
      potion(
        c,
        rpgPotions[equipped],
        l.slotBottle,
        e.artTime(t),
        slosh: e.wobble,
        aura: .45,
        calm: e.reduced,
      );
    if (!e.reduced)
      burst(
        c,
        l.slot(1).center.dx,
        l.slot(1).center.dy,
        t - e.arrivalAt,
        const Color(0xFF8FD8FF),
        .42,
      );
    tabs(c, e);
  }

  void tabs(Canvas c, RpgEngine e) {
    final l = e.layout, y = l.h - l.bottom - 42, column = (l.w - 16) / 5;
    final cx = 8 + column * (e.tab + .5), edge = e.tab == 0 || e.tab == 4;
    panel(
      c,
      rpgRect(0, y, l.w, l.bottom + 42),
      tabWidth: edge ? 1 : 92,
      tab: edge ? .1 : 15,
      radius: 26,
    );
    fill(c, rpgRect(cx - 35, y + (edge ? 18 : 3), 70, edge ? 48 : 63), [
      const Color(0xFF1E4A6C),
      const Color(0xFF12324B),
      const Color(0x000B1E2E),
    ], 18);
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
    bowl(c, l, true);
    glow(c, l.w / 2, l.top + 25, 100, const Color(0xFF6CC4FF), .09);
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
      if (!(e.modal && e.flight == i))
        potion(
          c,
          p,
          rpgBottleRect(r.left, r.top, r.width, r.height - 44),
          e.artTime(t),
          slosh: e.wobble * (i.isEven ? 1 : -1),
          aura: .85,
          calm: e.reduced,
        );
      text(
        c,
        p.name,
        r.center.dx - 12,
        r.bottom - 40,
        size: p.name.length > 15 ? 12 : 13,
        bold: true,
      );
      text(
        c,
        'x ${p.qty}',
        r.right - 18,
        r.bottom - 40,
        size: 13,
        color: _gold,
        bold: true,
      );
      text(c, p.effect, r.center.dx, r.bottom - 22, size: 10, color: _muted);
      if (e.equipped == i) {
        fill(c, rpgRect(r.right - 30, r.top + 8, 22, 22), _azure, 11);
        glyph(c, '\ue070', r.right - 19, r.top + 19, 13);
      }
    }
  }

  void modal(Canvas c, RpgEngine e) {
    final l = e.layout, t = e.now, amount = e.modalOpacity(e.now);
    _paint
      ..shader = null
      ..color = const Color(0xFF020A12).withValues(alpha: .38 * amount);
    c.drawRect(rpgRect(0, 0, l.w, l.h), _paint);
    _group(c, rpgRect(0, 0, l.w, l.h), amount, () {
      final s = .94 + .06 * amount;
      c.save();
      c.translate(l.w / 2, l.h / 2);
      c.scale(s);
      c.translate(-l.w / 2, -l.h / 2 + (1 - amount) * 36);
      glow(c, l.w / 2, l.modalTop + 4, 170, rpgPotions[e.index].tint, .18);
      if (!e.reduced && e.pending == e.index)
        burst(
          c,
          l.modalBottle.center.dx,
          l.modalBottle.top + l.modalBottle.height * .55,
          t - e.sloshAt,
          rpgPotions[e.index].tint,
          .55,
        );
      panel(
        c,
        l.modalPanel,
        tabWidth: e.reduced
            ? 140
            : 36 + 104 * smoothstep((t - e.openAt - .22) / .3),
        tab: 28,
        radius: 24,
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
          final well = rpgRect(r.left + 6, r.top + 6, r.width - 12, 156);
          fill(c, well, [const Color(0xFF0A1724), const Color(0xFF0C1D2C)], 13);
          if (!(e.flight == i && (e.closing || t - e.openAt < .76))) {
            c.save();
            c.clipRRect(
              RRect.fromRectAndRadius(well, const Radius.circular(13)),
            );
            potion(
              c,
              p,
              rpgBottleRect(
                r.left - signed.clamp(-1.4, 1.4) * 18,
                r.top + 84 - 187 * .56,
                r.width,
                187,
              ),
              e.artTime(t),
              slosh: e.wobble,
              aura: i == e.index ? 1 : .5,
              calm: e.reduced,
            );
            c.restore();
          }
          text(c, p.name, r.center.dx, r.top + 181, size: 15, bold: true);
          final sentences = p.desc.split('\n');
          for (var j = 0; j < sentences.length; j++) {
            final sentence = sentences[j];
            if (sentence.length > 36) {
              final split = sentence.lastIndexOf(' ');
              text(
                c,
                sentence.substring(0, split),
                r.center.dx,
                r.top + 203,
                size: 10.5,
                color: _muted,
              );
              text(
                c,
                sentence.substring(split + 1),
                r.center.dx,
                r.top + 217,
                size: 10.5,
                color: _muted,
              );
            } else {
              text(
                c,
                sentence,
                r.center.dx,
                r.top + 203 + j * 14,
                size: 11,
                color: _muted,
              );
            }
          }
          final stats = [
            ('orb-attack', 'Attack', p.attack),
            ('orb-defense', 'Defense', p.defense),
            ('orb-magic', 'Magic', p.magic),
          ];
          for (var k = 0; k < 3; k++) {
            final v = stats[k], x = r.center.dx - 58, y = r.top + 243 + k * 27;
            art(c, 'icons3d/${v.$1}.png', rpgRect(x, y, 22, 22));
            text(c, v.$2, x + 28, y + 11, size: 13, align: TextAlign.left);
            text(
              c,
              '+ ${v.$3}',
              x + 102,
              y + 11,
              size: 13,
              color: _gold,
              bold: true,
            );
          }
          button(
            c,
            rpgRect(r.left + 12, r.bottom - 52, r.width - 24, 40),
            e.pending == i ? '×  UnEquip Item' : '✓  Equip Item',
            tone: e.pending == i ? 'ember' : 'azure',
            size: 14,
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
