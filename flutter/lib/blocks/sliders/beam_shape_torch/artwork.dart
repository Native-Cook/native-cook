import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = BeamShapeTorchMotion;
typedef _A = BeamShapeTorchArt;

const _dir = 'lib/blocks/sliders/beam_shape_torch';

/// The two shaders (Swift's Metal passes) and the wallpaper.
class BeamShapeTorchResources {
  static ui.FragmentProgram? beam, grain;
  static ui.Image? wall;
  static Future<void>? _loading;

  static bool get ready => beam != null && grain != null && wall != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    beam = await ui.FragmentProgram.fromAsset('$_dir/beam.frag');
    grain = await ui.FragmentProgram.fromAsset('$_dir/grain.frag');
    final data = await rootBundle.load('$_dir/assets/wallpaper.jpg');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    wall = (await codec.getNextFrame()).image;
  }
}

/// What one frame shows.
class BeamShapeTorchScene {
  BeamShapeTorchLayout layout = BeamShapeTorchLayout(402, 874, 62);
  final look = BeamShapeTorchLook();
  bool reduced = false;
  double sunGrab = 0, fade = 1, dpr = 3;
}

/// BeamShapeTorchFrame: grained wallpaper, the capsule's shadows, the beam shader masked to the squircle, a
/// hairline, the reach arcs (screen blend) and the sun handle and torch glyph inside the capsule.
class BeamShapeTorchPainter extends CustomPainter {
  BeamShapeTorchPainter(this.scene, Listenable repaint)
    : super(repaint: repaint);

  final BeamShapeTorchScene scene;
  ui.FragmentShader? _beam, _grain;
  final _shape = Path(), _solid = Path();
  final _o = BeamShapeTorchOptics(), _g = BeamShapeTorchArc();
  final _dots = Float32List(2 * 160);
  final _u = Float64List(28);
  final _fill = Paint(), _layer = Paint(), _shader = Paint();
  final _ambient = Paint();
  final _contact = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _haloBody = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  final _haloCap = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  final _litBody = Paint()
    ..shader = ui.Gradient.linear(const Offset(0, 11), const Offset(0, 79), [
      rgb(0xFDFCFE),
      rgb(0xE9E5F6),
    ]);
  final _screen = Paint()..blendMode = BlendMode.screen;
  double _ambientScale = -1, _contactScale = -1;

  @override
  void paint(Canvas canvas, Size size) {
    final l = scene.layout, k = scene.look, fade = scene.fade;
    final c = l.rect(k),
        radius = l.radius(k),
        show = _M.smooth(.4, .92, math.min(k.m, k.mw));
    _A.squircle(_shape, c, radius);
    _M.opticsOf(k.b, k.w, _o);
    final screen = Offset.zero & size;

    // Wallpaper with film grain, the page's dim, veil and halo.
    final wall = BeamShapeTorchResources.wall,
        gp = BeamShapeTorchResources.grain;
    if (wall != null && gp != null) {
      final g = _grain ??= gp.fragmentShader();
      final factor = math.max(l.width / 1206, l.height / 2622),
          ww = 1206 * factor;
      g
        ..setFloat(0, l.cx)
        ..setFloat(1, l.top)
        ..setFloat(2, l.scale)
        ..setFloat(3, .12 * (1 - _M.clamp01(k.hot)) * fade)
        ..setFloat(4, .1 * _M.clamp01(k.b) * _M.clamp01(k.w) * show * fade)
        ..setFloat(5, .22 * _M.landing(_o.reach, k.w, k.b) * show * fade)
        ..setFloat(6, scene.dpr)
        ..setFloat(7, 0)
        ..setFloat(8, (l.width - ww) / 2)
        ..setFloat(9, 0)
        ..setFloat(10, ww)
        ..setFloat(11, 2622 * factor)
        ..setImageSampler(0, wall);
      _shader.shader = g;
      canvas.drawRect(screen, _shader);
    } else {
      _fill.shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, l.height),
        [rgb(0x6E1F4E), rgb(0xB8538B), rgb(0x982168)],
        const [0, .45, 1],
      );
      canvas.drawRect(screen, _fill);
      _fill.shader = null;
    }

    final layered = fade < .999;
    if (layered) {
      _layer.color = Color.fromRGBO(0, 0, 0, fade);
      canvas.saveLayer(screen, _layer);
    }
    // Ambient and contact shadows.
    if (_ambientScale != l.scale) {
      _ambientScale = l.scale;
      _ambient.maskFilter = MaskFilter.blur(BlurStyle.normal, 20 * l.scale);
    }
    if (_contactScale != l.scale) {
      _contactScale = l.scale;
      _contact.maskFilter = MaskFilter.blur(BlurStyle.normal, 2 * l.scale);
    }
    _ambient.color = rgb(0x1E0815, _M.mix(.42, .28, _M.clamp01(k.b)));
    canvas
      ..save()
      ..translate(0, 18 * l.scale * _M.smooth(.2, 1, k.m))
      ..drawPath(_shape, _ambient)
      ..restore();
    _contact.color = rgb(0x1E0815, .32);
    canvas
      ..save()
      ..translate(0, 2 * l.scale)
      ..drawPath(_shape, _contact)
      ..restore();

    // The beam, masked to the capsule.
    final bp = BeamShapeTorchResources.beam;
    canvas
      ..save()
      ..clipPath(_shape);
    if (bp != null) {
      final s = l.innerScale(k), b = _beam ??= bp.fragmentShader();
      final u = _u;
      u[0] = l.cx;
      u[1] = l.top + (l.lensY - l.top) * s;
      u[2] = l.scale * s;
      u[3] = _M.clamp01(k.b);
      u[4] = _M.clamp01(k.hot);
      u[5] = _o.theta;
      u[6] = _o.reach;
      u[7] = _o.gain;
      u[8] = _M.clamp01(k.w);
      u[9] = c.left;
      u[10] = c.top;
      u[11] = c.width;
      u[12] = c.height;
      u[13] = radius;
      u[14] = show;
      u[15] = k.phase;
      u[16] = scene.reduced ? 1 : 0;
      u[17] = 9 / 255;
      u[18] = 8 / 255;
      u[19] = 11 / 255;
      u[20] = 253 / 255;
      u[21] = 253 / 255;
      u[22] = 251 / 255;
      u[23] = 1;
      u[24] = k.after;
      u[25] = 205;
      u[26] = 0;
      u[27] = 0;
      for (var i = 0; i < u.length; i++) {
        b.setFloat(i, u[i]);
      }
      _shader.shader = b;
      canvas.drawRect(c, _shader);
    } else {
      _fill.color = rgb(0xFDFDFB);
      canvas.drawRect(c, _fill);
    }
    canvas.restore();

    // Hairline.
    _stroke
      ..color = rgb(0xFFFFFF, .06)
      ..strokeWidth = 1 / scene.dpr;
    canvas.drawPath(_shape, _stroke);
    if (layered) canvas.restore();

    final alpha = show * fade;
    if (alpha <= .001) return;
    final s = l.scale, inner = l.innerScale(k);
    final solidY = l.lensY - _o.reach * s, dottedY = l.lensY - _o.reachMax * s;

    // The reach arcs, screened over the beam.
    _screen.color = Color.fromRGBO(0, 0, 0, alpha);
    canvas
      ..saveLayer(c, _screen)
      ..clipPath(_shape)
      ..translate(l.cx, l.top)
      ..scale(inner)
      ..translate(-l.cx, -l.top);
    final dotsAlpha = _o.dots * .85;
    if (dotsAlpha > .001) {
      final n = _dotPoints(l.cx, dottedY, _o.hwMax * s, _o.sagMax * s, 5.5 * s);
      _stroke
        ..color = rgb(0xB4B2BE, dotsAlpha)
        ..strokeWidth = 1.7 * s;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.sublistView(_dots, 0, 2 * n),
        _stroke,
      );
    }
    _A.arc(_solid, l.cx, solidY, _o.hw * s, _o.sag * s);
    _stroke
      ..color = rgb(0xB4B2BE, _o.arcAlpha * .78)
      ..strokeWidth = 1.5 * s;
    canvas
      ..drawPath(_solid, _stroke)
      ..restore();

    // Sun handle and torch glyph.
    final group = alpha < .999;
    if (group) {
      _layer.color = Color.fromRGBO(0, 0, 0, alpha);
      canvas.saveLayer(c, _layer);
    } else {
      canvas.save();
    }
    canvas
      ..clipPath(_shape)
      ..translate(l.cx, l.top)
      ..scale(inner)
      ..translate(-l.cx, -l.top);
    _M.arcGeometry(l.cx, solidY, _o.hw * s, _o.sag * s, _g);
    final grab = s * (1 + .25 * scene.sunGrab);
    _stroke
      ..color = rgb(
        0xB4B2BE,
        math.min(_o.arcAlpha * .95 + .25 * scene.sunGrab, 1),
      )
      ..strokeWidth = 1.1;
    canvas
      ..save()
      ..translate(_g.ex + _g.tx * 19 * s, _g.ey + _g.ty * 19 * s)
      ..scale(grab)
      ..drawPath(_A.sun, _stroke)
      ..restore();

    canvas
      ..save()
      ..translate(l.cap.left + 105 * s, l.top + 294 * s)
      ..scale(s);
    final halo = .6 * _M.clamp01(k.hot);
    if (halo > .001) {
      _haloBody.color = rgb(0xE9E5F6, halo);
      _haloCap.color = rgb(0xFDFCFE, halo);
      canvas
        ..drawPath(_A.glyphBody, _haloBody)
        ..drawPath(_A.glyphCap, _haloCap);
    }
    _fill.color = rgb(0x5D5A68);
    canvas
      ..drawPath(_A.glyphCap, _fill)
      ..drawPath(_A.glyphBody, _fill);
    final lit = _M.clamp01((_o.glyph - .45) / .55);
    if (lit > .001) {
      _fill.color = rgb(0xFDFCFE, lit);
      _litBody.color = Color.fromRGBO(0, 0, 0, lit);
      canvas
        ..drawPath(_A.glyphCap, _fill)
        ..drawPath(_A.glyphBody, _litBody);
    }
    canvas
      ..restore()
      ..restore();
  }

  /// The dotted arc's round dots (a dash of 0.01 every [gap]), along the arc from its left end.
  int _dotPoints(double cx, double y, double hw, double sag, double gap) {
    _M.arcGeometry(cx, y, hw, sag, _g);
    final h = math.max(hw, .5);
    final length = _g.straight ? 2 * h : 2 * _g.half * _g.r;
    final n = math.min((length / gap).floor() + 1, _dots.length ~/ 2);
    for (var i = 0; i < n; i++) {
      final d = i * gap;
      if (_g.straight) {
        _dots[2 * i] = cx - h + d;
        _dots[2 * i + 1] = y;
      } else {
        final a = -math.pi / 2 - _g.half + d / _g.r;
        _dots[2 * i] = cx + _g.r * math.cos(a);
        _dots[2 * i + 1] = _g.cy + _g.r * math.sin(a);
      }
    }
    return n;
  }

  @override
  bool shouldRepaint(covariant BeamShapeTorchPainter old) => old.scene != scene;
}
