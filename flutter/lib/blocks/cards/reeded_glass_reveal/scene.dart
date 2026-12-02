import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

const _dir = 'lib/blocks/cards/reeded_glass_reveal';

/// The two shaders, the portrait and its two defocused copies (ReededGlassRevealResources):
/// `soft` is the anisotropic 7.8 x 9.6 px blur the flutes read, `haze` the 21 px one the capsule's ends read.
abstract final class RgrResources {
  static ui.FragmentProgram? glass, capsule;
  static ui.Image? sharp, soft, haze;
  static Future<void>? _loading;
  static bool get ready => haze != null;

  static Future<void> load() => ready ? Future.value() : _loading ??= _load();

  static Future<void> _load() async {
    glass = await ui.FragmentProgram.fromAsset('$_dir/reeded_glass.frag');
    capsule = await ui.FragmentProgram.fromAsset('$_dir/reeded_capsule.frag');
    final data = await rootBundle.load('$_dir/assets/rgr-portrait.jpg');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final image = (await codec.getNextFrame()).image;
    final s = await _blurred(image, 2.6 * 3, 3.2 * 3);
    final h = await _blurred(image, 7 * 3, 7 * 3);
    sharp = image;
    soft = s;
    haze = h;
  }

  static Future<ui.Image> _blurred(ui.Image image, double sx, double sy) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(
      image,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: sx,
          sigmaY: sy,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = recorder.endRecording();
    return picture
        .toImage(image.width, image.height)
        .whenComplete(picture.dispose);
  }
}

/// Encoded sRGB -> encoded Display P3, as the shaders take their colours (Resources.toP3).
List<double> _toP3(int hex) {
  double lin(double c) =>
      c <= .04045 ? c / 12.92 : math.pow((c + .055) / 1.055, 2.4).toDouble();
  double enc(double c) =>
      c <= .0031308 ? c * 12.92 : 1.055 * math.pow(c, 1 / 2.4) - .055;
  final r = lin((hex >> 16 & 255) / 255),
      g = lin((hex >> 8 & 255) / 255),
      b = lin((hex & 255) / 255);
  return [
    enc(.8225 * r + .1774 * g),
    enc(.0332 * r + .9669 * g),
    enc(.0171 * r + .0724 * g + .9108 * b),
  ];
}

final _top = _toP3(0x1F1D20), _low = _toP3(0x121013), _end = _toP3(0xACACB4);

/// Fixed glyph advances of Urbanist Light at 1 em (Resources.advances).
const rgrAdvances = <String, double>{
  '0': .593, '1': .245, '2': .5365, '3': .4855, '4': .5355, //
  '5': .547, '6': .535, '7': .53, '8': .5205, '9': .52, '*': .3495, ' ': .24,
};

final List<double> rgrDigitX = () {
  var x = 143.4;
  final out = <double>[];
  for (final group in ['4829', '1730', '2644']) {
    for (final ch in group.split('')) {
      out.add(x);
      x += rgrAdvances[ch]! * 15;
    }
    x += rgrAdvances[' ']! * 15;
  }
  return out;
}();

Path _polyline(List<List<double>> lines) {
  final p = Path();
  for (final l in lines) {
    p.moveTo(l[0], l[1]);
    for (var i = 2; i < l.length; i += 2) {
      p.lineTo(l[i], l[i + 1]);
    }
  }
  return p;
}

/// The invented marks of the block (rgr-marks): swap, plus, Vidly, Loop, Sable and the card network.
abstract final class RgrMarks {
  static final swap = _polyline([
    [1, 4.3, 17, 4.3],
    [1, 4.3, 5.2, .9],
    [17, 7.7, 1, 7.7],
    [17, 7.7, 12.8, 11.1],
  ]);
  static final plus = _polyline([
    [6.15, .7, 6.15, 11.6],
    [.7, 6.15, 11.6, 6.15],
  ]);
  static final vidly = _polyline([
    [8, 5.2, 11.5, 11, 15, 5.2],
  ]);
  static final sable = _polyline([
    [3.9, .6, 1.6, 2.3, 3.4, 2.3, 1.1, 4.4],
  ]);
  static final loop = Path()
    ..moveTo(7, 11)
    ..cubicTo(7, 8.6, 9.4, 8.6, 11, 11)
    ..cubicTo(12.6, 13.4, 15, 13.4, 15, 11)
    ..cubicTo(15, 8.6, 12.6, 8.6, 11, 11)
    ..cubicTo(9.4, 13.4, 7, 13.4, 7, 11)
    ..close();
  static final loopShifted = [
    loop.shift(const Offset(-.7, -.6)),
    loop.shift(const Offset(.7, .6)),
    loop,
  ];
  static final networkA = Path()
    ..moveTo(2.75, 0)
    ..lineTo(5.4, 0)
    ..lineTo(3.6, 5.5)
    ..lineTo(2.75, 5.5)
    ..arcTo(
      Rect.fromCircle(center: const Offset(2.75, 2.75), radius: 2.75),
      math.pi / 2,
      math.pi,
      false,
    )
    ..close();
  static final networkB = Path()
    ..moveTo(5.4, 0)
    ..lineTo(6.25, 0)
    ..arcTo(
      Rect.fromCircle(center: const Offset(6.25, 2.75), radius: 2.75),
      -math.pi / 2,
      math.pi,
      false,
    )
    ..lineTo(3.6, 5.5)
    ..close();

  static final _fill = Paint();
  static final _round = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _plain = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.7;

  /// One platform mark centred on ([cx], [cy]) (Frame.mark).
  static void mark(Canvas c, int index, double cx, double cy) {
    c.save();
    if (index == 0) {
      c.translate(cx - 11.5, cy - 8);
      _fill.color = rgb(0xEE2A2F);
      c.drawRRect(
        RRect.fromLTRBR(0, 0, 23, 16, const Radius.circular(4.5)),
        _fill,
      );
      _round
        ..color = rgb(0xF7F7F9)
        ..strokeWidth = 2.1;
      c.drawPath(vidly, _round);
    } else {
      c.translate(cx - 11, cy - 11);
      _fill.color = rgb(0x0B0B0D);
      c.drawCircle(const Offset(11, 11), 11, _fill);
      const inks = [0x2CF4EF, 0xFE2C55, 0xF7F7F9];
      for (var i = 0; i < 3; i++) {
        _plain.color = rgb(inks[i]);
        c.drawPath(loopShifted[i], _plain);
      }
    }
    c.restore();
  }
}

const rgrLight = 'ReededGlassRevealUrbanistLight';
const rgrRegular = 'ReededGlassRevealUrbanistRegular';

/// Paints the whole screen (ReededGlassRevealFrame): background, the glass pass, the ground and
/// panel, the capsule pass and the account content.
class RgrPainter extends CustomPainter {
  RgrPainter({
    required this.engine,
    required this.layout,
    required this.reduced,
    required this.adaptive,
    required this.fontScale,
    required this.dpr,
    required this.glints,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final RgrEngine engine;
  final RgrLayout layout;
  final bool reduced, adaptive;
  final double fontScale, dpr, glints;

  static ui.FragmentShader? _glass, _capsule;
  static final _u = Float32List(96), _c = Float32List(32);
  static final _fill = Paint();
  static final _shader = Paint();
  static final _shadow = Paint();
  static final _hair = Paint()..style = PaintingStyle.stroke;
  static final _glyph = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _sablePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .75
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout, look = engine.look;
    _fill.color = rgb(0xE5E4EC);
    canvas.drawRect(Offset.zero & size, _fill);
    final ready = RgrResources.ready;
    if (ready) _paintGlass(canvas, look);
    // The ground: the photo falls into near-black under the capsule.
    _fill.shader = ui.Gradient.linear(
      Offset(0, l.groundTop),
      Offset(0, l.groundSolid),
      [rgb(0x0C0C10, 0), rgb(0x0C0C10)],
    );
    canvas.drawRect(Rect.fromLTRB(0, l.groundTop, l.width, l.height), _fill);
    _fill.shader = null;
    final s = l.scale;
    _shadow
      ..color = rgb(0x050407, .45)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 22 * s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(l.capX + 6 * s, l.capY + 10 * s, l.capW - 12 * s, l.capH),
        Radius.circular(28 * s),
      ),
      _shadow,
    );
    _fill.color = rgb(0x161619);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          l.x(16),
          l.y(584.5),
          l.x(370),
          l.height - l.y(584.5) + 60,
        ),
        Radius.circular(l.x(32)),
      ),
      _fill,
    );
    if (ready) _paintCapsule(canvas, look);
    if (!adaptive && engine.contentOpacity > 0) {
      final bounds = Offset.zero & size;
      paintGroup(canvas, bounds, engine.contentOpacity, () {
        canvas.save();
        canvas.translate(0, l.imageTop);
        canvas.scale(s, s);
        _thumb(canvas, look);
        _text(
          canvas,
          'Bank Account',
          17,
          rgrRegular,
          144.5,
          510.8,
          0xF7F7F9,
          fontScale: math.min(fontScale, 1.25),
          tracking: -.17,
        );
        _number(canvas, look);
        _button(canvas, look, false);
        _panel(canvas);
        _button(canvas, look, true);
        canvas.restore();
      });
    }
  }

  void _paintGlass(Canvas canvas, RgrLook look) {
    final l = layout, u = _u;
    var i = 0;
    void put(double v) => u[i++] = v;
    put(0);
    put(l.imageTop);
    put(l.width);
    put(l.imageHeight);
    for (var k = 0; k < 23; k++) {
      put(l.edges[k]);
    }
    for (var k = 0; k < 22; k++) {
      put(RgrLayout.seeds[k]);
    }
    for (var k = 0; k < 22; k++) {
      put(look.depths[k]);
    }
    put(look.mean);
    put(.015 * (1 + look.breath));
    put(l.width / 2);
    put(l.imageTop + 300 * l.scale);
    put(l.scale);
    put(reduced ? RgrMotion.clamp(1 - look.mean) : -1);
    for (final v in const [-2.3, 1.15, 0.0, .4, .12, 1.4, .9, 1.6, .75, .7]) {
      put(v);
    }
    put(look.light);
    put(reduced ? .6 * glints : glints);
    put(reduced ? -1 : look.run);
    put(4);
    put(11);
    put(17);
    final shader = _glass ??= RgrResources.glass!.fragmentShader()
      ..setImageSampler(
        0,
        RgrResources.sharp!,
        filterQuality: FilterQuality.low,
      )
      ..setImageSampler(
        1,
        RgrResources.soft!,
        filterQuality: FilterQuality.low,
      );
    for (var k = 0; k < 96; k++) {
      shader.setFloat(k, u[k]);
    }
    _shader.shader = shader;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, l.width, (l.groundSolid + 1).ceilToDouble()),
      _shader,
    );
  }

  void _paintCapsule(Canvas canvas, RgrLook look) {
    final l = layout, u = _c;
    var i = 0;
    void put(double v) => u[i++] = v;
    put(0);
    put(l.imageTop);
    put(l.width);
    put(l.imageHeight);
    put(l.capX);
    put(l.capY);
    put(l.capW);
    put(l.capH);
    put(l.x(28));
    put(l.x(334.5));
    put(l.y(520.9));
    put(l.x(30));
    put(l.x(36));
    put(l.y(491.3));
    put(l.x(84.2));
    put(l.x(59.2));
    for (final c in [_top, _low, _end]) {
      c.forEach(put);
    }
    put(l.scale);
    put(look.lag);
    put(RgrMotion.depthAt(look.depths, l.capX + 6, l.edges));
    put(RgrMotion.depthAt(look.depths, l.capX + l.capW - 6, l.edges));
    final shader = _capsule ??= RgrResources.capsule!.fragmentShader()
      ..setImageSampler(
        0,
        RgrResources.haze!,
        filterQuality: FilterQuality.low,
      );
    for (var k = 0; k < 32; k++) {
      shader.setFloat(k, u[k]);
    }
    _shader.shader = shader;
    canvas.drawRect(
      Rect.fromLTWH(l.capX, l.capY, l.capW, l.capH).inflate(2),
      _shader,
    );
  }

  /// A line of Urbanist with its baseline at ([x], [y]), left-aligned (Resources.draw).
  static double _text(
    Canvas c,
    String text,
    double size,
    String family,
    double x,
    double y,
    int hex, {
    double alpha = 1,
    double fontScale = 1,
    double tracking = 0,
    bool measureOnly = false,
  }) {
    // Tiny sizes (the card thumbnail) are laid out ten times larger: glyphs under 8 pt are hinted.
    final k = size < 8 ? 10.0 : 1.0;
    final a = (alpha.clamp(0.0, 1.0) * 50).round() / 50;
    final painter = textPainter(
      text,
      TextStyle(
        fontFamily: family,
        fontSize: size * fontScale * k,
        letterSpacing: tracking * k,
        color: rgb(hex, a),
      ),
    );
    if (measureOnly || a <= 0) return painter.width / k;
    final baseline = y + .95 * size * (fontScale - 1);
    if (k == 1) {
      paintBaseline(c, painter, x, baseline);
    } else {
      c.save();
      c.translate(x, baseline);
      c.scale(1 / k, 1 / k);
      paintBaseline(c, painter, 0, 0);
      c.restore();
    }
    return painter.width / k;
  }

  void _thumb(Canvas c, RgrLook look) {
    c.save();
    c.translate(36, 491.3);
    const rect = Rect.fromLTWH(0, 0, 84.2, 59.2);
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(4));
    c.clipRRect(shape);
    _fill.shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(84.2, 59.2),
      [rgb(0xC9C9BC), rgb(0x8E927E), rgb(0x5B7052)],
      [0, .55, 1],
    );
    c.drawRRect(shape, _fill);
    final frost = .6 + .4 * RgrMotion.clamp(look.mean);
    _fill.shader = ui.Gradient.linear(
      const Offset(8.42, 0),
      const Offset(50.52, 41.44),
      [rgb(0xFFFFFF, .22 * frost), rgb(0xFFFFFF, 0)],
    );
    c.drawRRect(shape, _fill);
    _fill.shader = null;
    _text(c, 'Sable', 4.2, rgrRegular, 6, 13.6, 0xF4F5EF);
    _text(c, '****  ****', 4, rgrRegular, 6, 30.4, 0xDADDD2);
    _text(c, '2644', 6.3, rgrRegular, 37.5, 30.9, 0xF4F5EF);
    _text(c, 'Expiry date', 3.8, rgrRegular, 6, 44.4, 0xDADDD2);
    _text(c, '10/28', 3.8, rgrRegular, 6, 49.9, 0xF4F5EF);
    c.save();
    c.translate(72.6, 9);
    c.scale(1.25, 1.25);
    _sablePaint.color = rgb(0xF4F5EF);
    c.drawPath(RgrMarks.sable, _sablePaint);
    c.restore();
    c.save();
    c.translate(68.2, 42.5);
    c.scale(1.32, 1.32);
    _fill.color = rgb(0xE9473A);
    c.drawPath(RgrMarks.networkA, _fill);
    _fill.color = rgb(0xF2B33D);
    c.drawPath(RgrMarks.networkB, _fill);
    c.restore();
    final hairline = 1 / (dpr * layout.scale);
    _hair
      ..strokeWidth = hairline
      ..color = rgb(0xFFFFFF, .32);
    c.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(hairline / 2),
        Radius.circular(4 - hairline / 2),
      ),
      _hair,
    );
    c.restore();
  }

  static double _roll(double d) {
    final p = RgrMotion.clamp((.9 - d) / .8);
    return p * p * (3 - 2 * p);
  }

  void _number(Canvas c, RgrLook look) {
    final edges = layout.edges, s = layout.scale;
    double depth(double x) => RgrMotion.depthAt(look.depths, x * s, edges);
    final slide = math.min(1.1, math.max(-.1, 1 - depth(110)));
    final dx = rgrDigitX[8] - 171.9;
    final star = rgrAdvances['*']! * 15;
    for (var i = 0; i < 4; i++) {
      final x = 143.4 + i * star;
      final p = _roll(depth(x + star / 2));
      _text(
        c,
        '*',
        15,
        rgrLight,
        x,
        543.3 + 3 - (reduced ? 0 : p * 10),
        0x959598,
        alpha: 1 - RgrMotion.smooth(0, reduced ? .5 : .55, p),
      );
    }
    const chars = '48291730';
    for (var i = 0; i < 8; i++) {
      final x = rgrDigitX[i], advance = rgrAdvances[chars[i]]! * 15;
      final right = x + advance;
      final gate = right + 1.5 > 171.9 ? (right + 1.5 - 171.9) / dx : -1.0;
      var p = _roll(depth(x + advance / 2));
      if (gate >= 0) {
        p = math.min(
          p,
          RgrMotion.smooth(math.min(gate, .9), math.min(gate + .1, .99), slide),
        );
      }
      final alpha = math.min(
        RgrMotion.smooth(reduced ? .5 : .4, 1, p),
        1 - .75 * look.peek,
      );
      _text(
        c,
        chars[i],
        15,
        rgrLight,
        x,
        543.3 + (reduced ? 0 : (1 - p) * 12),
        0x959598,
        alpha: alpha,
      );
    }
    if (reduced) {
      _text(
        c,
        '2644',
        15,
        rgrLight,
        171.9,
        543.3,
        0x959598,
        alpha: RgrMotion.smooth(.5, 1, look.mean),
      );
      _text(
        c,
        '2644',
        15,
        rgrLight,
        rgrDigitX[8],
        543.3,
        0x959598,
        alpha: 1 - RgrMotion.smooth(0, .5, look.mean),
      );
    } else {
      _text(c, '2644', 15, rgrLight, 171.9 + slide * dx, 543.3, 0x959598);
    }
  }

  void _button(Canvas c, RgrLook look, bool plus) {
    c.save();
    c.translate(334.5, plus ? 633.9 : 520.9);
    final held = plus ? engine.plusHeld : engine.swapHeld;
    final scale = plus ? held : look.press * held;
    final opacity = reduced ? held.clamp(0.0, 1.0) : 1.0;
    if (!reduced) c.scale(scale, scale);
    _fill.color = rgb(plus ? 0x242328 : 0xFFFFFD, opacity);
    c.drawCircle(Offset.zero, 30, _fill);
    if (!plus && !reduced) c.rotate(look.glyph * math.pi / 180);
    c.translate(plus ? -6.15 : -9, plus ? -6.15 : -6);
    _glyph.color = rgb(plus ? 0xF7F7F9 : 0x202124, opacity);
    c.drawPath(plus ? RgrMarks.plus : RgrMarks.swap, _glyph);
    c.restore();
  }

  void _panel(Canvas c) {
    _text(
      c,
      'Authenticated platform',
      17,
      rgrRegular,
      37.6,
      639.7,
      0xF7F7F9,
      fontScale: fontScale,
      tracking: -.17,
    );
    final fs = math.min(fontScale, 1.15);
    for (var i = 0; i < 2; i++) {
      final cy = i == 0 ? 718.2 : 787.2, base = i == 0 ? 723.2 : 792.2;
      _fill.color = rgb(0x222224);
      c.drawCircle(Offset(66.9, cy), 30, _fill);
      RgrMarks.mark(c, i, 66.9, cy);
      _text(
        c,
        i == 0 ? 'Vidly' : 'Loop',
        14.5,
        rgrLight,
        122.1,
        base,
        0xF7F7F9,
        fontScale: fs,
      );
      _text(
        c,
        i == 0 ? '122k  followers' : '834k  followers',
        14.5,
        rgrLight,
        200.5,
        base,
        0x959598,
        fontScale: fs,
      );
      final value = i == 0 ? '+ 120' : '+ 220';
      final w = _text(c, value, 14.5, rgrRegular, 0, 0, 0, measureOnly: true);
      _text(
        c,
        value,
        14.5,
        rgrRegular,
        356.5 - w * fs,
        base,
        0xF7F7F9,
        fontScale: fs,
      );
    }
  }

  @override
  bool shouldRepaint(RgrPainter old) =>
      old.layout != layout ||
      old.reduced != reduced ||
      old.adaptive != adaptive ||
      old.fontScale != fontScale ||
      old.dpr != dpr ||
      old.glints != glints ||
      old.engine != engine;
}
