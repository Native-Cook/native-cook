import 'dart:math' as math;
import 'dart:typed_data';

import '../../../shared/paint_kit.dart';

/// The numbers of Swift's `Metrics`.
abstract final class DateLensStripMetrics {
  /// The component's height: the lens and room for it to wobble.
  static const height = 120.0, margin = 16.0, barH = 64.0;

  // Measured from the bar's left end: where the label starts, the lens's centre, and the days' pitch.
  static const labelX = 22.0, lensX = 214.0, pitch = 62.0;
  static const lensW = 66.0, lensH = 90.0;
  static const stretchW = 12.0, squashH = 6.0, lean = 5.0;

  /// The strip's speed, in days per second, that stretches the lens all the way.
  static const fullSpeed = 12.0;
  static const lensStiffness = 247.0, lensDamping = 18.85, tick = 1.0 / 240;

  static const grow = .12, weekdayY = 18.0, numberY = 10.0, reach = 5.0;
  static const fadeFrom = 130.0,
      fadeOver = 22.0,
      endFade = 14.0,
      endOver = 34.0;
  static const rollY = 22.0, monthTime = 1.2;

  static const slop = 8.0, glide = .16, maxSpeed = 24.0, rubber = .35;

  /// autoPlay (seconds): when the strip sets off, and to which day, counted from the resting one.
  static const script = [(1.0, 1), (2.25, 5), (4.05, 3), (5.35, 0)];
  static const loop = 7.0, resumeAfter = 2.0;
  static const initial = 11;
}

typedef _K = DateLensStripMetrics;

/// One day of the strip, already in words.
class DateLensStripDay {
  const DateLensStripDay(this.weekday, this.number, this.month);
  final String weekday, number, month;

  static const _weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
  static const _months = [
    'JANUARY',
    'FEBRUARY',
    'MARCH',
    'APRIL',
    'MAY',
    'JUNE',
    'JULY',
    'AUGUST',
    'SEPTEMBER',
    'OCTOBER',
    'NOVEMBER',
    'DECEMBER',
  ];

  /// [count] days in a row, starting at the given date.
  static List<DateLensStripDay> run(int year, int month, int day, int count) {
    final first = DateTime.utc(year, month, day);
    return [
      for (var i = 0; i < count; i++)
        () {
          final d = first.add(Duration(days: i));
          return DateLensStripDay(
            _weekdays[d.weekday - 1],
            d.day < 10 ? '0${d.day}' : '${d.day}',
            _months[d.month - 1],
          );
        }(),
    ];
  }

  /// Four weeks from Monday 26 October 2026; Friday 6 November is index 11.
  static final samples = run(2026, 10, 26, 28);
}

/// A number heading for a target on the block's clock (Swift's `DateLensStripTrack`).
class DateLensStripTrack {
  DateLensStripTrack(double value) : from = value, to = value;

  static const jump = 0, strip = 1, roll = 2;

  double from, to, speed = 0, start = -1e9;
  int kind = jump;

  void rest(double value) {
    from = to = value;
    speed = 0;
    start = -1e9;
    kind = jump;
  }

  void copy(DateLensStripTrack o, double shift) {
    from = o.from;
    to = o.to;
    speed = o.speed;
    start = o.start + shift;
    kind = o.kind;
  }

  // Spring(mass: 1, stiffness: 180, damping: 17.5) and (260, 24), as damping ratios.
  static double _k(int kind) => kind == strip ? 180 : 260;
  static double _z(int kind) =>
      kind == strip ? 17.5 / (2 * math.sqrt(180)) : 24 / (2 * math.sqrt(260));

  double _at(double t) => spring(
    from,
    to,
    t,
    velocity: speed,
    stiffness: _k(kind),
    damping: _z(kind),
  );

  double value(double now) {
    if (kind == jump) return to;
    final t = now - start;
    if (t <= 0) return from;
    // Past three seconds a spring has long settled: the strip is then exactly on its day.
    return t > 3 ? to : _at(t);
  }

  double velocity(double now) {
    final t = now - start;
    if (t <= 0 || t > 3 || kind == jump) return 0;
    const h = 1e-4;
    final lo = math.max(0.0, t - h);
    return (_at(t + h) - _at(lo)) / (t + h - lo);
  }

  /// Heads for [target] from where it is at [now], keeping its speed unless [velocity] gives another.
  void retarget(double target, int kind, double now, {double? velocity}) {
    final v = value(now);
    speed = velocity ?? this.velocity(now);
    from = v;
    to = target;
    start = now;
    this.kind = kind;
  }

  bool moving(double now) {
    if (kind == jump) return false;
    final t = now - start;
    return t <= 3 &&
        ((value(now) - to).abs() > 1e-4 || velocity(now).abs() > 1e-3);
  }
}

/// Steps the lens's spring towards the strip's speed over [passed] seconds (Swift's `notice`),
/// in steps of at most 1/240 s. Returns (stretch, speed).
(double, double) dateLensStripStretch(
  double stretch,
  double speed,
  double moved,
  double passed,
) {
  if (passed <= 0 || passed >= .25) return (stretch, speed);
  final pull = (moved / passed / _K.fullSpeed).clamp(-1.0, 1.0);
  final steps = (passed / _K.tick).ceil();
  final dt = passed / steps;
  for (var i = 0; i < steps; i++) {
    speed +=
        (_K.lensStiffness * (pull - stretch) - _K.lensDamping * speed) * dt;
    stretch += speed * dt;
  }
  if (pull == 0 && stretch.abs() < .001 && speed.abs() < .01) {
    stretch = speed = 0;
  }
  return (stretch, speed);
}

/// The autoplay film as a pure function of loop time: the strip replays the script's settles from
/// rest, and the lens's stretch is read from a table of 60 Hz frames (4 sub-steps each, as the
/// Swift build draws them).
abstract final class DateLensStripFilm {
  static Float64List? _stretch;
  static const _fps = 60;

  static void strip(double t, DateLensStripTrack track) {
    track.rest(_K.initial.toDouble());
    for (final (at, days) in _K.script) {
      if (at > t) break;
      track.retarget(
        (_K.initial + days).toDouble(),
        DateLensStripTrack.strip,
        at,
        velocity: null,
      );
    }
  }

  /// (stretch, speed) of the lens at loop time [t].
  static (double, double) stretch(double t) {
    final table = _stretch ??= _build();
    final x = (t % _K.loop) * _fps;
    final i = x.floor(), f = x - i, n = table.length ~/ 2 - 1;
    if (i >= n) return (table[2 * n], table[2 * n + 1]);
    return (
      table[2 * i] + (table[2 * i + 2] - table[2 * i]) * f,
      table[2 * i + 1] + (table[2 * i + 3] - table[2 * i + 1]) * f,
    );
  }

  static Float64List _build() {
    final frames = (_K.loop * _fps).round();
    final out = Float64List(2 * (frames + 1));
    final track = DateLensStripTrack(0);
    var stretch = 0.0, speed = 0.0;
    strip(0, track);
    var seen = track.value(0);
    for (var i = 1; i <= frames; i++) {
      final t = i / _fps;
      strip(t, track);
      final v = track.value(t);
      (stretch, speed) = dateLensStripStretch(
        stretch,
        speed,
        v - seen,
        1 / _fps,
      );
      seen = v;
      out[2 * i] = stretch;
      out[2 * i + 1] = speed;
    }
    // The loop restarts at rest: the last frame is the first.
    out[2 * frames] = out[2 * frames + 1] = 0;
    return out;
  }
}
