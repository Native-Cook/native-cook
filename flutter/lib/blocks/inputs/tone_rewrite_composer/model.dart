// Tone Rewrite Composer — the sheet's state on its own clock: the script's beats and the
// `Task.sleep` steps (answer, resume) fire at their own times, in time order, and every SwiftUI
// `.animation(value:)` is a closed-form value retargeted when its state changes.

import 'dart:math' as math;

import 'motion.dart';

typedef _K = ToneRewriteComposerMetrics;

enum TrcPhase { idle, thinking, done }

enum TrcEvent { tap, step }

enum _Timer { answer, resume }

class ToneRewriteComposerModel {
  ToneRewriteComposerModel({required this.tones, required this.rewritten});

  final List<ToneRewriteComposerTone> tones;
  final String rewritten;

  double clock = 0;
  bool reduced = false;
  bool auto = false;
  bool focused = false;

  /// The instruction field's value (the widget keeps its controller in step).
  String text = '';

  bool playing = false;
  double _loopStart = 0;
  int _beat = 0;

  TrcPhase phase = TrcPhase.idle;
  bool hasResult = false;

  /// The version on screen: 0 is the draft, 1 the rewrite.
  int index = 0;
  int chosen = -1;
  String? instruction;
  double thinkStart = -1000;
  double _writeStart = double.infinity, _writeStop = double.infinity;
  bool drifted = false;

  /// The script's finger (or a real one) on a chip, on Cancel, on the send button.
  int heldChip = -1;
  bool heldCancel = false, heldSend = false;

  // animated values
  final think = TrcValue(0);
  final versions = [TrcValue(1), TrcValue(0)];
  final size = TrcValue(0);
  final dotOn = [TrcValue(1), TrcValue(0)];
  final dotIn = [TrcValue(0), TrcValue(0)];
  final pull = TrcValue(0);
  late final picked = [for (final _ in tones) TrcValue(0)];
  late final chipPress = [for (final _ in tones) TrcValue(0)];
  final dim = TrcValue(0);
  final cancelFade = TrcValue(0);
  final applyOn = TrcValue(0);
  final scroll = TrcValue(0);
  final answeredV = TrcValue(0);
  final emptyV = TrcValue(1);
  final sendPress = TrcValue(0);
  final spin = TrcValue(0);
  double _spins = 0;
  double _busyUntil = 0;

  final _timers = <(double, _Timer)>[];
  final events = <TrcEvent>[];

  bool get thinking => phase == TrcPhase.thinking;
  bool get answered => phase != TrcPhase.idle && instruction == text;

  /// Letters of the rewrite written so far.
  int writtenAt(double t) {
    final stop = math.min(t, _writeStop);
    if (stop < _writeStart) return 0;
    final ticks = ((stop - _writeStart) / _K.writeTick + 1e-9).floor() + 1;
    return math.min(rewritten.length, ticks * _K.writeStep);
  }

  int get written => writtenAt(clock);

  bool get moving =>
      playing ||
      thinking ||
      _timers.isNotEmpty ||
      clock < _busyUntil ||
      (_writeStop == double.infinity &&
          _writeStart < double.infinity &&
          written < rewritten.length);

  void _anim(TrcValue v, double target, TrcCurve curve, {double delay = 0}) {
    _busyUntil = math.max(
      _busyUntil,
      v.animate(target, clock, curve, delay: delay),
    );
  }

  void _after(double delay, _Timer timer) {
    _timers
      ..removeWhere((t) => t.$2 == timer)
      ..add((clock + delay, timer))
      ..sort((a, b) => a.$1.compareTo(b.$1));
  }

  void _cancel(_Timer timer) => _timers.removeWhere((t) => t.$2 == timer);

  /// Brings every animated value to where the state says it goes, with that value's animation.
  void _refresh() {
    _anim(think, thinking ? 1 : 0, TrcCurve.ease(.22));
    for (var slot = 0; slot < 2; slot++) {
      final shown = slot == index && !thinking;
      _anim(
        versions[slot],
        shown ? 1 : 0,
        TrcCurve.ease(.18),
        delay: shown ? .12 : 0,
      );
      _anim(dotOn[slot], slot == index ? 1 : 0, TrcCurve.ease(.2));
      _anim(
        dotIn[slot],
        hasResult ? 1 : 0,
        hasResult && !reduced ? TrcCurve.dot : TrcCurve.ease(.2),
        delay: hasResult && !reduced ? .15 + slot * .07 : 0,
      );
    }
    _anim(size, index.toDouble(), reduced ? TrcCurve.ease(.2) : TrcCurve.size);
    for (var i = 0; i < tones.length; i++) {
      _anim(picked[i], chosen == i ? 1 : 0, TrcCurve.ease(.2));
      _anim(chipPress[i], heldChip == i ? 1 : 0, TrcCurve.press);
    }
    _anim(dim, thinking ? 1 : 0, TrcCurve.ease(.2));
    _anim(cancelFade, heldCancel ? 1 : 0, TrcCurve.fade);
    _anim(applyOn, hasResult ? 1 : 0, TrcCurve.ease(.25));
    _anim(answeredV, answered ? 1 : 0, TrcCurve.answer);
    _anim(emptyV, text.isEmpty ? 1 : 0, TrcCurve.ease(.15));
    _anim(sendPress, heldSend ? 1 : 0, TrcCurve.press);
    _anim(spin, _spins, TrcCurve.easeInOut(_K.thinkTime));
  }

  // MARK: actions

  void write(String value) {
    if (value == text) return;
    text = value;
    _refresh();
  }

  void restart() {
    playing = auto;
    _loopStart = clock;
    _beat = 0;
  }

  /// Any touch takes the sheet away from the script.
  void interrupt() {
    if (!playing) return;
    playing = false;
    heldChip = -1;
    heldCancel = false;
    scheduleResume();
    _refresh();
  }

  void scheduleResume() {
    if (auto && !playing) _after(_K.resume, _Timer.resume);
  }

  void choose(int slot) {
    chosen = slot;
    write(tones[slot].label);
    rewrite(tones[slot].label);
  }

  /// The bubble dissolves, and the result arrives `thinkTime` later. False when nothing was sent.
  bool rewrite(String request) {
    final r = request.trim();
    if (r.isEmpty || thinking) return false;
    if (chosen >= 0 && tones[chosen].label != r) chosen = -1;
    if (!playing) events.add(TrcEvent.tap);
    instruction = r;
    phase = TrcPhase.thinking;
    thinkStart = clock;
    _spins += 2;
    _writeStop = clock;
    _after(_K.thinkTime, _Timer.answer);
    _refresh();
    return true;
  }

  void _answer() {
    if (!thinking) return;
    hasResult = true;
    index = 1;
    phase = TrcPhase.done;
    _writeStart = clock + _K.writeDelay;
    _writeStop = double.infinity;
    _refresh();
  }

  void show(int slot, {required bool byUser}) {
    if (!hasResult || thinking || slot == index || slot < 0 || slot > 1) return;
    index = slot;
    if (byUser) events.add(TrcEvent.step);
    _refresh();
  }

  /// Back to the draft alone, with an empty field.
  void reset() {
    phase = TrcPhase.idle;
    hasResult = false;
    index = 0;
    chosen = -1;
    instruction = null;
    _setDrift(false);
    _cancel(_Timer.answer);
    _writeStop = math.min(_writeStop, clock);
    text = '';
    _refresh();
  }

  void _setDrift(bool to) {
    if (drifted == to) return;
    drifted = to;
    _anim(scroll, to ? 1 : 0, TrcCurve.easeInOut(to ? _K.drift : _K.driftBack));
  }

  void cancel() {
    interrupt();
    reset();
    scheduleResume();
  }

  void apply() {
    interrupt();
    events.add(TrcEvent.tap);
  }

  void pressChip(int slot, bool down) {
    heldChip = down ? slot : -1;
    _refresh();
  }

  void pressCancel(bool down) {
    heldCancel = down;
    _refresh();
  }

  void pressSend(bool down) {
    heldSend = down;
    _refresh();
  }

  /// A finger pulling the bubble sideways.
  void drag(double dx) {
    interrupt();
    pull.set(dx * _K.pullShare);
  }

  void endDrag(double dx) {
    if (dx > _K.swipeDistance) {
      show(index - 1, byUser: true);
    } else if (dx < -_K.swipeDistance) {
      show(index + 1, byUser: true);
    }
    _anim(pull, 0, reduced ? TrcCurve.ease(.2) : TrcCurve.pull);
  }

  /// A finger scrolling the chip row, as a share of how far it can scroll.
  void scrollTo(double fraction) => scroll.set(fraction.clamp(0.0, 1.0));

  void focus(bool now) {
    focused = now;
    if (now) {
      // A touch on the field ends the script: the sheet goes back to rest for the keyboard.
      if (playing) {
        interrupt();
        reset();
      }
    } else {
      scheduleResume();
    }
  }

  // MARK: the clock

  void _fire(_Timer timer) {
    switch (timer) {
      case _Timer.answer:
        _answer();
      case _Timer.resume:
        if (auto &&
            !playing &&
            !focused &&
            text.isEmpty &&
            phase == TrcPhase.idle)
          restart();
    }
  }

  static const _beats = [
    _K.driftAt,
    _K.pressAt,
    _K.chooseAt,
    _K.swipeAt,
    _K.swipeAt + _K.swipeTime,
    _K.cancelPressAt,
    _K.cancelAt,
    _K.loop,
  ];

  void _fireBeat(int beat) {
    switch (beat) {
      case 0:
        _setDrift(true);
      case 1:
        pressChip(tones.length - 1, true);
      case 2:
        pressChip(-1, false);
        choose(tones.length - 1);
      case 3:
        _anim(pull, _K.swipeReach, TrcCurve.ease(_K.swipeTime));
      case 4:
        show(0, byUser: false);
        _anim(pull, 0, TrcCurve.pull);
      case 5:
        pressCancel(true);
      case 6:
        pressCancel(false);
        reset();
      default:
        _loopStart += _K.loop;
        _beat = 0;
    }
  }

  /// Runs the clock to [now], firing every beat and timer at its own time, in time order.
  void advance(double now) {
    if (now < clock) return;
    while (true) {
      final nextTimer = _timers.isEmpty ? double.infinity : _timers.first.$1;
      final nextBeat = playing ? _loopStart + _beats[_beat] : double.infinity;
      final next = math.min(nextTimer, nextBeat);
      if (next > now) break;
      clock = math.max(clock, next);
      if (nextTimer <= nextBeat) {
        _fire(_timers.removeAt(0).$2);
      } else {
        _fireBeat(_beat++);
      }
    }
    clock = now;
  }
}
