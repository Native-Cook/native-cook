import 'dart:math' as math;
import 'dart:typed_data';

// Timeline, springs and the scene's model of City Event Hero (CityEventHeroMotion of the Kotlin build,
// same numbers). Every value of the loop is a pure function of the loop time; the frame is written into
// a reused [CehFrame], never allocated per tick.

const cehLoop = 10.0;
const cehResumeAfter = 2.0;
const cehReturn = .8;

class CehSpring {
  const CehSpring(this.duration, this.dampingRatio);
  final double duration, dampingRatio;
}

const cehFanSpring = CehSpring(.55, .72);
const cehSpotSpring = CehSpring(.4, .62);
const cehUiSpring = CehSpring(.4, .8);
const cehPopSpring = CehSpring(.32, .3);
const cehNudgeSpring = CehSpring(.45, .55);
const cehCameraSpring = CehSpring(.7, .82);

abstract final class CehSpace {
  static const focusX = 428.0, focusY = 650.0;
  static const far = .08, tower = .5, near = .78;
  static const ampX = 32.0, ampY = 24.0;
  static const dolly = .1, coverX = 1 / 400, coverY = 1 / 600;
  static const title = .3, follow = .12, reach = 1.4;
}

abstract final class CehDay {
  static const from = .7, to = 2.5;
  static const hourFrom = 9.0, hourDusk = 19.0, hourEnd = 23.75;
  static const azFrom = 110.0, azTo = 345.0, elPeak = 50.0;
  static const rise = 7.2, set = 19.1, breakIn = .14, fadeFrom = .93;
}

abstract final class CehNight {
  static const fall = 2.5, fallEnd = 3.4, lift = 8.0, liftEnd = 9.0;
  static const grade = .7;
  static const scrubX = .6,
      scrubY = .4,
      flick = .8,
      toggle = 2.2,
      fireFade = .6;
}

abstract final class CehTitle {
  static const inAt = .75, inEnd = 1.0, out = 3.05, outEnd = 3.4;
  static const hold = .6, fade = .35;
  static const step = 5;
  static const base = 640.0, size = 92.0, suffix = 26.0, sep = 8.0;
}

abstract final class CehCta {
  static const press = 3.2, release = 3.4, dusk = 1.1;
}

abstract final class CehTower {
  static const tipX = 428.0, tipY = 293.0, baseY = 1320.0;
}

abstract final class CehLed {
  static const at = 3.45;
  static const row = 3.0, mid = 427.5, rows = 342.0, boot = .35;
  static const wordLengths = [3, 3, 5];
  static const pages = [.3, .72, 1.14, 1.62];
  static const pagesEnd = 2.22;
  static const enter = .16,
      leave = .1,
      climb = 300.0,
      drift = 20.0,
      centre = 200.0;
  static const slot = 40.0, dateGap = 8.0, glyphRows = 5.0, stagger = .04;
  static const dateFrom = 31.0, dateTo = 17.0, roll = .4;
  static const avatarIn = 2.2,
      avatarInEnd = 2.36,
      avatarRow = 150.0,
      climbEnd = 2.95,
      avatarR = 1.5;
  static const fire = 2.95, out = 2.95, outEnd = 3.4;
  static const fieldSpeed = 180.0;
}

const _towerHalfWidths = <double>[
  0.0,
  4.2,
  8,
  11.1,
  13.9,
  16.6,
  18.2,
  19,
  20,
  21,
  21.8,
  22.1,
  23,
  24,
  25,
  25.8, //
  26.1, 27, 28, 28.9, 29.1, 30, 30, 30.5, 32, 32, 32.8, 34, 34, 34.9, 36, 36, //
  37,
  37.9,
  38,
  39,
  39.5,
  40,
  40,
  40.3,
  41,
  41,
  42,
  42,
  42,
  42,
  42,
  42,
  42.5,
  43, //
  43, 43.5, 43.5, 43.6, 44.4, 44.5, 44.5, 45, 45.5, 46, 46, 46, 46, 46.1, 46,
];

class CehBurst {
  const CehBurst(
    this.at,
    this.dx,
    this.dy,
    this.launchDx,
    this.launchDy,
    this.count,
    this.speed,
    this.spread,
    this.upSlow,
    this.drag,
    this.gravity,
    this.life,
    this.trail,
    this.crackle,
    this.hot,
    this.color,
    this.ember,
    this.flash,
  );
  final double at, dx, dy, launchDx, launchDy;
  final int count;
  final double speed, spread, upSlow, drag, gravity, life, trail, crackle;
  final int hot, color, ember;
  final double flash;
}

abstract final class CehFire {
  static const end = 2.3,
      flareIn = .15,
      flareOut = .55,
      flashIn = .05,
      flashTau = .32;
  static const rise = .45;
  static const bursts = [
    CehBurst(
      .12,
      0,
      0,
      0,
      0,
      96,
      520,
      1.95,
      .5,
      1.8,
      360,
      1.9,
      .26,
      .15,
      0xFFF7E6,
      0xFFC266,
      0xE8642A,
      1,
    ),
    CehBurst(
      .55,
      -270,
      330,
      25,
      600,
      64,
      540,
      0,
      0,
      2.6,
      300,
      1.5,
      .12,
      .45,
      0xFFFFFF,
      0xE4ECFF,
      0x9DB4FF,
      .7,
    ),
    CehBurst(
      .72,
      260,
      260,
      -20,
      640,
      64,
      560,
      0,
      0,
      2.6,
      300,
      1.4,
      .13,
      .25,
      0xFFF1E8,
      0xFF6B57,
      0xC2311F,
      .75,
    ),
  ];
}

const cehShowEnd = CehLed.fire + CehFire.end;
const cehLedStill = 2.0;

/// One frame of the block: every value the painter reads.
class CehFrame {
  final fan = Float64List(7);
  final spot = Float64List(7);
  int nameFrom = 0, nameTo = 0;
  double nameProgress = 0,
      like = 0,
      pop = 1,
      ring = 0,
      count = 0,
      press = 0,
      chevron = 0,
      sweep = 0;
  double mist = 0, drift = 0, day = 0, night = 0, show = -1;
  double camX = 0, camY = 0, camZ = 0, title = 0, still = 1, guestOpacity = 1;

  double get fire => cehFireOf(show);

  void copyFrom(CehFrame o) {
    fan.setAll(0, o.fan);
    spot.setAll(0, o.spot);
    nameFrom = o.nameFrom;
    nameTo = o.nameTo;
    nameProgress = o.nameProgress;
    like = o.like;
    pop = o.pop;
    ring = o.ring;
    count = o.count;
    press = o.press;
    chevron = o.chevron;
    sweep = o.sweep;
    mist = o.mist;
    drift = o.drift;
    day = o.day;
    night = o.night;
    show = o.show;
    camX = o.camX;
    camY = o.camY;
    camZ = o.camZ;
    title = o.title;
    still = o.still;
    guestOpacity = o.guestOpacity;
  }

  void reset() {
    fan.fillRange(0, 7, 0);
    spot.fillRange(0, 7, 0);
    nameFrom = nameTo = 0;
    nameProgress = like = ring = count = press = chevron = sweep = 0;
    mist = drift = day = night = camX = camY = camZ = title = 0;
    pop = still = guestOpacity = 1;
    show = -1;
  }
}

double cehClamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
double cehSegment(double v, double from, double to) =>
    cehClamp((v - from) / (to - from));

/// A cubic bezier timing curve by bisection (the sources' own solver, 18 steps).
double cehBezier(double value, double x1, double y1, double x2, double y2) {
  final x = cehClamp(value);
  if (x == 0 || x == 1) return x;
  var low = 0.0, high = 1.0;
  for (var i = 0; i < 18; i++) {
    final t = (low + high) / 2, u = 1 - t;
    final at = 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t;
    if (at < x) {
      low = t;
    } else {
      high = t;
    }
  }
  final t = (low + high) / 2, u = 1 - t;
  return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t;
}

double cehEaseOut(double v) => cehBezier(v, .23, 1, .32, 1);
double cehEaseInOut(double v) => cehBezier(v, .77, 0, .175, 1);
double cehEaseNightTap(double v) => cehBezier(v, .3, .55, .3, 1);
double cehEaseSine(double v) => (1 - math.cos(math.pi * cehClamp(v))) / 2;
double cehEaseShowCamera(double v) => cehBezier(v, .37, 0, .63, 1);

/// Progress 0 -> 1 of a spring released from rest at [seconds].
double cehSpringAt(double seconds, CehSpring s) {
  if (seconds <= 0) return 0;
  final omega = 2 * math.pi / s.duration;
  if (s.dampingRatio >= 1)
    return 1 - (1 + omega * seconds) * math.exp(-omega * seconds);
  final damped = omega * math.sqrt(1 - s.dampingRatio * s.dampingRatio);
  final envelope = math.exp(-s.dampingRatio * omega * seconds);
  if (envelope < .0001) return 1;
  return 1 -
      envelope *
          (math.cos(damped * seconds) +
              s.dampingRatio * omega / damped * math.sin(damped * seconds));
}

double cehSpringValue(
  double from,
  double to,
  double velocity,
  double elapsed,
  CehSpring s,
) {
  if (elapsed <= 0) return from;
  final omega = 2 * math.pi / s.duration;
  final displacement = from - to;
  if (s.dampingRatio >= 1) {
    return to +
        (displacement + (velocity + omega * displacement) * elapsed) *
            math.exp(-omega * elapsed);
  }
  final damped = omega * math.sqrt(1 - s.dampingRatio * s.dampingRatio);
  final envelope = math.exp(-s.dampingRatio * omega * elapsed);
  final oscillation =
      displacement * math.cos(damped * elapsed) +
      (velocity + s.dampingRatio * omega * displacement) /
          damped *
          math.sin(damped * elapsed);
  return to + envelope * oscillation;
}

double cehRubber(double value, double limit) {
  final amount = value.abs();
  if (amount <= limit) return value;
  final over = amount - limit;
  return value.sign * (limit + over / (1 + over / limit));
}

double cehFlight(double fan) {
  final v = cehClamp(fan);
  return 4 * v * (1 - v);
}

class CehGuest {
  const CehGuest(this.cx, this.cy, this.d, this.img);
  final double cx, cy, d;
  final int img;
}

/// The avatars in drawing order (back to front), reference units.
const cehGuests = [
  CehGuest(291, 1539, 106, 1),
  CehGuest(915, 1539, 106, 6),
  CehGuest(381, 1533, 131, 0),
  CehGuest(826, 1533, 131, 5),
  CehGuest(488, 1526, 155, 2),
  CehGuest(718, 1526, 155, 4),
  CehGuest(603, 1520, 183, 3),
];

const cehNames = ['Amira', 'Kwame', 'Mei', 'Karim', 'Priya', 'Tomás', 'Ingrid'];

class CehFanned {
  const CehFanned(this.cx, this.cy, this.rotation);
  final double cx, cy, rotation; // rotation in degrees
}

/// The guests sorted left to right: the slots the fan and the spotlight index.
final List<CehGuest> cehSlots = [...cehGuests]
  ..sort((a, b) => a.cx.compareTo(b.cx));

final List<CehFanned> cehFannedSlots = () {
  const gap = 18.0, radius = 2400.0;
  final center = cehSlots[3];
  final total = cehSlots.fold(0.0, (s, g) => s + g.d) + gap * 6;
  var x = center.cx - total / 2;
  return [
    for (final g in cehSlots)
      () {
        final cx = x + g.d / 2;
        x += g.d + gap;
        final dx = cx - center.cx;
        final drop = radius - math.sqrt(radius * radius - dx * dx);
        return CehFanned(
          cx,
          center.cy - 8 + drop,
          math.asin(dx / radius) * 180 / math.pi * .6,
        );
      }(),
  ];
}();

final List<int> cehSlotOfGuest = [
  for (final g in cehGuests) cehSlots.indexOf(g),
];

double cehNightAt(double t) {
  if (t < CehNight.fall || t >= CehNight.liftEnd) return 0;
  if (t < CehNight.fallEnd)
    return cehEaseSine(cehSegment(t, CehNight.fall, CehNight.fallEnd));
  if (t < CehNight.lift) return 1;
  return 1 - cehEaseSine(cehSegment(t, CehNight.lift, CehNight.liftEnd));
}

double cehDayAt(double t) {
  if (t >= CehNight.fallEnd) return 0;
  return cehEaseSine(cehSegment(t, CehDay.from, CehDay.to));
}

/// The loop's frame at time [time] (seconds, taken modulo the loop) into [out].
void cehFrameAt(double time, CehFrame out) {
  final wrapped = time % cehLoop;
  final t = wrapped < 0 ? wrapped + cehLoop : wrapped;
  out.reset();
  out.day = cehDayAt(t);
  out.night = cehNightAt(t);
  out.show = t >= CehLed.at && t < CehLed.at + cehShowEnd ? t - CehLed.at : -1;
  out.camX = t < CehDay.to
      ? -cehEaseSine(cehSegment(t, CehDay.from, CehDay.to))
      : -(1 - cehEaseSine(cehSegment(t, CehDay.to, CehLed.at)));
  final back = 1 - cehEaseSine(cehSegment(t, CehNight.lift, CehNight.liftEnd));
  out.camZ = t < CehNight.lift
      ? cehEaseSine(cehSegment(t, CehLed.at, CehLed.at + 2.55))
      : back;
  out.camY = t < CehNight.lift
      ? cehEaseSine(
          cehSegment(
            t,
            CehLed.at + CehLed.avatarIn - .05,
            CehLed.at + CehLed.climbEnd,
          ),
        )
      : back;
  out.title =
      cehEaseOut(cehSegment(t, CehTitle.inAt, CehTitle.inEnd)) *
      (1 - cehEaseSine(cehSegment(t, CehTitle.out, CehTitle.outEnd)));
  out.press = t < CehCta.release
      ? cehEaseOut(cehSegment(t, CehCta.press, CehCta.press + .12))
      : 1 - cehSpringAt(t - CehCta.release, cehUiSpring);
  if (t < CehCta.release) {
    out.chevron = 0;
  } else if (t < CehCta.release + .12) {
    out.chevron = cehEaseOut(
      cehSegment(t, CehCta.release, CehCta.release + .12),
    );
  } else {
    out.chevron = 1 - cehSpringAt(t - CehCta.release - .12, cehNudgeSpring);
  }
  final sweep = cehSegment(t, CehCta.release, CehCta.release + .5);
  out.sweep = sweep > 0 && sweep < 1 ? cehEaseInOut(sweep) : 0;
  out.mist = (1 - math.cos(2 * math.pi * t / cehLoop)) / 2;
  out.drift = t;
}

double cehFireOf(double show) {
  if (show < CehLed.fire || show >= cehShowEnd) return -1;
  return show - CehLed.fire;
}

double cehFlareAt(double fire) {
  if (fire < 0) return 0;
  if (fire < CehFire.flareIn) return cehEaseOut(fire / CehFire.flareIn);
  return 1 -
      cehEaseOut(
        cehSegment(fire, CehFire.flareIn, CehFire.flareIn + CehFire.flareOut),
      );
}

double cehFlashAt(CehBurst burst, double age) {
  if (age <= 0) return 0;
  final attack = age < CehFire.flashIn ? age / CehFire.flashIn : 1.0;
  return burst.flash *
      attack *
      math.exp(-(age - math.min(age, CehFire.flashIn)) / CehFire.flashTau);
}

double cehFireLight(double fire) {
  if (fire < 0 || fire >= CehFire.end) return 0;
  var sum = .6 * cehFlareAt(fire);
  for (final b in CehFire.bursts) {
    sum += cehFlashAt(b, fire - b.at);
  }
  return cehClamp(sum);
}

double cehHash3(int burst, int spark, int channel) {
  final v =
      math.sin(burst * 127.1 + spark * 311.7 + channel * 74.7) * 43758.5453;
  return v - v.floorToDouble();
}

double cehShellLeft(double seconds) =>
    1 - cehEaseOut(cehClamp(seconds / CehFire.rise));

double cehTowerHalfWidth(double y) {
  final position = (y - 293) / 16;
  if (position <= 0) return 0;
  final last = _towerHalfWidths.length - 1;
  if (position >= last) return _towerHalfWidths[last];
  final i = position.floor();
  return _towerHalfWidths[i] +
      (_towerHalfWidths[i + 1] - _towerHalfWidths[i]) * (position - i);
}

/// The LED facade's uniforms at show time [time] into [out] (16 values, see the shader's ledA...ledD).
void cehLedAt(double time, Float64List out) {
  out.fillRange(0, 16, 0);
  out[2] = -1;
  if (time < 0 || time >= cehShowEnd) {
    out[1] = -1;
    return;
  }
  final dissolve = cehEaseSine(cehSegment(time, CehLed.out, CehLed.outEnd));
  out[0] = cehClamp(time / .12) * (1 - dissolve);
  out[1] = time < CehLed.boot
      ? cehEaseInOut(time / CehLed.boot) * (CehLed.rows + 20)
      : 10000;
  for (var page = 0; page < CehLed.pages.length; page++) {
    final from = CehLed.pages[page];
    final to = page + 1 < CehLed.pages.length
        ? CehLed.pages[page + 1]
        : CehLed.pagesEnd;
    if (time < from || time >= to) continue;
    final words = CehLed.wordLengths.length;
    final length = page < words ? CehLed.wordLengths[page] : 5;
    final height =
        length * CehLed.slot -
        (CehLed.slot - CehLed.glyphRows * 7) +
        (page >= words ? CehLed.dateGap : 0);
    final rest = CehLed.centre - height / 2;
    final enter = cehEaseOut(cehSegment(time, from, from + CehLed.enter));
    final leave = cehSegment(time, to - CehLed.leave, to);
    out[2] = page.toDouble();
    out[3] =
        -height +
        (rest + height) * enter +
        CehLed.drift * (time - from) +
        CehLed.climb * leave * leave * leave;
    out[4] = (time - from) / CehLed.stagger;
  }
  final dateAt = CehLed.pages.last;
  final rollFrom = dateAt + CehLed.enter * .5;
  out[5] =
      (CehLed.dateFrom -
              (CehLed.dateFrom - CehLed.dateTo) *
                  cehEaseOut(
                    cehSegment(time, rollFrom, rollFrom + CehLed.roll),
                  ))
          .roundToDouble();
  final c = cehSegment(time, CehLed.avatarInEnd, CehLed.climbEnd);
  final climb = c * c * c;
  final rowAt = CehLed.avatarRow + (CehLed.rows - 6 - CehLed.avatarRow) * climb;
  final y = CehTower.baseY - rowAt * CehLed.row;
  out[6] = y;
  out[7] =
      CehLed.avatarR *
      cehTowerHalfWidth(y) *
      cehEaseOut(cehSegment(time, CehLed.avatarIn, CehLed.avatarInEnd));
  out[8] = time >= CehLed.avatarIn && time < CehLed.climbEnd + .06 ? 1 : 0;
  final boot = time - CehLed.boot;
  final fire = time - CehLed.fire;
  out[9] =
      (boot > 0 ? .55 * math.exp(-boot / .12) : 0) +
      (fire > 0 ? math.exp(-fire / .2) : 0);
  out[10] = time * CehLed.fieldSpeed;
  out[11] =
      out[0] * (.55 + .45 * math.max(out[2] >= 0 ? 1.0 : 0.0, out[8])) +
      .4 * out[9];
  out[12] = dissolve;
}

/// The hour title's clock: [hour] 1...12, [minute], [pm].
class CehClock {
  int hour = 9, minute = 0;
  bool pm = false;

  void at(double day, double night) {
    final h = night > 0
        ? CehDay.hourDusk + (CehDay.hourEnd - CehDay.hourDusk) * night
        : CehDay.hourFrom + (CehDay.hourDusk - CehDay.hourFrom) * day;
    final total = (h * 60 / CehTitle.step + 1e-6).floor() * CehTitle.step;
    final hour24 = total ~/ 60 % 24;
    minute = total - total ~/ 60 * 60;
    pm = hour24 >= 12;
    final h12 = hour24 % 12;
    hour = h12 == 0 ? 12 : h12;
  }
}

class CehSun {
  double azimuth = 0, elevation = 0, amount = 0;

  void at(double day) {
    final p = cehClamp(day);
    final hour = CehDay.hourFrom + (CehDay.hourDusk - CehDay.hourFrom) * p;
    azimuth =
        (CehDay.azFrom + (CehDay.azTo - CehDay.azFrom) * p) * math.pi / 180;
    final arc = cehClamp((hour - CehDay.rise) / (CehDay.set - CehDay.rise));
    elevation = CehDay.elPeak * math.sin(math.pi * arc) * math.pi / 180;
    final b = p / CehDay.breakIn;
    final enter = b >= 1 ? 1.0 : b * b * (3 - 2 * b);
    final fade = cehClamp((p - CehDay.fadeFrom) / (1 - CehDay.fadeFrom));
    amount = enter * (1 - fade * fade * (3 - 2 * fade));
  }
}
