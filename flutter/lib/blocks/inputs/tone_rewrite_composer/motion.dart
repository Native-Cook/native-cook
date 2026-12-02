// Tone Rewrite Composer — sizes, the loop's beats, colours, outlines and closed-form animations
// (the Metrics and Glyph enums of ToneRewriteComposer.swift).

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

abstract final class ToneRewriteComposerMetrics {
  static const width = 354.0, height = 332.0, radius = 30.0;

  /// Inset of the chips and of the field from the panel's edge.
  static const inset = 14.0;
  static const barHeight = 52.0, stageHeight = 176.0;
  static const bubbleMax = 258.0,
      bubblePadX = 15.0,
      bubblePadY = 10.0,
      bubbleRadius = 19.0;
  static const bubbleText = 15.0, bubbleLine = 19.9, lineSpacing = 2.0;
  static const chipHeight = 32.0,
      chipGap = 8.0,
      chipsTop = barHeight + stageHeight,
      chipsHeight = chipHeight + 2;
  static const fieldTop = chipsTop + chipsHeight + 12,
      fieldHeight = 44.0,
      fieldRadius = 14.0;
  static const fieldWidth = width - 2 * inset;
  static const sendSize = 30.0;
  static const textWidth = fieldWidth - 14 - 8 - sendSize - 7;

  /// One pass of the band of light, and of the star's pulse, in seconds.
  static const shimmer = 1.1, band = 80.0, sweep = 360.0;
  static const writeDelay = .2, writeStep = 2, writeTick = .04;

  /// Share of a finger's travel the bubble follows, and the travel that turns the page.
  static const pullShare = .4, swipeDistance = 40.0, slop = 8.0;

  /// Seconds the bubble shimmers before the result is written.
  static const thinkTime = 1.25;

  // autoPlay loop, in seconds from its start.
  static const driftAt = .8, drift = 1.4, driftBack = .6;
  static const pressAt = 2.65, chooseAt = 2.85;
  static const swipeAt = 6.6, swipeTime = .25, swipeReach = 38.0;
  static const cancelPressAt = 7.5, cancelAt = 7.7;
  static const double loop = 9.0;

  /// After the sheet is left at rest, the loop waits this long before it starts again.
  static const resume = 3.0;
}

abstract final class ToneRewriteComposerPalette {
  static final blue = rgb(0x2D7FF9);
  static final action = rgb(0x1A73F0);
  static final ink = rgb(0x1C1E21);
  static final placeholder = rgb(0x8A8F99);
  static final applyOff = rgb(0xAEBBD2);
  static final sendOff = rgb(0xDBE3F1);
  static final shimmerBase = rgb(0xCFDCF7);
  static final chipPicked = rgb(0xE1EDFF);
  static final chipLine = const Color.fromRGBO(30, 50, 110, .07);
  static final panelTop = rgb(0xE9F2FF), panelBottom = rgb(0xF3ECFB);
  static final sparkEnd = rgb(0xA35CFF);
  static final shadow = const Color.fromRGBO(52, 72, 130, .2);
  static final fieldShadow = const Color.fromRGBO(52, 72, 130, .08);
  static final backdrop = rgb(0xD3DAEB);
}

enum ToneRewriteComposerIcon { pencil, check, smile, shrink, heart }

class ToneRewriteComposerTone {
  const ToneRewriteComposerTone(this.label, this.icon);
  final String label;
  final ToneRewriteComposerIcon icon;

  static const defaults = [
    ToneRewriteComposerTone('Rephrase', ToneRewriteComposerIcon.pencil),
    ToneRewriteComposerTone('Fix grammar', ToneRewriteComposerIcon.check),
    ToneRewriteComposerTone('Make funnier', ToneRewriteComposerIcon.smile),
    ToneRewriteComposerTone('Shorter', ToneRewriteComposerIcon.shrink),
    ToneRewriteComposerTone('Make supportive', ToneRewriteComposerIcon.heart),
  ];
}

/// Outlines, the same strings in the three stacks: 20 pt boxes, and 14 pt boxes for the chips.
abstract final class TrcGlyph {
  static final spark = _path(
    'M 8.4 3.6 C 8.4 9.06 10.74 11.4 16.2 11.4 C 10.74 11.4 8.4 13.74 8.4 19.2 C 8.4 13.74 6.06 11.4 0.6 11.4 C 6.06 11.4 8.4 9.06 8.4 3.6 Z M 16.4 0.8 C 16.4 3.18 17.42 4.2 19.8 4.2 C 17.42 4.2 16.4 5.22 16.4 7.6 C 16.4 5.22 15.38 4.2 13 4.2 C 15.38 4.2 16.4 3.18 16.4 0.8 Z',
  );
  static final star = _path(
    'M 10 1.4 C 10 7.42 12.58 10 18.6 10 C 12.58 10 10 12.58 10 18.6 C 10 12.58 7.42 10 1.4 10 C 7.42 10 10 7.42 10 1.4 Z',
  );
  static final arrow = _path('M 10 15.2 L 10 5 M 5.8 9.2 L 10 5 L 14.2 9.2');
  static final again = _path(
    'M 4.01 8.4 C 4.69 5.88 6.86 4.05 9.46 3.82 C 12.06 3.6 14.52 5.02 15.62 7.38 M 12.95 6.02 L 15.62 7.38 M 16.29 4.46 L 15.62 7.38 M 15.99 11.6 C 15.31 14.12 13.14 15.95 10.54 16.18 C 7.94 16.4 5.48 14.98 4.38 12.62 M 7.05 13.98 L 4.38 12.62 M 3.71 15.54 L 4.38 12.62',
  );
  static final tones = {
    ToneRewriteComposerIcon.pencil: _path(
      'M 2.6 11.4 L 2.6 9.2 L 9.5 2.3 L 11.7 4.5 L 4.8 11.4 Z M 8 3.8 L 10.2 6',
    ),
    ToneRewriteComposerIcon.check: _path('M 2.4 7.5 L 5.4 10.5 L 11.6 3.7'),
    ToneRewriteComposerIcon.smile: _path(
      'M 12.4 7 C 12.4 9.98 9.98 12.4 7 12.4 C 4.02 12.4 1.6 9.98 1.6 7 C 1.6 4.02 4.02 1.6 7 1.6 C 9.98 1.6 12.4 4.02 12.4 7 Z M 5.2 5.9 L 5.21 5.9 M 8.8 5.9 L 8.81 5.9 M 9.63 8.33 C 9.15 9.35 8.13 10 7 10 C 5.87 10 4.85 9.35 4.37 8.33',
    ),
    ToneRewriteComposerIcon.shrink: _path(
      'M 1.2 7 L 5.8 7 M 3.6 4.6 L 6 7 L 3.6 9.4 M 12.8 7 L 8.2 7 M 10.4 4.6 L 8 7 L 10.4 9.4',
    ),
    ToneRewriteComposerIcon.heart: _path(
      'M 7 11.9 C 7 11.9 1.9 8.9 1.9 5.4 C 1.9 3.7 3.2 2.5 4.7 2.5 C 5.7 2.5 6.5 3 7 3.8 C 7.5 3 8.3 2.5 9.3 2.5 C 10.8 2.5 12.1 3.7 12.1 5.4 C 12.1 8.9 7 11.9 7 11.9 Z',
    ),
  };

  /// "M x y L x y C x1 y1 x2 y2 x y Z": absolute commands, separated by spaces.
  static Path _path(String d) {
    final path = Path();
    var command = 'M';
    final n = <double>[];
    for (final token in d.split(' ')) {
      final number = double.tryParse(token);
      if (number == null) {
        command = token;
        n.clear();
        if (command == 'Z') path.close();
        continue;
      }
      n.add(number);
      if (command == 'M' && n.length == 2) {
        path.moveTo(n[0], n[1]);
      } else if (command == 'L' && n.length == 2) {
        path.lineTo(n[0], n[1]);
      } else if (command == 'C' && n.length == 6) {
        path.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
      } else {
        continue;
      }
      n.clear();
    }
    return path;
  }
}

/// A SwiftUI animation: an interpolating spring (mass 1) or a timed curve.
class TrcCurve {
  const TrcCurve.spring(this.stiffness, this.damping)
    : duration = 0,
      curve = null;
  const TrcCurve.timing(this.duration, this.curve) : stiffness = 0, damping = 0;

  final double stiffness, damping, duration;
  final Curve? curve;

  bool get isSpring => curve == null;

  /// How long it moves (springs: until the envelope is under a thousandth).
  double get length {
    if (!isSpring) return duration;
    final w0 = math.sqrt(stiffness), zeta = damping / (2 * w0);
    return 7 / (math.min(zeta, 1) * w0);
  }

  static const size = TrcCurve.spring(240, 21);
  static const pull = TrcCurve.spring(300, 24);
  static const dot = TrcCurve.spring(380, 20);
  static TrcCurve ease(double seconds) =>
      TrcCurve.timing(seconds, Curves.easeOut);
  static TrcCurve easeInOut(double seconds) =>
      TrcCurve.timing(seconds, Curves.easeInOut);
  static const press = TrcCurve.timing(.13, Cubic(.23, 1, .32, 1));
  static const fade = TrcCurve.timing(.13, Curves.easeOut);
  static const answer = TrcCurve.timing(.2, Cubic(.23, 1, .32, 1));
}

/// One animated number in closed form: read at any clock time; a retarget keeps a spring's speed.
class TrcValue {
  TrcValue(double value) : _from = value, _to = value;

  double _from, _to, _velocity = 0, _start = 0;
  TrcCurve? _curve;

  double get target => _to;
  double get end =>
      _curve == null ? 0 : _start + _curve!.length * (_curve!.isSpring ? 2 : 1);

  double at(double now) => _sample(now, false);

  double _sample(double now, bool speed) {
    final c = _curve;
    if (c == null) return speed ? 0 : _to;
    final tau = now - _start;
    if (!c.isSpring) {
      if (speed) return 0;
      if (tau <= 0) return _from;
      if (tau >= c.duration) return _to;
      return _from + (_to - _from) * c.curve!.transform(tau / c.duration);
    }
    if (tau <= 0) return speed ? _velocity : _from;
    if (tau > c.length * 2) return speed ? 0 : _to;
    final w0 = math.sqrt(c.stiffness);
    final zeta = c.damping / (2 * w0);
    final a = _from - _to;
    if (zeta < 1) {
      final wd = w0 * math.sqrt(1 - zeta * zeta);
      final b = (_velocity + zeta * w0 * a) / wd;
      final e = math.exp(-zeta * w0 * tau);
      final co = math.cos(wd * tau), sn = math.sin(wd * tau);
      return speed
          ? e * ((b * wd - zeta * w0 * a) * co - (a * wd + zeta * w0 * b) * sn)
          : _to + e * (a * co + b * sn);
    }
    final b = _velocity + w0 * a;
    final e = math.exp(-w0 * tau);
    return speed ? e * (b - w0 * (a + b * tau)) : _to + e * (a + b * tau);
  }

  void set(double value) {
    _curve = null;
    _from = _to = value;
    _velocity = 0;
  }

  /// Animates to [target] from wherever it is at [now], after [delay]; returns when it stops.
  double animate(
    double target,
    double now,
    TrcCurve curve, {
    double delay = 0,
  }) {
    if (target == _to) return now;
    final v = _sample(now, false), speed = _sample(now, true);
    _from = v;
    _velocity = curve.isSpring ? speed : 0;
    _to = target;
    _start = now + delay;
    _curve = curve;
    return end;
  }
}
