import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

abstract final class GrowingComposerPillMetrics {
  static const panelWidth = 350.0;
  static const panelHeight = 420.0;
  static const panelRadius = 40.0;

  static const width = 320.0;

  /// Height of the single-line pill and of the status pill.
  static const pill = 48.0;
  static const statusWidth = 140.0;
  static const cardRadius = 22.0;

  static const fontSize = 16.0;
  static const line = 21.0;
  static const maxLines = 6;

  static const padTop = 13.5;
  static const padX = 18.0;

  /// Where the text starts while it shares the pill with the buttons.
  static const inlineX = 46.0;
  static const inlineWidth = width - inlineX * 2;
  static const fullWidth = width - padX * 2;

  /// The card opens this much before the text would touch the button on the right.
  static const wrapMargin = 8.0;

  /// Everything in the open card that is not text: the padding above it and the row of buttons.
  static const chrome = 67.0;
  static const caretHeight = 19.0;
  static const caretRoom = 3.0;
  static const buttonInset = 24.0;
  static const sendSize = 30.0;
  static const swapScale = .4;
  static const pressScale = .86;

  static const growStiffness = 260.0;
  static const growDamping = 24.0;
  static const swapStiffness = 420.0;
  static const swapDamping = 24.0;

  // The autoPlay loop, in seconds from its start.
  static const caretAt = .5;
  static const typeAt = .8;
  static const typeSpan = 4.5;
  static const slowestKey = .06;
  static const pressAt = 5.75;
  static const sendAt = 5.87;
  static const loop = 9.4;
  static const fade = .22;
  static const statusFade = .12;
  static const collapseAfter = .26;
  static const thinkFor = 1.87;
  static const shimmerDelay = .25;
  static const shimmerSweep = .8;
  static const resumeAfter = 3.0;

  static TextStyle textStyle(Color color) =>
      typeStyle(fontSize, color, lineHeight: line);

  static double naturalWidth(String text) =>
      textPainter(text, typeStyle(fontSize, const Color(0xFF000000))).width;

  /// Seconds after typing starts at which each letter lands: uneven like a person's typing (a beat
  /// after a space, a pause after punctuation) but the same every time.
  static List<double> rhythm(String script) {
    const jitter = [0, .45, -.2, .6, .1, -.3, .75];
    final weights = <double>[];
    String? previous;
    for (var i = 0; i < script.length; i++) {
      var w = 1 + jitter[i % jitter.length].toDouble();
      if (previous == ' ') w += .6;
      if (previous != null && ',.?!'.contains(previous)) w += 3.2;
      weights.add(i == 0 ? 0 : w);
      previous = script[i];
    }
    final total = weights.fold(0.0, (a, b) => a + b);
    final unit = math.min(typeSpan / math.max(total, 1), slowestKey);
    var at = 0.0;
    return [for (final w in weights) at += w * unit];
  }

  /// Opacity of one status letter while the band of light, [sweep] 0…1 across the word, passes it.
  static double shimmer(int index, int count, double sweep) {
    if (sweep < 0 || count == 0) return 1;
    final x = (index + .5) / count;
    final centre = -.25 + 1.5 * sweep;
    final d = (x - centre) / .2;
    return 1 - .72 * math.exp(-d * d);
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

  /// Breaks [text] into lines no wider than [width], word by word; a space typed at the end of a
  /// line hangs past it.
  static List<String> wrap(String text, double width) {
    final lines = <String>[];
    for (final paragraph in text.split('\n')) {
      var line = '';
      final words = paragraph.split(' ');
      for (var i = 0; i < words.length; i++) {
        final word = words[i];
        final candidate = i == 0 ? word : '$line $word';
        if (i > 0 && word.isNotEmpty && naturalWidth(candidate) > width) {
          lines.add(line);
          line = word;
        } else {
          line = candidate;
        }
      }
      lines.add(line);
    }
    return lines;
  }
}

typedef _K = GrowingComposerPillMetrics;

/// One animated value: a SwiftUI animation retargeted from where it stands (timing curve or
/// `interpolatingSpring`), read as a closed form of the time.
class GrowingComposerPillSlot {
  GrowingComposerPillSlot(double value) : _from = value, _to = value;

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

  void move(
    double target,
    double now,
    bool reduced,
    double stiffness,
    double damping,
  ) => reduced
      ? timing(target, now, Curves.easeOut, .2)
      : springTo(target, now, stiffness, damping);
}

enum GrowingComposerPillPhase { compose, sending, thinking }

/// Everything the composer shows. The script and a person drive it the same way, so a preview is
/// the script's moments replayed.
class GrowingComposerPillModel {
  GrowingComposerPillModel(this.script) : keys = _K.rhythm(script);

  final String script;
  final List<double> keys;
  bool reduced = false;
  bool playing = false;

  /// The visible text: what the script typed while [playing], else the field's value.
  String text = '';
  bool caretOn = false;
  double lastKey = -1e9, thinkingSince = -1e9;
  var phase = GrowingComposerPillPhase.compose;
  double? collapseAt, composeAt;

  /// 1 while the card is open (text above, buttons on their own row).
  final open = GrowingComposerPillSlot(0);
  final height = GrowingComposerPillSlot(_K.pill);
  final width = GrowingComposerPillSlot(_K.width);
  final mic = GrowingComposerPillSlot(1);
  final send = GrowingComposerPillSlot(0);
  final editor = GrowingComposerPillSlot(1);
  final status = GrowingComposerPillSlot(0);
  final press = GrowingComposerPillSlot(0);

  List<String> lines = const [''];

  bool get hasText => text.isNotEmpty;

  bool get expanded =>
      phase != GrowingComposerPillPhase.thinking &&
      (text.contains('\n') ||
          _K.naturalWidth(text) > _K.inlineWidth - _K.wrapMargin);

  bool settled(double now) =>
      collapseAt == null &&
      composeAt == null &&
      [
        open,
        height,
        width,
        mic,
        send,
        editor,
        status,
        press,
      ].every((s) => s.settled(now));

  void _layout(double now, {required bool swap}) {
    final e = expanded;
    final rows = _K.wrap(
      text,
      (e ? _K.fullWidth : _K.inlineWidth) - (playing ? _K.caretRoom : 0),
    );
    lines = rows.length > _K.maxLines
        ? rows.sublist(rows.length - _K.maxLines)
        : rows;
    final thinking = phase == GrowingComposerPillPhase.thinking;
    final h = e
        ? math.min(lines.length, _K.maxLines) * _K.line + _K.chrome
        : _K.pill;
    open.move(e ? 1 : 0, now, reduced, _K.growStiffness, _K.growDamping);
    height.move(h, now, reduced, _K.growStiffness, _K.growDamping);
    width.move(
      thinking ? _K.statusWidth : _K.width,
      now,
      reduced,
      _K.growStiffness,
      _K.growDamping,
    );
    final m = !hasText && !thinking ? 1.0 : 0.0,
        s = hasText && !thinking ? 1.0 : 0.0;
    if (swap) {
      mic.move(m, now, reduced, _K.swapStiffness, _K.swapDamping);
      send.move(s, now, reduced, _K.swapStiffness, _K.swapDamping);
    } else {
      if (mic.target != m) mic.jump(m);
      if (send.target != s) send.jump(s);
    }
  }

  void write(String value, double now) {
    final had = hasText;
    text = value;
    lastKey = now;
    _layout(now, swap: had != hasText);
  }

  void showCaret(double now) {
    caretOn = true;
    lastKey = now;
  }

  void setPress(bool down, double now) =>
      press.timing(down ? 1 : 0, now, Curves.easeOut, .12);

  /// Back to an empty composing field at once (a take-over, a restart).
  void reset(double now) {
    text = '';
    caretOn = false;
    press.jump(0);
    collapseAt = composeAt = null;
    if (phase != GrowingComposerPillPhase.compose) {
      phase = GrowingComposerPillPhase.compose;
      editor.jump(1);
      status.jump(0);
    }
    _layout(now, swap: true);
  }

  /// The send: the text fades to grey, then collapses into the status pill.
  bool submit(double now) {
    if (phase != GrowingComposerPillPhase.compose || text.trim().isEmpty)
      return false;
    phase = GrowingComposerPillPhase.sending;
    editor.timing(0, now, Curves.easeOut, _K.fade);
    collapseAt = now + _K.collapseAfter;
    return true;
  }

  /// Runs the send's own timers that are due by [now].
  void tick(double now) {
    final c = collapseAt;
    if (c != null && c <= now) {
      collapseAt = null;
      text = '';
      caretOn = false;
      thinkingSince = c;
      phase = GrowingComposerPillPhase.thinking;
      status.timing(1, c, Curves.easeOut, _K.fade, _K.statusFade);
      _layout(c, swap: true);
      composeAt = c + _K.thinkFor;
    }
    final b = composeAt;
    if (b != null && b <= now) {
      composeAt = null;
      phase = GrowingComposerPillPhase.compose;
      // Coming back from the status, the field waits for the status to clear.
      editor.timing(1, b, Curves.easeOut, _K.fade, _K.statusFade);
      status.timing(0, b, Curves.easeOut, _K.statusFade);
      _layout(b, swap: false);
    }
  }

  /// Plays the script's moments in (from, to] of a loop that began at [loopStart].
  void playBetween(double from, double to, double loopStart) {
    bool due(double t) => t > from && t <= to;
    if (due(_K.caretAt)) showCaret(loopStart + _K.caretAt);
    for (var i = 0; i < keys.length; i++) {
      final t = _K.typeAt + keys[i];
      if (due(t)) write(script.substring(0, i + 1), loopStart + t);
    }
    if (due(_K.pressAt)) setPress(true, loopStart + _K.pressAt);
    if (due(_K.sendAt)) {
      setPress(false, loopStart + _K.sendAt);
      submit(loopStart + _K.sendAt);
    }
    tick(loopStart + to);
  }

  /// The composer as the loop stands at [t], replayed from rest with the previous loop behind it.
  static GrowingComposerPillModel at(
    String script,
    double t, {
    bool reduced = false,
  }) {
    const loop = _K.loop;
    final m = GrowingComposerPillModel(script)
      ..playing = true
      ..reduced = reduced;
    m
      ..playBetween(-1, loop, -loop)
      ..playBetween(-1, t, 0);
    return m;
  }
}
