import 'dart:math' as math;

import 'package:flutter/animation.dart' show Cubic, Curve, Curves;

import '../../../shared/paint_kit.dart' show spring;

/// One mood: its name, its character, the character's colour, the panel behind it and the two colours
/// of the needle (top to bottom) and of the selected chip (left to right), as 0xRRGGBB.
class MoodCharacterDialMood {
  const MoodCharacterDialMood(
    this.name,
    this.figure,
    this.body,
    this.stage,
    this.from,
    this.to,
  );

  final String name;
  final MoodCharacterDialFigure figure;
  final int body, stage, from, to;

  static const samples = [
    MoodCharacterDialMood(
      'Joyful',
      MoodCharacterDialFigure.joyful,
      0x57c24a,
      0xd3ebb4,
      0x8fd96b,
      0xf5d34a,
    ),
    MoodCharacterDialMood(
      'Sleepy',
      MoodCharacterDialFigure.sleepy,
      0xf5b70f,
      0xefe2b4,
      0xf5c63c,
      0xf29ac0,
    ),
    MoodCharacterDialMood(
      'Recovery Mode',
      MoodCharacterDialFigure.recovery,
      0xf26a5e,
      0xcfd2c4,
      0xc9a8f0,
      0x9ed98a,
    ),
    MoodCharacterDialMood(
      'Satisfied',
      MoodCharacterDialFigure.satisfied,
      0x3fb5a8,
      0xcde6df,
      0x5fd0c0,
      0xf5d34a,
    ),
    MoodCharacterDialMood(
      'Foodie',
      MoodCharacterDialFigure.foodie,
      0xf5980f,
      0xf8d9a8,
      0xf5a53c,
      0xf26a5e,
    ),
    MoodCharacterDialMood(
      'Thoughtful',
      MoodCharacterDialFigure.thoughtful,
      0x5b8def,
      0xcfddf7,
      0x7fa8f5,
      0xb56bf0,
    ),
    MoodCharacterDialMood(
      'Nostalgic',
      MoodCharacterDialFigure.nostalgic,
      0xb265f0,
      0xe4d2f7,
      0xb56bf0,
      0xf08a7a,
    ),
    MoodCharacterDialMood(
      'Shopping',
      MoodCharacterDialFigure.shopping,
      0xff8fe0,
      0xf9d5fb,
      0xff8fe0,
      0xb56bf0,
    ),
    MoodCharacterDialMood(
      'Scroll Mode',
      MoodCharacterDialFigure.scrolling,
      0xf0434a,
      0xf8c3b0,
      0xf0434a,
      0xf5980f,
    ),
  ];
}

enum MoodCharacterDialFigure {
  joyful,
  sleepy,
  recovery,
  satisfied,
  foodie,
  thoughtful,
  nostalgic,
  shopping,
  scrolling,
}

/// Sizes and timings (Swift `Metrics`).
abstract final class MoodCharacterDialMetrics {
  static const design = 402.0, maxWidth = 430.0, height = 630.0;
  static const panel = 0x141b1c;
  static const cardH = 340.0, cardInset = 8.0, cardRadius = 32.0;
  static const figureStep = 340.0, figureRise = 125.0, breathTime = 4.0;
  static const titleY = 392.0;
  static const barsY = 494.0,
      barsH = 96.0,
      needleDrop = 6.0,
      barGap = 12.0,
      barsPerMood = 5.0;
  static const barsAside = 15;
  static const barLow = 10.0, barHigh = 84.0, bellWidth = 95.0;
  static const chipsY = 598.0,
      chipH = 48.0,
      chipPad = 22.0,
      chipGap = 12.0,
      chipFont = 15.0;
  static const stiffness = 220.0,
      dampingRatio = .74,
      glideTime = 1.1,
      coast = .2,
      band = .35,
      tapSlop = 6.0;
  static const landWithin = .03, fillIn = .2, fillOut = .12;
  static const loop = 8.0;
  static const script = [
    (1.0, 1, false),
    (2.4, 4, false),
    (4.1, 5, false),
    (5.4, 0, true),
  ];
  static const resumeAfter = 2.0, homeTime = 1.2;
}

typedef _K = MoodCharacterDialMetrics;

/// A number that jumps, eases or springs towards a target, sampled against the clock (Swift `Track`).
class MoodCharacterDialTrack {
  MoodCharacterDialTrack(double value) : _from = value, _to = value;

  double _from, _to, _speed = 0, _start = -1e9;
  int _kind = 0; // 0 jump, 1 tween, 2 spring
  double _duration = 0, _stiffness = 0;
  Curve _curve = Curves.linear;

  double get target => _to;

  double value(double now) {
    final t = now - _start;
    if (t <= 0) return _from;
    switch (_kind) {
      case 1:
        return t >= _duration
            ? _to
            : _from + (_to - _from) * _curve.transform(t / _duration);
      case 2:
        return spring(
          _from,
          _to,
          t,
          velocity: _speed,
          stiffness: _stiffness,
          damping: _K.dampingRatio,
        );
      default:
        return _to;
    }
  }

  double _velocity(double now) {
    if (_kind != 2 || now - _start <= 0) return 0;
    const h = 1e-4;
    return (value(now + h) - value(now - h)) / (2 * h);
  }

  /// Still on its way (a spring counts until its envelope is within 1e-4 of a mood).
  bool active(double now) {
    final t = now - _start;
    switch (_kind) {
      case 1:
        return t < _duration;
      case 2:
        return t <
            -math.log(
                  1e-4 /
                      math.max(1e-4, (_from - _to).abs() + _speed.abs() / 10),
                ) /
                (_K.dampingRatio * math.sqrt(_stiffness));
      default:
        return false;
    }
  }

  void set(double value) {
    _from = _to = value;
    _kind = 0;
    _speed = 0;
  }

  void tween(double now, double target, double duration, Curve curve) =>
      _retarget(now, target, 1, null)
        .._duration = duration
        .._curve = curve;

  void springTo(
    double now,
    double target,
    double stiffness, {
    double? velocity,
  }) => _retarget(now, target, 2, velocity).._stiffness = stiffness;

  MoodCharacterDialTrack _retarget(
    double now,
    double target,
    int kind,
    double? velocity,
  ) {
    final v = value(now);
    _speed = velocity ?? _velocity(now);
    _from = v;
    _to = target;
    _start = now;
    _kind = kind;
    return this;
  }
}

/// The dial (Swift `Motion` and the moves of `MoodCharacterDial`), on a clock in seconds.
class MoodCharacterDialModel {
  MoodCharacterDialModel(this.count, this.home);

  final int count, home;
  final pos = MoodCharacterDialTrack(0), fill = MoodCharacterDialTrack(1);
  int target = 0, filled = 0, ticked = 0;
  bool moving = false, dragging = false, dragged = false, felt = false;
  double dragFrom = 0, landed = -1e9;
  List<double> widths = const [], centres = const [];

  /// Set by [step] when a mood passed the needle under a finger.
  bool tick = false;

  /// Called with the index of the mood the dial is sent to.
  void Function(int index)? onSelect;

  static const glide = Cubic(.45, 0, .55, 1);

  void measure(List<double> textWidths) {
    widths = [for (final w in textWidths) w.ceilToDouble() + _K.chipPad * 2];
    final out = <double>[];
    var x = 0.0;
    for (final w in widths) {
      out.add(x + w / 2);
      x += w + _K.chipGap;
    }
    centres = out;
  }

  void reset() {
    target = filled = ticked = home;
    pos.set(home.toDouble());
    fill.set(1);
    moving = false;
    landed = -1e9;
  }

  /// The row's offset when the dial is at [p]: chip centres joined by straight lines.
  double offset(double p) {
    if (centres.length < 2) return centres.isEmpty ? 0 : centres.first;
    final i = p.floor().clamp(0, centres.length - 2);
    return centres[i] + (centres[i + 1] - centres[i]) * (p - i);
  }

  /// The inverse of [offset].
  double index(double x) {
    if (centres.length < 2) return 0;
    var i = 0;
    while (i < centres.length - 2 && x > centres[i + 1]) {
      i++;
    }
    return i + (x - centres[i]) / (centres[i + 1] - centres[i]);
  }

  /// Once a frame: ticks as moods pass the needle, and notices the landing.
  void step(double now) {
    final p = pos.value(now);
    final t = p.round().clamp(0, math.max(0, count - 1)).toInt();
    tick = false;
    if (t != ticked) {
      ticked = t;
      if (felt) tick = true;
    }
    if (moving && !dragging && (p - target).abs() < _K.landWithin) {
      moving = false;
      landed = now;
      filled = target;
      fill.tween(now, 1, _K.fillIn, Curves.linear);
    }
  }

  double banded(double p) {
    final last = (count - 1).toDouble();
    if (p < 0) return p * _K.band;
    if (p > last) return last + (p - last) * _K.band;
    return p;
  }

  /// Sends the dial to mood [i]: a spring softer the further it goes, or the script's glide home.
  void select(
    double now,
    int i, {
    double velocity = 0,
    bool glideHome = false,
    bool reduced = false,
  }) {
    if (count == 0) return;
    i = i.clamp(0, count - 1);
    final p = pos.value(now);
    final far = (i - p).abs();
    if (far > _K.landWithin) fill.tween(now, 0, _K.fillOut, Curves.linear);
    final changed = i != target;
    target = i;
    moving = true;
    if (reduced) {
      pos.set(i.toDouble());
    } else if (glideHome) {
      pos.tween(now, i.toDouble(), _K.glideTime, glide);
    } else {
      final k = _K.stiffness / math.pow(math.max(1.0, far), .75);
      pos.springTo(now, i.toDouble(), k, velocity: velocity);
    }
    if (changed) onSelect?.call(i);
  }

  // The finger.

  void touchDown(double now) {
    dragging = true;
    dragged = false;
    felt = true;
    final p = pos.value(now);
    pos.set(p);
    dragFrom = offset(p);
  }

  void touchMove(double now, double translation) {
    if (!dragged && translation.abs() <= _K.tapSlop) return;
    if (!dragged) {
      dragged = true;
      moving = true;
      fill.tween(now, 0, _K.fillOut, Curves.linear);
    }
    pos.set(banded(index(dragFrom - translation)));
  }

  /// [velocity] in points per second; [chip] the chip under a tap, if any.
  void touchUp(
    double now,
    double velocity,
    int? chip, {
    required bool reduced,
  }) {
    dragging = false;
    final p = pos.value(now);
    if (dragged) {
      final spacing = math.max(1.0, offset(p + .5) - offset(p - .5));
      final speed = -velocity / spacing;
      select(
        now,
        (p + speed * _K.coast).round(),
        velocity: speed,
        reduced: reduced,
      );
    } else if (chip != null) {
      select(now, chip, reduced: reduced);
    } else {
      select(now, p.round(), reduced: reduced);
    }
  }

  /// The chip under a point (x from the component's left edge, y from its top), if any.
  int? chipAt(double now, double x, double y, double width) {
    if ((y - _K.chipsY).abs() > _K.chipH / 2 + 8) return null;
    final rx = x - width / 2 + offset(pos.value(now));
    for (var i = 0; i < count; i++) {
      if ((rx - centres[i]).abs() <= (widths[i] + _K.chipGap) / 2) return i;
    }
    return null;
  }
}

/// The self-playing script (Swift `runLoop`): a step, a flick, a step and the long glide home, every 8 s;
/// after a touch it waits 2 s, goes home and starts over 1.2 s later.
class MoodCharacterDialScript {
  int _phase = 0; // 0 off, 1 waiting after a touch, 2 going home, 3 playing
  double _at = 0;
  int _step = 0;

  void start(double now) {
    _phase = 3;
    _at = now;
    _step = 0;
  }

  void stop() => _phase = 0;

  bool get running => _phase != 0;

  /// A touch began or ended: wait again.
  void touched(double now) {
    if (_phase == 0) return;
    _phase = 1;
    _at = now + _K.resumeAfter;
  }

  void advance(double now, MoodCharacterDialModel m) {
    if (_phase == 1 && now >= _at) {
      if (m.dragging) return;
      m.felt = false;
      m.select(_at, m.home);
      _phase = 2;
      _at += _K.homeTime;
    }
    if (_phase == 2 && now >= _at) start(_at);
    if (_phase != 3) return;
    while (true) {
      if (_step == _K.script.length) {
        if (now < _at + _K.loop) return;
        _at += _K.loop;
        _step = 0;
      }
      final (at, by, glide) = _K.script[_step];
      if (now < _at + at) return;
      m.select(_at + at, m.home + by, glideHome: glide);
      _step++;
    }
  }
}
