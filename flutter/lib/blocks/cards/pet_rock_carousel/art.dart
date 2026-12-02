import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

typedef _M = PetRockCarouselMotion;

const _dir = 'lib/blocks/cards/pet_rock_carousel';
const _tau = math.pi * 2;

/// mulberry32, bit for bit as in the React Native version (PetRockCarouselRandom).
class PetRockRandom {
  PetRockRandom(int seed) : _t = seed & 0xFFFFFFFF;
  int _t;

  static int _mul(int a, int b) =>
      ((a & 0xFFFFFFFF) * (b & 0xFFFFFFFF)) & 0xFFFFFFFF;

  double next() {
    _t = (_t + 0x6d2b79f5) & 0xFFFFFFFF;
    var r = _mul(_t ^ (_t >> 15), 1 | _t);
    r = ((r + _mul(r ^ (r >> 7), 61 | r)) & 0xFFFFFFFF) ^ r;
    return (r ^ (r >> 14)) / 4294967296;
  }
}

abstract final class PetRockShapes {
  static Path rock(int seed, double aspect) {
    final rand = PetRockRandom(seed);
    final corners = 7 + (rand.next() * 4).floor();
    final pts = <(double, double, double)>[];
    for (var k = 0; k < corners; k++) {
      final angle = ((k + (rand.next() - .5) * .5) / corners) * _tau;
      final radius = .86 + rand.next() * .16;
      final x = math.cos(angle) * radius, y = math.sin(angle) * radius;
      var a = math.atan2(y, x);
      if (a < 0) a += _tau;
      pts.add((a, x, y));
    }
    pts.sort((p, q) => p.$1.compareTo(q.$1));
    final lumps = [
      for (final n in const [2.0, 3.0, 4.0, 5.0])
        (n, (rand.next() * .05) / math.sqrt(n * .5), rand.next() * _tau),
    ];
    final ripplePhase = rand.next() * _tau;
    const samples = 120;
    final radii = List<double>.filled(samples, 0);
    for (var j = 0; j < samples; j++) {
      final theta = j / samples * _tau;
      var k = pts.indexWhere((p) => p.$1 > theta) - 1;
      if (k == -2) k = -1;
      if (k < 0) k = pts.length - 1;
      final p1 = pts[k], p2 = pts[(k + 1) % pts.length];
      final ex = p2.$2 - p1.$2, ey = p2.$3 - p1.$3;
      final dx = math.cos(theta), dy = math.sin(theta);
      final den = dx * ey - dy * ex;
      final line = den.abs() < 1e-6 ? 1.0 : (p1.$2 * ey - p1.$3 * ex) / den;
      var round = .95;
      for (final l in lumps) {
        round += l.$2 * math.sin(l.$1 * theta + l.$3);
      }
      round += .006 * math.sin(23 * theta + ripplePhase);
      radii[j] = .55 * math.min(1.1, math.max(.7, line)) + .45 * round;
    }
    final path = Path();
    for (var j = 0; j < samples; j++) {
      var sum = 0.0;
      for (var o = -3; o <= 3; o++) {
        sum += radii[(j + o + samples) % samples];
      }
      final r = sum / 7, theta = j / samples * _tau;
      final x = math.cos(theta) * r * 100;
      var y = math.sin(theta) * r * 100 * aspect;
      final base = 66 * aspect;
      if (y > base) y = base + (y - base) * .5;
      j == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path..close();
  }

  static (Path, Path) speckles(int seed) {
    final rand = PetRockRandom(seed * 7 + 3);
    final dark = Path(), light = Path();
    for (var k = 0; k < 70; k++) {
      final angle = rand.next() * _tau;
      final distance = math.sqrt(rand.next()) * 94;
      final radius = .5 + rand.next() * rand.next() * 2.2;
      (k % 3 == 0 ? light : dark).addOval(
        Rect.fromCircle(
          center: Offset(
            math.cos(angle) * distance,
            math.sin(angle) * distance,
          ),
          radius: radius,
        ),
      );
    }
    return (dark, light);
  }

  /// The absolute SVG commands the faces use (M, L, C, Q, Z).
  static Path svg(String d) {
    final path = Path();
    var command = 'M';
    final n = <double>[];
    void flush() {
      var i = 0;
      switch (command) {
        case 'M':
          if (n.length >= 2) {
            path.moveTo(n[0], n[1]);
            for (i = 2; i + 1 < n.length; i += 2) {
              path.lineTo(n[i], n[i + 1]);
            }
          }
        case 'L':
          for (; i + 1 < n.length; i += 2) {
            path.lineTo(n[i], n[i + 1]);
          }
        case 'C':
          for (; i + 5 < n.length; i += 6) {
            path.cubicTo(
              n[i],
              n[i + 1],
              n[i + 2],
              n[i + 3],
              n[i + 4],
              n[i + 5],
            );
          }
        case 'Q':
          for (; i + 3 < n.length; i += 4) {
            path.quadraticBezierTo(n[i], n[i + 1], n[i + 2], n[i + 3]);
          }
        case 'Z':
          path.close();
      }
      n.clear();
    }

    for (final token in d.split(' ')) {
      final v = double.tryParse(token);
      if (v != null) {
        n.add(v);
      } else if (token.isNotEmpty) {
        flush();
        command = token[0];
        if (command == 'Z') {
          flush();
          command = ' ';
        }
      }
    }
    flush();
    return path;
  }
}

class PetRockEye {
  const PetRockEye(this.x, this.y, this.r);
  final double x, y, r;
}

/// The faces painted on the rocks, in rock units (PetRockCarouselFaces).
abstract final class PetRockFaces {
  static const eyes = [
    [PetRockEye(-30, -30, 25), PetRockEye(22, -28, 22)],
    <PetRockEye>[],
    <PetRockEye>[],
    [PetRockEye(-22, -46, 15), PetRockEye(12, -48, 14)],
    [PetRockEye(-27, -40, 19), PetRockEye(23, -41, 18)],
    <PetRockEye>[],
  ];
  static const pupil = .55, pupilTravel = .38;
  static const _ink = Color(0xFF17171A);
  static final _heart = PetRockShapes.svg(
    'M 0 64 C -40 36 -84 8 -84 -24 C -84 -52 -60 -70 -37 -70 C -19 -70 -6 -59 0 -47 C 6 -59 19 -70 37 -70 C 60 -70 84 -52 84 -24 C 84 8 40 36 0 64 Z',
  );
  static final _giddyMouth = PetRockShapes.svg(
    'M -48 0 C -30 -6 30 -6 48 0 C 48 50 -48 50 -48 0 Z',
  );
  static final _giddyThroat = PetRockShapes.svg(
    'M -37 7 C -22 3 22 3 37 7 C 35 38 -35 38 -37 7 Z',
  );
  static final _giddyTongue = PetRockShapes.svg(
    'M -21 34 C -18 21 18 21 21 34 C 13 41 -13 41 -21 34 Z',
  );

  static const _love = TextStyle(
    fontFamily: 'AvenirNextCondensed-Heavy',
    fontFamilyFallback: ['Avenir Next Condensed', 'Avenir Next'],
    fontWeight: FontWeight.w800,
    fontSize: 46,
  );
  static const _tag = TextStyle(
    fontFamily: 'ArialRoundedMTBold',
    fontFamilyFallback: ['Arial Rounded MT Bold'],
    fontWeight: FontWeight.w700,
    fontSize: 58,
  );
  static const _zed = TextStyle(
    fontFamily: 'AvenirNext-Heavy',
    fontFamilyFallback: ['Avenir Next'],
    fontWeight: FontWeight.w800,
    fontSize: 26,
  );

  static Paint _paint(
    Color color,
    double opacity,
    double sigma,
    double? stroke, {
    StrokeCap cap = StrokeCap.round,
  }) {
    final p = Paint()
      ..isAntiAlias = true
      ..color = color.withValues(alpha: color.a * opacity);
    if (sigma > .05) p.maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    if (stroke != null) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = cap
        ..strokeJoin = StrokeJoin.round;
    }
    return p;
  }

  static void _spray(Canvas c, Path path, Color color, [double? width]) {
    c.drawPath(path, _paint(color, .35, 5, width == null ? null : width + 7));
    c.drawPath(path, _paint(color, 1, .7, width));
  }

  static void _sprayD(Canvas c, String d, Color color, [double? width]) =>
      _spray(c, PetRockShapes.svg(d), color, width);

  static TextPainter _text(
    String s,
    TextStyle style, {
    Paint? foreground,
    Color? color,
  }) => TextPainter(
    text: TextSpan(
      text: s,
      style: foreground != null
          ? style.copyWith(foreground: foreground)
          : style.copyWith(color: color),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  static void _atBaseline(Canvas c, TextPainter p, double x, double y) {
    p.paint(
      c,
      Offset(x, y - p.computeDistanceToActualBaseline(TextBaseline.alphabetic)),
    );
    p.dispose();
  }

  static void _lettering(
    Canvas c,
    String s,
    TextStyle style,
    double x,
    double y,
    Color fill,
    Color outline,
    double width,
  ) {
    final stroke = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round;
    final shadow = Paint()
      ..color = outline.withValues(alpha: .5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    _atBaseline(c, _text(s, style, foreground: shadow), x + 2.5, y + 3);
    _atBaseline(c, _text(s, style, foreground: stroke), x, y);
    _atBaseline(c, _text(s, style, color: fill), x, y);
  }

  static double _width(String s, TextStyle style) {
    final p = _text(s, style, color: _ink);
    final w = p.width;
    p.dispose();
    return w;
  }

  static void paint(int face, Canvas c) {
    switch (face) {
      case 0:
        const blue = Color(0xFF3A8ED8);
        _sprayD(
          c,
          'M -82 -18 C -78 -64 -28 -88 16 -84 C 54 -80 80 -58 86 -14',
          blue,
          7,
        );
        _sprayD(c, 'M -70 -6 C -66 -48 -24 -70 14 -68', blue, 3);
        _sprayD(
          c,
          'M -56 28 C -62 4 -22 -6 -16 18 C -10 42 -46 52 -40 30 C -34 10 2 2 10 24 C 18 44 -6 54 0 34 C 6 10 40 6 46 28 C 50 48 24 56 30 38 C 34 22 60 22 64 40',
          _ink,
          4.5,
        );
        _sprayD(c, 'M -52 54 C -20 64 22 66 58 54', _ink, 3.5);
      case 1:
        const yellow = Color(0xFFF1C42E), brown = Color(0xFF2A1F14);
        c.drawOval(
          const Rect.fromLTWH(-70, -66, 140, 140),
          _paint(yellow, .35, 6, null),
        );
        c.drawOval(
          const Rect.fromLTWH(-64, -60, 128, 128),
          _paint(yellow, 1, .8, null),
        );
        _sprayD(c, 'M -46 -28 L -12 -12', brown, 8);
        _sprayD(c, 'M 46 -30 L 12 -12', brown, 8);
        c.drawOval(
          const Rect.fromLTWH(-28, -8, 12, 16),
          _paint(brown, 1, 0, null),
        );
        c.drawOval(
          const Rect.fromLTWH(16, -8, 12, 16),
          _paint(brown, 1, 0, null),
        );
        _sprayD(c, 'M -27 38 Q 0 14 27 38', brown, 7);
      case 2:
        _spray(c, _heart, const Color(0xFFD8343B));
        c.drawPath(_heart, _paint(const Color(0xFF9D1C24), .6, 2, 3));
        final width = _width('LOVE', _love);
        c.save();
        c.rotate(-.08);
        _atBaseline(c, _text('LOVE', _love, color: _ink), -width / 2, 8);
        c.restore();
        _sprayD(c, 'M -40 24 Q 0 34 44 20', _ink, 4);
      case 3:
        c.save();
        c.rotate(-.12);
        final width = _width('blub', _tag);
        _lettering(
          c,
          'blub',
          _tag,
          -width / 2,
          24,
          const Color(0xFF47B8C6),
          const Color(0xFF0F2F3B),
          9,
        );
        _sprayD(c, 'M -58 40 C -30 50 30 48 60 34', const Color(0xFF0F2F3B), 3);
        c.restore();
      case 4:
        _spray(c, _giddyMouth, const Color(0xFF8B3F99));
        c.drawPath(_giddyThroat, _paint(const Color(0xFF3A1346), 1, 0, null));
        c.drawPath(_giddyTongue, _paint(const Color(0xFFE37B9C), 1, 0, null));
        _sprayD(c, 'M -60 -6 Q -54 -14 -46 -10', const Color(0xFF2D8C5C), 5);
        _sprayD(c, 'M 60 -6 Q 54 -14 46 -10', const Color(0xFF2D8C5C), 5);
      default:
        _sprayD(c, 'M -44 -14 Q -27 2 -10 -14', _ink, 5);
        _sprayD(c, 'M 10 -14 Q 27 2 44 -14', _ink, 5);
        _sprayD(
          c,
          'M -40 -8 L -45 -1 M -27 -5 L -28 3 M -15 -8 L -11 -1',
          _ink,
          2.5,
        );
        _sprayD(c, 'M 15 -8 L 11 -1 M 27 -5 L 28 3 M 40 -8 L 45 -1', _ink, 2.5);
        const rosy = Color(0xFFEC8A8A);
        c.drawOval(
          const Rect.fromLTWH(-52, 4, 24, 24),
          _paint(rosy, .75, 6, null),
        );
        c.drawOval(
          const Rect.fromLTWH(28, 4, 24, 24),
          _paint(rosy, .75, 6, null),
        );
        c.drawOval(
          const Rect.fromLTWH(-7, 26, 14, 17),
          _paint(_ink, 1, 0, 4, cap: StrokeCap.butt),
        );
        const cream = Color(0xFFF4F1EA);
        _lettering(c, 'z', _zed, 30, -42, cream, _ink, 4);
        c.save();
        c.translate(52, -56);
        c.scale(.72, .72);
        _lettering(c, 'z', _zed, 0, 0, cream, _ink, 4);
        c.restore();
    }
  }

  /// The still part of the googly eyes: shadow, white dome and rim.
  static void domes(int face, Canvas c) {
    for (final e in eyes[face]) {
      final x = e.x, y = e.y, r = e.r;
      c.drawOval(
        Rect.fromLTWH(x + 1 - r, y + 3 - r, r * 2, r * 2),
        _paint(const Color.fromRGBO(30, 22, 14, .45), 1, 3.5, null),
      );
      c.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(x - r * .3, y - r * .35),
            r * 1.35,
            const [Color(0xFFFFFFFF), Color(0xFFF3F1EC), Color(0xFFC7C3BB)],
            const [0, .55, 1],
          ),
      );
      c.drawCircle(
        Offset(x, y),
        r - .5,
        _paint(
          const Color.fromRGBO(0, 0, 0, .22),
          1,
          0,
          1,
          cap: StrokeCap.butt,
        ),
      );
    }
  }
}

/// Stone photos (bundled crops of the Unsplash photos Swift downloads) and the grain texture.
abstract final class PetRockResources {
  static final photos = <ui.Image>[];
  static ui.Image? grain;
  static Future<void>? _loading;
  static bool get ready => grain != null && photos.length == petRocks.length;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (var i = 0; i < petRocks.length; i++) {
      final data = await rootBundle.load('$_dir/assets/stone-$i.jpg');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      photos.add((await codec.getNextFrame()).image);
    }
    const side = 1080; // 360 rock units at 3 px each, as Swift
    final bytes = await Isolate.run(() => _grainPixels(side, 3));
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: side,
      height: side,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    grain = (await codec.getNextFrame()).image;
    descriptor.dispose();
    codec.dispose();
  }

  /// Two octave sums of gradient noise in grey: a coarse mottling and a fine grain.
  static Uint8List _grainPixels(int side, double pixelsPerUnit) {
    final noise = _Noise(11);
    final out = Uint8List(side * side * 4);
    for (var py = 0; py < side; py++) {
      for (var px = 0; px < side; px++) {
        final x = px / pixelsPerUnit, y = py / pixelsPerUnit;
        final coarse = noise.fractal(x * .035, y * .035, 3);
        final fine = noise.fractal(x * .45 + 37.1, y * .45 + 11.7, 2);
        final g = .5 + .5 * .58 * (coarse + fine);
        final v = (g * 255).clamp(0, 255).toInt();
        final i = (py * side + px) * 4;
        out[i] = out[i + 1] = out[i + 2] = v;
        out[i + 3] = 255;
      }
    }
    return out;
  }
}

class _Noise {
  _Noise(int seed) {
    final rand = PetRockRandom(seed);
    final p = List<int>.generate(256, (i) => i);
    for (var i = 255; i > 0; i--) {
      final j = (rand.next() * (i + 1)).floor();
      final t = p[i];
      p[i] = p[j];
      p[j] = t;
    }
    for (var i = 0; i < 512; i++) {
      perm[i] = p[i & 255];
    }
  }

  final perm = Int32List(512);

  static double _grad(int hash, double x, double y) => switch (hash & 7) {
    0 => x + y,
    1 => -x + y,
    2 => x - y,
    3 => -x - y,
    4 => x,
    5 => -x,
    6 => y,
    _ => -y,
  };

  double noise(double x, double y) {
    final fx = x.floorToDouble(), fy = y.floorToDouble();
    final xi = fx.toInt() & 255, yi = fy.toInt() & 255;
    final xf = x - fx, yf = y - fy;
    final u = xf * xf * xf * (xf * (xf * 6 - 15) + 10);
    final v = yf * yf * yf * (yf * (yf * 6 - 15) + 10);
    final aa = perm[perm[xi] + yi], ab = perm[perm[xi] + yi + 1];
    final ba = perm[perm[xi + 1] + yi], bb = perm[perm[xi + 1] + yi + 1];
    final x1 =
        _grad(aa, xf, yf) + (_grad(ba, xf - 1, yf) - _grad(aa, xf, yf)) * u;
    final x2 =
        _grad(ab, xf, yf - 1) +
        (_grad(bb, xf - 1, yf - 1) - _grad(ab, xf, yf - 1)) * u;
    return (x1 + (x2 - x1) * v) * .7;
  }

  double fractal(double x, double y, int octaves) {
    var sum = 0.0, amp = 1.0, f = 1.0;
    for (var i = 0; i < octaves; i++) {
      sum += noise(x * f, y * f) * amp;
      amp *= .5;
      f *= 2;
    }
    return sum;
  }
}

class _RockLayers {
  _RockLayers(this.path, this.shadow, this.shade);
  final Path path;
  final ui.Image shadow, shade;
}

/// The baked layers (PetRockCarouselArt) and the per-frame drawing of a rock.
class PetRockArt {
  static const box = Rect.fromLTRB(-120, -120, 120, 120);
  static const shadowBox = Rect.fromLTRB(-125, 20, 125, 160);
  static const grainSide = 360.0;

  final _rocks = <_RockLayers>[];
  final _paint = List<ui.Image?>.filled(_M.faceCount, null);
  final _domes = List<ui.Image?>.filled(_M.faceCount, null);
  double _pixels = 0;

  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _fill = Paint();
  final _photo = Paint()
    ..filterQuality = FilterQuality.medium
    ..blendMode = BlendMode.softLight
    ..colorFilter = const ColorFilter.matrix([
      .2, .62, .06, 0, .06 * 255, //
      .2, .62, .06, 0, .06 * 255,
      .2, .62, .06, 0, .06 * 255,
      0, 0, 0, 1, 0,
    ]);
  final _grain = Paint()
    ..filterQuality = FilterQuality.medium
    ..blendMode = BlendMode.overlay;
  final _pupil = Paint();
  final _layer = Paint();

  void dispose() {
    for (final r in _rocks) {
      r.shadow.dispose();
      r.shade.dispose();
    }
    _rocks.clear();
    for (var i = 0; i < _M.faceCount; i++) {
      _paint[i]?.dispose();
      _domes[i]?.dispose();
      _paint[i] = _domes[i] = null;
    }
    _pixels = 0;
  }

  static ui.Image _render(
    Rect rect,
    double scale,
    void Function(Canvas c) draw,
  ) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)
      ..scale(scale)
      ..translate(-rect.left, -rect.top);
    draw(c);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      math.max(1, (rect.width * scale).round()),
      math.max(1, (rect.height * scale).round()),
    );
    picture.dispose();
    return image;
  }

  /// Bakes everything that never moves on a rock, [pixels] pixels per rock unit.
  void prepare(double pixels) {
    if (_pixels == pixels) return;
    dispose();
    _pixels = pixels;
    for (final rock in petRocks) {
      final path = PetRockShapes.rock(rock.seed, rock.aspect);
      final speckles = PetRockShapes.speckles(rock.seed);
      final shade = _render(box, pixels * .8, (c) => _shade(c, path, speckles));
      final shadow = _render(
        shadowBox,
        pixels * .5,
        (c) => _groundShadow(c, rock.aspect),
      );
      _rocks.add(_RockLayers(path, shadow, shade));
    }
    for (var face = 0; face < _M.faceCount; face++) {
      _paint[face] = _render(box, pixels, (c) => PetRockFaces.paint(face, c));
      if (PetRockFaces.eyes[face].isNotEmpty) {
        _domes[face] = _render(box, pixels, (c) => PetRockFaces.domes(face, c));
      }
    }
  }

  static void _groundShadow(Canvas c, double aspect) {
    c.drawOval(
      Rect.fromLTWH(-78, 78 * aspect, 156, 30),
      Paint()
        ..color = const Color.fromRGBO(70, 56, 40, .3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    c.drawOval(
      Rect.fromLTWH(-52, 84 * aspect, 104, 14),
      Paint()
        ..color = const Color.fromRGBO(50, 40, 28, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
  }

  static void _shade(Canvas c, Path path, (Path, Path) speckles) {
    c.save();
    c.clipPath(path);
    c.drawPath(
      speckles.$1,
      Paint()..color = const Color.fromRGBO(35, 28, 22, .38),
    );
    c.drawPath(
      speckles.$2,
      Paint()..color = const Color.fromRGBO(255, 255, 255, .32),
    );
    c.drawRect(
      box,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-36, -48),
          165,
          const [
            Color.fromRGBO(255, 255, 255, .34),
            Color.fromRGBO(255, 255, 255, .05),
            Color.fromRGBO(20, 14, 8, .2),
            Color.fromRGBO(20, 14, 8, .55),
          ],
          const [0, .38, .7, 1],
        ),
    );
    c.drawPath(
      path,
      Paint()
        ..color = const Color.fromRGBO(40, 30, 20, .34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    c.translate(4, 5);
    c.drawPath(
      path,
      Paint()
        ..color = const Color.fromRGBO(255, 255, 255, .22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    c.restore();
  }

  static Color _alpha(double a) =>
      Color.fromRGBO(255, 255, 255, a.isNaN ? 0 : a.clamp(0.0, 1.0));

  /// One painted rock: ground shadow, stone, face paint, grain and shading, then the googly eyes.
  void drawRock(
    Canvas canvas,
    int index,
    PetRockEngine engine,
    PetRockLayout layout,
    bool reduced,
  ) {
    if (_rocks.length <= index || !PetRockResources.ready) return;
    final layers = _rocks[index];
    final rock = petRocks[index];
    final p = index - engine.scroll.value;
    final e = engine.intro.value;
    final opacity = index == 0
        ? 1.0
        : _M.clamp(e, 0, 1) * _M.clamp(4 - p.abs(), 0, 1);
    if (opacity <= .001) return;

    var x = layout.width / 2, y = layout.slotY(p), scale = layout.slotScale(p);
    final titleScale = _M.titleRock / layout.big;
    if (index == 0) {
      x = layout.titleX + (x - layout.titleX) * e;
      y = layout.titleY + (y - layout.titleY) * e;
      scale = titleScale + (scale - titleScale) * e;
    } else if (!reduced) {
      y += (1 - _M.clamp(e, 0, 1)) * layout.height * .7;
    }
    final front = math.max(0.0, 1 - p.abs() * 2);
    final sq = engine.squash.value * front;
    final morph = engine.morphs[index];
    final m = morph.mix.value;
    final pop = reduced
        ? 1.0
        : 1 + _M.morphPop * 4 * m * (1 - m) * (morph.morphing ? 1 : 0);
    final swing = reduced ? 0.0 : _M.clamp(p, -1.5, 1.5) * .12;

    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(rock.tilt + swing + engine.wobble.value * front * _M.wobble);
    final s = layout.big / 200 * scale;
    canvas.scale(s, s);
    canvas.translate(0, 90 * rock.aspect);
    canvas.scale((1 + _M.squashX * sq) * pop, (1 - _M.squashY * sq) * pop);
    canvas.translate(0, -90 * rock.aspect);

    _image.color = _alpha(opacity);
    _drawImage(canvas, layers.shadow, shadowBox, _image);

    canvas.save();
    canvas.clipPath(layers.path);
    _fill.color = Color(0xFF000000 | rock.tone).withValues(alpha: opacity);
    canvas.drawRect(box, _fill);
    final photo = PetRockResources.photos[index];
    const side = 200 * _M.photoZoom;
    final w = photo.width.toDouble(), h = photo.height.toDouble();
    final fill = math.max(side / w, side / h);
    _photo.color = _alpha(opacity * .75);
    _drawImage(
      canvas,
      photo,
      Rect.fromLTWH(-w * fill / 2, -h * fill / 2, w * fill, h * fill),
      _photo,
    );
    _faceSlot(canvas, morph, false, opacity, index, false, engine);
    _faceSlot(canvas, morph, true, opacity, index, false, engine);
    final grain = PetRockResources.grain!;
    final shift = ((rock.seed * 37) % 100).toDouble();
    _grain.color = _alpha(opacity * _M.grainOpacity);
    _drawImage(
      canvas,
      grain,
      Rect.fromLTWH(
        -grainSide / 2 + shift - 50,
        -grainSide / 2 + 50 - shift,
        grainSide,
        grainSide,
      ),
      _grain,
    );
    _image.color = _alpha(opacity);
    _drawImage(canvas, layers.shade, box, _image);
    canvas.restore();

    _faceSlot(canvas, morph, false, opacity, index, true, engine);
    _faceSlot(canvas, morph, true, opacity, index, true, engine);
    canvas.restore();
  }

  static void _drawImage(Canvas c, ui.Image image, Rect dst, Paint paint) =>
      c.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        dst,
        paint,
      );

  /// A face slot: sharp when it is the one showing, or faded and blurred during a morph.
  void _faceSlot(
    Canvas c,
    PetRockMorph morph,
    bool slotB,
    double opacity,
    int index,
    bool stickers,
    PetRockEngine engine,
  ) {
    final face = slotB ? morph.b : morph.a;
    if (stickers && _domes[face] == null) return;
    if (!morph.morphing) {
      if (morph.showB != slotB) return;
      _drawFace(c, face, opacity, stickers, engine);
      return;
    }
    final m = morph.mix.value;
    final alpha = slotB ? m : 1 - m;
    if (alpha <= .002) return;
    final sigma = (slotB ? 1 - m : m) * _M.morphBlur;
    _layer
      ..color = _alpha(opacity * alpha)
      ..imageFilter = sigma > .05
          ? ui.ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.decal,
            )
          : null;
    c.saveLayer(box.inflate(30), _layer);
    _drawFace(c, face, 1, stickers, engine);
    c.restore();
  }

  void _drawFace(
    Canvas c,
    int face,
    double alpha,
    bool stickers,
    PetRockEngine engine,
  ) {
    _image.color = _alpha(alpha);
    if (!stickers) {
      _drawImage(c, _paint[face]!, box, _image);
      return;
    }
    _drawImage(c, _domes[face]!, box, _image);
    for (final eye in PetRockFaces.eyes[face]) {
      final r = eye.r;
      _pupil.color = const Color(0xFF0C0C0D).withValues(alpha: alpha);
      c.drawCircle(
        Offset(
          eye.x + engine.px * r * PetRockFaces.pupilTravel,
          eye.y + engine.py * r * PetRockFaces.pupilTravel,
        ),
        r * PetRockFaces.pupil,
        _pupil,
      );
      _pupil.color = Color.fromRGBO(255, 255, 255, .8 * alpha);
      c.drawOval(
        Rect.fromLTWH(eye.x - r * .62, eye.y - r * .72, r * .55, r * .32),
        _pupil,
      );
    }
  }
}
