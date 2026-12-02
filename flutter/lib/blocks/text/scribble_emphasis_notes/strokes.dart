import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';
import 'page.dart';

typedef _M = ScribbleEmphasisNotesMotion;

/// One point of a mark: where, how wide, the share of the mark drawn when the pen is here, and whether the
/// pen drew its way here (false: it moved here in the air).
class ScribbleNode {
  ScribbleNode(this.x, this.y, this.width, this.share, this.down);
  final double x;
  final double y;
  final double width;
  double share;
  final bool down;
}

class _Stroke {
  _Stroke(this.points, this.widths, this.length);
  final List<Offset> points;
  final List<double> widths;
  final double length;
}

/// The marks as geometry (Swift's `ScribbleEmphasisNotesStrokes`): built once per layout, seeded, and drawn
/// by amount.
abstract final class ScribbleStrokes {
  static double _smoothstep(double a, double b, double v) {
    final u = _M.clamp((v - a) / (b - a), 0, 1);
    return u * u * (3 - 2 * u);
  }

  static double _dist(Offset a, Offset b) => (b - a).distance;

  /// Catmull-Rom through the points.
  static List<Offset> _curve(List<Offset> p) {
    if (p.length < 3) return p;
    final out = <Offset>[];
    for (var i = 0; i < p.length - 1; i++) {
      final p0 = p[math.max(i - 1, 0)],
          p1 = p[i],
          p2 = p[i + 1],
          p3 = p[math.min(i + 2, p.length - 1)];
      final steps = math.max(2, (_dist(p1, p2) / (_M.step * 0.5)).ceil());
      for (var s = 0; s < steps; s++) {
        final u = s / steps, u2 = u * u, u3 = u2 * u;
        double at(double a, double b, double c, double d) =>
            0.5 *
            (2 * b +
                (c - a) * u +
                (2 * a - 5 * b + 4 * c - d) * u2 +
                (3 * b - a - 3 * c + d) * u3);
        out.add(
          Offset(
            at(p0.dx, p1.dx, p2.dx, p3.dx),
            at(p0.dy, p1.dy, p2.dy, p3.dy),
          ),
        );
      }
    }
    out.add(p.last);
    return out;
  }

  /// The same line through points `step` apart.
  static List<Offset> _resample(List<Offset> p) {
    final out = [p[0]];
    var carried = 0.0;
    for (var i = 1; i < p.length; i++) {
      final a = p[i - 1], b = p[i];
      final d = _dist(a, b);
      if (d == 0) continue;
      var at = _M.step - carried;
      while (at <= d) {
        out.add(Offset(_M.mix(a.dx, b.dx, at / d), _M.mix(a.dy, b.dy, at / d)));
        at += _M.step;
      }
      carried = d - (at - _M.step);
    }
    if (_dist(p.last, out.last) > 0.2) out.add(p.last);
    return out;
  }

  /// A pen stroke: a hand's wobble across the line, pressure that swells in and flicks out.
  static _Stroke _ink(
    List<Offset> through,
    double width,
    double seed, {
    bool smooth = true,
  }) {
    final line = _resample(smooth ? _curve(through) : through);
    final phase = [
      _M.hash(seed) * 6.28,
      _M.hash(seed + 1) * 6.28,
      _M.hash(seed + 2) * 6.28,
    ];
    final lengths = [0.0];
    for (var i = 1; i < math.max(line.length, 1); i++) {
      lengths.add(lengths[i - 1] + _dist(line[i - 1], line[i]));
    }
    final length = math.max(lengths.last, 0.001);
    // Short strokes (a dot, an arrow head) wobble less.
    final wobble = _M.jitter * _M.clamp(length / 40, 0.15, 1);
    final points = <Offset>[];
    final widths = <double>[];
    for (var i = 0; i < line.length; i++) {
      final before = line[math.max(i - 1, 0)],
          after = line[math.min(i + 1, line.length - 1)];
      final d0 = _dist(before, after);
      final d = d0 == 0 ? 1.0 : d0;
      final s = lengths[i];
      final off =
          wobble *
          (0.6 * math.sin(s * 0.21 + phase[0]) +
              0.4 * math.sin(s * 0.47 + phase[1]));
      points.add(
        Offset(
          line[i].dx - ((after.dy - before.dy) / d) * off,
          line[i].dy + ((after.dx - before.dx) / d) * off,
        ),
      );
      final u = s / length;
      // A dot is pressed, not drawn: no taper.
      final pressure = length < 4
          ? 1.25
          : _M.mix(_M.taperIn, 1, _smoothstep(0, _M.taperInSpan, u)) *
                _M.mix(1, _M.taperOut, _smoothstep(1 - _M.taperOutSpan, 1, u));
      widths.add(
        width * pressure * (1 + _M.widthNoise * math.sin(s * 0.33 + phase[2])),
      );
    }
    return _Stroke(points, widths, length);
  }

  /// Flattens strokes into one mark; the pen takes `penLift` points of "air" between two strokes.
  static List<ScribbleNode> _pack(List<_Stroke> strokes) {
    final total =
        strokes.fold(0.0, (a, s) => a + s.length) +
        _M.penLift * (strokes.length - 1);
    final out = <ScribbleNode>[];
    var done = 0.0;
    for (final stroke in strokes) {
      var along = 0.0;
      for (var i = 0; i < stroke.points.length; i++) {
        if (i > 0) along += _dist(stroke.points[i - 1], stroke.points[i]);
        final p = stroke.points[i];
        out.add(
          ScribbleNode(
            p.dx,
            p.dy,
            stroke.widths[i],
            math.min((done + along) / total, 1),
            i != 0,
          ),
        );
      }
      done += stroke.length + _M.penLift;
    }
    if (out.isNotEmpty) out.last.share = 1;
    return out;
  }

  /// An ellipse round one band: a little over one turn, spiralling out so its end crosses its start.
  static List<ScribbleNode> circleMark(
    ScribbleBand band,
    double fontSize,
    double seed,
  ) {
    final cx = (band.x0 + band.x1) / 2, cy = band.base - fontSize * 0.3;
    final rx = (band.x1 - band.x0) / 2 + _M.circlePadX,
        ry = fontSize * _M.circleRy;
    const count = 72;
    final ct = math.cos(_M.circleTilt), st = math.sin(_M.circleTilt);
    final points = [
      for (var i = 0; i <= count; i++)
        () {
          final u = i / count;
          final angle = _M.circleStart + _M.circleTurns * 2 * math.pi * u;
          final r = 1 + _M.circleSpiral * (u - 0.5);
          final px = rx * r * math.cos(angle), py = ry * r * math.sin(angle);
          return Offset(cx + px * ct - py * st, cy + px * st + py * ct);
        }(),
    ];
    return _pack([_ink(points, _M.penWidth, seed, smooth: false)]);
  }

  /// A wave under each band, one stroke per line.
  static List<ScribbleNode> underlineMark(
    List<ScribbleBand> bands,
    double seed,
  ) {
    final strokes = <_Stroke>[];
    for (var n = 0; n < bands.length; n++) {
      final band = bands[n];
      final x0 = band.x0 - _M.waveOvershoot, x1 = band.x1 + _M.waveOvershoot;
      final phase = _M.hash(seed + n * 7) * 6.28;
      final points = <Offset>[];
      for (var x = x0; x <= x1; x += 1.5) {
        final u = (x - x0) / (x1 - x0);
        points.add(
          Offset(
            x,
            band.base +
                _M.waveDrop -
                _M.waveRise * u +
                _M.waveAmp *
                    math.sin((2 * math.pi * (x - x0)) / _M.waveLength + phase),
          ),
        );
      }
      strokes.add(_ink(points, _M.penWidth, seed + n * 13, smooth: false));
    }
    return _pack(strokes);
  }

  /// A brace in the margin, from [top] to [bottom], opening to the left of [x].
  static (List<ScribbleNode>, Offset) bracketMark(
    double x,
    double top,
    double bottom,
    double seed,
  ) {
    final curl = math.min(_M.braceCurl, (bottom - top) / 4);
    final mid = (top + bottom) / 2;
    final edge = x + _M.braceDepth;
    final nose = Offset(edge + _M.braceNose, mid);
    final points = [
      Offset(x, top),
      Offset(edge - 1, top + curl * 0.45),
      Offset(edge, top + curl),
      Offset(edge, mid - curl),
      Offset(edge + _M.braceNose * 0.5, mid - curl * 0.3),
      nose,
      Offset(edge + _M.braceNose * 0.5, mid + curl * 0.3),
      Offset(edge, mid + curl),
      Offset(edge, bottom - curl),
      Offset(edge - 1, bottom - curl * 0.45),
      Offset(x, bottom),
    ];
    return (_pack([_ink(points, _M.penWidth, seed)]), nose);
  }

  /// Handwriting, as strokes: x to the right, y down, 0 the top of a small letter and 1 the baseline.
  static const _letters = <String, (double, List<List<List<double>>>)>{
    'e': (
      0.95,
      [
        [
          [0.12, 0.54],
          [0.5, 0.5],
          [0.84, 0.4],
          [0.74, 0.1],
          [0.45, 0],
          [0.16, 0.2],
          [0.08, 0.55],
          [0.22, 0.88],
          [0.5, 1],
          [0.88, 0.8],
        ],
      ],
    ),
    'x': (
      0.9,
      [
        [
          [0.06, 0.02],
          [0.42, 0.48],
          [0.86, 1],
        ],
        [
          [0.84, 0],
          [0.48, 0.5],
          [0.04, 1],
        ],
      ],
    ),
    'a': (
      1.02,
      [
        [
          [0.82, 0.22],
          [0.6, 0.02],
          [0.3, 0.04],
          [0.1, 0.36],
          [0.12, 0.76],
          [0.36, 0.98],
          [0.66, 0.8],
          [0.83, 0.34],
        ],
        [
          [0.84, 0.02],
          [0.85, 0.6],
          [0.9, 0.92],
          [1.04, 0.97],
        ],
      ],
    ),
    'm': (
      1.45,
      [
        [
          [0.06, 0.02],
          [0.08, 0.5],
          [0.06, 1],
        ],
        [
          [0.08, 0.4],
          [0.2, 0.1],
          [0.4, 0.02],
          [0.58, 0.2],
          [0.62, 0.6],
          [0.62, 1],
        ],
        [
          [0.63, 0.4],
          [0.78, 0.1],
          [0.98, 0.02],
          [1.16, 0.2],
          [1.2, 0.6],
          [1.22, 1],
        ],
      ],
    ),
    '!': (
      0.4,
      [
        [
          [0.22, -0.78],
          [0.19, -0.1],
          [0.16, 0.5],
        ],
        [
          [0.14, 0.93],
          [0.17, 1],
        ],
      ],
    ),
  };

  /// A word in that hand, its baseline starting at (x, baseline), tilted about that point.
  static (List<ScribbleNode>, double) noteMark(
    String word,
    double x,
    double baseline,
    double seed,
  ) {
    final strokes = <_Stroke>[];
    final c = math.cos(_M.noteTilt), s = math.sin(_M.noteTilt);
    var pen = 0.0;
    var n = 0.0;
    for (final letter in word.split('')) {
      final glyph = _letters[letter];
      if (glyph == null) {
        pen += 0.6;
        continue;
      }
      // Each letter sits a touch high or low, as a hand writes.
      final bob = (_M.hash(seed + n * 3) - 0.5) * 0.12;
      for (final stroke in glyph.$2) {
        final points = [
          for (final g in stroke)
            () {
              final px = (pen + g[0]) * _M.noteXHeight,
                  py = (g[1] - 1 + bob) * _M.noteXHeight;
              return Offset(x + px * c - py * s, baseline + px * s + py * c);
            }(),
        ];
        strokes.add(_ink(points, _M.noteWidth, seed + n * 17 + strokes.length));
      }
      pen += glyph.$1 + _M.noteGap;
      n += 1;
    }
    return (_pack(strokes), (pen - _M.noteGap) * _M.noteXHeight);
  }

  /// A curved shaft through the points and a two-stroke head at its end.
  static List<ScribbleNode> arrowMark(List<Offset> through, double seed) {
    final shaft = _ink(through, _M.penWidth, seed);
    final tip = shaft.points.last;
    final back = shaft.points[math.max(shaft.points.length - 4, 0)];
    final angle = math.atan2(back.dy - tip.dy, back.dx - tip.dx);
    final head = [
      for (var i = 0; i < 2; i++)
        () {
          final turn = i == 0 ? -_M.headSpread : _M.headSpread;
          return _ink(
            [
              Offset(
                tip.dx + _M.headLength * math.cos(angle + turn),
                tip.dy + _M.headLength * math.sin(angle + turn),
              ),
              Offset(
                tip.dx + _M.headLength * 0.4 * math.cos(angle + turn * 0.8),
                tip.dy + _M.headLength * 0.4 * math.sin(angle + turn * 0.8),
              ),
              tip,
            ],
            _M.penWidth,
            seed + 5 + i,
            smooth: false,
          );
        }(),
    ];
    return _pack([shaft, ...head]);
  }

  // Drawing.

  /// Draws [amount] (0…1) of a mark, from its start. The width is set per segment: that is the taper.
  /// [paint] carries the colour and the round cap.
  static void drawInk(
    Canvas canvas,
    Paint paint,
    List<ScribbleNode> data,
    double amount,
  ) {
    if (amount <= 0.0005 || data.length < 2) return;
    for (var i = 1; i < data.length; i++) {
      final a = data[i - 1], b = data[i];
      if (a.share >= amount) break;
      if (!b.down) continue;
      var x1 = b.x, y1 = b.y;
      if (b.share > amount) {
        final k = (amount - a.share) / (b.share - a.share);
        x1 = _M.mix(a.x, b.x, k);
        y1 = _M.mix(a.y, b.y, k);
      }
      paint.strokeWidth = (a.width + b.width) / 2;
      canvas.drawLine(Offset(a.x, a.y), Offset(x1, y1), paint);
    }
  }

  /// Where a highlight's leading edge is when [amount] of it is drawn: (x, baseline).
  static (double, double) bandHead(List<ScribbleBand> bands, double amount) {
    var total = 0.0;
    for (final b in bands) {
      total += b.x1 - b.x0;
    }
    var left = _M.clamp(amount, 0, 1) * total;
    for (var i = 0; i < bands.length; i++) {
      final band = bands[i];
      final w = band.x1 - band.x0;
      if (left <= w || i == bands.length - 1)
        return (band.x0 + math.min(left, w), band.base);
      left -= w;
    }
    return (0, 0);
  }

  /// Draws [amount] (0…1) of a highlighter swipe over the bands, line after line. The edges wobble with a
  /// seeded hash of the position along the line, so the part already drawn never changes as the swipe grows.
  /// [fill] and [streak] are multiply paints; [path] is reused.
  static void drawHighlight(
    Canvas canvas,
    Color tint,
    List<ScribbleBand> bands,
    double fontSize,
    double seed,
    double amount,
    Paint fill,
    Paint streak,
    Path path,
  ) {
    if (amount <= 0.0005) return;
    var total = 0.0;
    for (final b in bands) {
      total += b.x1 - b.x0;
    }
    var left = _M.clamp(amount, 0, 1) * total;
    fill.color = tint.withValues(alpha: _M.bandOpacity);
    streak
      ..color = tint.withValues(alpha: _M.bandStreak)
      ..strokeWidth = fontSize * 0.24;
    for (var i = 0; i < bands.length; i++) {
      if (left <= 0.01) continue;
      final band = bands[i];
      final x0 = band.x0 - _M.bandPadX;
      final full = band.x1 + _M.bandPadX - x0;
      final shown = math.min(left / (full - 2 * _M.bandPadX), 1) * full;
      left -= full - 2 * _M.bandPadX;
      final top = band.base - _M.bandUp * fontSize,
          bottom = band.base + _M.bandDown * fontSize;
      final steps = math.max(1, (shown / _M.bandStep).ceil());
      path.reset();
      // The nib is a chisel: both ends lean.
      for (var k = 0; k <= steps; k++) {
        final x = x0 + math.min(k * _M.bandStep, shown);
        final y = top + (_M.hash(seed + i * 31 + k) - 0.5) * 2 * _M.bandWobble;
        if (k == 0) {
          path.moveTo(x + _M.bandSlant, y);
        } else {
          path.lineTo(x + (k == steps ? _M.bandSlant : 0), y);
        }
      }
      for (var k = steps; k >= 0; k--) {
        final x = x0 + math.min(k * _M.bandStep, shown);
        final y =
            bottom +
            (_M.hash(seed + i * 31 + k + 400) - 0.5) * 2 * _M.bandWobble;
        path.lineTo(x, y);
      }
      path.close();
      canvas.drawPath(path, fill);
      // Where the nib pressed harder, the ink is a little deeper.
      final y = band.base + _M.bandDown * fontSize * 0.2;
      canvas.drawLine(
        Offset(x0 + _M.bandSlant, y),
        Offset(x0 + shown, y),
        streak,
      );
    }
  }
}
