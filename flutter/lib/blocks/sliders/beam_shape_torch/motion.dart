import 'dart:math' as math;
import 'dart:ui';

// Beam Shape Torch: the RN optics and analytic timeline (BeamShapeTorchMotion.swift), in design points.

class BeamShapeTorchLook {
  double b = 1, w = 1, m = 1, mw = 1, press = 1, hot = 1, phase = 0, after = 0;

  void set(
    double b,
    double w,
    double m,
    double mw,
    double press,
    double hot,
    double phase,
    double after,
  ) {
    this.b = b;
    this.w = w;
    this.m = m;
    this.mw = mw;
    this.press = press;
    this.hot = hot;
    this.phase = phase;
    this.after = after;
  }

  void rest() => set(1, 1, 1, 1, 1, 1, 0, 0);
}

class BeamShapeTorchOptics {
  double theta = 0, reach = 0, gain = 0, hw = 0, sag = 0;
  double reachMax = 0, hwMax = 0, sagMax = 0, dots = 0, arcAlpha = 0, glyph = 0;
}

class BeamShapeTorchArc {
  bool straight = true;
  double cy = 0, r = 0, half = 0, ex = 0, ey = 0, tx = 1, ty = 0;
}

abstract final class BeamShapeTorchMotion {
  static const double loop = 9;

  static double clamp01(double x) => math.min(math.max(x, 0), 1);
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double a, double b, double x) {
    final k = clamp01((x - a) / (b - a));
    return k * k * (3 - 2 * k);
  }

  static double springAt(double t, double response, double zeta) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / response;
    if (zeta >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(1 - zeta * zeta);
    return 1 -
        math.exp(-zeta * w * t) *
            (math.cos(wd * t) + zeta * w / wd * math.sin(wd * t));
  }

  static double rubber(double x) {
    if (x < 0) return -(.55 * -x) / (1 + -x / .25);
    if (x > 1) return 1 + .55 * (x - 1) / (1 + (x - 1) / .25);
    return x;
  }

  static double bezier(double x1, double y1, double x2, double y2, double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    var u = x;
    for (var i = 0; i < 6; i++) {
      final cx =
          3 * x1 * u * (1 - u) * (1 - u) +
          3 * x2 * u * u * (1 - u) +
          u * u * u -
          x;
      final dx =
          3 * x1 * (1 - u) * (1 - 4 * u + 3 * u * u) +
          3 * x2 * u * (2 - 3 * u) +
          3 * u * u;
      if (dx.abs() < 1e-6) break;
      u = clamp01(u - cx / dx);
    }
    return 3 * y1 * u * (1 - u) * (1 - u) +
        3 * y2 * u * u * (1 - u) +
        u * u * u;
  }

  static double inOut(double x) => bezier(.65, 0, .35, 1, x);

  static double spreadAt(double t) {
    if (t <= .5) return 1;
    if (t < 1.54) return 1 - math.pow((t - .5) / 1.04, 1.8).toDouble();
    if (t < 3.1) {
      final dt = t - 1.54, wd = math.sqrt(195 - 9.5 * 9.5);
      final hunt = -1.37 / wd * math.exp(-9.5 * dt) * math.sin(wd * dt);
      return hunt * (1 - smooth(2.05, 2.2, t));
    }
    return springAt(t - 3.1, 1, .8);
  }

  static double brightnessAt(double t) {
    if (t < 4.3) return 1;
    if (t < 6.8) return 1 - inOut((t - 4.3) / .8);
    return springAt(t - 6.8, .9, 1);
  }

  static double morphAt(double t) {
    if (t < 6.3) return 1 - springAt(t - 5.2, .8, .9);
    return springAt(t - 6.3, .75, .8);
  }

  static double afterAt(double t) {
    final k = t - 3.1;
    if (k < 0 || k > .98) return 0;
    return smooth(0, .08, k) * (1 - smooth(.08, .98, k));
  }

  /// The film at loop time [t], written into [look].
  static void lookAt(double t, BeamShapeTorchLook look) {
    final tt = ((t % loop) + loop) % loop;
    if (tt >= 7.95) {
      look.rest();
      return;
    }
    final b = brightnessAt(tt), settle = smooth(7.65, 7.95, tt);
    final press =
        1 + .012 * (springAt(tt - .45, .35, .85) - springAt(tt - 2, .35, .85));
    look.set(
      mix(b, 1, settle),
      mix(spreadAt(tt), 1, settle),
      mix(morphAt(tt), 1, settle),
      mix(morphAt(tt - .05), 1, settle),
      mix(press, 1, settle),
      mix(math.max(b, .85 * brightnessAt(tt - .14)), 1, settle),
      tt / loop,
      afterAt(tt),
    );
  }

  static void opticsOf(double b, double w, BeamShapeTorchOptics o) {
    final wc = math.min(math.max(w, -.08), 1.06),
        deg = math.max(mix(4, 40, wc), 1.2),
        theta = deg * math.pi / 180;
    final w01 = clamp01(w),
        reachMax = 135 * mix(1.59, 1, w01),
        on = smooth(0, .3, b);
    final reach = mix(22, reachMax, clamp01(b)),
        kHw = mix(13.0 / 236, 72.0 / 135, w01);
    final curve = math.pow(w01, 1.5) * 34 / 135;
    final ratio =
        (1 - math.cos(40 * math.pi / 180)) /
        math.max(1 - math.cos(math.max(theta, .035)), 1e-5);
    o
      ..theta = theta
      ..reach = reach
      ..gain = math.min(math.pow(ratio, .45).toDouble(), 7.5)
      ..hw = mix(20, reach * kHw, on)
      ..sag = reach * curve * on
      ..reachMax = reachMax
      ..hwMax = reachMax * kHw
      ..sagMax = reachMax * curve
      ..dots = (1 - smooth(.86, .97, b)) * smooth(.03, .14, b)
      ..arcAlpha = mix(.5, 1, on)
      ..glyph = mix(.45, 1, smooth(0, .25, b));
  }

  static void arcGeometry(
    double cx,
    double apexY,
    double hw,
    double sag,
    BeamShapeTorchArc a,
  ) {
    final h = math.max(hw, .5);
    if (sag < .3) {
      a
        ..straight = true
        ..cy = apexY
        ..r = 0
        ..half = 0
        ..ex = cx + h
        ..ey = apexY
        ..tx = 1
        ..ty = 0;
      return;
    }
    final r = (h * h + sag * sag) / (2 * sag),
        cy = apexY + r,
        half = math.asin(math.min(h / r, 1));
    a
      ..straight = false
      ..cy = cy
      ..r = r
      ..half = half
      ..ex = cx + r * math.sin(half)
      ..ey = cy - r * math.cos(half)
      ..tx = math.cos(half)
      ..ty = math.sin(half);
  }

  static double landing(double reach, double w, double b) =>
      smooth(190, 212, reach) * smooth(.93, 1, 1 - clamp01(w)) * clamp01(b);

  static final _o = BeamShapeTorchOptics(), _a = BeamShapeTorchArc();

  static Offset sunOffset(double b, double w) {
    opticsOf(b, w, _o);
    arcGeometry(0, 0, _o.hw, _o.sag, _a);
    return Offset(_a.ex + _a.tx * 19, _o.reach - _a.ey - _a.ty * 19);
  }

  static (double, double) solveSun(double fx, double fy, double b0, double w0) {
    final grab = sunOffset(clamp01(b0), clamp01(w0));
    opticsOf(b0, w0, _o);
    final phi = _o.theta * .89, rho = _o.reach + 19;
    final x = fx + rho * math.sin(phi) - grab.dx,
        y = fy + rho * math.cos(phi) - grab.dy;
    final deg = math.atan2(x.abs(), y) * 180 / (math.pi * .89),
        w = (deg - 4) / 36;
    opticsOf(1, clamp01(w), _o);
    final maxReach = _o.reachMax, reach = math.sqrt(x * x + y * y) - 19;
    return ((reach - 22) / (maxReach - 22), w);
  }
}

/// BeamShapeTorchLayout: the screen in points, the capsule open and closed into the island.
class BeamShapeTorchLayout {
  BeamShapeTorchLayout(this.width, this.height, double insetTop)
    : scale = width / 402,
      top = insetTop >= 47 ? 11 : insetTop + 6 {
    final w = 240 * scale,
        h = math.min(430 * scale, height - top - 120 * scale);
    cap = Rect.fromLTWH((width - w) / 2, top, w, h);
    island = Rect.fromLTWH((width - 126) / 2, top, 126, 37);
  }

  final double width, height, scale, top;
  late final Rect cap, island;

  double get cx => width / 2;
  double get lensY => top + 276 * scale;

  Rect rect(BeamShapeTorchLook k) {
    final h = BeamShapeTorchMotion.mix(37, cap.height, k.m) * k.press;
    final w = BeamShapeTorchMotion.mix(126, cap.width, k.mw) * k.press;
    return Rect.fromLTWH(cx - w / 2, top, w, h);
  }

  double innerScale(BeamShapeTorchLook k) =>
      BeamShapeTorchMotion.mix(.55, 1, math.min(k.m, k.mw)) * k.press;
  double radius(BeamShapeTorchLook k) =>
      BeamShapeTorchMotion.mix(18.5, 56 * scale, math.min(k.m, k.mw));

  bool same(BeamShapeTorchLayout o) =>
      o.width == width && o.height == height && o.top == top;
}

/// The literal paths of BeamShapeTorchArt (bst-geometry.ts); the panel is the 0.6-smoothed Figma squircle.
abstract final class BeamShapeTorchArt {
  static void squircle(Path path, Rect rect, double radius) {
    path.reset();
    final budget = math.max(math.min(rect.width, rect.height) / 2, .01),
        r = math.min(radius, budget);
    final xi = (1.6 * r > budget)
        ? math.max(budget / math.max(r, .01) - 1, 0.0)
        : .6;
    final p = (1 + xi) * r,
        arcMeasure = 90 * (1 - xi),
        arcLen = math.sin(arcMeasure / 2 * math.pi / 180) * r * math.sqrt2;
    final alpha = (90 - arcMeasure) / 2,
        p3p4 = r * math.tan(alpha / 2 * math.pi / 180),
        beta = 45 * xi * math.pi / 180;
    final c = p3p4 * math.cos(beta),
        d = c * math.tan(beta),
        b = (p - arcLen - c - d) / 3,
        a = 2 * b;
    for (var i = 0; i < 4; i++) {
      final cornerX = i < 2 ? rect.right : rect.left,
          cornerY = i == 0 || i == 3 ? rect.top : rect.bottom;
      final rotation = i * math.pi / 2,
          co = math.cos(rotation),
          si = math.sin(rotation);
      double px(double x, double y) => cornerX + x * co - y * si;
      double py(double x, double y) => cornerY + x * si + y * co;
      if (i == 0) {
        path.moveTo(px(-p, 0), py(-p, 0));
      } else {
        path.lineTo(px(-p, 0), py(-p, 0));
      }
      path.cubicTo(
        px(-p + a, 0),
        py(-p + a, 0),
        px(-p + a + b, 0),
        py(-p + a + b, 0),
        px(-p + a + b + c, d),
        py(-p + a + b + c, d),
      );
      final start = -math.pi / 2 + beta + rotation, end = -beta + rotation;
      path.arcTo(
        Rect.fromCircle(center: Offset(px(-r, r), py(-r, r)), radius: r),
        start,
        end - start,
        false,
      );
      final ex = -p + a + b + c + arcLen, ey = d + arcLen;
      path.cubicTo(
        px(ex + d, ey + c),
        py(ex + d, ey + c),
        px(ex + d, ey + b + c),
        py(ex + d, ey + b + c),
        px(ex + d, ey + a + b + c),
        py(ex + d, ey + a + b + c),
      );
    }
    path.close();
  }

  static final _g = BeamShapeTorchArc();

  static void arc(Path path, double cx, double y, double hw, double sag) {
    path.reset();
    BeamShapeTorchMotion.arcGeometry(cx, y, hw, sag, _g);
    if (_g.straight) {
      path
        ..moveTo(cx - hw, y)
        ..lineTo(cx + hw, y);
    } else {
      path.addArc(
        Rect.fromCircle(center: Offset(cx, _g.cy), radius: _g.r),
        -math.pi / 2 - _g.half,
        2 * _g.half,
      );
    }
  }

  static final Path sun = () {
    final p = Path()
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: 3.8));
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * math.pi * 2, cx = math.cos(a), sy = math.sin(a);
      p
        ..moveTo(cx * 6.6, sy * 6.6)
        ..lineTo(cx * 7.6, sy * 7.6);
    }
    return p;
  }();

  static final Path glyphCap = Path()
    ..moveTo(0, 8)
    ..lineTo(0, 2.6)
    ..quadraticBezierTo(0, 0, 2.6, 0)
    ..lineTo(25.4, 0)
    ..quadraticBezierTo(28, 0, 28, 2.6)
    ..lineTo(28, 8)
    ..close();

  static final Path glyphBody = () {
    const l = 5.7, r = 22.3;
    return Path()
      ..moveTo(.3, 11)
      ..lineTo(27.7, 11)
      ..lineTo(27.2, 21)
      ..cubicTo(26.8, 25.5, r + .2, 28, r, 32.5)
      ..lineTo(r, 75.5)
      ..quadraticBezierTo(r, 79, r - 3.5, 79)
      ..lineTo(l + 3.5, 79)
      ..quadraticBezierTo(l, 79, l, 75.5)
      ..lineTo(l, 32.5)
      ..cubicTo(l - .2, 28, 1.2, 25.5, .8, 21)
      ..close();
  }();
}
