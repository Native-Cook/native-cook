import 'dart:math' as math;
import 'dart:typed_data';

/*
 Iron Filings Magnet — layout, the magnets' script and the field (the Swift
 IronFilingsMagnetMotion). Each bar magnet is two poles (N +1 at the right end in its own frame,
 S −1 at the left); the field at a point is the sum over poles of q·r / (|r|² + ε²)^1.5.

 autoPlay timeline (loop = 9 s):
   0.0 – 1.4   rest: magnet A in the middle under the paper.
   1.4 – 5.4   A traces a figure eight and turns ±17° with it; filings follow 30 – 520 ms late.
   5.4 – 6.4   magnet B slides in from the right edge, north end first; A is pushed 40 pt left.
   6.4 – 7.2   hold.
   7.2 – 8.2   B slides back out; A returns to the middle.
   8.2 – 9.0   rest.
 */
abstract final class IronFilingsMagnetMotion {
  static const loop = 9.0;
  static const filings = 900;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeInOutSine(double x) => .5 - .5 * math.cos(math.pi * x);
  static double easeOutBack(double x) {
    const c1 = 1.2, c3 = c1 + 1;
    final u = x - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }

  /// Magnet poses at loop time t into [out]: ax, ay, aAngle, bx, by, bAngle. B's angle π puts its
  /// N on the left.
  static void magnetsAt(IronFilingsMagnetGeo g, double t, Float64List out) {
    final s = easeInOutSine(seg(t, 1.4, 5.4));
    final ax0 = g.cx + g.paperW * .24 * math.sin(2 * math.pi * s);
    final ay =
        g.cy + (g.fieldBottom - g.fieldTop) * .13 * math.sin(4 * math.pi * s);
    final aAngle = .3 * math.sin(2 * math.pi * s);
    final push =
        40 *
        g.u *
        (easeOutBack(seg(t, 5.55, 6.6)) - easeInOutCubic(seg(t, 7.3, 8.2)));
    final inX = g.cx + 104 * g.u;
    final bx =
        g.parkX +
        (inX - g.parkX) *
            (easeOutCubic(seg(t, 5.4, 6.4)) - easeInOutCubic(seg(t, 7.2, 8.2)));
    out[0] = ax0 - push;
    out[1] = ay;
    out[2] = aAngle;
    out[3] = bx;
    out[4] = g.cy;
    out[5] = math.pi;
  }

  /// Field at (x, y) from both magnets.
  static (double, double) fieldAt(
    double x,
    double y,
    Float64List m,
    double half,
    double soft,
  ) {
    var bx = 0.0, by = 0.0;
    for (var k = 0; k < 2; k++) {
      final mx = m[k * 3], my = m[k * 3 + 1];
      final ca = math.cos(m[k * 3 + 2]) * half,
          sa = math.sin(m[k * 3 + 2]) * half;
      for (var qi = 0; qi < 2; qi++) {
        final q = qi == 0 ? -1.0 : 1.0;
        final dx = x - (mx + q * ca), dy = y - (my + q * sa);
        final r2 = dx * dx + dy * dy + soft;
        final inv = q / (r2 * math.sqrt(r2));
        bx += dx * inv;
        by += dy * inv;
      }
    }
    return (bx, by);
  }

  /// The nearest pole to (x, y): dx, dy pointing from the point to the pole, and the distance.
  static (double, double, double) nearestPole(
    double x,
    double y,
    Float64List m,
    double half,
  ) {
    var best = 1e9, bx = 0.0, by = 0.0;
    for (var k = 0; k < 2; k++) {
      final ca = math.cos(m[k * 3 + 2]) * half * .9;
      final sa = math.sin(m[k * 3 + 2]) * half * .9;
      for (var qi = 0; qi < 2; qi++) {
        final q = qi == 0 ? -1.0 : 1.0;
        final dx = m[k * 3] + q * ca - x, dy = m[k * 3 + 1] + q * sa - y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < best) {
          best = d;
          bx = dx;
          by = dy;
        }
      }
    }
    return (bx, by, best);
  }

  /// Wraps an angle difference into (−π/2, π/2]: a filing has no front or back.
  static double axial(double d) {
    var a = d.remainder(math.pi);
    if (a > math.pi / 2) a -= math.pi;
    if (a <= -math.pi / 2) a += math.pi;
    return a;
  }

  static double _hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// Filings scattered on a jittered grid over the field.
  static IronFilingsMagnetFilings scatter(IronFilingsMagnetGeo g) {
    final left = g.paperX + 14, right = g.paperX + g.paperW - 14;
    final w = right - left, h = g.fieldBottom - g.fieldTop;
    final cols = math.max(1, math.sqrt(filings * w / h).round());
    final rows = (filings / cols).ceil();
    final out = IronFilingsMagnetFilings(filings);
    for (var i = 0; i < filings; i++) {
      final c = (i % cols).toDouble(), r = (i ~/ cols).toDouble();
      final fi = i.toDouble();
      out.x[i] = left + (c + .15 + .7 * _hash(fi)) * w / cols;
      out.y[i] = g.fieldTop + (r + .15 + .7 * _hash(fi + 1000)) * h / rows;
      out.a0[i] = _hash(fi + 2000) * math.pi;
      out.len[i] = (7 + 5 * _hash(fi + 3000)) * g.u;
    }
    return out;
  }
}

/// Filings: x, y, resting angle, length (pt).
class IronFilingsMagnetFilings {
  IronFilingsMagnetFilings(int n)
    : x = Float64List(n),
      y = Float64List(n),
      a0 = Float64List(n),
      len = Float64List(n);
  final Float64List x, y, a0, len;
  int get length => x.length;
}

/// Screen layout, in points.
class IronFilingsMagnetGeo {
  factory IronFilingsMagnetGeo(double w, double h, double top, double bottom) {
    final u = math.min(w / 393, (h - top - bottom) / 759);
    final paperY = top + 4;
    final paperH = h - bottom - 8 - paperY;
    final fieldTop = paperY + 118 * u;
    final fieldBottom = paperY + paperH - 96 * u;
    return IronFilingsMagnetGeo._(
      w,
      h,
      top,
      bottom,
      u,
      paperY,
      w - 24,
      paperH,
      fieldTop,
      fieldBottom,
    );
  }

  IronFilingsMagnetGeo._(
    this.w,
    this.h,
    this.top,
    this.bottom,
    this.u,
    this.paperY,
    this.paperW,
    this.paperH,
    this.fieldTop,
    this.fieldBottom,
  ) : cx = w / 2,
      cy = (fieldTop + fieldBottom) / 2,
      half = 44 * u,
      thick = 13 * u,
      parkX = w + 30 * u,
      footerY = paperY + paperH - 64 * u;

  final double w, h, top, bottom, u;
  final double paperX = 12, paperY, paperW, paperH;

  /// The scattered field: top and bottom of the filings' area.
  final double fieldTop, fieldBottom;
  final double cx, cy;

  /// Half length and half thickness of a bar magnet.
  final double half, thick;

  /// Magnet B's resting x (mostly past the right edge).
  final double parkX;
  final double footerY;

  bool same(double w, double h, double top, double bottom) =>
      w == this.w && h == this.h && top == this.top && bottom == this.bottom;
}
