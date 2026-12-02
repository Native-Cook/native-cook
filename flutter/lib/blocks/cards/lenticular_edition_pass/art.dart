import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// LenticularEditionPassResources: the two prints (with grain), the guarded lens atlas, the paper
/// backdrop and the lens program, made once.
abstract final class LenticularEditionPassResources {
  static ui.FragmentProgram? program;
  static ui.Image? atlas, paper;
  static List<ui.Image> art = const [];
  static Future<void>? _loading;

  static bool get ready =>
      program != null && atlas != null && paper != null && art.length == 2;

  static Future<void> load() => _loading ??= _load();

  static const _artRects = [
    Rect.fromLTWH(8.5, 1, 333, 211),
    Rect.fromLTWH(8.5, 214, 333, 211),
  ];

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/cards/lenticular_edition_pass/lenticular_edition_pass.frag',
    );
    final a = await _makeArt(false);
    final b = await _makeArt(true);
    art = [a, b];
    atlas = _makeAtlas(art);
    paper = await _makePaper();
  }

  static ui.Shader _linear(List<int> colors, Offset from, Offset to) =>
      ui.Gradient.linear(
        from,
        to,
        [for (final c in colors) rgb(c)],
        colors.length > 2
            ? [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)]
            : null,
      );

  /// One print at 512 x 324 pt, rasterised at 2x, then the grain.
  static Future<ui.Image> _makeArt(bool viewB) async {
    final rec = ui.PictureRecorder();
    final g = Canvas(rec)..scale(2);
    g.drawRect(
      const Rect.fromLTWH(0, 0, 512, 324),
      Paint()
        ..shader = _linear(
          const [0x10232F, 0x243D55, 0x314C68],
          const Offset(70, 18),
          const Offset(465, 324),
        ),
    );
    // Soft fog: Gaussian alpha with a zero-alpha, zero-slope tail.
    final stops = [for (var i = 0; i <= 32; i++) i / 32];
    final fog = [
      for (final r in stops)
        rgb(
          0xA9C6D4,
          .12 * math.exp(-4.5 * r * r) * (1 - _smooth((r - .75) / .25)),
        ),
    ];
    g
      ..save()
      ..translate(267, 162)
      ..scale(176, 114)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()..shader = ui.Gradient.radial(Offset.zero, 1, fog, stops),
      )
      ..restore();
    if (viewB) {
      // Three porcelain arches on one baseline.
      for (final (w, h) in const [
        (176.0, 164.0),
        (130.0, 132.0),
        (84.0, 100.0),
      ]) {
        final x = 270 - w / 2, top = 242 - h;
        final path = Path()
          ..moveTo(x, 242)
          ..lineTo(x, top + w / 2)
          ..cubicTo(x, top - w / 6, x + w, top - w / 6, x + w, top + w / 2)
          ..lineTo(x + w, 242);
        g.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 24
            ..strokeCap = StrokeCap.butt
            ..shader = _linear(
              const [0xF0E9DA, 0xC7D5DF, 0x647B92],
              Offset(x, top),
              Offset(x + w, 255),
            ),
        );
      }
      g.drawOval(
        const Rect.fromLTWH(106, 188, 44, 44),
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(128, 210),
            28,
            [rgb(0xF2D3A0), rgb(0xCFA568), rgb(0x765438)],
            const [0, .58, 1],
            TileMode.clamp,
            null,
            const Offset(120, 201),
          ),
      );
    } else {
      g
        ..save()
        ..clipPath(Path()..addOval(const Rect.fromLTWH(178, 75, 164, 164)))
        ..drawRect(
          const Rect.fromLTWH(178, 75, 164, 164),
          Paint()
            ..shader = _linear(
              const [0xF0E9DA, 0xC7D5DF, 0x647B92],
              const Offset(215, 80),
              const Offset(322, 236),
            ),
        )
        ..translate(260, 157)
        ..rotate(-math.pi / 5)
        ..drawRect(
          const Rect.fromLTWH(-11, -115, 22, 230),
          Paint()..color = rgb(0x4774B7),
        )
        ..restore();
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15;
      g
        ..save()
        ..translate(260, 157)
        ..rotate(-22 * math.pi / 180)
        ..drawOval(
          const Rect.fromLTWH(-159, -48, 318, 96),
          ring..color = rgb(0xB8CDD8, .72),
        )
        ..drawOval(
          const Rect.fromLTWH(-125, -77, 250, 154),
          ring..color = rgb(0x8BA7BD, .76),
        )
        ..restore();
      g.drawRect(
        const Rect.fromLTWH(68, 83, 39, 161),
        Paint()
          ..shader = _linear(
            const [0x708899, 0x334E66, 0x21394B],
            const Offset(68, 83),
            const Offset(109, 247),
          ),
      );
      g.drawPath(
        Path()
          ..moveTo(68.5, 244)
          ..lineTo(68.5, 83.5)
          ..lineTo(106.5, 83.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65
          ..color = rgb(0xB9CAD1, .26),
      );
    }
    final picture = rec.endRecording();
    final raw = await picture.toImage(1024, 648);
    picture.dispose();
    final data = (await raw.toByteData())!;
    raw.dispose();
    final bytes = data.buffer.asUint8List();
    _grain(bytes, 1024, 648, 5.61, opaqueOnly: false);
    return _decode(bytes, 1024, 648);
  }

  static double _smooth(double x) {
    final q = x < 0 ? 0.0 : (x > 1 ? 1.0 : x);
    return q * q * (3 - 2 * q);
  }

  static int _hash(int x, int y, int width) {
    var seed = ((x + y * width) * 1664525 + 1013904223) & 0xFFFFFFFF;
    seed ^= seed >> 13;
    seed = (seed * 2246822519) & 0xFFFFFFFF;
    seed ^= seed >> 16;
    return seed;
  }

  static void _grain(
    Uint8List bytes,
    int width,
    int height,
    double amplitude, {
    required bool opaqueOnly,
  }) {
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final noise = ((_hash(x, y, width) & 65535) / 65535 - .5) * amplitude;
        final o = (y * width + x) * 4;
        for (var c = 0; c < 3; c++) {
          bytes[o + c] = (bytes[o + c] + noise).round().clamp(0, 255);
        }
      }
    }
  }

  static Future<ui.Image> _decode(Uint8List bytes, int width, int height) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      bytes,
      width,
      height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  /// Both prints in a 350 x 426 pt atlas at 3x, one source texel replicated through every gutter.
  static ui.Image _makeAtlas(List<ui.Image> originals) {
    final rec = ui.PictureRecorder();
    final g = Canvas(rec)..scale(3);
    final p = Paint()..filterQuality = FilterQuality.medium;
    for (var i = 0; i < 2; i++) {
      final s = originals[i], r = _artRects[i];
      final w = s.width.toDouble(), h = s.height.toDouble();
      g.drawImageRect(s, Rect.fromLTWH(0, 0, w, h), r, p);
      g.drawImageRect(
        s,
        Rect.fromLTWH(0, 0, 1, h),
        Rect.fromLTWH(0, r.top, r.left, r.height),
        p,
      );
      g.drawImageRect(
        s,
        Rect.fromLTWH(w - 1, 0, 1, h),
        Rect.fromLTWH(r.right, r.top, 350 - r.right, r.height),
        p,
      );
      g.drawImageRect(
        s,
        Rect.fromLTWH(0, 0, w, 1),
        Rect.fromLTWH(r.left, r.top - 1, r.width, 1),
        p,
      );
      g.drawImageRect(
        s,
        Rect.fromLTWH(0, h - 1, w, 1),
        Rect.fromLTWH(r.left, r.bottom, r.width, 1),
        p,
      );
    }
    final picture = rec.endRecording();
    final image = picture.toImageSync(1050, 1278);
    picture.dispose();
    return image;
  }

  /// The warm paper behind the card: a centre lift and a fixed grain, one pixel per point.
  static Future<ui.Image> _makePaper() {
    const width = 393, height = 1024;
    final bytes = Uint8List(width * height * 4);
    const ends = [(237.0, 247.0), (239.0, 248.0), (233.0, 242.0)];
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final dx = (x - 196.5) / 330, dy = (y - 345) / 650;
        final center = math.max(0.0, 1 - math.sqrt(dx * dx + dy * dy)),
            weight = center * center;
        final noise = ((_hash(x, y, width) & 65535) / 65535 - .5) * 5.1;
        final o = (y * width + x) * 4;
        for (var c = 0; c < 3; c++) {
          final e = ends[c];
          bytes[o + c] = (e.$1 + (e.$2 - e.$1) * weight + noise).round().clamp(
            0,
            255,
          );
        }
        bytes[o + 3] = 255;
      }
    }
    return _decode(bytes, width, height);
  }
}
