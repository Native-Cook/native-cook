import 'dart:math' as math;
import 'dart:ui';

// The bent glass of the sign: every tube as a smooth curve, defined by hand (a port of
// NeonSignFlickerTubes.swift, number for number). Each letter is one or two tubes, each tube a
// list of knots (in x-height units: baseline at y = 0, the top of the x-height at y = -1, y down)
// that a centripetal Catmull-Rom spline runs through. A tube becomes a list of cubic segments
// [x0, y0, c1x, c1y, c2x, c2y, x1, y1] in sign points.

/// One lit piece of the sign: a letter, a part of the glass, or a swash.
class NsfPiece {
  NsfPiece(
    this.word,
    this.tone,
    this.tubes,
    this.box,
    this.order,
    this.endStart,
    this.endEnd,
  );

  /// 0 = "open", 1 = "late", 2 = the glass.
  final int word;

  /// 0 rose, 1 ice cyan, 2 amber, 3 lime.
  final int tone;
  List<List<double>> tubes;
  Rect box;
  final int order;

  /// Whether the glass is blacked out at the start / end of its first tube (the electrodes).
  final bool endStart, endEnd;
}

typedef _Knot = (double, double);

class _Glyph {
  const _Glyph(this.tubes, this.advance);
  final List<List<_Knot>> tubes;
  final double advance;
}

abstract final class NsfTubes {
  /// The size of one x-height unit on the sign, in pt.
  static const double unit = 41;
  static const double _slant = .24;

  // dart format off
  static const _glyphs = <String, _Glyph>{
  'o': _Glyph([[ (0.62, -0.98), (0.3, -0.98), (0.07, -0.72), (0.04, -0.3), (0.24, -0.02), (0.52, -0.05), (0.72, -0.36), (0.71, -0.76), (0.6, -0.96), (0.49, -0.93), (0.56, -0.83), (0.78, -0.84), (1.0, -0.92), ]], 1.02),
  'p': _Glyph([ [(0.0, -0.9), (0.13, -1.03), (0.22, -0.9), (0.18, -0.3), (0.1, 0.36), (0.04, 0.8)], [(0.19, -0.6), (0.38, -0.92), (0.64, -1.0), (0.84, -0.78), (0.8, -0.34), (0.54, -0.04), (0.3, -0.06), (0.2, -0.2)], ], 0.98),
  'e': _Glyph([[ (0.0, -0.22), (0.3, -0.42), (0.56, -0.66), (0.58, -0.92), (0.38, -1.0), (0.14, -0.82), (0.06, -0.42), (0.2, -0.06), (0.48, 0.0), (0.76, -0.2), ]], 0.82),
  'n': _Glyph([[ (0.0, -0.2), (0.1, -0.62), (0.2, -0.98), (0.28, -0.92), (0.26, -0.5), (0.22, -0.04), (0.29, -0.55), (0.48, -0.92), (0.7, -0.98), (0.84, -0.76), (0.84, -0.3), (0.9, -0.04), (1.06, 0.0), (1.2, -0.16), ]], 1.22),
  'l': _Glyph([[ (0.0, -0.18), (0.3, -0.62), (0.56, -1.2), (0.62, -1.66), (0.5, -1.9), (0.34, -1.76), (0.26, -1.2), (0.22, -0.5), (0.28, -0.06), (0.5, 0.0), (0.7, -0.2), ]], 0.72),
  'a': _Glyph([[ (0.0, -0.22), (0.3, -0.64), (0.64, -0.9), (0.46, -1.0), (0.2, -0.86), (0.06, -0.46), (0.14, -0.06), (0.38, -0.02), (0.6, -0.32), (0.72, -0.72), (0.8, -1.0), (0.74, -0.56), (0.72, -0.12), (0.86, 0.0), (1.06, -0.18), ]], 1.1),
  't': _Glyph([ [(0.0, -0.2), (0.22, -0.7), (0.4, -1.42), (0.47, -1.5), (0.43, -1.0), (0.35, -0.4), (0.39, -0.04), (0.58, 0.0), (0.78, -0.2)], [(0.12, -0.98), (0.44, -1.04), (0.82, -1.0)], ], 0.8),
  };
  // dart format on

  /// Centripetal Catmull-Rom (alpha 0.5) through the knots, as cubic segments.
  static List<double> _spline(List<_Knot> points) {
    final out = <double>[];
    final n = points.length;
    _Knot at(int i) => points[math.max(0, math.min(n - 1, i))];
    double hyp(_Knot a, _Knot b) => math.sqrt(
      (a.$1 - b.$1) * (a.$1 - b.$1) + (a.$2 - b.$2) * (a.$2 - b.$2),
    );
    for (var i = 0; i < n - 1; i++) {
      final p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2);
      final d1 = math.max(1e-4, math.sqrt(hyp(p1, p0)));
      final d2 = math.max(1e-4, math.sqrt(hyp(p2, p1)));
      final d3 = math.max(1e-4, math.sqrt(hyp(p3, p2)));
      double c1x, c1y, c2x, c2y;
      if (i == 0) {
        c1x = p1.$1 + (p2.$1 - p1.$1) / 3;
        c1y = p1.$2 + (p2.$2 - p1.$2) / 3;
      } else {
        final a = d1 * d1, b = d2 * d2;
        final k = 2 * a + 3 * d1 * d2 + b;
        final m = 3 * d1 * (d1 + d2);
        c1x = (a * p2.$1 - b * p0.$1 + k * p1.$1) / m;
        c1y = (a * p2.$2 - b * p0.$2 + k * p1.$2) / m;
      }
      if (i == n - 2) {
        c2x = p2.$1 - (p2.$1 - p1.$1) / 3;
        c2y = p2.$2 - (p2.$2 - p1.$2) / 3;
      } else {
        final a = d3 * d3, b = d2 * d2;
        final k = 2 * a + 3 * d3 * d2 + b;
        final m = 3 * d3 * (d3 + d2);
        c2x = (a * p1.$1 - b * p3.$1 + k * p2.$1) / m;
        c2y = (a * p1.$2 - b * p3.$2 + k * p2.$2) / m;
      }
      out.addAll([p1.$1, p1.$2, c1x, c1y, c2x, c2y, p2.$1, p2.$2]);
    }
    return out;
  }

  /// A polyline whose corners are bent round with radius [r], as cubic segments.
  static List<double> _bentPolyline(List<_Knot> points, double r) {
    final out = <double>[];
    void line(double ax, double ay, double bx, double by) {
      out.addAll([
        ax,
        ay,
        ax + (bx - ax) / 3,
        ay + (by - ay) / 3,
        ax + 2 * (bx - ax) / 3,
        ay + 2 * (by - ay) / 3,
        bx,
        by,
      ]);
    }

    var x = points[0].$1, y = points[0].$2;
    for (var i = 1; i < points.length; i++) {
      final (cx, cy) = points[i];
      if (i == points.length - 1) {
        line(x, y, cx, cy);
        break;
      }
      final (nx, ny) = points[i + 1];
      final inLen = math.sqrt((cx - x) * (cx - x) + (cy - y) * (cy - y));
      final outLen = math.sqrt((nx - cx) * (nx - cx) + (ny - cy) * (ny - cy));
      final t = math.min(r, math.min(inLen / 2, outLen / 2));
      final ax = cx - (cx - x) / inLen * t, ay = cy - (cy - y) / inLen * t;
      final bx = cx + (nx - cx) / outLen * t, by = cy + (ny - cy) / outLen * t;
      line(x, y, ax, ay);
      out.addAll([
        ax,
        ay,
        ax + (cx - ax) * .55,
        ay + (cy - ay) * .55,
        bx + (cx - bx) * .55,
        by + (cy - by) * .55,
        bx,
        by,
      ]);
      x = bx;
      y = by;
    }
    return out;
  }

  static List<double> _transformed(
    List<double> s,
    double scale,
    double dx,
    double dy,
    double slant,
  ) {
    final out = List<double>.filled(s.length, 0);
    for (var i = 0; i < s.length; i += 2) {
      final x = s[i], y = s[i + 1];
      out[i] = (x - y * slant) * scale + dx;
      out[i + 1] = y * scale + dy;
    }
    return out;
  }

  static Rect boxOf(List<List<double>> tubes) {
    var x0 = double.infinity,
        y0 = double.infinity,
        x1 = -double.infinity,
        y1 = -double.infinity;
    for (final t in tubes) {
      for (var i = 0; i < t.length; i += 2) {
        x0 = math.min(x0, t[i]);
        x1 = math.max(x1, t[i]);
        y0 = math.min(y0, t[i + 1]);
        y1 = math.max(y1, t[i + 1]);
      }
    }
    return Rect.fromLTRB(x0, y0, x1, y1);
  }

  static List<NsfPiece> _setWord(
    String text,
    int word,
    int tone,
    double x,
    double y,
  ) {
    final pieces = <NsfPiece>[];
    var pen = x;
    for (var i = 0; i < text.length; i++) {
      final g = _glyphs[text[i]];
      if (g == null) continue;
      final tubes = [
        for (final t in g.tubes)
          _transformed(_spline(t), unit, pen * unit, y * unit, _slant),
      ];
      pieces.add(
        NsfPiece(
          word,
          tone,
          tubes,
          boxOf(tubes),
          i,
          i == 0,
          i == text.length - 1,
        ),
      );
      pen += g.advance - .04;
    }
    return pieces;
  }

  static List<NsfPiece> _setGlass(int word, double x, double y) {
    const s = unit;
    List<double> place(List<double> segments) =>
        _transformed(segments, s, x * s, y * s, 0);
    final bowl = place(
      _bentPolyline(const [
        (-0.56, 1.02),
        (0, 0.95),
        (0, 0.06),
        (1.02, -1.08),
        (-1.02, -1.08),
        (-0.04, 0.02),
      ], .16),
    );
    final foot = place(_bentPolyline(const [(0.06, 0.95), (0.58, 1.02)], .1));
    final drink = place(
      _spline(const [
        (-0.7, -0.74),
        (-0.36, -0.68),
        (0, -0.76),
        (0.34, -0.7),
        (0.68, -0.76),
      ]),
    );
    final olive = place(
      _spline(const [
        (-0.2, -0.82),
        (-0.42, -0.74),
        (-0.46, -0.52),
        (-0.28, -0.4),
        (-0.08, -0.48),
        (-0.06, -0.7),
        (-0.2, -0.82),
      ]),
    );
    final pick = place(
      _bentPolyline(const [(0.42, -1.55), (-0.02, -0.86)], .1),
    );
    return [
      NsfPiece(word, 2, [bowl, foot], boxOf([bowl, foot]), 0, true, true),
      NsfPiece(word, 2, [drink], boxOf([drink]), 1, true, true),
      NsfPiece(word, 3, [olive, pick], boxOf([olive, pick]), 2, false, false),
    ];
  }

  /// The whole sign, centred on its own origin: "open" over "late", the glass to the right.
  static (List<NsfPiece>, double, double) buildSign() {
    final swash = _transformed(
      _spline(const [
        (1.3, 3.06),
        (2.2, 2.92),
        (3.3, 3.04),
        (4.4, 2.9),
        (5.3, 2.98),
      ]),
      unit,
      0,
      0,
      0,
    );
    final pieces = [
      ..._setWord('open', 0, 0, 0, 0),
      ..._setWord('late', 1, 1, 1.5, 2.45),
      ..._setGlass(2, 5.35, -.5),
    ];
    pieces.add(NsfPiece(1, 1, [swash], boxOf([swash]), 4, true, true));
    final all = boxOf([for (final p in pieces) ...p.tubes]);
    final cx = all.left + all.width / 2, cy = all.top + all.height / 2;
    for (final p in pieces) {
      p.tubes = [
        for (final t in p.tubes)
          [for (var i = 0; i < t.length; i++) i.isEven ? t[i] - cx : t[i] - cy],
      ];
      p.box = boxOf(p.tubes);
    }
    return (pieces, all.width, all.height);
  }
}
