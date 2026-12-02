import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'driver.dart';
import 'motion.dart';

const _dir = 'lib/blocks/details/eyewear_lens_tint';
const eltRegular = 'EyewearLensTintPTSansRegular',
    eltBold = 'EyewearLensTintPTSansBold';

/// The portrait and the lens shader, loaded once.
abstract final class EyewearLensTintResources {
  static ui.Image? portrait;
  static ui.FragmentProgram? lens;
  static Future<void>? _loading;
  static bool get ready => portrait != null && lens != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    lens = await ui.FragmentProgram.fromAsset('$_dir/lens.frag');
    final data = await rootBundle.load('$_dir/assets/portrait.jpg');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    portrait = (await codec.getNextFrame()).image;
  }
}

const eltNames = ['Midnight', 'Rose', 'Amber', 'Sea'];
const _swatches = [0x1B2433, 0xD97C8A, 0xD69A3A, 0x3E8F8A];
const _page = 0xE9EAEE,
    _ink = 0x1C1C1E,
    _body = 0x5E5E64,
    _mute = 0xA2A2A8,
    _cta = 0x1E1E20;
const _bodyCopy =
    'Round titanium frames with lenses tinted by hand. Drag a tint onto a lens to try it on.';

TextStyle _style(
  String family,
  double size,
  int hex, {
  double spacing = 0,
  double alpha = 1,
}) => TextStyle(
  fontFamily: family,
  fontSize: size,
  color: rgb(hex, alpha),
  letterSpacing: spacing,
);

/// Draws the screen (the reference's `EyewearLensTintArt`).
class EyewearLensTintArt {
  EltLayout? _layout;
  ui.Picture? _back, _front;
  ui.FragmentShader? _shader;
  final _paint = Paint()..isAntiAlias = true;
  final _lensPaint = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _drops = <Paint>[];

  void drop() {
    _back?.dispose();
    _front?.dispose();
    _back = _front = null;
  }

  void dispose() {
    drop();
    _shader?.dispose();
  }

  static ui.Picture _record(void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  void _prepare(EltLayout l) {
    if (_layout != null &&
        _layout!.same(l.w, l.h, l.safeTop, l.safeBottom) &&
        _back != null)
      return;
    drop();
    _layout = l;
    final photo = EyewearLensTintResources.portrait!;
    final photoRect = Rect.fromLTWH(l.photoX, l.photoY, l.photoW, l.photoH);
    _back = _record((canvas) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, l.w, l.h),
        Paint()..color = rgb(_page),
      );
      canvas.drawImageRect(
        photo,
        Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
        photoRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
    _drops
      ..clear()
      ..addAll([
        for (var i = 0; i < 4; i++)
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(l.dropX - 4, l.dropY(i) - 4),
              13 * l.sx * 1.4,
              [const Color(0xFFFFFFFF), rgb(_swatches[i]), rgb(_swatches[i])],
              [0, .35, 1],
            ),
      ]);
    _front = _record((canvas) => _drawFront(canvas, l));
    final shader = _shader ??= EyewearLensTintResources.lens!.fragmentShader();
    shader
      ..setFloat(0, photoRect.left)
      ..setFloat(1, photoRect.top)
      ..setFloat(2, photoRect.width)
      ..setFloat(3, photoRect.height)
      ..setFloat(4, l.lensAX)
      ..setFloat(5, l.lensAY)
      ..setFloat(6, l.lensR)
      ..setFloat(7, 0)
      ..setFloat(8, l.lensBX)
      ..setFloat(9, l.lensBY)
      ..setFloat(10, l.lensR)
      ..setFloat(11, 0)
      ..setImageSampler(0, photo, filterQuality: FilterQuality.low);
  }

  void paint(Canvas canvas, EltLayout l, EltFrame f) {
    if (!EyewearLensTintResources.ready) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, l.w, l.h),
        _paint..color = rgb(_page),
      );
      return;
    }
    _prepare(l);
    canvas.drawPicture(_back!);
    final shader = _shader!
      ..setFloat(12, f.from.toDouble())
      ..setFloat(13, f.to.toDouble())
      ..setFloat(14, f.pour)
      ..setFloat(15, f.lens.toDouble())
      ..setFloat(16, f.glare)
      ..setFloat(17, 0)
      ..setFloat(18, 0)
      ..setFloat(19, 0)
      ..setFloat(20, f.time);
    _lensPaint.shader = shader;
    final r = l.lensR + 1;
    canvas.drawRect(
      Rect.fromLTRB(l.lensAX - r, l.lensAY - r, l.lensBX + r, l.lensBY + r),
      _lensPaint,
    );
    _drawDroplets(canvas, l, f);
    canvas.drawPicture(_front!);
    _drawFinger(canvas, l, f);
  }

  void _drawDroplets(Canvas canvas, EltLayout l, EltFrame f) {
    final radius = 13 * l.sx;
    for (var i = 0; i < 4; i++) {
      final c = Offset(l.dropX, l.dropY(i));
      canvas.drawCircle(c, radius, _drops[i]);
      _stroke
        ..strokeWidth = 1.2
        ..color = i == f.shown
            ? const Color(0xCC1E1E20)
            : const Color(0xB2FFFFFF);
      canvas.drawCircle(c, radius + 3, _stroke);
    }
    final double x, y, alpha;
    if (f.carry >= 0) {
      x = EyewearLensTintDriver.arcX(l, f, f.carry);
      y = EyewearLensTintDriver.arcY(l, f, f.carry);
      alpha = 1;
    } else if (f.carryOn > 0) {
      x = f.carryX;
      y = f.carryY;
      alpha = f.carryOn;
    } else {
      return;
    }
    if (alpha <= .001) return;
    final r = 13 * l.sx * (1 + .25 * alpha) * alpha;
    final tint = f.carry >= 0 ? f.carryTint : f.manualCarryTint;
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(f.heading);
    final k = 1 + f.stretch;
    canvas.scale(k, 1 / k);
    canvas.drawCircle(Offset.zero, r, _paint..color = rgb(_swatches[tint]));
    canvas.restore();
    canvas.drawCircle(
      Offset(x - r * .35, y - r * .35),
      r * .28,
      _paint..color = rgb(0xFFFFFF, .75 * alpha),
    );
  }

  void _drawFinger(Canvas canvas, EltLayout l, EltFrame f) {
    if (f.finger <= .001) return;
    double x = l.pourX(f.lens), y = l.pourY(f.lens);
    if (f.carry >= 0) {
      x = EyewearLensTintDriver.arcX(l, f, f.carry);
      y = EyewearLensTintDriver.arcY(l, f, f.carry);
    } else if (f.carryOn > 0) {
      x = f.carryX;
      y = f.carryY;
    }
    final c = Offset(x, y + 28);
    canvas.drawCircle(
      c,
      19.8,
      _paint..color = Color.fromRGBO(20, 20, 20, .06 * f.finger),
    );
    _stroke
      ..strokeWidth = 1.35
      ..color = Color.fromRGBO(20, 20, 20, .35 * f.finger);
    canvas.drawCircle(c, 19.8, _stroke);
  }

  void _drawFront(Canvas canvas, EltLayout l) {
    final paint = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.8
      ..color = rgb(_ink);
    // Header icons.
    final hy = l.y(90), menuX = 32 * l.sx;
    canvas.drawLine(
      Offset(menuX - 10, hy - 6.5),
      Offset(menuX + 10, hy - 6.5),
      stroke,
    );
    canvas.drawLine(Offset(menuX - 10, hy), Offset(menuX + 3, hy), stroke);
    canvas.drawLine(
      Offset(menuX - 10, hy + 6.5),
      Offset(menuX + 10, hy + 6.5),
      stroke,
    );
    final searchX = 372 * l.sx;
    canvas.drawCircle(Offset(searchX - 1.5, hy - 1.5), 6.5, stroke);
    canvas.drawLine(
      Offset(searchX + 3.5, hy + 3.5),
      Offset(searchX + 8.5, hy + 8.5),
      stroke,
    );

    // Card, with Android's setShadowLayer(12, 0, 4, 8 % black).
    final card = Rect.fromLTRB(
      l.cardX,
      l.cardTop,
      l.cardX + l.cardW,
      l.h - l.safeBottom + 6,
    );
    canvas.drawRect(
      card.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0x14000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRect(card, paint..color = const Color(0xFFFFFFFF));
    canvas.drawRect(
      Rect.fromLTRB(0, l.cardTop - 90, l.w, l.cardTop),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, l.cardTop - 90),
          Offset(0, l.cardTop),
          [const Color(0x00FFFFFF), const Color(0xBFFFFFFF)],
        ),
    );
    canvas.drawCircle(
      Offset(l.downX, l.downY),
      EltLayout.downR,
      paint..color = rgb(_cta),
    );
    canvas.drawPath(
      Path()
        ..moveTo(l.downX - 5.5, l.downY - 3)
        ..lineTo(l.downX, l.downY + 2.5)
        ..lineTo(l.downX + 5.5, l.downY - 3),
      stroke..color = const Color(0xFFFFFFFF),
    );

    // Title, price, stars, rating.
    _text(
      canvas,
      'SUNGLASSES',
      _style(eltBold, 25, _ink, spacing: .5),
      l.titleX,
      l.y(622) - 16,
    );
    final price = _layoutText(r'$220', _style(eltRegular, 22, _ink));
    price.paint(canvas, Offset(l.priceRight - price.width, l.y(622) - 14));
    price.dispose();
    final starsY = l.y(649) - 8;
    for (var i = 0; i < 5; i++) {
      final x = 56 * l.sx + i * 16;
      final star = _star(x + 7.5, starsY + 7.5, 7.5);
      if (i < 4) {
        canvas.drawPath(star, paint..color = rgb(_ink));
      } else {
        canvas.drawPath(star, paint..color = rgb(0xD6D6DB));
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(x, starsY, 7.5, 15));
        canvas.drawPath(star, paint..color = rgb(_ink));
        canvas.restore();
      }
    }
    _text(
      canvas,
      '  4.5   |   18 REVIEWS',
      _style(eltRegular, 10, _mute, spacing: .4),
      56 * l.sx + 5 * 16 + 4,
      starsY + 2.5,
    );

    // Body: 12.5 pt on a 21 pt line pitch, the extra space under each line (Android's line spacing).
    final one = _layoutText('A', _style(eltRegular, 12.5, _body));
    final natural = one.height;
    one.dispose();
    final body = TextPainter(
      text: TextSpan(
        text: _bodyCopy,
        style: _style(eltRegular, 12.5, _body).copyWith(
          height: 21 / 12.5,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: l.bodyW.roundToDouble());
    body.paint(canvas, Offset(l.bodyX, l.y(681) - 10 - (21 - natural) / 2));
    body.dispose();

    // Add to bag, and the wishlist.
    final bag = Rect.fromLTWH(l.bagX, l.y(748), l.bagW, EltLayout.bagH);
    canvas.drawRect(bag, paint..color = rgb(_cta));
    final label = _layoutText(
      'ADD TO BAG',
      _style(eltBold, 15, 0xFFFFFF, spacing: .6),
    );
    label.paint(
      canvas,
      Offset(
        bag.center.dx - (label.width - .6) / 2,
        bag.center.dy - label.height / 2,
      ),
    );
    label.dispose();
    final wish = _layoutText(
      'ADD TO WISHLIST',
      _style(eltRegular, 10, _mute, spacing: .4),
    );
    final heartX = l.wishRight - (14 + 6 + wish.width - .4),
        heartY = l.y(768) - 8;
    canvas.save();
    canvas.translate(heartX, heartY);
    canvas.drawPath(_heart(), paint..color = rgb(0xC9C9CE));
    canvas.restore();
    wish.paint(canvas, Offset(heartX + 20, heartY - 1));
    wish.dispose();
  }

  static TextPainter _layoutText(String text, TextStyle style) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  static void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double top,
  ) {
    final t = _layoutText(text, style);
    t.paint(canvas, Offset(x, top));
    t.dispose();
  }

  static Path _star(double cx, double cy, double radius) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final r = i.isEven ? radius : radius * .45;
      final x = cx + math.cos(angle) * r, y = cy + math.sin(angle) * r;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path..close();
  }

  static Path _heart() {
    const sx = 14 / 22, sy = 13 / 20;
    return Path()
      ..moveTo(11 * sx, 18.2 * sy)
      ..cubicTo(4 * sx, 13.4 * sy, 1.6 * sx, 10.2 * sy, 1.6 * sx, 6.6 * sy)
      ..cubicTo(1.6 * sx, 3 * sy, 6.4 * sx, 1.8 * sy, 11 * sx, 4.6 * sy)
      ..cubicTo(15.6 * sx, 1.8 * sy, 20.4 * sx, 3 * sy, 20.4 * sx, 6.6 * sy)
      ..cubicTo(20.4 * sx, 10.2 * sy, 18 * sx, 13.4 * sy, 11 * sx, 18.2 * sy)
      ..close();
  }
}
