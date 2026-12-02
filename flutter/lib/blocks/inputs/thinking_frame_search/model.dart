// Thinking Frame Search — the field's state on its own clock: the script's beats and the
// `Task.sleep` steps (think, quiet, resume) are fired at their own times, in time order.

import 'dart:math' as math;

import 'package:flutter/animation.dart';

import 'motion.dart';

typedef _K = ThinkingFrameSearchMetrics;

enum TfsPhase { idle, thinking, results }

enum _Timer { status, results, quiet, resume }

class ThinkingFrameSearchModel {
  ThinkingFrameSearchModel({required this.prompt, required this.statuses})
    : _keys = tfsKeyTimes(prompt.runes.length);

  final String prompt;
  final List<String> statuses;
  final List<double> _keys;

  double clock = 0;
  bool reduced = false;

  /// The field's value (the widget keeps its controller in step).
  String text = '';
  bool focused = false;

  /// True while the script owns the field.
  bool playing = false;
  double _loopStart = 0;
  int _beat = 0;

  TfsPhase phase = TfsPhase.idle;
  int status = 0, lastStatus = -1;
  int _statusStep = 0;
  double thinkAt = -1000, statusAt = -1000, keyAt = -1000;

  /// 0…1: the frame letting go of its shape.
  final melt = TfsTween(1);

  /// 0…1: how far the results panel is unrolled.
  final panel = TfsTween(0);

  /// The query that was just cleared, fading where it stood.
  String ghost = '';
  final ghostFade = TfsTween(0);
  final placeholder = TfsTween(1);
  bool _busy = false;

  final _timers = <(double, _Timer)>[];

  bool get hasText => text.isNotEmpty;
  bool get moving =>
      playing || _busy || phase != TfsPhase.idle || _timers.isNotEmpty;

  /// Called when the idle wait is over and the script may start again.
  void Function()? onResume;

  void _after(double delay, _Timer timer, {bool replace = true}) {
    if (replace) _timers.removeWhere((t) => t.$2 == timer);
    _timers
      ..add((clock + delay, timer))
      ..sort((a, b) => a.$1.compareTo(b.$1));
  }

  void _cancel(_Timer timer) => _timers.removeWhere((t) => t.$2 == timer);

  void write(String value) {
    if (value == text) return;
    final had = hasText;
    text = value;
    if (hasText != had) {
      if (hasText) {
        placeholder.set(0);
      } else {
        placeholder.retarget(1, clock, .18, Curves.easeOut, delay: .15);
        _busy = true;
        _after(_K.settleSeconds, _Timer.quiet);
      }
    }
  }

  // MARK: behaviour

  void restart({required bool autoPlay}) {
    playing = autoPlay;
    _loopStart = clock;
    _beat = 0;
  }

  /// Any touch stops the script; it comes back a few seconds after the last one.
  void touch({required bool auto}) {
    playing = false;
    if (auto) _after(_K.resumeAfter, _Timer.resume);
  }

  /// The glow blooms and sharpens into the frame; the results follow by themselves.
  void submit() {
    phase = TfsPhase.thinking;
    _busy = true;
    lastStatus = -1;
    status = 0;
    thinkAt = statusAt = clock;
    melt.set(0);
    panel.retarget(0, clock, .25, Curves.easeInOut);
    _statusStep = 1;
    _cancel(_Timer.status);
    _cancel(_Timer.results);
    _cancel(_Timer.quiet);
    for (var i = 1; i < statuses.length; i++) {
      _after(
        _K.thinkSeconds * i / statuses.length,
        _Timer.status,
        replace: false,
      );
    }
    _after(_K.thinkSeconds, _Timer.results);
  }

  /// Set when results were reached without the script: the widget schedules the resume.
  bool resultsByHand = false;

  void _results() {
    if (phase != TfsPhase.thinking) return;
    phase = TfsPhase.results;
    melt.retarget(1, clock, .5, Curves.easeInOut);
    panel.retarget(1, clock, .7, tfsSoftBack);
    if (!playing) resultsByHand = true;
  }

  /// Lets go of the frame and rolls the panel back up.
  void dismiss() {
    if (phase == TfsPhase.idle) return;
    phase = TfsPhase.idle;
    melt.retarget(1, clock, .3, Curves.easeInOut);
    panel.retarget(0, clock, .35, Curves.easeInOut);
    _cancel(_Timer.status);
    _cancel(_Timer.results);
    _busy = true;
    _after(_K.settleSeconds, _Timer.quiet);
  }

  /// Back to the empty field.
  void clear() {
    dismiss();
    if (!hasText) return;
    _busy = true;
    ghost = text;
    ghostFade
      ..set(1)
      ..retarget(0, clock, .2, Curves.easeOut);
    write('');
    _after(_K.settleSeconds, _Timer.quiet);
  }

  // MARK: the clock

  void _fire(_Timer timer) {
    switch (timer) {
      case _Timer.status:
        if (phase != TfsPhase.thinking || _statusStep >= statuses.length)
          return;
        lastStatus = status;
        status = _statusStep++;
        statusAt = clock;
      case _Timer.results:
        _results();
      case _Timer.quiet:
        if (phase == TfsPhase.idle) _busy = false;
      case _Timer.resume:
        onResume?.call();
    }
  }

  void _fireBeat(int beat) {
    if (beat < _keys.length) {
      write(String.fromCharCodes(prompt.runes.take(beat + 1)));
      keyAt = clock;
    } else if (beat == _keys.length) {
      submit();
    } else {
      clear();
    }
  }

  double _beatTime(int beat) {
    if (beat < _keys.length) return _keys[beat];
    if (beat == _keys.length) return _K.submitAt;
    if (beat == _keys.length + 1) return _K.clearAt;
    return _K.loop;
  }

  /// Runs the clock to [now], firing every beat and timer at its own time, in time order.
  void advance(double now) {
    if (now < clock) return;
    while (true) {
      final nextTimer = _timers.isEmpty ? double.infinity : _timers.first.$1;
      final nextBeat = playing
          ? _loopStart + _beatTime(_beat)
          : double.infinity;
      final next = math.min(nextTimer, nextBeat);
      if (next > now) break;
      clock = math.max(clock, next);
      if (nextTimer <= nextBeat) {
        _fire(_timers.removeAt(0).$2);
      } else if (_beat > _keys.length + 1) {
        _loopStart += _K.loop;
        _beat = 0;
      } else {
        _fireBeat(_beat++);
      }
    }
    clock = now;
  }
}
