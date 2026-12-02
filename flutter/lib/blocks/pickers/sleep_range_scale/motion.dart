import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Metrics of SleepRangeScale.swift: a 340 × 384 sheet.
abstract final class SleepMetrics {
  static const width = 340.0, height = 384.0, corner = 32.0;
  static const headerY = 42.0,
      readoutY = 128.0,
      column = 76.0,
      roll = 26.0,
      footerY = 351.0;
  static const scaleLeft = 32.0,
      pitch = 11.5,
      tickY = 222.0,
      minorTick = 12.0,
      majorTick = 20.0;
  static const handleTop = -13.0,
      handleHeight = 72.0,
      handleWidth = 4.0,
      bandTop = 10.0,
      bandHeight = 30.0;
  static const catchDistance = 14.0;
  static const holdTime = .12, rollTime = .15, formatTime = .25;
  static const loop = 9.0, resumeAfter = 2.0, settle = .8;
  static const springK = 600.0, springC = 34.0;
}

typedef _K = SleepMetrics;

enum SleepKind { jump, holdEase, rollEase, formatEase, spring, pulse }

/// SleepRangeScaleTrack: a number heading for a target, sampled at a time (seconds on the block's clock).
class SleepTrack {
  SleepTrack(double value) : from = value, to = value;
  double from, to, speed = 0, start = -1e9;
  SleepKind kind = SleepKind.jump;

  static const _inOut = Cubic(.42, 0, .58, 1);
  static double get _ratio => _K.springC / (2 * 24.494897427831781);

  void reset(double value) {
    from = to = value;
    speed = 0;
    start = -1e9;
    kind = SleepKind.jump;
  }

  double value(double at) {
    final t = at - start;
    if (t <= 0) return from;
    switch (kind) {
      case SleepKind.jump:
        return to;
      case SleepKind.holdEase:
        return t >= _K.holdTime
            ? to
            : from + (to - from) * ease(easeOutStrong, t / _K.holdTime);
      case SleepKind.rollEase:
        return t >= _K.rollTime
            ? to
            : from + (to - from) * ease(easeOutStrong, t / _K.rollTime);
      case SleepKind.formatEase:
        return t >= _K.formatTime
            ? to
            : from + (to - from) * ease(_inOut, t / _K.formatTime);
      case SleepKind.spring:
        return spring(
          from,
          to,
          t,
          velocity: speed,
          stiffness: _K.springK,
          damping: _ratio,
        );
      case SleepKind.pulse:
        return to *
            (t < .08
                ? t / .08
                : (t < .12 ? 1 : (1 - (t - .12) / .18).clamp(0.0, 1.0)));
    }
  }

  double _velocity(double at) {
    final t = at - start;
    if (t <= 0 || kind != SleepKind.spring) return 0;
    const h = 1e-4;
    return (value(at + h) - value(at - h)) / (2 * h);
  }

  /// Heads for [target] from where it is at [at], keeping a spring's speed.
  void retarget(double target, SleepKind kind, double at) {
    final v = value(at);
    speed = _velocity(at);
    from = kind == SleepKind.pulse ? 0 : v;
    to = target;
    start = at;
    this.kind = kind;
  }

  /// Whether it still changes after [at].
  bool moving(double at) {
    final t = at - start;
    if (t < 0) return true;
    return switch (kind) {
      SleepKind.jump => false,
      SleepKind.holdEase => t < _K.holdTime,
      SleepKind.rollEase => t < _K.rollTime,
      SleepKind.formatEase => t < _K.formatTime,
      SleepKind.pulse => t < .3,
      SleepKind.spring => t < 1.2,
    };
  }
}

enum SleepPart { sleep, wake, band }

/// The motion state of the sheet (Swift's `Motion`), positions in hours from the scale's left end.
class SleepModel {
  SleepModel({
    required this.firstSleep,
    required this.firstWake,
    required this.use24,
  });
  final int firstSleep, firstWake;
  final bool use24;
  int sleep = 3, wake = 11;
  bool is24 = false;
  final sleepAt = SleepTrack(3),
      wakeAt = SleepTrack(11),
      sleepShown = SleepTrack(3),
      wakeShown = SleepTrack(11);
  final sleepHeld = SleepTrack(0),
      wakeHeld = SleepTrack(0),
      format = SleepTrack(0);
  final chipPress = SleepTrack(0), submitPress = SleepTrack(0);
  SleepPart? held;
  int fromSleep = 0, fromWake = 0;
  bool moved = false;
  bool reduce = false;

  /// Called with each step that a finger made (for the selection haptic).
  void Function()? onTick;

  void reset() {
    sleep = firstSleep;
    wake = firstWake;
    is24 = use24;
    sleepAt.reset(firstSleep.toDouble());
    wakeAt.reset(firstWake.toDouble());
    sleepShown.reset(firstSleep.toDouble());
    wakeShown.reset(firstWake.toDouble());
    format.reset(use24 ? 1 : 0);
    sleepHeld.reset(0);
    wakeHeld.reset(0);
    chipPress.reset(0);
    submitPress.reset(0);
    held = null;
    moved = false;
  }

  bool moving(double at) =>
      sleepAt.moving(at) ||
      wakeAt.moving(at) ||
      sleepShown.moving(at) ||
      wakeShown.moving(at) ||
      sleepHeld.moving(at) ||
      wakeHeld.moving(at) ||
      format.moving(at) ||
      chipPress.moving(at) ||
      submitPress.moving(at);

  void hold(SleepPart? part, double at) {
    if (part != null) {
      fromSleep = sleep;
      fromWake = wake;
    }
    held = part;
    final kind = reduce ? SleepKind.jump : SleepKind.holdEase;
    sleepHeld.retarget(
      part == SleepPart.sleep || part == SleepPart.band ? 1 : 0,
      kind,
      at,
    );
    wakeHeld.retarget(
      part == SleepPart.wake || part == SleepPart.band ? 1 : 0,
      kind,
      at,
    );
  }

  void shift(int steps, {required bool tick, required double at}) {
    final part = held;
    if (part == null) return;
    var s = fromSleep, w = fromWake;
    switch (part) {
      case SleepPart.sleep:
        s = (s + steps).clamp(0, w - 1);
      case SleepPart.wake:
        w = (w + steps).clamp(s + 1, 24);
      case SleepPart.band:
        final by = steps.clamp(-s, 24 - w);
        s += by;
        w += by;
    }
    set(s, w, tick: tick, at: at);
  }

  void set(int s, int w, {required bool tick, required double at}) {
    if (s == sleep && w == wake) return;
    final slide = reduce ? SleepKind.jump : SleepKind.spring;
    final roll = reduce ? SleepKind.jump : SleepKind.rollEase;
    if (s != sleep) {
      sleep = s;
      sleepAt.retarget(s.toDouble(), slide, at);
      sleepShown.retarget(s.toDouble(), roll, at);
    }
    if (w != wake) {
      wake = w;
      wakeAt.retarget(w.toDouble(), slide, at);
      wakeShown.retarget(w.toDouble(), roll, at);
    }
    if (tick) onTick?.call();
  }

  void toggleFormat(double at) {
    is24 = !is24;
    chipPress.retarget(1, SleepKind.pulse, at);
    format.retarget(
      is24 ? 1 : 0,
      reduce ? SleepKind.jump : SleepKind.formatEase,
      at,
    );
  }

  /// The film: a fresh model with every scripted step up to loop time [t], played at [base] + step time.
  void replay(double base, double t) {
    reset();
    for (final (time, kind, arg) in script) {
      if (time > t) break;
      final at = base + time;
      switch (kind) {
        case 0:
          hold(SleepPart.values[arg], at);
        case 1:
          shift(arg, tick: false, at: at);
        case 2:
          hold(null, at);
        default:
          toggleFormat(at);
      }
    }
  }

  /// (time, 0 grab part | 1 shift steps | 2 release | 3 format, argument).
  static const script = <(double, int, int)>[
    (1.0, 0, 1), (1.15, 1, -1), (1.4, 1, -2), (1.7, 2, 0), //
    (2.3, 0, 0), (2.45, 1, 1), (2.7, 1, 2), (3.0, 2, 0), //
    (3.6, 0, 2), (3.75, 1, 1), (4.0, 1, 2), (4.25, 1, 3), (4.55, 2, 0), //
    (5.15, 0, 0),
    (5.3, 1, -1),
    (5.45, 1, -2),
    (5.6, 1, -3),
    (5.75, 1, -4),
    (5.9, 1, -5),
    (6.15, 2, 0), //
    (6.5, 0, 1), (6.65, 1, -1), (6.9, 2, 0), //
    (7.4, 3, 0), (8.3, 3, 0),
  ];
}

List<String> sleepTwelve(int hour) => [
  '${hour % 12 == 0 ? 12 : hour % 12}',
  hour < 12 ? 'AM' : 'PM',
];
String sleepTwentyFour(int hour) => '${hour < 10 ? '0' : ''}$hour:00';
