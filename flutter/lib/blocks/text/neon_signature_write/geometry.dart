import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'outlines.dart';

/// One word of the sign: its text and the colours its tube burns in once lit.
class NeonSignatureWriteWord {
  const NeonSignatureWriteWord(this.text, this.start, this.end, this.glow);

  /// Its outline comes from [neonSignatureOutlines], keyed by this text.
  final String text;

  /// The fill runs from [start] (left) to [end] (right), 0xRRGGBB.
  final int start, end;

  /// The halo round the letters and the light it throws on the wall.
  final int glow;

  static const samples = [
    NeonSignatureWriteWord('Afterglow', 0xFFC35C, 0xFF4A2B, 0xFF6A2C),
    NeonSignatureWriteWord('Midnight', 0x3A6DFF, 0x40D2FF, 0x2F7BFF),
    NeonSignatureWriteWord('Daydream', 0xFF5CE0, 0xFF3C6C, 0xFF3BB4),
  ];
}

/// A spark thrown from a pen head.
class NeonSpark {
  NeonSpark(
    this.layer,
    this.at,
    this.origin,
    this.vx,
    this.vy,
    this.life,
    this.length,
    this.width,
    this.white,
  );

  /// The tube (0 mint, 1 rose) whose head throws it, and how far round the contour that head is then.
  final int layer;
  final double at;
  final Offset origin;
  final double vx, vy, life, length, width;
  final bool white;
}

/// One closed outline piece of a glyph, in screen points.
class NeonContour {
  NeonContour(this.path, this.metric, this.delay, this.sparks);
  final Path path;
  final ui.PathMetric metric;

  /// Where along the word the contour starts, 0 (left) to 1 (right): later contours start later.
  final double delay;
  final List<NeonSpark> sparks;
}

class NeonWordShape {
  NeonWordShape(this.fill, this.contours, this.box, this.centre);
  final Path fill;
  final List<NeonContour> contours;

  /// The word's box before it is tilted, and the tilt's centre.
  final Rect box;
  final Offset centre;
}

/// The outlines of the sign's words laid out for a screen size (Swift `NeonSignatureWriteGeometry`):
/// every contour of every glyph (the tubes trace these), the filled word, and the sparks.
class NeonSignatureWriteGeometry {
  /// The sign leans up to the right.
  static const tilt = -8.0 * math.pi / 180;

  static List<NeonWordShape> layout(
    List<NeonSignatureWriteWord> words,
    Size size,
  ) {
    final raws = [
      for (final w in words)
        _contours(neonSignatureOutlines[w.text] ?? const []),
    ];
    final boxes = [for (final r in raws) _tightBounds(r)];
    // One scale for every word, so the widest one (tilted) fits between 28 pt margins.
    final angle = tilt.abs();
    var widest = 1.0;
    for (final b in boxes) {
      widest = math.max(
        widest,
        b.width * math.cos(angle) + b.height * math.sin(angle),
      );
    }
    final scale = math.min((size.width - 56) / widest, 1.9);
    final centre = Offset(size.width / 2, size.height * .45);
    final out = <NeonWordShape>[];
    for (var index = 0; index < raws.length; index++) {
      final b = boxes[index];
      final m = Float64List(16);
      final c = math.cos(tilt) * scale, s = math.sin(tilt) * scale;
      // translate(centre) · rotate(tilt) · scale · translate(-mid)
      m[0] = c;
      m[1] = s;
      m[4] = -s;
      m[5] = c;
      m[10] = 1;
      m[15] = 1;
      m[12] = centre.dx - c * b.center.dx + s * b.center.dy;
      m[13] = centre.dy - s * b.center.dx - c * b.center.dy;
      final fill = Path();
      final contours = <NeonContour>[];
      for (var k = 0; k < raws[index].length; k++) {
        final raw = raws[index][k];
        final path = raw.transform(m);
        fill.addPath(path, Offset.zero);
        final metric = path.computeMetrics().first;
        final rb = _tightBounds([raw]);
        final delay = (rb.left - b.left) / math.max(b.width, 1);
        contours.add(
          NeonContour(
            path,
            metric,
            delay,
            _sparks(metric, index * 997 + k * 31),
          ),
        );
      }
      final box = Rect.fromCenter(
        center: centre,
        width: b.width * scale,
        height: b.height * scale,
      );
      out.add(NeonWordShape(fill, contours, box, centre));
    }
    return out;
  }

  /// The word's path split at every move: one closed outline per piece (tiny ones dropped).
  static List<Path> _contours(List<double> v) {
    final out = <Path>[];
    Path? cur;
    var i = 0;
    while (i < v.length) {
      switch (v[i].toInt()) {
        case 0:
          if (cur != null) out.add(cur);
          cur = Path()..moveTo(v[i + 1], v[i + 2]);
          i += 3;
        case 1:
          cur!.lineTo(v[i + 1], v[i + 2]);
          i += 3;
        case 2:
          cur!.quadraticBezierTo(v[i + 1], v[i + 2], v[i + 3], v[i + 4]);
          i += 5;
        case 3:
          cur!.cubicTo(
            v[i + 1],
            v[i + 2],
            v[i + 3],
            v[i + 4],
            v[i + 5],
            v[i + 6],
          );
          i += 7;
        default:
          cur!.close();
          i += 1;
      }
    }
    if (cur != null) out.add(cur);
    return [
      for (final p in out)
        if (_tightBounds([p]).width + _tightBounds([p]).height > .5) p,
    ];
  }

  /// CoreGraphics' `boundingBoxOfPath` (the curves, not their control points), sampled.
  static Rect _tightBounds(List<Path> paths) {
    var l = double.infinity,
        t = double.infinity,
        r = -double.infinity,
        b = -double.infinity;
    for (final p in paths) {
      for (final m in p.computeMetrics()) {
        final n = math.max(8, (m.length * 4).ceil());
        for (var i = 0; i <= n; i++) {
          final q = m.getTangentForOffset(m.length * i / n)!.position;
          l = math.min(l, q.dx);
          t = math.min(t, q.dy);
          r = math.max(r, q.dx);
          b = math.max(b, q.dy);
        }
      }
    }
    return l.isFinite ? Rect.fromLTRB(l, t, r, b) : Rect.zero;
  }

  /// Three sparks per tube head on each contour, from a seeded hash so every loop throws the same ones.
  static List<NeonSpark> _sparks(ui.PathMetric metric, int seed) => [
    for (var k = 0; k < 6; k++) _spark(metric, seed, k),
  ];

  static NeonSpark _spark(ui.PathMetric metric, int seed, int k) {
    double r(int salt) => random(seed * 13 + k * 7 + salt);
    final at = ((k ~/ 2) + .15 + .7 * r(1)) / 3;
    final origin =
        metric.getTangentForOffset(metric.length * at)?.position ?? Offset.zero;
    final angle = r(2) * 2 * math.pi;
    final speed = 26 + 90 * r(3);
    return NeonSpark(
      k % 2,
      at,
      origin,
      math.cos(angle) * speed,
      math.sin(angle) * speed - 30,
      .32 + .3 * r(4),
      2 + 6 * r(5),
      1.4 + 1.2 * r(6),
      r(8) < .6,
    );
  }

  /// A 32-bit integer hash mapped to 0..<1; the same in every stack.
  static double random(int n) {
    var x = n & 0xFFFFFFFF;
    x ^= x >> 16;
    x = (x * 0x7feb352d) & 0xFFFFFFFF;
    x ^= x >> 15;
    x = (x * 0x846ca68b) & 0xFFFFFFFF;
    x ^= x >> 16;
    return x / 4294967296;
  }
}
