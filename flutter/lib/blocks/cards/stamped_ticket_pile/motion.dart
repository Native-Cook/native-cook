import 'dart:math' as math;

/// The numbers of the Swift block.
abstract final class StpMetrics {
  static const width = 350.0, height = 460.0;
  static const ticketWidth = 196.0,
      ticketHeight = 280.0,
      ticketRadius = 18.0,
      notch = 20.0;

  /// Where the tickets lie, the top of the pile first: offset from the middle, and turn in degrees.
  static const slots = [
    [34.0, 66.0, -9.0],
    [-44.0, 24.0, 8.0],
    [40.0, -34.0, 16.0],
    [-40.0, -60.0, -15.0],
  ];
  static const shadowOpacity = .16, shadowRadius = 9.0, shadowY = 6.0;
  static const liftShadowOpacity = .2,
      liftShadowRadius = 18.0,
      liftShadowY = 16.0;

  static const left = 20.0,
      chipTop = 24.0,
      chipHeight = 18.0,
      chipPad = 7.0,
      chipRadius = 6.0;
  static const titleTop = 50.0,
      stripLeft = 16.0,
      stripHeight = 30.0,
      stripStep = 27.0,
      stripPad = 9.0;
  static const stripRadius = 7.0, stripTilt = -2.0, placeGap = 12.0;

  static const stampBox = 100.0,
      stampStroke = 2.2,
      stampHairline = .9,
      stampDash = 2.2;
  static const arcRadius = 28.5, arcStep = 14.0;
  static const triangle = [50.0, 6.0, 96.0, 86.0, 4.0, 86.0];
  static const triangleInner = [50.0, 20.0, 84.0, 79.0, 16.0, 79.0];

  static const mass = 1.0, stiffness = 210.0, damping = 19.0;
  static const outTime = .34,
      sideX = 330.0,
      sideY = -26.0,
      sideTurn = 16.0,
      liftScale = .05;
  static const shiftDelay = .1, fadeTime = .25;
  static const dropStagger = .07,
      dropTime = .5,
      dropY = 760.0,
      dropDrift = 30.0,
      dropTurn = 24.0;
  static const dealGap = .65,
      dealY = 640.0,
      dealDrift = 46.0,
      dealTurn = 28.0,
      dealScale = .08;
  static const stampAfter = .44, dealTime = 2.9;
  static const slam = .14,
      stampScale = 1.6,
      inkIn = .07,
      inkFresh = .96,
      inkDry = .8,
      inkDryRate = 8.0;
  static const shake = 1.8,
      shakeDecay = 16.0,
      shakeRate = 46.0,
      dip = .02,
      dipDecay = 20.0;
  static const firstAt = .8,
      shuffleGap = .8,
      dropAt = 4.2,
      dealAt = 5.0,
      loop = 8.6;
  static const userHold = 2.0, entranceAt = .2;
}

typedef _K = StpMetrics;

double _clamp01(double t) => math.min(1, math.max(0, t));
double _smooth(double t) {
  final p = _clamp01(t);
  return p * p * (3 - 2 * p);
}

/// A spring let go at 0 and settling at 1, [t] seconds on, with a small overshoot.
double stpSpring(double t) {
  const decay = _K.damping / (2 * _K.mass);
  final omega = math.sqrt(_K.stiffness / _K.mass - decay * decay);
  return 1 -
      math.exp(-decay * t) *
          (math.cos(omega * t) + decay / omega * math.sin(omega * t));
}

/// A ticket's place: offset from the middle of the pile, turn in degrees, scale, opacity, lift and stack order.
class StpPose {
  double x = 0, y = 0, turn = 0, scale = 1, opacity = 1, lift = 0, z = 0;

  void slot(int slot, int count) {
    final p = _K.slots[slot];
    x = p[0];
    y = p[1];
    turn = p[2];
    scale = 1;
    opacity = 1;
    lift = 0;
    z = (count - slot).toDouble();
  }

  void copyFrom(StpPose o) {
    x = o.x;
    y = o.y;
    turn = o.turn;
    scale = o.scale;
    opacity = o.opacity;
    lift = o.lift;
    z = o.z;
  }

  /// This pose moved [p] of the way to [b] (opacity 1 and lift 0, as Swift's `mixed`).
  void mix(StpPose a, StpPose b, double p, double z) {
    x = a.x + (b.x - a.x) * p;
    y = a.y + (b.y - a.y) * p;
    turn = a.turn + (b.turn - a.turn) * p;
    scale = a.scale + (b.scale - a.scale) * p;
    opacity = 1;
    lift = 0;
    this.z = z;
  }
}

enum _Kind { rest, settle, tuck, drop, deal, fade }

/// Where every ticket is, and where it is going: the Swift simulation, stepped by the caller.
class StpSimulation {
  double time = 0, clock = 0, hold = 0, busyUntil = 0;
  bool looping = false;
  int step = 0, shuffles = 0;

  var slot = <int>[];
  var _kind = <_Kind>[];
  var _start = <double>[];
  var _from = <StpPose>[];
  var _side = <double>[];
  var stampAt = <double>[];
  final _home = StpPose(), _out = StpPose(), _below = StpPose();

  int get count => slot.length;

  void reset(int count, bool looping) {
    this.looping = looping;
    time = 0;
    clock = 0;
    step = 0;
    hold = 0;
    busyUntil = 0;
    shuffles = 0;
    slot = List.generate(count, (i) => i);
    _kind = List.filled(count, _Kind.rest);
    _start = List.filled(count, 0.0);
    _from = List.generate(count, (i) => StpPose()..slot(i, count));
    _side = List.filled(count, 1.0);
    stampAt = List.filled(count, -100.0);
  }

  void advance(double dt) {
    dt = math.min(dt, .064);
    if (dt <= 0) return;
    time += dt;
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) {
        clock = 0;
        step = 0;
      }
    } else if (looping) {
      clock += dt;
      if (clock >= _K.loop) {
        clock -= _K.loop;
        step = 0;
      }
      while (step < count + 2) {
        final at = step < count
            ? _K.firstAt + step * _K.shuffleGap
            : step == count
            ? _K.dropAt
            : _K.dealAt;
        if (clock < at) break;
        final now = time - (clock - at);
        if (step < count) {
          shuffle(now, false);
        } else if (step == count) {
          drop(now);
        } else {
          deal(now);
        }
        step++;
      }
    }
  }

  /// The top ticket leaves by the side and comes back under the pile; the others move up a place.
  void shuffle(double now, bool reduced) {
    for (var i = 0; i < count; i++) {
      _poseAt(i, now, _from[i]);
      if (slot[i] == 0) {
        slot[i] = count - 1;
        _kind[i] = reduced ? _Kind.fade : _Kind.tuck;
        _start[i] = now;
        _side[i] = shuffles.isEven ? 1 : -1;
      } else {
        slot[i]--;
        _kind[i] = reduced ? _Kind.rest : _Kind.settle;
        _start[i] = now + _K.shiftDelay;
      }
    }
    shuffles++;
  }

  /// The tickets fall out of the bottom, the top one first.
  void drop(double now) {
    for (var i = 0; i < count; i++) {
      _poseAt(i, now, _from[i]);
      _kind[i] = _Kind.drop;
      _start[i] = now + slot[i] * _K.dropStagger;
      _side[i] = slot[i].isEven ? 1 : -1;
    }
    busyUntil = now + _K.dealAt - _K.dropAt + _K.dealTime;
  }

  /// The tickets fly in from below, the bottom one first, and each is stamped as it lands.
  void deal(double now) {
    for (var i = 0; i < count; i++) {
      _kind[i] = _Kind.deal;
      _start[i] = now + (count - 1 - slot[i]) * _K.dealGap;
      _side[i] = slot[i].isEven ? 1 : -1;
      stampAt[i] = _start[i] + _K.stampAfter;
    }
    busyUntil = math.max(busyUntil, now + _K.dealTime);
  }

  /// Ticket [i] now, with the stamp's blow shaking it.
  void pose(int i, StpPose out) {
    _poseAt(i, time, out);
    final since = time - stampAt[i] - _K.slam;
    if (since > 0) {
      out
        ..turn +=
            _K.shake *
            math.exp(-_K.shakeDecay * since) *
            math.sin(_K.shakeRate * since)
        ..scale *= 1 - _K.dip * math.exp(-_K.dipDecay * since);
    }
  }

  void _poseAt(int i, double now, StpPose out) {
    final home = _home..slot(slot[i], count);
    final t = now - _start[i];
    final side = _side[i];
    switch (_kind[i]) {
      case _Kind.rest:
        out.copyFrom(home);
      case _Kind.settle:
        out.mix(_from[i], home, t > 0 ? stpSpring(t) : 0, home.z);
      case _Kind.tuck:
        final o = _out
          ..copyFrom(_from[i])
          ..x += side * _K.sideX
          ..y += _K.sideY
          ..turn += side * _K.sideTurn
          ..scale += _K.liftScale;
        if (t < _K.outTime) {
          final p = _smooth(t / _K.outTime);
          out
            ..mix(_from[i], o, p, count + 1.0)
            ..lift = math.sin(math.pi * p);
        } else {
          out.mix(o, home, stpSpring(t - _K.outTime), home.z);
        }
      case _Kind.drop:
        final p = _clamp01(t / _K.dropTime);
        out
          ..copyFrom(_from[i])
          ..x += side * _K.dropDrift * p * p
          ..y += _K.dropY * p * p
          ..turn += side * _K.dropTurn * p * p
          ..opacity = 1 - _smooth((p - .6) / .4);
      case _Kind.deal:
        final below = _below
          ..copyFrom(home)
          ..x += side * _K.dealDrift
          ..y += _K.dealY
          ..turn += side * _K.dealTurn
          ..scale += _K.dealScale
          ..opacity = 0;
        if (t <= 0) {
          out.copyFrom(below);
        } else {
          final p = stpSpring(t);
          out
            ..mix(below, home, p, home.z)
            ..lift = _clamp01(1 - p);
        }
      case _Kind.fade:
        out
          ..copyFrom(home)
          ..opacity = _smooth(t / _K.fadeTime);
    }
  }
}

/// The stamp [since] seconds after it starts coming down: it shrinks onto the paper as its ink
/// appears, then the ink dries a little. Writes (scale, opacity) into [out].
void stpStampLook(double since, List<double> out) {
  if (since <= 0) {
    out[0] = _K.stampScale;
    out[1] = 0;
  } else if (since < _K.slam) {
    final p = since / _K.slam;
    out[0] = _K.stampScale - (_K.stampScale - 1) * p * p;
    out[1] = _K.inkFresh * _clamp01(since / _K.inkIn);
  } else {
    out[0] = 1;
    out[1] =
        _K.inkDry +
        (_K.inkFresh - _K.inkDry) *
            math.exp(-_K.inkDryRate * (since - _K.slam));
  }
}
