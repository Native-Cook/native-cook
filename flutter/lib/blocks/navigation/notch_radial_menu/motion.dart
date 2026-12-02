import 'dart:math' as math;

import 'package:flutter/animation.dart' show Cubic;

import '../../../shared/paint_kit.dart';

/// The numbers of Swift's `Metrics`.
abstract final class NotchRadialMenuMetrics {
  static const width = 340.0, height = 204.0;

  /// The bar's top edge, which is also the height of the button's centre.
  static const barTop = 124.0, barHeight = 80.0;
  static const topCorner = 6.0,
      bottomCorner = 26.0,
      notch = 34.0,
      shoulder = 18.0;
  static const button = 58.0, plus = 16.0, plusLine = 1.75;
  static const tabInset = 90.0, tabWidth = 110.0, glow = 300.0;

  // The chips: on an arc `spread` degrees to each side of 12 o'clock, the middle ones further out.
  static const chip = 46.0,
      glyph = 19.0,
      spread = 51.0,
      sideReach = 70.0,
      topReach = 84.0;

  /// Where a folded chip waits, in degrees clockwise from 12 o'clock: left of the button, a little low.
  static const fold = -115.0, foldReach = .2, foldScale = .6;

  static const stagger = .05;

  /// A picked chip swells, and the menu closes this long after the tap.
  static const closeAfter = .45, tabTime = .2, fade = .15;

  /// autoPlay (seconds): the button is tapped at `openAt`, a chip at `pickAt`, twice per loop.
  static const openAt = [1.0, 4.2], pickAt = [2.45, 5.45];
  static const loop = 7.0;

  /// After a touch the loop waits this long, closes the menu, and starts over once it has settled.
  static const resumeAfter = 2.0, settle = .6;
}

typedef _K = NotchRadialMenuMetrics;

enum NotchRadialMenuKind {
  jump,
  linear,
  easeInOut,
  openSpring,
  closeSpring,
  pulse,
}

const _easeInOut = Cubic(.42, 0, .58, 1);

// SwiftUI `Spring(mass: 1, stiffness: 260, damping: 23)` to open, (300, 34) to close: ω0 and the ratio.
final _openW0 = math.sqrt(260), _closeW0 = math.sqrt(300);
final _openZ = 23 / (2 * _openW0), _closeZ = 34 / (2 * _closeW0);
double _w0(NotchRadialMenuKind kind) =>
    kind == NotchRadialMenuKind.openSpring ? _openW0 : _closeW0;
double _z(NotchRadialMenuKind kind) =>
    kind == NotchRadialMenuKind.openSpring ? _openZ : _closeZ;

/// One move of a track: closed form in the time since [start].
class _Move {
  double from = 0,
      to = 0,
      speed = 0,
      start = -1e9,
      duration = 0,
      settleAt = -1e9;
  NotchRadialMenuKind kind = NotchRadialMenuKind.jump;

  void copyFrom(_Move o) {
    from = o.from;
    to = o.to;
    speed = o.speed;
    start = o.start;
    duration = o.duration;
    settleAt = o.settleAt;
    kind = o.kind;
  }

  double value(double now) {
    final t = now - start;
    if (t <= 0) return from;
    switch (kind) {
      case NotchRadialMenuKind.jump:
        return to;
      case NotchRadialMenuKind.linear:
        return t >= duration ? to : from + (to - from) * t / duration;
      case NotchRadialMenuKind.easeInOut:
        return t >= duration
            ? to
            : from + (to - from) * ease(_easeInOut, t / duration);
      case NotchRadialMenuKind.pulse:
        return to *
            (t < .08
                ? t / .08
                : (t < .12 ? 1 : math.max(0, 1 - (t - .12) / .18)));
      case NotchRadialMenuKind.openSpring:
      case NotchRadialMenuKind.closeSpring:
        // Snapped once the motion is below a hundredth of a point: the rest frame is exact.
        if (now >= settleAt) return to;
        final w0 = _w0(kind), z = _z(kind);
        final w1 = w0 * math.sqrt(1 - z * z), x0 = from - to;
        final b = (speed + z * w0 * x0) / w1;
        return to +
            math.exp(-z * w0 * t) *
                (x0 * math.cos(w1 * t) + b * math.sin(w1 * t));
    }
  }

  double velocity(double now) {
    final t = now - start;
    if (t <= 0 || now >= settleAt) return 0;
    if (kind != NotchRadialMenuKind.openSpring &&
        kind != NotchRadialMenuKind.closeSpring)
      return 0;
    final w0 = _w0(kind), z = _z(kind);
    final w1 = w0 * math.sqrt(1 - z * z), x0 = from - to;
    final b = (speed + z * w0 * x0) / w1;
    final c = math.cos(w1 * t), s = math.sin(w1 * t);
    return math.exp(-z * w0 * t) *
        (-z * w0 * (x0 * c + b * s) + w1 * (b * c - x0 * s));
  }

  /// When the move stops changing.
  double get end => switch (kind) {
    NotchRadialMenuKind.jump => start,
    NotchRadialMenuKind.linear ||
    NotchRadialMenuKind.easeInOut => start + duration,
    NotchRadialMenuKind.pulse => start + .3,
    _ => settleAt,
  };
}

/// Swift's `NotchRadialMenuTrack`: a number heading for a target, sampled against the block's clock.
class NotchRadialMenuTrack {
  NotchRadialMenuTrack([double value = 0]) {
    set(value);
  }

  final _Move _move = _Move(), _before = _Move(), _next = _Move();
  bool _hasBefore = false;

  void set(double value) {
    _move
      ..from = value
      ..to = value
      ..speed = 0
      ..start = -1e9
      ..settleAt = -1e9
      ..kind = NotchRadialMenuKind.jump;
    _hasBefore = false;
  }

  double value(double now) =>
      _hasBefore && now < _move.start ? _before.value(now) : _move.value(now);

  bool busy(double now) => now < _move.end || _hasBefore && now < _move.start;

  /// Heads for [target] from wherever it will be [delay] seconds after [now], when the move begins.
  void retarget(
    double target,
    NotchRadialMenuKind kind,
    double now, {
    double delay = 0,
    double duration = 0,
  }) {
    final begin = now + delay;
    final old = _hasBefore && begin < _move.start ? _before : _move;
    _next
      ..from = kind == NotchRadialMenuKind.pulse ? 0 : old.value(begin)
      ..to = target
      ..speed = old.velocity(begin)
      ..start = begin
      ..duration = duration
      ..kind = kind
      ..settleAt = begin;
    if (kind == NotchRadialMenuKind.openSpring ||
        kind == NotchRadialMenuKind.closeSpring) {
      final w0 = _w0(kind), z = _z(kind);
      final w1 = w0 * math.sqrt(1 - z * z);
      final amp = (_next.from - target).abs() + _next.speed.abs() / w1;
      _next.settleAt = amp < 1e-9
          ? begin
          : begin + math.log(amp / 1e-4) / (z * w0);
    }
    if (delay > 0) {
      _before.copyFrom(old);
      _hasBefore = true;
    } else {
      _hasBefore = false;
    }
    _move.copyFrom(_next);
  }
}

/// What moves, on its own clock [now]: Swift's `Motion` plus the menu's steps.
class NotchRadialMenuModel {
  NotchRadialMenuModel(this.count, {this.initialTab = 0}) {
    chips = List.generate(count, (_) => NotchRadialMenuTrack());
    pulse = List.generate(count, (_) => NotchRadialMenuTrack());
    reset();
  }

  final int count, initialTab;

  /// The button: 0 a plus on violet … 1 a cross on black.
  final open = NotchRadialMenuTrack();

  /// Each chip: 0 behind the button … 1 in its place on the arc.
  late final List<NotchRadialMenuTrack> chips, pulse;
  final press = NotchRadialMenuTrack();

  /// The tabs' colours: 0 the left one is lit … 1 the right one.
  final tabTrack = NotchRadialMenuTrack();
  bool isOpen = false, reduced = false;
  int tab = 0;
  double now = 0;

  /// The one delayed step Swift queues: closing the menu after a pick.
  double? closeAt;

  void reset() {
    for (final c in chips) {
      c.set(0);
    }
    for (final p in pulse) {
      p.set(0);
    }
    open.set(0);
    press.set(0);
    isOpen = false;
    closeAt = null;
    tab = initialTab.clamp(0, 1);
    tabTrack.set(tab.toDouble());
  }

  /// Runs the delayed close if it falls before [time], then moves the clock there.
  void advanceTo(double time) {
    final at = closeAt;
    if (at != null && at <= time) {
      now = at;
      closeAt = null;
      setOpen(false);
    }
    now = time;
  }

  bool busy() {
    if (closeAt != null) return true;
    if (open.busy(now) || press.busy(now) || tabTrack.busy(now)) return true;
    for (var i = 0; i < count; i++) {
      if (chips[i].busy(now) || pulse[i].busy(now)) return true;
    }
    return false;
  }

  void toggle() {
    press.retarget(1, NotchRadialMenuKind.pulse, now);
    setOpen(!isOpen);
  }

  /// Fans the chips out or folds them away, the last one leading by `stagger` per place.
  void setOpen(bool value) {
    if (value == isOpen) return;
    isOpen = value;
    closeAt = null;
    final spring = value
        ? NotchRadialMenuKind.openSpring
        : NotchRadialMenuKind.closeSpring;
    open.retarget(
      value ? 1 : 0,
      reduced ? NotchRadialMenuKind.jump : spring,
      now,
    );
    for (var i = 0; i < count; i++) {
      chips[i].retarget(
        value ? 1 : 0,
        reduced ? NotchRadialMenuKind.linear : spring,
        now,
        delay: reduced ? 0 : (count - 1 - i) * _K.stagger,
        duration: _K.fade,
      );
    }
  }

  /// Picks action [i]: its chip swells for a moment, then the menu closes. False when the menu is shut.
  bool select(int i) {
    if (!isOpen || i < 0 || i >= count) return false;
    pulse[i].retarget(1, NotchRadialMenuKind.pulse, now);
    closeAt = now + _K.closeAfter;
    return true;
  }

  /// False when [i] is already the tab.
  bool pickTab(int i) {
    if (i == tab) return false;
    tab = i;
    tabTrack.retarget(
      i.toDouble(),
      reduced ? NotchRadialMenuKind.jump : NotchRadialMenuKind.easeInOut,
      now,
      duration: _K.tabTime,
    );
    return true;
  }

  /// Copies [o]'s whole state (a takeover from the film).
  void copyFrom(NotchRadialMenuModel o) {
    open._move.copyFrom(o.open._move);
    open._before.copyFrom(o.open._before);
    open._hasBefore = o.open._hasBefore;
    void copy(NotchRadialMenuTrack a, NotchRadialMenuTrack b) {
      a._move.copyFrom(b._move);
      a._before.copyFrom(b._before);
      a._hasBefore = b._hasBefore;
    }

    copy(press, o.press);
    copy(tabTrack, o.tabTrack);
    for (var i = 0; i < count; i++) {
      copy(chips[i], o.chips[i]);
      copy(pulse[i], o.pulse[i]);
    }
    isOpen = o.isOpen;
    tab = o.tab;
    now = o.now;
    closeAt = o.closeAt;
  }
}

/// The script a finger would follow: open, pick the middle action, open again, pick the last one.
abstract final class NotchRadialMenuFilm {
  /// Resets [m] and plays the loop up to [t] (0 <= t < loop): a pure function of t.
  static void at(double t, NotchRadialMenuModel m) {
    m
      ..reduced = false
      ..reset()
      ..now = 0;
    for (var round = 0; round < 2; round++) {
      if (_K.openAt[round] > t) break;
      m
        ..advanceTo(_K.openAt[round])
        ..toggle();
      if (_K.pickAt[round] > t) break;
      m
        ..advanceTo(_K.pickAt[round])
        ..select(round == 0 ? m.count ~/ 2 : m.count - 1);
    }
    m.advanceTo(t);
  }
}

/// Where chip [i] of [count] is at [p] (0 folded behind the button … 1 on the arc): it swings
/// clockwise about the button while moving outward and growing; `turn` is in degrees. Written into [out].
void notchRadialMenuPlace(
  int i,
  int count,
  double p,
  NotchRadialMenuPlace out,
) {
  final along = count > 1 ? i / (count - 1) * 2 - 1 : 0.0;
  final last = along * _K.spread;
  final reach = _mix(_K.topReach, _K.sideReach, along.abs());
  final angle = _mix(_K.fold, last, p);
  final distance = reach * _mix(_K.foldReach, 1, p);
  final radians = angle * math.pi / 180;
  out
    ..x = _K.width / 2 + distance * math.sin(radians)
    ..y = _K.barTop - distance * math.cos(radians)
    ..scale = math.max(0, _mix(_K.foldScale, 1, p))
    ..turn = angle - last;
}

/// A chip's place, filled by [notchRadialMenuPlace] (reused, no allocation per frame).
class NotchRadialMenuPlace {
  double x = 0, y = 0, scale = 1, turn = 0;
}

double _mix(double a, double b, double t) => a + (b - a) * t;
