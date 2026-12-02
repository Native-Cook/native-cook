// Swipe Reply Composer — sizes, the loop's beats, colours and the closed-form animations
// (the Metrics / Springs / Script / Palette enums of SwipeReplyComposer.swift).

import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

abstract final class SwipeReplyComposerMetrics {
  static const panelWidth = 350.0, panelHeight = 412.0, panelRadius = 40.0;
  static const padX = 22.0;

  static const titleTop = 20.0, titleHeight = 30.0, roll = 8.0;

  static const answerTop = 68.0;
  static const answerWidth = panelWidth - padX * 2;
  static const paragraphGap = 16.0, answerSize = 15.0, answerLine = 22.0;

  /// The finger has to move this far before a swipe starts.
  static const slop = 12.0;

  /// The pull approaches this distance but never reaches it.
  static const pullLimit = 110.0, resistance = .55;

  /// Pull at which the reply arrow pops in and a release quotes the paragraph.
  static const threshold = 44.0;

  /// Where autoPlay's swipe ends.
  static const scriptPull = 56.0;
  static const arrowSize = 28.0, arrowHint = .55;
  static const barWidth = 2.5, barGap = 10.0;

  /// How much the other paragraphs fade.
  static const dim = .68;

  static const composerX = 18.0;
  static const composerWidth = panelWidth - composerX * 2;
  static const composerTop = 352.0, composerGap = 6.0;
  static const plusSize = 38.0, fieldHeight = 40.0, fieldPadX = 14.0;
  static const fieldFont = 15.0, sendSize = 30.0, sendSlot = 40.0;
  static const branchWidth = 78.0, branchScale = .6;
  static const fieldWide = composerWidth - plusSize - composerGap;
  static const fieldNarrow = fieldWide - branchWidth - composerGap;
  static const pressScale = .86, clearRise = 6.0;

  static const quoteHeight = 36.0, quoteRadius = 14.0;
  static const quoteTop = composerTop - 8 - quoteHeight;

  /// Hidden, the preview sits this far down, behind the composer.
  static const quoteDrop = 26.0, quoteFly = 70.0;

  /// The paragraph's offset for a finger that has moved [distance] to the right.
  static double resist(double distance) {
    final travelled = math.max(0.0, distance) * resistance;
    return (1 - 1 / (travelled / pullLimit + 1)) * pullLimit;
  }
}

/// The autoPlay loop, seconds from its start.
abstract final class SwipeReplyComposerScript {
  static const swipeAt = .8;
  static const drag = .65, armAfter = .3, releaseAfter = .95;
  static const caretAt = 2.5, typeAt = 2.7;
  static const typeSpan = 1.0, slowestKey = .075;
  static const sendAt = 4.3, secondSwipeAt = 5.3, dismissAt = 7.3;
  static const double loop = 8.8;

  static const press = .12, fade = .2, roll = .3, fly = .28;

  /// After the last touch, autoPlay waits this long.
  static const resumeAfter = 3.0;

  /// Seconds after typing starts at which each letter of [script] lands: uneven like a person's
  /// typing (a beat after a space, a pause after punctuation) but the same every time.
  static List<double> rhythm(String script) {
    const jitter = [0, .45, -.2, .6, .1, -.3, .75];
    final weights = <double>[];
    String? previous;
    final chars = script.runes.map(String.fromCharCode).toList();
    for (var i = 0; i < chars.length; i++) {
      var weight = 1 + jitter[i % jitter.length];
      if (previous == ' ') weight += .6;
      if (previous != null && ',.?!'.contains(previous)) weight += 3.2;
      weights.add(i == 0 ? 0 : weight.toDouble());
      previous = chars[i];
    }
    final sum = weights.fold(0.0, (a, b) => a + b);
    final unit = math.min(typeSpan / math.max(sum, 1), slowestKey);
    var at = 0.0;
    return [for (final w in weights) at += w * unit];
  }

  /// Solid while keys are landing; after half a second without one it blinks like the system caret.
  static double blink(double idle) {
    if (idle <= .5) return 1;
    final t = (idle - .5) % 1;
    if (t < .12) return 1 - t / .12;
    if (t < .5) return 0;
    if (t < .62) return (t - .5) / .12;
    return 1;
  }
}

abstract final class SwipeReplyComposerPalette {
  static final panel = rgb(0x1E1E1C);
  static final raised = rgb(0x282826);
  static final field = rgb(0x2E2E2B);
  static final sendIdle = rgb(0x3A3A37);
  static final ink = rgb(0xECEAE4);
  static final quote = rgb(0xC9C7C1);
  static final mute = rgb(0x8A8A86);
  static final coral = rgb(0xE8743B);
  static final backdrop = rgb(0x111110);
}

/// A SwiftUI animation: an interpolating spring (mass 1) or a timed curve.
class SrcCurve {
  const SrcCurve.spring(this.stiffness, this.damping)
    : duration = 0,
      curve = null;
  const SrcCurve.timing(this.duration, this.curve) : stiffness = 0, damping = 0;

  final double stiffness, damping, duration;
  final Curve? curve;

  bool get isSpring => curve == null;

  /// How long it moves (springs: until the envelope is under a thousandth).
  double get length {
    if (!isSpring) return duration;
    final w0 = math.sqrt(stiffness), zeta = damping / (2 * w0);
    return 7 / (math.min(zeta, 1) * w0);
  }

  static const settle = SrcCurve.spring(300, 26);
  static const pop = SrcCurve.spring(520, 18);
  static const easeOut = SrcCurve.timing(.2, Curves.easeOut);
  static const easeIn = SrcCurve.timing(
    SwipeReplyComposerScript.fade,
    Curves.easeIn,
  );
  static const fade = SrcCurve.timing(
    SwipeReplyComposerScript.fade,
    Curves.easeOut,
  );
  static const press = SrcCurve.timing(
    SwipeReplyComposerScript.press,
    Curves.easeOut,
  );
  static const drag = SrcCurve.timing(
    SwipeReplyComposerScript.drag,
    Cubic(.2, .7, .3, 1),
  );
  static const roll = SrcCurve.timing(
    SwipeReplyComposerScript.roll,
    Cubic(.4, 0, .2, 1),
  );
  static const fly = SrcCurve.timing(
    SwipeReplyComposerScript.fly,
    Cubic(.4, 0, 1, 1),
  );
  static const button = SrcCurve.timing(.13, Cubic(.23, 1, .32, 1));
}

/// One animated number in closed form: read at any clock time; a retarget keeps the spring's speed.
class SrcValue {
  SrcValue(double value) : _from = value, _to = value;

  double _from, _to, _velocity = 0, _start = 0;
  SrcCurve? _curve;

  double get target => _to;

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

  /// Animates to [target] from wherever it is at [now]; returns when it stops moving.
  double animate(double target, double now, SrcCurve curve) {
    if (target == _to && _curve == null) return now;
    final v = _sample(now, false), speed = _sample(now, true);
    _from = v;
    _velocity = curve.isSpring ? speed : 0;
    _to = target;
    _start = now;
    _curve = curve;
    return now + curve.length;
  }
}
