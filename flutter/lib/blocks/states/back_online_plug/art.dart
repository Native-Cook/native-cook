import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// The plug and the socket photos (Swift's `BackOnlinePlug-plug-back.png` / `-socket-front.png`).
abstract final class BackOnlinePlugResources {
  static ui.Image? plug, socket;
  static Future<void>? _loading;
  static bool get ready => plug != null && socket != null;
  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/states/back_online_plug/assets/$name.png',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  static Future<void> _load() async {
    plug = await _image('plug-back');
    socket = await _image('socket-front');
  }
}

/// Where things stand on a screen of any size: x is centred on a 393 pt column, y scales with the
/// height of an 852 pt screen (Swift's `BackOnlinePlugArt.Layout`).
class BackOnlinePlugLayout {
  BackOnlinePlugLayout(Size size)
    : ox = (size.width - 393) / 2,
      fy = size.height / 852,
      height = size.height;

  final double ox, fy, height;
  double get sx => ox + 196.5;
  double get sy => 560 * fy;

  /// The plug face's centre and diameter.
  (double, double, double) geometry(BackOnlinePlugFrame f) {
    final scale = 1 + .42 * math.max(f.z, 0) + .3 * math.min(f.z, 0);
    return (
      sx - 64 * f.a + 4 * f.sway,
      sy + 92 * f.a + 2 * f.sway,
      138 * scale,
    );
  }

  bool plugHit(Offset p, BackOnlinePlugFrame f) {
    final (x, y, face) = geometry(f);
    return (p - Offset(x, y)).distance <= face / 2 + 16;
  }

  bool buttonHit(Offset p) =>
      p.dx >= ox + 32 &&
      p.dx <= ox + 361 &&
      p.dy >= 772 * fy - 6 &&
      p.dy <= 772 * fy + 64;

  Rect heading() => Rect.fromLTWH(ox + 30, 100 * fy, 300, 300 * fy);

  Rect action(bool on) =>
      Rect.fromLTWH(ox + 32, 772 * fy, on ? 160 : 329, on ? 44 : 58);
}

const _noKern = [
  FontFeature.disable('kern'),
  FontFeature.disable('liga'),
  FontFeature.disable('calt'),
];

TextStyle _style(String family, double size, Color color, [double track = 0]) =>
    TextStyle(
      fontFamily: 'BackOnlinePlug$family',
      fontSize: size,
      color: color,
      letterSpacing: track,
      fontFeatures: _noKern,
    );

/// The headline words, baked once per pixel ratio as white masks: they are squashed per frame, and
/// 78 pt glyphs drawn under a changing scale would churn the glyph atlas.
class _TitleBake {
  _TitleBake(this.dpr) {
    for (final word in _words) {
      final p = TextPainter(
        text: TextSpan(
          text: word,
          style: _style(
            'BarlowCondensedExtraBold',
            78,
            const Color(0xFFFFFFFF),
            4,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final baseline = p.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      final w = p.width + 2 * _pad, h = p.height + 2 * _pad;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(dpr);
      p.paint(canvas, const Offset(_pad, _pad));
      final picture = recorder.endRecording();
      images[word] = picture.toImageSync((w * dpr).ceil(), (h * dpr).ceil());
      picture.dispose();
      // Half the tracking sits before the first glyph; the source starts its pen at x.
      boxes[word] = Rect.fromLTWH(-_pad - 2, -baseline - _pad, w, h);
      p.dispose();
    }
  }

  static const _pad = 8.0;
  static const _words = ['BACK', 'ON', 'LINE.', 'STILL', 'OFF'];
  final double dpr;
  final images = <String, ui.Image>{};
  final boxes = <String, Rect>{};

  void dispose() {
    for (final i in images.values) {
      i.dispose();
    }
  }
}

class BackOnlinePlugArt {
  _TitleBake? _bake;

  static final _fill = Paint();
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _plateShadow = Paint()
    ..color = const Color(0x47000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10 / 3);
  static final _spark = Paint()
    ..style = PaintingStyle.stroke
    ..blendMode = BlendMode.plus;
  static final _rays = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..blendMode = BlendMode.plus;

  /// Drops the baked words (fonts arrived, or the pixel ratio changed).
  void dropText() {
    _bake?.dispose();
    _bake = null;
  }

  void dispose() => dropText();

  static Color _c(double r, double g, double b, [double k = 1, double a = 1]) =>
      Color.fromRGBO(
        math.min(255, (r * k).round()),
        math.min(255, (g * k).round()),
        math.min(255, (b * k).round()),
        a,
      );

  void draw(Canvas c, Size size, BackOnlinePlugFrame f, double dpr) {
    final l = BackOnlinePlugLayout(size);
    final centre = Offset(l.sx, l.sy);
    _fill
      ..shader = ui.Gradient.radial(
        centre,
        620,
        [
          _c(f.wallR, f.wallG, f.wallB, 1.18),
          _c(f.wallR, f.wallG, f.wallB, .78),
        ],
        const [20 / 620, 1],
      )
      ..color = const Color(0xFFFFFFFF);
    c.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;

    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(l.sx - 105 + 6, l.sy - 105 + 10, 210, 210),
        const Radius.circular(18),
      ),
      _plateShadow,
    );
    final socket = BackOnlinePlugResources.socket;
    if (socket != null) {
      c.drawImageRect(
        socket,
        Rect.fromLTWH(0, 0, socket.width.toDouble(), socket.height.toDouble()),
        Rect.fromLTWH(l.sx - 105, l.sy - 105, 210, 210 * 639 / 640),
        _image,
      );
    }

    final (gx, gy, face) = l.geometry(f);
    final top = gy - face / 2, h = face * 723 / 419, depth = math.max(f.z, 0.0);
    final radius = face / 2 * .98;
    _fill
      ..color = Color.fromRGBO(0, 0, 0, .45 - .2 * depth)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, (3 + 16 * depth) / 3);
    c.drawCircle(
      Offset(gx + 4 + 18 * depth, gy + 6 + 28 * depth),
      radius,
      _fill,
    );
    _fill.maskFilter = null;

    final cw = face * 54 / 419,
        ccx = gx - face / 2 + face * 208.5 / 419,
        cableTop = top + h - 4;
    if (cableTop < l.height) {
      _fill
        ..shader = ui.Gradient.linear(
          Offset(ccx - cw / 2, 0),
          Offset(ccx + cw / 2, 0),
          [_c(217, 217, 215), _c(244, 244, 242), _c(189, 189, 187)],
          const [0, .35, 1],
        )
        ..color = const Color(0xFFFFFFFF);
      c.drawRect(
        Rect.fromLTWH(ccx - cw / 2, cableTop, cw, l.height - cableTop),
        _fill,
      );
      _fill.shader = null;
    }
    final plug = BackOnlinePlugResources.plug;
    if (plug != null) {
      c.drawImageRect(
        plug,
        Rect.fromLTWH(0, 0, plug.width.toDouble(), plug.height.toDouble()),
        Rect.fromLTWH(gx - face / 2, top, face, h),
        _image,
      );
    }

    if (f.spark > 0 && f.spark < 1) {
      final s = f.spark;
      final r = face / 2 + 4 + 22 * s;
      _spark
        ..color = _c(255, 246, 176, 1, .9 * (1 - s))
        ..strokeWidth = 3 * (1 - s) + .5;
      c.drawCircle(Offset(gx, gy), r, _spark);
      _rays.color = _c(255, 246, 176, 1, 1 - s);
      final r0 = face / 2 + 6 + 16 * s, r1 = r0 + 14 * (1 - s) + 3;
      for (var i = 0; i < 10; i++) {
        final a = i / 10 * 6.283 + .2;
        final ca = math.cos(a), sa = math.sin(a);
        c.drawLine(
          Offset(gx + ca * r0, gy + sa * r0),
          Offset(gx + ca * r1, gy + sa * r1),
          _rays,
        );
      }
    }

    if (_bake?.dpr != dpr) {
      dropText();
      _bake = _TitleBake(dpr);
    }
    final bake = _bake!;
    const ys = [150.0, 224, 298];
    const onWords = ['BACK', 'ON', 'LINE.'],
        offWords = ['STILL', 'OFF', 'LINE.'];
    for (var i = 0; i < 3; i++) {
      final u = BackOnlinePlugMotion.clamp(f.flip * 1.6 - i * .3);
      final alpha = (u - .5).abs() * 2;
      if (alpha <= 0) continue;
      final word = u >= .5 ? onWords[i] : offWords[i];
      final image = bake.images[word]!;
      _image.color = Color.fromRGBO(255, 255, 255, alpha);
      c
        ..save()
        ..translate(l.ox + 30, ys[i] * l.fy)
        ..scale(1, math.max(.05, alpha))
        ..drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          bake.boxes[word]!,
          _image,
        )
        ..restore();
    }
    _image.color = const Color(0xFFFFFFFF);

    final on = f.flip >= .5;
    // Designer correction: subtitle ink changes with its text, not at the earlier live beat.
    final line = textPainter(
      on ? 'Your 3 drafts are syncing now.' : 'Plug back in to sync 3 drafts.',
      _style('InterMedium', 16, on ? _c(166, 215, 182) : _c(169, 181, 174)),
    );
    paintBaseline(c, line, l.ox + 32, 350 * l.fy);
    final y = 772 * l.fy;
    _fill.color = Color.fromRGBO(255, 255, 255, on ? .14 : 1);
    c.drawRRect(
      RRect.fromRectAndRadius(l.action(on), Radius.circular(on ? 22 : 29)),
      _fill,
    );
    if (on) {
      final chip = textPainter(
        'Syncing ${f.chip} of 3',
        _style('InterSemiBold', 15, const Color(0xFFFFFFFF)),
      );
      paintBaseline(c, chip, l.ox + 54, y + 28);
    } else {
      final label = textPainter(
        'Try again',
        _style('InterSemiBold', 17, _c(31, 58, 42)),
      );
      paintBaseline(c, label, l.ox + 196.5 - label.width / 2, y + 35);
    }
  }
}
