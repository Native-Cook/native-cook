import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// One of the shop's pieces: a sneaker, a scent or a piece of jewellery, with its Unsplash photo.
class LiquidSearchMorphPiece {
  const LiquidSearchMorphPiece(
    this.id,
    this.name,
    this.kind,
    this.price,
    this.photo,
  );
  final String id, name, kind, price, photo;
}

abstract final class LiquidSearchMorphCatalog {
  static const pieces = [
    LiquidSearchMorphPiece(
      'fairline',
      'Fairline Duo',
      'Runner',
      '€168',
      '1560769629-975ec94e6a86',
    ),
    LiquidSearchMorphPiece(
      'bordeaux',
      'Bordeaux Garnet',
      'Ring',
      '€212',
      '1735212214451-a8f43a015309',
    ),
    LiquidSearchMorphPiece(
      'stairway',
      'Stairway Hoops',
      'Earrings',
      '€86',
      '1751552147823-e2a844bce504',
    ),
    LiquidSearchMorphPiece(
      'airlace',
      'Airlace Chain',
      'Necklace',
      '€74',
      '1751552147774-c374ae8e9910',
    ),
    LiquidSearchMorphPiece(
      'dune',
      'Dune Slip Low',
      'Slip-on',
      '€148',
      '1603808033192-082d6919d3e1',
    ),
    LiquidSearchMorphPiece(
      'paired',
      'Paired Crimson 4',
      'Court',
      '€189',
      '1605523741177-cd660595c2cf',
    ),
    LiquidSearchMorphPiece(
      'daisy',
      'Daisy Cluster',
      'Ring',
      '€164',
      '1751551683594-ab054a031696',
    ),
    LiquidSearchMorphPiece(
      'rose',
      'Rose Braid',
      'Bangle',
      '€128',
      '1735905131335-a921150a017d',
    ),
    LiquidSearchMorphPiece(
      'gilded',
      'Gilded Air Extrait',
      'Extrait · 30 ml',
      '€138',
      '1622618991746-fe6004db3a47',
    ),
    LiquidSearchMorphPiece(
      'cabinet',
      'Cabinet Brooch',
      'Brooch',
      '€236',
      '1615957579676-d1db3be6effe',
    ),
    LiquidSearchMorphPiece(
      'amber',
      'Amber Heirloom',
      'Eau de parfum · 75 ml',
      '€118',
      '1535683577427-740aaac4ec25',
    ),
    LiquidSearchMorphPiece(
      'satin',
      'Satin Petal',
      'Eau de parfum · 50 ml',
      '€104',
      '1543422655-ac1c6ca993ed',
    ),
  ];

  static const recent = [
    'runner',
    'amber',
    'court',
    'ring',
    'extrait',
    'parfum',
  ];

  static const popular = [
    'Fairline Duo',
    'Gilded Air Extrait',
    'Daisy Cluster',
    'Satin Petal',
  ];

  /// The pieces whose name or kind holds the query, in the shop's order.
  static List<int> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return [
      for (var i = 0; i < pieces.length; i++)
        if (pieces[i].name.toLowerCase().contains(q) ||
            pieces[i].kind.toLowerCase().contains(q))
          i,
    ];
  }
}

/// Colours, layout (pt) and timings of the Swift `LiquidSearchMorphMetrics`.
abstract final class LiquidSearchMorphMetrics {
  static final paper = rgb(0xf3f0ea);
  static final ink = rgb(0x17150f);
  static final muted = rgb(0x8b8579);
  static final cream = rgb(0xf6f1e7);
  static final card = rgb(0xffffff);
  static final sand = rgb(0xe5dfd4);
  static final chipPressed = rgb(0xebe6dc);

  static const side = 20.0;
  static const titleTop = 58.0;
  static const pillTop = 156.0;
  static const pillWidth = 214.0;
  static const pillHeight = 46.0;
  static const barHeight = 50.0;
  static const cancelWidth = 74.0;
  static const heroTop = 222.0;
  static const heroHeight = 238.0;
  static const gridGap = 12.0;
  static const rowGap = 20.0;
  static const tilePhoto = 196.0;
  static const tileHeight = 250.0;
  static const iconInset = LiquidSearchMorphInk.iconInset;

  static const openDuration = .76;
  static const closeDuration = .64;
  static const homeSink = .06;
  static const frost = 7.0;
  static const chipStagger = .045;
  static const tileStagger = .04;

  /// Reanimated's `withSpring({ duration, dampingRatio })` springs of the sheet.
  static final pop = LiquidSearchMorphSpring(.42, .62);
  static final flow = LiquidSearchMorphSpring(.52, .82);

  // autoPlay (s): open, type, read the results, close, rest.
  static const loop = 8.6;
  static const openAt = .8;
  static const typeAt = 1.95;
  static const key = .36;
  static const closeAt = 5.9;
  static const press = .16;
  static const resumeAfter = 4.0;
}

typedef _I = LiquidSearchMorphInk;

/// The pill's ink: each edge's (start, length) share of the morph, the drops and the goo.
abstract final class LiquidSearchMorphInk {
  static const top = (0.0, .8);
  static const bottom = (.14, .86);
  static const left = (.1, .8);
  static const right = (0.0, .75);
  static const rest = (.07, .83);
  static const narrowing = .4;
  static const drop = (.3, .7);
  static const tail = (.44, .56);
  static const dropRadius = 17.0;
  static const tailRadius = 8.0;
  static const iconInset = 25.0;
  static const gooBlur = 9.0;
  static const gooGain = 22.0;
  static const gooCut = 10.0;
  static const pressInset = 3.0;
}

/// The pill's edges and its two drops at one point of the morph.
class LiquidSearchMorphShape {
  double left = 0, top = 0, right = 0, bottom = 0;
  double dropX = 0, dropY = 0, tailX = 0, tailY = 0;

  static double _easeInOut(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

  static double _edge(double t, (double, double) share, bool still) {
    if (still) return t < .5 ? 0 : 1;
    return _easeInOut(clamp01((t - share.$1) / share.$2));
  }

  static double _mix(double a, double b, double k) => a + (b - a) * k;

  /// The shape at [t] of the morph from [closed] (0) to [open] (1).
  void set(double t, Rect closed, Rect open, bool still) {
    top = _mix(closed.top, open.top, _edge(t, _I.top, still));
    bottom = _mix(closed.bottom, open.bottom, _edge(t, _I.bottom, still));
    final rest = _mix(closed.height, open.height, _edge(t, _I.rest, still));
    final stretch = math.max(0.0, bottom - top - rest) * _I.narrowing;
    left = _mix(closed.left, open.left, _edge(t, _I.left, still)) + stretch;
    right = _mix(closed.right, open.right, _edge(t, _I.right, still)) - stretch;
    final drop = _edge(t, _I.drop, still);
    final tail = _edge(t, _I.tail, still);
    dropX = _mix(closed.left + _I.iconInset, open.left + _I.iconInset, drop);
    dropY = _mix(closed.center.dy, open.center.dy, drop);
    tailX = _mix(
      closed.left + _I.iconInset + 14,
      open.left + _I.iconInset + 14,
      tail,
    );
    tailY = _mix(closed.center.dy, open.center.dy, tail);
  }
}

/// Reanimated's default timing curve, `Easing.inOut(Easing.quad)`.
const lsmInOutQuad = Cubic(.455, .03, .515, .955);

/// A number moving to a target on a curve against the block's clock, with one optional queued
/// leg (`then`), like Reanimated's `withSequence` (Swift's `LiquidSearchMorphTween`).
class LiquidSearchMorphTween {
  LiquidSearchMorphTween(double value) : _from = value, _to = value;

  double _from, _to;
  double _start = -1e9, _duration = 0;
  Curve? _curve = lsmInOutQuad;
  double? _thenTo;
  double _thenDuration = 0;

  double get end => _start + _duration + (_thenTo == null ? 0 : _thenDuration);

  double _apply(Curve? curve, double k) =>
      curve == null ? k : curve.transform(k);

  double value(double at) {
    final elapsed = at - _start;
    final thenTo = _thenTo;
    if (thenTo != null && elapsed >= _duration) {
      if (_thenDuration <= 0) return thenTo;
      final k = clamp01((elapsed - _duration) / _thenDuration);
      return _to + (thenTo - _to) * lsmInOutQuad.transform(k);
    }
    if (_duration <= 0) return _to;
    final k = clamp01(elapsed / _duration);
    return _from + (_to - _from) * _apply(_curve, k);
  }

  /// [linear] true is `UnitCurve.linear`, else the in-out quad.
  void retarget(
    double target,
    double at,
    double duration, {
    bool linear = false,
    (double, double)? then,
  }) {
    _from = value(at);
    _to = target;
    _start = at;
    _duration = duration;
    _curve = linear ? null : lsmInOutQuad;
    _thenTo = then?.$1;
    _thenDuration = then?.$2 ?? 0;
  }

  void reset(double value) {
    _from = _to = value;
    _start = -1e9;
    _duration = 0;
    _thenTo = null;
  }
}

/// `withSpring({ duration, dampingRatio })`: the stiffness solved (mass 1) so the energy falls to
/// Reanimated's threshold after 1.5 x the duration; SwiftUI's `interpolatingSpring` closed form.
class LiquidSearchMorphSpring {
  LiquidSearchMorphSpring(this.duration, this.ratio)
    : stiffness = _solve(duration, ratio);

  final double duration, ratio, stiffness;

  /// When the spring is taken as landed.
  double get settle => duration * 1.5;

  /// 0 at rest at the start, moving to 1 ([time] s after it started).
  double unit(double time) {
    if (time <= 0) return 0;
    if (time >= settle) return 1;
    return spring(0, 1, time, stiffness: stiffness, damping: ratio);
  }

  static double _solve(double duration, double zeta) {
    const threshold = 6e-9;
    final settling = duration * 1.5;
    double difference(double k) {
      final w = math.sqrt(k) * zeta;
      final xt = (1 + w * settling) * math.exp(-w * settling);
      final vt = xt * -w + w * math.exp(-w * settling);
      return (.5 * k * xt * xt + .5 * vt * vt) / (.5 * k) - threshold;
    }

    var low = 2.220446049250313e-16;
    var high = 8e3;
    final rising = difference(high) >= difference(low);
    var k = (low + high) / 2;
    var left = 100;
    while (difference(k).abs() > threshold * 1e-3 && left > 0) {
      left--;
      if ((difference(k) < 0) == rising) {
        low = k;
      } else {
        high = k;
      }
      k = (low + high) / 2;
    }
    return k.isFinite ? k : 170;
  }
}
