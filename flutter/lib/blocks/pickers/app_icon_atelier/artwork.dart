import 'dart:ui' as ui;

import 'package:flutter/animation.dart' show Cubic;
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/services.dart' show rootBundle;

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = AppIconAtelierMotion;
typedef _G = AppIconAtelierGlass;

const _dir = 'lib/blocks/pickers/app_icon_atelier';
const _ink = 0x1C1630, _mute = 0x8A8399;
const _regular = 'AppIconAtelierInterRegular',
    _medium = 'AppIconAtelierInterMedium',
    _semi = 'AppIconAtelierInterSemiBold',
    _serif = 'AppIconAtelierInstrumentSerifRegular';

/// The shader (Swift's Metal pass) and the wallpaper it samples.
class AppIconAtelierResources {
  static ui.FragmentProgram? program;
  static ui.Image? wall;
  static Future<void>? _loading;

  static bool get ready => program != null && wall != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset('$_dir/glass.frag');
    final data = await rootBundle.load('$_dir/assets/wallpaper.jpg');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    wall = (await codec.getNextFrame()).image;
  }
}

/// What one frame shows.
class AppIconAtelierScene {
  AppIconAtelierLayout layout = AppIconAtelierLayout(393, 852, 62, 34);
  final frame = AppIconAtelierFrame();
  bool updated = false, reduced = false;

  /// The name and note cross-fade: [label] fades in over [previous] while [swap] goes 0...1.
  int label = 0, previous = 0;
  double swap = 1;

  /// Button press scales (Swift's press style, 0.96 when held).
  double ctaScale = 1, backScale = 1;
  double dpr = 3;
}

const _swapCurve = Cubic(.23, 1, .32, 1);

class AppIconAtelierPainter extends CustomPainter {
  AppIconAtelierPainter(this.scene, Listenable repaint)
    : super(repaint: repaint);

  final AppIconAtelierScene scene;
  ui.FragmentShader? _shader;
  ui.Picture? _art;
  AppIconAtelierLayout? _artLayout;
  final _paint = Paint();
  final _u = List<double>.filled(29 * 4, 0);

  void dispose() {
    _shader?.dispose();
    _art?.dispose();
  }

  void _v(int i, [double x = 0, double y = 0, double z = 0, double w = 0]) {
    _u[i * 4] = x;
    _u[i * 4 + 1] = y;
    _u[i * 4 + 2] = z;
    _u[i * 4 + 3] = w;
  }

  void _g(int i, _G g) {
    _v(i, g.r, g.g, g.b, g.density);
    _v(i + 1, g.frost, g.film, g.glow);
  }

  // AppIconAtelierRenderer.makeUniforms.
  void _uniforms(ui.FragmentShader shader) {
    final l = scene.layout, f = scene.frame;
    final a = _G.all[f.a], b = _G.all[f.b], s = _G.all[f.applied];
    final pk = _M.clamp(f.peek), ax = l.flightX(f.peek), ay = l.flightY(f.peek);
    final size = (l.heroS + (31.5 - l.heroS) * f.peek) * (1 - .04 * f.press);
    final yaw = -.42 + f.lean + (-.06 + .42 - f.lean) * pk;
    final k = _M.progress(f.front, f.dir);
    final smooth = _M.seg(f.peek, .7, .95);
    _v(0, l.w, l.h);
    _v(1, l.cardX, l.cardY, l.cardW, 168);
    _v(2, 28);
    _v(3, ax, ay - f.bob * size);
    _v(4, size);
    _v(5, yaw, -.26 + .21 * pk, -.12 + .12 * pk);
    _v(6, 1 + f.land, 1 - f.land);
    _g(7, a);
    _g(9, b);
    _v(11, f.front);
    _v(12, f.dir);
    _v(13, _M.meniscus(f.front) * (f.a == f.b ? .6 : 1));
    _v(14, f.phase);
    _v(15, ax, ay + size * (1.32 + (1.14 - 1.32) * pk));
    _v(16, (1 - .3 * pk) * (1 - 3 * f.bob));
    _v(17, a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k);
    _v(18, l.appX[2], l.appsY);
    _v(19, 31.5);
    _v(20, 1 - smooth * smooth * (3 - 2 * smooth));
    _v(21, f.pop);
    _g(22, s);
    _v(24, 1 / scene.dpr);
    _v(28, scene.dpr);
    for (var i = 0; i < _u.length; i++) {
      shader.setFloat(i, _u[i]);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = scene.layout, f = scene.frame;
    final program = AppIconAtelierResources.program,
        wall = AppIconAtelierResources.wall;
    if (program == null || wall == null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = rgb(0xF7F5FB));
      return;
    }
    final shader = _shader ??= program.fragmentShader()
      ..setImageSampler(0, wall, filterQuality: FilterQuality.low);
    _uniforms(shader);
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = shader;
    canvas.drawRect(Offset.zero & size, _paint);
    _paint.shader = null;

    if (_artLayout == null || !_artLayout!.same(l)) {
      _art?.dispose();
      _art = _artwork(l);
      _artLayout = l;
    }
    canvas.drawPicture(_art!);

    // The selection ring.
    canvas.drawCircle(
      Offset(l.chip(f.sel), l.chipsTop + 26),
      29,
      _stroke(rgb(_ink), 1.5),
    );

    // The bar: title and back button.
    _centered(
      canvas,
      'App Icon',
      typeStyle(17, rgb(_ink), family: _semi),
      0,
      l.w,
      l.top + 1 / 3,
      44,
    );
    paintAbout(canvas, Offset(8 + 45, l.top + 22), () {
      canvas.save();
      canvas.translate(16, l.top + 1 / 3 + 12);
      final p = Path()
        ..moveTo(10, 2)
        ..lineTo(2, 10)
        ..lineTo(10, 18);
      canvas.drawPath(p, _stroke(rgb(_ink), 2.2, round: true));
      canvas.restore();
      final s = textPainter(
        'Settings',
        typeStyle(17, rgb(_ink), family: _regular),
      );
      s.paint(canvas, Offset(34, l.top + 1 / 3 + (44 - s.height) / 2));
    }, scale: scene.backScale);

    // Eyebrow, name, note: fade back while the icon flies to the Home Screen.
    paintGroup(
      canvas,
      Rect.fromLTWH(0, l.eyebrowTop - 8, l.w, l.chipsTop - l.eyebrowTop),
      1 - .65 * _M.clamp(f.peek),
      () {
        final eyebrow = textPainter(
          'AMORA · ICON ${scene.label + 1} OF 5',
          typeStyle(12, rgb(_mute), family: _medium, kerning: 1.2),
        );
        // SwiftUI's tracking also follows the last letter: the line centres with it.
        eyebrow.paint(
          canvas,
          Offset(
            (l.w - eyebrow.width) / 2,
            l.eyebrowTop + (16 - eyebrow.height) / 2,
          ),
        );
        final k = _swapCurve.transform(scene.swap.clamp(0.0, 1.0));
        if (k < 1)
          _glassText(canvas, scene.previous, 1 - k, scene.reduced ? 0 : 6 * k);
        _glassText(canvas, scene.label, k, scene.reduced ? 0 : 6 * (1 - k));
      },
    );

    _left(
      canvas,
      'Home Screen',
      typeStyle(13, rgb(_mute), family: _semi, kerning: .2),
      l.cardX + 4,
      l.homeLabelTop + 1 / 3,
      18,
    );

    // The Home Screen card's words.
    textPainter(
      '9:41',
      typeStyle(13, rgb(0xFFFFFF), family: _semi),
    ).paint(canvas, Offset(l.cardX + 20, l.cardY + 14));
    const names = ['Notes', 'Tides', 'Amora', 'Ledger'];
    for (var i = 0; i < 4; i++) {
      final p = textPainter(
        names[i],
        _appLabel,
        width: 80,
        align: TextAlign.center,
      );
      p.paint(canvas, Offset(l.appX[i] - 40, l.appsY + 36));
    }

    // The button.
    final current = f.shown == f.applied, idle = current && !scene.updated;
    paintAbout(canvas, Offset(l.w / 2, l.ctaTop + 28), () {
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(16, l.ctaTop, l.w - 32, 56),
        const Radius.circular(28),
      );
      if (idle) {
        canvas.drawRRect(pill.deflate(.5), _stroke(rgb(_ink, .14), 1));
      } else {
        canvas.drawRRect(pill, Paint()..color = rgb(_ink));
      }
      _centered(
        canvas,
        scene.updated
            ? 'Icon Updated'
            : (current ? 'Current Icon' : 'Use This Icon'),
        typeStyle(17, rgb(idle ? _mute : 0xFBFAFE), family: _semi),
        16 - 1 / 3,
        l.w - 32,
        l.ctaTop + 1 / 3,
        56,
      );
    }, scale: scene.ctaScale);

    // The demo's finger.
    if (f.finger > 0) {
      final x = f.fingerAt == 0
          ? l.heroX + f.fingerX * l.heroS
          : l.chip(f.fingerX);
      final y = f.fingerAt == 0 ? l.heroY + .18 * l.heroS : l.chipsTop + 26;
      final r = 22 * (1 - .12 * f.fingerPress);
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = rgb(_ink, .1 * f.finger),
      );
      canvas.drawCircle(
        Offset(x, y),
        r,
        _stroke(rgb(_ink, .32 * f.finger), 1.5),
      );
    }
  }

  static final _appLabel = typeStyle(11, rgb(0xFFFFFF), family: _medium)
      .copyWith(
        shadows: [
          Shadow(
            color: rgb(0x281450, .35),
            offset: const Offset(0, .5),
            blurRadius: 1.73,
          ),
        ],
      );

  void _glassText(Canvas canvas, int i, double opacity, double dy) {
    if (opacity <= .001) return;
    final l = scene.layout, g = _G.all[i];
    final name = textPainter(g.name, typeStyle(38, rgb(_ink), family: _serif));
    final note = textPainter(
      g.note,
      typeStyle(15, rgb(_mute), family: _regular),
    );
    paintGroup(canvas, Rect.fromLTWH(0, l.nameTop - 8, l.w, 90), opacity, () {
      name.paint(
        canvas,
        Offset(
          (l.w - name.width) / 2,
          l.nameTop - 11 / 3 + dy + (42 - name.height) / 2,
        ),
      );
      note.paint(
        canvas,
        Offset((l.w - note.width) / 2, l.noteTop + dy + (20 - note.height) / 2),
      );
    });
  }

  Paint _stroke(Color c, double w, {bool round = false}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..color = c
    ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
    ..strokeJoin = round ? StrokeJoin.round : StrokeJoin.miter;

  void _centered(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double w,
    double y,
    double h,
  ) {
    final p = textPainter(text, style);
    p.paint(canvas, Offset(x + (w - p.width) / 2, y + (h - p.height) / 2));
  }

  void _left(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double y,
    double h,
  ) {
    final p = textPainter(text, style);
    p.paint(canvas, Offset(x, y + (h - p.height) / 2));
  }

  // AppIconAtelierResources.art: the three other apps and the five glass chips, once per layout.
  static ui.Picture _artwork(AppIconAtelierLayout l) {
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    const from = [0xFFE7A3, 0xBFE3FF, 0, 0xCDEFD9],
        to = [0xF4C04E, 0x5E9EF0, 0, 0x4FB37E];
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFFFFFFF);
    for (final i in const [0, 1, 3]) {
      final x = l.appX[i] - 30, y = l.appsY - 30;
      final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, 60, 60),
        const Radius.circular(15),
      );
      c.drawRRect(
        box.shift(const Offset(0, 3)),
        Paint()
          ..color = rgb(0x3C286E, .18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      c.drawRRect(
        box,
        Paint()
          ..shader = ui.Gradient.linear(Offset(x, y), Offset(x, y + 60), [
            rgb(from[i]),
            rgb(to[i]),
          ]),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + .5, y + .5, 59, 59),
          const Radius.circular(14.5),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rgb(0xFFFFFF, .45),
      );
      final p = Path();
      if (i == 0) {
        for (final (yy, end) in const [
          (22.0, 42.0),
          (30.0, 42.0),
          (38.0, 34.0),
        ]) {
          p
            ..moveTo(x + 18, y + yy)
            ..lineTo(x + end, y + yy);
        }
      } else if (i == 1) {
        for (final yy in const [28.0, 37.0]) {
          p
            ..moveTo(x + 14, y + yy)
            ..cubicTo(x + 20, y + yy - 6, x + 24, y + yy - 6, x + 30, y + yy)
            ..cubicTo(x + 36, y + yy + 6, x + 40, y + yy + 6, x + 46, y + yy);
        }
      } else {
        for (final (xx, yy) in const [
          (20.0, 34.0),
          (30.0, 24.0),
          (40.0, 30.0),
        ]) {
          p
            ..moveTo(x + xx, y + 42)
            ..lineTo(x + xx, y + yy);
        }
      }
      c.drawPath(p, line);
    }
    for (var i = 0; i < 5; i++) {
      final x = l.chip(i.toDouble()), y = l.chipsTop + 26, g = _G.all[i];
      const r = 22.0;
      final o = Offset(x, y);
      c.drawCircle(
        o.translate(0, 2),
        r,
        Paint()
          ..color = rgb(0x28185A, .14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      c.drawCircle(
        o,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(x - r * .35, y - r * .4),
            r * 1.5,
            [rgb(g.light), rgb(g.deep)],
          ),
      );
      c.drawOval(
        Rect.fromLTWH(x - r * .55, y - r * .78, r * .8, r * .42),
        Paint()
          ..color = rgb(0xFFFFFF, .7)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
      c.drawCircle(
        o,
        r - .5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rgb(0xFFFFFF, .55),
      );
      c.drawCircle(
        o,
        r + .25,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5
          ..color = rgb(_ink, .1),
      );
    }
    return rec.endRecording();
  }

  @override
  bool shouldRepaint(AppIconAtelierPainter old) => false;
}
