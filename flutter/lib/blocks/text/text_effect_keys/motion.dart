// The block's model, converted mechanically from the Kotlin port's TextEffectKeysMotion.kt (itself a
// numeric transcription of the React Native tek-motion.ts): the scripted 8 s film (`frameAt`) and the
// live model a finger drives (`stepLive`, `liveFrame`). Odd storage (double indices) is kept behind
// [Values]; do not tidy the maths.
// ignore_for_file: non_constant_identifier_names, unnecessary_parenthesis, prefer_final_locals

import 'dart:math' as math;

double _floor(double x) => x.floorToDouble();
double _abs(double x) => x.abs();
double _hypot(double x, double y) => math.sqrt(x * x + y * y);

extension _Pow on double {
  double pow(double e) => math.pow(this, e).toDouble();
}

/// A Kotlin `MutableList` indexed by doubles.
class Values<T> {
  Values(this.items);
  final List<T> items;
  T operator [](num i) => items[i.toInt()];
  void operator []=(num i, T v) => items[i.toInt()] = v;
  double get length => items.length.toDouble();
  bool get isEmpty => items.isEmpty;
  void add(T v) => items.add(v);
  bool contains(T v) => items.contains(v);
  Values<T> copy() => Values(List.of(items));
}

abstract final class G {
  static const keyW = 181.0;
  static const oldY = 443.0;
  static const bubbleH = 32.0;
  static const bubblePad = 11.0;
  static const bubbleRight = 384.0;
  static const fieldTextX = 69.0;
  static const stageY = 240.0;
  static final keyX = Values([15.0, 206.0]);
  static final keyY = Values([606.0, 665.0, 724.0, 783.0]);
  static const fieldY = 505.0;
  static const fieldH = 34.0;
}

abstract final class TYPE {
  static const hero = 4.0;
  static const stage = 56.0 / 15.0;
}

abstract final class EF {
  static const big = 0.0;
  static const small = 1.0;
  static const shake = 2.0;
  static const nod = 3.0;
  static const explode = 4.0;
  static const ripple = 5.0;
  static const bloom = 6.0;
  static const jitter = 7.0;
}

abstract final class SPRING {
  static final glide = TekSpringSpec(d: 22.1, k: 157.9);
  static final pop = TekSpringSpec(d: 19.0, k: 195.0);
  static final snap = TekSpringSpec(d: 30.5, k: 322.3);
  static final chain = TekSpringSpec(d: 16.0, k: 180.0);
}

class TekSpringSpec {
  TekSpringSpec({required this.d, required this.k});
  double d;
  double k;
}

class TekVec2 {
  TekVec2({required this.x, required this.y});
  double x;
  double y;
}

class TekFlight {
  TekFlight({
    required this.x,
    required this.y,
    required this.rot,
    required this.s,
  });
  double x;
  double y;
  double rot;
  double s;
}

class TekKeys {
  TekKeys({required this.depth, required this.kick, required this.active});
  Values<double> depth;
  Values<double> kick;
  Values<double> active;
}

class TekPose {
  TekPose({
    required this.dx,
    required this.dy,
    required this.rot,
    required this.sc,
    required this.w,
    required this.blur,
  });
  double dx;
  double dy;
  double rot;
  double sc;
  double w;
  double blur;
}

class TekGeo {
  TekGeo({
    required this.n,
    required this.fieldX,
    required this.bubbleX,
    required this.stageX,
    required this.w,
    required this.h,
    required this.bubbleL,
    required this.bubbleW,
    required this.spans,
  });
  double n;
  Values<double> fieldX;
  Values<double> bubbleX;
  Values<double> stageX;
  Values<double> w;
  Values<double> h;
  double bubbleL;
  double bubbleW;
  Values<Values<double>> spans;
}

class TekThrow {
  TekThrow({
    required this.xa,
    required this.ya,
    required this.xl,
    required this.key,
    required this.lean,
    required this.turns,
    required this.vy0,
    required this.ta,
    required this.tl,
    required this.top,
    required this.vb,
    required this.tb,
    required this.launch,
    required this.hit,
  });
  double xa;
  double ya;
  double xl;
  double key;
  double lean;
  double turns;
  double vy0;
  double ta;
  double tl;
  double top;
  double vb;
  double tb;
  double launch;
  double hit;
}

class TekHero {
  TekHero({
    required this.x,
    required this.y,
    required this.rot,
    required this.s,
    required this.lime,
    required this.home,
    required this.font,
    required this.w,
    required this.vx,
    required this.vy,
    required this.blur,
    required this.mb,
  });
  double x;
  double y;
  double rot;
  double s;
  double lime;
  double home;
  double font;
  double w;
  double vx;
  double vy;
  double blur;
  double mb;
}

class TekFrame {
  TekFrame({
    required this.rise,
    required this.body,
    required this.squash,
    required this.blip,
    required this.shell,
    required this.sendS,
    required this.arrowY,
    required this.placeholder,
    required this.select,
    required this.hero,
    required this.depth,
    required this.kick,
    required this.active,
    required this.amp,
    required this.keyP,
    required this.dips,
    this.still = 0.0,
  });
  double rise;
  double body;
  double squash;
  double blip;
  double shell;
  double sendS;
  double arrowY;
  double placeholder;
  double select;
  Values<TekHero> hero;
  Values<double> depth;
  Values<double> kick;
  Values<double> active;
  double amp;
  double keyP;
  Values<double> dips;
  double still;
}

class TekLive {
  TekLive({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.rot,
    required this.s,
    required this.lime,
    required this.home,
    required this.font,
    required this.mode,
    required this.wait,
    required this.rest,
    required this.drag,
    required this.target,
    required this.rise,
    required this.riseV,
    required this.body,
    required this.bodyV,
    required this.depth,
    required this.depthV,
    required this.kick,
    required this.held,
    required this.active,
    required this.effW,
    required this.effT,
    required this.amp,
    required this.finger,
    required this.fx,
    required this.fy,
    required this.fvx,
    required this.fvy,
    required this.sendS,
    required this.sendV,
    required this.hapticT,
    required this.returning,
  });
  Values<double> x;
  Values<double> y;
  Values<double> vx;
  Values<double> vy;
  Values<double> rot;
  Values<double> s;
  Values<double> lime;
  Values<double> home;
  Values<double> font;
  Values<double> mode;
  Values<double> wait;
  Values<double> rest;
  Values<double> drag;
  double target;
  double rise;
  double riseV;
  double body;
  double bodyV;
  Values<double> depth;
  Values<double> depthV;
  Values<double> kick;
  double held;
  double active;
  Values<double> effW;
  double effT;
  double amp;
  double finger;
  double fx;
  double fy;
  double fvx;
  double fvy;
  double sendS;
  double sendV;
  double hapticT;
  double returning;
}

abstract final class TextEffectKeysMotion {
  static double LOOP = 8.0;
  static double CYCLE = 2.0;
  static double GRAV = 2200.0;
  static double REST = 0.3;
  static double seg(double t, double a, double b) {
    return math.min(math.max((((t - a)) / ((b - a))), 0.0), 1.0);
  }

  static double clamp01(double v) {
    return math.min(math.max(v, 0.0), 1.0);
  }

  static double mix(double a, double b, double k) {
    return (a + (((b - a)) * k));
  }

  static double easeOut(double k) {
    return (1.0 - ((((1.0 - k)) * ((1.0 - k))) * ((1.0 - k))));
  }

  static double easeInOut(double k) {
    return (((k < 0.5))
        ? (((4.0 * k) * k) * k)
        : (1.0 - ((((-2.0 * k) + 2.0)).pow(3.0) / 2.0)));
  }

  static double smooth(double a, double b, double x) {
    double k = seg(x, a, b);
    return ((k * k) * ((3.0 - (2.0 * k))));
  }

  static double springAt(
    double t,
    double from,
    double to,
    double v0,
    TekSpringSpec sp,
  ) {
    if ((t <= 0.0)) {
      return from;
    }
    double x0 = (from - to);
    double w0 = math.sqrt(sp.k);
    double z = (sp.d / ((2.0 * w0)));
    if ((z < 1.0)) {
      double wd = (w0 * math.sqrt((1.0 - (z * z))));
      double e = math.exp(((-z * w0) * t));
      return (to +
          (e *
              (((x0 * math.cos((wd * t))) +
                  (((((v0 + ((z * w0) * x0))) / wd)) * math.sin((wd * t)))))));
    }
    double e = math.exp((-w0 * t));
    return (to + (e * ((x0 + (((v0 + (w0 * x0))) * t)))));
  }

  static double env(double p) {
    return (smooth(0.05, 0.15, p) * ((1.0 - smooth(0.8, 0.95, p))));
  }

  static double hash(double i) {
    double s = (math.sin(((i * 127.1) + 311.7)) * 43758.5453);
    return (s - _floor(s));
  }

  static double explodeAlpha(double p) {
    return (((p < 0.8)) ? (1.0 - smooth(0.26, 0.46, p)) : smooth(0.8, 0.9, p));
  }

  static TekPose effectPose(
    double e,
    double p,
    double i,
    double n,
    double u,
    bool staged,
  ) {
    double f = (((n > 1.0)) ? (i / ((n - 1.0))) : 0.0);
    double en = env(p);
    if ((e == EF.big)) {
      return TekPose(
        dx: 0.0,
        dy: 0.0,
        rot: 0.0,
        sc: ((0.75 * smooth(0.08, 0.3, p)) * ((1.0 - smooth(0.72, 0.9, p)))),
        w: 0.0,
        blur: 0.0,
      );
    }
    if ((e == EF.small)) {
      double q = (p - 0.07);
      return TekPose(
        dx: 0.0,
        dy: 0.0,
        rot: 0.0,
        sc: ((-0.35 * smooth(0.08, 0.3, q)) * ((1.0 - smooth(0.72, 0.88, q)))),
        w: 0.0,
        blur: 0.0,
      );
    }
    if ((e == EF.shake)) {
      double s = (math.sin((((2.0 * math.pi) * 3.0) * p)) * en);
      return TekPose(
        dx: ((5.0 * u) * s),
        dy: 0.0,
        rot: (3.0 * s),
        sc: 0.0,
        w: ((0.25 * u) * _abs(s)),
        blur: 0.0,
      );
    }
    if ((e == EF.nod)) {
      return TekPose(
        dx: 0.0,
        dy:
            (((4.0 * u) *
                math.sin(((((2.0 * math.pi) * 3.0) * p) + (math.pi / 2.0)))) *
            en),
        rot: 0.0,
        sc: 0.0,
        w: 0.0,
        blur: 0.0,
      );
    }
    if ((e == EF.ripple)) {
      double dy = 0.0;
      double rot = 0.0;
      for (double j = 0.0; j < 2.0; j += 1.0) {
        double q = ((((p - 0.08) - (0.43 * j))) / 0.4);
        if (((q < -0.3) || (q > 1.3))) {
          continue;
        }
        double z = (((((q * 1.5) - 0.25) - f)) / 0.2);
        double b = math.exp((-z * z));
        dy -= ((6.0 * u) * b);
        rot += ((((12.0 * z) * b)) / 0.43);
      }
      return TekPose(
        dx: 0.0,
        dy: (dy * en),
        rot: (rot * en),
        sc: 0.0,
        w: 0.0,
        blur: 0.0,
      );
    }
    if ((e == EF.explode)) {
      double out = easeOut(seg(p, 0.2, 0.44));
      double back = seg(p, 0.8, 0.96);
      double k = (((p < 0.8))
          ? out
          : (((((1.0 - back)) * ((1.0 - back))) * ((1.0 - back))) -
                ((0.08 * math.sin((math.pi * back))) * ((1.0 - back)))));
      double a = (((((-150.0 + (120.0 * f))) * math.pi)) / 180.0);
      double R = ((60.0 * u) * k);
      double spin =
          (((((hash(i) > 0.5)) ? 1.0 : -1.0)) *
          ((40.0 + (25.0 * hash((i + 9.0))))));
      double moving = (((p < 0.8))
          ? math.sin((math.pi * seg(p, 0.2, 0.5)))
          : math.sin((math.pi * back)));
      return TekPose(
        dx: (math.cos(a) * R),
        dy: (math.sin(a) * R),
        rot: (spin * k),
        sc: 0.0,
        w: 0.0,
        blur: (3.0 * moving),
      );
    }
    if ((e == EF.bloom)) {
      double c = (0.18 + (0.64 * f));
      double z = (((p - c)) / 0.12);
      double b =
          ((math.exp((-z * z)) * smooth(0.0, 0.08, p)) *
          ((1.0 - smooth(0.92, 1.0, p))));
      return TekPose(
        dx: 0.0,
        dy: 0.0,
        rot: 0.0,
        sc: ((((staged) ? 0.45 : 0.22)) * b),
        w: ((((staged) ? 3.5 : (0.9 * u))) * b),
        blur: 0.0,
      );
    }
    double tau = ((2.0 * math.pi) * p);
    double nx =
        ((0.6 * math.sin(((7.0 * tau) + (1.3 * i)))) +
        (0.4 * math.sin((((11.0 * tau) + (2.1 * i)) + 0.7))));
    double ny =
        ((0.6 * math.sin((((9.0 * tau) + (0.7 * i)) + 2.0))) +
        (0.4 * math.sin(((13.0 * tau) + (1.9 * i)))));
    double nr =
        ((0.6 * math.sin((((8.0 * tau) + (2.7 * i)) + 1.1))) +
        (0.4 * math.sin(((12.0 * tau) + (0.9 * i)))));
    return TekPose(
      dx: (((1.1 * u) * nx) * en),
      dy: (((1.1 * u) * ny) * en),
      rot: ((2.5 * nr) * en),
      sc: 0.0,
      w: 0.0,
      blur: 0.0,
    );
  }

  static double FIELD_BASE =
      ((G.fieldY + (G.fieldH / 2.0)) + (((0.71 * 15.0)) / 2.0));
  static double BUBBLE_BASE =
      ((G.oldY + (G.bubbleH / 2.0)) + (((0.71 * 15.0)) / 2.0));
  static Values<double> MED = Values([
    14.52,
    8.87,
    8.47,
    8.47,
    8.47,
    8.47,
    8.47,
    6.15,
  ]);
  static Values<double> REG = Values([
    14.17,
    8.71,
    8.27,
    8.27,
    8.27,
    8.27,
    8.27,
    5.88,
  ]);
  static double LAND = 37.0;
  static double XK = 2.53;
  static double BURST = 0.9;
  static double LAUNCH_STAGGER = 0.03;
  static TekVec2 keyRect(double k) {
    return TekVec2(x: G.keyX[(k % 2.0)], y: G.keyY[_floor((k / 2.0))]);
  }

  static final THROWS = Values([
    TekThrow(
      xa: 28.0,
      ya: 360.0,
      xl: 165.0,
      key: 6.0,
      lean: -26.0,
      turns: 0.0,
      vy0: 677.5175274485524,
      ta: 0.3079625124766147,
      tl: 0.9546323031594779,
      top: 820.0,
      vb: 426.80206185068965,
      tb: 0.38800187440971784,
      launch: 0.9,
      hit: 1.854632303159478,
    ),
    TekThrow(
      xa: 98.0,
      ya: 250.0,
      xl: 62.0,
      key: 0.0,
      lean: 18.0,
      turns: 0.0,
      vy0: 971.0973174713232,
      ta: 0.4414078715778742,
      tl: 1.0391308235152472,
      top: 643.0,
      vb: 394.4971482786662,
      tb: 0.35863377116242384,
      launch: 0.93,
      hit: 1.9691308235152474,
    ),
    TekThrow(
      xa: 146.0,
      ya: 180.0,
      xl: 154.0,
      key: 2.0,
      lean: 0.0,
      turns: 1.0,
      vy0: 1118.4945239025535,
      ta: 0.508406601773888,
      tl: 1.1972791985183473,
      top: 702.0,
      vb: 454.65591385134314,
      tb: 0.4133235580466756,
      launch: 0.96,
      hit: 2.1572791985183475,
    ),
    TekThrow(
      xa: 188.0,
      ya: 146.0,
      xl: 170.0,
      key: 4.0,
      lean: -12.0,
      turns: 0.0,
      vy0: 1183.4821502667457,
      ta: 0.5379464319394299,
      tl: 1.2856702506659095,
      top: 761.0,
      vb: 493.4977203594765,
      tb: 0.4486342912358877,
      launch: 0.99,
      hit: 2.2756702506659092,
    ),
    TekThrow(
      xa: 228.0,
      ya: 142.0,
      xl: 234.0,
      key: 1.0,
      lean: 14.0,
      turns: 0.0,
      vy0: 1190.894621702525,
      ta: 0.5413157371375114,
      tl: 1.2161894626999645,
      top: 643.0,
      vb: 445.4166588712191,
      tb: 0.4049242353374719,
      launch: 1.02,
      hit: 2.2361894626999645,
    ),
    TekThrow(
      xa: 270.0,
      ya: 170.0,
      xl: 256.0,
      key: 3.0,
      lean: 0.0,
      turns: -1.0,
      vy0: 1137.9938488410207,
      ta: 0.5172699312913731,
      tl: 1.212709622160656,
      top: 702.0,
      vb: 458.99019597372666,
      tb: 0.4172638145215697,
      launch: 1.05,
      hit: 2.262709622160656,
    ),
    TekThrow(
      xa: 318.0,
      ya: 236.0,
      xl: 342.0,
      key: 5.0,
      lean: -20.0,
      turns: 0.0,
      vy0: 1002.3123265729101,
      ta: 0.45559651207859553,
      tl: 1.1464457917863529,
      top: 761.0,
      vb: 455.96052460711985,
      tb: 0.4145095678246544,
      launch: 1.08,
      hit: 2.226445791786353,
    ),
    TekThrow(
      xa: 372.0,
      ya: 330.0,
      xl: 366.0,
      key: 7.0,
      lean: 28.0,
      turns: 0.0,
      vy0: 768.7847553119143,
      ta: 0.34944761605087016,
      tl: 1.016871428522785,
      top: 820.0,
      vb: 440.4997162314637,
      tb: 0.4004542874831488,
      launch: 1.31,
      hit: 2.326871428522785,
    ),
  ]);
  static double RESEAT = 2.46;
  static double RESEAT_STAGGER = 0.035;
  static Values<Values<double>> PRESSES = Values([
    Values([EF.explode, 0.82, 1.65]),
    Values([EF.ripple, 3.17, 3.32]),
    Values([EF.bloom, 4.6, 6.0]),
  ]);
  static final HITS = Values([
    Values([6.0, 1.854632303159478, 1.0]),
    Values([6.0, 2.242634177569196, 0.45]),
    Values([0.0, 1.9691308235152474, 1.0]),
    Values([0.0, 2.3277645946776713, 0.45]),
    Values([2.0, 2.1572791985183475, 1.0]),
    Values([2.0, 2.570602756565023, 0.45]),
    Values([4.0, 2.2756702506659092, 1.0]),
    Values([4.0, 2.724304541901797, 0.45]),
    Values([1.0, 2.2361894626999645, 1.0]),
    Values([1.0, 2.6411136980374366, 0.45]),
    Values([3.0, 2.262709622160656, 1.0]),
    Values([3.0, 2.679973436682226, 0.45]),
    Values([5.0, 2.226445791786353, 1.0]),
    Values([5.0, 2.6409553596110076, 0.45]),
    Values([7.0, 2.326871428522785, 1.0]),
    Values([7.0, 2.7273257160059337, 0.45]),
  ]);
  static Values<Values<double>> ACTIVE = Values([
    Values([EF.explode, 0.84, 3.17]),
    Values([EF.ripple, 3.17, 4.6]),
    Values([EF.bloom, 4.6, 6.72]),
  ]);
  static double pressDepth(double t, double a, double b) {
    if ((t < a)) {
      return 0.0;
    }
    if ((t < (a + 0.06))) {
      return easeOut(seg(t, a, (a + 0.06)));
    }
    if ((t < b)) {
      return 1.0;
    }
    return math.max(0.0, springAt((t - b), 1.0, 0.0, 0.0, SPRING.snap));
  }

  static TekFlight flight(TekThrow h, double tau, double sx) {
    double x =
        ((sx + (((h.xa - sx)) * ((1.0 - math.exp((((-tau * XK)) / h.ta)))))) +
        (((h.xl - h.xa)) *
            smooth((h.ta + (0.2 * ((h.tl - h.ta)))), h.tl, tau)));
    double y;
    double rot;
    if ((tau < h.tl)) {
      y = ((BUBBLE_BASE - (h.vy0 * tau)) + (((0.5 * GRAV) * tau) * tau));
      double u = (tau / h.tl);
      rot =
          ((h.lean * math.sin((math.pi * u))) +
          ((h.turns * 360.0) * easeInOut(seg(u, 0.4, 1.0))));
    } else {
      double tp = (tau - h.tl);
      y = (((tp < h.tb))
          ? ((h.top - (h.vb * tp)) + (((0.5 * GRAV) * tp) * tp))
          : h.top);
      rot =
          ((h.turns * 360.0) +
          (((((((h.lean >= 0.0)) ? 1.0 : -1.0)) * 9.0) *
                  math.exp((-7.0 * tp))) *
              math.sin((16.0 * tp))));
    }
    double s = (1.0 + (((TYPE.hero - 1.0)) * easeOut(seg(tau, 0.0, 0.16))));
    return TekFlight(x: x, y: y, rot: rot, s: s);
  }

  static double bloomScrub(double t) {
    if ((t < 4.66)) {
      return 0.0;
    }
    if ((t < 5.2)) {
      return (0.62 * easeInOut(seg(t, 4.66, 5.2)));
    }
    if ((t < 5.6)) {
      return mix(0.62, 0.3, easeInOut(seg(t, 5.2, 5.6)));
    }
    if ((t < 6.02)) {
      return mix(0.3, 1.0, easeInOut(seg(t, 5.6, 6.02)));
    }
    return 1.0;
  }

  static TekHero heroAt(double t, double i, TekGeo geo, Values<double> depth) {
    TekHero hero = TekHero(
      x: geo.fieldX[i],
      y: FIELD_BASE,
      rot: 0.0,
      s: 1.0,
      lime: 0.0,
      home: 0.0,
      font: 0.0,
      w: 0.0,
      vx: 0.0,
      vy: 0.0,
      blur: 0.0,
      mb: 0.0,
    );
    double bx = geo.bubbleX[i];
    TekThrow h = THROWS[i];
    double tSend = (0.28 + (0.018 * i));
    double tReseat = (RESEAT + (RESEAT_STAGGER * i));
    double tLift = (3.23 + (0.012 * i));
    double tBack = (6.05 + (0.02 * i));
    double tHome = (6.7 + (0.045 * i));
    if ((t < tSend)) {
      return hero;
    }
    if ((t < h.launch)) {
      double k = springAt((t - tSend), 0.0, 1.0, 0.0, SPRING.glide);
      hero.x = mix(geo.fieldX[i], bx, k);
      hero.y =
          (mix(FIELD_BASE, BUBBLE_BASE, k) -
          (22.0 * math.sin((math.pi * clamp01(k)))));
      hero.s = (1.0 + (0.12 * math.sin((math.pi * clamp01(k)))));
      hero.home = smooth(0.35, 0.75, k);
      hero.font = (((k > 0.5)) ? 1.0 : 0.0);
      return hero;
    }
    hero.font = 1.0;
    hero.home = 1.0;
    if ((t < tReseat)) {
      TekFlight f = flight(h, (t - h.launch), bx);
      hero.x = f.x;
      hero.y =
          (f.y + (((((t - h.launch) > h.tl)) ? (4.0 * depth[h.key]) : 0.0)));
      hero.rot = f.rot;
      hero.s = f.s;
      hero.lime = seg((t - h.launch), 0.0, 0.08);
      hero.mb = 1.0;
      return hero;
    }
    if ((t < tLift)) {
      double r0 = (tReseat - h.launch);
      TekFlight a = flight(h, r0, bx);
      TekFlight b = flight(h, (r0 - 0.004), bx);
      double tr = (t - tReseat);
      hero.x = springAt(tr, a.x, bx, (((a.x - b.x)) / 0.004), SPRING.pop);
      hero.y = springAt(
        tr,
        a.y,
        BUBBLE_BASE,
        (((a.y - b.y)) / 0.004),
        SPRING.pop,
      );
      hero.rot = springAt(tr, a.rot, (h.turns * 360.0), 0.0, SPRING.pop);
      hero.s = math.max(0.8, springAt(tr, a.s, 1.0, 0.0, SPRING.pop));
      hero.lime = (1.0 - smooth(0.28, 0.42, tr));
      hero.mb = 1.0;
      return hero;
    }
    if ((t < tHome)) {
      double k = springAt((t - tLift), 0.0, 1.0, 0.0, SPRING.glide);
      if ((t >= tBack)) {
        k = springAt((t - tBack), 1.0, 0.0, 0.0, SPRING.pop);
      }
      double sx = geo.stageX[i];
      hero.x = mix(bx, sx, k);
      hero.y = mix(BUBBLE_BASE, G.stageY, k);
      hero.s = mix(1.0, TYPE.stage, k);
      hero.lime = (((t < tBack)) ? smooth(0.0, 0.3, k) : smooth(0.1, 0.5, k));
      hero.rot = 0.0;
      double pr = seg(t, 3.42, 4.72);
      if (((pr > 0.0) && (pr < 1.0))) {
        TekPose e = effectPose(EF.ripple, pr, i, geo.n, (28.0 / 6.0), true);
        hero.y += e.dy;
        hero.rot += e.rot;
      }
      double pb = bloomScrub(t);
      if (((pb > 0.0) && (pb < 1.0))) {
        double push = 0.0;
        double total = 0.0;
        for (double j = 0.0; j < geo.n; j += 1.0) {
          TekPose ej = effectPose(EF.bloom, pb, j, geo.n, 1.0, true);
          double grow = ((ej.sc * geo.w[j]) * TYPE.stage);
          if ((j < i)) {
            push += grow;
          }
          if ((j == i)) {
            push += (grow / 2.0);
          }
          total += grow;
        }
        TekPose e = effectPose(EF.bloom, pb, i, geo.n, 1.0, true);
        hero.x += (push - (total / 2.0));
        hero.s *= (1.0 + e.sc);
        hero.w = e.w;
      }
      return hero;
    }
    double k = springAt((t - tHome), 0.0, 1.0, 0.0, SPRING.glide);
    hero.x = mix(bx, geo.fieldX[i], k);
    hero.y =
        (mix(BUBBLE_BASE, FIELD_BASE, k) -
        (14.0 * math.sin((math.pi * clamp01(k)))));
    hero.home = (1.0 - smooth(0.25, 0.65, k));
    hero.font = (((k > 0.5)) ? 0.0 : 1.0);
    return hero;
  }

  static TekKeys keysAt(double t) {
    Values<double> depth = Values([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
    Values<double> kick = Values([
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
    ]);
    Values<double> active = Values([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
    for (double j = 0.0; j < PRESSES.length; j += 1.0) {
      double k = PRESSES[j][0.0];
      double a = PRESSES[j][1.0];
      double b = PRESSES[j][2.0];
      depth[k] = math.max(depth[k], pressDepth(t, a, b));
    }
    for (double j = 0.0; j < HITS.length; j += 1.0) {
      double k = HITS[j][0.0];
      double a = HITS[j][1.0];
      double s = HITS[j][2.0];
      if ((t < a)) {
        continue;
      }
      double d = (((t < (a + 0.06)))
          ? (s * easeOut(seg(t, a, (a + 0.06))))
          : math.max(
              0.0,
              springAt(((t - a) - 0.06), s, 0.0, 0.0, SPRING.snap),
            ));
      depth[k] = math.max(depth[k], d);
      if (((s == 1.0) && (t < (a + 0.8)))) {
        kick[k] = seg(t, a, (a + 0.8));
      }
    }
    for (double j = 0.0; j < ACTIVE.length; j += 1.0) {
      double k = ACTIVE[j][0.0];
      double a = ACTIVE[j][1.0];
      double b = ACTIVE[j][2.0];
      active[k] = math.max(
        active[k],
        (seg(t, a, (a + 0.12)) * ((1.0 - seg(t, b, (b + 0.12))))),
      );
    }
    return TekKeys(depth: depth, kick: kick, active: active);
  }

  static TekFrame frameAt(double tIn, TekGeo geo) {
    double t = (((((tIn % LOOP)) + LOOP)) % LOOP);
    TekKeys keys = keysAt(t);
    double rise = (((t < 0.28))
        ? 0.0
        : (((t < 6.7))
              ? springAt((t - 0.28), 0.0, 1.0, 0.0, SPRING.glide)
              : springAt((t - 6.7), 1.0, 0.0, 0.0, SPRING.glide)));
    double body = (((t < 0.3))
        ? 0.0
        : (((t < 6.72))
              ? springAt((t - 0.3), 0.0, 1.0, 0.0, SPRING.pop)
              : math.max(
                  0.0,
                  springAt((t - 6.72), 1.0, 0.0, 0.0, SPRING.glide),
                )));
    double squash = (((t < 0.62))
        ? 0.0
        : springAt((t - 0.62), 0.04, 0.0, 0.0, SPRING.pop));
    double blip = (((t < (RESEAT + 0.37)))
        ? 0.0
        : springAt(((t - RESEAT) - 0.37), 0.0, 0.0, 0.7, SPRING.pop));
    double shell = 1.0;
    if (((t >= BURST) && (t < (RESEAT + 0.6)))) {
      double away = 0.0;
      for (double i = 0.0; i < geo.n; i += 1.0) {
        away +=
            (smooth(THROWS[i].launch, (THROWS[i].launch + 0.06), t) *
            ((1.0 -
                smooth(0.28, 0.42, ((t - RESEAT) - (RESEAT_STAGGER * i))))));
      }
      shell = (1.0 - (((0.6 * away)) / geo.n));
    } else {
      if (((t >= 3.23) && (t < 6.6))) {
        shell =
            (1.0 -
            ((0.6 * smooth(3.23, 3.42, t)) * ((1.0 - smooth(6.15, 6.45, t)))));
      }
    }
    double sendS = 1.0;
    if (((t >= 0.2) && (t < 0.26))) {
      sendS = mix(1.0, 0.88, easeOut(seg(t, 0.2, 0.26)));
    } else {
      if (((t >= 0.26) && (t < 0.4))) {
        sendS = mix(0.88, 1.06, easeOut(seg(t, 0.26, 0.4)));
      } else {
        if (((t >= 0.4) && (t < 0.52))) {
          sendS = mix(1.06, 1.0, easeInOut(seg(t, 0.4, 0.52)));
        }
      }
    }
    double arrowY = (-2.0 * math.sin((math.pi * seg(t, 0.2, 0.42))));
    double placeholder = (((t < 6.7))
        ? easeOut(seg(t, 0.46, 0.66))
        : (1.0 - easeInOut(seg(t, 6.7, 6.9))));
    double select = (((t < 1.0))
        ? (1.0 - easeInOut(seg(t, 0.2, 0.3)))
        : easeInOut(seg(t, 7.3, 7.5)));
    Values<TekHero> hero = Values<TekHero>([]);
    for (double i = 0.0; i < geo.n; i += 1.0) {
      TekHero a = heroAt(t, i, geo, keys.depth);
      TekHero b = heroAt((t - (1.0 / 240.0)), i, geo, keys.depth);
      a.vx = (((a.x - b.x)) * 240.0);
      a.vy = (((a.y - b.y)) * 240.0);
      hero.add(a);
    }
    Values<double> dips = Values([0.0, 0.0, 0.0]);
    double pr = seg(t, 3.42, 4.72);
    if (((pr > 0.0) && (pr < 1.0))) {
      for (double i = 0.0; i < geo.n; i += 1.0) {
        TekPose e = effectPose(EF.ripple, pr, i, geo.n, 1.0, true);
        double lift = (-e.dy / 6.0);
        for (double s = 0.0; s < geo.spans.length; s += 1.0) {
          if (((hero[i].x >= geo.spans[s][0.0]) &&
              (hero[i].x <= geo.spans[s][1.0]))) {
            dips[s] = math.max(dips[s], (3.0 * lift));
          }
        }
      }
    }
    double amp =
        (1.0 - ((0.6 * smooth(0.82, 1.02, t)) * ((1.0 - smooth(6.3, 6.5, t)))));
    double keyP = (((t % CYCLE)) / CYCLE);
    return TekFrame(
      rise: rise,
      body: body,
      squash: squash,
      blip: blip,
      shell: shell,
      sendS: sendS,
      arrowY: arrowY,
      placeholder: placeholder,
      select: select,
      hero: hero,
      depth: keys.depth,
      kick: keys.kick,
      active: keys.active,
      amp: amp,
      keyP: keyP,
      dips: dips,
    );
  }

  static TekLive blankLive() {
    return TekLive(
      x: Values<double>([]),
      y: Values<double>([]),
      vx: Values<double>([]),
      vy: Values<double>([]),
      rot: Values<double>([]),
      s: Values<double>([]),
      lime: Values<double>([]),
      home: Values<double>([]),
      font: Values<double>([]),
      mode: Values<double>([]),
      wait: Values<double>([]),
      rest: Values<double>([]),
      drag: Values<double>([]),
      target: 0.0,
      rise: 0.0,
      riseV: 0.0,
      body: 0.0,
      bodyV: 0.0,
      depth: Values([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
      depthV: Values([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
      kick: Values([-1.0, -1.0, -1.0, -1.0, -1.0, -1.0, -1.0, -1.0]),
      held: -1.0,
      active: -1.0,
      effW: Values([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
      effT: 0.0,
      amp: 1.0,
      finger: 0.0,
      fx: 0.0,
      fy: 0.0,
      fvx: 0.0,
      fvy: 0.0,
      sendS: 1.0,
      sendV: 0.0,
      hapticT: -1.0,
      returning: 0.0,
    );
  }

  static TekVec2 homeOf(TekGeo g, double i, double target) {
    return (((target == 1.0))
        ? TekVec2(x: g.bubbleX[i], y: BUBBLE_BASE)
        : TekVec2(x: g.fieldX[i], y: FIELD_BASE));
  }

  static void stepLive(TekLive l, double dt, TekGeo geo, double tnow) {
    double n = geo.n;
    double sub = 4.0;
    double h = (dt / sub);
    Values<double> springTo(double x, double v, double to, double k, double d) {
      double a = ((-k * ((x - to))) - (d * v));
      double v2 = (v + (a * h));
      return Values([(x + (v2 * h)), v2]);
    }

    for (double s = 0.0; s < sub; s += 1.0) {
      Values<double> r = springTo(
        l.rise,
        l.riseV,
        l.target,
        SPRING.glide.k,
        SPRING.glide.d,
      );
      l.rise = r[0.0];
      l.riseV = r[1.0];
      Values<double> b = springTo(
        l.body,
        l.bodyV,
        l.target,
        SPRING.pop.k,
        SPRING.pop.d,
      );
      l.body = math.max(0.0, b[0.0]);
      l.bodyV = b[1.0];
      Values<double> sd = springTo(
        l.sendS,
        l.sendV,
        1.0,
        SPRING.pop.k,
        SPRING.pop.d,
      );
      l.sendS = sd[0.0];
      l.sendV = sd[1.0];
    }
    for (double k = 0.0; k < 8.0; k += 1.0) {
      double to = (((l.held == k)) ? 1.0 : 0.0);
      for (double s = 0.0; s < sub; s += 1.0) {
        Values<double> r = springTo(
          l.depth[k],
          l.depthV[k],
          to,
          (((to == 1.0)) ? 2400.0 : SPRING.snap.k),
          (((to == 1.0)) ? 90.0 : SPRING.snap.d),
        );
        l.depth[k] = r[0.0];
        l.depthV[k] = r[1.0];
      }
      if ((l.kick[k] >= 0.0)) {
        l.kick[k] = ((((l.kick[k] + dt) > 0.8)) ? -1.0 : (l.kick[k] + dt));
      }
    }
    double kb = (1.0 - math.exp((-dt / 0.07)));
    for (double e = 0.0; e < 8.0; e += 1.0) {
      l.effW[e] += (((((((l.active == e)) ? 1.0 : 0.0)) - l.effW[e])) * kb);
    }
    l.effT += dt;
    double staged = 0.0;
    double busy = 0.0;
    for (double i = 0.0; i < n; i += 1.0) {
      double m = l.mode[i];
      if ((m == 4.0)) {
        staged = 1.0;
      }
      if (((m == 2.0) || (m == 3.0))) {
        busy = 1.0;
      }
      if ((l.wait[i] > 0.0)) {
        l.wait[i] -= dt;
        continue;
      }
      double tx = 0.0;
      double ty = 0.0;
      double ts = 1.0;
      double tl = 0.0;
      if ((m == 0.0)) {
        TekVec2 p = homeOf(geo, i, l.target);
        tx = p.x;
        ty = p.y;
        double dist = _hypot((l.x[i] - tx), (l.y[i] - ty));
        tl = (((dist > 14.0)) ? 1.0 : 0.0);
        if ((dist < 40.0)) {
          l.home[i] += (((l.target - l.home[i])) * kb);
          l.font[i] = l.target;
        }
      } else {
        if ((m == 1.0)) {
          if ((i == 0.0)) {
            tx = l.fx;
            ty = (l.fy + 20.0);
          } else {
            double dx = (l.x[i] - l.x[(i - 1.0)]);
            double dy = (l.y[i] - l.y[(i - 1.0)]);
            double d = math.max(_hypot(dx, dy), 0.001);
            double gap = ((0.6 * 15.0) * TYPE.hero);
            tx = (l.x[(i - 1.0)] + (((dx / d)) * gap));
            ty = (l.y[(i - 1.0)] + (((dy / d)) * gap));
          }
          ts = TYPE.hero;
          tl = 1.0;
          l.font[i] = 1.0;
        } else {
          if ((m == 4.0)) {
            tx = geo.stageX[i];
            ty = G.stageY;
            ts = TYPE.stage;
            tl = 1.0;
            l.font[i] = 1.0;
            l.home[i] = 1.0;
          }
        }
      }
      if ((((m == 0.0) || (m == 1.0)) || (m == 4.0))) {
        TekSpringSpec sp = (((m == 1.0))
            ? SPRING.chain
            : (((m == 4.0)) ? SPRING.glide : SPRING.pop));
        for (double s = 0.0; s < sub; s += 1.0) {
          Values<double> rx = springTo(l.x[i], l.vx[i], tx, sp.k, sp.d);
          Values<double> ry = springTo(l.y[i], l.vy[i], ty, sp.k, sp.d);
          l.x[i] = rx[0.0];
          l.vx[i] = rx[1.0];
          l.y[i] = ry[0.0];
          l.vy[i] = ry[1.0];
        }
        l.s[i] += (((ts - l.s[i])) * ((1.0 - math.exp((-dt / 0.09)))));
        l.lime[i] += (((tl - l.lime[i])) * ((1.0 - math.exp((-dt / 0.06)))));
        double r =
            (((((((((l.rot[i] + 180.0)) % 360.0)) + 360.0)) % 360.0)) - 180.0);
        l.rot[i] = (r * math.exp((-dt / 0.08)));
        continue;
      }
      if ((m == 3.0)) {
        l.rest[i] += dt;
        continue;
      }
      l.s[i] += (((TYPE.hero - l.s[i])) * ((1.0 - math.exp((-dt / 0.05)))));
      l.lime[i] += (((1.0 - l.lime[i])) * ((1.0 - math.exp((-dt / 0.03)))));
      l.font[i] = 1.0;
      l.home[i] = 1.0;
      for (double s = 0.0; s < sub; s += 1.0) {
        double y0 = l.y[i];
        l.vy[i] += (GRAV * h);
        l.vx[i] *= math.exp((-h / l.drag[i]));
        l.x[i] += (l.vx[i] * h);
        l.y[i] += (l.vy[i] * h);
        l.rot[i] += ((l.vx[i] * h) * 0.25);
        if (((l.x[i] < 14.0) || (l.x[i] > 388.0))) {
          l.x[i] = math.min(math.max(l.x[i], 14.0), 388.0);
          l.vx[i] = (-0.3 * l.vx[i]);
        }
        if ((l.vy[i] > 0.0)) {
          for (double k = 0.0; k < 8.0; k += 1.0) {
            double kx = G.keyX[(k % 2.0)];
            double top =
                ((G.keyY[_floor((k / 2.0))] + LAND) + (4.0 * l.depth[k]));
            if (((l.x[i] < (kx + 4.0)) || (l.x[i] > ((kx + G.keyW) - 4.0)))) {
              continue;
            }
            if (((y0 <= top) && (l.y[i] >= top))) {
              l.y[i] = top;
              double strength = math.min(1.0, (l.vy[i] / 1200.0));
              if ((l.vy[i] > 160.0)) {
                l.vy[i] = (-REST * l.vy[i]);
                l.depth[k] = math.max(l.depth[k], strength);
                l.depthV[k] = 0.0;
                if ((strength > 0.5)) {
                  l.kick[k] = 0.0;
                }
                l.hapticT = tnow;
              } else {
                l.vy[i] = 0.0;
                l.mode[i] = 3.0;
                l.rest[i] = 0.0;
              }
              break;
            }
          }
        }
        if (((l.y[i] > 832.0) && (l.mode[i] == 2.0))) {
          l.y[i] = 832.0;
          l.vy[i] = 0.0;
          l.mode[i] = 3.0;
        }
        if ((l.mode[i] == 3.0)) {
          break;
        }
      }
    }
    if ((((busy != 0.0) && (l.returning == 0.0)) && (l.finger != 1.0))) {
      bool settled = true;
      for (double i = 0.0; i < n; i += 1.0) {
        if ((l.mode[i] == 2.0)) {
          settled = false;
        }
        if (((l.mode[i] == 3.0) && (l.rest[i] < 0.3))) {
          settled = false;
        }
      }
      bool long = false;
      for (double i = 0.0; i < n; i += 1.0) {
        if (((l.mode[i] == 3.0) && (l.rest[i] > 1.2))) {
          long = true;
        }
      }
      if ((settled || long)) {
        l.returning = 1.0;
        double order = 0.0;
        for (double i = 0.0; i < n; i += 1.0) {
          if (((l.mode[i] == 2.0) || (l.mode[i] == 3.0))) {
            l.wait[i] = (0.035 * order);
            l.mode[i] = 0.0;
            order += 1.0;
          }
        }
      }
    }
    l.amp +=
        ((((((((staged != 0.0) || (busy != 0.0))) ? 0.4 : 1.0)) - l.amp)) *
        ((1.0 - math.exp((-dt / 0.12)))));
  }

  static TekFrame liveFrame(
    TekLive l,
    TekGeo g,
    double tnow,
    double n0,
    bool reduced,
  ) {
    double n = g.n;
    Values<TekHero> hero = Values<TekHero>([]);
    double p = ((((((l.effT % CYCLE)) + CYCLE)) % CYCLE) / CYCLE);
    Values<double> dips = Values([0.0, 0.0, 0.0]);
    for (double i = 0.0; i < n; i += 1.0) {
      double x = l.x[i];
      double y = l.y[i];
      double rot = l.rot[i];
      double s = l.s[i];
      double w = 0.0;
      double blur = 0.0;
      if ((l.mode[i] == 4.0)) {
        double dx = 0.0;
        double dy = 0.0;
        double dr = 0.0;
        double sc = 0.0;
        for (double e = 0.0; e < 8.0; e += 1.0) {
          double k = l.effW[e];
          if ((k < 0.002)) {
            continue;
          }
          double u = (((e == EF.ripple))
              ? (28.0 / 6.0)
              : (((e == EF.explode)) ? 2.0 : TYPE.stage));
          TekPose a = effectPose(e, p, i, n, u, true);
          dx += (a.dx * k);
          dy += (a.dy * k);
          dr += (a.rot * k);
          sc += ((((((e == EF.big)) ? 0.5 : 1.0)) * a.sc) * k);
          w += (a.w * k);
          blur += (a.blur * k);
        }
        x = ((201.0 + (((x - 201.0)) * ((1.0 + sc)))) + dx);
        y += dy;
        rot += dr;
        s *= (1.0 + sc);
        if ((l.effW[EF.ripple] > 0.01)) {
          for (double sp = 0.0; sp < g.spans.length; sp += 1.0) {
            if (((x >= g.spans[sp][0.0]) && (x <= g.spans[sp][1.0]))) {
              dips[sp] = math.max(dips[sp], (((3.0 * -dy)) / 28.0));
            }
          }
        }
      }
      hero.add(
        TekHero(
          x: x,
          y: y,
          rot: rot,
          s: s,
          lime: l.lime[i],
          home: l.home[i],
          font: l.font[i],
          w: w,
          vx: l.vx[i],
          vy: l.vy[i],
          blur: blur,
          mb:
              (((((l.mode[i] == 1.0) || (l.mode[i] == 2.0)) ||
                  ((l.mode[i] == 0.0) && (l.lime[i] > 0.3))))
              ? 1.0
              : 0.0),
        ),
      );
    }
    double away = 0.0;
    for (double i = 0.0; i < n; i += 1.0) {
      away += l.lime[i];
    }
    Values<double> kick = Values([
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
      -1.0,
    ]);
    Values<double> active = Values([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
    for (double k = 0.0; k < 8.0; k += 1.0) {
      kick[k] = (((l.kick[k] >= 0.0)) ? (l.kick[k] / 0.8) : -1.0);
      active[k] = l.effW[k];
    }
    double kp = ((((((((tnow - n0)) % CYCLE)) + CYCLE)) % CYCLE) / CYCLE);
    return TekFrame(
      rise: l.rise,
      body: l.body,
      squash: 0.0,
      blip: 0.0,
      shell: (((l.target == 1.0)) ? (1.0 - (((0.6 * away)) / n)) : 1.0),
      sendS: l.sendS,
      arrowY: 0.0,
      placeholder: math.min(math.max(l.body, 0.0), 1.0),
      select: (1.0 - math.min(math.max((l.body * 3.0), 0.0), 1.0)),
      hero: hero,
      depth: l.depth.copy(),
      kick: kick,
      active: active,
      amp: l.amp,
      keyP: ((reduced) ? 0.0 : kp),
      dips: dips,
    );
  }

  static TekGeo makeGeo(
    Values<double> fieldAdv,
    Values<double> bubbleAdv,
    Values<double> inkH,
    Values<Values<double>> spans,
  ) {
    Values<double> centres(Values<double> adv, double x0, double k) {
      final out = <double>[];
      var pen = x0;
      for (final a in adv.items) {
        out.add(pen + a * k / 2);
        pen += a * k;
      }
      return Values(out);
    }

    final w = bubbleAdv.items.fold(0.0, (a, b) => a + b);
    final bw = w + 22;
    final bl = 384 - bw;
    return TekGeo(
      n: bubbleAdv.length,
      fieldX: centres(fieldAdv, 69.0, 1.0),
      bubbleX: centres(bubbleAdv, bl + 11, 1.0),
      stageX: centres(bubbleAdv, 201 - w * TYPE.stage / 2, TYPE.stage),
      w: bubbleAdv,
      h: inkH,
      bubbleL: bl,
      bubbleW: bw,
      spans: spans,
    );
  }
}
