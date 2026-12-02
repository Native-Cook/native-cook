import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Timing and poses of Trail Photo Fan Card (Swift `Metrics`).
abstract final class TrailPhotoFanCardMotion {
  /// The autoplay loop: a rest, a long press from [pressAt] to [releaseAt], a rest while it folds.
  static const loop = 5.0, pressAt = .8, releaseAt = 3.2;

  /// After the last touch the loop waits this long, then starts again from rest.
  static const resumeAfter = 2.0;

  /// Seconds between one photo and the next as the fan opens (bottom first) or folds (top first).
  static const stagger = .07;
  static const pressScale = .98;

  /// How far one slide carries the title's arrow.
  static const arrowTravel = 52.0;

  /// Centre x, y, angle (degrees), scale of each photo in the deck and in the fan, bottom first.
  static const deck = [
    (61.0, 222.0, 0.0, .9),
    (79.0, 222.0, 0.0, .95),
    (97.0, 222.0, 0.0, 1.0),
  ];
  static const fan = [
    (65.0, 224.0, -5.0, 1.0),
    (152.0, 219.0, 8.0, 1.0),
    (231.0, 186.0, 25.0, 1.0),
  ];

  static const tintCurve = Cubic(.23, 1, .32, 1), tintFor = .26;
  static const slideCurve = Cubic(.65, 0, .35, 1), slideFor = .52;
}

typedef _M = TrailPhotoFanCardMotion;

/// The animation kinds of the source: three `interpolatingSpring`s and two timing curves.
enum TpfKind { open, close, press, tint, slide }

/// One animated value made of SwiftUI's additive animations: `target - Σ delta · (1 - unit(t - start))`,
/// so a retarget in flight keeps its motion. Fixed capacity, no allocation per frame.
class TpfChannel {
  TpfChannel(this.target);
  double target;
  final _delta = Float64List(8), _start = Float64List(8);
  final _kind = Int8List(8);
  int _n = 0;

  static double _springUnit(double k, double c, double t) =>
      1 - spring(1, 0, t, stiffness: k, damping: c / (2 * math.sqrt(k)));

  static double unit(TpfKind kind, double t) {
    if (t <= 0) return 0;
    return switch (kind) {
      TpfKind.open => _springUnit(260, 19, t),
      TpfKind.close => _springUnit(300, 26, t),
      TpfKind.press => _springUnit(320, 24, t),
      TpfKind.tint => ease(_M.tintCurve, t / _M.tintFor),
      TpfKind.slide => ease(_M.slideCurve, t / _M.slideFor),
    };
  }

  /// Seconds after which a move of [kind] has arrived (to well under a hundredth of a point).
  static double settle(TpfKind kind) => switch (kind) {
    TpfKind.open || TpfKind.close || TpfKind.press => 1.6,
    TpfKind.tint => _M.tintFor,
    TpfKind.slide => _M.slideFor,
  };

  void reset(double value) {
    target = value;
    _n = 0;
  }

  void copy(TpfChannel other, double shift) {
    target = other.target;
    _n = other._n;
    for (var i = 0; i < _n; i++) {
      _delta[i] = other._delta[i];
      _start[i] = other._start[i] + shift;
      _kind[i] = other._kind[i];
    }
  }

  /// Moves to [value] from [at] (after [delay]); without [animate] it jumps there.
  void to(
    double value,
    double at,
    TpfKind kind, {
    double delay = 0,
    bool animate = true,
  }) {
    final delta = value - target;
    target = value;
    if (!animate || delta == 0) return;
    if (_n == _delta.length) _prune(at);
    if (_n == _delta.length) {
      // Still full: fold the oldest move into the target.
      _remove(0);
    }
    _delta[_n] = delta;
    _start[_n] = at + delay;
    _kind[_n] = kind.index;
    _n++;
  }

  void _remove(int i) {
    for (var j = i; j < _n - 1; j++) {
      _delta[j] = _delta[j + 1];
      _start[j] = _start[j + 1];
      _kind[j] = _kind[j + 1];
    }
    _n--;
  }

  void _prune(double now) {
    for (var i = _n - 1; i >= 0; i--) {
      if (now - _start[i] > settle(TpfKind.values[_kind[i]])) _remove(i);
    }
  }

  double at(double now) {
    var v = target;
    for (var i = 0; i < _n; i++) {
      v -= _delta[i] * (1 - unit(TpfKind.values[_kind[i]], now - _start[i]));
    }
    return v;
  }

  bool settled(double now) {
    for (var i = 0; i < _n; i++) {
      if (now - _start[i] <= settle(TpfKind.values[_kind[i]])) return false;
    }
    return true;
  }
}

/// Everything that animates on the card: the press scale, the title's tint, the arrow's slides and
/// each photo's way from the deck (0) to the fan (1).
class TpfModel {
  final scale = TpfChannel(1), tint = TpfChannel(0), slides = TpfChannel(0);
  final photos = [TpfChannel(0), TpfChannel(0), TpfChannel(0)];
  bool open = false;

  void reset() {
    open = false;
    scale.reset(1);
    tint.reset(0);
    slides.reset(0);
    for (final p in photos) {
      p.reset(0);
    }
  }

  void copy(TpfModel other, double shift) {
    open = other.open;
    scale.copy(other.scale, shift);
    tint.copy(other.tint, shift);
    slides.copy(other.slides, shift);
    for (var i = 0; i < 3; i++) {
      photos[i].copy(other.photos[i], shift);
    }
  }

  /// Opens or folds at [at]; under Reduce Motion ([animate] false) everything jumps.
  void setOpen(bool value, double at, {bool animate = true}) {
    if (open == value) return;
    open = value;
    scale.to(value ? _M.pressScale : 1, at, TpfKind.press, animate: animate);
    tint.to(value ? 1 : 0, at, TpfKind.tint, animate: animate);
    if (value && animate) slides.to(slides.target + 1, at, TpfKind.slide);
    for (var i = 0; i < 3; i++) {
      photos[i].to(
        value ? 1 : 0,
        at,
        value ? TpfKind.open : TpfKind.close,
        delay: (value ? i : 2 - i) * _M.stagger,
        animate: animate,
      );
    }
  }

  /// The autoplay film at loop time [t], replayed from rest.
  void film(double t) {
    reset();
    if (t >= _M.pressAt) setOpen(true, _M.pressAt);
    if (t >= _M.releaseAt) setOpen(false, _M.releaseAt);
  }

  bool settled(double now) =>
      scale.settled(now) &&
      tint.settled(now) &&
      slides.settled(now) &&
      photos.every((p) => p.settled(now));
}
