// Thinking Frame Search — sizes, timings, colours and the frame's life as pure functions
// (the Metrics / Palette / FrameState parts of ThinkingFrameSearch.swift).

import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

typedef _M = ThinkingFrameSearchMetrics;

abstract final class ThinkingFrameSearchMetrics {
  static const width = 350.0;

  /// The frame's border on the sides and below the field, and the band and border above it.
  static const border = 5.0, frameTop = 26.0, bandHeight = 22.0;
  static const fieldWidth = width - 2 * border;
  static const fieldHeight = 48.0, fieldRadius = 12.0;
  static const textWidth = fieldWidth - 16 - 46;
  static const gap = 8.0;
  static const panelRadius = 14.0, panelHead = 30.0, panelFoot = 6.0;
  static const row = 46.0;
  static const maxRows = 3;

  /// The canvas overflows the component by this much on every side to fit the glow.
  static const bleed = 40.0;

  static const glowSeconds = .3, growSeconds = .7, sharpenSeconds = .9;
  static const bloomBlur = 18.0, meltBlur = 14.0, meltDrop = 20.0;
  static const flowPeriod = 700.0, flowStart = .68, flowSpeed = .12;
  static const statusSeconds = .25;

  /// Seconds from the submit to the results.
  static const thinkSeconds = 3.1;

  /// The clock stops this long after the last change.
  static const settleSeconds = .7;

  static const double loop = 9.2;
  static const typeAt = .8, typeSpan = 1.0, submitAt = 2.0, clearAt = 7.7;

  /// After a touch the script waits this long, then starts again from rest.
  static const resumeAfter = 4.0;

  static double panelHeight(int rows) => panelHead + row * rows + panelFoot;
}

abstract final class ThinkingFrameSearchPalette {
  static final ink = rgb(0x141414);
  static final mute = rgb(0x9A9A9A);
  static final orange = rgb(0xF08A1C);
  static final rowPressed = rgb(0xF2F2F2);
  static final statusInk = rgb(0xFFFFFF, .78);
  static final backdrop = rgb(0xE8E8E8);

  /// One period of the frame's colours, amber at both ends so it repeats without a seam; the
  /// gradient holds it twice.
  static final flowColors = [
    for (var k = 0; k < 2; k++)
      for (final c in const [
        0xF5A623,
        0xF08A1C,
        0xC0306A,
        0x6B3FA0,
        0xC0306A,
        0xF08A1C,
        0xF5A623,
      ])
        rgb(c),
  ];
  static final flowStops = [
    for (var k = 0; k < 2; k++)
      for (final s in const [0, .18, .42, .6, .74, .9, 1]) k * .5 + s / 2,
  ];
}

/// Seconds between two letters of the typed prompt: uneven, and the same every loop.
const tfsTypeGaps = [.09, .07, .11, .06, .085, .07, .12, .075];

/// Heights of the bars of the voice icon.
const tfsWaveBars = [5.0, 11, 15, 9, 4];

/// The three dots in front of the label: centre and radius in a 12-point box.
const tfsSparkDots = [(6.0, 2.6, 2.0), (2.4, 8.8, 1.7), (9.6, 8.8, 1.7)];

/// A slower back-out for the panel: it lands a few points past its height and settles.
const tfsSoftBack = Cubic(.3, 1.3, .6, 1);

double tfsSmooth(double t) {
  final u = clamp01(t);
  return u * u * (3 - 2 * u);
}

/// Ease-out that overshoots its target by a tenth before settling.
double tfsBackOut(double t) {
  final u = t - 1;
  return 1 + 2.70158 * u * u * u + 1.70158 * u * u;
}

/// How far into its period the gradient is, [since] seconds after the submit.
double tfsFlowPhase(double since) {
  const m = ThinkingFrameSearchMetrics.flowSpeed;
  final phase = (ThinkingFrameSearchMetrics.flowStart - m * math.max(since, 0))
      .remainder(1);
  return phase < 0 ? phase + 1 : phase;
}

/// 0…1 for a part of the panel that shows once the panel is [after] of the way open.
double tfsReveal(double open, double after) => clamp01((open - after) / .25);

/// When each letter of the prompt appears, in seconds from the start of the loop.
List<double> tfsKeyTimes(int letters) {
  final at = <double>[];
  var t = 0.0;
  for (var i = 0; i < letters; i++) {
    at.add(t);
    t += tfsTypeGaps[i % tfsTypeGaps.length];
  }
  final scale = math.min(
    1.0,
    ThinkingFrameSearchMetrics.typeSpan / math.max(t, .001),
  );
  return [for (final a in at) ThinkingFrameSearchMetrics.typeAt + a * scale];
}

/// The drawn caret stays lit for a moment after a letter, then blinks once a second.
double tfsCaret(double sinceKey) => sinceKey % 1 < .55 ? 1 : 0;

/// Where the gradient frame is in its life: growing out of the field, sharp, or melting away.
class TfsFrame {
  TfsFrame(double since, double melt, {required bool still}) {
    final sharp = tfsSmooth(since / _M.sharpenSeconds);
    grow = still ? 1 : tfsBackOut(clamp01(since / _M.growSeconds));
    blur = still ? 0 : _M.bloomBlur * (1 - sharp) + _M.meltBlur * melt;
    opacity = clamp01(since / _M.glowSeconds) * (1 - melt);
    label = clamp01((sharp - .6) / .3) * (1 - math.min(1, melt * 3));
    top = _M.frameTop * (1 - grow);
    drop = still ? 0 : _M.meltDrop * melt;
  }

  late final double grow, blur, opacity, label, top, drop;
}

/// A timed ease from wherever the value was (Swift's `Tween`), with an optional delay.
class TfsTween {
  TfsTween(double value) : _from = value, _to = value;

  double _from, _to, _start = 0, _duration = 0;
  Curve _curve = Curves.linear;

  double get target => _to;
  double get end => _start + _duration;

  double at(double now) {
    if (_duration <= 0) return _to;
    final t = clamp01((now - _start) / _duration);
    if (t >= 1) return _to;
    return _from + (_to - _from) * _curve.transform(t);
  }

  void set(double value) {
    _from = _to = value;
    _duration = 0;
  }

  void retarget(
    double target,
    double now,
    double duration,
    Curve curve, {
    double delay = 0,
  }) {
    _from = at(now);
    _to = target;
    _start = now + delay;
    _duration = duration;
    _curve = curve;
  }
}

/// A row of the results panel.
class ThinkingFrameSearchResult {
  const ThinkingFrameSearchResult(this.title, this.detail, this.tint);
  final String title, detail;

  /// The two colours of the row's small gradient tile.
  final List<Color> tint;

  static const defaults = [
    ThinkingFrameSearchResult('Standup notes', 'Yesterday, 09:30', [
      Color(0xFF6B3FA0),
      Color(0xFFC0306A),
    ]),
    ThinkingFrameSearchResult('Design review', 'Yesterday, 14:00', [
      Color(0xFFC0306A),
      Color(0xFFF08A1C),
    ]),
    ThinkingFrameSearchResult('yesterday.pdf', 'Edited 18:12', [
      Color(0xFFF08A1C),
      Color(0xFFF5A623),
    ]),
  ];
}
