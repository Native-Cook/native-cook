import 'dart:math' as math;
import 'dart:ui';

import 'artwork.dart';
import 'motion.dart';

typedef _M = ParcelLockerPickupMotion;

/// What the clock asks the device for: a digit tick, the latch, the door's impact, the pickup.
enum ParcelLockerPickupBuzz { selection, medium, heavy, success }

/// Autoplay and touch on one pose. Autoplay samples the script; touch runs event clocks (open,
/// take, done) and integrates the door's hinge spring at 240 Hz, as the Swift clock does.
class ParcelLockerPickupDriver {
  final pose = ParcelLockerPickupPose();
  bool automatic = false, sleeping = false;
  double loopTime = 0, elapsedTime = 0, touchAt = -10;

  /// 0 rest, 1 opening, 2 taking, 3 folding the receipt.
  int mode = 0;
  double openAt = -10, takeAt = -10, doneAt = -10;

  /// Door velocity in degrees per second; [dragAngle] and [takeFrom] in degrees.
  double velocity = 0, dragAngle = 0, takeFrom = 0;
  bool dragging = false;

  /// Haptics raised by the last [sample] or touch, for the widget to play.
  final buzzes = <ParcelLockerPickupBuzz>[];

  int _target = 0;
  Offset _start = Offset.zero, _last = Offset.zero;
  bool _didPan = false;
  Duration _beganAt = Duration.zero;
  Rect _pressRect = Rect.zero;

  /// The LED's clock: loop time in autoplay, else the elapsed time.
  double get ledTime => automatic ? loopTime : elapsedTime;

  /// Nothing moves until a touch: the open door has settled.
  bool get settled =>
      mode == 1 &&
      elapsedTime - openAt > 2.2 &&
      !dragging &&
      velocity.abs() < .01 &&
      (pose.angle - 104).abs() < .01 &&
      pose.press <= 0;

  /// Whether a touch-driven state still needs frames under Reduce Motion.
  bool get busy =>
      mode != 0 ||
      dragging ||
      pose.angle > 1e-3 ||
      velocity.abs() > 1e-3 ||
      pose.press > 0;

  /// One frame of [dt] seconds.
  void sample(double dt, bool autoPlay, bool reduced) {
    final wallDelta = math.min(math.max(0.0, dt), 1.0);
    final deltaTime = math.min(wallDelta, .05);
    final previousTime = elapsedTime;
    elapsedTime += deltaTime;
    if (autoPlay &&
        !reduced &&
        !automatic &&
        mode == 0 &&
        elapsedTime - touchAt > 2 &&
        pose.angle < .01 &&
        pose.sheet < .001) {
      automatic = true;
      loopTime = 0;
    }
    if (automatic) {
      loopTime = (loopTime + wallDelta) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
      _M.script(loopTime, pose);
      velocity = 0;
      return;
    }
    final openAge = elapsedTime - openAt;
    final takeAge = elapsedTime - takeAt;
    final doneAge = elapsedTime - doneAt;
    if (mode == 1 && openAge - deltaTime < .72 && openAge >= .72) {
      buzzes.add(ParcelLockerPickupBuzz.medium);
      velocity += 120;
    }
    var targetAngle = 0.0, duration = .95, ratio = .7;
    if (mode == 1 && openAge >= .95) targetAngle = 104;
    if (mode == 2 && takeAge < .62) targetAngle = takeFrom;
    if (mode == 2 && takeAge >= .62) {
      duration = .55;
      ratio = .42;
    }
    if (dragging) {
      targetAngle = dragAngle;
      duration = .18;
      ratio = .9;
    }
    final steps = math.max(1, (deltaTime * 240).ceil());
    final step = deltaTime / steps;
    final w = 2 * math.pi / duration;
    for (var i = 0; i < steps; i++) {
      velocity +=
          (w * w * (targetAngle - pose.angle) - 2 * ratio * w * velocity) *
          step;
      pose.angle += velocity * step;
      if (pose.angle < 0) {
        pose.angle = -pose.angle * .3;
        if (velocity < -40) buzzes.add(ParcelLockerPickupBuzz.heavy);
        velocity = -velocity * .3;
      }
    }
    pose.light = mode == 1 || mode == 2
        ? _M.lightAt(openAge) *
              (mode == 2 ? 1 - _M.smooth(.77, 1.02, takeAge) : 1)
        : 0;
    pose.led = switch (mode) {
      1 => openAge < .72 ? 0 : 1,
      2 => takeAge > 1.32 && pose.angle < 3 ? 2 : 1,
      3 => 2,
      _ => 0,
    };
    pose.parcel = mode == 2 || mode == 3
        ? _M.easeInOut(_M.seg(takeAge, 0, .92))
        : 0;
    pose.sheet = mode == 2
        ? (reduced
              ? (takeAge > .45 ? 1 : 0)
              : _M.springStep(takeAge - .45, .6, .86))
        : (mode == 3 ? 1 - _M.easeInOut(_M.seg(doneAge, 0, .5)) : 0);
    pose.digits = mode == 1 || mode == 2
        ? _M.digitsAt(openAge)
        : (mode == 3 ? 4 * (1 - _M.seg(doneAge, 0, .3)) : 0);
    pose.takeAge = mode == 2 ? takeAge : -10;
    pose.fold = mode == 3 ? _M.easeInOut(_M.seg(doneAge, 0, .5)) : 0;
    pose.press = math.max(0, pose.press - deltaTime * 6);
    if (mode == 2 && takeAge - deltaTime < .45 && takeAge >= .45) {
      buzzes.add(ParcelLockerPickupBuzz.success);
    }
    if (mode == 3 && doneAge > .55) {
      mode = 0;
      openAt = takeAt = -10;
    }
    if (mode == 1 &&
        pose.digits.floor() != _M.digitsAt(previousTime - openAt).floor()) {
      buzzes.add(ParcelLockerPickupBuzz.selection);
    }
    if (mode == 2 && takeAge > 4) sleeping = true;
  }

  /// Rebuilds the event clocks from the script's beat, so touch takes over in place.
  void interrupt() {
    sleeping = false;
    touchAt = elapsedTime;
    if (!automatic) return;
    automatic = false;
    if (loopTime >= 8.4 && loopTime < 9.2) {
      mode = 3;
      doneAt = elapsedTime - (loopTime - 8.4);
      takeAt = elapsedTime - (loopTime - 4);
    } else if (loopTime >= 4 && loopTime < 9.2) {
      mode = 2;
      takeAt = elapsedTime - (loopTime - 4);
      openAt = elapsedTime - (loopTime - 1.4);
      takeFrom = _M.openAngle(2.6);
    } else if (loopTime >= 1.4 && loopTime < 9.2) {
      mode = 1;
      openAt = elapsedTime - (loopTime - 1.4);
    } else {
      mode = 0;
    }
  }

  /// Open: the code, the latch and the swing, from rest.
  void open() {
    interrupt();
    if (mode == 0) {
      mode = 1;
      openAt = elapsedTime;
      pose.press = 1;
    }
  }

  /// Done: folds the receipt away.
  void done() {
    interrupt();
    if (mode == 2) {
      mode = 3;
      doneAt = elapsedTime;
    }
  }

  /// Takes the parcel once the door is open far enough to reach inside.
  void take() {
    if (mode == 1 && elapsedTime - openAt > 1.05 && pose.angle > 60) {
      mode = 2;
      takeAt = elapsedTime;
      takeFrom = pose.angle;
    }
  }

  /// Finger down at [point] (scene points), at the event's [time].
  void touchDown(
    Offset point,
    Duration time,
    ParcelLockerPickupGeometry g,
    ParcelLockerPickupLabels labels,
  ) {
    _start = _last = point;
    _target = 0;
    _didPan = false;
    _beganAt = time;
    final sheet = g.sheet(pose.sheet);
    if (Rect.fromLTWH(
      g.doorX - 30,
      g.doorY - 20,
      g.doorWidth + 60,
      g.doorHeight + 40,
    ).contains(point)) {
      _target = 1;
      interrupt();
    } else if (point.dx >= 38 && point.dx <= g.width - 38) {
      if (pose.sheet > .5) {
        final buttonY = sheet.top + labels.receiptButtonTop;
        if (point.dy >= buttonY && point.dy <= buttonY + 50) {
          _target = 3;
          _pressRect = Rect.fromLTWH(18, buttonY - 20, g.width - 36, 100);
        }
      } else {
        final buttonY = sheet.top + labels.pickupButtonTop;
        if (point.dy >= buttonY && point.dy <= buttonY + 52) {
          _target = 2;
          _pressRect = Rect.fromLTWH(18, buttonY - 20, g.width - 36, 102);
        }
      }
    }
  }

  void touchMove(Offset point) {
    if (_target == 1) {
      touchAt = elapsedTime;
      final distance = (point - _start).distance;
      if (!_didPan && distance >= 4) {
        _didPan = true;
        // The parcel pan (6 pt) wins over the door pan (4 pt) when one move crosses both.
        if (distance >= 6) {
          interrupt();
          take();
        } else if (mode == 1 && elapsedTime - openAt > .72) {
          dragging = true;
          dragAngle = pose.angle;
        }
      }
      if (dragging) {
        dragAngle = math.min(
          118,
          math.max(0, dragAngle - (point.dx - _last.dx) * .9),
        );
      }
    }
    _last = point;
  }

  void touchUp(Offset point, Duration time, {required bool cancelled}) {
    final tap =
        (point - _start).distance < 6 &&
        (time - _beganAt).inMicroseconds <= 500000;
    if (_target == 1) {
      if (!cancelled && !_didPan && tap) {
        interrupt();
        take();
      }
      dragging = false;
      touchAt = elapsedTime;
    } else if (_target == 2 && !cancelled && _pressRect.contains(point)) {
      open();
    } else if (_target == 3 && !cancelled && _pressRect.contains(point)) {
      done();
    }
    _target = 0;
  }
}
