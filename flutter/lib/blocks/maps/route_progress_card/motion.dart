import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/services.dart';

/// How a leg is travelled: picks the icon and the drawing in the middle of the card.
enum RouteProgressCardTravel { walk, drive, fly }

class RouteProgressCardMode {
  const RouteProgressCardMode({
    required this.travel,
    required this.name,
    required this.glow,
    required this.accent,
    required this.distance,
    required this.time,
    required this.timeUnit,
    required this.share,
    required this.start,
    required this.arrive,
    required this.stops,
    required this.photos,
  });

  final RouteProgressCardTravel travel;
  final String name;

  /// The glow across the top of the card, and the brighter colour of the marker, the ring and the bar.
  final int glow, accent;
  final int distance, time;
  final String timeUnit;

  /// How far along the leg the marker stops, 0…1.
  final double share;
  final String start, arrive;

  /// The next two stops, each with a small photo (Unsplash id, tint).
  final List<String> stops;
  final List<(String, int)> photos;
}

const routeProgressCardModes = [
  RouteProgressCardMode(
    travel: RouteProgressCardTravel.fly,
    name: 'Flight',
    glow: 0x0d9488,
    accent: 0x5eead4,
    distance: 953,
    time: 3,
    timeUnit: 'hours',
    share: .8,
    start: '11:15 AM',
    arrive: '2:15 PM',
    stops: ['Alder Field', 'Coral Bay Airport'],
    photos: [
      ('1436491865332-7a61a109cc05', 0xb4b7b8),
      ('1506905925346-21bda4d32df4', 0x6a6d7f),
    ],
  ),
  RouteProgressCardMode(
    travel: RouteProgressCardTravel.drive,
    name: 'Driving',
    glow: 0x2563eb,
    accent: 0x93c5fd,
    distance: 1090,
    time: 18,
    timeUnit: 'hours',
    share: .62,
    start: '10:40 AM',
    arrive: '4:40 AM',
    stops: ['Riverton', 'Lakeside'],
    photos: [
      ('1500530855697-b586d89ba3ee', 0x6e6462),
      ('1501594907352-04cda38ebc29', 0x79949c),
    ],
  ),
  RouteProgressCardMode(
    travel: RouteProgressCardTravel.walk,
    name: 'Walking',
    glow: 0x6d28d9,
    accent: 0xa78bfa,
    distance: 2,
    time: 31,
    timeUnit: 'minutes',
    share: .28,
    start: '10:00 AM',
    arrive: '10:31 AM',
    stops: ['Linden Circle', 'Clock Tower'],
    photos: [
      ('1493976040374-85c8e12f0c0e', 0x5b5353),
      ('1583417319070-4a69db38a482', 0x977b78),
    ],
  ),
];

/// The fixed words on the card.
class RouteProgressCardLabels {
  const RouteProgressCardLabels({
    this.from = 'From',
    this.to = 'To',
    this.go = 'Go',
    this.done = 'Done',
    this.next = 'Next Step',
    this.distance = 'Distance',
    this.time = 'Time',
    this.start = 'Start',
    this.travelTime = 'Travel time',
    this.arrive = 'Arrive',
    this.nextStop = 'Next stop',
    this.then = 'Then',
  });

  final String from,
      to,
      go,
      done,
      next,
      distance,
      time,
      start,
      travelTime,
      arrive,
      nextStop,
      then;
}

/// The bundled stop photos (102 x 102), decoded once.
abstract final class RouteProgressCardPhotos {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final mode in routeProgressCardModes) {
      for (final (id, _) in mode.photos) {
        if (images.containsKey(id)) continue;
        final data = await rootBundle.load(
          'lib/blocks/maps/route_progress_card/assets/photo-$id.jpg',
        );
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        images[id] = (await codec.getNextFrame()).image;
      }
    }
  }
}

/// Every number of the Swift block's `Metrics`.
abstract final class RouteProgressCardMotion {
  static const width = 350.0, height = 356.0;
  static const cardW = 330.0,
      cardH = 204.0,
      cardY = 76.0,
      centerY = cardY + cardH / 2;
  static const endW = 128.0,
      capsuleW = 236.0,
      capsuleH = 44.0,
      pillGap = 6.0,
      goW = 56.0;

  /// autoPlay (seconds): Go, then a new leg every [legTime], then the card folds away.
  static const goIn = .35, goAt = .9, legTime = 2.3, loop = 10.0;

  /// After a touch the loop waits this long before it starts over.
  static const resumeAfter = 2.0;

  static const goOut = .16,
      mergeTime = .22,
      openDelay = .14,
      playDelay = .4,
      playTime = 1.5;
  static const splitDelay = .34,
      doneDelay = .44,
      doneOut = 1.25,
      closeTime = 2.55;

  static const pillH = 32.0,
      nearW = 240.0,
      farW = 184.0,
      gap = 6.0,
      cardRadius = 26.0;

  static const easeIn = Cubic(.5, 0, 1, 1);
  static const easeInOut = Cubic(.45, 0, .55, 1);
}

typedef _M = RouteProgressCardMotion;

double mix(double a, double b, double t) => a + (b - a) * t;
double clamp01(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);
double smooth(double t) => t * t * (3 - 2 * t);

/// Cubic ease-in-out, for the marker's run.
double inOut(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

/// The share [eased] of [total]: a whole number, except that totals under ten count in tenths.
String routeProgressAmount(int total, double eased) {
  final value = total * eased;
  if (total >= 10) {
    final digits = value.round().toString();
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }
  final tenths = (value * 10).round();
  return tenths % 10 == 0
      ? '${tenths ~/ 10}'
      : '${tenths ~/ 10}.${tenths % 10}';
}

enum RouteTrackKind { jump, tween, spring, pulse }

/// A number moving towards a target on a curve or a spring (Swift's `RouteProgressCardTrack`), read at any time.
class RouteTrack {
  RouteTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9;
  RouteTrackKind _kind = RouteTrackKind.jump;
  double _duration = 0, _stiffness = 0, _damping = 0;
  Curve _curve = Curves.linear;

  double get target => _to;

  /// The time after which it no longer moves.
  double get end => switch (_kind) {
    RouteTrackKind.jump => _start,
    RouteTrackKind.tween => _start + _duration,
    RouteTrackKind.pulse => _start + .3,
    RouteTrackKind.spring => _start + 2.5,
  };

  double value(double at) {
    final t = at - _start;
    if (t <= 0) return _from;
    switch (_kind) {
      case RouteTrackKind.jump:
        return _to;
      case RouteTrackKind.tween:
        return t >= _duration
            ? _to
            : _from + (_to - _from) * _curve.transform(t / _duration);
      case RouteTrackKind.spring:
        final (x, _) = _spring(t);
        return x;
      case RouteTrackKind.pulse:
        return _to *
            (t < .08
                ? t / .08
                : (t < .12 ? 1 : math.max(0, 1 - (t - .12) / .18)));
    }
  }

  double _velocity(double at) {
    final t = at - _start;
    if (t <= 0 || _kind != RouteTrackKind.spring) return 0;
    return _spring(t).$2;
  }

  /// SwiftUI `Spring(mass: 1, stiffness:, damping:)` from [_from] to [_to] with [_speed]: value and velocity.
  (double, double) _spring(double t) {
    final beta = _damping / 2;
    final omega = math.sqrt(_stiffness - beta * beta);
    final o = _from - _to;
    final s = (_speed + beta * o) / omega;
    final e = math.exp(-beta * t),
        c = math.cos(omega * t),
        n = math.sin(omega * t);
    return (
      _to + e * (o * c + s * n),
      e * ((omega * s - beta * o) * c - (omega * o + beta * s) * n),
    );
  }

  /// Heads for [to] from wherever it will be [delay] seconds after [now], when the move begins.
  void retarget(
    double to,
    RouteTrackKind kind,
    double now, {
    double delay = 0,
    double duration = 0,
    Curve curve = Curves.linear,
    double stiffness = 0,
    double damping = 0,
  }) {
    final begin = now + delay;
    final v = value(begin);
    _speed = _velocity(begin);
    _from = kind == RouteTrackKind.pulse ? 0 : v;
    _to = to;
    _start = begin;
    _kind = kind;
    _duration = duration;
    _curve = curve;
    _stiffness = stiffness;
    _damping = damping;
  }

  void copyFrom(RouteTrack o, double shift) {
    _from = o._from;
    _to = o._to;
    _speed = o._speed;
    _start = o._start + shift;
    _kind = o._kind;
    _duration = o._duration;
    _curve = o._curve;
    _stiffness = o._stiffness;
    _damping = o._damping;
  }
}

enum RoutePhase { idle, open, closing }

enum _Later { showGo, doneOut }

/// The card's state and its steps, as Swift's `Motion` and its methods. Every time is on the clock the model is read at.
class RouteProgressCardModel {
  RouteProgressCardModel(this.count)
    : progress = List.generate(count, (_) => RouteTrack(0)),
      press = List.generate(count, (_) => RouteTrack(0));

  final int count;
  final go = RouteTrack(0),
      merge = RouteTrack(0),
      open = RouteTrack(0),
      active = RouteTrack(0);
  final goPress = RouteTrack(0), nextPress = RouteTrack(0);
  final List<RouteTrack> progress, press;
  var phase = RoutePhase.idle;
  int shown = 0;
  bool armed = false, done = false, reduced = false;
  final _laterAt = <double>[];
  final _laterWhat = <_Later>[];

  void _move(
    RouteTrack track,
    double to,
    RouteTrackKind kind,
    double now, {
    double delay = 0,
    double duration = 0,
    Curve curve = Curves.linear,
    double stiffness = 0,
    double damping = 0,
  }) {
    // Under reduced motion nothing travels: every change is a jump.
    track.retarget(
      to,
      reduced ? RouteTrackKind.jump : kind,
      now,
      delay: delay,
      duration: duration,
      curve: curve,
      stiffness: stiffness,
      damping: damping,
    );
  }

  void _pop(RouteTrack t, double to, double now, {double delay = 0}) => _move(
    t,
    to,
    RouteTrackKind.spring,
    now,
    delay: delay,
    stiffness: 320,
    damping: 18,
  );

  void reset(double now) {
    for (var i = 0; i < count; i++) {
      progress[i].retarget(0, RouteTrackKind.jump, -1e9);
      press[i].retarget(0, RouteTrackKind.jump, -1e9);
    }
    shown = count - 1;
    go.retarget(0, RouteTrackKind.jump, -1e9);
    merge.retarget(0, RouteTrackKind.jump, -1e9);
    open.retarget(0, RouteTrackKind.jump, -1e9);
    goPress.retarget(0, RouteTrackKind.jump, -1e9);
    nextPress.retarget(0, RouteTrackKind.jump, -1e9);
    active.retarget(shown.toDouble(), RouteTrackKind.jump, -1e9);
    phase = RoutePhase.idle;
    armed = false;
    done = false;
    _laterAt
      ..clear()
      ..add(now + _M.goIn);
    _laterWhat
      ..clear()
      ..add(_Later.showGo);
  }

  /// Runs every waiting step that has come due, at its own time.
  void runDue(double now) {
    while (_laterAt.isNotEmpty && _laterAt.first <= now) {
      final at = _laterAt.removeAt(0);
      switch (_laterWhat.removeAt(0)) {
        case _Later.showGo:
          done = false;
          armed = true;
          _pop(go, 1, at);
        case _Later.doneOut:
          _move(
            go,
            0,
            RouteTrackKind.tween,
            at,
            duration: _M.goOut,
            curve: _M.easeIn,
          );
          phase = RoutePhase.idle;
      }
    }
  }

  bool tapGo(double now) {
    if (phase != RoutePhase.idle || !armed) return false;
    goPress.retarget(1, RouteTrackKind.pulse, now);
    // Go: the pills merge, and the capsule they make grows into the first leg's card.
    phase = RoutePhase.open;
    armed = false;
    _laterAt.clear();
    _laterWhat.clear();
    shown = count - 1;
    active.retarget(shown.toDouble(), RouteTrackKind.jump, -1e9);
    _move(
      go,
      0,
      RouteTrackKind.tween,
      now,
      duration: _M.goOut,
      curve: _M.easeIn,
    );
    _move(
      merge,
      1,
      RouteTrackKind.tween,
      now,
      duration: _M.mergeTime,
      curve: _M.easeInOut,
    );
    _move(
      open,
      1,
      RouteTrackKind.spring,
      now,
      delay: _M.openDelay,
      stiffness: 200,
      damping: 22,
    );
    _play(shown, now, _M.playDelay + _M.openDelay);
    return true;
  }

  /// Opens leg [i]: the open card shrinks to a pill as this one grows into the card.
  bool select(int i, double now) {
    if (phase != RoutePhase.open || i == shown || i < 0 || i >= count)
      return false;
    shown = i;
    _move(
      active,
      i.toDouble(),
      RouteTrackKind.spring,
      now,
      stiffness: 190,
      damping: 20,
    );
    _play(i, now, _M.playDelay);
    return true;
  }

  void _play(int i, double now, double delay) {
    progress[i].retarget(0, RouteTrackKind.jump, -1e9);
    _move(
      progress[i],
      1,
      RouteTrackKind.tween,
      now,
      delay: delay,
      duration: _M.playTime,
    );
  }

  /// Next Step: the leg above, or the end. Returns 'select' / 'finish' / null.
  String? next(double now) {
    if (shown > 0) return select(shown - 1, now) ? 'select' : null;
    return finish(now) ? 'finish' : null;
  }

  /// The card folds back into the two pills; Done shows between them for a moment, then Go returns.
  bool finish(double now) {
    if (phase != RoutePhase.open) return false;
    phase = RoutePhase.closing;
    done = true;
    _move(open, 0, RouteTrackKind.spring, now, stiffness: 200, damping: 22);
    _move(
      merge,
      0,
      RouteTrackKind.tween,
      now,
      delay: _M.splitDelay,
      duration: _M.mergeTime,
      curve: _M.easeInOut,
    );
    _pop(go, 1, now, delay: _M.doneDelay);
    _laterAt
      ..clear()
      ..addAll([now + _M.doneOut, now + _M.closeTime]);
    _laterWhat
      ..clear()
      ..addAll([_Later.doneOut, _Later.showGo]);
    return true;
  }

  /// Replays the autoplay script from a reset up to loop time [t].
  void replay(double t) {
    reduced = false;
    reset(0);
    for (var step = 0; step <= count; step++) {
      final e = _M.goAt + step * _M.legTime;
      if (e > t) break;
      runDue(e);
      if (step == 0) {
        tapGo(e);
      } else if (step < count) {
        final leg = count - 1 - step;
        press[leg].retarget(1, RouteTrackKind.pulse, e);
        select(leg, e);
      } else {
        finish(e);
      }
    }
    runDue(t);
  }

  void copyFrom(RouteProgressCardModel o, double shift) {
    for (final (a, b) in [
      (go, o.go),
      (merge, o.merge),
      (open, o.open),
      (active, o.active),
      (goPress, o.goPress),
      (nextPress, o.nextPress),
    ]) {
      a.copyFrom(b, shift);
    }
    for (var i = 0; i < count; i++) {
      progress[i].copyFrom(o.progress[i], shift);
      press[i].copyFrom(o.press[i], shift);
    }
    phase = o.phase;
    shown = o.shown;
    armed = o.armed;
    done = o.done;
    _laterAt
      ..clear()
      ..addAll([for (final a in o._laterAt) a + shift]);
    _laterWhat
      ..clear()
      ..addAll(o._laterWhat);
  }

  /// Nothing moves after [now] (the drive card's road still runs while it is open).
  bool still(double now) {
    if (_laterAt.isNotEmpty) return false;
    if (go.end > now || merge.end > now || open.end > now || active.end > now)
      return false;
    if (goPress.end > now || nextPress.end > now) return false;
    for (var i = 0; i < count; i++) {
      if (progress[i].end > now || press[i].end > now) return false;
    }
    return true;
  }
}

/// One leg's panel: frame, corner radius, and 0 pill … 1 card.
class RoutePanel {
  Rect frame = Rect.zero;
  double radius = 0, expand = 0;
}

/// Where every leg's panel is, written into [out] (Swift's `routeProgressCardLayout`).
void routeProgressCardLayout(List<RoutePanel> out, double open, double active) {
  var y = _M.cardY - active * (_M.pillH + _M.gap);
  for (var i = 0; i < out.length; i++) {
    final away = (i - active).abs();
    // A little past 1 near the card, so the spring's overshoot does not squeeze it.
    final expand = clamp01((1 - away) * 1.1);
    final width = mix(
      mix(_M.nearW, _M.farW, clamp01(away - 1)),
      _M.cardW,
      expand,
    );
    final height = mix(_M.pillH, _M.cardH, expand);
    final top = y;
    y += height + _M.gap;
    final w = mix(_M.capsuleW, width, open);
    out[i]
      ..frame = Rect.fromLTWH(
        _M.width / 2 - w / 2,
        mix(_M.centerY - _M.capsuleH / 2, top, open),
        w,
        mix(_M.capsuleH, height, open),
      )
      ..radius = mix(
        _M.capsuleH / 2,
        mix(_M.pillH / 2, _M.cardRadius, expand),
        open,
      )
      ..expand = expand;
  }
}
