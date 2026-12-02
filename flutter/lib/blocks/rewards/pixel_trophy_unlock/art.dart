import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PixelTrophyUnlockMotion;
typedef _T = PixelTrophyUnlockTheme;

const lilita = 'PixelTrophyUnlockLilitaOneRegular';
const interMedium = 'PixelTrophyUnlockInterMedium';
const interSemiBold = 'PixelTrophyUnlockInterSemiBold';

class _Scene {
  const _Scene(
    this.sky,
    this.sun,
    this.sunColor,
    this.glow,
    this.moon,
    this.stars,
    this.skyline,
    this.land,
    this.emblem,
    this.ink,
    this.shade,
  );
  final List<int> sky, land;
  final List<double> sun;
  final int sunColor, glow, ink, shade;
  final bool moon, stars;
  final String skyline, emblem;
}

/// Generated pixel scenes and pennant cards (PixelTrophyUnlockResources).
abstract final class PixelTrophyArtwork {
  static const emblems = <String, List<String>>{
    'star': [
      '.....#.....',
      '.....#.....',
      '....###....',
      '....###....',
      '###########',
      '.#########.',
      '..#######..',
      '..###+###..',
      '.###...###.',
      '.##.....##.',
      '.#.......#.',
    ],
    'burst': [
      '#....#....#',
      '.#...#...#.',
      '..#..#..#..',
      '...#####...',
      '....###....',
      '###########',
      '....###....',
      '...#####...',
      '..#..#..#..',
      '.#...#...#.',
      '#....#....#',
    ],
    'flame': [
      '.....#.....',
      '....##.....',
      '....###....',
      '...####.#..',
      '..#######..',
      '..###+###..',
      '.###+++###.',
      '.##+++++##.',
      '.##++#++##.',
      '..##+#+##..',
      '...#####...',
    ],
    'shoe': [
      '...........',
      '..####.....',
      '..#++#.....',
      '..#++#.....',
      '..#++####..',
      '..#+++++##.',
      '.##+++++++#',
      '.#########+',
      '.#########.',
      '..++.++.++.',
      '...........',
    ],
    'ten': [
      '...........',
      '.##..####..',
      '###.##..##.',
      '.##.##..##.',
      '.##.##..##.',
      '.##.##..##.',
      '.##.##..##.',
      '.##.##..##.',
      '####.####..',
      '...........',
      '+++++++++++',
    ],
    'bolt': [
      '......###..',
      '.....###...',
      '....###....',
      '...###.....',
      '..#######..',
      '.....###...',
      '....###....',
      '...###.....',
      '..###......',
      '.##........',
      '##.........',
    ],
    'wave': [
      '...........',
      '...........',
      '.###....##.',
      '##.##..##..',
      '#...####...',
      '...........',
      '.###....##.',
      '##.##..##..',
      '#...####...',
      '...........',
      '...........',
    ],
    'moonrun': [
      '....###....',
      '...#.......',
      '..#........',
      '..#........',
      '..#.....#..',
      '...#...#...',
      '....###....',
      '...........',
      '.#.#.#.#.#.',
      '...........',
      '...........',
    ],
  };

  static const scenes = <String, _Scene>{
    'supernova': _Scene(
      [0x160b30, 0xb62ad8, 0xffcf7a],
      [.5, .42, .2],
      0xfff7e0,
      0xff9be8,
      false,
      false,
      'mountains',
      [0x0c5c52, 0x22c79a],
      'burst',
      0xffffff,
      0xffd27a,
    ),
    'superstar': _Scene(
      [0x070c2e, 0x14246a, 0x2c4aa0],
      [0, 0, 0],
      0,
      0,
      false,
      true,
      'city',
      [0x0b1238, 0x1d2c66],
      'star',
      0xffe066,
      0xff9d2e,
    ),
    'sorcerer': _Scene(
      [0x0e1534, 0x3a2f7a, 0x7d58c4],
      [0, 0, 0],
      0,
      0,
      true,
      true,
      'pines',
      [0x0b1a22, 0x17323a],
      'flame',
      0xff8a3c,
      0xffd166,
    ),
    'stepstar': _Scene(
      [0xff5d3a, 0xff9a3c, 0xffd65a],
      [.5, .55, .24],
      0xfff3c4,
      0xffbf6a,
      false,
      false,
      'hills',
      [0x5a2a6e, 0x8a3f8f],
      'shoe',
      0xffffff,
      0xffd0e6,
    ),
    'tenfold': _Scene(
      [0x0f4b5c, 0x2c8f99, 0x9fe3d1],
      [0, 0, 0],
      0,
      0,
      false,
      false,
      'track',
      [0xa6402e, 0xe0694a],
      'ten',
      0xffffff,
      0xffd166,
    ),
    'fastest': _Scene(
      [0x1f1238, 0x6b2f6e, 0xff8d5c],
      [.7, .5, .16],
      0xffe0a0,
      0xff7a4a,
      false,
      false,
      'road',
      [0x232032, 0x3a3550],
      'bolt',
      0xfff06a,
      0xff9d2e,
    ),
    'momentum': _Scene(
      [0x0e2a24, 0x1f5b44, 0x6fc28a],
      [0, 0, 0],
      0,
      0,
      false,
      false,
      'pines',
      [0x0a1d17, 0x163a2c],
      'wave',
      0xc8ff6a,
      0xffffff,
    ),
    'nightrun': _Scene(
      [0x06091c, 0x141c4a, 0x2a2f72],
      [0, 0, 0],
      0,
      0,
      true,
      true,
      'road',
      [0x0c0f24, 0x1a1f3e],
      'moonrun',
      0xffffff,
      0x9fb4ff,
    ),
    'hillclimb': _Scene(
      [0x2a1b4f, 0x7a4fb0, 0xf2a6c8],
      [.3, .45, .14],
      0xfff0f5,
      0xffc2dc,
      false,
      false,
      'mountains',
      [0x3b1f4f, 0x6a3b80],
      'star',
      0xffffff,
      0xffd6ec,
    ),
    'streak': _Scene(
      [0x3a0d10, 0xa3291f, 0xff8a3c],
      [0, 0, 0],
      0,
      0,
      false,
      false,
      'hills',
      [0x2a0b0e, 0x4f1a1c],
      'flame',
      0xffe06a,
      0xff6a3c,
    ),
  };

  static Path pennant(double x, double y, double w, double h, double r) =>
      Path()
        ..moveTo(x, y + r)
        ..quadraticBezierTo(x, y, x + r, y)
        ..lineTo(x + w - r, y)
        ..quadraticBezierTo(x + w, y, x + w, y + r)
        ..lineTo(x + w, y + h - h * .14)
        ..lineTo(x + w / 2, y + h)
        ..lineTo(x, y + h - h * .14)
        ..close();

  static double random(double i) {
    final s = math.sin(i * 12.9898) * 43758.5453;
    return s - s.floorToDouble();
  }

  static int _lerp(int a, int b, double k) {
    int ch(int n) {
      final x = (a >> n) & 255, y = (b >> n) & 255;
      return (x + (y - x) * k + .5).floor();
    }

    return ch(16) << 16 | ch(8) << 8 | ch(0);
  }

  static const _bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

  static double _fract(double x) => x - x.floorToDouble();

  static int pixel(_Scene s, int x, int y, double w, double h) {
    final u = (x + .5) / w, v = (y + .5) / h;
    const horizon = .66;
    double top;
    switch (s.skyline) {
      case 'mountains':
        top =
            horizon -
            .16 * math.sin(u * 7.1 + .6).abs() -
            .08 * math.sin(u * 13.3).abs();
      case 'city':
        top =
            horizon -
            (.08 + .2 * random((u * 7).floorToDouble() + 3)) *
                ((u * 7).floor() % 2 == 0 ? 1 : .7);
      case 'pines':
        top =
            horizon -
            .18 * math.max(0, 1 - (_fract(u * 6) - .5).abs() * 2.4) -
            .03;
      case 'hills':
        top = horizon - .07 - .06 * math.sin(u * 5 + 1);
      default:
        top = horizon - .02;
    }
    final d = _bayer[(y % 4) * 4 + (x % 4)] / 16;
    if (v >= horizon) {
      final g = (v - horizon) / (1 - horizon);
      if (s.skyline == 'track' && y % 3 == 0) return 0xf6efe6;
      if (s.skyline == 'road' && (u - .5).abs() < .06 * (.4 + g) && y % 3 != 0)
        return 0xfff2a8;
      return g + (d - .5) * .25 > .5 ? s.land[1] : s.land[0];
    }
    if (v >= top) {
      if (s.skyline == 'city' &&
          x % 2 == 1 &&
          y % 3 == 1 &&
          random((x * 31 + y * 7).toDouble()) > .45)
        return 0xffd86a;
      return v - top < .025 && s.skyline != 'city' ? s.land[1] : s.land[0];
    }
    if (s.sun[2] > 0) {
      final dx = (u - s.sun[0]) * w, dy = (v - s.sun[1]) * h;
      final dd = math.sqrt(dx * dx + dy * dy), r = s.sun[2] * w;
      if (dd < r) return s.sunColor;
      if (dd < r * 1.5 && d < 1 - (dd - r) / (r * .5)) return s.glow;
    }
    if (s.moon) {
      final dx = (u - .76) * w, dy = (v - .2) * h, r = w * .11;
      final ox = dx + r * .45, oy = dy - r * .2;
      if (math.sqrt(dx * dx + dy * dy) < r &&
          math.sqrt(ox * ox + oy * oy) > r * .85)
        return 0xf4f1d0;
    }
    if (s.stars && random((x * 17 + y * 131).toDouble()) > .965)
      return 0xffffff;
    final k = v / horizon;
    final kd = k + (d - .5) * .18;
    return kd < .5
        ? _lerp(s.sky[0], s.sky[1], math.min(1, kd * 2))
        : _lerp(s.sky[1], s.sky[2], math.min(1, (k - .5) * 2 + (d - .5) * .18));
  }

  /// A pennant card [w] x [h] pt at 3 px per pt: frame, pixel scene, emblem and, for a big card, its title.
  static ui.Image card(
    String name,
    double w,
    double h,
    int frame,
    List<String>? title,
  ) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(3);
    final r = w * .1, b = w * .045, ib = w * .075;
    final fill = Paint();
    c.drawPath(pennant(0, 0, w, h, r), fill..color = rgb(frame));
    c.drawPath(
      pennant(b, b, w - 2 * b, h - 2 * b, r * .8),
      fill..color = rgb(0x101218),
    );
    c.save();
    c.clipPath(pennant(ib, ib, w - 2 * ib, h - 2 * ib, r * .6));
    c.translate(ib, ib);
    final cols = title == null ? 24 : 32, rows = title == null ? 30 : 44;
    final px = title == null ? 3.0 : 4.0;
    c.scale((w - 2 * ib) / (cols * px), (h - 2 * ib) / (rows * px));
    final s = scenes[name]!;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        fill.color = rgb(pixel(s, x, y, cols.toDouble(), rows.toDouble()));
        c.drawRect(Rect.fromLTWH(x * px, y * px, px + .35, px + .35), fill);
      }
    }
    final bm = emblems[s.emblem]!;
    final ex = ((cols - 11) / 2).floorToDouble(),
        ey = (rows * .2).floorToDouble();
    fill.color = rgb(0x0a0814, .85);
    for (var j = 0; j < 11; j++) {
      for (var i = 0; i < 11; i++) {
        if (bm[j][i] == '.') continue;
        for (final (ox, oy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          c.drawRect(
            Rect.fromLTWH((ex + i + ox) * px, (ey + j + oy) * px, px, px),
            fill,
          );
        }
      }
    }
    for (var j = 0; j < 11; j++) {
      for (var i = 0; i < 11; i++) {
        final ch = bm[j][i];
        if (ch == '.') continue;
        fill.color = rgb(ch == '#' ? s.ink : s.shade);
        c.drawRect(
          Rect.fromLTWH((ex + i) * px, (ey + j) * px, px + .35, px + .35),
          fill,
        );
      }
    }
    c.restore();
    if (title != null) {
      for (var i = 0; i < title.length; i++) {
        TextPainter painter(Paint paint) => TextPainter(
          text: TextSpan(
            text: title[i],
            style: TextStyle(
              fontFamily: lilita,
              fontSize: 23,
              foreground: paint,
            ),
          ),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final stroke = painter(
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeJoin = StrokeJoin.round
            ..color = rgb(0x14101e),
        );
        final text = painter(Paint()..color = const Color(0xFFFFFFFF));
        final tw = text.width, scale = math.min(1.0, (w - 2 * ib - 8) / tw);
        final base = text.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
        c.save();
        c.translate(w / 2, h * .72 + i * 23 * .92 * scale);
        c.scale(scale);
        stroke.paint(c, Offset(-tw / 2, -base));
        text.paint(c, Offset(-tw / 2, -base));
        c.restore();
        stroke.dispose();
        text.dispose();
      }
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync((w * 3).round(), (h * 3).round());
    picture.dispose();
    return image;
  }
}

/// The screen's drawing (PixelTrophyUnlockArt), cards baked on first use.
class PixelTrophyArt {
  final big = <String, ui.Image>{};
  final small = <String, ui.Image>{};

  void drop() {
    for (final i in big.values) {
      i.dispose();
    }
    for (final i in small.values) {
      i.dispose();
    }
    big.clear();
    small.clear();
  }

  void dispose() => drop();

  void _bake() {
    if (big.isNotEmpty) return;
    for (var i = 0; i < _T.recent.length; i++) {
      big[_T.recent[i]] = PixelTrophyArtwork.card(
        _T.recent[i],
        128,
        176,
        _T.frames[i],
        _T.titles[i],
      );
    }
    big['tenfold'] = PixelTrophyArtwork.card(
      'tenfold',
      128,
      176,
      0xff9a2e,
      const ['TENFOLD', 'TRIUMPH'],
    );
    for (var i = 0; i < _T.grid.length; i++) {
      small[_T.grid[i]] = PixelTrophyArtwork.card(
        _T.grid[i],
        80,
        98,
        i == 0 ? 0xffb23a : 0x5b5d66,
        null,
      );
    }
    small['tenfold-color'] = PixelTrophyArtwork.card(
      'tenfold',
      80,
      98,
      0xff9a2e,
      null,
    );
  }

  static final sweepClip = PixelTrophyArtwork.pennant(0, 0, 80, 98, 8);
  static final _sweepColors = [
    for (var i = 0; i <= 64; i++)
      Color.fromRGBO(
        255,
        255,
        (255 - 15 * (1 - (2 * i / 64 - 1).abs())).round(),
        .85 * (1 - (2 * i / 64 - 1).abs()),
      ),
  ];
  static final _sweepStops = [for (var i = 0; i <= 64; i++) i / 64];
  static final _lockBody = RRect.fromRectAndRadius(
    const Rect.fromLTWH(33, 43.08, 14, 11),
    const Radius.circular(2.5),
  );
  static final _shackle = Path()
    ..addArc(
      Rect.fromCenter(center: const Offset(40, 42.08), width: 9, height: 12),
      math.pi,
      math.pi,
    );

  /// The warm glow behind the title as one opaque radial gradient (the Swift build computes it per pixel
  /// with its stops interpolated before premultiplying; these stops sample that curve).
  static ui.Gradient background(double width, double top) {
    const colors = [
      [150.0, 110, 40, .55],
      [60.0, 45, 20, .2],
      [14.0, 14, 16, 0.0],
    ];
    const base = [14.0, 14, 16];
    final out = <Color>[], stops = <double>[];
    const n = 24;
    for (var s = 0; s <= n; s++) {
      final d = s / n;
      final i = d < .45 ? 0 : 1, k = d < .45 ? d / .45 : (d - .45) / .55;
      final a = colors[i][3] + (colors[i + 1][3] - colors[i][3]) * k;
      int ch(int c) =>
          ((colors[i][c] + (colors[i + 1][c] - colors[i][c]) * k) * a +
                  base[c] * (1 - a) +
                  .5)
              .floor()
              .clamp(0, 255);
      out.add(Color.fromARGB(255, ch(0), ch(1), ch(2)));
      stops.add(d);
    }
    return ui.Gradient.radial(
      Offset(width / 2, top - 20),
      width * .9,
      out,
      stops,
    );
  }

  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _tile = Paint()..filterQuality = FilterQuality.medium;
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4;
  final _band = Paint()..blendMode = BlendMode.plus;
  final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  final _matrix = Float64List(20);
  ui.Gradient? _bg;
  double _bgW = -1, _bgTop = -1;

  static void _draw(Canvas c, ui.Image image, Rect dst, Paint paint) =>
      c.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        dst,
        paint,
      );

  static Offset position(int i, double width, double gridY) =>
      Offset(24 + (i % 4) * (80 + (width - 368) / 3), gridY + (i ~/ 4) * 156);

  void draw(
    Canvas c,
    Size size,
    double top,
    PixelTrophyChannels k,
    int shake,
    double shakeTime,
  ) {
    _bake();
    if (_bgW != size.width || _bgTop != top) {
      _bgW = size.width;
      _bgTop = top;
      _bg = background(size.width, top);
    }
    _fill.shader = _bg;
    c.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;
    final rowY = top + 186, gridY = rowY + 258;
    for (var i = 0; i < 3; i++) {
      final x = 24 + (i + k.shift) * 146;
      if (x <= size.width + 10)
        _draw(c, big[_T.recent[i]]!, Rect.fromLTWH(x, rowY, 128, 176), _image);
    }
    for (var i = 0; i < 8; i++) {
      final p = position(i, size.width, gridY);
      if (p.dy > size.height) continue;
      final sat = i == 0 ? 1.0 : (i == 1 ? k.colour : 0.0);
      final scale = i == 1 ? 1 + .08 * k.pulse : 1.0;
      final dx = i == shake && shakeTime >= 0 && shakeTime < .45
          ? math.sin(shakeTime * 40) * 5 * math.exp(-shakeTime * 7)
          : 0.0;
      c.save();
      c.translate(p.dx + 40 + dx, p.dy + 49);
      c.scale(scale);
      c.translate(-40, -49);
      final dim = _M.mix(.62, 1, sat);
      final a = (1 - sat) * .2126, b = (1 - sat) * .7152, d = (1 - sat) * .0722;
      _matrix
        ..[0] = (a + sat) * dim
        ..[1] = b * dim
        ..[2] = d * dim
        ..[5] = a * dim
        ..[6] = (b + sat) * dim
        ..[7] = d * dim
        ..[10] = a * dim
        ..[11] = b * dim
        ..[12] = (d + sat) * dim
        ..[18] = 1;
      _tile.colorFilter = ColorFilter.matrix(_matrix);
      final scene = _T.grid[i] + (i == 1 && k.colour > .02 ? '-color' : '');
      _draw(c, small[scene]!, const Rect.fromLTWH(0, 0, 80, 98), _tile);
      if (i == 1 && k.sweep >= 0 && k.sweep <= 1) {
        c.save();
        c.clipPath(sweepClip);
        final bx = -48 + k.sweep * 176;
        _band.shader = ui.Gradient.linear(
          Offset(bx - 24, 0),
          Offset(bx + 24, 39.2),
          _sweepColors,
          _sweepStops,
        );
        c.drawRect(const Rect.fromLTWH(0, 0, 80, 98), _band);
        _band.shader = null;
        c.restore();
      }
      final lock = i == 0
          ? 0.0
          : (i == 1 ? 1.0 - math.min(1.0, k.colour * 3) : 1.0);
      if (lock > .01) {
        _fill.color = rgb(0x1a1b20, .85 * lock);
        c.drawCircle(const Offset(40, 45.08), 15, _fill);
        _fill.color = rgb(0xd9dbe2, lock);
        c.drawRRect(_lockBody, _fill);
        final lift = i == 1 ? math.min(1.0, k.colour * 3) * 4 : 0.0;
        c.save();
        c.translate(0, -lift);
        _stroke.color = rgb(0xd9dbe2, lock);
        c.drawPath(_shackle, _stroke);
        c.restore();
      }
      c.restore();
    }
    if (k.fly > .001 && k.gone < .999) {
      final from = position(1, size.width, gridY);
      final x = _M.mix(from.dx + 40, 88, k.fly);
      final y =
          _M.mix(from.dy + 49, rowY + 88, k.fly) -
          math.sin(k.fly * math.pi) * 90;
      final scale =
          _M.mix(80 / 128, 1, _M.smooth(k.fly)) *
          (1 + k.bounce) *
          (1 - .25 * k.gone);
      c.save();
      c.translate(x, y);
      c.rotate(math.sin(k.fly * math.pi) * -10 * math.pi / 180);
      c.scale(scale);
      paintGroup(c, const Rect.fromLTWH(-90, -100, 180, 220), 1 - k.gone, () {
        _shadow.color = Color.fromRGBO(
          0,
          0,
          0,
          math.max(0, .45 * math.sin(k.fly * math.pi)),
        );
        c.drawRect(const Rect.fromLTWH(-54, -64, 108, 156), _shadow);
        _draw(
          c,
          big['tenfold']!,
          const Rect.fromLTWH(-64, -88, 128, 176),
          _image,
        );
      });
      c.restore();
    }
  }
}
