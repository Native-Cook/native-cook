import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// The landscape drawn on a card. Colours are 0xRRGGBB.
class CylinderMonthCarouselScene {
  const CylinderMonthCarouselScene({
    required this.sky,
    required this.haze,
    required this.sun,
    required this.far,
    required this.mid,
    required this.near,
    required this.tree,
    required this.pine,
    required this.sunX,
    required this.seed,
  });

  /// The sky, from the top of the card down to the horizon.
  final int sky, haze, sun;

  /// Three ranges of hills, from the furthest to the ground in front.
  final int far, mid, near;

  /// The round trees and the pines that stand on the middle range.
  final int tree, pine;

  /// Where the sun stands across the card, 0…1.
  final double sunX;

  /// Any number: it shapes the hills and places the trees.
  final double seed;
}

class CylinderMonthCarouselCard {
  const CylinderMonthCarouselCard({
    required this.title,
    required this.artist,
    required this.locked,
    required this.glow,
    required this.scene,
  });

  final String title, artist;

  /// A lock in the card's corner instead of a heart.
  final bool locked;

  /// The colour the card casts under the carousel, as 0xRRGGBB.
  final int glow;
  final CylinderMonthCarouselScene scene;

  static const samples = [
    CylinderMonthCarouselCard(
      title: 'Autumn Aura',
      artist: 'Mara Lindqvist',
      locked: true,
      glow: 0xb3261a,
      scene: CylinderMonthCarouselScene(
        sky: 0x3a3d42,
        haze: 0xb9a58c,
        sun: 0xf3d9a4,
        far: 0x5a4a44,
        mid: 0x8f2f1c,
        near: 0xc2691f,
        tree: 0xc8331b,
        pine: 0x1f2326,
        sunX: 0.7,
        seed: 0.4,
      ),
    ),
    CylinderMonthCarouselCard(
      title: 'Rust Valley',
      artist: 'Mara Lindqvist',
      locked: true,
      glow: 0xc2541d,
      scene: CylinderMonthCarouselScene(
        sky: 0x2b2f3a,
        haze: 0xe09a5a,
        sun: 0xffd9a0,
        far: 0x6b3a2e,
        mid: 0xa8431f,
        near: 0x3b2a25,
        tree: 0xe2582a,
        pine: 0x2a1d1a,
        sunX: 0.3,
        seed: 1.7,
      ),
    ),
    CylinderMonthCarouselCard(
      title: 'First Frost',
      artist: 'Mara Lindqvist',
      locked: false,
      glow: 0x6f8fa8,
      scene: CylinderMonthCarouselScene(
        sky: 0x5b6b7a,
        haze: 0xdfe6ea,
        sun: 0xffffff,
        far: 0x8394a3,
        mid: 0x51616f,
        near: 0xc9d3d9,
        tree: 0xa23a26,
        pine: 0x2b3a45,
        sunX: 0.55,
        seed: 2.9,
      ),
    ),
    CylinderMonthCarouselCard(
      title: 'Ember Lake',
      artist: 'Mara Lindqvist',
      locked: true,
      glow: 0xd2441c,
      scene: CylinderMonthCarouselScene(
        sky: 0x1c1e2a,
        haze: 0xe2552b,
        sun: 0xffb36b,
        far: 0x40222b,
        mid: 0x7a1f1f,
        near: 0x1a1416,
        tree: 0xf07a2a,
        pine: 0x120e10,
        sunX: 0.42,
        seed: 4.2,
      ),
    ),
    CylinderMonthCarouselCard(
      title: 'Cinder Ridge',
      artist: 'Mara Lindqvist',
      locked: false,
      glow: 0x8a3a22,
      scene: CylinderMonthCarouselScene(
        sky: 0x23252b,
        haze: 0x7a7f88,
        sun: 0xd8d2c4,
        far: 0x4a4d55,
        mid: 0x2e3036,
        near: 0x8a3a22,
        tree: 0xb8421f,
        pine: 0x16181c,
        sunX: 0.78,
        seed: 5.6,
      ),
    ),
    CylinderMonthCarouselCard(
      title: 'Maple Hollow',
      artist: 'Mara Lindqvist',
      locked: true,
      glow: 0xe07a1f,
      scene: CylinderMonthCarouselScene(
        sky: 0x40342f,
        haze: 0xf0c27a,
        sun: 0xfff0c0,
        far: 0xa05a2c,
        mid: 0xd1452a,
        near: 0x5a2a1c,
        tree: 0xf2a23a,
        pine: 0x3a1c14,
        sunX: 0.25,
        seed: 6.8,
      ),
    ),
    CylinderMonthCarouselCard(
      title: 'Amber Dusk',
      artist: 'Mara Lindqvist',
      locked: false,
      glow: 0xc8641f,
      scene: CylinderMonthCarouselScene(
        sky: 0x2a2440,
        haze: 0xf2a65a,
        sun: 0xffe1a8,
        far: 0x5a3a5a,
        mid: 0x8a3a3a,
        near: 0x2a1c26,
        tree: 0xf26a3a,
        pine: 0x1c1422,
        sunX: 0.62,
        seed: 8.1,
      ),
    ),
    CylinderMonthCarouselCard(
      title: 'Charcoal Pines',
      artist: 'Mara Lindqvist',
      locked: true,
      glow: 0x56606a,
      scene: CylinderMonthCarouselScene(
        sky: 0x15181c,
        haze: 0x56606a,
        sun: 0xc8d0d6,
        far: 0x2e353c,
        mid: 0x1d2227,
        near: 0x3a4148,
        tree: 0x7a2a1c,
        pine: 0x0e1114,
        sunX: 0.35,
        seed: 9.3,
      ),
    ),
  ];
}

/// Numbers of the Swift `Metrics`.
abstract final class CylinderMonthCarouselMetrics {
  static const double maxWidth = 430, height = 510;

  // The cards and the drum they stand on.
  static const double cardW = 225, cardH = 400, cardRadius = 28, radius = 210;

  /// Degrees between two cards.
  static const double turn = 56;
  static const double eye = 800;

  /// How dark a card one place from the front is.
  static const double shade = 0.4;
  static const double captionRise = 8;

  // The ticks, the month and the glow.
  static const double ticksY = 436, tickGap = 18;

  /// How many places from the front the ticks start to bunch.
  static const double tickBunch = 4.5, handOver = 0.15;
  static const double monthY = 482, glowY = 448, glowW = 200, glowH = 62;

  // Turning.
  /// Points of drag that turn the drum by one card.
  static const double dragStep = 205;

  /// Seconds of the finger's speed the drum coasts for.
  static const double coast = 0.2;
  static const double stiffness = 180, dampingRatio = 0.63, spinTime = 1.2;
  static const double band = 0.35, tapSlop = 6;

  /// The drum has landed once it is this close (in cards) to its target.
  static const double landWithin = 0.03;
  static const double captionIn = 0.25, captionOut = 0.12;

  // autoPlay (seconds): when each turn starts, and how many cards from the resting one it goes to.
  static const double loop = 8;
  static const script = <(double, int, bool)>[
    (1.0, 1, false),
    (2.3, 4, false),
    (4.1, 5, false),
    (5.3, 0, true),
  ];

  /// After a touch the loop waits this long, then takes [homeTime] to return to the resting card.
  static const double resumeAfter = 2, homeTime = 1.2;
}

typedef _K = CylinderMonthCarouselMetrics;

/// Ease-in-out that runs a little past the end and comes back.
const cylinderMonthCarouselSpin = Cubic(0.5, 0, 0.3, 1.1);

enum CylinderMonthCarouselKind { jump, tween, spring }

/// A number that jumps, eases or springs towards a target (Swift's private `Track`).
class CylinderMonthCarouselTrack {
  CylinderMonthCarouselTrack(double value) : from = value, to = value;

  double from, to, speed = 0, start = -1e9, duration = 0, stiffness = 1;
  CylinderMonthCarouselKind kind = CylinderMonthCarouselKind.jump;
  Curve curve = Curves.linear;

  double value(double now) {
    final t = now - start;
    if (kind == CylinderMonthCarouselKind.jump) return t >= 0 ? to : from;
    if (t <= 0) return from;
    switch (kind) {
      case CylinderMonthCarouselKind.jump:
        return to;
      case CylinderMonthCarouselKind.tween:
        return t >= duration
            ? to
            : from + (to - from) * curve.transform(t / duration);
      case CylinderMonthCarouselKind.spring:
        if (t > settle) return to;
        return spring(
          from,
          to,
          t,
          velocity: speed,
          stiffness: stiffness,
          damping: _K.dampingRatio,
        );
    }
  }

  double get settle => springSettleTime(
    stiffness: stiffness,
    damping: _K.dampingRatio,
    epsilon: 1e-5,
  );

  double velocity(double now) {
    final t = now - start;
    if (t <= 0 || kind != CylinderMonthCarouselKind.spring) return 0;
    const h = 1e-4;
    final back = math.min(h, t);
    return (value(now + h) - value(now - back)) / (h + back);
  }

  void set(double v) {
    from = to = v;
    kind = CylinderMonthCarouselKind.jump;
    start = -1e9;
    speed = 0;
  }

  void tween(double target, double seconds, Curve c, double now) {
    from = value(now);
    speed = 0;
    to = target;
    start = now;
    duration = seconds;
    curve = c;
    kind = CylinderMonthCarouselKind.tween;
  }

  void springTo(double target, double k, double now, {double? velocity}) {
    final v = value(now);
    speed = velocity ?? this.velocity(now);
    from = v;
    to = target;
    start = now;
    stiffness = k;
    kind = CylinderMonthCarouselKind.spring;
  }

  bool moving(double now) {
    final t = now - start;
    return switch (kind) {
      CylinderMonthCarouselKind.jump => false,
      CylinderMonthCarouselKind.tween => t < duration,
      CylinderMonthCarouselKind.spring => t <= settle,
    };
  }
}

/// The drum's state, stepped once a frame like the Swift `Motion` class.
class CylinderMonthCarouselModel {
  CylinderMonthCarouselModel(this.count, this.home) {
    reset();
  }

  final int count, home;

  /// The drum's position as a card index; whole numbers are the snap points.
  final pos = CylinderMonthCarouselTrack(0);

  /// The front card's title and artist: 0 hidden … 1 shown.
  final caption = CylinderMonthCarouselTrack(1);
  int target = 0, captioned = 0, ticked = 0;
  bool moving = false, dragging = false, dragged = false;

  /// The turns come from a finger, so they tick; the script's do not.
  bool felt = false;
  double dragFrom = 0;

  void reset() {
    target = captioned = ticked = home;
    pos.set(home.toDouble());
    caption.set(1);
    moving = dragging = dragged = felt = false;
  }

  /// Runs once a frame: returns true when a card passes the front (a haptic tick if [felt]), and
  /// notices the landing.
  bool step(double now) {
    final p = pos.value(now);
    final tick = math.min(math.max(p.round(), 0), math.max(0, count - 1));
    var ticks = false;
    if (tick != ticked) {
      ticked = tick;
      ticks = felt;
    }
    if (moving && !dragging && (p - target).abs() < _K.landWithin) {
      moving = false;
      captioned = target;
      caption.tween(1, _K.captionIn, easeOutStrong, now);
    }
    return ticks;
  }

  /// Sends the drum to card [index]: on a spring that is softer the further it has to turn, or, for the
  /// script's long way home, on an ease-in-out spin that overshoots a little. True when the target changed.
  bool select(
    int index,
    double now, {
    double velocity = 0,
    bool spin = false,
    bool reduced = false,
  }) {
    if (count == 0) return false;
    index = math.min(math.max(index, 0), count - 1);
    final far = (index - pos.value(now)).abs();
    if (far > _K.landWithin)
      caption.tween(0, _K.captionOut, Curves.linear, now);
    final changed = index != target;
    target = index;
    moving = true;
    if (reduced) {
      pos.set(index.toDouble());
    } else if (spin) {
      pos.tween(index.toDouble(), _K.spinTime, cylinderMonthCarouselSpin, now);
    } else {
      final k = _K.stiffness / math.pow(math.max(1.0, far), .75);
      pos.springTo(index.toDouble(), k, now, velocity: velocity);
    }
    return changed;
  }

  /// Past either end the drum follows the finger at a third of its speed.
  double banded(double p) {
    final last = (count - 1).toDouble();
    if (p < 0) return p * _K.band;
    if (p > last) return last + (p - last) * _K.band;
    return p;
  }

  bool animating(double now) =>
      moving || pos.moving(now) || caption.moving(now);

  void copyFrom(CylinderMonthCarouselModel o, double shift) {
    void track(CylinderMonthCarouselTrack a, CylinderMonthCarouselTrack b) {
      a
        ..from = b.from
        ..to = b.to
        ..speed = b.speed
        ..start = b.start + shift
        ..duration = b.duration
        ..stiffness = b.stiffness
        ..kind = b.kind
        ..curve = b.curve;
    }

    track(pos, o.pos);
    track(caption, o.caption);
    target = o.target;
    captioned = o.captioned;
    ticked = o.ticked;
    moving = o.moving;
  }
}

/// The film: a fresh model stepped at 60 Hz from t = 0, the script's turns made at their own times.
/// Stepping on, it is kept between calls while time only grows.
class CylinderMonthCarouselFilm {
  CylinderMonthCarouselFilm(int count, int home)
    : model = CylinderMonthCarouselModel(count, home);

  final CylinderMonthCarouselModel model;
  int _frame = -1, _event = 0;
  double _last = -1;

  void at(double t) {
    final target = (t * 60).floor();
    if (t < _last) {
      model.reset();
      _frame = -1;
      _event = 0;
    }
    while (_frame < target) {
      _frame++;
      _advance(_frame / 60);
    }
    _advance(t);
    _last = t;
  }

  void _advance(double time) {
    while (_event < _K.script.length && _K.script[_event].$1 <= time) {
      final (at, by, spin) = _K.script[_event];
      model.step(at);
      model.select(model.home + by, at, spin: spin);
      _event++;
    }
    model.step(time);
  }
}
