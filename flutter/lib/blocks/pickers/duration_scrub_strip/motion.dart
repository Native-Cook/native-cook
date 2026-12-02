import 'dart:math' as math;
import 'dart:typed_data';

/// The numbers of Swift's `Metrics`.
abstract final class DurationScrubStripMetrics {
  static const width = 330.0, height = 53.0, top = 14.0;
  static const radius = 20.0, pad = 8.0, chipW = 74.0, chipRadius = 9.0;
  static const trackX = 93.0, trackW = 144.0;
  static const tickW = 1.5, tickH = 20.0, markerW = 2.0, markerH = 26.0;
  static const badgeH = 22.0, badgePad = 8.0, tail = 9.0;

  static const tick = 1.0 / 240, longestFrame = .25;
  static const followK = 420.0, followC = 36.0;
  static const rideK = 600.0, rideC = 30.0;
  static const stretchK = 400.0, stretchC = 30.0;
  static const rollTime = .16, lightTime = .03, dimTime = .12, flashTime = .2;

  static const loop = 8.0, backTime = .7, resumeAfter = 2.0;

  /// Each run: when it starts, the share of the range it goes to (null: back to the first
  /// duration), how long it takes.
  static const script = <(double, double?, double)>[
    (.8, .325, 1.1),
    (2.5, .686, 1.0),
    (4.1, 1, .8),
    (5.8, null, backTime),
  ];

  static const range = 720, tickEvery = 30, minutes = 0, start = 16 * 60 + 30;
}

typedef _K = DurationScrubStripMetrics;

/// Cubic ease-in-out, for the marker's runs.
double durationScrubStripInOut(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

/// "0m", "54m", "3h 54m", "12h".
String durationScrubStripLabel(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '${m}m';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

/// The room a character of the pill takes: digits all take the same, so the pill does not shiver.
double durationScrubStripAdvance(String c) => switch (c) {
  ' ' => 3,
  'h' => 6.6,
  'm' => 9.8,
  _ => 6.8,
};

double durationScrubStripWidth(String label) {
  var w = _K.badgePad * 2;
  for (var i = 0; i < label.length; i++) {
    w += durationScrubStripAdvance(label[i]);
  }
  return w;
}

/// A time of day as "4:30 PM".
String durationScrubStripClock(int minutes) {
  final day = (minutes % 1440 + 1440) % 1440;
  final hour = day ~/ 60 % 12, minute = day % 60;
  return '${hour == 0 ? 12 : hour}:${minute < 10 ? '0' : ''}$minute ${day < 720 ? 'AM' : 'PM'}';
}

/// Everything that moves, stepped in small fixed steps (Swift's `DurationScrubStripSim`).
class DurationScrubStripSim {
  DurationScrubStripSim() {
    reset(_K.minutes);
  }

  static const slots = 7;
  final range = _K.range.toDouble(), tickEvery = _K.tickEvery.toDouble();
  late final count = (range / tickEvery).floor() + 1;

  /// The marker's place, in minutes, and the whole minutes it reads as.
  double value = 0;
  int minutes = 0;

  /// The pill's centre and width, in points.
  double badge = 0, badgeWidth = 0;

  /// Per character of the pill: the one it shows, the one it showed before, how far the change has come.
  final now = List<String?>.filled(slots, null),
      before = List<String?>.filled(slots, null);
  final roll = Float64List(slots);

  /// +1 when the duration last grew, -1 when it shrank: the way the digits roll.
  double way = 1;
  late final lit = Float64List(count), flash = Float64List(count);
  late final _passed = List<bool>.filled(count, false);

  /// Where the marker is heading, in minutes.
  double target = 0;
  double _from = 0, _to = 0, _elapsed = 0, _duration = 0;
  double _valueSpeed = 0, _badgeSpeed = 0, _widthSpeed = 0;
  String label = '';

  void reset(int minutes) {
    target = minutes.toDouble();
    _duration = 0;
    settle();
  }

  void copy(DurationScrubStripSim o) {
    value = o.value;
    minutes = o.minutes;
    badge = o.badge;
    badgeWidth = o.badgeWidth;
    for (var i = 0; i < slots; i++) {
      now[i] = o.now[i];
      before[i] = o.before[i];
      roll[i] = o.roll[i];
    }
    way = o.way;
    for (var i = 0; i < count; i++) {
      lit[i] = o.lit[i];
      flash[i] = o.flash[i];
      _passed[i] = o._passed[i];
    }
    target = o.target;
    _from = o._from;
    _to = o._to;
    _elapsed = o._elapsed;
    _duration = o._duration;
    _valueSpeed = o._valueSpeed;
    _badgeSpeed = o._badgeSpeed;
    _widthSpeed = o._widthSpeed;
    label = o.label;
  }

  /// A finger put the marker at [m] minutes.
  void scrub(double m) {
    _duration = 0;
    target = m;
  }

  /// Sends the marker to [m] minutes by itself, easing in and out.
  void glide(double m, double duration) {
    _from = target;
    _to = m;
    _elapsed = 0;
    _duration = duration;
  }

  bool get gliding => _duration > 0;

  /// Whether anything still moves (at rest everything has met its target).
  bool get busy {
    if (_duration > 0 ||
        (target - value).abs() > 1e-3 ||
        _valueSpeed.abs() > 1e-3)
      return true;
    if (_badgeSpeed.abs() > 1e-3 ||
        (x(value) - badge).abs() > 1e-3 ||
        _widthSpeed.abs() > 1e-3)
      return true;
    for (var i = 0; i < slots; i++) {
      if (roll[i] < 1) return true;
    }
    for (var i = 0; i < count; i++) {
      if (flash[i] > 1e-3 || (lit[i] - (_passed[i] ? 1 : 0)).abs() > 1e-3)
        return true;
    }
    return false;
  }

  /// Advances by [gone] seconds in steps of at most 1/240 s; under reduced motion it jumps.
  void advance(double gone, {required bool still}) {
    gone = math.min(gone, _K.longestFrame);
    if (gone > 0) {
      final steps = math.max(1, (gone / _K.tick).ceil());
      for (var i = 0; i < steps; i++) {
        step(gone / steps);
      }
    }
    if (still) settle();
  }

  double x(double m) => _K.trackX + m / range * _K.trackW;

  void step(double h) {
    if (_duration > 0) {
      _elapsed += h;
      final t = math.min(1.0, _elapsed / _duration);
      target = _from + (_to - _from) * durationScrubStripInOut(t);
      if (t >= 1) _duration = 0;
    }
    // The marker follows its target on a firm spring, the pill follows the marker on a loose one.
    _valueSpeed +=
        (_K.followK * (target - value) - _K.followC * _valueSpeed) * h;
    value += _valueSpeed * h;
    _badgeSpeed += (_K.rideK * (x(value) - badge) - _K.rideC * _badgeSpeed) * h;
    badge += _badgeSpeed * h;

    _read();
    _widthSpeed +=
        (_K.stretchK * (durationScrubStripWidth(label) - badgeWidth) -
            _K.stretchC * _widthSpeed) *
        h;
    badgeWidth += _widthSpeed * h;
    for (var i = 0; i < slots; i++) {
      roll[i] = math.min(1, roll[i] + h / _K.rollTime);
    }

    final at = value / tickEvery;
    final on = 1 - math.exp(-h / _K.lightTime),
        off = 1 - math.exp(-h / _K.dimTime);
    final fade = math.exp(-h / _K.flashTime);
    for (var i = 0; i < count; i++) {
      final lightUp = i <= at + .02;
      if (lightUp && !_passed[i]) flash[i] = 1;
      _passed[i] = lightUp;
      // A tick lights at once and goes out slowly.
      lit[i] += ((lightUp ? 1 : 0) - lit[i]) * (lightUp ? on : off);
      flash[i] *= fade;
    }
  }

  /// Turns the marker's place into whole minutes and gives each character of the pill its place.
  void _read() {
    final m = value.clamp(0, range).round();
    if (m == minutes && label.isNotEmpty) return;
    way = m >= minutes ? 1 : -1;
    minutes = m;
    label = durationScrubStripLabel(m);
    for (var i = 0; i < slots; i++) {
      final c = i < label.length ? label[i] : null;
      if (c != now[i]) {
        before[i] = now[i];
        now[i] = c;
        roll[i] = 0;
      }
    }
  }

  void settle() {
    value = target;
    _valueSpeed = 0;
    badge = x(target);
    _badgeSpeed = 0;
    label = '';
    _read();
    badgeWidth = durationScrubStripWidth(label);
    _widthSpeed = 0;
    for (var i = 0; i < slots; i++) {
      roll[i] = 1;
    }
    for (var i = 0; i < count; i++) {
      _passed[i] = i <= target / tickEvery + .02;
      lit[i] = _passed[i] ? 1 : 0;
      flash[i] = 0;
    }
  }

  /// The script's run that starts at index [i], fired on this sim.
  void fire(int i) {
    final (_, share, time) = _K.script[i];
    glide(
      share == null ? _K.minutes.toDouble() : (share * range).roundToDouble(),
      time,
    );
  }

  /// The film at loop time [t]: a fresh sim stepped at 240 Hz with the script's runs fired on the
  /// step they fall on. [into] is reused.
  static DurationScrubStripSim film(double t, DurationScrubStripSim into) {
    into.reset(_K.minutes);
    final n = (t / _K.tick).round();
    var next = 0;
    for (var k = 0; k < n; k++) {
      while (next < _K.script.length &&
          _K.script[next].$1 <= k * _K.tick + 1e-9) {
        into.fire(next++);
      }
      into.step(_K.tick);
    }
    return into;
  }
}
