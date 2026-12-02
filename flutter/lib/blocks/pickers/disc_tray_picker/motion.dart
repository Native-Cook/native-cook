import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// The numbers of Swift's `Metrics`.
abstract final class DiscTrayPickerMetrics {
  static const width = 330.0, height = 612.0;
  static const titleY = 12.0;
  static const tray = 240.0, trayY = 44.0, trayRadius = 42.0, wellSize = 202.0;
  static const wellX = width / 2, wellY = trayY + tray / 2;
  static const captionY = 308.0, captionShift = 4.0, captionTime = .2;
  static const disc = 94.0, gap = 12.0, gridY = 336.0, loaded = 186.0;
  static const buttonX = width / 2 - 63,
      buttonY = 560.0,
      buttonW = 126.0,
      buttonH = 52.0;
  static const dipTime = .08, upTime = .45, downTime = .4;
  static const dip = .05, swell = .03, bow = 18.0;
  static const spinRate = 60.0,
      sheenTurn = -40.0,
      shimmer = 5.0,
      shimmerTime = 4.0;
  static const rest = .9,
      stepGap = 1.8,
      loop = 8.0,
      resumeAfter = 2.0,
      resumeRest = .7;
}

typedef _K = DiscTrayPickerMetrics;

const discTrayFly = Cubic(.45, 0, .2, 1);

/// A number heading for a target on the block's clock (Swift's private `Track`).
class DiscTrack {
  DiscTrack(double value) : from = value, to = value;

  static const jump = 0, tween = 1, pulse = 2;

  double from, to, start = -1e9, a = 0, b = 0;
  int kind = jump;
  Curve curve = Curves.linear;

  void rest(double value) {
    from = to = value;
    start = -1e9;
    kind = jump;
  }

  void copy(DiscTrack o, double shift) {
    from = o.from;
    to = o.to;
    start = o.start + shift;
    a = o.a;
    b = o.b;
    kind = o.kind;
    curve = o.curve;
  }

  double value(double now) {
    final t = now - start;
    if (t <= 0) return from;
    switch (kind) {
      case jump:
        return to;
      case tween:
        return t >= a ? to : from + (to - from) * curve.transform(t / a);
      default:
        return to * (t < a ? t / a : math.max(0, 1 - (t - a) / b));
    }
  }

  bool moving(double now) {
    final t = now - start;
    if (kind == jump) return t < 0;
    if (kind == tween) return t < a;
    return t < a + b;
  }

  /// Heads for [target] from wherever it will be [delay] seconds after [now], when the move begins.
  void retarget(
    double target,
    int kind,
    double now, {
    double a = 0,
    double b = 0,
    Curve curve = Curves.linear,
    double delay = 0,
  }) {
    final begin = now + delay;
    from = kind == pulse ? 0 : value(begin);
    to = target;
    start = begin;
    this.kind = kind;
    this.a = a;
    this.b = b;
    this.curve = curve;
  }
}

/// Everything that moves (Swift's `Motion`), on one clock.
class DiscTrayModel {
  DiscTrayModel(this.count, this.home) {
    reset(0, reduced: false);
  }

  final int count;
  final int? home;
  late final flight = [for (var i = 0; i < count; i++) DiscTrack(0)];
  late final press = [for (var i = 0; i < count; i++) DiscTrack(0)];
  late final seat = [for (var i = 0; i < count; i++) DiscTrack(0)];
  late final angle = [for (var i = 0; i < count; i++) DiscTrack(0)];
  late final shown = [for (var i = 0; i <= count; i++) DiscTrack(0)];
  late final spinSince = List<double?>.filled(count, null);
  late final spinFrom = List<double>.filled(count, 0);
  final button = DiscTrack(0);
  int? loaded;
  final order = <int>[];
  double began = 0;
  bool reduced = false;

  void reset(double now, {required bool reduced}) {
    this.reduced = reduced;
    for (var i = 0; i < count; i++) {
      flight[i].rest(i == home ? 1 : 0);
      press[i].rest(0);
      seat[i].rest(0);
      angle[i].rest(0);
      spinFrom[i] = 0;
      spinSince[i] = i == home && !reduced ? now : null;
    }
    final line = home == null ? 0 : home! + 1;
    for (var k = 0; k <= count; k++) {
      shown[k].rest(k == line ? 1 : 0);
    }
    button.rest(0);
    order.clear();
    for (var i = 0; i < count; i++) {
      if (i != home) order.add(i);
    }
    if (home != null) order.add(home!);
    loaded = home;
    began = now;
  }

  void copy(DiscTrayModel o, double shift) {
    for (var i = 0; i < count; i++) {
      flight[i].copy(o.flight[i], shift);
      press[i].copy(o.press[i], shift);
      seat[i].copy(o.seat[i], shift);
      angle[i].copy(o.angle[i], shift);
      spinFrom[i] = o.spinFrom[i];
      final s = o.spinSince[i];
      spinSince[i] = s == null ? null : s + shift;
    }
    for (var k = 0; k <= count; k++) {
      shown[k].copy(o.shown[k], shift);
    }
    button.copy(o.button, shift);
    order
      ..clear()
      ..addAll(o.order);
    loaded = o.loaded;
    began = o.began + shift;
  }

  double printAngle(int i, double now) {
    final since = spinSince[i];
    if (since == null) return angle[i].value(now);
    return spinFrom[i] + _K.spinRate * math.max(0, now - since);
  }

  void _move(
    DiscTrack t,
    double target,
    double now,
    int kind, {
    double a = 0,
    Curve curve = Curves.linear,
    double delay = 0,
  }) {
    if (reduced) {
      t.retarget(target, DiscTrack.jump, now);
    } else {
      t.retarget(target, kind, now, a: a, curve: curve, delay: delay);
    }
  }

  /// Puts disc [index] in the tray (null empties it). The disc that was there flies back to its
  /// place while the new one flies up.
  void select(int? index, double now) {
    if (index == loaded) return;
    final old = loaded;
    if (old != null) {
      // It stops turning and comes to rest the way it was printed, by the shorter way round.
      final a = printAngle(old, now) % 360;
      spinSince[old] = null;
      angle[old].rest(a > 180 ? a - 360 : a);
      if (index == null)
        press[old].retarget(1, DiscTrack.pulse, now, a: .08, b: .12);
      _move(
        angle[old],
        0,
        now,
        DiscTrack.tween,
        a: _K.downTime,
        curve: easeOutStrong,
      );
      _move(
        flight[old],
        0,
        now,
        DiscTrack.tween,
        a: _K.downTime,
        curve: discTrayFly,
      );
      seat[old].rest(0);
    }
    if (index != null) {
      // A dip under the finger, then the lift.
      final lift = reduced ? 0.0 : _K.dipTime;
      press[index].retarget(1, DiscTrack.pulse, now, a: .08, b: .12);
      _move(
        flight[index],
        1,
        now,
        DiscTrack.tween,
        a: _K.upTime,
        curve: discTrayFly,
        delay: lift,
      );
      if (!reduced) {
        seat[index].retarget(
          1,
          DiscTrack.pulse,
          now,
          a: .06,
          b: .22,
          delay: lift + _K.upTime - .06,
        );
        spinFrom[index] = printAngle(index, now);
        spinSince[index] = now + lift + _K.upTime;
      }
      order
        ..remove(index)
        ..add(index);
    }
    loaded = index;
    final line = index == null ? 0 : index + 1;
    for (var k = 0; k <= count; k++) {
      _move(
        shown[k],
        k == line ? 1 : 0,
        now,
        DiscTrack.tween,
        a: _K.captionTime,
        curve: easeOutStrong,
      );
    }
  }

  void pressButton(double now) =>
      button.retarget(1, DiscTrack.pulse, now, a: .08, b: .16);

  bool moving(double now) {
    for (var i = 0; i < count; i++) {
      if (flight[i].moving(now) ||
          press[i].moving(now) ||
          seat[i].moving(now) ||
          angle[i].moving(now))
        return true;
      if (spinSince[i] != null) return true;
    }
    for (final s in shown) {
      if (s.moving(now)) return true;
    }
    return button.moving(now);
  }

  /// The autoplay picks: the second disc, the last, the one before it.
  List<int> get picks {
    final out = <int>[];
    for (final p in [1, count - 1, count - 2]) {
      if (p >= 0 && p != (out.isEmpty ? home : out.last)) out.add(p);
    }
    return out;
  }

  /// The film at loop time [t]: a reset model replays the script's selections up to t.
  void film(double t) {
    reset(0, reduced: false);
    final p = picks;
    for (var step = 0; step < p.length; step++) {
      final at = _K.rest + step * _K.stepGap;
      if (at > t) return;
      select(p[step], at);
    }
    final at = _K.rest + p.length * _K.stepGap;
    if (at <= t) select(home, at);
  }
}
