import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';
import 'theme.dart';

typedef _T = PwbTheme;
typedef _M = PwbMotion;

const _dir = 'lib/blocks/dashboards/paddock_widget_bento';

/// The two bundled pictures (stats stack, banner photo), loaded once.
abstract final class PaddockWidgetBentoResources {
  static ui.Image? stats, banner;
  static ui.FragmentProgram? goo;
  static Future<void>? _loading;
  static bool get ready => stats != null && banner != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    stats = await _image('stats-stack.png');
    banner = await _image('banner-photo.jpg');
    goo = await ui.FragmentProgram.fromAsset('$_dir/paddock_goo.frag');
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}

/// Everything the painter reads for one frame; the State fills it in its tick.
class PwbLook {
  final frame = PwbFrame();
  final peel = PwbPeel();

  /// Seconds into the pit stop, -1 when none runs.
  double pit = -1;

  /// Time the unheld cards jiggle by.
  double jiggleTime = 0;
  bool reduced = false;
  bool guideVisible = true;
  bool editing = false;

  /// Press scale of each pit tile (the bento's buttons), 1 at rest.
  final press = Float64List(PwbTile.count)..fillRange(0, PwbTile.count, 1);
  double donePress = 1;
  List<String> pinned = const [];
}

/// The home feed's bento, drawn on the 402-point reference grid scaled to the width.
class PwbScenePainter extends CustomPainter {
  PwbScenePainter(this.look, Listenable repaint) : super(repaint: repaint);

  final PwbLook look;
  final _pose = PwbPose();
  final _tail = PwbPose();
  final _fill = Paint()..isAntiAlias = true;
  final _layer = Paint();
  final _shadow = Paint();
  final _gooPaint = Paint();
  ui.FragmentShader? _gooShader;
  Map<int, ui.Picture>? _faces;
  int _facesKey = 0;

  static final _gooFilter = ui.ImageFilter.compose(
    outer: const ColorFilter.matrix(<double>[
      1, 0, 0, 0, 0, //
      0, 1, 0, 0, 0, //
      0, 0, 1, 0, 0, //
      0, 0, 0, _M.gooGain, -_M.gooBias * 255,
    ]),
    inner: ui.ImageFilter.blur(
      sigmaX: _M.gooBlur,
      sigmaY: _M.gooBlur,
      tileMode: TileMode.decal,
    ),
  );
  static final _shadowBlur = ui.ImageFilter.blur(
    sigmaX: _M.shadowBlur,
    sigmaY: _M.shadowBlur,
  );

  /// Drops the recorded tile faces (fonts or images arrived).
  void invalidate() {
    final faces = _faces;
    _faces = null;
    if (faces != null) {
      for (final p in faces.values) {
        p.dispose();
      }
    }
  }

  void dispose() {
    invalidate();
    _gooShader?.dispose();
    _gooShader = null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / _T.referenceWidth;
    final key = Object.hash(PaddockWidgetBentoResources.ready, _textEpoch);
    if (_faces == null || key != _facesKey) {
      invalidate();
      _faces = _recordFaces();
      _facesKey = key;
    }
    canvas
      ..save()
      ..scale(s);
    _trails(canvas);
    _tiles(canvas);
    if (look.frame.handles > .01) _goo(canvas);
    _quickCards(canvas);
    if (look.editing) _done(canvas, s);
    _pinned(canvas, s);
    canvas.restore();
  }

  // MARK: faces (static, recorded once)

  static int _textEpoch = 0;

  /// Call when system or block fonts change.
  static void fontsChanged() => _textEpoch++;

  Map<int, ui.Picture> _recordFaces() {
    ui.Picture rec(void Function(Canvas c) draw) {
      final r = ui.PictureRecorder();
      draw(Canvas(r));
      return r.endRecording();
    }

    return {
      PwbTile.violet: rec((c) => _quickFace(c, PwbCard.laps)),
      PwbTile.orange: rec((c) => _quickFace(c, PwbCard.reflex)),
      PwbTile.yellow: rec((c) => _quickFace(c, PwbCard.homeCards)),
      PwbTile.pitcast: rec(_pitcastFace),
      PwbTile.stats: rec(_statsFace),
      PwbTile.glossary: rec((c) => _actionFace(c, PwbTile.glossary)),
      PwbTile.education: rec((c) => _actionFace(c, PwbTile.education)),
      PwbTile.hero: rec(_sealFace),
      PwbTile.guide: rec(_guideFace),
      PwbTile.banner: rec(_bannerFace),
      100: rec(_chipFace),
    };
  }

  static void _line(
    Canvas c,
    String text,
    double x,
    double baseline,
    String family,
    double size,
    Color color, {
    double tracking = 0,
  }) => paintBaseline(
    c,
    textPainter(text, pwbStyle(family, size, color, tracking: tracking)),
    x,
    baseline,
  );

  static void _tileLabel(
    Canvas c,
    String eyebrow,
    String title,
    double x,
    Color color,
  ) {
    _line(
      c,
      eyebrow,
      x,
      _T.eyebrowBase,
      PwbFont.semibold,
      _T.eyebrow,
      color,
      tracking: _T.eyebrowTracking,
    );
    _line(
      c,
      title,
      x,
      _T.titleBase,
      PwbFont.bold,
      _T.tileTitle,
      color,
      tracking: _T.tileTitleTracking,
    );
  }

  static void _centered(
    Canvas c,
    String text,
    Offset center,
    String family,
    double size,
    Color color,
    double tracking,
  ) {
    final p = textPainter(
      text,
      pwbStyle(family, size, color, tracking: tracking),
    );
    p.paint(c, center - Offset((p.width - tracking) / 2, p.height / 2));
  }

  void _quickFace(Canvas c, int id) {
    const q = _T.quick, mid = 31.0;
    switch (id) {
      case PwbCard.laps:
        final badge = Rect.fromCenter(
          center: const Offset(_T.badgeCenterX, mid),
          width: _T.badgeWidth,
          height: _T.badgeHeight,
        ).deflate(_T.badgeStroke / 2);
        c.drawRRect(
          RRect.fromRectAndRadius(badge, Radius.circular(badge.height / 2)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = _T.badgeStroke
            ..color = const Color(0xFFFFFFFF),
        );
        _centered(
          c,
          'TN',
          const Offset(_T.badgeCenterX, mid),
          PwbFont.black,
          _T.badge,
          const Color(0xFFFFFFFF),
          -.4,
        );
        const white = Color(0xFFFFFFFF);
        _line(
          c,
          'every lap',
          _T.violetX,
          _T.violetBase[0],
          PwbFont.extraBold,
          _T.violetSize,
          white,
          tracking: _T.violetTracking,
        );
        _line(
          c,
          'counts',
          _T.violetX,
          _T.violetBase[1],
          PwbFont.extraBold,
          _T.violetSize,
          white,
          tracking: _T.violetTracking,
        );
      case PwbCard.reflex:
        _tileLabel(
          c,
          'Race day',
          'Reflex test',
          _T.tileInset,
          const Color(0xFFFFFFFF),
        );
      default:
        drawPwbIcon(
          c,
          PwbIcon.grid2x2,
          const Offset(_T.tileMarkCenter, mid),
          _T.cardIcon,
          const Color(0xFF000000),
        );
        _tileLabel(
          c,
          'custom',
          'home cards',
          _T.tileTextAfterMark,
          const Color(0xFF000000),
        );
    }
    assert(q.height == 62);
  }

  void _chipFace(Canvas c) {
    final x = _T.quick.width - _T.chipTrailing - _T.chipWidth;
    final r = Rect.fromLTWH(
      x,
      31 - _T.chipHeight / 2,
      _T.chipWidth,
      _T.chipHeight,
    );
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(r, const Radius.circular(_T.rChip)),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    drawPwbIcon(
      c,
      PwbIcon.gameController,
      r.center,
      _T.chipIcon * 1.15,
      _T.orange,
    );
  }

  void _pitcastFace(Canvas c) {
    const inset = _T.pitcastInset;
    final mic = Rect.fromLTWH(inset, inset, _T.mic, _T.mic);
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(mic, const Radius.circular(_T.rMic)),
      Paint()..color = _T.orange,
    );
    drawPwbIcon(c, PwbIcon.mic, mic.center, _T.pitcastIcon * 1.05, _T.micInk);
    final ax = _T.pitcast.width - _T.pitcastArrowInset - _T.arrow;
    final arrowCenter = Offset(
      ax + _T.arrow / 2,
      _T.pitcastArrowInset + _T.arrow / 2,
    );
    c.drawCircle(
      arrowCenter,
      _T.arrow / 2,
      Paint()..color = const Color(0xFF000000),
    );
    drawPwbIcon(
      c,
      PwbIcon.arrowUpRight,
      arrowCenter,
      _T.pitcastArrow * 1.1,
      const Color(0xFFFFFFFF),
      weight: 1.2,
    );
    const black = Color(0xFF000000);
    final pit = textPainter(
      'pit',
      pwbStyle(PwbFont.black, _T.pitcastTitleSize, black, tracking: -.6),
    );
    paintBaseline(c, pit, inset, _T.pitcastTitle);
    paintBaseline(
      c,
      textPainter(
        'cast',
        const TextStyle(
          fontFamily: '.AppleSystemUIFontSerif',
          fontFamilyFallback: ['New York', 'Georgia', 'serif'],
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
          fontSize: _T.pitcastTitleSize,
          letterSpacing: -.8,
          color: black,
        ),
      ),
      inset + pit.width,
      _T.pitcastTitle,
    );
    _line(
      c,
      'Every Friday at 6pm',
      inset,
      _T.pitcastSubtitle,
      PwbFont.medium,
      _T.pitcastSubtitleSize,
      black,
    );
    _line(
      c,
      'Alex Vale / Sam Ives',
      inset,
      _T.pitcastNames,
      PwbFont.medium,
      _T.pitcastNamesSize,
      black.withValues(alpha: _T.pitcastNamesAlpha),
    );
    const icons = [
      PwbIcon.headphonesCircle,
      PwbIcon.playRectangle,
      PwbIcon.antenna,
    ];
    for (var i = 0; i < 3; i++) {
      drawPwbIcon(
        c,
        icons[i],
        Offset(_T.glyphX[i], _T.glyphRow),
        _T.glyph * 1.05,
        black,
        hole: _T.cream,
      );
    }
  }

  void _statsFace(Canvas c) {
    const r = _T.stats;
    final box = Rect.fromLTWH(0, 0, r.width, r.height);
    c.drawRect(
      box,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(.12 * r.width, .85 * r.height),
          Offset(r.width, .15 * r.height),
          [_T.statsGlow, _T.statsShade],
        ),
    );
    final image = PaddockWidgetBentoResources.stats;
    if (image != null) {
      final src = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      final k = math.min(
        _T.statsArt.width / src.width,
        _T.statsArt.height / src.height,
      );
      final dst = Rect.fromCenter(
        center: _T.statsArt.center,
        width: src.width * k,
        height: src.height * k,
      );
      c.drawImageRect(
        image,
        src,
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    drawPwbIcon(
      c,
      PwbIcon.docText,
      _T.statsIcon.center,
      _T.statsIconSize,
      const Color(0xFFFFFFFF),
    );
    const white = Color(0xFFFFFFFF);
    _line(
      c,
      'Turn Nine',
      _T.statsTextX,
      _T.statsEyebrow,
      PwbFont.bold,
      _T.statsEyebrowSize,
      white,
    );
    _line(
      c,
      'Stats',
      _T.statsTextX,
      _T.statsWord,
      PwbFont.bold,
      _T.statsWordSize,
      white,
    );
    _line(
      c,
      'Stats, records & stories',
      _T.statsCaptionX,
      _T.caption[0],
      PwbFont.medium,
      _T.captionSize,
      white,
    );
    _line(
      c,
      'from Turn Nine',
      _T.statsCaptionX,
      _T.caption[1],
      PwbFont.medium,
      _T.captionSize,
      white,
    );
  }

  void _actionFace(Canvas c, int tile) {
    final education = tile == PwbTile.education;
    drawPwbIcon(
      c,
      education ? PwbIcon.circleLeftHalf : PwbIcon.booksVertical,
      const Offset(_T.tileMarkCenter, 31),
      _T.tileIcon,
      education ? _T.creamInk : const Color(0xFF000000),
    );
    _tileLabel(
      c,
      'Turn Nine',
      education ? 'Education' : 'Glossary',
      _T.tileTextAfterMark,
      education ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
    );
  }

  void _sealFace(Canvas c) {
    const center = Offset(_T.sealCenterX, _T.sealCenterY);
    c.drawCircle(
      center,
      _T.sealSize / 2,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    c.drawCircle(
      center,
      _T.sealSize / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _T.sealStroke,
    );
    _centered(c, 'TN', center, PwbFont.black, _T.heroSeal, _T.red, -.4);
  }

  void _guideFace(Canvas c) {
    const black = Color(0xFF000000);
    _line(
      c,
      _T.guideTitleText,
      _T.guideInset,
      _T.guideTitle,
      PwbFont.extraBold,
      _T.guideTitleSize,
      black,
    );
    _line(
      c,
      _T.guideHelperText[0],
      _T.guideInset,
      _T.guideHelper[0],
      PwbFont.medium,
      _T.guideHelperSize,
      black,
    );
    _line(
      c,
      _T.guideHelperText[1],
      _T.guideInset,
      _T.guideHelper[1],
      PwbFont.medium,
      _T.guideHelperSize,
      black,
    );
    final center = Offset(
      _T.guide.width - _T.guideCloseInset - _T.closeSize / 2,
      _T.closeCenterY,
    );
    c.drawCircle(center, _T.closeSize / 2, Paint()..color = _T.closeFill);
    drawPwbIcon(
      c,
      PwbIcon.xmark,
      center,
      _T.guideClose,
      _T.guideYellow,
      weight: 1.3,
    );
  }

  void _bannerFace(Canvas c) {
    const r = _T.banner;
    final image = PaddockWidgetBentoResources.banner;
    if (image != null) {
      final w = image.width.toDouble(), h = image.height.toDouble();
      final k = math.max(r.width / w, r.height / h);
      final dst = Rect.fromCenter(
        center: Offset(r.width / 2, r.height / 2),
        width: w * k,
        height: h * k,
      );
      c.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, w, h),
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    c.drawRect(
      Rect.fromLTWH(0, 0, r.width, r.height),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, r.height),
          Offset(r.width, 0),
          [_T.bannerShade, _T.bannerGlow, _T.bannerClear],
          const [0, .5, 1],
        ),
    );
    const white = Color(0xFFFFFFFF);
    const width = 382 - 2 * _T.bannerPad;
    final title = textPainter(
      'Your race-day space',
      pwbStyle(PwbFont.extraBold, _T.bannerTitle, white, tracking: -.6),
      width: width,
      maxLines: 2,
    );
    title.paint(c, const Offset(_T.bannerPad, _T.bannerTop));
    textPainter(
      'Build a dashboard that feels like yours.',
      pwbStyle(PwbFont.medium, _T.bannerSubtitle, white),
      width: width,
      maxLines: 2,
    ).paint(
      c,
      Offset(_T.bannerPad, _T.bannerTop + title.height + _T.bannerGap),
    );
  }

  // MARK: per frame

  static const _tileRects = [
    _T.quick,
    _T.quick,
    _T.quick,
    _T.pitcast,
    _T.stats,
    _T.glossary,
    _T.education,
    _T.hero,
    _T.guide,
    _T.banner, //
  ];
  static const _tileRadii = [
    _T.rQuick,
    _T.rQuick,
    _T.rQuick,
    _T.rCard,
    _T.rCard,
    _T.rQuick,
    _T.rQuick,
    _T.rCard,
    _T.rCard,
    _T.rCard,
  ];

  /// The pit stop's smear: behind every tile in flight, its own colour from where it was 64 ms ago.
  void _trails(Canvas canvas) {
    final pit = look.pit;
    if (pit <= 0) return;
    for (var i = 0; i < PwbTile.count; i++) {
      final rect = _tileRects[i];
      final top = i < 3 ? look.frame.cardY[i] : rect.top;
      _M.pitTile(i, pit, _pose);
      final alpha = _M.smearAlpha(_pose.speed);
      if (alpha < .01) continue;
      _M.pitTile(i, pit - _M.ghosts * _M.ghostStep, _tail);
      final k = _pose.x - _tail.x;
      if (k.abs() < .5) continue;
      final left = math.min(_pose.x, _tail.x);
      final right = math.max(_pose.x, _tail.x) + rect.width;
      final y = (_pose.y + _tail.y) / 2;
      final x0 = rect.left + _tail.x + rect.width / 2;
      final color = _T.tileColors[i];
      final shape = Rect.fromLTWH(
        rect.left + left,
        top + y,
        right - left,
        rect.height,
      );
      _fill.shader = ui.Gradient.linear(Offset(x0, 0), Offset(x0 + k, 0), [
        color.withValues(alpha: 0),
        color.withValues(alpha: math.min(1, alpha)),
      ]);
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(shape, Radius.circular(_tileRadii[i])),
        _fill,
      );
      _fill.shader = null;
    }
  }

  void _tiles(Canvas canvas) {
    final faces = _faces!;
    final shake = _M.slapShake(look.peel.slap);
    _tile(canvas, PwbTile.pitcast, _T.cream, faces, clip: false);
    _tile(canvas, PwbTile.stats, null, faces, clip: true);
    _tile(canvas, PwbTile.glossary, _T.green, faces, clip: false);
    _tile(canvas, PwbTile.education, _T.blue, faces, clip: false);
    _tile(canvas, PwbTile.hero, _T.red, faces, clip: false, shake: shake);
    if (look.guideVisible)
      _tile(canvas, PwbTile.guide, _T.guideYellow, faces, clip: false);
    _tile(canvas, PwbTile.banner, null, faces, clip: true);
  }

  void _tile(
    Canvas canvas,
    int index,
    Color? fill,
    Map<int, ui.Picture> faces, {
    required bool clip,
    double shake = 0,
  }) {
    final rect = _tileRects[index];
    _M.pitTile(index, look.pit, _pose);
    final w = rect.width, h = rect.height;
    canvas
      ..save()
      ..translate(
        rect.left + _pose.x + shake + w / 2,
        rect.top + _pose.y + h / 2,
      );
    if (_pose.rotate != 0) canvas.rotate(_pose.rotate * math.pi / 180);
    final press = look.press[index];
    canvas
      ..scale(_pose.sx * press, _pose.sy * press)
      ..translate(-w / 2, -h / 2);
    final shape = RSuperellipse.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(_tileRadii[index]),
    );
    if (clip) canvas.clipRSuperellipse(shape);
    if (fill != null) {
      _fill.color = fill;
      canvas.drawRSuperellipse(shape, _fill);
    }
    if (index == PwbTile.hero) _sticker(canvas);
    canvas.drawPicture(faces[index]!);
    canvas.restore();
  }

  // MARK: sticker

  static final _silhouettePaints = <Color, Paint>{};
  static TextStyle _silhouetteStyle(Color color) =>
      pwbStyle(PwbFont.extraBold, _T.heroGlyph, color).copyWith(
        foreground: _silhouettePaints[color] ??= (Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * _M.border
          ..strokeJoin = StrokeJoin.round
          ..color = color),
        fontFeatures: const [
          ui.FontFeature.disable('kern'),
          ui.FontFeature.disable('liga'),
        ],
      );
  static final _strokeStyles = <Color, TextStyle>{};
  static TextStyle _fillStyle(Color color) =>
      pwbStyle(PwbFont.extraBold, _T.heroGlyph, color).copyWith(
        fontFeatures: const [
          ui.FontFeature.disable('kern'),
          ui.FontFeature.disable('liga'),
        ],
      );

  static void _words(Canvas c, TextStyle first, TextStyle second) {
    paintBaseline(
      c,
      textPainter('exclusive', first),
      _T.heroFirstX,
      _T.heroFirst,
    );
    paintBaseline(
      c,
      textPainter('widgets', second),
      _T.heroSecondX,
      _T.heroSecond,
    );
  }

  static void _letters(Canvas c) =>
      _words(c, _fillStyle(_T.rose), _fillStyle(const Color(0xFFFFFFFF)));

  /// The die-cut outline: the lettering grown by `border` on every side, counters filled.
  static void _silhouette(Canvas c, Color color) {
    final stroke = _strokeStyles[color] ??= _silhouetteStyle(color);
    _words(c, stroke, stroke);
    final fill = _fillStyle(color);
    _words(c, fill, fill);
  }

  static void _clipHalf(
    Canvas c,
    double mx,
    double my,
    double ux,
    double uy,
    double side,
  ) {
    final angle = math.atan2(side * uy, side * ux);
    c
      ..translate(mx, my)
      ..rotate(angle)
      ..clipRect(const Rect.fromLTWH(0, -4000, 4000, 8000))
      ..rotate(-angle)
      ..translate(-mx, -my);
  }

  final _reflect = Float64List(16);

  void _reflectAcross(Canvas c, double mx, double my, double ux, double uy) {
    final dot = ux * mx + uy * my;
    _reflect
      ..fillRange(0, 16, 0)
      ..[0] = 1 - 2 * ux * ux
      ..[1] = -2 * ux * uy
      ..[4] = -2 * ux * uy
      ..[5] = 1 - 2 * uy * uy
      ..[10] = 1
      ..[12] = 2 * ux * dot
      ..[13] = 2 * uy * dot
      ..[15] = 1;
    c.transform(_reflect);
  }

  static const _letterBounds = Rect.fromLTWH(-40, -40, 470, 220);

  void _sticker(Canvas canvas) {
    final peel = look.peel;
    final press = _M.slapPress_(peel.slap);
    const cx = 382 / 2, cy = 128 / 2;
    canvas
      ..save()
      ..translate(cx, cy)
      ..scale(press)
      ..translate(-cx, -cy);
    if (peel.distance < .5) {
      _letters(canvas);
    } else {
      final rad = peel.angle * math.pi / 180;
      final ux = math.cos(rad), uy = math.sin(rad);
      final mx = _M.cornerX + ux * peel.distance / 2;
      final my = _M.cornerY + uy * peel.distance / 2;
      // The part still stuck down: the card's red, printed with the letters.
      canvas.save();
      _clipHalf(canvas, mx, my, ux, uy, 1);
      _silhouette(canvas, _T.red);
      _letters(canvas);
      canvas.restore();
      // Glue left where the flap came away.
      canvas.save();
      _clipHalf(canvas, mx, my, ux, uy, -1);
      _silhouette(canvas, _T.glueGhost);
      canvas.restore();
      // The flap's shadow on the card, a little further along the pull and down.
      const o = _M.shadowOffset;
      canvas
        ..save()
        ..translate(ux * o, o / 2 + uy * o);
      _reflectAcross(canvas, mx, my, ux, uy);
      _clipHalf(canvas, mx, my, ux, uy, -1);
      _shadow.imageFilter = _shadowBlur;
      canvas.saveLayer(_letterBounds, _shadow);
      _silhouette(canvas, _T.stickerShadow);
      canvas
        ..restore()
        ..restore();
      // The flap: the sticker seen from the back (plain paper), darker at the bend.
      canvas.save();
      _reflectAcross(canvas, mx, my, ux, uy);
      _clipHalf(canvas, mx, my, ux, uy, -1);
      canvas.saveLayer(_letterBounds, _layer);
      _silhouette(canvas, _T.stickerBack);
      canvas
        ..save()
        ..translate(mx, my)
        ..rotate(math.atan2(-uy, -ux))
        ..scale(_M.foldShade, 1);
      _fill
        ..shader = _foldGradient
        ..blendMode = BlendMode.srcATop;
      canvas.drawRect(const Rect.fromLTWH(-1, -4000, 1e4, 8000), _fill);
      _fill
        ..shader = null
        ..blendMode = BlendMode.srcOver;
      canvas
        ..restore()
        ..restore()
        ..restore();
    }
    canvas.restore();
    final lines = _M.slapLines(peel.slap);
    if (lines >= 0) {
      const ox = _M.cornerX - 8, oy = _M.cornerY - 30;
      _line3
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFFFFF).withValues(alpha: clamp01(1 - lines));
      for (var i = 0; i < _M.lines; i++) {
        final a = (-100 + i * 120 / (_M.lines - 1)) * math.pi / 180;
        final inner = _M.lineInner + _M.lineReach * lines;
        final outer = inner + _M.lineLength * (1 - lines);
        canvas.drawLine(
          Offset(ox + math.cos(a) * inner, oy + math.sin(a) * inner),
          Offset(ox + math.cos(a) * outer, oy + math.sin(a) * outer),
          _line3,
        );
      }
    }
  }

  final _line3 = Paint()..style = PaintingStyle.stroke;
  static final _foldGradient = ui.Gradient.linear(
    Offset.zero,
    const Offset(1, 0),
    [_T.stickerFold, _T.stickerFold.withValues(alpha: 0)],
  );

  // MARK: goo and quick cards

  void _goo(Canvas canvas) {
    final f = look.frame;
    const pad = _M.gooPad, q = _T.quick;
    final bounds = Rect.fromLTWH(
      q.left - pad,
      _M.slotY[0] - pad,
      q.width + 2 * pad,
      _M.slotY[2] - _M.slotY[0] + q.height + 2 * pad,
    );
    final program = PaddockWidgetBentoResources.goo;
    if (program != null) {
      // The Metal colorEffect over a blurred layer, with the blur in closed form: a sharp edge at any scale.
      final shader = _gooShader ??= program.fragmentShader();
      var i = 0;
      for (var id = 0; id < 3; id++) {
        final held = f.selected == id;
        final rotation = held
            ? f.rotation
            : _M.jiggle(id, look.jiggleTime, f.handles);
        shader
          ..setFloat(i++, q.left + q.width / 2)
          ..setFloat(i++, f.cardY[id] + q.height / 2)
          ..setFloat(i++, rotation * math.pi / 180)
          ..setFloat(i++, held ? f.selectedScale : 1);
      }
      shader
        ..setFloat(i++, math.min(1, f.handles))
        ..setFloat(i++, _M.gooBlur)
        ..setFloat(i++, _M.gooGain)
        ..setFloat(i++, _M.gooBias);
      _gooPaint
        ..imageFilter = null
        ..shader = shader;
      canvas.drawRect(bounds, _gooPaint);
      _gooPaint.shader = null;
      return;
    }
    _gooPaint
      ..imageFilter = _gooFilter
      ..color = const Color(
        0xFFFFFFFF,
      ).withValues(alpha: math.min(1, f.handles));
    canvas.saveLayer(bounds, _gooPaint);
    for (var pass = 0; pass < 2; pass++) {
      for (var id = 0; id < 3; id++) {
        final held = f.selected == id;
        if (held != (pass == 1)) continue;
        final y = f.cardY[id];
        final rotation = held
            ? f.rotation
            : _M.jiggle(id, look.jiggleTime, f.handles);
        final c = Offset(q.left + q.width / 2, y + q.height / 2);
        canvas
          ..save()
          ..translate(c.dx, c.dy)
          ..rotate(rotation * math.pi / 180)
          ..scale(held ? f.selectedScale : 1)
          ..translate(-q.width / 2, -q.height / 2);
        _fill.color = _T.quickColors[id];
        canvas
          ..drawRSuperellipse(
            RSuperellipse.fromRectAndRadius(
              Rect.fromLTWH(0, 0, q.width, q.height),
              const Radius.circular(_T.rQuick),
            ),
            _fill,
          )
          ..restore();
      }
    }
    canvas.restore();
  }

  void _quickCards(Canvas canvas) {
    final f = look.frame;
    for (var pass = 0; pass < 2; pass++) {
      for (var id = 0; id < 3; id++) {
        final selected = f.selected == id;
        if (selected != (pass == 1)) continue;
        _quickCard(canvas, id, selected);
      }
    }
  }

  void _quickCard(Canvas canvas, int id, bool selected) {
    final f = look.frame;
    const q = _T.quick;
    _M.pitTile(id, look.pit, _pose);
    final lean = selected
        ? f.rotation
        : (look.reduced ? 0.0 : _M.jiggle(id, look.jiggleTime, f.handles));
    final top = f.cardY[id];
    final opacity = f.cardOpacity[id];
    final w = q.width, h = q.height;
    final bounds = Rect.fromLTWH(
      q.left + _pose.x - 20,
      top + _pose.y - 20,
      w + 40,
      h + 40,
    );
    paintGroup(canvas, bounds, opacity, () {
      canvas
        ..save()
        ..translate(q.left + _pose.x + w / 2, top + _pose.y + h / 2)
        ..rotate((_pose.rotate + lean) * math.pi / 180)
        ..scale(selected ? f.selectedScale : 1)
        ..scale(_pose.sx, _pose.sy)
        ..translate(-w / 2, -h / 2);
      final shape = RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, h),
        const Radius.circular(_T.rQuick),
      );
      if (selected) {
        _shadow
          ..imageFilter = null
          ..color = const Color(0xFF000000).withValues(alpha: .28)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            math.max(.1, f.shadowRadius / 2),
          );
        canvas
          ..save()
          ..translate(0, 4)
          ..drawRSuperellipse(shape, _shadow)
          ..restore();
        _shadow
          ..maskFilter = null
          ..color = const Color(0xFFFFFFFF);
      }
      _fill.color = _T.quickColors[id];
      canvas
        ..drawRSuperellipse(shape, _fill)
        ..drawPicture(_faces![id]!);
      final handles = f.handles;
      if (id == PwbCard.reflex && handles < .999) {
        paintGroup(
          canvas,
          const Rect.fromLTWH(130, 10, 50, 42),
          1 - handles,
          () => canvas.drawPicture(_faces![100]!),
        );
      }
      if (handles > .001) {
        final ink = id == PwbCard.homeCards ? _T.ink55Black : _T.ink75White;
        drawPwbIcon(
          canvas,
          PwbIcon.lines3,
          Offset(q.width - _T.handleTrailing - _T.handle / 2, h / 2),
          _T.handle,
          ink.withValues(alpha: ink.a * handles),
          weight: 1.25,
        );
      }
      canvas.restore();
    });
  }

  void _done(Canvas canvas, double s) {
    final h = _T.doneHeight / s;
    final r = Rect.fromCenter(
      center: const Offset(_T.doneCenterX, _T.doneCenterY),
      width: _T.doneWidth,
      height: h,
    );
    paintAbout(canvas, r.center, scale: look.donePress, () {
      _fill.color = const Color(0xFFFFFFFF);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(h / 2)),
        _fill,
      );
      final p = textPainter(
        'Done',
        typeStyle(
          _T.doneSize,
          const Color(0xFF000000),
          weight: FontWeight.bold,
        ),
      );
      p.paint(canvas, r.center - Offset(p.width / 2, p.height / 2));
    });
  }

  void _pinned(Canvas canvas, double s) {
    final pinned = look.pinned;
    if (pinned.isEmpty) return;
    final body = _T.body / s;
    for (var i = 0; i < pinned.length; i++) {
      final r = Rect.fromLTWH(
        _T.screenInset,
        _T.pinnedTop + i * (_T.pinnedHeight + _T.pinnedGap),
        _T.hero.width,
        _T.pinnedHeight,
      );
      _fill.color = _T.panel10;
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(r, const Radius.circular(_T.rPinned)),
        _fill,
      );
      final icon = pinned[i] == 'Lap count'
          ? PwbIcon.walk
          : pinned[i] == 'Race weekend'
          ? PwbIcon.calendar
          : PwbIcon.route;
      final x = r.left + _T.pinnedInset;
      drawPwbIcon(
        canvas,
        icon,
        Offset(x + body * .55, r.center.dy),
        body,
        const Color(0xFFFFFFFF),
      );
      final name = textPainter(
        pinned[i],
        typeStyle(body, const Color(0xFFFFFFFF), weight: FontWeight.bold),
      );
      name.paint(
        canvas,
        Offset(x + body * 1.1 + 8 / s, r.center.dy - name.height / 2),
      );
      final tag = textPainter('Pinned', typeStyle(body, _T.pinnedLabel));
      tag.paint(
        canvas,
        Offset(
          r.right - _T.pinnedInset - tag.width,
          r.center.dy - tag.height / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(PwbScenePainter old) => old.look != look;
}
