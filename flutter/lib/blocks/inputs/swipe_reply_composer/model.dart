// Swipe Reply Composer — the panel's state on its own clock. SwiftUI's implicit animations become
// SrcValues retargeted where the Swift code changes state; its `Task.sleep` steps become timers fired
// at their own time, and the autoPlay loop is a list of beats fired as the loop time crosses them.

import 'dart:math' as math;

import 'motion.dart';

typedef _K = SwipeReplyComposerMetrics;
typedef _S = SwipeReplyComposerScript;

enum SrcPress { none, send, dismiss }

enum _Timer { finishSend, finishBranch, resume }

/// What the widget has to do for the model (haptics, callbacks) since it last looked.
enum SrcEvent { tick, impact, sent, quotedByHand, dismissedByHand, branched }

class SwipeReplyComposerModel {
  SwipeReplyComposerModel({required this.paragraphs, required this.script})
    : rhythm = _S.rhythm(script),
      act = List.generate(paragraphs.length, (_) => SrcValue(0)),
      quotedV = List.generate(paragraphs.length, (_) => SrcValue(0));

  final List<String> paragraphs;
  final String script;
  final List<double> rhythm;

  double clock = 0;
  double _busy = 0;
  bool reduced = false;

  /// True while autoPlay owns the panel.
  bool playing = false;
  double _loopStart = 0;

  String typed = '';

  /// The caller's field text when not playing (kept in step by the widget).
  String fieldText = '';
  bool focused = false;
  bool caretOn = false;
  double lastKey = -100;

  int? active;

  /// The paragraph that was pulled last: its offset springs back after it lets go.
  int lastActive = -1;
  final pull = SrcValue(0);
  bool armed = false;
  final armedV = SrcValue(0);
  final List<SrcValue> act, quotedV;
  int? quoted;
  final quoting = SrcValue(0);
  String quoteText = '';
  bool flying = false;
  final flyV = SrcValue(0);
  bool branched = false;
  final branchedV = SrcValue(0);
  bool clearing = false;
  final clearV = SrcValue(0);
  SrcPress pressed = SrcPress.none;
  final pressSend = SrcValue(0), pressDismiss = SrcValue(0);
  final hasTextV = SrcValue(0);
  final placeholderV = SrcValue(0);

  final _timers = <(double, _Timer)>[];
  final events = <SrcEvent>[];

  String get shown => playing ? typed : fieldText;
  bool get hasText => shown.isNotEmpty;
  double get progress => math.min(1, pull.at(clock) / _K.threshold);

  bool get moving => playing || _timers.isNotEmpty || clock < _busy || caretOn;

  SrcCurve _spring(SrcCurve c) => reduced ? SrcCurve.easeOut : c;
  SrcCurve get _settle => _spring(SrcCurve.settle);
  SrcCurve get _pop => _spring(SrcCurve.pop);

  void _anim(SrcValue v, double target, SrcCurve curve) {
    _busy = math.max(_busy, v.animate(target, clock, curve));
  }

  void _after(double delay, _Timer timer) {
    _timers
      ..removeWhere((t) => t.$2 == timer)
      ..add((clock + delay, timer))
      ..sort((a, b) => a.$1.compareTo(b.$1));
  }

  // MARK: state changes, each with the animation SwiftUI gives it

  void _setActive(int? index, SrcCurve curve) {
    active = index;
    if (index != null) lastActive = index;
    for (var i = 0; i < act.length; i++) {
      _anim(act[i], i == index ? 1 : 0, curve);
    }
  }

  void _setQuoted(int? index, SrcCurve curve) {
    quoted = index;
    for (var i = 0; i < quotedV.length; i++) {
      _anim(quotedV[i], i == index ? 1 : 0, curve);
    }
    _anim(quoting, index == null ? 0 : 1, curve);
    _anim(placeholderV, index == null ? 0 : 1, SrcCurve.fade);
  }

  void _setArmed(bool on) {
    armed = on;
    _anim(armedV, on ? 1 : 0, _pop);
  }

  void _setBranched(bool on) {
    branched = on;
    _anim(branchedV, on ? 1 : 0, reduced ? SrcCurve.fade : SrcCurve.roll);
  }

  void _setPressed(SrcPress p) {
    pressed = p;
    _anim(pressSend, p == SrcPress.send ? 1 : 0, SrcCurve.press);
    _anim(pressDismiss, p == SrcPress.dismiss ? 1 : 0, SrcCurve.press);
  }

  void _setTyped(String text) {
    typed = text;
    syncText();
  }

  /// Call when [fieldText] or [playing] changed: the send button's colour follows.
  void syncText() => _anim(hasTextV, hasText ? 1 : 0, SrcCurve.fade);

  // MARK: behaviour

  void restart({required bool autoPlay}) {
    playing = autoPlay;
    reset();
    _loopStart = clock;
    _beat = 0;
    syncText();
  }

  void reset() {
    typed = '';
    caretOn = false;
    _setPressed(SrcPress.none);
    clearing = false;
    clearV.set(0);
    flying = false;
    pull.animate(0, clock, _settle);
    _setArmed(false);
    _setActive(null, _settle);
    _setQuoted(null, _settle);
    _setBranched(false);
    _timers.removeWhere((t) => t.$2 != _Timer.resume);
    _busy = math.max(_busy, clock + _settle.length);
  }

  /// A touch stops the script and puts the panel back at rest.
  void takeOver() {
    if (!playing) return;
    playing = false;
    reset();
    syncText();
  }

  /// For buttons: true when the touch only stopped autoPlay.
  bool handOver() {
    if (!playing) return false;
    takeOver();
    scheduleResume();
    return true;
  }

  void scheduleResume() => _after(_S.resumeAfter, _Timer.resume);

  void quote(int index, {required bool byHand}) {
    if (index < 0 || index >= paragraphs.length) return;
    if (byHand) events.add(SrcEvent.quotedByHand);
    quoteText = paragraphs[index];
    flyV.set(0);
    _anim(pull, 0, _settle);
    _setActive(null, _settle);
    _setQuoted(index, _settle);
    _setArmed(false);
  }

  void release() {
    _anim(pull, 0, _settle);
    _setActive(null, _settle);
    _setArmed(false);
  }

  void dismissQuote({required bool byHand}) {
    if (byHand) {
      if (handOver()) return;
      events.add(SrcEvent.dismissedByHand);
      scheduleResume();
    }
    _setQuoted(null, _settle);
  }

  void branch() {
    if (handOver() || quoted == null || flying) return;
    events.add(SrcEvent.branched);
    flying = true;
    _anim(flyV, 1, reduced ? SrcCurve.easeOut : SrcCurve.fly);
    _after(_S.fly, _Timer.finishBranch);
  }

  void _finishBranch() {
    if (!flying) return;
    _setQuoted(null, _settle);
    _setBranched(true);
    flying = false;
    scheduleResume();
  }

  void send() {
    final message = shown.trim();
    if (clearing || message.isEmpty) return;
    if (!playing) {
      sentMessage = message;
      sentQuote = quoted;
      events.add(SrcEvent.sent);
    }
    caretOn = false;
    clearing = true;
    _anim(clearV, 1, SrcCurve.easeIn);
    _after(_S.fade, _Timer.finishSend);
  }

  String sentMessage = '';
  int? sentQuote;

  /// Set by the widget when the hand sends: it empties its own field at [_finishSend].
  bool clearField = false;

  void _finishSend() {
    if (!clearing) return;
    if (playing) {
      _setTyped('');
    } else {
      clearField = true;
    }
    clearing = false;
    clearV.set(0);
    _setQuoted(null, _settle);
    scheduleResume();
  }

  // MARK: the hand's swipe

  void drag(int index, double dx) {
    takeOver();
    if (quoted == index || flying) return;
    active = index;
    lastActive = index;
    for (var i = 0; i < act.length; i++) {
      act[i].set(i == index ? 1 : 0);
    }
    pull.set(_K.resist(dx));
    final isArmed = pull.target >= _K.threshold;
    if (isArmed != armed) {
      if (isArmed) events.add(SrcEvent.tick);
      _setArmed(isArmed);
    }
    _busy = math.max(_busy, clock + .1);
  }

  void endDrag(int index) {
    if (active != index) return;
    if (armed) {
      quote(index, byHand: true);
    } else {
      release();
    }
    scheduleResume();
  }

  // MARK: the clock

  void _swipeStart(int index) {
    if (reduced) return;
    _setActive(index, SrcCurve.drag);
    _anim(pull, _K.scriptPull, SrcCurve.drag);
  }

  void _arm() {
    if (!reduced) _setArmed(true);
  }

  /// The loop's beats, sorted: (time, what). 0-10 the script's steps, 100 + i the i-th letter.
  late final List<(double, int)> _beats = [
    (_S.swipeAt, 0),
    (_S.swipeAt + _S.armAfter, 1),
    (_S.swipeAt + _S.releaseAfter, 2),
    (_S.caretAt, 3),
    for (var i = 0; i < rhythm.length; i++) (_S.typeAt + rhythm[i], 100 + i),
    (_S.sendAt - _S.press, 4),
    (_S.sendAt, 5),
    (_S.secondSwipeAt, 6),
    (_S.secondSwipeAt + _S.armAfter, 7),
    (_S.secondSwipeAt + _S.releaseAfter, 8),
    (_S.dismissAt - _S.press, 9),
    (_S.dismissAt, 10),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  int _beat = 0;

  void _fireBeat(int what) {
    final last = paragraphs.length - 1;
    switch (what) {
      case 0:
        _swipeStart(1);
      case 1 || 7:
        _arm();
      case 2:
        quote(1, byHand: false);
      case 3:
        lastKey = clock;
        caretOn = true;
      case 4:
        _setPressed(SrcPress.send);
      case 5:
        _setPressed(SrcPress.none);
        send();
      case 6:
        _swipeStart(last);
      case 8:
        quote(last, byHand: false);
      case 9:
        _setPressed(SrcPress.dismiss);
      case 10:
        _setPressed(SrcPress.none);
        dismissQuote(byHand: false);
      default:
        _setTyped(script.substring(0, _prefix(what - 100 + 1)));
        lastKey = clock;
    }
  }

  /// Index in code units after [n] characters of the script.
  int _prefix(int n) {
    final runes = script.runes.take(n);
    return String.fromCharCodes(runes).length;
  }

  void _fireTimers(double until) {
    while (_timers.isNotEmpty && _timers.first.$1 <= until) {
      final (at, timer) = _timers.removeAt(0);
      clock = math.max(clock, at);
      switch (timer) {
        case _Timer.finishSend:
          _finishSend();
        case _Timer.finishBranch:
          _finishBranch();
        case _Timer.resume:
          if (onResume != null) onResume!();
      }
    }
  }

  /// Asked when the idle wait is over: the widget checks focus and text, then calls [restart].
  void Function()? onResume;

  /// Runs the clock to [now], firing every beat and timer at its own time, in time order.
  void advance(double now) {
    if (now < clock) return;
    while (true) {
      final nextTimer = _timers.isEmpty ? double.infinity : _timers.first.$1;
      var nextBeat = double.infinity;
      final looping = playing && paragraphs.length > 1;
      if (looping) {
        nextBeat =
            _loopStart + (_beat < _beats.length ? _beats[_beat].$1 : _S.loop);
      }
      final next = math.min(nextTimer, nextBeat);
      if (next > now) break;
      clock = math.max(clock, next);
      if (nextTimer <= nextBeat) {
        _fireTimers(next);
      } else if (_beat >= _beats.length) {
        _loopStart += _S.loop;
        _beat = 0;
      } else {
        _fireBeat(_beats[_beat++].$2);
      }
    }
    clock = now;
  }
}
