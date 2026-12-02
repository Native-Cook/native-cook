import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4;

import '../../../shared/mesh3d.dart';
import '../../../shared/paint_kit.dart';
import 'controller.dart';
import 'motion.dart';

typedef _M = SpinToLogoSplashMotion;

const _gutter = 24.0;

/// The model's asset key.
const spinToLogoModel =
    'lib/blocks/splash/spin_to_logo_splash/assets/spintologosplash_arca.glb';

/// The 3D stage: the Arca sculpture (three nested arches and a terracotta pearl) from arca.glb through the shared
/// software renderer. Swift lights it with a studio HDR, a warm key (5400 K) and a cool fill (7200 K) and ACES tone
/// mapping; here a warm hemisphere ambient with strong specular and rim stands in for the IBL and the clear coats.
class SpinToLogoStage {
  SpinToLogoStage(this.mesh) : scene = MeshScene(mesh) {
    // The champagne arch is brushed metal (its metal-rough map: metal 1, roughness 0.3) mirroring the studio.
    scene
      ..setMaterialRoughness('ArcaChampagne', .3)
      ..setMaterialMetallic('ArcaChampagne', 1);
    for (final name in ['ArchMiddle', 'ArchInner', 'Pearl', 'ArcaRig']) {
      _rest[name] = mesh.nodeNames.contains(name)
          ? scene.restTransform(name)
          : Matrix4.identity();
    }
  }

  final Mesh3D mesh;
  final MeshScene scene;
  final _rest = <String, Matrix4>{};
  final _root = Matrix4.identity();
  final _middle = Matrix4.identity();
  final _inner = Matrix4.identity();
  final _pearl = Matrix4.identity();
  final _step = Matrix4.identity();
  final camera = MeshCamera(fovYDegrees: 30, near: _M.near, far: _M.far);
  final lighting =
      MeshLighting(
          keyDirX: -.45,
          keyDirY: -.8,
          keyDirZ: -.4,
          keyColor: const Color(0xFFFFECDE),
          keyIntensity: .9,
          fillDirX: .6,
          fillDirY: -.25,
          fillDirZ: -.75,
          fillColor: const Color(0xFFF0F0FF),
          fillIntensity: .3,
          skyColor: const Color(0xFFFBF6EE),
          groundColor: const Color(0xFF8A7F72),
          ambientIntensity: .35,
          rimColor: const Color(0xFFFFFAF2),
          rimIntensity: .3,
          specularIntensity: 1.3,
          exposure: .8,
        )
        // Swift's studio HDR: the light paper floor below, a dark studio above, a bright band between.
        ..envFloorColor = const Color(0xFFC9C0B2)
        ..envHorizonColor = const Color(0xFFF0E9DC)
        ..envSkyColor = const Color(0xFF181512)
        ..softboxIntensity = 1.5;

  void _rotY(Matrix4 out, String node, double deg) {
    out
      ..setFrom(_rest[node]!)
      ..rotateY(deg * math.pi / 180);
  }

  /// Poses the sculpture for film time [t] and turn [yaw] and draws it into [size].
  void paint(Canvas canvas, Size size, double t, double yaw) {
    if (!MeshPainter.ready(mesh)) return;
    final cam = _M.cameraAt(t);
    camera
      ..eyeX = cam.eye.x
      ..eyeY = cam.eye.y
      ..eyeZ = cam.eye.z
      ..targetX = cam.target.x
      ..targetY = cam.target.y
      ..targetZ = cam.target.z
      ..fovYDegrees =
          2 *
          math.atan(
            math.tan(_M.hfovDeg * math.pi / 360) * size.height / size.width,
          ) *
          180 /
          math.pi;
    _rotY(_root, 'ArcaRig', yaw);
    scene.root = _root;
    _rotY(_middle, 'ArchMiddle', _M.archYaw(t, 1));
    scene.setNodeTransform('ArchMiddle', _middle);
    _rotY(_inner, 'ArchInner', _M.archYaw(t, 2));
    scene.setNodeTransform('ArchInner', _inner);
    _step
      ..setIdentity()
      ..setTranslationRaw(0, _M.pearlY(t), 0);
    _pearl
      ..setFrom(_rest['Pearl']!)
      ..multiply(_step);
    scene.setNodeTransform('Pearl', _pearl);
    MeshPainter.paint(canvas, Offset.zero & size, scene, camera, lighting);
  }
}

/// The flat mark, traced from the 3D arches through the stage camera at the hand-off, so it lands on them exactly.
class SpinToLogoMark {
  SpinToLogoMark(double w, double h) {
    final cam = _M.handoffCamera;
    final b = _M.basis(cam, w);
    (double, double, double) p(double x, double y, double z) =>
        _M.project(cam, b, w, h, V3(x, y, z));
    const n = 72;
    var l = w, r = 0.0, tp = h;
    for (final arch in _M.arches) {
      final z = arch.b * .35;
      final path = Path();
      for (var s = 0; s <= n; s++) {
        final th = s / n * math.pi;
        final q = p(
          (arch.r + arch.a) * math.cos(th),
          (arch.r + arch.a) * math.sin(th),
          z,
        );
        if (s == 0) {
          path.moveTo(q.$1, q.$2);
        } else {
          path.lineTo(q.$1, q.$2);
        }
        l = math.min(l, q.$1);
        r = math.max(r, q.$1);
        tp = math.min(tp, q.$2);
      }
      for (var s = n; s >= 0; s--) {
        final th = s / n * math.pi;
        final q = p(
          (arch.r - arch.a) * math.cos(th),
          (arch.r - arch.a) * math.sin(th),
          z,
        );
        path.lineTo(q.$1, q.$2);
      }
      path.close();
      paths.add(path);
      union.addPath(path, Offset.zero);
    }
    final pc = p(0, _M.pearlR, 0);
    final pr = _M.pearlR / pc.$3 * b.focal;
    final disc = Path()
      ..addOval(Rect.fromCircle(center: Offset(pc.$1, pc.$2), radius: pr));
    paths.add(disc);
    union.addPath(disc, Offset.zero);
    final c = p(0, 0, _M.arches[0].b * .35);
    final e = p(_M.arches[0].r + _M.arches[0].a, 0, _M.arches[0].b * .35);
    cx = c.$1;
    cy = c.$2;
    radius = (e.$1 - c.$1).abs();
    left = l;
    right = r;
    top = tp;
  }

  /// Where the mark lands on the welcome screen: the outer arch's radius (pt).
  static const finalR = 40.0;
  final paths = <Path>[];
  final union = Path();
  late final double cx, cy, radius, left, right, top;
}

/// Everything 2D, worked out once per size and safe area: the paper, the poster's and welcome screen's words, the
/// buttons' rects, the mark.
class SpinToLogoLayout {
  SpinToLogoLayout(this.size, this.safe) {
    final w = size.width, h = size.height;
    compact = h < 760;
    finalBase = safe.top + (compact ? 96 : 132);
    mark = SpinToLogoMark(w, h);
    final cam = _M.cameraAt(0);
    final b = _M.basis(cam, w);
    trackFront = _M.project(cam, b, w, h, const V3(0, 0, _M.trackR)).$2;
    fingerY = _M.project(cam, b, w, h, const V3(0, .2, .6)).$2 + 6;

    final titleSize = compact ? 30.0 : 34.0;
    titleStyle = typeStyle(
      titleSize,
      rgb(_M.ink),
      weight: FontWeight.w700,
      kerning: -.6,
      lineHeight: titleSize * 1.193 - 1,
    );
    bodyStyle = typeStyle(17, rgb(_M.mute), lineHeight: 17 * 1.193 + 2.7);
    final textW = w - 2 * _gutter;
    final bodyW = math.min(340.0, textW);
    posterTitle = textPainter('Give it a full turn.', titleStyle, width: textW);
    posterBody = textPainter(
      'Drag the sculpture sideways. Arca opens when the circle closes.',
      bodyStyle,
      width: bodyW,
    );
    welcomeTitle = textPainter(
      'Your money,\nin order.',
      titleStyle,
      width: textW,
    );
    welcomeBody = textPainter(
      'Accounts, bills and savings goals in one calm place. Set up takes two minutes.',
      bodyStyle,
      width: bodyW,
    );
    posterTop = safe.top + (compact ? 20 : 36);

    final bottom = h - safe.bottom - 12;
    final skipLabel = textPainter(
      'Skip',
      typeStyle(17, rgb(_M.mute), weight: FontWeight.w600),
    );
    skip = Rect.fromLTWH(
      w / 2 - skipLabel.width / 2 - 16,
      bottom - skipLabel.height - 20,
      skipLabel.width + 32,
      skipLabel.height + 20,
    );
    secondary = Rect.fromLTWH(_gutter, bottom - 48, textW, 48);
    primary = Rect.fromLTWH(_gutter, secondary.top - 8 - 56, textW, 56);
    final bodyTop = primary.top - (compact ? 22 : 32) - welcomeBody.height;
    welcomeBodyTop = bodyTop;
    welcomeTitleTop = bodyTop - 12 - welcomeTitle.height;

    final wordStyle = typeStyle(
      40,
      rgb(_M.ink),
      weight: FontWeight.w800,
      kerning: -1,
    );
    var x = 0.0;
    for (final ch in 'arca'.split('')) {
      final tp = textPainter(ch, wordStyle);
      letters.add(tp);
      letterX.add(x);
      x += tp.width;
    }
    wordLeft = w / 2 - x / 2;
    backdrop = _backdrop(size);
  }

  final Size size;
  final EdgeInsets safe;
  late final bool compact;
  late final double finalBase, trackFront, fingerY, posterTop;
  late final SpinToLogoMark mark;
  late final TextStyle titleStyle, bodyStyle;
  late final TextPainter posterTitle, posterBody, welcomeTitle, welcomeBody;
  late final double welcomeTitleTop, welcomeBodyTop, wordLeft;
  late final Rect skip, primary, secondary;
  final letters = <TextPainter>[];
  final letterX = <double>[];
  late final ui.Picture backdrop;

  /// The warm paper: a vertical gradient, a light pool behind the sculpture and a faint vignette.
  static ui.Picture _backdrop(Size size) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final w = size.width, h = size.height;
    final r = Offset.zero & size;
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          [rgb(_M.paperTop), rgb(_M.paperMid), rgb(_M.paperBottom)],
          [0, .55, 1],
        ),
    );
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(Offset(w * .5, h * .4), w * .85, [
          const Color.fromRGBO(255, 253, 249, .75),
          const Color.fromRGBO(255, 253, 249, 0),
        ]),
    );
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * .5, h * .45),
          math.max(w, h) * .75,
          [
            const Color.fromRGBO(60, 48, 36, 0),
            const Color.fromRGBO(60, 48, 36, .07),
          ],
          [.6, 1],
        ),
    );
    return rec.endRecording();
  }

  void dispose() => backdrop.dispose();
}

/// Press state of the three buttons (0 rest, 1 pressed), from the widget.
typedef PressOf = double Function(int button);

abstract final class SpinToLogoArt {
  static const _steps = 96;
  static final _paint = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _ring = Path();
  static final _ticks = Path();
  static final _arc = Path();
  static final _shadowColors = [
    const Color(0x00000000),
    const Color(0x00000000),
    const Color(0x00000000),
  ];
  static const _shadowStops = [0.0, .45, 1.0];

  static void paint(
    Canvas canvas,
    SpinToLogoLayout lay,
    SpinToLogoStage? stage,
    SpinFrame f,
    PressOf press,
    bool reduced,
  ) {
    final size = lay.size;
    canvas.drawPicture(lay.backdrop);
    _floor(canvas, size, f);
    final vis = _M.clamp01(_M.stageVisible(f.t));
    if (stage != null && vis > .004) {
      paintGroup(
        canvas,
        Offset.zero & size,
        vis,
        () => stage.paint(canvas, size, f.t, f.yaw),
      );
    }
    _markLayer(canvas, lay, f);
    _overlay(canvas, lay, f, press, reduced);
  }

  static Offset _p(
    Shot cam,
    Basis b,
    double w,
    double h,
    double x,
    double y,
    double z,
  ) {
    final q = _M.project(cam, b, w, h, V3(x, y, z));
    return Offset(q.$1, q.$2);
  }

  /// The sculpture's floor shadows and the progress track on the floor, projected with the stage camera.
  static void _floor(Canvas canvas, Size size, SpinFrame f) {
    final w = size.width, h = size.height;
    final tt = f.t, yw = f.yaw;
    final cam = _M.cameraAt(tt);
    final b = _M.basis(cam, w);
    Offset p(double x, double y, double z) => _p(cam, b, w, h, x, y, z);
    final ui0 = _M.clamp01(_M.posterUi(tt));
    final vis = _M.clamp01(_M.stageVisible(tt));
    final fill = _M.trackFill(tt, yw);
    final pop = _M.trackPop(tt);

    if (vis > .01) {
      final o = p(0, 0, 0);
      final rx = (p(1.1, 0, 0).dx - o.dx).abs();
      final ry = (p(0, 0, 1.1).dy - o.dy).abs();
      _shadow(canvas, o.dx, o.dy, rx * 1.05, ry * 1.05, .1 * vis);
      final base = yw * math.pi / 180;
      for (var i = 0; i < _M.arches.length; i++) {
        final ang = base + _M.archYaw(tt, i) * math.pi / 180;
        final ca = math.cos(ang), sa = math.sin(ang);
        for (final side in const [-1.0, 1.0]) {
          final r = _M.arches[i].r * side;
          final fx = r * ca, fz = -r * sa;
          final q = p(fx, 0, fz);
          final sx = (p(fx + .17, 0, fz).dx - q.dx).abs();
          final sy = (p(fx, 0, fz + .17).dy - q.dy).abs();
          _shadow(canvas, q.dx, q.dy + sy * .15, sx, sy + 1.5, .42 * vis);
        }
      }
      final py = _M.pearlY(tt);
      final k = _M.clamp01((_M.pearlFloat - py) / (_M.pearlFloat - _M.pearlR));
      final rr = _M.pearlR * (1.9 - .9 * k);
      final sx = (p(rr, 0, 0).dx - o.dx).abs();
      final sy = (p(0, 0, rr).dy - o.dy).abs();
      _shadow(canvas, o.dx, o.dy, sx, sy + 1, (.14 + .36 * k) * vis);
    }

    if (ui0 <= .01) return;
    _ring.reset();
    for (var s = 0; s <= _steps; s++) {
      final a = s / _steps * math.pi * 2;
      final q = p(_M.trackR * math.sin(a), 0, _M.trackR * math.cos(a));
      if (s == 0) {
        _ring.moveTo(q.dx, q.dy);
      } else {
        _ring.lineTo(q.dx, q.dy);
      }
    }
    _stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..color = rgb(_M.ink, .13 * ui0);
    canvas.drawPath(_ring, _stroke);
    _ticks.reset();
    for (var k = 0; k < 12; k++) {
      final a = k / 12 * math.pi * 2;
      final q0 = p(
        (_M.trackR + .03) * math.sin(a),
        0,
        (_M.trackR + .03) * math.cos(a),
      );
      final q1 = p(
        (_M.trackR + .07) * math.sin(a),
        0,
        (_M.trackR + .07) * math.cos(a),
      );
      _ticks
        ..moveTo(q0.dx, q0.dy)
        ..lineTo(q1.dx, q1.dy);
    }
    _stroke.color = rgb(_M.ink, .2 * ui0);
    canvas.drawPath(_ticks, _stroke);
    if (fill > .002) {
      final dir = yw < 0 ? -1.0 : 1.0;
      _arc.reset();
      final n = math.max(2, (_steps * fill).ceil());
      for (var s = 0; s <= n; s++) {
        final a = dir * s / n * fill * math.pi * 2;
        final q = p(_M.trackR * math.sin(a), 0, _M.trackR * math.cos(a));
        if (s == 0) {
          _arc.moveTo(q.dx, q.dy);
        } else {
          _arc.lineTo(q.dx, q.dy);
        }
      }
      _stroke
        ..strokeWidth = 3 + 2 * pop
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(_M.ink, ui0);
      canvas.drawPath(_arc, _stroke);
      final a = dir * fill * math.pi * 2;
      final q = p(_M.trackR * math.sin(a), 0, _M.trackR * math.cos(a));
      canvas.drawCircle(q, 7 + 3 * pop, _paint..color = rgb(_M.paperTop, ui0));
      canvas.drawCircle(q, 4.5 + 2 * pop, _paint..color = rgb(_M.ink, ui0));
    }
    if (pop > .01) {
      final u = _M.seg(tt, _M.turnEnd - .05, _M.turnEnd + .4);
      final rr = _M.trackR + .12 * u;
      _ring.reset();
      for (var s = 0; s <= _steps; s++) {
        final a = s / _steps * math.pi * 2;
        final q = p(rr * math.sin(a), 0, rr * math.cos(a));
        if (s == 0) {
          _ring.moveTo(q.dx, q.dy);
        } else {
          _ring.lineTo(q.dx, q.dy);
        }
      }
      _stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter
        ..color = rgb(_M.ink, .3 * (1 - u) * ui0);
      canvas.drawPath(_ring, _stroke);
    }
  }

  /// A soft elliptical shadow: a radial gradient squashed vertically.
  static void _shadow(
    Canvas canvas,
    double x,
    double y,
    double rx,
    double ry,
    double alpha,
  ) {
    if (alpha < .004 || rx < .5) return;
    _shadowColors[0] = Color.fromRGBO(40, 32, 24, alpha);
    _shadowColors[1] = Color.fromRGBO(40, 32, 24, alpha * .45);
    _shadowColors[2] = const Color.fromRGBO(40, 32, 24, 0);
    canvas
      ..save()
      ..translate(x, y)
      ..scale(1, math.max(ry, .3) / rx);
    canvas.drawCircle(
      Offset.zero,
      rx,
      _paint
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.radial(
          Offset.zero,
          rx,
          _shadowColors,
          _shadowStops,
        ),
    );
    _paint.shader = null;
    canvas.restore();
  }

  /// The ghost finger of the film, and the flat mark that takes over from the sculpture, catches a gleam and rises
  /// to its place on the welcome screen.
  static void _markLayer(Canvas canvas, SpinToLogoLayout lay, SpinFrame f) {
    final w = lay.size.width;
    final tt = f.t;
    final mark = lay.mark;
    final vis = _M.markVisible(tt);
    final finger = _M.filmFinger(tt);
    final fv = finger.$2 * _M.clamp01(f.live);
    final g = _M.markGleam(tt);
    final k = _M.clamp01(_M.markRise(tt));
    if (vis > .004) {
      final s = _M.lerp(1, SpinToLogoMark.finalR / mark.radius, k);
      final x = _M.lerp(mark.cx, w / 2, k);
      final y = _M.lerp(mark.cy, lay.finalBase, k);
      canvas
        ..save()
        ..translate(x, y)
        ..scale(s)
        ..translate(-mark.cx, -mark.cy);
      for (var i = 0; i < mark.paths.length; i++) {
        canvas.drawPath(
          mark.paths[i],
          _paint..color = rgb(_M.markColors[i], vis),
        );
      }
      if (g.$2 > .01) {
        canvas
          ..save()
          ..clipPath(mark.union);
        final gx = _M.lerp(mark.left, mark.right, g.$1);
        final span = (mark.right - mark.left) * .22;
        final a = .55 * g.$2 * vis;
        canvas.drawRect(
          Rect.fromLTWH(
            mark.left - 4,
            mark.top - 4,
            mark.right - mark.left + 8,
            mark.cy - mark.top + 8,
          ),
          Paint()
            ..blendMode = BlendMode.screen
            ..shader = ui.Gradient.linear(
              Offset(gx - span, mark.top),
              Offset(gx + span, mark.cy),
              [
                const Color.fromRGBO(255, 250, 240, 0),
                Color.fromRGBO(255, 250, 240, a),
                const Color.fromRGBO(255, 250, 240, 0),
              ],
              const [0, .5, 1],
            ),
        );
        canvas.restore();
      }
      canvas.restore();
    }
    if (fv > .004) {
      final fx = w / 2 + finger.$1 / _M.yawPerPt;
      final fy = lay.fingerY;
      final lift = 1 - finger.$3;
      final r = 22 * (1 + .12 * lift);
      final sc = Offset(fx, fy + 3 + 4 * lift);
      canvas.drawCircle(
        sc,
        r * 1.5,
        Paint()
          ..shader = ui.Gradient.radial(
            sc,
            r * 1.5,
            [
              Color.fromRGBO(40, 32, 24, .16 * fv),
              const Color.fromRGBO(40, 32, 24, 0),
            ],
            [.4, 1],
          ),
      );
      final c = Offset(fx, fy);
      canvas.drawCircle(
        c,
        r,
        _paint..color = Color.fromRGBO(255, 255, 255, .62 * fv),
      );
      canvas.drawCircle(c, r * .62, _paint..color = rgb(_M.ink, .1 * fv));
      _stroke
        ..strokeWidth = 1
        ..color = rgb(_M.ink, .14 * fv);
      canvas.drawCircle(c, r - .5, _stroke);
    }
  }

  static void _text(Canvas canvas, TextPainter tp, Offset at, double opacity) {
    if (opacity <= .004) return;
    if (opacity >= .996) {
      tp.paint(canvas, at);
      return;
    }
    canvas.saveLayer(
      (at & tp.size).inflate(4),
      Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
    );
    tp.paint(canvas, at);
    canvas.restore();
  }

  /// The poster's words (title, hint, degree counter, Skip) and the welcome screen the mark hands over to.
  static void _overlay(
    Canvas canvas,
    SpinToLogoLayout lay,
    SpinFrame f,
    PressOf press,
    bool reduced,
  ) {
    final w = lay.size.width;
    final t = f.t;
    final poster = _M.clamp01(_M.posterUi(t));
    final dy = (1 - poster) * -8;
    _text(canvas, lay.posterTitle, Offset(_gutter, lay.posterTop + dy), poster);
    _text(
      canvas,
      lay.posterBody,
      Offset(_gutter, lay.posterTop + dy + lay.posterTitle.height + 10),
      poster,
    );

    final deg = textPainter(
      '${(_M.trackFill(t, f.yaw) * 360).round()}°',
      typeStyle(15, rgb(_M.ink), weight: FontWeight.w600, tabular: true),
    );
    _text(
      canvas,
      deg,
      Offset(w / 2 - deg.width / 2, lay.trackFront + (lay.compact ? 14 : 22)),
      poster,
    );

    // the wordmark under the mark
    for (var i = 0; i < lay.letters.length; i++) {
      final k = _M.wordLetter(t, i);
      _text(
        canvas,
        lay.letters[i],
        Offset(
          lay.wordLeft + lay.letterX[i],
          lay.finalBase + 10 + (1 - k) * 14,
        ),
        k,
      );
    }

    // Skip
    if (poster > .004) {
      final skip = textPainter(
        'Skip',
        typeStyle(17, rgb(_M.mute), weight: FontWeight.w600),
      );
      _text(
        canvas,
        skip,
        lay.skip.center - Offset(skip.width / 2, skip.height / 2),
        poster * (reduced && press(0) > .5 ? .72 : 1),
      );
    }

    // welcome
    _welcomeItem(
      canvas,
      lay,
      t,
      0,
      () {
        lay.welcomeTitle.paint(canvas, Offset(_gutter, lay.welcomeTitleTop));
      },
      Rect.fromLTWH(
        _gutter,
        lay.welcomeTitleTop,
        w - 2 * _gutter,
        lay.welcomeTitle.height,
      ),
    );
    _welcomeItem(
      canvas,
      lay,
      t,
      1,
      () {
        lay.welcomeBody.paint(canvas, Offset(_gutter, lay.welcomeBodyTop));
      },
      Rect.fromLTWH(
        _gutter,
        lay.welcomeBodyTop,
        w - 2 * _gutter,
        lay.welcomeBody.height,
      ),
    );
    _welcomeItem(canvas, lay, t, 2, () {
      _button(canvas, lay.primary, press(1), .96, reduced, true);
    }, lay.primary);
    _welcomeItem(canvas, lay, t, 3, () {
      _button(canvas, lay.secondary, press(2), .98, reduced, false);
    }, lay.secondary);
  }

  static void _welcomeItem(
    Canvas canvas,
    SpinToLogoLayout lay,
    double t,
    int j,
    void Function() draw,
    Rect bounds,
  ) {
    final k = _M.welcomeItem(t, j);
    if (k <= .004) return;
    canvas
      ..save()
      ..translate(0, (1 - k) * 18);
    paintGroup(canvas, bounds.inflate(12), k, draw);
    canvas.restore();
  }

  static void _button(
    Canvas canvas,
    Rect r,
    double pressed,
    double scale,
    bool reduced,
    bool filled,
  ) {
    final s = reduced ? 1.0 : 1 - (1 - scale) * pressed;
    final alpha = reduced && pressed > .5 ? .72 : 1.0;
    paintAbout(canvas, r.center, () {
      if (filled) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
          _paint..color = rgb(_M.ink, alpha),
        );
      }
      final label = textPainter(
        filled ? 'Get started' : 'I already have an account',
        typeStyle(
          17,
          rgb(filled ? _M.paperTop : _M.ink, alpha),
          weight: FontWeight.w600,
        ),
      );
      label.paint(canvas, r.center - Offset(label.width / 2, label.height / 2));
    }, scale: s);
  }
}
