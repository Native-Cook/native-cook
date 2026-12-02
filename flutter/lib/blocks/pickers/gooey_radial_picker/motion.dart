import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart' show Offset;

const _tau = 2 * math.pi;

/// The moods the picker offers, clockwise from 12 o'clock, each a small drawn face.
enum GooeyRadialPickerMood {
  happy,
  joyful,
  calm,
  playful,
  surprised,
  unsure,
  sad,
  sleepy,
}

extension GooeyRadialPickerMoodName on GooeyRadialPickerMood {
  String get title => '${name[0].toUpperCase()}${name.substring(1)}';
}

/// Swift's Metrics enum.
abstract final class GooeyRadialPickerMetrics {
  static const size = 344.0, bleed = 44.0;
  static const disc = 80.0, dot = 35.0, ring = 123.0, reach = 4.0;
  static const large = 40.0, small = 14.5;
  static const marker = 13.0, markerLine = 7.0, deadZone = 28.0;

  static const tick = 1.0 / 240, longestFrame = .25;
  static const joinK = 260.0, joinC = 13.0;
  static const partK = 300.0, partC = 26.0;
  static const popK = 300.0, popC = 19.0;
  static const shrinkK = 900.0, shrinkC = 60.0;
  static const wobbleK = 400.0, wobbleC = 16.0;
  static const knock = 60.0, popAfter = .22, leadTime = .03, lagTime = .08;

  static const loop = 8.0, sweepTime = .8, stepTime = .6, resumeAfter = 2.0;

  /// autoPlay's moves: when each starts, how much of a turn it covers, how long it takes.
  static const scriptAt = [1.0, 2.7, 4.1, 5.5];
  static const scriptTurn = [.5, .125, .125, .25];
  static const scriptTime = [sweepTime, stepTime, stepTime, sweepTime];
}

typedef _K = GooeyRadialPickerMetrics;

double gooeyRadialPickerInOut(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

/// Everything that moves, stepped in small fixed steps from the frame loop (Swift's GooeyRadialPickerSim).
class GooeyRadialPickerSim {
  GooeyRadialPickerSim(this.count, this.rest)
    : pull = Float64List(count),
      _speed = Float64List(count) {
    reset();
  }

  final int count, rest;

  // The frame.
  final Float64List pull;
  int shown = 0;
  double face = 1, bump = 0;
  double leadX = 0, leadY = 0, lagX = 0, lagY = 0;

  /// The option the marker is nearest to.
  int hot = 0;

  double _theta = 0, _from = 0, _to = 0, _elapsed = 0, _duration = 0;
  final Float64List _speed;
  double _faceSpeed = 0, _faceTarget = 1, _bumpSpeed = 0, _calm = 0;
  Offset? _finger;

  double get _step => _tau / math.max(count, 1);
  double angle(int index) => index * _step - math.pi / 2;

  void reset() {
    hot = rest;
    _theta = angle(rest);
    _duration = 0;
    _finger = null;
    for (var i = 0; i < count; i++) {
      _speed[i] = 0;
      pull[i] = i == rest ? 1 : 0;
    }
    _calm = 0;
    settle();
  }

  /// The marker's angle becomes exactly the resting option's, without the turns the loop added up.
  void home() {
    if (_duration != 0 || _finger != null || hot != rest) return;
    _theta = angle(rest);
  }

  void travelBy(int sectors, double duration) {
    if (count == 0) return;
    _finger = null;
    final base = _duration > 0 ? _to : _theta;
    _from = _theta;
    _to =
        ((base + math.pi / 2) / _step).roundToDouble() * _step -
        math.pi / 2 +
        sectors * _step;
    _elapsed = 0;
    _duration = duration;
  }

  void travelTo(int index, double duration) {
    var sectors = (index - hot).remainder(count);
    if (sectors > count ~/ 2) sectors -= count;
    if (sectors < -(count ~/ 2)) sectors += count;
    travelBy(sectors, duration);
  }

  /// A finger at [p], measured from the middle of the picker.
  void point(Offset p) {
    _duration = 0;
    _finger = p;
    if (p.distance > _K.deadZone) _theta = math.atan2(p.dy, p.dx);
  }

  void release() {
    _finger = null;
    _theta = angle(hot);
  }

  /// One frame of [passed] seconds; under reduced motion every change is a jump.
  void advance(double passed, {bool still = false}) {
    if (count == 0) return;
    passed = math.min(passed, _K.longestFrame);
    if (passed > 0) {
      final steps = math.max(1, (passed / _K.tick).ceil());
      for (var i = 0; i < steps; i++) {
        _move(passed / steps);
      }
    }
    if (still) settle();
  }

  bool get resting {
    if (_duration > 0 || _faceTarget < .5) return false;
    if (_faceSpeed.abs() > 1e-4 ||
        (1 - face).abs() > 1e-4 ||
        _bumpSpeed.abs() > 1e-3 ||
        bump.abs() > 1e-4) {
      return false;
    }
    for (var i = 0; i < count; i++) {
      if (_speed[i].abs() > 1e-4 || (pull[i] - (i == hot ? 1 : 0)).abs() > 1e-4)
        return false;
    }
    final (gx, gy) = _goal;
    return (leadX - gx).abs() +
            (leadY - gy).abs() +
            (lagX - gx).abs() +
            (lagY - gy).abs() <
        1e-3;
  }

  int _sector(double theta) {
    final n = ((theta + math.pi / 2) / _step).round();
    return (n % count + count) % count;
  }

  (double, double) get _goal {
    final f = _finger;
    if (f != null) return (f.dx, f.dy);
    return (math.cos(_theta) * _K.ring, math.sin(_theta) * _K.ring + _K.dot);
  }

  void _move(double h) {
    if (_duration > 0) {
      _elapsed += h;
      final t = math.min(1.0, _elapsed / _duration);
      _theta = _from + (_to - _from) * gooeyRadialPickerInOut(t);
      if (t >= 1) _duration = 0;
    }
    final nearest = _sector(_theta);
    if (nearest != hot) {
      hot = nearest;
      _calm = 0;
      _faceTarget = 0;
      _bumpSpeed += _K.knock;
    }
    _calm += h;
    if (_faceTarget == 0 && _calm >= _K.popAfter) {
      shown = hot;
      _faceTarget = 1;
    }
    for (var i = 0; i < count; i++) {
      final join = i == hot;
      final k = join ? _K.joinK : _K.partK, c = join ? _K.joinC : _K.partC;
      _speed[i] += (k * ((join ? 1 : 0) - pull[i]) - c * _speed[i]) * h;
      pull[i] += _speed[i] * h;
    }
    final popping = _faceTarget > .5;
    final fk = popping ? _K.popK : _K.shrinkK,
        fc = popping ? _K.popC : _K.shrinkC;
    _faceSpeed += (fk * (_faceTarget - face) - fc * _faceSpeed) * h;
    face += _faceSpeed * h;
    _bumpSpeed += (-_K.wobbleK * bump - _K.wobbleC * _bumpSpeed) * h;
    bump += _bumpSpeed * h;

    final (gx, gy) = _goal;
    final near = 1 - math.exp(-h / _K.leadTime),
        far = 1 - math.exp(-h / _K.lagTime);
    leadX += (gx - leadX) * near;
    leadY += (gy - leadY) * near;
    lagX += (leadX - lagX) * far;
    lagY += (leadY - lagY) * far;
  }

  void settle() {
    for (var i = 0; i < count; i++) {
      pull[i] = i == hot ? 1 : 0;
      _speed[i] = 0;
    }
    shown = hot;
    face = 1;
    _faceSpeed = 0;
    _faceTarget = 1;
    bump = 0;
    _bumpSpeed = 0;
    final (gx, gy) = _goal;
    leadX = lagX = gx;
    leadY = lagY = gy;
  }
}

/// The script a finger would follow: half a turn against the clock, two single steps, and the rest of the turn
/// back to where the loop started. [fire] the moves whose start lies in (before, after].
class GooeyRadialPickerFilm {
  int _gone = 0;

  void fire(GooeyRadialPickerSim sim, double before, double after) {
    for (var n = 0; n < _K.scriptAt.length; n++) {
      final at = _K.scriptAt[n];
      if (!(before < at && at <= after)) continue;
      if (n == 0) _gone = 0;
      final count = sim.count;
      final last = n == _K.scriptAt.length - 1;
      final sectors = last
          ? (count - _gone % count) % count
          : math.max(1, (_K.scriptTurn[n] * count).round());
      _gone += sectors;
      if (sectors > 0) sim.travelBy(-sectors, _K.scriptTime[n]);
    }
  }

  /// A fresh simulation played at 60 Hz from the loop's start up to [t]: the previewTime frame.
  static void replay(GooeyRadialPickerSim sim, double t) {
    sim.reset();
    final film = GooeyRadialPickerFilm();
    var at = 0.0;
    final frames = (t * 60).floor();
    for (var i = 1; i <= frames; i++) {
      final next = i / 60;
      film.fire(sim, at, next);
      sim.advance(next - at);
      at = next;
    }
    if (t > at) {
      film.fire(sim, at, t);
      sim.advance(t - at);
    }
  }
}
