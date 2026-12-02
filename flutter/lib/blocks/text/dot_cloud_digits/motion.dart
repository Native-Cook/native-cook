import 'dart:math' as math;
import 'dart:ui';

import 'digits.dart';

/// A number on the screen: the figure, its name (whose letters draw it) and a caption.
typedef DotCloudStat = ({String value, String word, String caption});

const dotCloudSamples = <DotCloudStat>[
  (value: '29', word: 'TWENTY-NINE', caption: 'runs before 8 am'),
  (value: '12', word: 'TWELVE', caption: 'new routes mapped'),
  (value: '64', word: 'SIXTY-FOUR', caption: 'kilometres on trails'),
];

/// Named numbers and pure functions for Dot Cloud Digits (from the Swift block).
abstract final class DotCloudMotion {
  static const loop = 9.0;
  static const slot = 3.0;
  static const hold = 1.2;
  static const transition = 1.8;
  static const maxDelay = .3;
  static const particles = 150;
  static const stars = 56;
  static const letterSize = 10.5;

  /// Largest figure height; the figures share one scale so that "12" is not bigger than "64".
  static const maxHeight = 300.0;

  /// A seeded number in 0..<1 (the same 32-bit integer hash in every stack).
  static double hash(int i, int salt) {
    var x = (i * 374761393 + salt * 668265263) & 0xFFFFFFFF;
    x = ((x ^ (x >> 13)) * 1274126177) & 0xFFFFFFFF;
    x = x ^ (x >> 16);
    return x / 4294967296;
  }

  static double ease(double t) => 1 - math.pow(1 - t, 3).toDouble();

  static double easeInOut(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
}

typedef _M = DotCloudMotion;

/// The figure's outline at 1 pt per em, y down, from the glyphs placed by their advances.
class DotCloudOutline {
  DotCloudOutline(String text) {
    var x = 0.0;
    for (final ch in text.split('')) {
      final ops = dotCloudDigitPaths[ch];
      if (ops != null) _flatten(ops, x);
      x += dotCloudDigitPaths['${ch}a']?.first ?? 0;
    }
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final c in contours) {
      for (final p in c) {
        minX = math.min(minX, p.dx);
        maxX = math.max(maxX, p.dx);
        minY = math.min(minY, p.dy);
        maxY = math.max(maxY, p.dy);
      }
    }
    bounds = contours.isEmpty
        ? const Rect.fromLTWH(0, 0, 1, 1)
        : Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  final contours = <List<Offset>>[];
  late final Rect bounds;

  /// Polylines of the contours (curves cut into 16 straight pieces), each closed back to its start.
  void _flatten(List<double> ops, double dx) {
    Offset at(int i) => Offset(ops[i] + dx, -ops[i + 1]);
    var current = <Offset>[];
    var last = Offset.zero;
    var i = 0;
    while (i < ops.length) {
      switch (ops[i].toInt()) {
        case 0:
          if (current.length > 1) contours.add(current);
          last = at(i + 1);
          current = [last];
          i += 3;
        case 1:
          last = at(i + 1);
          current.add(last);
          i += 3;
        case 2:
          final c = at(i + 1), p = at(i + 3);
          for (var k = 1; k <= 16; k++) {
            final t = k / 16, u = 1 - t;
            current.add(last * (u * u) + c * (2 * u * t) + p * (t * t));
          }
          last = p;
          i += 5;
        case 3:
          final c1 = at(i + 1), c2 = at(i + 3), p = at(i + 5);
          for (var k = 1; k <= 16; k++) {
            final t = k / 16, u = 1 - t;
            current.add(
              last * (u * u * u) +
                  c1 * (3 * u * u * t) +
                  c2 * (3 * u * t * t) +
                  p * (t * t * t),
            );
          }
          last = p;
          i += 7;
        default:
          if (current.isNotEmpty) {
            current.add(current.first);
            last = current.first;
          }
          i += 1;
      }
    }
    if (current.length > 1) contours.add(current);
  }

  static double _length(List<Offset> c) {
    var sum = 0.0;
    for (var j = 0; j + 1 < c.length; j++) {
      sum += (c[j + 1] - c[j]).distance;
    }
    return sum;
  }

  static Offset _pointOn(List<Offset> c, double distance) {
    var walked = 0.0;
    for (var j = 0; j + 1 < c.length; j++) {
      final seg = (c[j + 1] - c[j]).distance;
      if (walked + seg >= distance && seg > 0) {
        return Offset.lerp(c[j], c[j + 1], (distance - walked) / seg)!;
      }
      walked += seg;
    }
    return c.last;
  }

  /// [count] points spread evenly along all the contours: each gets its share of the total length
  /// (rounded; the longest takes the remainder), its points in the middle of equal steps.
  List<Offset> sample(int count) {
    final lengths = [for (final c in contours) _length(c)];
    final total = lengths.fold(0.0, (a, b) => a + b);
    final counts = [for (final l in lengths) (l / total * count).round()];
    final diff = count - counts.fold<int>(0, (a, b) => a + b);
    var longest = 0;
    for (var i = 1; i < lengths.length; i++) {
      if (lengths[i] > lengths[longest]) longest = i;
    }
    if (counts.isNotEmpty) counts[longest] += diff;
    final points = <Offset>[];
    for (var ci = 0; ci < contours.length; ci++) {
      if (counts[ci] <= 0) continue;
      final step = lengths[ci] / counts[ci];
      for (var k = 0; k < counts[ci]; k++) {
        points.add(_pointOn(contours[ci], (k + .5) * step));
      }
    }
    return points;
  }
}

/// A background letter.
typedef DotCloudStar = ({
  Offset point,
  double scale,
  double base,
  int cycles,
  double phase,
});

/// Everything about the figures that depends only on the screen size: where each letter sits in
/// each number, its cloud point and delay, and the background letters.
class DotCloudShapes {
  DotCloudShapes(List<DotCloudStat> stats, this.size) {
    final outlines = [for (final s in stats) DotCloudOutline(s.value)];
    var maxW = 1e-6, maxH = 1e-6;
    for (final o in outlines) {
      maxW = math.max(maxW, o.bounds.width);
      maxH = math.max(maxH, o.bounds.height);
    }
    scale = math.min((size.width - 64) / maxW, _M.maxHeight / maxH);
    centerY = size.height * .45;
    captionTop = centerY + maxH * scale / 2 + 44;

    for (final outline in outlines) {
      final b = outline.bounds;
      final origin = Offset(
        size.width / 2 - b.center.dx * scale,
        centerY - b.center.dy * scale,
      );
      targets.add([
        for (final p in outline.sample(_M.particles)) origin + p * scale,
      ]);
    }
    cloudCenter = Offset(size.width / 2, centerY + 70);
    for (var i = 0; i < _M.particles; i++) {
      final r = _M.hash(i, 1), a = _M.hash(i, 2), y = _M.hash(i, 3);
      final spread = .35 + .65 * math.sqrt(r);
      cloud.add(
        Offset(
          cloudCenter.dx + (a * 2 - 1) * (size.width * .44) * spread,
          cloudCenter.dy + (y * 2 - 1) * 48 * spread,
        ),
      );
      delay.add(_M.hash(i, 4) * _M.maxDelay);
    }
    // Background letters below the header and anywhere but on the caption's band.
    final lower = captionTop - 12, upper = captionTop + 64;
    for (var i = 0; i < _M.stars; i++) {
      var y = 104 + _M.hash(i, 6) * (size.height - 164);
      if (y >= lower && y <= upper) {
        y = y - lower < upper - y
            ? lower - 4 - (y - lower)
            : upper + 4 + (upper - y);
      }
      stars.add((
        point: Offset(12 + _M.hash(i, 5) * (size.width - 24), y),
        scale: .8 + .25 * _M.hash(i, 7),
        base: .12 + .18 * _M.hash(i, 8),
        cycles: 1 + (_M.hash(i, 9) * 3).toInt(),
        phase: _M.hash(i, 10) * 2 * math.pi,
      ));
    }
    for (final s in stats) {
      words.add([
        for (final ch in s.word.split(''))
          if (RegExp('[A-Za-z]').hasMatch(ch)) ch,
      ]);
    }
    letters = ({for (final w in words) ...w}.toList())..sort();
  }

  final Size size;
  late final double scale, centerY, captionTop;
  final targets = <List<Offset>>[];
  final cloud = <Offset>[];
  late final Offset cloudCenter;
  final delay = <double>[];
  final stars = <DotCloudStar>[];
  final words = <List<String>>[];
  late final List<String> letters;

  /// The last [travel] result (kept in fields so the frame loop allocates nothing).
  double x = 0, y = 0;

  /// A curve from [a] to [b] that passes the cloud point halfway, the cloud turning as it goes;
  /// the point lands in [x], [y].
  void travel(int i, Offset a, Offset b, double s) {
    final c0 = cloud[i];
    final angle = .55 * s;
    final dx = c0.dx - cloudCenter.dx, dy = (c0.dy - cloudCenter.dy) * 3;
    final cs = math.cos(angle), sn = math.sin(angle);
    final rx = dx * cs - dy * sn, ry = dx * sn + dy * cs;
    final cx = cloudCenter.dx + rx, cy = cloudCenter.dy + ry / 3;
    final kx = 2 * cx - (a.dx + b.dx) / 2, ky = 2 * cy - (a.dy + b.dy) / 2;
    final u = 1 - s;
    x = u * u * a.dx + 2 * s * u * kx + s * s * b.dx;
    y = u * u * a.dy + 2 * s * u * ky + s * s * b.dy;
  }
}
