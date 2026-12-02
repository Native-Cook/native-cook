import 'dart:math' as math;
import 'dart:ui';

/// The garden's numbers, as in `ZenSandGardenMetrics` (Swift).
abstract final class ZsgMetrics {
  // The height map: the sand's shape kept as a grey level, `heightScale` pixels per point. `base`
  // is level sand, darker is lower, lighter is higher. It is only ever drawn into.
  static const double heightScale = 2;
  static const double base = .5;

  // The rake: `tines` teeth `tineGap` pt apart; a groove under each tooth, a ridge between them and
  // a berm on either side, `rakeHalf` pt from the middle.
  static const int tines = 5;
  static const double tineGap = 9;
  static const double rakeHalf = tineGap * 3;
  static const double groove = .3;
  static const int profileSteps = 48;
  static const double stampStep = 1.5;
  static const double follow = 32;
  static const double substep = 1 / 240;
  static const double turn = 24;
  static const double stoneClearance = .85;
  static const double barLength = (tines - 1) * tineGap + 18;
  static const double barThick = 8;
  static const double handleLength = 220;
  static const double handleThick = 6;
  static const double rakeLift = 7;
  static const double fade = .18;

  // A tap on a stone sends `rings` grooves out round it over `rippleTime` s.
  static const int rings = 5;
  static const double rippleTime = 1.3;
  static const int ringStops = 72;
  // The smoothing sweep.
  static const double pile = 44;
  static const double sweepTime = 2.6;
  static const double streakPeriod = 37;
  static const streaks = <double>[
    0.0,
    0.62,
    0.15,
    0.9,
    0.35,
    0.05,
    0.7,
    0.48,
    0.95,
    0.22,
    0.55,
    0.1,
    0.8,
    0.3,
  ];
  static const double streakDepth = .02;
  static const double smoothSwipe = 40;
  static const double userHold = 4;
  static const double panSlop = 4;
  static const double tapSlop = 10;
  static const double tapTime = .5;

  // Light: a low warm sun swinging about its bearing and height once per `loop`.
  static const double sunBearing = -138;
  static const double sunSwing = 26;
  static const double sunLow = 17;
  static const double sunHigh = 25;
  static const sunMorning = <double>[1.0, 0.9, 0.74];
  static const sunEvening = <double>[1.0, 0.74, 0.56];
  static const sky = <double>[0.52, 0.55, 0.64];

  /// Glints twinkle at 2.3 rad/s in Swift; here 7 periods per loop (2.44 rad/s) so the loop closes.
  static const double twinkle = 2 * math.pi * 7 / loop;

  // autoPlay, one `loop` from smooth sand: a spiral, three rows of waves, the stones rung one
  // after another, then the sweep, then rest.
  static const double loop = 18;
  static const double spiralFrom = .8;
  static const double spiralTime = 4.6;
  static const spiralCentre = Offset(.63, .25);
  static const double spiralTurns = 2.4;
  static const double spiralInner = 16;
  static const double spiralOuter = 124;
  static const double rowsFrom = 5.8;
  static const double rowTime = 1.3;
  static const double rowPause = .16;
  static const double rowTop = .66;
  static const double rowGap = rakeHalf * 2;
  static const double rowWave = 12;
  static const double rowWavelength = 96;
  static const ringAt = <double>[10.6, 11.2, 11.8];
  static const double sweepAt = 13.2;

  static const stones = <ZsgStone>[
    ZsgStone(.27, .42, 48, 36, .12, .6, .05, 2.1, .025, .4, [
      .4,
      .41,
      .43,
    ], .85),
    ZsgStone(.74, .6, 33, 27, .09, 2.2, .06, .9, .02, 1.7, [.56, .5, .44], .4),
    ZsgStone(.41, .79, 21, 19, .14, 1.3, .04, 3.0, .03, 2.6, [.31, .3, .3], 1),
  ];

  /// The rake's cross-section: grooves under the teeth, ridges between, berms at the edges.
  static double profile(double u) {
    final a = u.abs();
    const edge = tineGap * 2.5;
    if (a <= edge) return base - groove * math.cos(2 * math.pi * u / tineGap);
    final t = math.min(1.0, (a - edge) / (rakeHalf - edge));
    final s = t * t * (3 - 2 * t);
    return base + groove * (1 - s);
  }

  static double easeInOut(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  static double easeOut(double t) => 1 - math.pow(1 - t, 3).toDouble();
  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  /// The sun at engine time [elapsed]: (direction x, y, z), colour and bearing (radians) and rise.
  static (double, double, double, double, double, double, double, double) sunAt(
    double elapsed,
  ) {
    final phase = elapsed / loop * math.pi * 2;
    final day = math.sin(phase);
    final bearing = (sunBearing + sunSwing * day) * math.pi / 180;
    final rise =
        (sunLow + (sunHigh - sunLow) * (.5 + .5 * math.cos(phase))) *
        math.pi /
        180;
    final warm = .5 + .5 * day;
    double c(int i) => sunMorning[i] + (sunEvening[i] - sunMorning[i]) * warm;
    return (
      math.cos(rise) * math.cos(bearing),
      math.cos(rise) * math.sin(bearing),
      math.sin(rise),
      c(0),
      c(1),
      c(2),
      bearing,
      rise,
    );
  }
}

/// A stone, placed as a share of the screen: radius and height in pt, a wobbly outline made of
/// three cosines (amplitude, phase), a tint and how much moss grows at its foot.
class ZsgStone {
  const ZsgStone(
    this.x,
    this.y,
    this.r,
    this.h,
    this.a2,
    this.p2,
    this.a3,
    this.p3,
    this.a5,
    this.p5,
    this.tint,
    this.moss,
  );

  final double x, y, r, h, a2, p2, a3, p3, a5, p5;
  final List<double> tint;
  final double moss;

  Offset centre(Size size) => Offset(x * size.width, y * size.height);

  /// The outline radius at a bearing (the same three cosines the shader uses).
  double radius(double th) =>
      r *
      (1 +
          a2 * math.cos(2 * th + p2) +
          a3 * math.cos(3 * th + p3) +
          a5 * math.cos(5 * th + p5));

  /// Distance from the centre as a share of the outline at that bearing.
  double distance(Offset p, Size size) {
    final q = p - centre(size);
    return q.distance / radius(math.atan2(q.dy, q.dx));
  }

  /// The outer edge of the outline, where its ring grooves start.
  double get reach => r * (1 + a2 + a3 + a5);
}
