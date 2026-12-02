import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'driver.dart';
import 'motion.dart';

const _dir = 'lib/blocks/details/perfume_ink_bloom';
const _regular = 'PerfumeInkBloomNunitoRegular';
const _semi = 'PerfumeInkBloomNunitoSemiBold';
const _bold = 'PerfumeInkBloomNunitoBold';
const _drops = 6144;

/// The bottle shader, the note points the mist condenses onto and the droplet sprites, loaded once.
abstract final class PerfumeInkBloomResources {
  static ui.FragmentProgram? program;
  static Float32List? notes;
  static ui.Image? sprites;
  static Future<void>? _loading;
  static bool get ready => program != null && notes != null && sprites != null;

  /// Five hashes per droplet (Metal's `perfumeInkBloomHash1(i + 1...5)`).
  static final Float32List hashes = () {
    final h = Float32List(_drops * 5);
    for (var i = 0; i < _drops; i++) {
      for (var j = 0; j < 5; j++) {
        final v = math.sin((i + j + 1) * 91.3458) * 47453.5453;
        h[i * 5 + j] = v - v.floorToDouble();
      }
    }
    return h;
  }();

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      '$_dir/perfume_ink_bloom.frag',
    );
    final data = await rootBundle.load('$_dir/assets/note-points.bin');
    notes = Float32List.fromList(
      data.buffer.asFloat32List(data.offsetInBytes, _drops * 2),
    );
    sprites = _bakeSprites();
  }

  /// Two 64 px cells: Metal's soft droplet and its crisp one, white, radius 1.4 units = 32 px.
  static ui.Image _bakeSprites() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    for (var cell = 0; cell < 2; cell++) {
      final colors = <Color>[], stops = <double>[];
      for (var i = 0; i <= 32; i++) {
        final r = i * 1.4 / 32;
        final k = cell == 0
            ? math.exp(-r * r * 2.2) * (1 - _smooth(.9, 1.4, r))
            : 1 - _smooth(.7, 1.15, r);
        colors.add(Color.fromRGBO(255, 255, 255, k.clamp(0.0, 1.0)));
        stops.add(i / 32);
      }
      final centre = Offset(32.0 + 64 * cell, 32);
      c.drawRect(
        Rect.fromLTWH(64.0 * cell, 0, 64, 64),
        Paint()..shader = ui.Gradient.radial(centre, 32, colors, stops),
      );
    }
    return recorder.endRecording().toImageSync(128, 64);
  }

  static double _smooth(double a, double b, double v) {
    final x = ((v - a) / (b - a)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }
}

/// Draws the screen: white page, the ray-traced bottle, the mist, then the page's type and buttons.
class PerfumeInkBloomArt {
  ui.FragmentShader? _shader;
  ui.Picture? _page;
  PerfumeInkBloomLayout? _pageLayout;
  final _goals = Float32List(_drops * 2);
  final _xforms = Float32List(_drops * 2 * 4);
  final _rects = Float32List(_drops * 2 * 4);
  final _colors = Int32List(_drops * 2);
  final _paint = Paint()..isAntiAlias = true;
  final _atlasPaint = Paint()..filterQuality = FilterQuality.low;

  void drop() {
    _page?.dispose();
    _page = null;
    _pageLayout = null;
  }

  void dispose() {
    drop();
    _shader?.dispose();
    _shader = null;
  }

  void paint(
    Canvas c,
    PerfumeInkBloomLayout l,
    PerfumeInkBloomFrame s,
    PerfumeInkBloomDriver? clock,
  ) {
    c.drawRect(
      Rect.fromLTWH(0, 0, l.w, l.h),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    if (!PerfumeInkBloomResources.ready) return;
    _prepare(l);
    _bottle(c, l, s);
    _mist(c, l, s);
    c.drawPicture(_page!);
    _controls(c, l, clock);
    _finger(c, l, s, clock);
  }

  void _prepare(PerfumeInkBloomLayout l) {
    if (_pageLayout != null && _pageLayout!.same(l) && _page != null) return;
    _page?.dispose();
    _pageLayout = l;
    final notes = PerfumeInkBloomResources.notes!;
    for (var i = 0; i < _drops; i++) {
      final x = notes[i * 2], y = notes[i * 2 + 1];
      final row = ((y - 322) / 33 + .5).floorToDouble();
      _goals[i * 2] = x * l.sx;
      _goals[i * 2 + 1] = l.y(322) + row * 33 + (y - 322 - row * 33) * l.sx;
    }
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    _text(
      c,
      PerfumeInkBloomMotion.name,
      32 * l.sx,
      l.y(476) - 21,
      30,
      _semi,
      0x0B0B0F,
    );
    _text(
      c,
      'Eau de Parfum',
      32 * l.sx,
      l.y(513) - 14,
      19.5,
      _regular,
      0x0B0B0F,
    );
    _text(c, 'Reviews', 32 * l.sx, l.y(568) - 12, 16, _semi, 0x4B4B55);
    _text(c, 'Price', 288 * l.sx, l.y(567) - 12, 16, _semi, 0x4B4B55);
    _text(c, r'$148', 288 * l.sx, l.y(603) - 15, 22, _bold, 0x0B0B0F);
    _text(
      c,
      PerfumeInkBloomMotion.body,
      32 * l.sx,
      l.y(657) - 12.75 - 1 / 3,
      13.2,
      _regular,
      0x8C8C96,
      width: 312 * l.sx,
      line: 25.5,
    );
    const star = [
      12.0,
      1.8,
      15.1,
      8.3,
      22.2,
      9.2,
      17.0,
      14.1,
      18.3,
      21.2,
      12.0,
      17.8,
      5.7,
      21.2,
      7.0,
      14.1,
      1.8,
      9.2,
      8.9,
      8.3,
    ];
    for (var i = 0; i < 5; i++) {
      final p = Path();
      for (var j = 0; j < 10; j++) {
        final x = 32 * l.sx + i * 28 + star[j * 2] * 21 / 24;
        final y = l.y(603) - 10.5 + star[j * 2 + 1] * 21 / 24;
        j == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      p.close();
      c.drawPath(p, Paint()..color = rgb(i < 4 ? 0xFF9C1A : 0xE6E6EC));
    }
    _page = recorder.endRecording();
  }

  void _text(
    Canvas c,
    String text,
    double x,
    double top,
    double size,
    String family,
    int color, {
    double? width,
    double? line,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          fontSize: size,
          color: rgb(color),
          height: line == null ? null : line / size,
          leadingDistribution: line == null
              ? null
              : TextLeadingDistribution.even,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout(maxWidth: width ?? 10000);
    painter.paint(c, Offset(x, top));
    painter.dispose();
  }

  void _bottle(Canvas c, PerfumeInkBloomLayout l, PerfumeInkBloomFrame s) {
    final shader = _shader ??= PerfumeInkBloomResources.program!
        .fragmentShader();
    shader
      ..setFloat(0, l.cx)
      ..setFloat(1, l.cy)
      ..setFloat(2, l.sx)
      ..setFloat(3, s.tilt)
      ..setFloat(4, s.slosh)
      ..setFloat(5, s.press)
      ..setFloat(6, .375)
      ..setFloat(7, 0);
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = shader;
    c.drawRect(
      Rect.fromLTWH(0, 0, l.w, math.min(l.h, l.cy + 160 * l.sx)),
      _paint,
    );
    _paint.shader = null;
  }

  /// Metal's mist kernel, one droplet per note point: a cone out of the nozzle slowed by the air, a slow
  /// swirl, then drawn onto the notes and lifted away. Soft and crisp sprites, both tinted per droplet.
  void _mist(Canvas c, PerfumeInkBloomLayout l, PerfumeInkBloomFrame s) {
    if (s.age < 0) return;
    final h = PerfumeInkBloomResources.hashes;
    final sc = l.sx;
    final lean = .375 + s.tilt, co = math.cos(lean), si = math.sin(lean);
    final localY = math.cos(.28) * (164 - s.press * 7) - math.sin(.28) * 20;
    final nx = l.cx + (co * 30 + si * localY) * sc;
    final ny = l.cy - (-si * 30 + co * localY) * sc;
    var dx = co * .55 + si * math.cos(.28) * .84;
    var dy = -(-si * .55 + co * math.cos(.28) * .84);
    final len = math.sqrt(dx * dx + dy * dy);
    dx /= len;
    dy /= len;
    var n = 0;
    for (var i = 0; i < _drops; i++) {
      final h1 = h[i * 5],
          h2 = h[i * 5 + 1],
          h3 = h[i * 5 + 2],
          h4 = h[i * 5 + 3],
          h5 = h[i * 5 + 4];
      final tau = s.age - h1 * .42;
      if (tau < 0) continue;
      final a = (h2 - .5) * .7 + (h3 - .5) * .3;
      final ca = math.cos(a), sa = math.sin(a);
      final speed = (130 + 150 * h3) * sc;
      final dist = speed * (1 - math.exp(-2.6 * tau)) / 2.6;
      var x = nx + (ca * dx - sa * dy) * dist;
      var y = ny + (sa * dx + ca * dy) * dist;
      final sw = math.min(tau, 2.0);
      x += math.sin(tau * (1.3 + h4) + h5 * 2 * math.pi) * 16 * sw * sc;
      y +=
          math.cos(tau * (1.1 + h5) + h4 * 2 * math.pi) * 16 * sw * sc -
          10 * tau * sc;
      var r = (1.2 + 3.2 * math.min(tau / 1.2, 1.0) * (.5 + h4)) * sc;
      var alpha = _sm(tau / .05) * (1 - .55 * _sm((tau - .4) / 1.6));
      final cc = _sm((s.condense - h1 * .35) / .65);
      x += (_goals[i * 2] - x) * cc;
      y += (_goals[i * 2 + 1] - y) * cc;
      r += (.95 * sc - r) * cc;
      alpha += (1 - alpha) * cc;
      final e = _sm((s.evaporate - h2 * .4) / .6);
      x +=
          (math.sin(h4 * 2 * math.pi) * 50 * e +
              math.sin(e * 3 + h5 * 2 * math.pi) * 12 * e) *
          sc;
      y += -90 * (.6 + h3) * e * sc;
      r += 1.6 * e * sc;
      alpha *= (1 - e) * (1 - e);
      if (alpha <= .002) continue;
      final tint = cc * (1 - e);
      final cr = .55 + (.11 - .55) * tint,
          cg = .76 + (.39 - .76) * tint,
          cb = .98 + (.95 - .98) * tint;
      final rgbBits =
          (cr * 255).round() << 16 |
          (cg * 255).round() << 8 |
          (cb * 255).round();
      final scale = r * 1.4 / 32;
      for (var cell = 0; cell < 2; cell++) {
        final k = cell == 0 ? .16 * alpha * (1 - tint) : .85 * alpha * tint;
        if (k < .002) continue;
        final o = n * 4;
        _xforms[o] = scale;
        _xforms[o + 1] = 0;
        _xforms[o + 2] = x - scale * 32;
        _xforms[o + 3] = y - scale * 32;
        _rects[o] = 64.0 * cell;
        _rects[o + 1] = 0;
        _rects[o + 2] = 64.0 * cell + 64;
        _rects[o + 3] = 64;
        _colors[n] = (k.clamp(0.0, 1.0) * 255).round() << 24 | rgbBits;
        n++;
      }
    }
    if (n == 0) return;
    c.drawRawAtlas(
      PerfumeInkBloomResources.sprites!,
      Float32List.sublistView(_xforms, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_colors, 0, n),
      BlendMode.modulate,
      null,
      _atlasPaint,
    );
  }

  static double _sm(double v) {
    final x = v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
    return x * x * (3 - 2 * x);
  }

  void _control(
    Canvas c,
    PerfumeInkBloomDriver? clock,
    int id,
    Rect box,
    void Function() draw,
  ) {
    final p = clock?.controlPress(id) ?? 0;
    if (p <= 0) return draw();
    if (clock!.reduced) {
      paintGroup(c, box.inflate(4), 1 - .28 * p, draw);
    } else {
      paintAbout(c, box.center, draw, scale: 1 - (id == 3 ? .03 : .04) * p);
    }
  }

  static final _back = Path()
    ..moveTo(9, 2)
    ..lineTo(2, 9)
    ..lineTo(9, 16)
    ..moveTo(2.6, 9)
    ..lineTo(20.5, 9);
  static final _bag = Path()
    ..moveTo(3.5, 7.5)
    ..lineTo(16.5, 7.5)
    ..lineTo(16.5, 21)
    ..lineTo(3.5, 21)
    ..close()
    ..moveTo(6.8, 7.5)
    ..lineTo(6.8, 5.6)
    ..arcTo(
      Rect.fromCircle(center: const Offset(10, 5.6), radius: 3.2),
      math.pi,
      math.pi,
      false,
    )
    ..lineTo(13.2, 7.5);
  static final Path _heart = () {
    final p = Path()
      ..moveTo(11, 18.2)
      ..cubicTo(4, 13.4, 1.6, 10.2, 1.6, 6.6);
    var start = const Offset(1.6, 6.6);
    for (final end in const [Offset(11, 4.6), Offset(20.4, 6.6)]) {
      final d = (start - end).distance;
      p.arcToPoint(
        end,
        radius: Radius.circular(math.max(4.8, d / 2)),
        clockwise: true,
      );
      start = end;
    }
    p
      ..cubicTo(20.4, 10.2, 18, 13.4, 11, 18.2)
      ..close();
    return p;
  }();

  void _controls(
    Canvas c,
    PerfumeInkBloomLayout l,
    PerfumeInkBloomDriver? clock,
  ) {
    final boxes = l.boxes;
    final ink = rgb(0x0B0B0F);
    _control(c, clock, 0, boxes[0], () {
      c.save();
      c.translate(39 * l.sx - 11, l.y(83) - 9);
      c.drawPath(_back, _stroke(ink, 1.9, StrokeCap.round));
      c.restore();
    });
    _control(c, clock, 1, boxes[1], () {
      c.save();
      c.translate(358 * l.sx - 11, l.y(85) - 12);
      c.drawPath(_bag, _stroke(ink, 1.7, StrokeCap.butt));
      c.drawCircle(const Offset(17, 4.5), 3.6, Paint()..color = rgb(0x0A5CFF));
      c.restore();
    });
    final lilac = rgb(0x8F96BC);
    _control(c, clock, 2, boxes[2], () {
      final box = boxes[2];
      c.drawRRect(
        RRect.fromRectAndRadius(box.deflate(.6), const Radius.circular(19.4)),
        _stroke(lilac, 1.2, StrokeCap.butt),
      );
      c.save();
      c.translate(box.center.dx - 11, box.center.dy - 10);
      c.drawPath(_heart, _stroke(lilac, 1.6, StrokeCap.butt));
      c.restore();
    });
    _control(c, clock, 3, boxes[3], () {
      final box = boxes[3];
      c.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(22)),
        Paint()..color = rgb(0x0A5CFF),
      );
      final label = textPainter(
        'Buy now',
        TextStyle(fontFamily: _semi, fontSize: 19, color: rgb(0xFFFFFF)),
      );
      label.paint(c, box.center - Offset(label.width / 2, label.height / 2));
    });
  }

  Paint _stroke(Color color, double width, StrokeCap cap) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round;

  void _finger(
    Canvas c,
    PerfumeInkBloomLayout l,
    PerfumeInkBloomFrame s,
    PerfumeInkBloomDriver? clock,
  ) {
    if (s.finger <= 0) return;
    final press = clock == null || clock.autoPlaying
        ? s.press
        : clock.frozenFingerPress;
    final x = s.fingerAt == 0 ? l.capX : l.cx + 90 * s.fingerU * l.sx;
    final y = s.fingerAt == 0 ? l.capY + 6 * press : l.cy + 20 * l.sx;
    final r = 22 * (1 - .12 * s.press2);
    c.drawCircle(
      Offset(x, y),
      r,
      Paint()..color = rgb(0x141E3C, .08 * s.finger),
    );
    c.drawCircle(
      Offset(x, y),
      r,
      _stroke(rgb(0x141E3C, .3 * s.finger), 1.5, StrokeCap.butt),
    );
  }
}
