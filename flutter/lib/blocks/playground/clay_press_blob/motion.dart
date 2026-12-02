import 'dart:math' as math;
import 'dart:ui';

/// One clay a tap can recolour the blob to.
class ClayPressBlobColour {
  const ClayPressBlobColour(this.name, this.hex);
  final String name;
  final int hex;
}

/// One autoPlay finger: placed in units of the clay's radius from its home, down at [at], moving
/// from [from] to [to] over [move] of its [dur], up at the end. A [tap] recolours to that entry.
class ClayStroke {
  const ClayStroke(
    this.at,
    this.dur,
    this.fromX,
    this.fromY,
    this.toX,
    this.toY,
    this.move,
    this.easeIn,
    this.tap,
  );
  final double at, dur, fromX, fromY, toX, toY, move;
  final bool easeIn;
  final int tap;
}

abstract final class ClayMetrics {
  static const palette = [
    ClayPressBlobColour('Terracotta', 0xD2623B),
    ClayPressBlobColour('Cobalt', 0x3954B8),
    ClayPressBlobColour('Moss', 0x6C9858),
    ClayPressBlobColour('Marigold', 0xE3A12F),
    ClayPressBlobColour('Rose', 0xDC7290),
    ClayPressBlobColour('Lilac', 0x8E74CC),
  ];
  // The stage the clay can be thrown around in, inside the header and the hint.
  static const double header = 124, footer = 66;
  // The name's crossfade when the clay changes colour.
  static const double labelIn = .3, labelDelay = .12, labelOut = .18;

  static const double loop = 14;
  static const script = [
    // Two pokes that leave dents, then one on the right rim that notches it.
    ClayStroke(.6, .6, .3, -.34, .3, -.34, 1, false, -1),
    ClayStroke(1.7, .5, -.36, .28, -.36, .28, 1, false, -1),
    ClayStroke(2.7, .6, .86, .14, .86, .14, 1, false, -1),
    // A pull from the upper right, held, then let go.
    ClayStroke(4.0, 1.05, .72, -.62, 1.18, -.98, .72, false, -1),
    // A tap to cobalt.
    ClayStroke(5.8, .09, .04, -.06, .04, -.06, 1, false, 1),
    // A flick to the right: it squashes against the wall and wobbles back.
    ClayStroke(7.0, .15, -.18, .1, .56, .02, 1, true, -1),
    // A pinch across the middle, held, then let go.
    ClayStroke(9.2, .95, -.9, 0, -.68, 0, .5, false, -1),
    ClayStroke(9.2, .95, .9, 0, .68, 0, .5, false, -1),
    // A tap back to terracotta.
    ClayStroke(11.0, .09, -.06, .05, -.06, .05, 1, false, 0),
  ];
  static const scriptID = 1000;
  // After a touch the loop waits this long, then starts over.
  static const double userHold = 3;

  static double clamp01(double v) => math.min(1, math.max(0, v));

  static double easeInOut(double p) {
    final t = clamp01(p);
    return t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  }

  /// Reanimated's default timing curve, ease in and out (quadratic).
  static double quadInOut(double p) {
    final t = clamp01(p);
    return t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
  }
}

typedef Hsl = ({double h, double s, double l});
typedef Rgba = ({double r, double g, double b, double a});
typedef Tone = ({double s, double l});

abstract final class ClayStyle {
  static const Tone paperTop = (s: .34, l: .86);
  static const Tone paperMid = (s: .4, l: .91);
  static const Tone paperFloor = (s: .3, l: .8);
  static const Tone paperInk = (s: .45, l: .24);
  static const double grain = .05;
  static const double nameSize = 46;

  static const shadeOffset = (x: -8.0, y: -10.0, blur: 10.0);
  static const lightOffset = (x: 6.0, y: 7.0, blur: 7.0);
  static const double sheenAngle = -125, sheenIn = .56;
  static const shadowWide = (x: 10.0, y: 18.0, blur: 22.0, alpha: .24);
  static const shadowTight = (x: 2.0, y: 4.0, blur: 5.0, alpha: .36);
  static const bounce = (x: 4.0, y: 14.0, blur: 26.0, alpha: .22);
  static const double sheenBroad = .22, sheenHot = .6;
  static const ridges = 6;
  static const double ridgeStep = .12;

  static Hsl hsl(int hex) {
    final r = ((hex >> 16) & 255) / 255,
        g = ((hex >> 8) & 255) / 255,
        b = (hex & 255) / 255;
    final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
    final l = (mx + mn) / 2;
    if (mx == mn) return (h: 0, s: 0, l: l);
    final d = mx - mn;
    final s = l > .5 ? d / (2 - mx - mn) : d / (mx + mn);
    var h = mx == r
        ? (g - b) / d + (g < b ? 6 : 0)
        : mx == g
        ? (b - r) / d + 2
        : (r - g) / d + 4;
    h *= 60;
    return (h: h, s: s, l: l);
  }

  static Rgba rgba(double h, double s, double l, double a) {
    final hh = ((h % 360) + 360) % 360 / 60;
    final c = (1 - (2 * l - 1).abs()) * s;
    final x = c * (1 - ((hh % 2) - 1).abs());
    final m = l - c / 2;
    final double r, g, b;
    if (hh < 1) {
      (r, g, b) = (c, x, 0);
    } else if (hh < 2) {
      (r, g, b) = (x, c, 0);
    } else if (hh < 3) {
      (r, g, b) = (0, c, x);
    } else if (hh < 4) {
      (r, g, b) = (0, x, c);
    } else if (hh < 5) {
      (r, g, b) = (x, 0, c);
    } else {
      (r, g, b) = (c, 0, x);
    }
    return (r: r + m, g: g + m, b: b + m, a: a);
  }

  static double _u(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  static Color color(Rgba c) =>
      Color.from(alpha: _u(c.a), red: _u(c.r), green: _u(c.g), blue: _u(c.b));

  /// Two colours mixed `p` of the way, straight through RGB.
  static Color mixRgb(Rgba a, Rgba b, double p) => color((
    r: a.r + (b.r - a.r) * p,
    g: a.g + (b.g - a.g) * p,
    b: a.b + (b.b - a.b) * p,
    a: a.a + (b.a - a.a) * p,
  ));

  static Rgba paper(Hsl c, Tone t, [double a = 1]) =>
      rgba(c.h, math.min(1, c.s * t.s), t.l, a);

  static Color paperMix(Hsl a, Hsl b, Tone t, double p, [double alpha = 1]) =>
      mixRgb(paper(a, t, alpha), paper(b, t, alpha), p);
}

/// The tones a clay is lit with; mid-change, two clays' tones mixed `p` of the way.
class ClayTones {
  const ClayTones(this.from, this.to, this.p);
  ClayTones.of(Hsl c) : from = c, to = c, p = 0;
  final Hsl from, to;
  final double p;

  Color base(double a) => ClayStyle.mixRgb(_base(from, a), _base(to, a), p);
  Color light(double a) => ClayStyle.mixRgb(_light(from, a), _light(to, a), p);
  Color shade(double a) => ClayStyle.mixRgb(_shade(from, a), _shade(to, a), p);
  Color deep(double a) => ClayStyle.mixRgb(_deep(from, a), _deep(to, a), p);

  static Rgba _base(Hsl c, double a) => ClayStyle.rgba(c.h, c.s, c.l, a);
  static Rgba _light(Hsl c, double a) =>
      ClayStyle.rgba(c.h - 6, c.s * .8, c.l + (.96 - c.l) * .5, a);
  static Rgba _shade(Hsl c, double a) =>
      ClayStyle.rgba(c.h + 8, math.min(1, c.s * 1.08), c.l * .56, a);
  static Rgba _deep(Hsl c, double a) =>
      ClayStyle.rgba(c.h + 12, c.s, c.l * .34, a);
}
