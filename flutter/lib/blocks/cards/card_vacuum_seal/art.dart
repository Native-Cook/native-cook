import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = CardVacuumSealMotion;

const _medium = 'CardVacuumSealHankenGroteskMedium';
const _semi = 'CardVacuumSealHankenGroteskSemiBold';
const _dir = 'lib/blocks/cards/card_vacuum_seal';
const ink = Color(0xFFF4F3F7);

/// Shader, crease slope map and avatars, loaded once.
abstract final class CardVacuumSealResources {
  static ui.FragmentProgram? program;
  static ui.Image? crease;
  static final avatars = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready =>
      program != null && crease != null && avatars.length == 2;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset('$_dir/card_vacuum_seal.frag');
    crease = await _image('creases.png');
    avatars.add(await _image('avatar-tidewell.png'));
    avatars.add(await _image('avatar-oren.png'));
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }
}

/// The native card view snapshot the film samples: gradient, Hanken Medium wordmark, continuous corners,
/// [mapK] pixels per design unit.
ui.Image cardVacuumSealCardMap(double mapK) {
  final w = (354 * mapK).ceil(), h = (223 * mapK).ceil();
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder)..scale(mapK);
  const rect = Rect.fromLTWH(0, 0, 354, 223);
  c.clipRSuperellipse(
    RSuperellipse.fromRectAndRadius(rect, const Radius.circular(16)),
  );
  c.drawRect(
    rect,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(-.0089 * 354, .6083 * 223),
        const Offset(1.0088 * 354, .3917 * 223),
        const [Color(0xFF171C2E), Color(0xFF0D111F), Color(0xFF06080F)],
        const [0, .5, 1],
      ),
  );
  for (final (text, size, tracking, top, alpha) in const [
    ('Halden', 28.0, -.02, 22.0, .92),
    ('NORTH.STUDIO', 18.0, .04, 181.0, .8),
  ]) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: _medium,
          fontSize: size,
          letterSpacing: size * tracking,
          color: rgb(0xE9ECF4, alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // UILabel's frame is one line high: the baseline sits one ascender (1 em in Hanken) below its top.
    paintBaseline(c, painter, 20, top + size);
    painter.dispose();
  }
  final picture = recorder.endRecording();
  final image = picture.toImageSync(w, h);
  picture.dispose();
  return image;
}

/// The page and the three tiles, in the 402-wide design space (CardVacuumSealArt).
abstract final class CardVacuumSealArt {
  static const bars = <double>[
    3,
    3,
    3,
    3,
    3,
    3,
    3,
    3,
    4,
    6,
    9,
    12,
    15,
    22,
    18,
    30,
    26,
    38,
    33,
    46,
    40,
    56,
    50,
    64,
  ];
  static final _paint = Paint()..isAntiAlias = true;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _icons = <String, Path>{};

  static TextStyle _style(
    double size,
    double tracking,
    bool semi,
    Color color,
  ) => TextStyle(
    fontFamily: semi ? _semi : _medium,
    fontSize: size,
    letterSpacing: tracking * size,
    color: color,
  );

  static double width(
    String text,
    double size, {
    double tracking = 0,
    bool semi = false,
  }) => textPainter(text, _style(size, tracking, semi, ink)).width;

  /// Text with its top at [top] (baseline one em lower, Hanken's ascender) and its [align] point at [x].
  static void text(
    Canvas c,
    String text,
    double x,
    double top,
    double size, {
    double tracking = 0,
    bool semi = false,
    Color color = ink,
    double align = 0,
    double? maxWidth,
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    final a = (opacity * 50).round() / 50;
    final style = _style(
      size,
      tracking,
      semi,
      color.withValues(alpha: color.a * a),
    );
    var painter = textPainter(text, style);
    if (maxWidth != null && painter.width > maxWidth) {
      painter = textPainter(text, style, width: maxWidth, maxLines: 1);
    }
    paintBaseline(c, painter, x - painter.width * align, top + size);
  }

  static void gradient(
    Canvas c,
    Rect rect,
    double radius,
    List<Color> colors, {
    Offset start = Offset.zero,
    Offset end = const Offset(0, 1),
  }) {
    final from = Offset(
      rect.left + start.dx * rect.width,
      rect.top + start.dy * rect.height,
    );
    final to = Offset(
      rect.left + end.dx * rect.width,
      rect.top + end.dy * rect.height,
    );
    _paint
      ..color = const Color(0xFF000000)
      ..shader = ui.Gradient.linear(from, to, colors, _stops(colors.length));
    c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)), _paint);
    _paint.shader = null;
  }

  static List<double> _stops(int n) => [
    for (var i = 0; i < n; i++) i / (n - 1),
  ];

  static Color _shade(double y) {
    final t = _M.clamp((y - 470) / 404) * .3;
    int ch(double a, double b) => (a * (1 - t) + b * t).round();
    return Color.fromARGB(255, ch(28, 10), ch(27, 10), ch(32, 12));
  }

  static void panel(Canvas c, double y, double height) {
    final rect = Rect.fromLTWH(24, y, 354, height);
    _paint.shader = ui.Gradient.linear(Offset(24, y), Offset(24, y + height), [
      _shade(y),
      _shade(y + height),
    ]);
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(rect, const Radius.circular(26)),
      _paint,
    );
    _paint.shader = null;
  }

  /// The static page: header, revenue panel and the transactions (drawn once into a picture).
  static void page(Canvas c, double bottom, double f, double scale) {
    icon(c, 'back', 24, 73, 22);
    text(
      c,
      'Cards',
      201,
      84 - 17 * .62,
      17 * f,
      tracking: -.013 / f,
      semi: true,
      align: .5,
    );
    gradient(
      c,
      const Rect.fromLTWH(346, 68, 32, 32),
      16,
      const [Color(0xFFF0B2F6), Color(0xFFE08BEF), Color(0xFFE08BEF)],
      start: const Offset(.2, 0),
      end: const Offset(.8, 1),
    );
    icon(c, 'close', 353, 75, 18);
    panel(c, 491, 116);
    _paint.color = const Color(0xFFD8B43E);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(44, 513, 22, 22),
        const Radius.circular(6),
      ),
      _paint,
    );
    text(
      c,
      r'$',
      55,
      524 - 13 * f * 1.303 / 2,
      13 * f,
      semi: true,
      color: const Color(0xFF2A2208),
      align: .5,
    );
    text(c, 'Revenue', 75, 491 + 33 - 15 * .62, 15 * f, tracking: -.006 / f);
    text(c, '42,220', 42, 491 + 92 - 40 * .92, 40 * f, tracking: -.022 / f);
    _paint.color = ink;
    for (var i = 0; i < bars.length; i++) {
      final h = bars[i];
      final x = 190 + 166 * i / 23;
      if (h <= 3) {
        c.drawOval(Rect.fromLTWH(x - 1.6, 491 + 92 - 3.1, 3.2, 3.2), _paint);
      } else {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - 1.5, 491 + 92 - h, 3, h),
            const Radius.circular(1.5),
          ),
          _paint,
        );
      }
    }
    panel(c, 619, bottom - 619 + 40);
    final see = width('See all', 15 * f, tracking: -.006 / f);
    final headWidth = 314 - see - 12;
    var headSize = 19 * f;
    final natural = width(
      'Recent transactions',
      headSize,
      tracking: -.017 / f,
      semi: true,
    );
    if (natural > headWidth)
      headSize = math.max(headSize * .85, headSize * headWidth / natural);
    const headTop = 619 + 42 - 19 * .95;
    text(
      c,
      'Recent transactions',
      44,
      headTop,
      headSize,
      tracking: -.017 / f,
      semi: true,
      maxWidth: headWidth,
    );
    text(
      c,
      'See all',
      358,
      headTop + headSize - 15 * f,
      15 * f,
      tracking: -.006 / f,
      align: 1,
    );
    final avatars = CardVacuumSealResources.avatars;
    for (var i = 0; i < 2; i++) {
      final y = 619 + 66 + i * 64.0;
      if (avatars.length == 2) {
        final image = avatars[i];
        c.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(44, y, 44, 44),
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
      final name = i == 0 ? 'Tidewell Prints' : 'Oren Calloway';
      text(
        c,
        name,
        100,
        y + 2,
        16 * f,
        tracking: -.01 / f,
        maxWidth: 176 - 12 / scale,
      );
      text(
        c,
        'Money received',
        100,
        y + 24,
        13 * f,
        color: const Color(0xFF8E8D96),
        maxWidth: 176 - 12 / scale,
      );
      text(
        c,
        i == 0 ? r'$739.65' : r'$943.65',
        358,
        y + 2,
        16 * f,
        tracking: -.01 / f,
        semi: true,
        align: 1,
      );
      text(
        c,
        'Completed',
        358,
        y + 24,
        13 * f,
        color: const Color(0xFF35D27E),
        align: 1,
      );
    }
  }

  static const _discColors = [
    [Color(0xFF8A6FFB), Color(0xFFB25CF6), Color(0xFFE04DEE)],
    [Color(0xFFF0525A), Color(0xFFDA3540), Color(0xFFB8242F)],
    [Color(0xFFF2F6FF), Color(0xFFC3D5F3), Color(0xFF8FA8DA)],
  ];
  static const _amber = [
    Color(0xFFF2D46A),
    Color(0xFFD8B43E),
    Color(0xFFB9922A),
  ];
  static ui.Gradient _discShader(
    List<Color> colors,
    Offset start,
    Offset end,
  ) => ui.Gradient.linear(start * 56, end * 56, colors, const [0, .5, 1]);
  static final _discShaders = [
    _discShader(_discColors[0], const Offset(.15, .1), const Offset(.85, .95)),
    _discShader(_discColors[1], const Offset(.2, .05), const Offset(.8, 1)),
    _discShader(_discColors[2], const Offset(.2, .05), const Offset(.8, 1)),
  ];
  static final _amberShader = _discShader(
    _amber,
    const Offset(.2, .05),
    const Offset(.8, 1),
  );

  static void _fillDisc(Canvas c, Shader shader) {
    _paint
      ..color = const Color(0xFF000000)
      ..shader = shader;
    c.drawRect(_disc, _paint);
    _paint.shader = null;
  }

  static final _gloss = ui.Gradient.radial(
    Offset.zero,
    56 * .62,
    const [Color(0x6BFFFFFF), Color(0x14FFFFFF), Color(0x00FFFFFF)],
    const [0, .55, 1],
  );
  static const _box = Rect.fromLTWH(0, 0, 112, 112);
  static const _disc = Rect.fromLTWH(0, 0, 56, 56);

  /// The three action tiles; the middle one carries the press, the tug and the Protect → Protected label.
  static void tiles(
    Canvas c,
    CardVacuumSealLook look,
    double label,
    bool reduced,
    double f,
  ) {
    for (var i = 0; i < 3; i++) {
      final x = 24 + i * 121.0, tug = i == 1 ? look.tug : look.tugSide;
      c.save();
      c.translate(x + 56, 367 + 56 - 2 * tug);
      final scale = i == 1 ? 1 - .04 * look.press : 1.0;
      c.scale(scale);
      c.translate(-56, -56);
      c.clipRSuperellipse(
        RSuperellipse.fromRectAndRadius(_box, const Radius.circular(26)),
      );
      c.drawColor(const Color(0xFF1C1B20), BlendMode.srcOver);
      c.save();
      c.translate(28, 14);
      c.clipPath(Path()..addOval(_disc));
      _fillDisc(c, _discShaders[i]);
      if (i == 1) {
        final k = math.max(label, .001);
        c.save();
        c.translate(28, 28);
        c.scale(k);
        c.translate(-28, -28);
        _fillDisc(c, _amberShader);
        c.restore();
        _paint.color = rgb(0xF7B8C0, .75 * math.min(1, look.flash));
        c.drawRect(_disc, _paint);
        _paint.color = rgb(0xFFFFFF, .5 * math.min(1, look.discGlint));
        c.drawRect(_disc, _paint);
      }
      // SVG radial gloss: cx .32, cy .26, rx .62, ry .55 of the 56 pt disc.
      c.save();
      c.translate(56 * .32, 56 * .26);
      c.scale(1, .55 / .62);
      _paint
        ..color = const Color(0xFF000000)
        ..shader = _gloss;
      c.drawRect(const Rect.fromLTWH(-100, -100, 200, 200), _paint);
      _paint.shader = null;
      c.restore();
      if (i == 0) {
        icon(c, 'eye', 16, 16, 24);
      } else if (i == 2) {
        icon(c, 'nut', 15, 15, 26);
      } else {
        icon(c, 'shield', 15, 15, 26);
        final o = _M.band(0, .45, label), k = _M.band(.5, 1, label);
        if (o < 1) {
          c.save();
          c.translate(28, 28);
          c.scale(1, 1 - .6 * o);
          c.translate(-28, -28);
          icon(c, 'open', 15, 15, 26, alpha: 1 - o);
          c.restore();
        }
        if (k > 0) {
          c.save();
          c.translate(28, 28);
          c.scale(.75 + .25 * k);
          c.translate(-28, -28);
          icon(c, 'check', 15, 15, 26, alpha: k);
          c.restore();
        }
      }
      c.restore();
      const top = 94 - 14.0;
      if (i != 1) {
        text(
          c,
          i == 0 ? 'Show details' : 'Settings',
          56,
          top,
          14 * f,
          tracking: -.004 / f,
          align: .5,
        );
      } else {
        final ws = width('Protect', 14 * f, tracking: -.004 / f);
        final wa = width(' Card', 14 * f, tracking: -.004 / f);
        final wb = width('ed', 14 * f, tracking: -.004 / f);
        final left = (112 - ws - wa + (wa - wb) * _M.band(.1, .9, label)) / 2;
        final o = _M.band(0, .45, label),
            k = _M.band(.5, 1, label),
            dy = reduced ? 0.0 : 5.0;
        text(c, 'Protect', left, top, 14 * f, tracking: -.004 / f);
        text(
          c,
          ' Card',
          left + ws,
          top + dy * o,
          14 * f,
          tracking: -.004 / f,
          opacity: 1 - o,
        );
        text(
          c,
          'ed',
          left + ws,
          top - dy * (1 - k),
          14 * f,
          tracking: -.004 / f,
          opacity: k,
        );
      }
      c.restore();
    }
  }

  static const _paths = {
    'back': 'M19.5 12H5.2M11 6.2L5.2 12l5.8 5.8',
    'close': 'M7.5 7.5l9 9M16.5 7.5l-9 9',
    'eye':
        'M2.6 12c2.3-4.1 5.6-6.2 9.4-6.2s7.1 2.1 9.4 6.2c-2.3 4.1-5.6 6.2-9.4 6.2S4.9 16.1 2.6 12z',
    'shield':
        'M12 2.6l7.4 2.9c.5.2.8.6.8 1.1v4.9c0 4.6-3 8.6-7.6 10.1-.4.1-.8.1-1.2 0C6.8 20.1 3.8 16.1 3.8 11.5V6.6c0-.5.3-.9.8-1.1L12 2.6z',
    'open': 'M12 8.4v5.2',
    'check': 'M9.2 12.4l2 2 3.8-4.4',
    'nut':
        'M10.6 3.3c.9-.5 1.9-.5 2.8 0l5.6 3.2c.9.5 1.4 1.4 1.4 2.4v6.2c0 1-.5 1.9-1.4 2.4l-5.6 3.2c-.9.5-1.9.5-2.8 0L5 17.5c-.9-.5-1.4-1.4-1.4-2.4V8.9c0-1 .5-1.9 1.4-2.4l5.6-3.2z',
  };

  static void icon(
    Canvas c,
    String name,
    double x,
    double y,
    double size, {
    double alpha = 1,
  }) {
    c.save();
    c.translate(x, y);
    c.scale(size / 24);
    final path = _icons[name] ??= svgPath(_paths[name]!);
    final color = name == 'open'
        ? const Color(0xFFDA3540)
        : name == 'check'
        ? const Color(0xFF2A2208)
        : ink;
    if (name == 'back' ||
        name == 'close' ||
        name == 'open' ||
        name == 'check') {
      _stroke
        ..color = color.withValues(alpha: alpha)
        ..strokeWidth = name == 'back'
            ? 1.9
            : name == 'close'
            ? 2.2
            : 2.1;
      c.drawPath(path, _stroke);
    } else {
      _paint.color = color.withValues(alpha: alpha);
      c.drawPath(path, _paint);
    }
    if (name == 'eye' || name == 'nut') {
      final r = name == 'eye' ? 3.1 : 3.2;
      _paint.color = name == 'eye'
          ? const Color(0xFFB25CF6)
          : const Color(0xFFA9C2EA);
      c.drawCircle(const Offset(12, 12), r, _paint);
      if (name == 'eye') {
        _paint.color = ink;
        c.drawCircle(const Offset(12, 12), 1.15, _paint);
      }
    }
    c.restore();
  }

  /// Only the SVG commands the icons use (M L H V C S Z, relative and absolute); every control point kept.
  static Path svgPath(String source) {
    final tokens = RegExp(
      r'[A-Za-z]|[-+]?(?:[0-9]*\.[0-9]+|[0-9]+)',
    ).allMatches(source).map((m) => m[0]!).toList();
    var i = 0;
    var command = '', previous = '';
    var p = Offset.zero, start = Offset.zero, lastControl = Offset.zero;
    final path = Path();
    double number() => double.parse(tokens[i++]);
    Offset point(bool relative) {
      final x = number(), y = number();
      return Offset(x + (relative ? p.dx : 0), y + (relative ? p.dy : 0));
    }

    while (i < tokens.length) {
      if (double.tryParse(tokens[i]) == null) command = tokens[i++];
      final relative = command == command.toLowerCase();
      switch (command.toUpperCase()) {
        case 'M':
          p = point(relative);
          start = p;
          path.moveTo(p.dx, p.dy);
          command = relative ? 'l' : 'L';
        case 'L':
          p = point(relative);
          path.lineTo(p.dx, p.dy);
        case 'H':
          p = Offset(number() + (relative ? p.dx : 0), p.dy);
          path.lineTo(p.dx, p.dy);
        case 'V':
          p = Offset(p.dx, number() + (relative ? p.dy : 0));
          path.lineTo(p.dx, p.dy);
        case 'C':
          final a = point(relative), b = point(relative), e = point(relative);
          path.cubicTo(a.dx, a.dy, b.dx, b.dy, e.dx, e.dy);
          lastControl = b;
          p = e;
        case 'S':
          final a = previous == 'C' || previous == 'S'
              ? Offset(2 * p.dx - lastControl.dx, 2 * p.dy - lastControl.dy)
              : p;
          final b = point(relative), e = point(relative);
          path.cubicTo(a.dx, a.dy, b.dx, b.dy, e.dx, e.dy);
          lastControl = b;
          p = e;
        case 'Z':
          path.close();
          p = start;
          command = '';
        default:
          return path;
      }
      previous = command.toUpperCase();
    }
    return path;
  }
}
