import 'dart:math' as math;

import 'motion.dart';
import 'value.dart';

// The conductor of the Swift/Kotlin builds (`AuraMachine`): four phases, a lip that can take a new
// touch once a landing unlocks, and a receipt clock that finishes the previous landing on its own.
// Times are milliseconds on the block's clock; values are stepped once per frame by [frame].

enum AuraPhase { rest, armed, pulling, sending }

class AuraReceipt {
  const AuraReceipt({this.id = 0, this.friend = -1, this.cents = 6000});
  final int id;
  final int friend;
  final int cents;
}

class AuraDrive {
  final press = List.generate(4, (_) => AuraValue(0));
  final friendPress = List.generate(5, (_) => AuraValue(0));
  AuraPhase phase = AuraPhase.rest;
  int chosen = -1, leaving = -1;
  int amount = AuraFlow.amountDefault.toInt();
  final formed = AuraValue(0), unformed = AuraValue(0);
  final pullX = AuraValue(0), pullY = AuraValue(0);
  final clock = AuraValue(0);
  double fromX = 0, fromY = 0;
  final wide = AuraValue(0);
  final nudge = AuraValue(-1);
  final weight = AuraValue(AuraFlow.amountDefault / AuraFlow.amountMax);
  final entered = AuraValue(0);
  final shown = AuraValue(0);
  final sinkClock = AuraValue(0);
  final receiptClock = AuraValue(AuraFlow.rippleLife);
  double receiptX = 0;
  final identity = AuraValue(0);
  final chip = AuraValue(0);
  final offsets = List.generate(20, (_) => AuraValue(0));
  late final List<AuraValue> values = [
    formed,
    unformed,
    pullX,
    pullY,
    clock,
    wide,
    nudge,
    weight,
    entered,
    shown, //
    sinkClock,
    receiptClock,
    identity,
    chip,
    ...press,
    ...friendPress,
    ...offsets,
  ];
}

class AuraMachine {
  AuraMachine({required this.feedback});

  /// 0: an amount step, 1: an empty Send, 2: a landing.
  final void Function(int kind) feedback;

  final drive = AuraDrive();
  bool reduced = false;
  bool landed = false;
  int balanceCents = 5200250;
  AuraReceipt receipt = const AuraReceipt();
  AuraReceipt? previous;
  AuraReceipt? sent;
  bool touched = false;
  bool _sinking = false, _wasArmed = false, arrived = false, _framed = false;
  int _pullOwner = -1;
  double _warm = 0, _prior = 0;
  double now = 0;
  int _weightedAmount = AuraFlow.amountDefault.toInt();
  bool _routeActive = false, _previewActive = false;
  final _pose = AuraPose(), _pose2 = AuraPose(), _moments = AuraMoments();

  bool get active => drive.phase != AuraPhase.rest;
  bool get preview =>
      active &&
      drive.amount > 0 &&
      !(drive.phase == AuraPhase.sending && landed);
  int get displayedBalance => balanceCents - (preview ? drive.amount * 100 : 0);
  bool get route =>
      active &&
      drive.chosen >= 0 &&
      !(drive.phase == AuraPhase.sending && landed);
  bool get arriving => !arrived || drive.entered.value >= 0;

  bool get needsFrames {
    if (!arrived) return true;
    for (final value in drive.values) {
      if (value.running) return true;
    }
    return false;
  }

  /// Under Reduce Motion the widget is there at once: no arrival hold, no bud-in.
  void settleArrival() {
    arrived = true;
    drive.shown.set(1);
    drive.entered.set(-1);
  }

  void touch(double at) {
    now = at;
    if (touched) return;
    touched = true;
    drive.nudge.set(-1);
  }

  void cue(double at) {
    now = at;
    if (reduced ||
        touched ||
        drive.entered.value >= 0 ||
        drive.phase != AuraPhase.rest)
      return;
    drive.nudge.set(0);
    drive.nudge.timing(
      auraNudgeLength(),
      auraNudgeLength(),
      now,
      curve: AuraValue.linear,
    );
    _changed();
  }

  bool get locked {
    if (drive.entered.value >= 0 || _sinking) return true;
    return drive.phase == AuraPhase.sending &&
        drive.clock.value < _moments.of(drive.fromY).unlock;
  }

  bool _available() {
    if (drive.entered.value >= 0 || _sinking) return false;
    if (drive.phase != AuraPhase.sending)
      return drive.phase != AuraPhase.pulling;
    if (locked) return false;
    _reset();
    return true;
  }

  void pick(int index, double at) {
    touch(at);
    if (!_available()) return;
    if (drive.phase == AuraPhase.armed && drive.chosen == index) {
      dismiss(at);
    } else {
      _arm(index);
    }
    _changed();
  }

  void _arm(int index) {
    final oldChosen = drive.chosen;
    if (oldChosen != index) {
      final oldFormed = drive.formed.value;
      final oldLeaving = drive.leaving;
      final oldUnformed = drive.unformed.value;
      final nextFormed = index == oldLeaving ? oldUnformed : 0.0;
      // A rapid third choice keeps each face where it is drawn while the shader keeps two drops.
      for (var friend = 0; friend < AuraDesign.count; friend++) {
        auraLipPose(
          _pose,
          friend,
          oldChosen,
          oldFormed,
          oldLeaving,
          oldUnformed,
        );
        auraLipPose(_pose2, friend, index, nextFormed, oldChosen, oldFormed);
        final o = friend * 4, off = drive.offsets;
        off[o].set(_pose.dx + off[o].value - _pose2.dx);
        off[o + 1].set(_pose.dy + off[o + 1].value - _pose2.dy);
        off[o + 2].set(_pose.scale + off[o + 2].value - _pose2.scale);
        off[o + 3].set(_pose.opacity + off[o + 3].value - _pose2.opacity);
        for (var c = 0; c < 4; c++) {
          _form(off[o + c], 0);
        }
      }
      drive.leaving = oldChosen;
      drive.unformed.set(oldFormed);
      _form(drive.unformed, 0);
      drive.chosen = index;
      drive.formed.set(nextFormed);
    }
    _form(drive.formed, 1);
    _morph(1);
    drive.amount = AuraFlow.amountDefault.toInt();
    drive.phase = AuraPhase.armed;
    sent = null;
  }

  void dismiss(double at) {
    now = at;
    if (drive.phase != AuraPhase.armed || _sinking) return;
    drive.phase = AuraPhase.rest;
    _form(drive.formed, 0);
    _form(drive.unformed, 0);
    _morph(0);
    _changed();
  }

  void beginPull(int index, double at) {
    now = at;
    if (!_available()) return;
    _wasArmed = drive.phase == AuraPhase.armed;
    _arm(index);
    drive.phase = AuraPhase.pulling;
    _pullOwner = index;
    drive.amount = 0;
    drive.pullX.set(0);
    drive.pullY.set(0);
    _changed();
  }

  void movePull(int index, double dx, double dy, double at) {
    now = at;
    if (drive.phase != AuraPhase.pulling || _pullOwner != index) return;
    final depth = auraRubber(math.max(dy, 0), auraPullLimit());
    drive.pullX.set(dx.sign * auraRubber(dx.abs(), AuraFlow.sideways));
    drive.pullY.set(depth);
    final next = auraAmountAt(depth).toInt();
    if (next != drive.amount) {
      drive.amount = next;
      feedback(0);
    }
    _changed();
  }

  void endPull(int index, double vx, double vy, bool cancelled, double at) {
    now = at;
    if (drive.phase != AuraPhase.pulling || _pullOwner != index) return;
    _pullOwner = -1;
    if (!cancelled && drive.amount > 0) {
      _release();
    } else {
      _form(drive.pullX, 0, vx);
      _form(drive.pullY, 0, vy);
      drive.phase = AuraPhase.armed;
      if (_wasArmed) {
        drive.amount = AuraFlow.amountDefault.toInt();
      } else {
        dismiss(at);
      }
    }
    _changed();
  }

  void send(double at) {
    touch(at);
    if (!_available()) return;
    if (drive.phase == AuraPhase.rest) {
      drive.nudge.set(0);
      drive.nudge.timing(
        auraNudgeLength(),
        auraNudgeLength(),
        now,
        curve: AuraValue.linear,
      );
      feedback(1);
    } else {
      _sinking = true;
      drive.sinkClock.set(0);
      drive.pullY.set(0);
      drive.sinkClock.timing(
        AuraFlow.sink,
        AuraFlow.sink,
        now,
        curve: AuraValue.linear,
      );
    }
    _changed();
  }

  void press(int index, bool down, double at, {bool friend = false}) {
    now = at;
    final value = friend ? drive.friendPress[index] : drive.press[index];
    if (down) {
      value.timing(1, AuraDesign.pressIn, now);
    } else {
      value.spring(
        0,
        AuraDesign.releaseDuration,
        AuraDesign.releaseDampingRatio,
        now,
      );
    }
    _changed();
  }

  void clearSent(int id) {
    if (sent?.id == id) sent = null;
  }

  void _release() {
    drive.fromX = auraSlotX(drive.chosen) + drive.pullX.value;
    drive.fromY =
        AuraDesign.lipCy +
        AuraFlow.sag * drive.formed.value +
        drive.pullY.value;
    drive.pullX.set(0);
    drive.pullY.set(0);
    _sinking = false;
    landed = false;
    drive.phase = AuraPhase.sending;
    drive.clock.set(0);
    final end = _moments.of(drive.fromY).end;
    drive.clock.timing(end, end, now, curve: AuraValue.linear);
  }

  void _reset() {
    drive.phase = AuraPhase.rest;
    drive.chosen = -1;
    drive.formed.set(0);
    drive.leaving = -1;
    drive.unformed.set(0);
    drive.pullX.set(0);
    drive.pullY.set(0);
    drive.clock.set(0);
    landed = false;
    _sinking = false;
    _pullOwner = -1;
  }

  /// One shown frame at [ms]. Returns nothing; read the drive afterwards.
  void frame(double ms) {
    now = ms;
    if (!arrived) {
      final step = _framed ? now - _prior : 0.0;
      _framed = true;
      if (step > 0 && step < AuraFlow.enterSmooth) _warm += step;
      if (_warm >= AuraFlow.enterHold) {
        arrived = true;
        drive.shown.timing(1, AuraFlow.enterReveal, now);
        if (reduced) {
          drive.entered.set(-1);
        } else {
          drive.entered.timing(
            auraEnterLength(),
            auraEnterLength(),
            now,
            curve: AuraValue.linear,
          );
        }
      }
      _prior = now;
    }
    for (final value in drive.values) {
      value.step(now);
    }
    if (drive.entered.value >= auraEnterLength()) drive.entered.set(-1);
    if (_sinking) {
      drive.pullY.set(
        auraSinkDepth(
          drive.sinkClock.value,
          auraDepthFor(drive.amount.toDouble()),
        ),
      );
      if (drive.sinkClock.value >= AuraFlow.sink) _release();
    }
    if (drive.phase == AuraPhase.sending) {
      final m = _moments.of(drive.fromY);
      if (drive.clock.value >= m.impact && !landed)
        _commit(drive.clock.value - m.impact);
      if (drive.clock.value >= m.end) _reset();
    }
    final receiptDuration = reduced
        ? AuraFlow.receiptFade
        : AuraFlow.rippleLife;
    if (previous != null && drive.receiptClock.value >= receiptDuration)
      previous = null;
    if (drive.nudge.value >= auraNudgeLength()) drive.nudge.set(-1);
    if (drive.phase == AuraPhase.rest &&
        drive.formed.value == 0 &&
        drive.unformed.value == 0) {
      drive.chosen = -1;
      drive.leaving = -1;
    }
    _updateViewTargets();
  }

  void _commit(double late) {
    landed = true;
    _morph(0);
    _form(drive.formed, 0);
    drive.receiptX = drive.fromX;
    final duration = reduced ? AuraFlow.receiptFade : AuraFlow.rippleLife;
    drive.receiptClock.set(math.min(late, duration));
    drive.receiptClock.timing(
      duration,
      math.max(0.0, duration - late),
      now,
      curve: AuraValue.linear,
    );
    previous = late < duration ? receipt : null;
    receipt = AuraReceipt(
      id: receipt.id + 1,
      friend: drive.chosen,
      cents: drive.amount * 100,
    );
    balanceCents -= drive.amount * 100;
    sent = receipt;
    feedback(2);
  }

  void _changed() => _updateViewTargets();

  void _updateViewTargets() {
    if (_weightedAmount != drive.amount) {
      _weightedAmount = drive.amount;
      drive.weight.spring(
        drive.amount / AuraFlow.amountMax,
        AuraFlow.weighDuration,
        AuraFlow.weighDampingRatio,
        now,
      );
    }
    if (route != _routeActive) {
      _routeActive = route;
      drive.identity.timing(route ? 1 : 0, AuraFlow.routeDuration, now);
    }
    if (preview != _previewActive) {
      _previewActive = preview;
      drive.chip.timing(
        preview ? 1 : 0,
        AuraFlow.chipFade,
        now,
        curve: AuraValue.easeInOut,
      );
    }
  }

  void _form(AuraValue value, double target, [double velocity = 0]) =>
      value.spring(
        target,
        AuraFlow.formDuration,
        AuraFlow.formDampingRatio,
        now,
        initialVelocity: velocity,
      );

  void _morph(double target) => drive.wide.spring(
    target,
    AuraFlow.morphDuration,
    AuraFlow.morphDampingRatio,
    now,
  );
}
