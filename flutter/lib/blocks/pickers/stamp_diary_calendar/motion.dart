import 'dart:math' as math;
import 'dart:typed_data';

/// Every size and position of the screen (StampDiaryCalendarGeometry.swift), in reference points of a
/// 402 x 874 pt screen whose top safe area is 62 pt.
abstract final class StampTheme {
  static const refWidth = 402.0, refSafeTop = 62.0;
  static const titleInset = 18.5,
      headerCenterInset = 36.0,
      headerCenterY = 96.0;
  static const paperPitch = 28.0,
      paperPhaseX = 26.0,
      paperPhaseY = 1.3,
      selectionInset = 4.0;
  static const headerRadius = 22.0, selectionRadius = 8.0;
  static const headerSize = 44.0,
      closeGlyph = 14.0,
      closeStroke = 2.0,
      dot = 3.6,
      dotGap = 7.6;
  static const gridLine = 1.0, selectionLine = 1.0;
  static const menuWidth = 196.0,
      menuRow = 44.0,
      menuRadius = 16.0,
      menuGap = 8.0,
      menuPadX = 16.0;
  static const menuTextSize = 15.0,
      menuScaleFrom = .96,
      menuIn = .160,
      menuOut = .120;
  static const weekdayTop = 452.5, gridTop = 488.5, rowHeight = 55.33, rows = 6;
  static const columnWidth = 402.0 / 7.0, heroBottom = weekdayTop;
  static const weekdaySize = 9.5,
      daySize = 11.0,
      yearSize = 17.0,
      yearBaseline = 398.3;
  static const monthSize = 30.0, monthBaseline = 432.3;
  static const perforationRadius = .265;
  static const monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
}

/// A stamp in the collage: top-left corner, size, and dy, how much lower its right edge sits.
class StampQuad {
  const StampQuad(this.x, this.y, this.w, this.h, this.dy);
  final double x, y, w, h, dy;
}

class StampPileItem {
  const StampPileItem(
    this.art,
    this.quad,
    this.blurTop,
    this.blurBottom,
    this.soft,
  );
  final int art;
  final StampQuad quad;
  final double blurTop, blurBottom, soft;
}

class StampMemory {
  const StampMemory(this.day, this.art, this.w, this.h, this.twin);
  final int day, art, twin;
  final double w, h;
}

abstract final class StampData {
  static const pile = [
    StampPileItem(5, StampQuad(288, -34, 120, 150, 10), 0, 0, 1),
    StampPileItem(0, StampQuad(233, 48, 122, 152, 11), 0, 0, 1),
    StampPileItem(1, StampQuad(181, 100, 119, 150, 12), 0, 0, 1),
    StampPileItem(2, StampQuad(129, 150, 121, 160, 12), 0, 0, 1),
    StampPileItem(4, StampQuad(78, 229, 119, 130, 9), 0, 0, 1),
    StampPileItem(3, StampQuad(24, 291, 122, 168, 10), 0, 2.6, .55),
    StampPileItem(6, StampQuad(-30, 355, 122, 150, 10), 1.6, 5, .25),
  ];
  static const memories = [
    StampMemory(5, 0, 44, 44, 1),
    StampMemory(9, 1, 35, 44, 2),
    StampMemory(10, 2, 35, 44, 3),
    StampMemory(12, 4, 44, 44, 4),
    StampMemory(19, 6, 44, 44, -1),
    StampMemory(23, 7, 35, 44, -1),
    StampMemory(30, 8, 35, 44, -1),
  ];
  static const freeSpot = StampQuad(236, 214, 120, 150, 10);
}

/// The postmark texture (an alpha field) and where it sits on a stamp.
abstract final class StampPostmarkSpec {
  static const width = 512, height = 256;
  static const ringX = 384.0, ringY = 128.0, outer = 112.0, inner = 78.0;
  static const outerStroke = 9.0,
      innerStroke = 6.0,
      dayFont = 62.0,
      arcFont = 25.0;
  static const waves = 4,
      waveFrom = 18.0,
      waveTo = 262.0,
      waveGap = 27.0,
      waveAmp = 7.0;
  static const waveLength = 66.0, waveStroke = 7.0, softness = 2.2;
  static const markX = .17, markY = -.11, markRadius = .27, markRotation = -.17;
}

class StampMonth {
  const StampMonth(this.year, this.month);
  final int year, month;
  @override
  bool operator ==(Object other) =>
      other is StampMonth && other.year == year && other.month == month;
  @override
  int get hashCode => year * 12 + month;
}

/// The paper rolls around a cylinder of radius r whose axis is the line dot(p, n) = a in the stamp's
/// own centred coordinates; the side where dot(p, n) > a is lifted and folded back. r = 0: flat.
class StampCurl {
  StampCurl([this.nx = 1, this.ny = 0, this.a = 1e4, this.r = 0]);
  double nx, ny, a, r;
  void set(double nx, double ny, double a, double r) {
    this.nx = nx;
    this.ny = ny;
    this.a = a;
    this.r = r;
  }

  void copyFrom(StampCurl o) => set(o.nx, o.ny, o.a, o.r);
  void flatten() => set(1, 0, 1e4, 0);
}

/// Everything about the moving stamp in one frame (StampDiaryCalendarMotion.Pose).
class StampPose {
  double active = 0,
      cx = 0,
      cy = 0,
      w = 0,
      h = 0,
      skew = 0,
      lift = 1,
      sx = 1,
      sy = 1;
  double rotX = 0,
      rotY = 0,
      rotZ = 0,
      peelShadow = 0,
      sheenPos = 0,
      sheenAmt = 0,
      height = 0;
  double inkSpread = 0, inkThreshold = 1, inkWet = 0, inkOn = 0, opacity = 1;
  double pileDim = 1, pileNudge = 0, reveal = 0;
  int memory = 0;
  final curl = StampCurl();

  void copyFrom(StampPose o) {
    active = o.active;
    memory = o.memory;
    cx = o.cx;
    cy = o.cy;
    w = o.w;
    h = o.h;
    skew = o.skew;
    lift = o.lift;
    sx = o.sx;
    sy = o.sy;
    rotX = o.rotX;
    rotY = o.rotY;
    rotZ = o.rotZ;
    curl.copyFrom(o.curl);
    peelShadow = o.peelShadow;
    sheenPos = o.sheenPos;
    sheenAmt = o.sheenAmt;
    height = o.height;
    inkSpread = o.inkSpread;
    inkThreshold = o.inkThreshold;
    inkWet = o.inkWet;
    inkOn = o.inkOn;
    opacity = o.opacity;
    pileDim = o.pileDim;
    pileNudge = o.pileNudge;
    reveal = o.reveal;
  }
}

/// Stamp Diary Calendar motion (StampDiaryCalendarMotion.swift). Every value on screen is a pure
/// function of the story time tau; autoPlay runs tau = (clock - start) mod loop.
///
///   0.00-0.90 rest · 0.90-2.00 peel · 2.00-3.00 flight · 3.00 impact · 3.02-4.10 ink · to 5.50 hold
///   5.50-6.62 return · 6.62-7.12 restick · 7.12-8.60 rest
abstract final class StampMotion {
  static const loop = 8.6;

  // T
  static const peelStart = .9,
      detach = 2.0,
      land = 3.0,
      inkAt = 3.02,
      holdEnd = 5.5;
  static const returnFlight = 5.58, restick = 6.62, rest = 7.12;

  // Peel
  static const peelLift = 1.7,
      liftShare = .5,
      peelRise = 3.0,
      peelAmount = .8,
      peelReach = 1.2;
  static const peelWobble = .12,
      radiusPerDistance = .22,
      radiusMax = .16,
      peelShadow = .55;
  static const peelRelease = .28;

  // Flight
  static const flightBump = .16,
      flightRotZ = 10.0,
      flightRotX = 24.0,
      flightRotY = 20.0;
  static const flightBend = .8,
      bendDepth = .3,
      bendRadius = .55,
      flightSheen = .32;
  static const outX = 70.0,
      outY = -150.0,
      inX = 110.0,
      inY = 40.0,
      perspective = 520.0;

  // Impact
  static const attack = .045,
      decay = .09,
      period = .32,
      squashX = .05,
      squashY = .07,
      nudge = .012;

  // Ink
  static const inkSpreadTime = .34,
      inkBleed = 1.1,
      inkThin = .5,
      inkBleedBy = .13;
  static const inkDryAfter = .25, inkDry = 1.4, inkLift = .34, inkLiftBy = .62;

  // Return
  static const preLift = 1.04, returnLift = 1.3, returnFlutter = .55;
  static const returnOutX = -80.0,
      returnOutY = 70.0,
      returnInX = -70.0,
      returnInY = -130.0;
  static const returnCorner = .3, cornerFrom = .7, undershoot = .025;

  // PileDim, Reveal
  static const dimTo = .5,
      dimInAt = land - .45,
      dimInFor = .6,
      dimOutAt = holdEnd + .05,
      dimOutFor = .55;
  static const revealInAt = detach - .05,
      revealInFor = .25,
      revealOutAt = 6.55,
      revealOutFor = .25;

  // Touch
  static const commitShare = .42,
      commitVelocity = -500.0,
      slop = 6.0,
      liftIn = .22;
  static const snapTau = .07,
      snapFor = .5,
      resumeAfter = 2.0,
      returnRate = 1.3,
      fade = .2;

  static const stampPad = .55;

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double mix(double a, double b, double t) => a + (b - a) * t;
  static double ease01(double v) {
    final x = clamp01(v);
    return x * x * (3 - 2 * x);
  }

  static double easeOut3(double v) {
    final x = 1 - clamp01(v);
    return 1 - x * x * x;
  }

  /// CSS-style cubic-bezier(x1, y1, x2, y2) at x (Newton, then bisection).
  static double bezier(double x1, double y1, double x2, double y2, double x) {
    final t0 = clamp01(x);
    if (t0 == 0 || t0 == 1) return t0;
    final cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx;
    final cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
    var t = t0;
    for (var i = 0; i < 6; i++) {
      final fx = ((ax * t + bx) * t + cx) * t - t0;
      final d = (3 * ax * t + 2 * bx) * t + cx;
      if (fx.abs() < 1e-5 || d.abs() < 1e-6) break;
      t -= fx / d;
    }
    if (t < 0 || t > 1) {
      var lo = 0.0, hi = 1.0;
      t = t0;
      for (var i = 0; i < 24; i++) {
        final fx = ((ax * t + bx) * t + cx) * t;
        if (fx < t0) {
          lo = t;
        } else {
          hi = t;
        }
        t = (lo + hi) / 2;
      }
    }
    return ((ay * t + by) * t + cy) * t;
  }

  static double cubicPoint(
    double p0,
    double p1,
    double p2,
    double p3,
    double t,
  ) {
    final u = 1 - t;
    return u * u * u * p0 +
        3 * u * u * t * p1 +
        3 * u * t * t * p2 +
        t * t * t * p3;
  }

  static double envelope(double u) {
    final s = math.sin(math.pi * clamp01(u));
    return s * s;
  }

  static double impact(double t) {
    if (t < 0) return 0;
    if (t < attack) return math.sin(math.pi / 2 * (t / attack));
    final s = t - attack;
    if (s > .9) return 0;
    return math.exp(-s / decay) * math.cos(2 * math.pi * s / period);
  }

  static double settle(double t) {
    if (t <= 0) return 1;
    final x = t / snapTau;
    return (1 + x) * math.exp(-x);
  }

  // calendar (Gregorian, Sunday first)

  static const may2026 = StampMonth(2026, 5);
  static bool isMay2026(StampMonth m) => m.year == 2026 && m.month == 5;

  static StampMonth addMonths(StampMonth m, int delta) {
    final index = m.year * 12 + (m.month - 1) + delta;
    return StampMonth((index / 12).floor(), index % 12 + 1);
  }

  static int daysIn(StampMonth m) {
    if (m.month == 2) {
      final leap = (m.year % 4 == 0 && m.year % 100 != 0) || m.year % 400 == 0;
      return leap ? 29 : 28;
    }
    return m.month == 4 || m.month == 6 || m.month == 9 || m.month == 11
        ? 30
        : 31;
  }

  static int firstWeekday(StampMonth m) {
    const table = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4];
    final y = m.month < 3 ? m.year - 1 : m.year;
    final a = y + (y / 4).floor() - (y / 100).floor() + (y / 400).floor();
    return (a + table[m.month - 1] + 1) % 7;
  }

  static int cellColumn(int day, StampMonth m) =>
      (firstWeekday(m) + day - 1) % 7;
  static int cellRow(int day, StampMonth m) => (firstWeekday(m) + day - 1) ~/ 7;
  static double cellX(int day, StampMonth m) =>
      (cellColumn(day, m) + .5) * StampTheme.columnWidth;
  static double cellY(int day, StampMonth m) =>
      StampTheme.gridTop + (cellRow(day, m) + .5) * StampTheme.rowHeight;

  static int dayAt(double x, double y, StampMonth m) {
    const g = StampTheme.gridTop, rh = StampTheme.rowHeight;
    if (x < 0 || x >= 402 || y < g || y >= g + rh * StampTheme.rows) return 0;
    final column = math.min(6, (x / StampTheme.columnWidth).floor());
    final row = math.min(StampTheme.rows - 1, ((y - g) / rh).floor());
    final day = row * 7 + column - firstWeekday(m) + 1;
    return day >= 1 && day <= daysIn(m) ? day : 0;
  }

  static int memoryIndex(int day, StampMonth m) {
    if (!isMay2026(m)) return -1;
    for (var i = 0; i < StampData.memories.length; i++) {
      if (StampData.memories[i].day == day) return i;
    }
    return -1;
  }

  /// Where a memory lands: on its sharp copy in the collage, otherwise the free spot.
  static StampQuad landingQuad(int memory) {
    final twin = StampData.memories[memory].twin;
    if (twin >= 0 && StampData.pile[twin].blurBottom == 0)
      return StampData.pile[twin].quad;
    return StampData.freeSpot;
  }

  static int holesDown(StampQuad q) => math.max(4, (10 * q.h / q.w).round());

  // curl

  static void curlFromFinger(
    double cx,
    double cy,
    double fx,
    double fy,
    double w,
    double h,
    StampCurl out,
  ) {
    final dx = cx - fx, dy = cy - fy;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < .01) return out.flatten();
    final nx = dx / d, ny = dy / d;
    final r = math.min(radiusMax * math.max(w, h), radiusPerDistance * d);
    final sc = (d + math.pi * r) / 2;
    out.set(nx, ny, cx * nx + cy * ny - sc, r);
  }

  static void peelCurl(double amount, double w, double h, StampCurl out) {
    final base = math.atan2(-h, -w) + peelWobble * math.sin(math.pi * amount);
    final travel = amount * peelReach * math.sqrt(w * w + h * h);
    final cx = w / 2, cy = h / 2;
    curlFromFinger(
      cx,
      cy,
      cx + math.cos(base) * travel,
      cy + math.sin(base) * travel,
      w,
      h,
      out,
    );
  }

  static void bendCurl(
    double angle,
    double bend,
    double w,
    double h,
    StampCurl out,
  ) {
    if (bend <= .001) return out.flatten();
    final nx = math.cos(angle), ny = math.sin(angle);
    final extent = nx.abs() * w * .5 + ny.abs() * h * .5;
    out.set(
      nx,
      ny,
      extent - bend * bendDepth * math.min(w, h),
      bendRadius * math.max(w, h),
    );
  }

  /// Blends two curls (direction by angle, then offset and radius) into [out] (may be [from] or [to]).
  static void blendCurl(
    StampCurl from,
    StampCurl to,
    double t,
    double w,
    double h,
    StampCurl out,
  ) {
    if (t <= 0) return out.copyFrom(from);
    if (t >= 1) return out.copyFrom(to);
    final fromFlat = from.r <= 0, toFlat = to.r <= 0;
    if (fromFlat && toFlat) return out.flatten();
    final rx = fromFlat ? to.nx : from.nx,
        ry = fromFlat ? to.ny : from.ny,
        rr = fromFlat ? to.r : from.r;
    final ox = toFlat ? from.nx : to.nx,
        oy = toFlat ? from.ny : to.ny,
        orr = toFlat ? from.r : to.r;
    final refExtent = rx.abs() * w * .5 + ry.abs() * h * .5;
    final outExtent = ox.abs() * w * .5 + oy.abs() * h * .5;
    final fa = fromFlat ? refExtent + 1 : from.a, fr = fromFlat ? rr : from.r;
    final fnx = fromFlat ? rx : from.nx, fny = fromFlat ? ry : from.ny;
    final ga = toFlat ? outExtent + 1 : to.a, gr = toFlat ? orr : to.r;
    final gnx = toFlat ? ox : to.nx, gny = toFlat ? oy : to.ny;
    var a0 = math.atan2(fny, fnx);
    final a1 = math.atan2(gny, gnx);
    var da = a1 - a0;
    while (da > math.pi) {
      da -= 2 * math.pi;
    }
    while (da < -math.pi) {
      da += 2 * math.pi;
    }
    a0 += da * t;
    out.set(math.cos(a0), math.sin(a0), mix(fa, ga, t), mix(fr, gr, t));
  }

  // pose

  static void restPose(int memory, StampPose p) {
    final m = StampData.memories[memory];
    p
      ..active = 0
      ..memory = memory
      ..cx = cellX(m.day, may2026)
      ..cy = cellY(m.day, may2026)
      ..w = m.w
      ..h = m.h
      ..skew = 0
      ..lift = 1
      ..sx = 1
      ..sy = 1
      ..rotX = 0
      ..rotY = 0
      ..rotZ = 0
      ..peelShadow = 0
      ..sheenPos = 0
      ..sheenAmt = 0
      ..height = 0
      ..inkSpread = 0
      ..inkThreshold = 1
      ..inkWet = 0
      ..inkOn = 0
      ..opacity = 1
      ..pileDim = 1
      ..pileNudge = 0
      ..reveal = 0;
    p.curl.flatten();
  }

  static double _quadX(StampQuad q) => q.x + q.w / 2;
  static double _quadY(StampQuad q) => q.y + q.h / 2 + q.dy / 2;

  static void detachCurl(int memory, StampCurl out) {
    final m = StampData.memories[memory];
    peelCurl(peelAmount, m.w, m.h, out);
  }

  static void _applyInk(StampPose pose, double tau) {
    if (tau < inkAt) return;
    final t = tau - inkAt;
    pose.inkOn = 1;
    pose.inkSpread = easeOut3(t / inkSpreadTime);
    pose.inkThreshold =
        inkThin -
        inkBleedBy * easeOut3(t / inkBleed) +
        inkLiftBy * ease01((tau - holdEnd) / inkLift);
    pose.inkWet = 1 - ease01((t - inkDryAfter) / inkDry);
    if (pose.inkThreshold > 1.05) pose.inkOn = 0;
  }

  static final _bend = StampCurl(), _corner = StampCurl();

  /// The story pose at tau into [pose]. [release] is the curl the stamp had when it let go.
  static void storyPose(
    int memory,
    double tau,
    StampCurl release,
    StampPose pose,
  ) {
    restPose(memory, pose);
    if (tau < peelStart || tau >= rest) return;
    final m = StampData.memories[memory];
    final cellCx = cellX(m.day, may2026), cellCy = cellY(m.day, may2026);
    final q = landingQuad(memory);
    final landX = _quadX(q), landY = _quadY(q);
    final landSkew = q.dy / q.w;
    pose.active = 1;
    pose.reveal =
        ease01((tau - revealInAt) / revealInFor) *
        (1 - ease01((tau - revealOutAt) / revealOutFor));
    pose.pileDim = mix(
      1,
      dimTo,
      ease01((tau - dimInAt) / dimInFor) *
          (1 - ease01((tau - dimOutAt) / dimOutFor)),
    );

    if (tau < detach) {
      final p = (tau - peelStart) / (detach - peelStart);
      final rise = easeOut3(p / liftShare);
      pose.lift = mix(1, peelLift, rise);
      pose.cy = cellCy - peelRise * rise;
      peelCurl(peelAmount * bezier(.5, 0, .6, 1, p), m.w, m.h, pose.curl);
      pose.peelShadow = peelShadow;
      pose.height = .25 * rise;
      return;
    }

    if (tau < land) {
      final u = (tau - detach) / (land - detach);
      final e = bezier(.4, 0, .55, .92, u);
      final se = bezier(.3, 0, .3, 1, u);
      final env = envelope(u);
      final x0 = cellCx, y0 = cellCy - peelRise;
      pose.cx = cubicPoint(x0, x0 + outX, landX + inX, landX, e);
      pose.cy = cubicPoint(y0, y0 + outY, landY + inY, landY, e);
      pose.w = mix(m.w, q.w, se);
      pose.h = mix(m.h, q.h, se);
      pose.skew = landSkew * se;
      pose.lift = mix(peelLift, 1, se) * (1 + flightBump * env);
      pose.rotZ = flightRotZ * env * math.sin(2 * math.pi * 1.15 * u);
      pose.rotX = flightRotX * env * math.sin(2 * math.pi * .9 * u + .5);
      pose.rotY = -flightRotY * env * math.sin(2 * math.pi * 1.3 * u + 1.3);
      bendCurl(.7 + 4.5 * u, flightBend * env, pose.w, pose.h, _bend);
      blendCurl(
        release,
        _bend,
        ease01((tau - detach) / peelRelease),
        pose.w,
        pose.h,
        pose.curl,
      );
      pose.peelShadow = peelShadow * (1 - ease01((tau - detach) / peelRelease));
      pose.sheenAmt = flightSheen * env;
      pose.sheenPos = .5 + .9 * math.sin(2 * math.pi * .9 * u + .5);
      pose.height = math.max(.25 * (1 - e), env);
      return;
    }

    if (tau < holdEnd) {
      final k = impact(tau - land);
      pose.cx = landX;
      pose.cy = landY;
      pose.w = q.w;
      pose.h = q.h;
      pose.skew = landSkew;
      pose.sx = 1 + squashX * k;
      pose.sy = 1 - squashY * k;
      pose.pileNudge = nudge * k;
      _applyInk(pose, tau);
      return;
    }

    if (tau < restick) {
      final pre = ease01((tau - holdEnd) / (returnFlight - holdEnd));
      final u = clamp01((tau - returnFlight) / (restick - returnFlight));
      final e = bezier(.45, 0, .3, 1, u);
      final env = envelope(u) * returnFlutter;
      final x3 = cellCx, y3 = cellCy - peelRise;
      pose.cx = cubicPoint(landX, landX + returnOutX, x3 + returnInX, x3, e);
      pose.cy = cubicPoint(landY, landY + returnOutY, y3 + returnInY, y3, e);
      pose.w = mix(q.w, m.w, e);
      pose.h = mix(q.h, m.h, e);
      pose.skew = landSkew * (1 - e);
      pose.lift =
          mix(mix(1, preLift, pre), returnLift, e) * (1 + flightBump * env);
      pose.rotZ = -flightRotZ * env * math.sin(2 * math.pi * 1.0 * u + .4);
      pose.rotX = flightRotX * env * math.sin(2 * math.pi * .8 * u + 2.1);
      pose.rotY = flightRotY * env * math.sin(2 * math.pi * 1.1 * u + .2);
      bendCurl(
        3.6 - 3.5 * u,
        flightBend * envelope(u) * returnFlutter,
        pose.w,
        pose.h,
        _bend,
      );
      peelCurl(returnCorner, pose.w, pose.h, _corner);
      final share = ease01((u - cornerFrom) / (1 - cornerFrom));
      blendCurl(_bend, _corner, share, pose.w, pose.h, pose.curl);
      pose.peelShadow = peelShadow * share;
      pose.sheenAmt = flightSheen * env;
      pose.sheenPos = .5 + .9 * math.sin(2 * math.pi * .8 * u + 2.1);
      pose.height = math.max(math.max(.3 * pre * (1 - u), envelope(u)), .3 * e);
      _applyInk(pose, tau);
      return;
    }

    final r = clamp01((tau - restick) / (rest - restick));
    final e = easeOut3(r);
    peelCurl(returnCorner * (1 - e), m.w, m.h, pose.curl);
    pose.peelShadow = peelShadow * (1 - e);
    pose.lift =
        1 + (returnLift - 1) * (1 - e) - undershoot * math.sin(math.pi * e);
    pose.cy = cellCy - peelRise * (1 - e);
    pose.height = .3 * (1 - e);
  }

  /// A finger peeling a memory in its cell.
  static void fingerPose(
    int memory,
    double held,
    double cornerX,
    double cornerY,
    double fingerX,
    double fingerY,
    StampPose pose,
  ) {
    restPose(memory, pose);
    final m = StampData.memories[memory];
    final rise = easeOut3(held / liftIn);
    pose.active = 1;
    pose.lift = mix(1, peelLift, rise);
    pose.cy -= peelRise * rise;
    curlFromFinger(cornerX, cornerY, fingerX, fingerY, m.w, m.h, pose.curl);
    pose.peelShadow = peelShadow;
    pose.height = .25 * rise;
  }

  /// Reduced motion: the stamp fades in on its landing spot, postmarked; v = 0...1 shown.
  static void quietPose(int memory, double v, StampPose pose) {
    restPose(memory, pose);
    if (v <= 0) return;
    final q = landingQuad(memory);
    pose
      ..active = 1
      ..cx = _quadX(q)
      ..cy = _quadY(q)
      ..w = q.w
      ..h = q.h
      ..skew = q.dy / q.w
      ..opacity = v
      ..inkOn = 1
      ..inkSpread = 1
      ..inkThreshold = inkThin - inkBleedBy
      ..reveal = v
      ..pileDim = mix(1, dimTo, v);
  }

  static double peelShare(int memory, double dx, double dy) {
    final m = StampData.memories[memory];
    return math.sqrt(dx * dx + dy * dy) / math.sqrt(m.w * m.w + m.h * m.h);
  }
}

/// The stamp's 3x3 homography from its own centred points to reference points (scale, spin, tilt with
/// perspective, shear, translate), with its inverse for the shader. Reused: [set] fills it in place.
class StampProjection {
  final m = Float64List(9), inv = Float64List(9);
  double minX = 0, minY = 0, maxX = 0, maxY = 0;

  void set({
    required double cx,
    required double cy,
    double skew = 0,
    double rotX = 0,
    double rotY = 0,
    double rotZ = 0,
    double sx = 1,
    double sy = 1,
    double depth = 1e6,
  }) {
    const d2r = math.pi / 180;
    final ax = rotX * d2r, ay = rotY * d2r, az = rotZ * d2r;
    final cX = math.cos(ax),
        sX = math.sin(ax),
        cY = math.cos(ay),
        sY = math.sin(ay);
    final cZ = math.cos(az), sZ = math.sin(az);
    final r00 = cY * cZ, r01 = -cY * sZ;
    final r10 = sX * sY * cZ + cX * sZ, r11 = -sX * sY * sZ + cX * cZ;
    final r20 = -cX * sY * cZ + sX * sZ, r21 = cX * sY * sZ + sX * cZ;
    final a = r00 * sx,
        b = r01 * sy,
        c = r10 * sx,
        e = r11 * sy,
        g = r20 * sx,
        h = r21 * sy;
    final pz0 = -g / depth, pz1 = -h / depth;
    m[0] = a + cx * pz0;
    m[1] = b + cx * pz1;
    m[2] = cx;
    m[3] = c + skew * a + cy * pz0;
    m[4] = e + skew * b + cy * pz1;
    m[5] = cy;
    m[6] = pz0;
    m[7] = pz1;
    m[8] = 1;
    _invert();
  }

  void quad(StampQuad q) =>
      set(cx: q.x + q.w / 2, cy: q.y + q.h / 2 + q.dy / 2, skew: q.dy / q.w);

  void _invert() {
    final a = m[0],
        b = m[1],
        c = m[2],
        d = m[3],
        e = m[4],
        f = m[5],
        g = m[6],
        h = m[7],
        i = m[8];
    final det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
    final s = det.abs() < 1e-12 ? 0.0 : 1 / det;
    inv[0] = (e * i - f * h) * s;
    inv[1] = (c * h - b * i) * s;
    inv[2] = (b * f - c * e) * s;
    inv[3] = (f * g - d * i) * s;
    inv[4] = (a * i - c * g) * s;
    inv[5] = (c * d - a * f) * s;
    inv[6] = (d * h - e * g) * s;
    inv[7] = (b * g - a * h) * s;
    inv[8] = (a * e - b * d) * s;
  }

  /// Bounding box in reference points of a stamp-space rectangle centred on the origin.
  void bounds(double halfWidth, double halfHeight) {
    minX = minY = double.infinity;
    maxX = maxY = -double.infinity;
    for (var k = 0; k < 4; k++) {
      final x = (k == 0 || k == 3 ? -1 : 1) * halfWidth,
          y = (k < 2 ? -1 : 1) * halfHeight;
      final w = m[6] * x + m[7] * y + m[8];
      final px = (m[0] * x + m[1] * y + m[2]) / w,
          py = (m[3] * x + m[4] * y + m[5]) / w;
      minX = math.min(minX, px);
      maxX = math.max(maxX, px);
      minY = math.min(minY, py);
      maxY = math.max(maxY, py);
    }
  }
}
