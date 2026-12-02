import 'dart:math' as math;
import 'dart:ui';

/// The geometry of a spirograph set, in model units (pt at a scale of 1) around the ring's centre,
/// plus the pens and the autoPlay script (Swift's `SpirographDrawModel`).
///
/// A gear of `teeth` teeth rolls inside a ring of [ringTeeth] teeth. Its centre sits at angle `phi`
/// on a circle of radius R − r; rolling without slipping turns the gear by −(R − r)/r for every
/// radian of `phi`, kept as its own running angle `spin`. A pen in a hole at distance d and angle ψ
/// on the gear traces a hypotrochoid.
abstract final class SpirographDrawModel {
  static const ringR = 150.0;
  static const ringTeeth = 96;
  static const ringBody = 26.0;
  static const toothDepth = 3.2;
  static const bounds = ringR + ringBody + 8;

  /// Tooth counts and tints of the gears, smallest first.
  static const gearTeeth = [30, 40, 56, 72];
  static const gearTint = [0xE3A13B, 0x3F9C9E, 0xD4604F, 0x6A80C8];

  static const inkColor = [0x2541A8, 0xD3402A, 0x11806C, 0x2A2830];
  static const inkName = ['Ultramarine', 'Vermilion', 'Viridian', 'Graphite'];

  static const holes = [0.24, 0.4, 0.56, 0.71, 0.85];
  static const _holeTurn = 1.25;

  static double gearRadius(int teeth) => ringR * teeth / ringTeeth;

  static int _gcd(int a, int b) {
    var x = a, y = b;
    while (y != 0) {
      final t = y;
      y = x % y;
      x = t;
    }
    return x;
  }

  /// Turns of the gear before the pattern closes.
  static int turns(int teeth) => teeth ~/ _gcd(ringTeeth, teeth);

  /// Loops (petals) of the closed pattern.
  static int petals(int teeth) => ringTeeth ~/ _gcd(ringTeeth, teeth);

  /// Distance of a pen hole from the gear's centre; `hole` may be fractional while it morphs.
  static double holeD(double hole, double radius) {
    final i = hole.clamp(0.0, holes.length - 1.0);
    final lo = i.floor();
    final hi = math.min(holes.length - 1, lo + 1);
    final f = i - lo;
    return radius * (holes[lo] + (holes[hi] - holes[lo]) * f);
  }

  /// Angle of a pen hole on the gear.
  static double holePsi(double hole) =>
      _holeTurn * hole.clamp(0.0, holes.length - 1.0);

  static double penX(
    double phi,
    double spin,
    double radius,
    double d,
    double psi,
  ) => (ringR - radius) * math.cos(phi) + d * math.cos(spin + psi);

  static double penY(
    double phi,
    double spin,
    double radius,
    double d,
    double psi,
  ) => (ringR - radius) * math.sin(phi) + d * math.sin(spin + psi);

  static double spinRate(double radius) => -(ringR - radius) / radius;

  /// The outline of a toothed wheel, teeth outward ([outward] 1) or inward (−1).
  static List<Offset> toothOutline(
    int teeth,
    double radius,
    double outward, {
    double depth = toothDepth,
  }) {
    final pts = <Offset>[];
    final step = 2 * math.pi / teeth;
    const profile = [
      (0.0, -1.0),
      (.18, -1.0),
      (.32, 1.0),
      (.68, 1.0),
      (.82, -1.0),
    ];
    for (var k = 0; k < teeth; k++) {
      final a = k * step;
      for (final (t, h) in profile) {
        final r = radius + outward * h * depth * .5;
        pts.add(Offset(r * math.cos(a + t * step), r * math.sin(a + t * step)));
      }
    }
    return pts;
  }

  // autoPlay (seconds): starts and ends at rest on a clean sheet with the 40-tooth gear, hole 3 and
  // ultramarine; every roll is a whole number of the pattern's turns, so the gear ends where it began.
  static const loop = 16.0;
  static const startGear = 1;
  static const startHole = 2;
  static const startInk = 0;
  static const script = <SpirographDrawCue>[
    SpirographDrawCue(.9, roll: 5, time: 5.6),
    SpirographDrawCue(7.0, ink: 1),
    SpirographDrawCue(7.4, gear: 3),
    SpirographDrawCue(7.9, hole: 4),
    SpirographDrawCue(8.4, roll: 3, time: 3.6),
    SpirographDrawCue(12.7, clear: true),
    SpirographDrawCue(14.2, gear: 1, hole: 2, ink: 0),
  ];
}

class SpirographDrawCue {
  const SpirographDrawCue(
    this.at, {
    this.gear,
    this.hole,
    this.ink,
    this.roll,
    this.time,
    this.clear = false,
  });
  final double at;
  final int? gear, hole, ink;
  final double? roll, time;
  final bool clear;
}

/// Swift's `SpirographDrawMetrics`: the clock, pen, gesture, transition and layout numbers.
abstract final class SpirographDrawMetrics {
  static const tick = 1 / 60;
  static const maxTicks = 3;
  static const penStep = .016;
  static const chunk = 96;
  static const flattenAt = 24;
  static const inkWidth = 1.35;
  static const ghostStepsPerTurn = 150;
  static const maxSpin = 14.0;
  static const friction = 1.1;
  static const minSpin = .04;
  static const panSlop = 2.0;
  static const tapTime = .3;
  static const holeStiffness = 170.0;
  static const holeDamping = 26.0;
  static const swapTime = .45;
  static const sheetTime = 1.05;
  static const sheetTurn = -9.0;
  static const coachPeriod = 2.0;
  static const coachSweep = 1.2;
  static const coachRate = 5.0;
  static const ghostRate = 4.0;
  static const userHold = 4.0;

  static const margin = 16.0;
  static const paperPad = 12.0;
  static const headerH = 66.0;
  static const controlsH = 3 * 48.0;
  static const hintH = 34.0;

  static const desk = 0x232428;
  static const text = 0xF2EFE7;
  static const muted = 0x9E9B93;

  static double easeInOut(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

  static double easeOut(double t) =>
      1 - math.pow(1 - t.clamp(0.0, 1.0), 3).toDouble();

  static bool crossed(double before, double t, double at) =>
      before < at && t >= at;

  /// JavaScript's Math.round: halves go up.
  static double round(double x) => (x + .5).floorToDouble();
}

/// Where the paper sits: a square under the header, as large as the width and the room above the
/// controls allow, with the ring scaled to fit inside it.
class SpirographDrawLayout {
  SpirographDrawLayout(this.size, this.insets) {
    final roomTop = insets.top + SpirographDrawMetrics.headerH;
    final roomBottom =
        size.height -
        insets.bottom -
        SpirographDrawMetrics.controlsH -
        SpirographDrawMetrics.hintH -
        16;
    side = math.max(
      0,
      math.min(
        size.width - 2 * SpirographDrawMetrics.margin,
        roomBottom - roomTop - 8,
      ),
    );
    final x = (size.width - side) / 2;
    final y = roomTop + math.max(0, (roomBottom - roomTop - side) / 2);
    paper = Rect.fromLTWH(x, y, side, side);
    center = paper.center;
    scale = side > 0
        ? (side / 2 - SpirographDrawMetrics.paperPad) /
              (SpirographDrawModel.ringR + SpirographDrawModel.ringBody)
        : 1;
  }

  final Size size;
  final EdgeInsetsLike insets;
  late final double side;
  late final Rect paper;
  late final Offset center;
  late final double scale;

  Offset relative(Offset p) => p - center;

  bool onPaper(Offset p) => side > 0 && paper.contains(p);
}

/// The two insets the layout reads (keeps this file free of widgets).
class EdgeInsetsLike {
  const EdgeInsetsLike(this.top, this.bottom);
  final double top, bottom;
}
