import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

abstract final class GlowBorderChatbarMetrics {
  static const width = 350.0;
  static const height = 92.0;
  static const radius = 22.0;

  /// The border's canvas overflows the field by this much on every side to fit the bloom.
  static const bleed = 44.0;
  static const inset = 16.0;
  static const send = 34.0;
  static const fade = 40.0;

  /// Seconds the light takes to go around once at rest.
  static const lap = 3.5;
  static const boostLaps = 1.0;
  static const boost = 1.6;
  static const stillLap = .07;
  static final stretch = math.sqrt(width / height);
  static const veil = .5;

  // autoPlay (seconds): the prompt is typed, sent, and the bar rests until the loop closes.
  // The loop is a whole number of laps, so the light is back where it started.
  static const loop = 7.0;
  static const typeAt = .8;
  static const typeSpan = 2.0;
  static const sendAt = 3.25;
  static const pressSeconds = .13;
  static const resumeAfter = 4.0;
  static const ghostSeconds = .28;

  static const popStiffness = 320.0;
  static const popDamping = 18.0;

  /// Seconds between two letters of the typed prompt: uneven, and the same every loop.
  static const typeGaps = [.07, .055, .09, .06, .075, .05, .11, .065];

  /// When each letter of the prompt appears, in seconds from the start of the loop.
  static List<double> keyTimes(String prompt) {
    final at = <double>[];
    var t = 0.0;
    for (var i = 0; i < prompt.length; i++) {
      at.add(t);
      t += typeGaps[i % typeGaps.length];
    }
    final scale = math.min(1.0, typeSpan / math.max(t, .001));
    return [for (final a in at) typeAt + a * scale];
  }

  static double smooth(double t) {
    final u = clamp01(t);
    return u * u * (3 - 2 * u);
  }

  /// 0…1 over time: up in [rise] seconds, held, then down in [fall].
  static double envelope(double t, double rise, double hold, double fall) {
    if (t <= 0) return 0;
    if (t < rise) return smooth(t / rise);
    return 1 - smooth((t - rise - hold) / fall);
  }

  /// Direction, seen from the centre of the field, of the point [laps] of the way around its
  /// outline (clockwise from the middle of the top edge), measured in the gradient's stretched
  /// space. Turning the gradient by this angle makes the light travel at a constant speed.
  static double angleAt(double laps) {
    const halfW = width / 2, halfH = height / 2;
    final d = (laps - laps.floorToDouble()) * 2 * (width + height);
    var x = -halfW, y = -halfH;
    if (d < halfW) {
      x = d;
    } else if (d < halfW + height) {
      x = halfW;
      y = d - halfW - halfH;
    } else if (d < halfW + height + width) {
      x = halfW - (d - halfW - height);
      y = halfH;
    } else if (d < halfW + 2 * height + width) {
      y = halfH - (d - halfW - height - width);
    } else {
      x = d - 2 * height - width - 3 * halfW;
    }
    return math.atan2(y, x / stretch);
  }

  /// The drawn caret stays lit for a moment after a letter, then blinks once a second.
  static double caretOpacity(double sinceKey) => sinceKey % 1 < .55 ? 1 : 0;
}

/// One animated value: a SwiftUI animation retargeted from where it stands (timing curve or
/// `interpolatingSpring`), read as a closed form of the time.
class GlowBorderChatbarSlot {
  GlowBorderChatbarSlot(double value) : _from = value, _to = value;

  double _from, _to, _start = -1e9;
  bool _spring = false;
  Curve _curve = Curves.linear;
  double _duration = 1, _stiffness = 1, _damping = 1;

  double get target => _to;

  double at(double now) {
    if (_from == _to) return _to;
    final time = now - _start;
    if (time <= 0) return _from;
    if (_spring)
      return spring(_from, _to, time, stiffness: _stiffness, damping: _damping);
    return _from + (_to - _from) * _curve.transform(clamp01(time / _duration));
  }

  bool settled(double now) =>
      _from == _to ||
      now - _start >=
          (_spring
              ? springSettleTime(stiffness: _stiffness, damping: _damping)
              : _duration);

  void jump(double v) {
    _from = v;
    _to = v;
  }

  void timing(
    double target,
    double now,
    Curve curve,
    double duration, [
    double delay = 0,
  ]) {
    if (target == _to) return;
    _from = at(now);
    _to = target;
    _start = now + delay;
    _spring = false;
    _curve = curve;
    _duration = duration;
  }

  void springTo(double target, double now, double stiffness, double damping) {
    if (target == _to) return;
    _from = at(now);
    _to = target;
    _start = now;
    _spring = true;
    _stiffness = stiffness;
    _damping = damping / (2 * math.sqrt(stiffness));
  }
}

/// What the bar shows: text, the moments the border reacts to, and the animated slots. The script
/// and a person write it the same way, so a preview is the script's moments replayed.
class GlowBorderChatbarModel {
  GlowBorderChatbarModel(this.prompt)
    : keys = GlowBorderChatbarMetrics.keyTimes(prompt);

  final String prompt;
  final List<double> keys;
  bool reduced = false;
  bool playing = false;

  String draft = '', ghost = '';
  double epoch = 0, flareAt = -1e9, boostAt = -1e9, keyAt = -1e9, sentAt = -1e9;
  bool _hasText = false;

  final placeholder = GlowBorderChatbarSlot(1);
  final armed = GlowBorderChatbarSlot(0);
  final scriptPress = GlowBorderChatbarSlot(0);

  bool get hasText => _hasText;

  bool settled(double now) =>
      placeholder.settled(now) &&
      armed.settled(now) &&
      scriptPress.settled(now) &&
      now - flareAt > 1.5 &&
      now - boostAt > 1.7 &&
      now - sentAt > GlowBorderChatbarMetrics.ghostSeconds;

  /// The text changed to [value] at [now] (typed by the script or a person, or cleared).
  void write(String value, double now) {
    draft = value;
    keyAt = now;
    final has = value.isNotEmpty;
    if (has == _hasText) return;
    _hasText = has;
    // The border flares whenever a prompt begins, whoever types it.
    if (has) {
      flareAt = now;
      placeholder.jump(0);
    } else {
      // It comes back after the sent text has lifted off.
      placeholder.timing(1, now, Curves.easeOut, .18, .15);
    }
    if (reduced) {
      armed.timing(has ? 1 : 0, now, Curves.easeOut, .15);
    } else {
      armed.springTo(
        has ? 1 : 0,
        now,
        GlowBorderChatbarMetrics.popStiffness,
        GlowBorderChatbarMetrics.popDamping,
      );
    }
  }

  /// Clears the field with the sent text lifting away, and sends the light on its fast lap.
  void submit(double now) {
    ghost = draft;
    sentAt = now;
    boostAt = now;
    write('', now);
  }

  void setScriptPress(bool down, double now) =>
      scriptPress.timing(down ? 1 : 0, now, easeOutStrong, .13);

  /// Plays the script's moments in (from, to] of a loop that began at [loopStart].
  void playBetween(double from, double to, double loopStart) {
    for (var i = 0; i < keys.length; i++) {
      final t = keys[i];
      if (t > from && t <= to) write(prompt.substring(0, i + 1), loopStart + t);
    }
    const s = GlowBorderChatbarMetrics.sendAt;
    if (s > from && s <= to) setScriptPress(true, loopStart + s);
    const e = s + GlowBorderChatbarMetrics.pressSeconds;
    if (e > from && e <= to) {
      setScriptPress(false, loopStart + e);
      submit(loopStart + e);
    }
  }

  /// The bar as the loop stands at [t], replayed from rest (with the previous loop's send behind it).
  static GlowBorderChatbarModel at(String prompt, double t) {
    const loop = GlowBorderChatbarMetrics.loop;
    final m = GlowBorderChatbarModel(prompt)..playing = true;
    m
      ..playBetween(-1, loop, -loop)
      ..playBetween(-1, t, 0);
    return m;
  }

  /// How far round the light is, in laps.
  double laps(double now) {
    if (reduced) return GlowBorderChatbarMetrics.stillLap;
    return (now - epoch) / GlowBorderChatbarMetrics.lap +
        GlowBorderChatbarMetrics.boostLaps *
            GlowBorderChatbarMetrics.smooth(
              (now - boostAt) / GlowBorderChatbarMetrics.boost,
            );
  }
}
