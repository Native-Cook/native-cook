import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Swift's `Metrics`: the panel, the card at rest and docked, timings (seconds).
abstract final class DockingPromptCardMotion {
  static const width = 350.0, height = 440.0, radius = 32.0, margin = 16.0;

  static const cardX = 18.0,
      cardY = 114.0,
      cardWidth = 314.0,
      cardHeight = 200.0,
      cardRadius = 20.0;
  static const dockX = 14.0,
      dockY = 374.0,
      dockWidth = 322.0,
      dockHeight = 52.0,
      dockRadius = 26.0;

  static const fieldX = 16.0,
      fieldY = 100.0,
      fieldWidth = 282.0,
      fieldHeight = 84.0,
      fieldRadius = 12.0;
  static const headingY = 50.0, headingGap = 5.0, iconInset = 22.0;

  static const line = 20.0,
      gap = 4.0,
      textX = 14.0,
      textY = 12.0,
      dockTextX = 50.0,
      textWidth = 222.0;
  static const caretRoom = 4.0;

  static const bubbleTop = 20.0,
      bubbleMax = 260.0,
      bubblePadX = 14.0,
      bubblePadY = 8.0;

  static const typeAt = .8,
      key = .06,
      sendAfter = .5,
      loop = 9.0,
      resumeAfter = 3.0;
  static const rhythm = [1.0, .72, 1.3, .85, 1.12, .64, 1.42, .95];
  static const thinkAfter = .5, backAfter = 2.9, revealAfter = .35;
  static const blink = .53,
      press = .12,
      fade = .25,
      tintHold = .45,
      tintFade = .4;
  static const pulse = .45, pulseStagger = .15;
  static const reveal = .9,
      revealSpan = .35,
      revealBlur = 5.0,
      revealShift = 6.0;
  static const flyArc = 18.0, flyScale = .05;

  static const script = 'Help me plan a product launch';
  static const heading = 'What are you working on?';
  static const placeholder = 'Ask me anything';
  static const assistant = 'AI Assistant';

  // SwiftUI's interpolatingSpring(stiffness:damping:) as (stiffness, damping ratio).
  static final dock = DockMotion.spring(150, 19 / (2 * math.sqrt(150)));
  static final fly = DockMotion.spring(130, 17 / (2 * math.sqrt(130)));
  static final swap = DockMotion.spring(500, 24 / (2 * math.sqrt(500)));
  static final pop = DockMotion.spring(420, 22 / (2 * math.sqrt(420)));

  /// The script's keys: (time, text so far), then the press and the send.
  static final keys = () {
    final out = <(double, String)>[];
    var at = typeAt;
    for (var i = 0; i < script.length; i++) {
      out.add((at, script.substring(0, i + 1)));
      at += key * rhythm[i % rhythm.length];
    }
    return out;
  }();
  static final sendAt =
      keys.last.$1 +
      key * rhythm[(script.length - 1) % rhythm.length] +
      sendAfter;
  static final pressAt = sendAt - press;

  static double lerp(double a, double b, double t) => a + (b - a) * t;

  /// Where the sentence starts inside the panel while the card is at [p].
  static Offset textOrigin(double p) => Offset(
    lerp(cardX, dockX, p) + lerp(fieldX, 0, p) + lerp(textX, dockTextX, p),
    lerp(cardY, dockY, p) +
        lerp(fieldY, 0, p) +
        lerp(textY, (dockHeight - line) / 2, p),
  );

  static List<String> words(String v) =>
      v.split(' ').where((w) => w.isNotEmpty).toList();
}

typedef _M = DockingPromptCardMotion;

/// How a value moves to a new target: a spring (stiffness, damping ratio), a timed curve, or at once.
class DockMotion {
  const DockMotion.spring(this.stiffness, this.ratio)
    : curve = null,
      duration = 0;
  const DockMotion.ease(this.curve, this.duration) : stiffness = 0, ratio = 0;
  const DockMotion.none()
    : curve = null,
      duration = 0,
      stiffness = 0,
      ratio = 0;

  final double stiffness, ratio, duration;
  final Curve? curve;

  bool get isSpring => stiffness > 0;
  static const easeOut = DockMotion.ease(Curves.easeOut, .25);
  static const quickOut = DockMotion.ease(Curves.easeOut, .15);
  static const pressDown = DockMotion.ease(Curves.easeOut, _M.press);
  static const linearReveal = DockMotion.ease(Curves.linear, _M.reveal);
  static const tap = DockMotion.ease(easeOutStrong, .13);
}

/// One animated number, closed form in time: retargeting keeps a spring's velocity, a curve starts
/// from where the value is.
class DockChannel {
  DockChannel(double v) : _from = v, _to = v;

  double _from, _to, _at = -1e9, _v = 0;
  DockMotion _m = const DockMotion.none();

  double get target => _to;

  double value(double t) {
    final u = t - _at;
    final m = _m;
    if (m.isSpring) {
      return spring(
        _from,
        _to,
        u,
        velocity: _v,
        stiffness: m.stiffness,
        damping: m.ratio,
      );
    }
    final c = m.curve;
    if (c == null || u >= m.duration) return _to;
    if (u <= 0) return _from;
    return _from + (_to - _from) * c.transform(u / m.duration);
  }

  void animate(double target, double t, DockMotion m) {
    if (target == _to) return;
    final v = value(t);
    _v = m.isSpring && _m.isSpring ? (value(t) - value(t - 1e-3)) / 1e-3 : 0;
    _from = v;
    _to = target;
    _at = t;
    _m = m;
  }

  void jump(double v) {
    _from = _to = v;
    _m = const DockMotion.none();
    _v = 0;
  }

  bool settled(double t) {
    final m = _m;
    if (m.isSpring)
      return t - _at >
          springSettleTime(stiffness: m.stiffness, damping: m.ratio);
    return t - _at >= m.duration;
  }
}

/// Everything the card shows, as events at times: replayed for a still, stepped live.
class DockingModel {
  DockingModel({this.reduced = false});

  bool reduced;
  String text = '';
  double lastEdit = -100, caretChange = -100;

  /// Per word of [text]: when its violet tint started to fade (in the future while it is fresh).
  final untintAt = <double>[];
  List<String> words = const [];

  bool busy = false;
  double? sendAt;
  int _stage = 0;
  double busyEnd = -100;
  String sent = '';
  Offset from = Offset.zero;

  final dock = DockChannel(0),
      fly = DockChannel(0),
      ready = DockChannel(0),
      arrow = DockChannel(.5);
  final bubble = DockChannel(0),
      thinking = DockChannel(0),
      reveal = DockChannel(1),
      placeholder = DockChannel(1);

  bool _pressed = false;
  bool get isReady => text.trim().isNotEmpty;

  List<DockChannel> get channels => [
    dock,
    fly,
    ready,
    arrow,
    bubble,
    thinking,
    reveal,
    placeholder,
  ];

  bool settled(double t) =>
      sendAt == null && channels.every((c) => c.settled(t));

  void _arrowTo(double t, DockMotion m) =>
      arrow.animate(isReady || reduced ? (_pressed ? .86 : 1) : .5, t, m);

  void edit(String v, double t) {
    if (v == text) return;
    final next = _M.words(v);
    final prevLast = words.length - 1;
    final tints = <double>[];
    for (var i = 0; i < next.length; i++) {
      if (i == next.length - 1) {
        tints.add(t + _M.tintHold);
      } else if (i < untintAt.length) {
        tints.add(i == prevLast ? math.min(untintAt[i], t) : untintAt[i]);
      } else {
        tints.add(-100);
      }
    }
    untintAt
      ..clear()
      ..addAll(tints);
    final wasReady = isReady, wasEmpty = words.isEmpty;
    text = v;
    words = next;
    lastEdit = caretChange = t;
    if (isReady != wasReady) {
      final m = reduced ? DockMotion.quickOut : _M.swap;
      ready.animate(isReady ? 1 : 0, t, m);
      _arrowTo(t, m);
    }
    if (words.isEmpty != wasEmpty) {
      placeholder.animate(
        words.isEmpty ? 1 : 0,
        t,
        words.isEmpty ? DockMotion.easeOut : const DockMotion.none(),
      );
    }
  }

  /// Violet share of word [i] at [t].
  double tint(int i, double t) {
    if (i >= untintAt.length) return 0;
    final u = t - untintAt[i];
    if (u < 0) return 1;
    return 1 - Curves.easeOut.transform(clamp01(u / _M.tintFade));
  }

  void pressArrow(double t) {
    _pressed = true;
    _arrowTo(t, DockMotion.pressDown);
  }

  /// Sends the field's words. False when there is nothing to send or a message is on its way.
  bool send(double t) {
    final message = words.join(' ');
    if (message.isEmpty || busy) return false;
    busy = true;
    sendAt = t;
    _stage = 0;
    from = _M.textOrigin(dock.target);
    sent = message;
    _pressed = false;
    edit('', t);
    return true;
  }

  static const _stages = [
    0.0,
    .02,
    .02 + _M.thinkAfter,
    .02 + _M.backAfter,
    .02 + _M.backAfter + _M.fade,
  ];
  static const _revealStage = .02 + _M.backAfter + _M.fade + _M.revealAfter;

  /// Applies what follows a send up to [t], each step at its own time.
  void advance(double t) {
    final s = sendAt;
    if (s == null) return;
    while (true) {
      final at = s + (_stage < _stages.length ? _stages[_stage] : _revealStage);
      if (t < at) return;
      switch (_stage) {
        case 0:
          bubble.animate(
            1,
            at,
            reduced ? DockMotion.easeOut : const DockMotion.none(),
          );
        case 1:
          fly.animate(1, at, reduced ? const DockMotion.none() : _M.fly);
          dock.animate(1, at, reduced ? const DockMotion.none() : _M.dock);
          reveal.animate(0, at, DockMotion.easeOut);
        case 2:
          thinking.animate(1, at, reduced ? DockMotion.easeOut : _M.pop);
        case 3:
          thinking.animate(0, at, DockMotion.easeOut);
          bubble.animate(0, at, DockMotion.easeOut);
        case 4:
          dock.animate(0, at, reduced ? const DockMotion.none() : _M.dock);
          fly.animate(0, at, reduced ? const DockMotion.none() : _M.fly);
        default:
          reveal.animate(
            1,
            at,
            reduced ? DockMotion.easeOut : DockMotion.linearReveal,
          );
          busy = false;
          busyEnd = at;
          sendAt = null;
          return;
      }
      _stage++;
    }
  }

  /// Back to the resting card at once.
  void reset(double t) {
    busy = false;
    sendAt = null;
    _pressed = false;
    for (final c in [thinking, bubble, fly, dock]) {
      c.jump(0);
    }
    reveal.jump(1);
    edit('', t);
    arrow.jump(isReady || reduced ? 1 : .5);
  }

  /// Caret opacity: solid while keys arrive, then blinking every [DockingPromptCardMotion.blink] s.
  double caret(double t) {
    final u = math.max(0.0, t - caretChange);
    final k = (u / _M.blink).floor();
    final on = k.isEven ? 1.0 : 0.0;
    final f = u - k * _M.blink;
    if (k == 0 || f >= .08) return on;
    return 1 - on + (on - (1 - on)) * Curves.easeOut.transform(f / .08);
  }
}

/// The autoplay script played into [m] from [from] (exclusive) to [to] (inclusive), loop-relative
/// times shifted by [origin].
void playScript(
  DockingModel m,
  double from,
  double to,
  double origin,
  void Function(String) onText,
) {
  for (final (at, text) in _M.keys) {
    if (at > from && at <= to) {
      m.edit(text, origin + at);
      onText(text);
    }
  }
  if (_M.pressAt > from && _M.pressAt <= to) m.pressArrow(origin + _M.pressAt);
  if (_M.sendAt > from && _M.sendAt <= to) {
    if (m.send(origin + _M.sendAt)) onText('');
  }
}
