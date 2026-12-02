import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _G = PrismaticGeometry;

const _dir = 'lib/blocks/cards/prismatic_game_profile';
const pgIconFamily = 'PrismaticGameProfilemci';
const pgRounded = 'Arial Rounded MT Bold';

/// Shaders, the eleven pictures and the three sunburst plates, loaded once.
abstract final class PrismaticResources {
  static ui.FragmentProgram? card, badge, caustic;
  static final images = <String, ui.Image>{};
  static final plates = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready =>
      card != null &&
      badge != null &&
      caustic != null &&
      images.length == _names.length &&
      plates.length == 3;

  static const _names = [
    'avatar',
    'landscape',
    'crown',
    'shield',
    'diamond',
    'game',
    'ruby',
    'coin',
    'stats-level',
    'stats-games',
    'stats-time',
  ];

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    card = await ui.FragmentProgram.fromAsset('$_dir/prismatic_card.frag');
    badge = await ui.FragmentProgram.fromAsset('$_dir/prismatic_badge.frag');
    caustic = await ui.FragmentProgram.fromAsset(
      '$_dir/prismatic_caustic.frag',
    );
    for (final name in _names) {
      final data = await rootBundle.load('$_dir/assets/$name.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[name] = (await codec.getNextFrame()).image;
      codec.dispose();
    }
    const palette = [
      [0xB766F7, 0xC780FA],
      [0xFFCA4C, 0xFFD866],
      [0xD5E43B, 0xE3EC67],
    ];
    for (var i = 0; i < 3; i++) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(3);
      final paint = Paint();
      for (var n = 0; n < 52; n++) {
        final a = n * 2 * math.pi / 52;
        paint.color = rgb(palette[i][n % 2]);
        canvas.drawArc(
          const Rect.fromLTWH(0, 0, 158, 158),
          a,
          2 * math.pi / 52 + .004,
          true,
          paint,
        );
      }
      final picture = recorder.endRecording();
      plates.add(await picture.toImage(474, 474));
      picture.dispose();
    }
  }
}

/// MaterialCommunityIcons code points the Swift build uses.
const pgGlyphs = <String, int>{
  'cog': 0xF0493,
  'account-plus': 0xF0014,
  'chart-donut': 0xF07AF,
  'chevron-left': 0xF0141,
  'chevron-right': 0xF0142,
  'play': 0xF040A,
  'home': 0xF02DC,
  'account': 0xF0004,
  'gamepad-variant': 0xF0297,
  'cart': 0xF0110,
  'chevron-down': 0xF0140,
  'close': 0xF0156,
  'thumb-up': 0xF0513,
};

String pgGlyph(String name) => String.fromCharCode(pgGlyphs[name]!);

/// The source layout and the card's identity layout for one text scale and caption
/// (PrismaticGameProfileStage.layoutSource).
class PrismaticLayout {
  PrismaticLayout(this.fs, this.caption) {
    nameStyle = _style(
      32,
      38,
      FontWeight.w900,
      0x071E2C,
      rounded: true,
      kern: -.7,
    );
    handleStyle = _style(13, 18, FontWeight.w600, 0x5C6A75);
    captionStyle = _style(13, 17, FontWeight.w600, 0x5C6A75);
    scoreStyle = _style(20, 26, FontWeight.w800, 0x071F2B);
    sectionStyle = _style(
      20,
      24,
      FontWeight.w800,
      0x092D3D,
      rounded: true,
      kern: -.55,
    );
    rubyStyle = _style(
      19,
      24,
      FontWeight.w800,
      0xD72D7A,
      rounded: true,
      kern: -.5,
    );
    coinStyle = _style(
      19,
      24,
      FontWeight.w800,
      0xA96B00,
      rounded: true,
      kern: -.5,
    );
    gameStyle = _style(
      16,
      24,
      FontWeight.w800,
      0x092D3D,
      rounded: true,
      kern: -.3,
    );
    metaStyle = _style(12, 16, FontWeight.w600, 0x7C96A4);
    titleStyle = _style(14, 18, FontWeight.w900, 0x111C42);
    subtitleStyle = _style(12, 18, FontWeight.w600, 0x8B718C);
    statsButtonStyle = typeStyle(
      13 * fs,
      rgb(0xFFFFFF),
      weight: FontWeight.bold,
      family: pgRounded,
    );
    playStyle = typeStyle(14 * fs, rgb(0xFFFFFF), weight: FontWeight.bold);
    backStyle = typeStyle(15 * fs, rgb(0xFFFFFF), weight: FontWeight.bold);

    final balanceWidth = math.max(
      textPainter('72,498', rubyStyle).width,
      textPainter('15,380', coinStyle).width,
    );
    source = _G.source(fs, {'balanceWidth': balanceWidth});
    PgGlyph glyph(String text, TextStyle style, double height) =>
        PgGlyph(textPainter(text, style).width, height * fs, 0, 0, 1);
    final n = glyph('Everen', nameStyle, 38),
        h = glyph('@evanoff92', handleStyle, 18);
    final c = glyph(caption, captionStyle, 17),
        s = glyph('1.500', scoreStyle, 26);
    final scoreScale = math.max(
      1.0,
      math.min(2.0, 180 / math.max(1.0, s.width)),
    );
    final scoreDefaultTop = math.max(578.0, 555 + c.height * 1.15 + 4);
    final shift = math.max(0.0, scoreDefaultTop + s.height * scoreScale - 657);
    final skillsTop = 555 - shift, scoreTop = scoreDefaultTop - shift;
    final handleTop = math.min(
      math.max(486.0, 449 + n.height * 1.1 + 4),
      skillsTop - h.height * 1.08 - 12,
    );
    final nameTop = math.min(449.0, handleTop - n.height * 1.1 - 4);
    final headingTop = 109 - 8 * _G.clamp(fs - 1),
        portraitTop = math.max(163.0, headingTop + 36 * fs + 14);
    final portraitHeight = math.max(140.0, nameTop - 16 - portraitTop),
        avatarScale = (portraitHeight - 15.8) / 124;
    identity = PgIdentity()
      ..headingTop = headingTop
      ..portraitTop = portraitTop
      ..portraitHeight = portraitHeight
      ..avatarScale = avatarScale
      ..avatarY = portraitTop + portraitHeight / 2 + 2.05 - avatarScale;
    n
      ..x = 64.5 + n.width * 1.1 / 2
      ..y = nameTop + n.height * 1.1 / 2
      ..scale = 1.1;
    h
      ..x = 64.5 + h.width * 1.08 / 2
      ..y = handleTop + h.height * 1.08 / 2
      ..scale = 1.08;
    c
      ..x = 64.5 + c.width * 1.15 / 2
      ..y = skillsTop + c.height * 1.15 / 2
      ..scale = 1.15;
    s
      ..x = 64.5 + s.width * scoreScale / 2
      ..y = scoreTop + s.height * scoreScale / 2
      ..scale = scoreScale;
    identity
      ..name = n
      ..handle = h
      ..skills = c
      ..score = s;
    final right = 64.5 + s.width * scoreScale;
    identity.sealScale = math.min(
      1.05,
      math.max(.3, (346.5 - right - 12) / 114),
    );
    identity.sealX = math.min(
      346.5 - 57 * identity.sealScale,
      math.max(286.5, right + 12 + 57 * identity.sealScale),
    );
    playWidth = math.max(74.0, (28 * fs + 45).ceilToDouble());
    playHeight = math.max(44.0, ((20 * fs + 24) / 4).ceilToDouble() * 4);
    backWidth = math.min(345.0, 208 + math.max(0.0, fs - 1) * 137);
  }

  final double fs;
  final String caption;
  late final PgSource source;
  late final PgIdentity identity;
  late final TextStyle nameStyle,
      handleStyle,
      captionStyle,
      scoreStyle,
      sectionStyle,
      rubyStyle,
      coinStyle;
  late final TextStyle gameStyle,
      metaStyle,
      titleStyle,
      subtitleStyle,
      statsButtonStyle,
      playStyle,
      backStyle;
  late final double playWidth, playHeight, backWidth;

  /// Game metadata: MCI thumb-up and play glyphs inside the semibold line.
  late final TextPainter metadata = () {
    final icon = TextStyle(
      fontFamily: pgIconFamily,
      fontSize: 12,
      color: rgb(0x7C96A4),
    );
    return TextPainter(
      text: TextSpan(
        style: metaStyle,
        children: [
          TextSpan(text: pgGlyph('thumb-up'), style: icon),
          const TextSpan(text: ' 87%   '),
          TextSpan(text: pgGlyph('play'), style: icon),
          const TextSpan(text: ' 315.6K'),
        ],
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
  }();

  TextStyle _style(
    double size,
    double line,
    FontWeight weight,
    int color, {
    bool rounded = false,
    double kern = 0,
  }) {
    final style = typeStyle(
      size * fs,
      rgb(color),
      weight: weight,
      lineHeight: line * fs,
      kerning: kern * fs,
      family: rounded ? pgRounded : null,
    );
    return rounded
        ? style.copyWith(fontFamilyFallback: [systemFamily(size * fs)])
        : style;
  }

  // Buttons and other hit targets, in canvas points.
  Rect get settings => const Rect.fromLTWH(24, 66, 44, 44);
  Rect get friend => const Rect.fromLTWH(325, 66, 44, 44);
  Rect get statistics => Rect.fromLTWH(
    source.statistics.x,
    source.statistics.y,
    source.statistics.width,
    source.statistics.height,
  );
  Rect get previous => Rect.fromLTWH(56, source.arrowsY, 44, 44);
  Rect get next => Rect.fromLTWH(293, source.arrowsY, 44, 44);
  Rect get play => Rect.fromLTWH(
    369 - playWidth,
    source.game.y + (source.game.height - playHeight) / 2,
    playWidth,
    playHeight,
  );
  Rect tab(int i) => Rect.fromLTWH(
    24 + i * 87.25,
    source.tabs.y + 4,
    83.25,
    source.tabs.height - 8,
  );
  Rect get back => Rect.fromLTWH((393 - backWidth) / 2, 704, backWidth, 48);
  Rect get statsClose => const Rect.fromLTWH(70 + 197, 356, 44, 44);
  Rect get rail => Rect.fromLTWH(0, source.railTop, 393, source.rail.size);
}

/// Pressed-button feedback (scale .97 over 120 ms with the content ease; .78 alpha under reduced motion).
class PgPress {
  String? id;
  double at = -1, from = 1, to = 1;
  bool down = false;
  double value(String key, double now) {
    if (id != key) return 1;
    return _G.mix(from, to, _G.contentEase((now - at) / .12));
  }

  bool moving(double now) => id != null && now - at < .12;
}

/// Everything on the 393 x 852 canvas, in Swift's z order.
class PrismaticScene {
  PrismaticScene() {
    final c = PrismaticResources.card,
        b = PrismaticResources.badge,
        k = PrismaticResources.caustic;
    if (c != null) _card = c.fragmentShader();
    if (b != null) _badge = b.fragmentShader();
    if (k != null) _caustic = k.fragmentShader();
  }

  ui.FragmentShader? _card, _badge, _caustic;
  final _world = Float64List(16);
  final _paint = Paint()..isAntiAlias = true;
  final _imagePaint = Paint()..filterQuality = FilterQuality.medium;

  void dispose() {
    _card?.dispose();
    _badge?.dispose();
    _caustic?.dispose();
  }

  static ui.Image? _img(String name) => PrismaticResources.images[name];

  void _drawImage(
    Canvas canvas,
    String name,
    Rect rect, {
    bool fill = false,
    double alpha = 1,
  }) {
    final image = _img(name);
    if (image == null) return;
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final scale = fill
        ? math.max(rect.width / iw, rect.height / ih)
        : math.min(rect.width / iw, rect.height / ih);
    final w = iw * scale, h = ih * scale;
    final dst = Rect.fromLTWH(
      rect.center.dx - w / 2,
      rect.center.dy - h / 2,
      w,
      h,
    );
    _imagePaint.color = Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1));
    if (fill) {
      canvas.save();
      canvas.clipRect(rect);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, iw, ih),
        dst,
        _imagePaint,
      );
      canvas.restore();
    } else {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, iw, ih),
        dst,
        _imagePaint,
      );
    }
  }

  void _icon(Canvas canvas, String name, double size, Color color, Rect box) {
    final p = textPainter(
      pgGlyph(name),
      TextStyle(
        fontFamily: pgIconFamily,
        fontSize: size,
        color: color,
        height: 1,
      ),
    );
    p.paint(
      canvas,
      Offset(box.center.dx - p.width / 2, box.center.dy - p.height / 2),
    );
  }

  /// A UILabel: text vertically centred in [rect]; [align] 0 left, .5 centre.
  void _label(
    Canvas canvas,
    String text,
    TextStyle style,
    Rect rect, {
    double align = 0,
  }) {
    final p = textPainter(text, style);
    p.paint(
      canvas,
      Offset(
        rect.left + (rect.width - p.width) * align,
        rect.center.dy - p.height / 2,
      ),
    );
  }

  void _shadow(
    Canvas canvas,
    RRect shape,
    int color,
    double opacity,
    double radius,
    Offset offset,
  ) {
    _paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = rgb(color, opacity)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2);
    canvas.drawRRect(shape.shift(offset), _paint);
    _paint.maskFilter = null;
  }

  void _fill(Canvas canvas, RRect shape, Color color) {
    _paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = color;
    canvas.drawRRect(shape, _paint);
  }

  void _stroke(Canvas canvas, RRect shape, Color color, double width) {
    _paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    canvas.drawRRect(shape.deflate(width / 2), _paint);
    _paint.style = PaintingStyle.fill;
  }

  /// A PrismaticGameProfileButton: icon + gap + title centred, pressed scale, disabled alpha.
  void _button(
    Canvas canvas,
    PgPress press,
    double now,
    String id,
    Rect rect, {
    required bool enabled,
    required bool reduced,
    required void Function() background,
    String? icon,
    double iconSize = 24,
    double gap = 0,
    Color iconColor = const Color(0xFFFFFFFF),
    String? title,
    TextStyle? titleStyle,
    double alpha = 1,
  }) {
    final pressed = press.id == id;
    final scale = reduced ? 1.0 : press.value(id, now);
    final a =
        alpha * (enabled ? (pressed && press.down && reduced ? .78 : 1) : .35);
    if (a <= 0) return;
    paintGroup(canvas, rect.inflate(16), a, () {
      paintAbout(canvas, rect.center, () {
        background();
        final tp = title == null ? null : textPainter(title, titleStyle!);
        final width = tp == null ? 0.0 : tp.width, g = tp == null ? 0.0 : gap;
        final total = (icon == null ? 0 : iconSize) + g + width,
            left = rect.left + (rect.width - total) / 2;
        if (icon != null)
          _icon(
            canvas,
            icon,
            iconSize,
            iconColor,
            Rect.fromLTWH(
              left,
              rect.center.dy - iconSize / 2,
              iconSize,
              iconSize,
            ),
          );
        if (tp != null)
          tp.paint(
            canvas,
            Offset(
              left + (icon == null ? 0 : iconSize) + g,
              rect.center.dy - tp.height / 2,
            ),
          );
      }, scale: scale);
    });
  }

  void paint(
    Canvas canvas,
    PrismaticEngine m,
    PrismaticLayout l,
    PgPress press,
  ) {
    if (!PrismaticResources.ready) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 393, 852),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      return;
    }
    final now = m.now, reduced = m.reduced, g = l.source, identity = l.identity;
    final p = m.kind == 1 ? m.progress : 0.0,
        content = m.kind == 1 ? m.content : 0.0;
    final selected = m.selected;

    // Background.
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 393, 852),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    _drawImage(
      canvas,
      'landscape',
      const Rect.fromLTWH(0, 0, 393, 218),
      fill: true,
    );
    _fill(
      canvas,
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, g.whiteTop, 393, 852 - g.whiteTop),
        topLeft: const Radius.circular(32),
        topRight: const Radius.circular(32),
      ),
      rgb(0xFFFFFF),
    );
    for (final (id, rect, icon) in [
      ('settings', l.settings, 'cog'),
      ('friend', l.friend, 'account-plus'),
    ]) {
      _button(
        canvas,
        press,
        now,
        id,
        rect,
        enabled: true,
        reduced: reduced,
        icon: icon,
        background: () {
          final shape = RRect.fromRectAndRadius(
            rect,
            const Radius.circular(22),
          );
          _fill(canvas, shape, rgb(0xFFFFFF, .24));
          _stroke(canvas, shape, rgb(0xFFFFFF, .36), 1);
        },
      );
    }
    _paintBalance(canvas, l);
    _label(
      canvas,
      'Collection',
      l.sectionStyle,
      Rect.fromLTWH(
        g.collection.x,
        g.collection.y,
        g.collection.width,
        g.collection.height,
      ),
    );
    final statsP = m.kind == 2 ? m.progress : 0.0;
    if (statsP <= 0) {
      final rect = l.statistics;
      _button(
        canvas,
        press,
        now,
        'statistics',
        rect,
        enabled: true,
        reduced: reduced,
        icon: 'chart-donut',
        iconSize: 18,
        gap: 8,
        title: 'Statistics',
        titleStyle: l.statsButtonStyle,
        background: () {
          final shape = RRect.fromRectAndRadius(
            rect,
            const Radius.circular(16),
          );
          _shadow(canvas, shape, 0x0CB4E6, .17, 6, const Offset(0, 5));
          _fill(canvas, shape, rgb(0x00BCE9));
        },
      );
    }
    for (final (id, rect, icon, on) in [
      ('previous', l.previous, 'chevron-left', selected > 0),
      ('next', l.next, 'chevron-right', selected < 2),
    ]) {
      _button(
        canvas,
        press,
        now,
        id,
        rect,
        enabled: on,
        reduced: reduced,
        icon: icon,
        iconColor: rgb(0x8BA8B7),
        background: () {
          _fill(
            canvas,
            RRect.fromRectAndRadius(rect, const Radius.circular(22)),
            rgb(0xF0F7FA),
          );
        },
      );
    }
    _fill(
      canvas,
      RRect.fromLTRBR(24, g.separatorY, 369, g.separatorY + 1, Radius.zero),
      rgb(0xE7F0F4),
    );
    _label(
      canvas,
      'Last played',
      l.sectionStyle,
      Rect.fromLTWH(g.last.x, g.last.y, g.last.width, g.last.height),
    );
    final gameImage = Rect.fromLTWH(
      24,
      g.game.y + (g.game.height - 64) / 2,
      64,
      64,
    );
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(gameImage, const Radius.circular(18)),
    );
    _drawImage(canvas, 'game', gameImage);
    canvas.restore();
    final fs = l.fs;
    _label(
      canvas,
      'Neon Run',
      l.gameStyle,
      Rect.fromLTWH(100, g.game.midY - 22 * fs, 260 - l.playWidth, 24 * fs),
    );
    _paintMetadata(
      canvas,
      l,
      Rect.fromLTWH(100, g.game.midY + 6 * fs, 260 - l.playWidth, 16 * fs),
    );
    final playRect = l.play;
    _button(
      canvas,
      press,
      now,
      'play',
      playRect,
      enabled: true,
      reduced: reduced,
      icon: 'play',
      iconSize: 17,
      gap: 4,
      title: 'Play',
      titleStyle: l.playStyle,
      background: () {
        final shape = RRect.fromRectAndRadius(
          playRect,
          const Radius.circular(16),
        );
        _shadow(canvas, shape, 0x00A9E5, .17, 5, const Offset(0, 4));
        _fill(canvas, shape, rgb(0x00BCE9));
      },
    );
    _paintTabs(canvas, l, press, now, reduced);

    // Badges that are not lifted, the dimmer, then the lifted worlds.
    for (var i = 0; i < 3; i++) {
      if (i != selected) _paintBadge(canvas, m, l, i, p);
    }
    if (p > 0)
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 393, 852),
        Paint()..color = rgb(0x161127, .62 * p),
      );
    final worldAlpha = reduced && p > 0 ? content : 1.0;
    _G.matrix(p, m.tiltX, m.tiltY, reduced, _world);
    final surface = _G.surface(p, m.origin, reduced);
    if (p > 0) {
      _inWorld(canvas, () {
        paintGroup(
          canvas,
          const Rect.fromLTWH(-40, -40, 473, 932),
          worldAlpha,
          () => _paintCard(canvas, m, l, surface, p),
        );
      });
    }
    _inWorld(canvas, () {
      paintGroup(
        canvas,
        const Rect.fromLTWH(-200, -200, 793, 1252),
        worldAlpha,
        () => _paintIdentity(canvas, m, l, identity, surface, p, content),
      );
    });
    _paintBadge(canvas, m, l, selected, p);

    // Back to profile.
    if (m.kind == 1 && content > 0) {
      final rect = l.back;
      _button(
        canvas,
        press,
        now,
        'back',
        rect,
        enabled: content >= .999,
        reduced: reduced,
        icon: 'chevron-down',
        iconSize: 22,
        gap: 7,
        title: 'Back to profile',
        titleStyle: l.backStyle,
        alpha: content,
        background: () {
          final shape = RRect.fromRectAndRadius(
            rect,
            const Radius.circular(24),
          );
          _paint
            ..style = PaintingStyle.fill
            ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
              rgb(0x2DC5EE),
              rgb(0x0875D4),
            ]);
          canvas.drawRRect(shape, _paint);
          _paint.shader = null;
          _stroke(canvas, shape, rgb(0x8EE5FD), 1);
        },
      );
    }
    _paintStatistics(canvas, m, l, press, now);
  }

  void _inWorld(Canvas canvas, void Function() draw) {
    canvas.save();
    canvas.translate(196.5, 380);
    canvas.transform(_world);
    canvas.translate(-196.5, -380);
    draw();
    canvas.restore();
  }

  void _paintBalance(Canvas canvas, PrismaticLayout l) {
    final g = l.source, b = g.balances, fs = l.fs;
    _fill(
      canvas,
      RRect.fromRectAndRadius(
        Rect.fromLTWH(b.x, b.y, b.width, b.height),
        const Radius.circular(20),
      ),
      rgb(0xF0F7FA),
    );
    for (final (i, image, text, style) in [
      (0, 'ruby', '72,498', l.rubyStyle),
      (1, 'coin', '15,380', l.coinStyle),
    ]) {
      final center = b.x + 86.25 + i * 172.5,
          icon = g.balanceIcon,
          width = textPainter(text, style).width;
      if (g.balanceStacked) {
        _drawImage(
          canvas,
          image,
          Rect.fromLTWH(center - icon / 2, b.y + 8, icon, icon),
        );
        _label(
          canvas,
          text,
          style,
          Rect.fromLTWH(center - width / 2, b.y + 40, width, 24 * fs),
        );
      } else {
        final total = icon + 8 + width;
        _drawImage(
          canvas,
          image,
          Rect.fromLTWH(
            center - total / 2,
            b.y + (b.height - icon) / 2,
            icon,
            icon,
          ),
        );
        _label(
          canvas,
          text,
          style,
          Rect.fromLTWH(
            center - total / 2 + icon + 8,
            b.y + (b.height - 24 * fs) / 2,
            width,
            24 * fs,
          ),
        );
      }
    }
    _fill(
      canvas,
      RRect.fromLTRBR(
        b.x + 172.5,
        b.y + 12,
        b.x + 173.5,
        b.y + b.height - 12,
        Radius.zero,
      ),
      rgb(0xD8E7EE),
    );
  }

  void _paintMetadata(Canvas canvas, PrismaticLayout l, Rect rect) {
    final span = l.metadata;
    span.paint(canvas, Offset(rect.left, rect.center.dy - span.height / 2));
  }

  void _paintTabs(
    Canvas canvas,
    PrismaticLayout l,
    PgPress press,
    double now,
    bool reduced,
  ) {
    final g = l.source, fs = l.fs;
    _fill(
      canvas,
      RRect.fromLTRBR(24, g.tabs.y, 369, g.tabs.y + 1, Radius.zero),
      rgb(0xE7F0F4),
    );
    const items = [
      ('home', 'Home'),
      ('account', 'Profile'),
      ('gamepad-variant', 'Games'),
      ('cart', 'Store'),
    ];
    for (var i = 0; i < 4; i++) {
      final rect = l.tab(i), current = i == 1;
      final groupTop = (g.tabs.height - 8 - (32 + 4 + 16 * fs)) / 2;
      _button(
        canvas,
        press,
        now,
        'tab$i',
        rect,
        enabled: true,
        reduced: reduced,
        background: () {
          final box = Rect.fromLTWH(
            rect.left + 17.625,
            rect.top + groupTop,
            48,
            32,
          );
          if (current)
            _fill(
              canvas,
              RRect.fromRectAndRadius(box, const Radius.circular(12)),
              rgb(0xDCF6FC),
            );
          _icon(
            canvas,
            items[i].$1,
            24,
            rgb(current ? 0x00ABD9 : 0x8BA1AD),
            Rect.fromLTWH(box.left + 12, box.top + 4, 24, 24),
          );
          final style = typeStyle(
            12 * fs,
            rgb(current ? 0x082F43 : 0x8BA1AD),
            weight: FontWeight.bold,
            lineHeight: 16 * fs,
            family: pgRounded,
          );
          _label(
            canvas,
            items[i].$2,
            style,
            Rect.fromLTWH(
              rect.left - 1,
              rect.top + groupTop + 36,
              85.25,
              16 * fs,
            ),
            align: .5,
          );
        },
      );
    }
  }

  void _paintCard(
    Canvas canvas,
    PrismaticEngine m,
    PrismaticLayout l,
    PgRect surface,
    double p,
  ) {
    final shader = _card;
    if (shader == null) return;
    final reduced = m.reduced;
    final avoid = _G.avoidance(p, reduced, l.source, l.identity);
    final tx = _G.clamp(m.tiltX, -6, 6), ty = _G.clamp(m.tiltY, -6, 6);
    final angle =
        (tx * surface.height * .072 + ty * surface.width * .09) /
        (surface.height * .072 + surface.width * .09);
    final engaged = _G.step(angle, .5, 2.5),
        response = engaged * math.exp(-.5 * math.pow((angle - 4.5) / 1.35, 2));
    final values = [
      surface.x, surface.y, surface.width, surface.height, //
      surface.radius, 348 / 590, _G.clamp(p), reduced ? 1 : 0,
      m.tiltX / 6, m.tiltY / 6,
      m.opticalCatch,
      reduced ? 0 : math.max(m.opticalCatch, .75 * response),
      _G.formation(p, reduced).curl,
      avoid.x, avoid.y, avoid.width, avoid.height,
    ];
    for (var i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i].toDouble());
    }
    canvas.save();
    canvas.translate(0, 40);
    _paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = shader;
    canvas.drawRect(const Rect.fromLTWH(0, 0, 393, 690), _paint);
    _paint.shader = null;
    canvas.restore();
  }

  void _paintIdentity(
    Canvas canvas,
    PrismaticEngine m,
    PrismaticLayout l,
    PgIdentity identity,
    PgRect surface,
    double p,
    double content,
  ) {
    final reduced = m.reduced, g = l.source;
    // Portrait island.
    final island = _G.island(p, reduced, g, identity), r = island.width / 284;
    final portraitAlpha =
        (reduced ? (p > 0 ? 1.0 : 0.0) : _G.step(p, .46, .62)) *
        _G.coverage(surface, island);
    if (portraitAlpha > 0) {
      final ph = identity.portraitHeight;
      canvas.save();
      canvas.translate(island.midX, island.midY);
      canvas.scale(r);
      canvas.translate(-142, -ph / 2);
      paintGroup(canvas, Rect.fromLTWH(-2, -2, 288, ph + 4), portraitAlpha, () {
        final shape = RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, 284, ph),
          const Radius.circular(28),
        );
        canvas.save();
        canvas.clipRRect(shape);
        _fill(canvas, shape, rgb(0xA66FC0));
        _drawImage(
          canvas,
          'landscape',
          Rect.fromLTWH(0, 0, 284, ph),
          fill: true,
        );
        canvas.restore();
        _stroke(canvas, shape, rgb(0xD6AFE5), 1.5);
      });
      canvas.restore();
    }
    // Avatar group.
    final a = _G.avatar(p, reduced, g, identity),
        s = a.width / 118,
        ax = a.x + 59 * s,
        ay = a.y + 61 * s;
    final rest = _G.sourcePortraitOpacity(p, reduced), phase = 1 - rest;
    final sourceScale = (g.avatar.size + 6) / 140,
        factor = (g.avatar.size - 8) * 1.08 / (148 * sourceScale);
    canvas.save();
    canvas.translate(ax, ay);
    canvas.scale(s);
    canvas.translate(-70, -70);
    if (rest > 0) {
      _paint
        ..style = PaintingStyle.fill
        ..shader = null
        ..color = rgb(0x60D9EC, rest);
      canvas.drawCircle(const Offset(70, 70), 70, _paint);
      _paint.color = rgb(0xFFFFFF, rest);
      canvas.drawCircle(const Offset(70, 70), 65.5319149, _paint);
    }
    canvas.save();
    final clip = RRect.fromRectAndRadius(
      const Rect.fromLTWH(11, 9, 118, 124),
      Radius.circular(14 + 48 * rest),
    );
    canvas.clipRRect(clip);
    if (rest > 0) _fill(canvas, clip, rgb(0xB68CD6, rest));
    final k = _G.mix(factor, 1, phase);
    const c = Offset(70, 71);
    canvas.translate(c.dx, c.dy + 4 * (1 - phase));
    canvas.scale(k);
    canvas.translate(-c.dx, -c.dy);
    _drawImage(canvas, 'avatar', const Rect.fromLTWH(-4, -7, 148, 156));
    canvas.restore();
    canvas.restore();
    // Name, handle, caption and score: one native label each.
    for (final (key, text, style, minWidth) in [
      ('name', 'Everen', l.nameStyle, 273.0),
      ('handle', '@evanoff92', l.handleStyle, 253.0),
      ('skills', l.caption, l.captionStyle, 253.0),
      ('score', '1.500', l.scoreStyle, 253.0),
    ]) {
      if (key == 'score' && m.selected != 1) continue;
      final pose = _G.identityPose(key, p, reduced, g, identity),
          glyph = identity.glyph(key);
      final w = math.max(minWidth, glyph.width);
      canvas.save();
      canvas.translate(pose.x, pose.y);
      canvas.scale(pose.scale);
      _label(
        canvas,
        text,
        style,
        Rect.fromLTWH(-w / 2, -glyph.height / 2, w, glyph.height),
        align: .5,
      );
      canvas.restore();
    }
    if (content > 0) {
      final fs = l.fs, top = identity.headingTop + 1.5 * (1 - content);
      paintGroup(canvas, Rect.fromLTWH(60, top - 4, 280, 44 * fs), content, () {
        _label(
          canvas,
          'PLAYER CARD',
          l.titleStyle,
          Rect.fromLTWH(64.5, top, 270, 18 * fs),
        );
        _label(
          canvas,
          'Profile preview',
          l.subtitleStyle,
          Rect.fromLTWH(64.5, top + 18 * fs, 270, 18 * fs),
        );
      });
    }
  }

  void _paintBadge(
    Canvas canvas,
    PrismaticEngine m,
    PrismaticLayout l,
    int index,
    double p,
  ) {
    final raw = m.raw, reduced = m.reduced, g = l.source, identity = l.identity;
    final own = index == m.selected, progress = own ? p : 0.0;
    final (sx, sy, sScale) = _G.sealChannels(progress, reduced);
    final source = _G.sourceBadge(raw.rail, index, g), origin = m.origin;
    final x = sy > 0 ? origin.x : source.x,
        y = sy > 0 ? origin.y : source.y,
        size = sy > 0 ? origin.size : source.size;
    final cx = _G.mix(x, identity.sealX, sx),
        cy = _G.mix(y, 587, sy) - _G.sealLift(progress, reduced);
    final s = _G.mix(size / 158, identity.sealScale, sScale);
    final d = math.min(1.0, (index - raw.rail).abs());
    final actorAlpha = 1 - .3 * d * (1 - sy);
    final groupAlpha = reduced && own && progress > 0 ? m.content : 1.0;
    final t = _G.clamp((p - .015) / .155),
        plateAlpha = own ? 1 - t * t * (3 - 2 * t) : 1.0;
    final ratio = index == 1 ? 728 / 768 : (index == 0 ? 512 / 410 : 512 / 408);
    final fit =
        math.min(132 - 52 * d, (140 - 68 * d) * ratio) * g.rail.size / 164;
    final factor = fit / (114 * source.size / 158),
        materialScale = 1 + (factor - 1) * (1 - sScale);
    final lit = raw.light.material == index;
    final phase = lit ? raw.light.phase : 0.0,
        power = lit && !reduced ? raw.light.power : 0.0;
    final nativeDiamond =
        index == 2 &&
        !reduced &&
        raw.light.material == 2 &&
        raw.light.power > 0;

    _G.matrix(own ? progress : 0, m.tiltX, m.tiltY, reduced, _world);
    _inWorld(canvas, () {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.scale(s);
      canvas.translate(-79, -79);
      paintGroup(
        canvas,
        const Rect.fromLTWH(-10, -10, 178, 178),
        actorAlpha * groupAlpha,
        () {
          final plate = PrismaticResources.plates[index];
          if (plateAlpha > 0) {
            _imagePaint.color = Color.fromRGBO(0, 0, 0, plateAlpha);
            canvas.drawImageRect(
              plate,
              Rect.fromLTWH(
                0,
                0,
                plate.width.toDouble(),
                plate.height.toDouble(),
              ),
              const Rect.fromLTWH(0, 0, 158, 158),
              _imagePaint,
            );
          }
          canvas.save();
          canvas.translate(79, 79);
          canvas.scale(materialScale);
          canvas.translate(-79, -79);
          final caustic = _caustic;
          if (index != 1 && !nativeDiamond && power > 0 && caustic != null) {
            caustic
              ..setFloat(0, phase)
              ..setFloat(1, power)
              ..setFloat(2, index == 2 ? 1 : 0);
            _paint
              ..style = PaintingStyle.fill
              ..color = const Color(0xFFFFFFFF)
              ..shader = caustic;
            canvas.drawRect(const Rect.fromLTWH(0, 0, 158, 158), _paint);
            _paint.shader = null;
          }
          final name = const ['crown', 'shield', 'diamond'][index];
          final image = _img(name)!;
          final shader = _badge;
          if (power > 0 && shader != null) {
            final iw = image.width.toDouble(), ih = image.height.toDouble();
            final contain = math.min(114 / iw, 126 / ih),
                w = iw * contain,
                h = ih * contain;
            shader
              ..setFloat(0, (114 - w) / 2)
              ..setFloat(1, (126 - h) / 2)
              ..setFloat(2, w)
              ..setFloat(3, h)
              ..setFloat(4, phase)
              ..setFloat(5, power)
              ..setFloat(6, 0)
              ..setFloat(7, nativeDiamond ? 2 : index.toDouble())
              ..setImageSampler(0, image, filterQuality: FilterQuality.low);
            canvas.save();
            canvas.translate(22, nativeDiamond ? 22 : 16);
            _paint
              ..style = PaintingStyle.fill
              ..color = const Color(0xFFFFFFFF)
              ..shader = shader;
            canvas.drawRect(
              Rect.fromLTWH(0, 0, 114, nativeDiamond ? 114 : 126),
              _paint,
            );
            _paint.shader = null;
            canvas.restore();
          } else {
            _drawImage(canvas, name, const Rect.fromLTWH(22, 16, 114, 126));
          }
          canvas.restore();
        },
      );
      canvas.restore();
    });
  }

  void _paintStatistics(
    Canvas canvas,
    PrismaticEngine m,
    PrismaticLayout l,
    PgPress press,
    double now,
  ) {
    final p = m.kind == 2 ? m.progress : 0.0;
    if (p <= 0) return;
    final s = l.source.statistics;
    final b = Rect.fromLTWH(
      _G.mix(s.x, 70, p),
      _G.mix(s.y, 356, p),
      _G.mix(s.width, 253, p),
      _G.mix(s.height, 178, p),
    );
    final shape = RRect.fromRectAndRadius(
      b,
      Radius.circular(_G.mix(16, 24, p)),
    );
    _shadow(canvas, shape, 0x183F59, .2, 12, const Offset(0, 7));
    _fill(canvas, shape, Color.lerp(rgb(0x00BCE9), rgb(0xF4FBFF), p)!);
    _stroke(canvas, shape, rgb(0xCFDFEC), 1);
    final content = m.content;
    if (content <= 0) return;
    paintGroup(canvas, const Rect.fromLTWH(60, 346, 273, 198), content, () {
      canvas.save();
      canvas.translate(70, 356);
      final fs = l.fs;
      _label(
        canvas,
        'Your skills',
        typeStyle(
          19 * fs,
          rgb(0x123B55),
          weight: FontWeight.w800,
          lineHeight: 24 * fs,
        ),
        const Rect.fromLTWH(16, 9, 170, 28),
      );
      canvas.restore();
      final close = l.statsClose;
      _button(
        canvas,
        press,
        now,
        'statsClose',
        close,
        enabled: true,
        reduced: m.reduced,
        icon: 'close',
        iconSize: 21,
        iconColor: rgb(0x1A4B71),
        background: () {},
      );
      canvas.save();
      canvas.translate(70, 356);
      const tiles = [
        ('Level', '75', 'stats-level', 0x0864B8),
        ('Games', '28', 'stats-games', 0x9622CF),
        ('Time', '9h23m', 'stats-time', 0x587B00),
      ];
      for (var i = 0; i < 3; i++) {
        final (title, value, image, color) = tiles[i];
        final x = 12 + i * 78.6667;
        _fill(
          canvas,
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, 43, 71.6667, 110),
            const Radius.circular(16),
          ),
          rgb(0xFFFFFF),
        );
        _drawImage(canvas, image, Rect.fromLTWH(x + 13.833, 50, 44, 44));
        _label(
          canvas,
          title,
          typeStyle(
            13 * fs,
            rgb(0x536B7D),
            weight: FontWeight.w500,
            lineHeight: 17 * fs,
          ),
          Rect.fromLTWH(x, 97, 71.6667, 17),
          align: .5,
        );
        _label(
          canvas,
          value,
          typeStyle(
            18 * fs,
            rgb(color),
            weight: FontWeight.w800,
            lineHeight: 23 * fs,
          ),
          Rect.fromLTWH(x, 117, 71.6667, 23),
          align: .5,
        );
      }
      _label(
        canvas,
        'Profile statistics · Read-only demo',
        typeStyle(10 * fs, rgb(0x536B7D), lineHeight: 17 * fs),
        const Rect.fromLTWH(0, 158, 253, 17),
        align: .5,
      );
      canvas.restore();
    });
  }
}
