import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = TextEffectKeysMotion;

/// Geist, bundled with the block (`assets/Geist-<Face>.ttf`).
String geistFamily(String face) => 'TextEffectKeysGeist$face';

TextStyle geist(double size, Color color, [String face = 'Regular']) =>
    typeStyle(size, color, family: geistFamily(face));

/// A line of Geist with each glyph's pen position and advance (CoreText's run in Swift).
class TekRun {
  TekRun(this.text, this.face, this.size) {
    final painter = textPainter(
      text,
      geist(size, const Color(0xFFFFFFFF), face),
    );
    width = painter.width;
    for (var i = 0; i < text.length; i++) {
      xs.add(painter.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx);
    }
    for (var i = 0; i < xs.length; i++) {
      ws.add((i + 1 < xs.length ? xs[i + 1] : width) - xs[i]);
    }
  }

  final String text, face;
  final double size;
  late final double width;
  final xs = <double>[], ws = <double>[];
}

class _Cell {
  _Cell(this.rect, this.ax, this.ay, this.k);
  final Rect rect;

  /// The glyph's origin (pen, baseline) inside [rect], atlas pixels.
  final double ax, ay;

  /// Atlas pixels per point.
  final double k;
}

const tekLabels = [
  'Big',
  'Small',
  'Shake',
  'Nod',
  'Explode',
  'Ripple',
  'Bloom',
  'Jitter',
];

/// Every moving glyph (the hero word in two faces, the key labels) baked white into one atlas, drawn
/// with `drawRawAtlas` tinted by colour (Swift fills each glyph's outline path).
class TekGlyphs {
  TekGlyphs() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    var x = 0.0, y = 0.0, rowH = 0.0;
    void bake(String face, double size, double k, Iterable<String> chars) {
      for (final ch in chars) {
        final key = '$face/$size/$ch';
        if (_cells.containsKey(key)) continue;
        final p = TextPainter(
          text: TextSpan(
            text: ch,
            style: geist(size * k, const Color(0xFFFFFFFF), face),
          ),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final pad = (size * k * .3).ceilToDouble();
        final w = (p.width + 2 * pad).ceilToDouble(),
            h = (p.height + 2 * pad).ceilToDouble();
        if (x + w > 2048) {
          x = 0;
          y += rowH;
          rowH = 0;
        }
        p.paint(canvas, Offset(x + pad, y + pad));
        _cells[key] = _Cell(
          Rect.fromLTWH(x, y, w, h),
          pad,
          pad + p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
          k,
        );
        p.dispose();
        x += w;
        rowH = math.max(rowH, h);
      }
    }

    bake('Regular', 15, 12, 'Whaaaaat'.split(''));
    bake('Medium', 15, 12, 'Whaaaaat'.split(''));
    bake('Medium', 17, 6, tekLabels.join().split(''));
    image = recorder.endRecording().toImageSync(2048, (y + rowH).ceil());
  }

  final _cells = <String, _Cell>{};
  late final ui.Image image;
  final _rst = Float32List(4 * 32), _rects = Float32List(4 * 32);
  final _colors = Int32List(32);
  int _n = 0;
  final _paint = Paint()..filterQuality = FilterQuality.medium;
  final _filters = <int, ui.ImageFilter>{};

  void dispose() => image.dispose();

  /// Queues glyph [ch] whose origin lands at local (x, y) + s·R(rot)·(pen, baseline) (the Swift
  /// `glyph` transform with ys = 1).
  void add(
    String face,
    double size,
    String ch,
    double x,
    double y,
    double rotDeg,
    double s,
    double pen,
    double baseline,
    int argb,
  ) {
    final cell = _cells['$face/$size/$ch'];
    if (cell == null || _n == 32) return;
    final a = rotDeg * math.pi / 180, c = math.cos(a), sn = math.sin(a);
    final px = x + s * (c * pen - sn * baseline),
        py = y + s * (sn * pen + c * baseline);
    final q = s / cell.k, scos = q * c, ssin = q * sn;
    final o = _n * 4;
    _rst[o] = scos;
    _rst[o + 1] = ssin;
    _rst[o + 2] = px - (scos * cell.ax - ssin * cell.ay);
    _rst[o + 3] = py - (ssin * cell.ax + scos * cell.ay);
    _rects[o] = cell.rect.left;
    _rects[o + 1] = cell.rect.top;
    _rects[o + 2] = cell.rect.right;
    _rects[o + 3] = cell.rect.bottom;
    _colors[_n] = argb;
    _n++;
  }

  /// Draws the queued glyphs, grown by [weight] points (Swift strokes the outline) and out of focus by
  /// [blur], composited with [blend].
  void flush(
    Canvas canvas, {
    double weight = 0,
    double blur = 0,
    BlendMode blend = BlendMode.srcOver,
  }) {
    if (_n == 0) return;
    _paint
      ..blendMode = blend
      ..imageFilter = _filter(weight, blur);
    canvas.drawRawAtlas(
      image,
      Float32List.sublistView(_rst, 0, _n * 4),
      Float32List.sublistView(_rects, 0, _n * 4),
      Int32List.sublistView(_colors, 0, _n),
      BlendMode.modulate,
      null,
      _paint,
    );
    _n = 0;
  }

  ui.ImageFilter? _filter(double weight, double blur) {
    final w = weight > .05 ? (weight * 10).round() : 0,
        b = blur > .3 ? (blur * 10).round() : 0;
    if (w == 0 && b == 0) return null;
    return _filters[w * 1000 + b] ??= () {
      final dilate = w == 0
          ? null
          : ui.ImageFilter.dilate(radiusX: w / 20, radiusY: w / 20);
      final soften = b == 0
          ? null
          : ui.ImageFilter.blur(
              sigmaX: b / 10,
              sigmaY: b / 10,
              tileMode: TileMode.decal,
            );
      if (dilate != null && soften != null)
        return ui.ImageFilter.compose(outer: soften, inner: dilate);
      return dilate ?? soften!;
    }();
  }
}

int tekArgb(int hex, [double alpha = 1]) =>
    (hex & 0xFFFFFF) | ((alpha.clamp(0.0, 1.0) * 255).round() << 24);

int tekMix(int a, int b, double k) {
  int ch(int s) => _M
      .mix((a >> s & 255).toDouble(), (b >> s & 255).toDouble(), k)
      .round()
      .clamp(0, 255);
  return 0xFF000000 | ch(16) << 16 | ch(8) << 8 | ch(0);
}

Color _c(int hex, [double a = 1]) => Color(tekArgb(hex, a));

/// The static and per-frame drawing of `TextEffectKeysArtwork.draw`, in the 402-wide design space.
class TekArtwork {
  TekArtwork() : glyphs = TekGlyphs();

  final TekGlyphs glyphs;
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _blurred = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  final _runs = <String, TekRun>{};

  TekRun run(String value, [String face = 'Regular', double size = 15]) =>
      _runs['$value/$face/$size'] ??= TekRun(value, face, size);

  void dispose() => glyphs.dispose();

  TekGeo geo() {
    final a = run('Whaaaaat'), b = run('Whaaaaat', 'Medium');
    final r0 = run('guess who got us front row'),
        r1 = run('FRONT. ROW.'),
        old = run('no way', 'Medium');
    final g = _M.makeGeo(
      Values(List.of(a.ws)),
      Values(List.of(b.ws)),
      Values([10.65, 10.65, 8.16, 8.16, 8.16, 8.16, 8.16, 9.86]),
      Values([
        Values([16.0, 16 + r0.width + 24, 300.0]),
        Values([16.0, 16 + r1.width + 24, 340.0]),
        Values([384 - old.width - 22, 384.0, 443.0]),
      ]),
    );
    g.fieldX = Values([
      for (var i = 0; i < a.xs.length; i++) 69 + a.xs[i] + a.ws[i] / 2,
    ]);
    g.bubbleX = Values([
      for (var i = 0; i < b.xs.length; i++)
        g.bubbleL + 11 + b.xs[i] + b.ws[i] / 2,
    ]);
    return g;
  }

  void _text(
    Canvas c,
    String value,
    String face,
    double size,
    double x,
    double baseline,
    Color tint,
  ) {
    paintBaseline(c, textPainter(value, geist(size, tint, face)), x, baseline);
  }

  static RRect _rect(double x, double y, double w, double h, double r) =>
      RRect.fromLTRBR(
        x,
        y,
        x + w,
        y + h,
        Radius.circular(math.max(0, math.min(r, math.min(w, h) / 2))),
      );

  static Path _bubble(
    double x,
    double y,
    double w,
    double h,
    bool left, [
    double tail = 5,
  ]) {
    final r = math.max(0.0, math.min(16.0, math.min(w, h) / 2)),
        t = tail.clamp(0.0, r);
    final br = left ? r : t, bl = left ? t : r;
    return Path()
      ..moveTo(x + r, y)
      ..lineTo(x + w - r, y)
      ..quadraticBezierTo(x + w, y, x + w, y + r)
      ..lineTo(x + w, y + h - br)
      ..quadraticBezierTo(x + w, y + h, x + w - br, y + h)
      ..lineTo(x + bl, y + h)
      ..quadraticBezierTo(x, y + h, x, y + h - bl)
      ..lineTo(x, y + r)
      ..quadraticBezierTo(x, y, x + r, y)
      ..close();
  }

  void draw(
    Canvas c,
    TekFrame f,
    TekGeo g, {
    required double oy,
    required double navY,
    required double conversation,
    required double height,
  }) {
    c.drawRect(Rect.fromLTWH(0, 0, 402, height), _fill..color = _c(0x0F0D0B));
    final back = Path()
      ..moveTo(22.8, navY + 9.2)
      ..lineTo(16, navY + 16)
      ..lineTo(22.8, navY + 22.8);
    c.drawPath(
      back,
      _stroke
        ..color = _c(0xF4F1EA)
        ..strokeWidth = 2,
    );
    c.drawCircle(Offset(201, navY + 16), 16, _fill..color = _c(0x2B2723));
    final mono = run('O', 'Medium', 18);
    _text(
      c,
      'O',
      'Medium',
      18,
      201 - mono.width / 2,
      navY + 23.5,
      _c(0xF4F1EA),
    );
    final name = run('Odile', 'SemiBold', 13);
    _text(
      c,
      'Odile',
      'SemiBold',
      13,
      201 - name.width / 2,
      navY + 44.615,
      _c(0xF4F1EA),
    );

    c
      ..save()
      ..translate(0, oy);
    _composer(c, f);
    c
      ..save()
      ..translate(0, 505 * (1 - conversation))
      ..scale(1, conversation);
    _thread(c, f, g);
    c.restore();
    c.drawRect(
      Rect.fromLTWH(0, 554, 402, height + 874),
      _fill..color = _c(0x1A1714),
    );
    c.drawRect(
      const Rect.fromLTWH(0, 554, 402, 1),
      _fill..color = const Color(0x0FFFFFFF),
    );
    const faces = ['Bold', 'Italic', 'Regular', 'Regular'];
    const centres = [60.0, 153.0, 248.0, 341.0];
    for (var k = 0; k < 4; k++) {
      final r = run('Aa', faces[k]);
      final x = centres[k] - r.width / 2;
      const base = 584.325;
      _text(c, 'Aa', faces[k], 15, x, base, _c(0xF4F1EA));
      if (k == 2)
        c.drawRect(
          Rect.fromLTWH(x, base + 2.2, r.width, 1.3),
          _fill..color = _c(0xF4F1EA),
        );
      if (k == 3)
        c.drawRect(
          Rect.fromLTWH(x - 1, base - 4.6, r.width + 2, 1.3),
          _fill..color = _c(0xF4F1EA),
        );
    }
    _keys(c, f);

    for (var i = 0; i < f.hero.items.length; i++) {
      final h = f.hero[i];
      final face = h.font > .5 ? 'Medium' : 'Regular';
      final r = run('Whaaaaat', face);
      final hg = g.h[i];
      final y = h.y - hg * h.s / 2;
      final cy = y < 505 ? 505 + (y - 505) * conversation : y;
      final ys = _M.mix(conversation, 1, _M.seg(y, 475, 505));
      final tint = tekMix(tekMix(0xF4F1EA, 0x16190A, h.home), 0xD8F34A, h.lime);
      final speed = math.sqrt(h.vx * h.vx + h.vy * h.vy);
      final sigma =
          math.min(speed * .008, 14) * _M.seg(h.s, 1.5, 3) * h.mb + h.blur;
      final angle = math.atan2(h.vy, h.vx);
      final ch = r.text[i];
      void glyph(double x, double y, int argb) => glyphs.add(
        face,
        15,
        ch,
        x,
        y,
        h.rot,
        h.s,
        -r.ws[i] / 2,
        hg / 2,
        argb,
      );
      final squash = (ys - 1).abs() > 1e-3;
      if (squash) {
        c
          ..save()
          ..translate(0, cy)
          ..scale(1, ys)
          ..translate(0, -cy);
      }
      if (sigma > .6) {
        for (final (s, offset, alpha) in [
          (sigma, -sigma * 1.1, .7),
          (sigma * .22, 0.0, 1.0),
        ]) {
          if (s < .4) {
            glyph(h.x, cy, tint);
            glyphs.flush(c, weight: h.w);
            continue;
          }
          c.saveLayer(null, Paint());
          for (var j = -12; j <= 12; j++) {
            final q = j / 3;
            final d = q * s + offset;
            glyph(
              h.x + math.cos(angle) * d,
              cy + math.sin(angle) * d * (squash ? 1 / ys : 1),
              tekArgb(tint, alpha * math.exp(-.5 * q * q) / _tapTotal),
            );
          }
          glyphs.flush(c, weight: h.w, blend: BlendMode.plus);
          c.restore();
        }
      } else {
        glyph(h.x, cy, tint);
        glyphs.flush(c, weight: h.w);
      }
      if (squash) c.restore();
    }
    c.restore();
  }

  static final double _tapTotal = () {
    var t = 0.0;
    for (var j = -12; j <= 12; j++) {
      t += math.exp(-.5 * (j / 3) * (j / 3));
    }
    return t;
  }();

  void _thread(Canvas c, TekFrame f, TekGeo g) {
    final rise = f.rise * 44;
    final ink = _c(0xF4F1EA), mute = _c(0x7E786F);
    final stamp = run('Today 21:47', 'Medium', 13);
    _text(
      c,
      stamp.text,
      'Medium',
      13,
      201 - stamp.width / 2,
      424 - rise + 4.615,
      mute,
    );
    const lines = ['guess who got us front row', 'FRONT. ROW.'];
    for (var j = 0; j < 2; j++) {
      final r = run(lines[j]);
      final y = const [300.0, 340.0][j] - rise + f.dips[j];
      c.drawPath(
        _bubble(16, y, r.width + 24, 32, true),
        _fill..color = _c(0x1E1B18),
      );
      _text(c, lines[j], 'Regular', 15, 28, y + 21.325, ink);
    }
    final old = run('no way', 'Medium');
    final w = old.width + 22, y = 443 - rise + f.dips[2];
    c.drawPath(_bubble(384 - w, y, w, 32, false), _fill..color = _c(0xD8F34A));
    _text(c, 'no way', 'Medium', 15, 395 - w, y + 21.325, _c(0x16190A));
    final seen = run('Seen', 'SemiBold', 13);
    _text(c, 'Seen', 'SemiBold', 13, 384 - seen.width, 491.615, mute);
    if (f.body > .002) {
      final k = f.body;
      final cx = _M.mix(366.5, g.bubbleL + g.bubbleW / 2, k),
          cy = _M.mix(522.5, 459, k);
      final bw = _M.mix(25, g.bubbleW, k) * (1 + f.squash) * (1 + f.blip);
      final bh = _M.mix(25, 32, k) * (1 - f.squash) * (1 + f.blip);
      final full = _M.seg(f.shell, .4, 1);
      c.drawPath(
        _bubble(
          cx - bw / 2,
          cy - bh / 2,
          bw,
          bh,
          false,
          _M.mix(12.5, 5, _M.seg(k, 0, 1)),
        ),
        _fill..color = _c(0xD8F34A, _M.mix(.1, 1, full)),
      );
      if (full < .99) {
        c.drawPath(
          _bubble(
            cx - bw / 2 + .75,
            cy - bh / 2 + .75,
            bw - 1.5,
            bh - 1.5,
            false,
          ),
          _stroke
            ..color = _c(0xD8F34A, .9 * (1 - full))
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  void _composer(Canvas c, TekFrame f) {
    c.drawCircle(const Offset(28.5, 521.5), 15.5, _fill..color = _c(0x1E1B18));
    final plus = Path()
      ..moveTo(28.5, 515)
      ..lineTo(28.5, 528)
      ..moveTo(22, 521.5)
      ..lineTo(35, 521.5);
    c.drawPath(
      plus,
      _stroke
        ..color = _c(0x8C857B)
        ..strokeWidth = 1.5,
    );
    c.drawRRect(_rect(56, 505, 328, 34, 17), _fill..color = _c(0x0F0D0B));
    c.drawRRect(
      _rect(56.5, 505.5, 327, 33, 17),
      _stroke
        ..color = _c(0x2B2723)
        ..strokeWidth = 1,
    );
    final word = run('Whaaaaat'), p = run('Message');
    if (f.select > .01) {
      c
        ..save()
        ..clipRect(Rect.fromLTWH(67, 0, (word.width + 4) * f.select, 2000));
      c.drawRRect(
        _rect(67, _M.FIELD_BASE - 13.5, word.width + 4, 17.5, 3),
        _fill..color = _c(0xD8F34A, .22),
      );
      c.restore();
    }
    if (f.placeholder > .01) {
      c
        ..save()
        ..clipRect(Rect.fromLTWH(67, 0, (p.width + 4) * f.placeholder, 2000));
      _text(c, 'Message', 'Regular', 15, 69, _M.FIELD_BASE, _c(0x7E786F));
      c.restore();
    }
    c
      ..save()
      ..translate(366.5, 522.5)
      ..scale(f.sendS, f.sendS);
    c.drawCircle(Offset.zero, 12.5, _fill..color = _c(0xD8F34A));
    final arrow = Path()
      ..moveTo(0, 6 + f.arrowY)
      ..lineTo(0, -5.5 + f.arrowY)
      ..moveTo(-4.6, -.9 + f.arrowY)
      ..lineTo(0, -5.5 + f.arrowY)
      ..lineTo(4.6, -.9 + f.arrowY);
    c.drawPath(
      arrow,
      _stroke
        ..color = _c(0x16190A)
        ..strokeWidth = 2,
    );
    c.restore();
  }

  void _keys(Canvas c, TekFrame f) {
    for (var k = 0; k < 8; k++) {
      final x = const [15.0, 206.0][k % 2],
          base = const [606.0, 665.0, 724.0, 783.0][k ~/ 2];
      final d = math.min(f.depth[k], 1.2), y = base + 4 * d;
      if (d > .01)
        c.drawRRect(
          _rect(x - 2, y - 1, 185, 49, 16),
          _blurred..color = _c(0xD8F34A, .6 * math.min(d, 1)),
        );
      c.drawRRect(
        _rect(x, base + 4, 181, 47, 14),
        _blurred..color = const Color(0x1A000000),
      );
      c.drawRRect(_rect(x, base + 4, 181, 43, 14), _fill..color = _c(0x14110F));
      final face = _rect(x, y, 181, 43, 14);
      c.drawRRect(
        face,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, y), Offset(0, y + 43), [
            Color(tekMix(0x34302B, 0x2A2622, .45 * d)),
            _c(0x2A2622),
          ]),
      );
      c
        ..save()
        ..clipRRect(face);
      c.drawRRect(
        face,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..shader = ui.Gradient.linear(Offset(0, y), Offset(0, y + 5), [
            Color.fromRGBO(255, 255, 255, .14 - .1 * math.min(d, 1)),
            const Color(0x00FFFFFF),
          ]),
      );
      c.drawRRect(
        face,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..shader = ui.Gradient.linear(Offset(0, y + 39), Offset(0, y + 43), [
            const Color(0x00000000),
            const Color.fromRGBO(0, 0, 0, .35),
          ]),
      );
      c.restore();
      _label(c, f, k, x + 90.5, y + 21.5);
    }
  }

  static const _poses = [
    [.5, .4],
    [.57, .57],
    [0.0, 0.0],
    [0.0, 0.0],
    [.215, 1.0],
    [.27, 1.0],
    [0.0, 0.0],
    [0.0, 0.0],
  ];

  void _label(Canvas c, TekFrame f, int k, double cx, double cy) {
    final r = run(tekLabels[k], 'Medium', 17);
    final n = r.text.length;
    const ch = 17 * .71;
    final still = f.still == 1;
    final p = still ? _poses[k][0] : f.keyP;
    final amp = still ? _poses[k][1] : f.amp * (1 - f.active[k]);
    final tint = tekMix(0xF4F1EA, 0xD8F34A, f.active[k]);
    for (var i = 0; i < n; i++) {
      final a = _M.effectPose(
        k.toDouble(),
        p,
        i.toDouble(),
        n.toDouble(),
        17 / 15,
        false,
      );
      var dx = a.dx * amp,
          dy = a.dy * amp,
          rot = a.rot * amp,
          sc = a.sc * amp,
          w = a.w * amp;
      var blur = still ? 0.0 : a.blur * amp;
      var alpha = k == 4 && !still
          ? _M.mix(1, _M.explodeAlpha(p), 1 - f.active[k])
          : 1.0;
      if (!still && f.kick[k] >= 0 && f.kick[k] < 1) {
        final pp = .05 + .9 * f.kick[k];
        final b = _M.effectPose(
          k.toDouble(),
          pp,
          i.toDouble(),
          n.toDouble(),
          17 / 15,
          false,
        );
        dx += b.dx;
        dy += b.dy;
        rot += b.rot;
        sc += b.sc;
        w += b.w;
        blur = math.max(blur, b.blur);
        if (k == 4) alpha = math.min(alpha, _M.explodeAlpha(pp));
      }
      if (alpha < .01) continue;
      final gx = cx - r.width / 2 + r.xs[i] + r.ws[i] / 2;
      final px = cx + (gx - cx) * (1 + sc) + dx;
      glyphs.add(
        'Medium',
        17,
        r.text[i],
        px,
        cy + dy,
        rot,
        1 + sc,
        -r.ws[i] / 2,
        ch / 2,
        tekArgb(tint, alpha),
      );
      glyphs.flush(c, weight: w, blur: blur);
    }
  }
}
