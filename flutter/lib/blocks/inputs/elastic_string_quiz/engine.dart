import 'dart:math' as math;

import 'motion.dart';

typedef _M = ElasticStringQuizMotion;

/// A finger writes the same event record as the autoplay. Cancellation only releases tension; it
/// never submits. A line-by-line port of the Swift engine.
class ElasticStringQuizEngine {
  ElasticStringQuizEngine(this.script, this.words)
    : _events = _M.initEv(script.score, 0),
      frame = _M.frameAt(0, script);

  bool autoPlay = true, reduced = false;
  double? pin;
  Script script;
  Frame frame;
  List<List<String>> matched = [[], [], []];
  final List<String> words;

  /// 0 soft, 1 light, 2 rigid, 3 selection.
  void Function(int kind)? onHaptic;

  Ev _events;
  double _now = 0, _phase = 0, _lastTouch = 0;
  bool _auto = true, _touching = false;
  int? _held;
  double _dy0 = 0, _grabOffset = 0, _began = 0, _moved = 0, _velocity = 0;
  bool _armed = false;
  (double, double)? _strumPoint;
  double _lastStrum = -10;

  bool get auto => _auto;
  double get phase => _phase;

  void configure({required bool autoPlay, required bool reduced}) {
    if (this.autoPlay != autoPlay || this.reduced != reduced) {
      _auto = autoPlay && !reduced;
    }
    if (reduced && !this.reduced) {
      _events = _M.initEv(script.score, 1);
      _now = 0;
      pin = null;
      _touching = false;
    }
    this.autoPlay = autoPlay;
    this.reduced = reduced;
    _events.rm = reduced ? 1 : 0;
    if (reduced) _auto = false;
    publish();
  }

  void publish() {
    frame = _auto || pin != null
        ? _M.frameAt(pin ?? _phase, script)
        : _M.compose(_events, _now, script);
  }

  void advance(double dt) {
    if (pin != null) return;
    if (_auto) {
      _phase = (_phase + dt) % 12;
      publish();
      return;
    }
    _now += dt;
    final e = _events;
    for (var i = 0; i < 3; i++) {
      if (e.tapT[i] > _M.NEG / 2 && _now >= e.tapT[i] + .14) {
        final t = e.tapT[i] + .14;
        _M.releaseCord(e, i.toDouble(), t, 52, 0, 0);
        _M.firePulse(e, i.toDouble(), t, 1);
        onHaptic?.call(1);
      }
      if (e.pend[i] == 1 &&
          _now >= e.pulseT[i] + _M.LREST[i] / _M.PULSE_SPEED) {
        _arrive(i, e.pulseT[i] + _M.LREST[i] / _M.PULSE_SPEED);
      }
    }
    if (_now >= e.trAt) {
      _M.startTransition(e, e.trAt, script, 0);
      matched = [[], [], []];
    }
    if (!reduced &&
        autoPlay &&
        !_touching &&
        _now - _lastTouch > 2 &&
        _quiet()) {
      final recap = e.recapT <= _now && !(e.recapOffT > e.recapT);
      if (!(recap && _now < e.recapT + 3.5)) {
        if (!recap && _M.wordAt(e, _now) == 0 && e.sTo == script.score) {
          _phase = 0;
          _auto = true;
        } else {
          if (recap) e.recapOffT = _now;
          _M.startTransition(
            e,
            recap ? _now - .2 : _now,
            script,
            recap ? 1 : 0,
          );
          matched = [[], [], []];
          _lastTouch = _now;
        }
      }
    }
    publish();
  }

  bool _quiet() {
    final e = _events;
    for (var i = 0; i < 3; i++) {
      final d = i.toDouble();
      if (e.held[i] == 1 ||
          e.tapT[i] > _M.NEG / 2 ||
          e.pend[i] == 1 ||
          _now - e.relT[i] < 1.5) {
        return false;
      }
      if (e.snapT[i] < _M.POS / 2 && _now < e.snapT[i] + 1.6) return false;
      if (_M.haloLevel(e, d, _now) > .01) return false;
      for (var s = 0; s < 3; s++) {
        final b = (i * 3 + s) * 5;
        if (_now >= e.pl[b + 3] &&
            e.pl[b].abs() * math.exp(-(_now - e.pl[b + 3]) / e.pl[b + 4]) >
                .03) {
          return false;
        }
      }
    }
    return !(_now < e.pop[1] + .6 ||
        _now < e.pop[3] + .6 ||
        (e.nxT < _M.POS / 2 && _now < e.nxT + 1) ||
        _now < e.transT + 2.3 ||
        _now < e.rejT + 1.5);
  }

  /// True while a finger, a pending event or the film needs frames.
  bool get moving =>
      _auto ||
      _touching ||
      _held != null ||
      !_quiet() ||
      (autoPlay && !reduced);

  void _takeOver() {
    if (_auto || pin != null) {
      final t = pin ?? _phase;
      _events = _M.autoEventsAt(t, script);
      for (var i = 0; i < 3; i++) {
        if (_events.held[i] == 1) {
          _M.releaseCord(_events, i.toDouble(), t, _events.hs[i], 0, 0);
        }
      }
      _events.rm = reduced ? 1 : 0;
      _now = t;
      _auto = false;
      matched = [[], [], []];
      final w = _M.wordAt(_events, _now).toInt();
      if (w > 0) {
        for (var j = 0; j < math.min(w, words.length); j++) {
          matched[script.answers[j].toInt()].add(words[j]);
        }
      }
    }
    pin = null;
    _lastTouch = _now;
  }

  bool _busy() =>
      (_now >= _events.transT && _now < _events.transT + 2.2) ||
      _now >= _events.recapT - .4;

  bool begin(int i) {
    _takeOver();
    _touching = true;
    final e = _events;
    final d = i.toDouble();
    if (_busy() ||
        (e.snapT[i] < _M.POS / 2 &&
            _now >= e.snapT[i] - .06 &&
            _now < e.snapT[i] + 1.1) ||
        (e.pend[i] == 1 && reduced)) {
      _held = null;
      return false;
    }
    _held = i;
    final s = _M.sAt(e, d, _now), b = _M.bendAt(e, d, _now);
    e.held[i] = 1;
    e.hs[i] = reduced ? 0 : s;
    e.hb[i] = reduced ? 0 : b;
    e.tapT[i] = _M.NEG;
    if (_M.haloLevel(e, d, _now) < .5) e.haloOn[i] = _now;
    e.haloOff[i] = _M.NEG;
    _dy0 = _M.elasticInv(math.max(s, -7));
    _grabOffset = s - _M.elastic(_dy0);
    _began = _now;
    _moved = 0;
    _velocity = 0;
    _armed = s >= script.arm;
    onHaptic?.call(0);
    publish();
    return true;
  }

  void move(double x, double y, double velocityY) {
    final i = _held;
    if (i == null) return;
    _moved = math.max(_moved, hypot(x, y));
    if (reduced) return;
    final d = _dy0 + y, s = _M.elastic(d) + _grabOffset;
    _events.hs[i] = s;
    _events.hb[i] = 24 * tanh(x / 48);
    _velocity = velocityY * _M.elasticSlope(d);
    final isArmed = s >= script.arm;
    if (isArmed != _armed) {
      _armed = isArmed;
      onHaptic?.call(3);
    }
    _lastTouch = _now;
    publish();
  }

  void end({bool cancelled = false}) {
    _touching = false;
    _lastTouch = _now;
    final i = _held;
    if (i == null) return;
    _held = null;
    final e = _events;
    final d = i.toDouble();
    final s = e.hs[i], b = e.hb[i];
    if (cancelled) {
      _M.releaseCord(e, d, _now, s, 0, b);
      e.haloOff[i] = _now + .15;
      publish();
      return;
    }
    if (reduced) {
      e.held[i] = 0;
      _arrive(i, _now);
    } else if (_moved < 8 && _now - _began < .3) {
      e.held[i] = 0;
      e.tapT[i] = _now;
      e.tapS0[i] = s;
    } else {
      final answer = s + _velocity * .1 >= script.arm;
      _M.releaseCord(e, d, _now, s, _velocity, b);
      _M.firePulse(e, d, _now, answer ? 1 : 2);
      if (!answer) e.haloOff[i] = _now + .15;
      onHaptic?.call(1);
    }
    publish();
  }

  void _arrive(int i, double at) {
    final w = _M.wordAt(_events, at).toInt();
    if (w < 0 || w >= words.length) return;
    final correct = script.answers[w].toInt() == i;
    _M.arrive(_events, i.toDouble(), at, correct, script, 0);
    onHaptic?.call(2);
    if (correct) matched[i].add(words[w]);
  }

  void strumBegin(double x, double y) {
    _takeOver();
    _touching = true;
    _strumPoint = (x, y);
  }

  void strumMove(double x, double y, double velocityX) {
    final p = _strumPoint;
    if (p == null) return;
    if (!_busy() && !reduced) {
      final e = _events;
      for (var i = 0; i < 3; i++) {
        final cx = G.bx[i];
        if (!((p.$1 - cx) * (x - cx) < 0 && p.$1 != x)) continue;
        final yy = _M.mix(p.$2, y, (cx - p.$1) / (x - p.$1));
        if (!(yy >= 353 &&
            yy <= 620 &&
            e.held[i] != 1 &&
            !(e.snapT[i] < _M.POS / 2 &&
                _now >= e.snapT[i] &&
                _now < e.snapT[i] + 1.1))) {
          continue;
        }
        final top = i == 1 ? 300.0 : 353.0;
        final u = _M.clamp01((yy - top) / (640 - top));
        final a =
            math.min(math.max(velocityX.abs() / 150, 2.0), 9.0) *
            (x > p.$1 ? 1 : -1);
        _M.addPluck(
          e,
          i.toDouble(),
          a * math.sin(math.pi * u),
          a * math.sin(2 * math.pi * u) / 4,
          a * math.sin(3 * math.pi * u) / 9,
          _now,
          .9,
        );
        if (_now - _lastStrum >= .06) {
          onHaptic?.call(3);
          _lastStrum = _now;
        }
      }
    }
    _strumPoint = (x, y);
    _lastTouch = _now;
  }

  void strumEnd() {
    _touching = false;
    _lastTouch = _now;
    _strumPoint = null;
  }

  void continueRound() {
    _takeOver();
    final e = _events;
    if (!(e.recapT <= _now && !(e.recapOffT > e.recapT))) return;
    e.recapOffT = _now;
    _M.startTransition(e, _now - .2, script, 1);
    matched = [[], [], []];
    onHaptic?.call(1);
    publish();
  }
}
