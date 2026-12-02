import 'dart:math' as math;
import 'dart:typed_data';

import '../../../shared/paint_kit.dart';

/// The numbers of Swift's `Metrics`.
abstract final class ArcActivityPickerMetrics {
  static const height = 700.0;
  static const step = math.pi / 12,
      radiusX = 205.0,
      radiusY = 362.0,
      chipX = 44.0,
      reach = 4.5;
  static const tilt = 4.8, shrink = .035;
  static const chipW = 68.0, chipSeated = 76.0, chipH = 52.0, chipRadius = 21.0;
  static const labelGap = 28.0,
      labelW = 190.0,
      platePad = 10.0,
      glyph = 1.15,
      pen = 1.7;
  static const rimX = 116.0,
      rimR = 480.0,
      knobX = 125.0,
      knobW = 46.0,
      knobH = 17.0,
      rock = 7.0,
      glint = 64.0;
  static const pitch = 94.0, slop = 8.0, glide = .16, maxSpeed = 24.0;

  /// autoPlay: when the wheel sets off, and to which row, counted from the resting one.
  static const script = [(1.0, 2), (2.6, -2), (4.4, -3), (5.65, 0)];
  static const loop = 8.0, resumeAfter = 2.0;
  static const initial = 4, count = 10;
}

typedef _K = ArcActivityPickerMetrics;

/// A row's opacity [far] rows from the knob: 1, 0.8, 0.57, 0.33, 0.1 and gone half a row later.
double arcActivityPickerFade(double far, {int count = _K.count}) {
  final seam = clamp01((count / 2 - far) / .5);
  if (far < 1) return math.min(seam, 1 - .2 * far);
  if (far < 4) return math.min(seam, .8 - .7 / 3 * (far - 1));
  return math.min(seam, math.max(0, .1 * (1 - (far - 4) / .5)));
}

/// How many rows [index] is below the knob (above it when negative), the short way round.
double arcActivityPickerDistance(
  int index,
  double wheel, {
  int count = _K.count,
}) {
  final away = (index - wheel).remainder(count);
  return away > count / 2
      ? away - count
      : (away < -count / 2 ? away + count : away);
}

int arcActivityPickerWrapped(int index, {int count = _K.count}) =>
    ((index % count) + count) % count;

/// Swift's `.rounded()`: halves away from zero.
double arcActivityPickerRound(double x) => x.roundToDouble();

/// A number heading for a target on the block's clock (Swift's `ArcActivityPickerTrack`).
class ArcActivityPickerTrack {
  ArcActivityPickerTrack(double value) : from = value, to = value;

  static const jump = 0, wheel = 1, seat = 2, pulse = 3;

  double from, to, speed = 0, start = -1e9;
  int kind = jump;

  void rest(double value) {
    from = to = value;
    speed = 0;
    start = -1e9;
    kind = jump;
  }

  void copy(ArcActivityPickerTrack o, double shift) {
    from = o.from;
    to = o.to;
    speed = o.speed;
    start = o.start + shift;
    kind = o.kind;
  }

  // Spring(mass: 1, stiffness: 180, damping: 17.5) and (300, 20), as damping ratios.
  static double _k(int kind) => kind == wheel ? 180 : 300;
  static double _z(int kind) =>
      kind == wheel ? 17.5 / (2 * math.sqrt(180)) : 20 / (2 * math.sqrt(300));

  double value(double now) {
    // A jump lands at once (Swift waits for the next frame's date, which a stopped clock never reaches).
    if (kind == jump) return to;
    final t = now - start;
    if (t <= 0) return from;
    switch (kind) {
      case pulse:
        return to * (t < .05 ? t / .05 : math.max(0, 1 - (t - .05) / .15));
      default:
        // Past four seconds a spring has long settled: the wheel is then exactly on its row.
        if (t > 4) return to;
        return spring(
          from,
          to,
          t,
          velocity: speed,
          stiffness: _k(kind),
          damping: _z(kind),
        );
    }
  }

  double velocity(double now) {
    final t = now - start;
    if (t <= 0 || t > 4 || (kind != wheel && kind != seat)) return 0;
    const h = 1e-4;
    double at(double s) => spring(
      from,
      to,
      s,
      velocity: speed,
      stiffness: _k(kind),
      damping: _z(kind),
    );
    return (at(t + h) - at(math.max(0, t - h))) / (t + h - math.max(0, t - h));
  }

  /// Heads for [target] from where it is at [now], keeping its speed unless [velocity] gives another.
  void retarget(double target, int kind, double now, {double? velocity}) {
    final v = value(now);
    speed = velocity ?? this.velocity(now);
    from = kind == pulse ? 0 : v;
    to = target;
    start = now;
    this.kind = kind;
  }

  /// Whether the value still changes after [now].
  bool moving(double now) {
    final t = now - start;
    if (kind == pulse) return t < .2;
    if (kind == jump) return false;
    return t <= 4 &&
        ((value(now) - to).abs() > 1e-4 || velocity(now).abs() > 1e-3);
  }
}

/// The wheel, the seats and the knob, all on one clock.
class ArcActivityPickerState {
  final wheel = ArcActivityPickerTrack(_K.initial.toDouble());
  final seats = [
    for (var i = 0; i < _K.count; i++)
      ArcActivityPickerTrack(i == _K.initial ? 1 : 0),
  ];
  final knock = ArcActivityPickerTrack(0);
  int nearest = _K.initial;

  void rest() {
    wheel.rest(_K.initial.toDouble());
    for (var i = 0; i < _K.count; i++) {
      seats[i].rest(i == _K.initial ? 1 : 0);
    }
    knock.rest(0);
    nearest = _K.initial;
  }

  void copy(ArcActivityPickerState o, double shift) {
    wheel.copy(o.wheel, shift);
    for (var i = 0; i < _K.count; i++) {
      seats[i].copy(o.seats[i], shift);
    }
    knock.copy(o.knock, shift);
    nearest = o.nearest;
  }

  /// Swift's `notice`: when another row comes nearest the knob, the seat changes hands and the knob
  /// reacts. Returns true when it did.
  bool notice(double now, {bool reduced = false}) {
    final next = arcActivityPickerRound(wheel.value(now)).toInt();
    if (next == nearest) return false;
    final kind = reduced
        ? ArcActivityPickerTrack.jump
        : ArcActivityPickerTrack.seat;
    seats[arcActivityPickerWrapped(nearest)].retarget(0, kind, now);
    seats[arcActivityPickerWrapped(next)].retarget(1, kind, now);
    nearest = next;
    if (!reduced) knock.retarget(1, ArcActivityPickerTrack.pulse, now);
    return true;
  }

  /// Sends the wheel to a whole position, carrying on at [velocity] rows per second.
  void settle(
    double target,
    double now, {
    double velocity = 0,
    bool reduced = false,
  }) => wheel.retarget(
    target,
    reduced ? ArcActivityPickerTrack.jump : ArcActivityPickerTrack.wheel,
    now,
    velocity: velocity,
  );

  /// Brings row [index] to the knob the short way round.
  void select(int index, double now, {bool reduced = false}) {
    final w = wheel.value(now);
    settle(
      arcActivityPickerRound(w + arcActivityPickerDistance(index, w)),
      now,
      reduced: reduced,
    );
  }

  bool moving(double now) {
    if (wheel.moving(now) || knock.moving(now)) return true;
    for (final s in seats) {
      if (s.moving(now)) return true;
    }
    return false;
  }
}

/// The autoplay film as a pure function of loop time: the script's selections and the moments the
/// nearest row changes are found once, then replayed from rest up to any t.
abstract final class ArcActivityPickerFilm {
  static Float64List? _events;

  /// (time, kind) pairs: kind >= 0 a script selection of that row, -1 a notice.
  static Float64List get events => _events ??= _build();

  static Float64List _build() {
    final s = ArcActivityPickerState(), out = <double>[];
    var next = 0;
    // The task's first `select(initial)` at t = 0 changes nothing at rest.
    for (var i = 0; i <= (_K.loop * 240).round(); i++) {
      final t = i / 240;
      while (next < _K.script.length && _K.script[next].$1 <= t) {
        final at = _K.script[next].$1, row = _K.initial + _K.script[next].$2;
        s.select(row, at);
        out
          ..add(at)
          ..add(row.toDouble());
        next++;
      }
      if (s.notice(t)) {
        out
          ..add(t)
          ..add(-1);
      }
    }
    return Float64List.fromList(out);
  }

  /// Writes the film's state at loop time [t] into [s].
  static void at(double t, ArcActivityPickerState s) {
    s.rest();
    final e = events;
    for (var i = 0; i < e.length; i += 2) {
      if (e[i] > t) break;
      if (e[i + 1] >= 0) {
        s.select(e[i + 1].toInt(), e[i]);
      } else {
        s.notice(e[i]);
      }
    }
  }
}

/// One activity: its name, colour and icon (24 x 24 path commands, rings as centre + radius).
class ArcActivityPickerItem {
  const ArcActivityPickerItem(
    this.name,
    this.color,
    this.lines, {
    this.rings = const [],
    this.soft = '',
    this.softRings = const [],
  });
  final String name;
  final int color;
  final String lines, soft;
  final List<(double, double, double)> rings, softRings;

  static const samples = [
    ArcActivityPickerItem(
      'Running',
      0x3FC59D,
      'M 7.5 10.8 L 11 8.6 L 14.2 8.8 L 16.4 11.6 L 19.4 11.6 M 14.2 8.8 L 11.4 14 L 14.6 16.6 L 13.8 21 M 11.4 14 L 8.6 17.6 L 4.8 17.6',
      rings: [(15.8, 4.8, 2)],
      soft: 'M 2.6 7.6 L 6 7.6 M 2 12.6 L 4.6 12.6',
    ),
    ArcActivityPickerItem(
      'Sleep',
      0x5B9BF0,
      'M 6.6 13.2 Q 8 14.6 9.4 13.2 M 11.6 13.2 Q 13 14.6 14.4 13.2 M 9.4 17 Q 10.5 17.8 11.6 17',
      rings: [(10.5, 13.8, 7.4)],
      soft: 'M 16.6 2.6 L 21 2.6 L 16.6 7.6 L 21 7.6',
    ),
    ArcActivityPickerItem(
      'Skipping',
      0xF08A4B,
      'M 12 8.4 L 12 14.4 M 12 14.4 L 10 19.4 M 12 14.4 L 14 19.4 M 7.6 12.4 L 12 9.8 L 16.4 12.4',
      rings: [(12, 4.8, 2)],
      soft:
          'M 7.6 12.4 C 1.6 15.4 5 22.4 12 22.4 C 19 22.4 22.4 15.4 16.4 12.4',
    ),
    ArcActivityPickerItem(
      'Power Training',
      0xEE5A5A,
      'M 8.6 12 L 15.4 12 M 5.6 7 L 8.6 7 L 8.6 17 L 5.6 17 Z M 15.4 7 L 18.4 7 L 18.4 17 L 15.4 17 Z',
      soft:
          'M 5.6 9.6 L 2.8 9.6 L 2.8 14.4 L 5.6 14.4 M 18.4 9.6 L 21.2 9.6 L 21.2 14.4 L 18.4 14.4',
    ),
    ArcActivityPickerItem(
      'Cycling',
      0xD94FD0,
      'M 6 15.6 L 9.8 9 L 15.2 9 L 18 15.6 M 9.8 9 L 12 15.6 L 15.2 9 M 8 6.4 L 11 6.4 M 9.4 6.4 L 9.8 9 M 15.2 9 L 14.4 5.8 L 17 5.8',
      softRings: [(6, 15.6, 3.9), (18, 15.6, 3.9)],
    ),
    ArcActivityPickerItem(
      'Swimming',
      0x58AEEF,
      'M 4.4 12.2 L 9.4 7.8 L 13.6 11.4 M 2.5 16 Q 5 13.8 7.5 16 Q 10 18.2 12.5 16 Q 15 13.8 17.5 16 Q 19.6 17.8 21.5 16.4',
      rings: [(16.8, 7.6, 2)],
      soft:
          'M 2.5 20.2 Q 5 18 7.5 20.2 Q 10 22.4 12.5 20.2 Q 15 18 17.5 20.2 Q 19.6 22 21.5 20.6',
    ),
    ArcActivityPickerItem(
      'Tennis',
      0xF5B63C,
      '',
      rings: [(12, 12, 8.5)],
      soft:
          'M 5.4 6.6 C 9.2 9 9.2 15 5.4 17.4 M 18.6 6.6 C 14.8 9 14.8 15 18.6 17.4',
    ),
    ArcActivityPickerItem(
      'Basketball',
      0x9C95F2,
      '',
      rings: [(12, 12, 8.5)],
      soft:
          'M 12 3.5 L 12 20.5 M 3.5 12 L 20.5 12 M 6 6 C 9.4 9.4 9.4 14.6 6 18 M 18 6 C 14.6 9.4 14.6 14.6 18 18',
    ),
    ArcActivityPickerItem(
      'Walking',
      0x58C487,
      'M 3 16.4 L 3 10.4 C 4.6 11.6 6.6 11.4 8 9.8 L 12.6 14 C 15.2 15 18.6 14.8 20.6 16.6 C 21.4 17.4 21 18.6 20 18.6 L 4.6 18.6 C 3.6 18.6 3 17.6 3 16.4 Z',
      soft: 'M 9.6 11.4 L 11.2 10 M 11.4 13 L 13 11.6 M 3 15.4 L 14 15.4',
    ),
    ArcActivityPickerItem(
      'Hiking',
      0x33B8C4,
      'M 2.6 19.6 L 9 7.6 L 13 14.6 L 15.6 11 L 21.4 19.6 Z',
      soft: 'M 7.1 11.2 L 9 12.8 L 10.7 10.6',
      softRings: [(18, 5.6, 2)],
    ),
  ];
}
