import 'dart:math' as math;

import 'motion.dart';

typedef _M = HoldToSpeakMotion;

enum HoldPhase { idle, pressing, listening, sent, clearing }

enum HoldEvent {
  tap,
  listenStart,
  armOn,
  armOff,
  sendByUser,
  sendScripted,
  cancel,
  clear,
}

/// Swift's `Simulation`: a finger (real or scripted) and everything that eases after it, stepped
/// once a frame. Events are queued for the widget to apply after the frame.
class HoldToSpeakModel {
  double time = 0;
  double clock = 0;
  bool looping = false;

  /// Seconds the loop still waits after a touch.
  double hold = 0;
  HoldPhase phase = HoldPhase.idle;
  bool down = false;

  /// The current run was started by the loop, not by a finger.
  bool scripted = false;
  double px = _M.width / 2, py = 0;
  double downAt = 0, listenAt = 0, sentAt = 0;
  bool armed = false, labelRight = false;

  double listen = 0, field = 1, cancel = 0, side = 0, power = 0, chips = 1;
  final micX = Chase(_M.width / 2);
  final lift = Chase(0);
  final glowX = Chase(_M.width * _M.restX);
  final drop = Chase(0);
  final pop = Chase(1);
  final events = <HoldEvent>[];

  /// The field's text as the model knows it (the widget mirrors it into the real field).
  String text = '';

  final _finger = [0.0, 0.0];

  /// A model that has played one silent loop, so its clock is 0 and every follower is where it is
  /// at the start of each later loop (the aurora's lag behind its sway included).
  factory HoldToSpeakModel.rolled() {
    final m = HoldToSpeakModel._()..looping = true;
    const n = 576; // loop * 60
    for (var i = 0; i < n; i++) {
      m.advance(1 / 60, engaged: false, still: false);
    }
    m.clock = 0;
    m.events.clear();
    m.text = '';
    return m;
  }

  /// A fresh model at rest (Reduce Motion, no autoplay).
  HoldToSpeakModel._();
  factory HoldToSpeakModel.rest() => HoldToSpeakModel._();

  /// A suggestion chip was picked: its label lands in the field like a transcript.
  void suggest(String label) {
    scripted = false;
    show();
    text = label;
  }

  void _emit(HoldEvent e) {
    events.add(e);
    switch (e) {
      case HoldEvent.tap || HoldEvent.clear:
        text = '';
      case HoldEvent.sendByUser || HoldEvent.sendScripted:
        text = _M.transcript;
      default:
        break;
    }
  }

  void press(double x, {required bool scripted}) {
    down = true;
    this.scripted = scripted;
    px = x;
    py = 0;
    downAt = time;
    armed = false;
    phase = HoldPhase.pressing;
    if (!scripted) hold = _M.resume;
  }

  void move(double x, double y) {
    px = x;
    py = y;
  }

  void release() {
    if (!down) return;
    down = false;
    switch (phase) {
      case HoldPhase.pressing:
        phase = HoldPhase.idle;
        if (!scripted) _emit(HoldEvent.tap);
      case HoldPhase.listening when armed:
        phase = HoldPhase.idle;
        if (!scripted) _emit(HoldEvent.cancel);
      case HoldPhase.listening:
        show();
        _emit(scripted ? HoldEvent.sendScripted : HoldEvent.sendByUser);
      default:
        break;
    }
  }

  /// A text lands in the field, stays a moment and clears.
  void show() {
    phase = HoldPhase.sent;
    sentAt = time;
    field = 0;
    drop.reset(-_M.dropFrom);
  }

  void advance(double rawDt, {required bool engaged, required bool still}) {
    final dt = math.min(rawDt, _M.maxStep);
    if (dt <= 0) return;
    time += dt;

    if (engaged || (!scripted && phase != HoldPhase.idle)) hold = _M.resume;
    if (hold > 0) {
      // The loop was interrupted: its own press ends without sending anything.
      if (down && scripted) {
        down = false;
        phase = HoldPhase.idle;
      }
      hold -= dt;
      if (hold <= 0 && looping) clock = 0;
    } else if (looping) {
      clock += dt;
      if (clock >= _M.loop - 1e-7) clock -= _M.loop;
      if (clock.abs() < 1e-7) clock = 0;
      if (_M.finger(clock, _finger)) {
        if (!down) press(_finger[0] * _M.width, scripted: true);
        move(_finger[0] * _M.width, _finger[1]);
      } else if (down && scripted) {
        release();
      }
    }

    switch (phase) {
      case HoldPhase.pressing when time - downAt >= _M.holdDelay:
        phase = HoldPhase.listening;
        listenAt = time;
        labelRight = px < _M.width / 2;
        side = labelRight ? 1 : 0;
        micX.reset(_M.micSlot(px));
        pop.reset(.5);
        if (!scripted) _emit(HoldEvent.listenStart);
      case HoldPhase.listening:
        final now = py < (armed ? _M.disarmAt : _M.armAt);
        if (now != armed) {
          armed = now;
          if (!scripted) _emit(now ? HoldEvent.armOn : HoldEvent.armOff);
        }
        // The label keeps to the side the finger is not on.
        if (px > _M.width / 2 + _M.sideSlack) labelRight = false;
        if (px < _M.width / 2 - _M.sideSlack) labelRight = true;
      case HoldPhase.sent when time - sentAt >= _M.transcriptHold:
        phase = HoldPhase.clearing;
      case HoldPhase.clearing when field < .03:
        phase = HoldPhase.idle;
        _emit(HoldEvent.clear);
      default:
        break;
    }

    final listening = phase == HoldPhase.listening;
    listen = _M.approach(listen, listening ? 1 : 0, 16, dt);
    field = _M.approach(
      field,
      listening || phase == HoldPhase.clearing ? 0 : 1,
      12,
      dt,
    );
    cancel = _M.approach(cancel, listening && armed ? 1 : 0, 14, dt);
    side = _M.approach(side, labelRight ? 1 : 0, 18, dt);
    power = _M.approach(power, listening ? 1 : 0, 8, dt);
    chips = phase == HoldPhase.idle
        ? math.min(1, chips + dt / _M.chipsIn)
        : math.max(0, chips - dt / _M.chipsOut);
    if (listening) micX.step(_M.micSlot(px), 30, .9, dt);
    lift.step(
      listening ? math.min(0, math.max(py, -_M.maxLift)) : 0,
      22,
      .75,
      dt,
    );
    final sway = still ? 0 : _M.restSway * math.sin(_M.tau * time / _M.breath);
    final rest = _M.width * (_M.restX + sway);
    glowX.step(listening ? micX.x : rest, 12, .9, dt);
    drop.step(0, 18, .55, dt);
    pop.step(1, 20, .5, dt);
  }

  /// Whether anything still eases (the loop, a finger, a follower off its target).
  bool get settled =>
      !down &&
      phase == HoldPhase.idle &&
      hold <= 0 &&
      listen < 1e-4 &&
      cancel < 1e-4 &&
      power < 1e-4 &&
      field > 1 - 1e-4 &&
      chips >= 1 &&
      (lift.x.abs() + lift.v.abs()) < 1e-3 &&
      (drop.x.abs() + drop.v.abs()) < 1e-3 &&
      ((pop.x - 1).abs() + pop.v.abs()) < 1e-3 &&
      ((glowX.x - _M.width * _M.restX).abs() + glowX.v.abs()) < 1e-3;
}
