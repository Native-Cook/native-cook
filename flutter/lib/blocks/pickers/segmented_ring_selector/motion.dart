import 'dart:math' as math;

/// The picture an item shows on the menu ring while it is not selected.
enum SegmentedRingSelectorGlyph {
  paint,
  wheel,
  steering,
  lock,
  battery,
  gauge,
  car,
  music,
  reset,
}

class SegmentedRingSelectorOption {
  const SegmentedRingSelectorOption(
    this.name,
    this.tier,
    this.swatch,
    this.accent,
  );

  final String name;

  /// The small line under the name.
  final String tier;

  /// The option's block on the outer ring, as 0xRRGGBB.
  final int swatch;

  /// The colour the wedge and the small line take while the option is chosen.
  final int accent;
}

class SegmentedRingSelectorItem {
  const SegmentedRingSelectorItem(this.label, this.glyph, this.options);

  final String label;
  final SegmentedRingSelectorGlyph glyph;
  final List<SegmentedRingSelectorOption> options;

  static const samples = [
    SegmentedRingSelectorItem('Paint', SegmentedRingSelectorGlyph.paint, [
      SegmentedRingSelectorOption(
        'Solar Orange',
        'SIGNATURE',
        0xffa400,
        0xf5470a,
      ),
      SegmentedRingSelectorOption(
        'Glacier Blue',
        'SIGNATURE',
        0x5bc0f5,
        0x1e7fd6,
      ),
      SegmentedRingSelectorOption('Moss Green', 'HERITAGE', 0x8cc152, 0x4e8f2e),
      SegmentedRingSelectorOption('Graphite', 'CLASSIC', 0x7a828c, 0x4a525c),
    ]),
    SegmentedRingSelectorItem('Wheels', SegmentedRingSelectorGlyph.wheel, [
      SegmentedRingSelectorOption('Ten Spoke', 'FORGED', 0xd9a441, 0xb8791f),
      SegmentedRingSelectorOption('Turbine', 'FORGED', 0xc9ced3, 0x6c7a89),
      SegmentedRingSelectorOption('Mesh', 'CAST', 0x5a6068, 0x2f3338),
    ]),
    SegmentedRingSelectorItem('Steering', SegmentedRingSelectorGlyph.steering, [
      SegmentedRingSelectorOption('Light', 'COMFORT', 0x7ed6c8, 0x1fa391),
      SegmentedRingSelectorOption('Balanced', 'COMFORT', 0x5bc0f5, 0x1e7fd6),
      SegmentedRingSelectorOption('Heavy', 'SPORT', 0xf58a6b, 0xe0362c),
    ]),
    SegmentedRingSelectorItem('Locks', SegmentedRingSelectorGlyph.lock, [
      SegmentedRingSelectorOption('Auto Lock', 'SECURE', 0x8cc152, 0x4e8f2e),
      SegmentedRingSelectorOption('Walk Away', 'SECURE', 0xffc44d, 0xd68a00),
      SegmentedRingSelectorOption('Valet', 'LIMITED', 0xf58a6b, 0xe0362c),
    ]),
    SegmentedRingSelectorItem('Charge', SegmentedRingSelectorGlyph.battery, [
      SegmentedRingSelectorOption(
        'Daily 80%',
        'BATTERY CARE',
        0x8cc152,
        0x4e8f2e,
      ),
      SegmentedRingSelectorOption(
        'Long Trip',
        'FULL CHARGE',
        0x5bc0f5,
        0x1e7fd6,
      ),
      SegmentedRingSelectorOption('Off Peak', 'SCHEDULED', 0xb79cf2, 0x7a4fd6),
    ]),
    SegmentedRingSelectorItem('Drive', SegmentedRingSelectorGlyph.gauge, [
      SegmentedRingSelectorOption('Comfort', 'ROAD', 0x5bc0f5, 0x1e7fd6),
      SegmentedRingSelectorOption('Sport', 'ROAD', 0xffa400, 0xf5470a),
      SegmentedRingSelectorOption('Track', 'CIRCUIT', 0xf5606b, 0xd61e3c),
    ]),
    SegmentedRingSelectorItem('Body', SegmentedRingSelectorGlyph.car, [
      SegmentedRingSelectorOption('Coupe', 'FIXED ROOF', 0xc9ced3, 0x6c7a89),
      SegmentedRingSelectorOption('Spider', 'OPEN ROOF', 0xffc44d, 0xd68a00),
    ]),
    SegmentedRingSelectorItem('Sound', SegmentedRingSelectorGlyph.music, [
      SegmentedRingSelectorOption('Studio', 'FLAT', 0xb79cf2, 0x7a4fd6),
      SegmentedRingSelectorOption('Concert', 'WIDE', 0xf59ac4, 0xd63a8a),
      SegmentedRingSelectorOption('Lounge', 'WARM', 0xffc44d, 0xd68a00),
    ]),
    SegmentedRingSelectorItem('Reset', SegmentedRingSelectorGlyph.reset, [
      SegmentedRingSelectorOption(
        'Keep Setup',
        'NO CHANGE',
        0xc9ced3,
        0x6c7a89,
      ),
      SegmentedRingSelectorOption('Factory', 'ERASE ALL', 0xf5606b, 0xd61e3c),
    ]),
  ];
}

abstract final class SegmentedRingSelectorPalette {
  static const slate = 0x3a4046;
  static const ring = 0xd6d6d6;
  static const band = 0x9aaeb0;
  static const stage = 0x22343a;
}

abstract final class SegmentedRingSelectorMetrics {
  static const size = 340.0;

  // Radii, from the disc outwards.
  static const discRadius = 92.0;
  static const ringOuter = 134.0;
  static const itemRadius = 113.0;
  static const bandInner = 142.0;
  static const bandOuter = 155.0;
  static const litOuter = 168.0;

  // Degrees.
  static const itemStep = 40.0;
  static const wedgeHalf = 22.0;
  static const blockStep = 12.0;
  static const blockHalf = 5.4;
  static const litHalf = 6.6;

  /// The band is whole down to [fadeStart] from 12 o'clock and gone by [fadeEnd].
  static const fadeStart = 60.0;
  static const fadeEnd = 150.0;
  static const blocksAside = 13;

  /// How much later each block further from the index opens, as a share of the fan.
  static const fanStagger = 0.03;
  static const tabHalf = 3.0;
  static const tabRise = 8.0;
  static const nameSlide = 6.0;

  // Snapping.
  static const response = 0.4;
  static const dampingRatio = 0.75;

  /// Seconds of the finger's speed a ring coasts for.
  static const coast = 0.2;

  /// Degrees a finger may turn before a tap becomes a drag.
  static const tapSlop = 2.0;

  // autoPlay (seconds): when each move starts, which ring it turns and by how many places.
  static const loop = 8.0;
  static const scriptAt = [1.0, 1.45, 2.7, 4.1, 5.2, 5.75];
  static const scriptMenu = [false, false, true, false, true, false];
  static const scriptBy = [1, 1, 1, 1, -1, -2];

  /// After a touch the loop waits this long, then takes [homeTime] for each ring to return.
  static const resumeAfter = 2.0;
  static const homeTime = 0.7;

  /// The step of the film's replay: SwiftUI's frames.
  static const frame = 1 / 60;
}

typedef _K = SegmentedRingSelectorMetrics;

double segmentedRingClamp01(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);
double segmentedRingMix(double a, double b, double t) => a + (b - a) * t;
double segmentedRingSmooth(double t) => t * t * (3 - 2 * t);

/// `index` brought into 0..<count, for a ring that goes round.
int segmentedRingWrap(int index, int count) =>
    ((index % count) + count) % count;

/// `value` brought into −span/2…span/2: the short way round.
double segmentedRingWrapped(double value, double span) =>
    value - span * ((value + span / 2) / span).floorToDouble();

/// Swift's `.rounded()`: half away from zero.
int segmentedRingRound(double v) => v.round();

/// A number that jumps or springs towards a target (SwiftUI `Spring(response: .4, dampingRatio: .75)`),
/// a closed form of the time since its last retarget.
class SegmentedRingTrack {
  SegmentedRingTrack(double value) : from = value, to = value;

  double from, to, speed = 0, start = -1e9;
  bool spring = false;

  static final double _w0 = 2 * math.pi / _K.response;
  static final double _decay = _K.dampingRatio * _w0;
  static final double _wd =
      _w0 * math.sqrt(1 - _K.dampingRatio * _K.dampingRatio);

  /// After this long the envelope is below 1e-12 of the distance: the target, exactly.
  static final double settle = 12 * math.ln10 / _decay + .5;

  void reset(double value) {
    from = to = value;
    speed = 0;
    start = -1e9;
    spring = false;
  }

  void copy(SegmentedRingTrack o, double shift) {
    from = o.from;
    to = o.to;
    speed = o.speed;
    start = o.start + shift;
    spring = o.spring;
  }

  double value(double now) {
    final t = now - start;
    if (t < 0) return from;
    if (!spring || t > settle) return to;
    final x0 = from - to;
    final b = (speed + _decay * x0) / _wd;
    final e = math.exp(-_decay * t);
    return to + e * (x0 * math.cos(_wd * t) + b * math.sin(_wd * t));
  }

  double velocity(double now) {
    final t = now - start;
    if (t <= 0 || !spring || t > settle) return 0;
    final x0 = from - to;
    final b = (speed + _decay * x0) / _wd;
    final e = math.exp(-_decay * t);
    final c = math.cos(_wd * t), s = math.sin(_wd * t);
    return e * (-_decay * (x0 * c + b * s) + (-x0 * _wd * s + b * _wd * c));
  }

  bool moving(double now) => spring && now - start <= settle;

  void set(double v) {
    from = to = v;
    spring = false;
  }

  /// Heads for [target] from where it is now, adding [velocity] to the speed it already has.
  void retarget(
    double target,
    double now, {
    double velocity = 0,
    bool jump = false,
  }) {
    final v = value(now);
    speed = this.velocity(now) + velocity;
    from = v;
    to = target;
    start = now;
    spring = !jump;
  }
}

/// What moves: the two rings, the item under the index, and each item's chosen place.
class SegmentedRingModel {
  SegmentedRingModel(int count) : chosen = List<int>.filled(count, 0);

  final menu = SegmentedRingTrack(0), value = SegmentedRingTrack(0);
  final List<int> chosen;
  int item = 0, menuTick = 0, valueTick = 0;

  /// The turns come from a finger, so they tick; the script's do not.
  bool felt = false;

  static const items = SegmentedRingSelectorItem.samples;

  void reset(int home, int option) {
    chosen.fillRange(0, chosen.length, 0);
    item = home;
    chosen[home] = option;
    menu.reset(home.toDouble());
    value.reset(option.toDouble());
    menuTick = home;
    valueTick = option;
    felt = false;
  }

  void copy(SegmentedRingModel o, double shift) {
    menu.copy(o.menu, shift);
    value.copy(o.value, shift);
    chosen.setAll(0, o.chosen);
    item = o.item;
    menuTick = o.menuTick;
    valueTick = o.valueTick;
    felt = o.felt;
  }

  /// Once a frame: hands the outer ring to the item that has come under the index. Returns the
  /// number of places passed that a finger turned (haptic ticks).
  int step(double now) {
    var ticks = 0;
    final m = segmentedRingRound(menu.value(now));
    if (m != menuTick) {
      menuTick = m;
      item = segmentedRingWrap(m, items.length);
      value.reset(chosen[item].toDouble());
      valueTick = chosen[item];
      if (felt) ticks++;
    }
    final v = segmentedRingRound(value.value(now));
    if (v != valueTick) {
      valueTick = v;
      if (felt) ticks++;
    }
    return ticks;
  }

  void selectItem(
    int position,
    double now, {
    double velocity = 0,
    bool jump = false,
  }) => menu.retarget(position.toDouble(), now, velocity: velocity, jump: jump);

  void selectOption(
    int position,
    double now, {
    double velocity = 0,
    bool jump = false,
  }) {
    chosen[item] = position;
    value.retarget(position.toDouble(), now, velocity: velocity, jump: jump);
  }

  bool moving(double now) => menu.moving(now) || value.moving(now);

  /// The option shown under the index now.
  int get option => segmentedRingWrap(valueTick, items[item].options.length);
}

/// The nearest place on a ring of [count] that shows [index], starting from [position].
int segmentedRingNearest(int index, int position, int count) =>
    position +
    segmentedRingRound(
      segmentedRingWrapped((index - position).toDouble(), count.toDouble()),
    );

/// The film: the script a finger would follow (two options on, the next item, one option on, and
/// back), replayed from rest at SwiftUI's 60 Hz frames up to [t], so every frame is a function of t.
void segmentedRingFilm(
  SegmentedRingModel m,
  double t, {
  int home = 0,
  int option = 0,
}) {
  m.reset(home, option);
  var next = 0;
  void fire(double upTo) {
    while (next < _K.scriptAt.length && _K.scriptAt[next] <= upTo + 1e-9) {
      final at = _K.scriptAt[next];
      if (_K.scriptMenu[next]) {
        m.selectItem(m.menuTick + _K.scriptBy[next], at);
      } else {
        m.selectOption(m.chosen[m.item] + _K.scriptBy[next], at);
      }
      next++;
    }
  }

  final frames = (t / _K.frame).floor();
  for (var k = 0; k <= frames; k++) {
    final f = k * _K.frame;
    fire(f);
    m.step(f);
  }
  fire(t);
  m.step(t);
}
