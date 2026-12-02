import 'dart:math' as math;

/// Shared motion equations and the deterministic 9 s autoplay script (Swift's `TapRidePassMotion`).
abstract final class TapRidePassMotion {
  static const loop = 9.0;

  static double segment(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  /// Cubic smoothstep across the interval; reversing it reverses the ramp.
  static double smooth(double a, double b, double x) {
    final t = segment(x, a, b);
    return t * t * (3 - 2 * t);
  }

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();

  /// Closed-form spring response from rest at 0 toward 1.
  static double springStep(double t, double duration, double ratio) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / duration;
    if (ratio >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(1 - ratio * ratio);
    return 1 -
        math.exp(-ratio * w * t) *
            (math.cos(wd * t) + ratio * w / wd * math.sin(wd * t));
  }

  /// One semi-implicit spring step; returns (position, velocity).
  static (double, double) spring(
    double x,
    double v,
    double target,
    double duration,
    double ratio,
    double h,
  ) {
    final w = 2 * math.pi / duration;
    final nv = v + (w * w * (target - x) - 2 * ratio * w * v) * h;
    return (x + nv * h, nv);
  }

  static double bezier(double a, double b, double c, double d, double u) {
    final k = 1 - u;
    return k * k * k * a +
        3 * k * k * u * b +
        3 * k * u * u * c +
        u * u * u * d;
  }

  /// Seconds since the read: print 0.58–1.33 to 0.36, then rise 1.33–2.03 to 1.
  static double ticketAfter(double tt) =>
      easeOut(segment(tt, .58, 1.33)) * .36 +
      easeInOut(segment(tt, 1.33, 2.03)) * .64;

  /// Balance roll progress over 2.23–2.83 s after the read.
  static double rollAfter(double tt) => easeInOut(segment(tt, 2.23, 2.83));

  /// Autoplay beats: rest to 1.2, lift to 1.45, approach to 2.8, read at 3.12; the card returns as
  /// paper prints at 3.7–4.45, rises at 4.45–5.15 and rolls at 5.35–5.95; close at 7.05–7.8; from
  /// 8.3 the pose equals the opening rest. Writes the pose into [d].
  static void script(
    double loopTime,
    TapRidePassGeometry layout,
    TapRidePassDriver d,
  ) {
    if (loopTime >= 8.3 || loopTime < 1.2) {
      d
        ..cardX = layout.homeX
        ..cardY = layout.homeY
        ..lift = 0
        ..ticketProgress = 0
        ..roll = 0
        ..tapAge = -10;
      return;
    }
    final approachX = layout.readerX + 26;
    final approachY = layout.readerY + 88;
    var cardX = layout.homeX;
    var cardY = layout.homeY;
    if (loopTime >= 1.45 && loopTime < 2.8) {
      final u = easeInOut(segment(loopTime, 1.45, 2.8));
      cardX = bezier(
        layout.homeX,
        layout.homeX - 40,
        approachX + 60,
        approachX,
        u,
      );
      cardY = bezier(
        layout.homeY,
        layout.homeY - 110,
        approachY + 90,
        approachY,
        u,
      );
    } else if (loopTime >= 2.8) {
      final k = springStep(loopTime - 2.8, .3, .66);
      final dockedX = approachX + (layout.readerX - approachX) * k;
      final dockedY = approachY + (layout.readerY - approachY) * k;
      final back = springStep(loopTime - 3.12 - .43, .5, .8);
      cardX = dockedX + (layout.homeX - dockedX) * back;
      cardY = dockedY + (layout.homeY - dockedY) * back;
    }
    final lift =
        easeOut(segment(loopTime, 1.2, 1.45)) *
        (1 - easeInOut(segment(loopTime, 2.8, 3.1)));
    final age = loopTime - 3.12;
    d
      ..cardX = cardX
      ..cardY = cardY
      ..lift = lift
      ..ticketProgress =
          ticketAfter(age) * (1 - easeInOut(segment(loopTime, 7.05, 7.8)))
      ..roll = rollAfter(age) * (1 - segment(loopTime, 7.75, 7.8))
      ..tapAge = age;
  }
}

/// Screen geometry in points, safe area included. The validator art is 697 × 1440 px, the card 1600 × 1009.
class TapRidePassGeometry {
  TapRidePassGeometry(this.width, this.height, this.safeTop, this.safeBottom);

  final double width, height, safeTop, safeBottom;

  double get validatorScale => math.min(width * .78, 330) / 694;
  double get validatorWidth => 697 * validatorScale;
  double get validatorHeight => 1440 * validatorScale;
  double get validatorX => (width - validatorWidth) / 2;
  double get validatorY => height * .3 - 2 * validatorScale;
  double get readerX => validatorX + 346 * validatorScale;
  double get readerEllipseY => validatorY + 206 * validatorScale;
  double get readerY => readerEllipseY - 2;
  double get readerRadiusX => 166 * validatorScale;
  double get readerRadiusY => 105 * validatorScale;
  double get slotY => validatorY + 380 * validatorScale;
  double get slotWidth => 399 * validatorScale;
  double get cardWidth => math.min(width - 32, 372);
  double get cardHeight => cardWidth * 1009 / 1600;
  double get homeX => width / 2;
  double get homeY => height - safeBottom - 18 - cardHeight / 2;
  double get dockScale => readerRadiusX * 2 * 1.22 / cardWidth;
  double get homeDistance =>
      math.sqrt(math.pow(homeX - readerX, 2) + math.pow(homeY - readerY, 2));
  double get ticketWidth => math.min(width - 48, 340);
  static const ticketHeight = 430.0;
  double get ticketY => safeTop + 355;
  double get printedWidth => slotWidth * .86;
  double get printedHeight => printedWidth * ticketHeight / ticketWidth;
  double get printedExposure => printedHeight * .42;

  bool same(TapRidePassGeometry o) =>
      o.width == width &&
      o.height == height &&
      o.safeTop == safeTop &&
      o.safeBottom == safeBottom;
}

/// Haptics the driver asks for.
enum TapRidePassCue { tick, dock, read }

typedef _M = TapRidePassMotion;

double _hypot(double x, double y) => math.sqrt(x * x + y * y);

/// Autoplay, touch interruption, spring integration and read/print feedback (Swift's `TapRidePassDriver`).
/// Modes: 0 rest, 1 drag, 2 return, 3 assist, 4 dock, 5 read, 6 close.
class TapRidePassDriver {
  bool scripted = false;
  int mode = 0;
  double loopTime = 0, breathingTime = 0, now = 0, lastTouchTime = -10;
  bool held = false;
  double cardX = 0, cardY = 0, velocityX = 0, velocityY = 0;
  double fingerX = 0, fingerY = 0, dragStartX = 0, dragStartY = 0;
  double lift = 0,
      tiltDegrees = 0,
      tiltVelocity = 0,
      ticketProgress = 0,
      roll = 0;
  double dockTime = -10,
      tapTime = -10,
      tapAge = -10,
      closeTime = -10,
      closeProgress = 0;
  double tickPhase = 0, lastTickTime = -10, proximity = 0;
  double balance = 18.4;
  bool reduceMotion = false;
  bool _dragStarted = false;
  TapRidePassGeometry? geometry;
  final cues = <TapRidePassCue>[];

  double get balanceAfterFare {
    final remaining = (balance * 100 - 275).roundToDouble() / 100;
    return remaining < 2.75 ? remaining + 20 : remaining;
  }

  /// Whether nothing moves (Reduce Motion lets the clock stop there).
  bool get still =>
      !scripted &&
      (mode == 0 || (mode == 5 && tapAge >= 2.83)) &&
      !held &&
      (tiltDegrees.abs() + tiltVelocity.abs()) < .001 &&
      (mode != 0 ||
          (cardX - (geometry?.homeX ?? cardX)).abs() +
                  (cardY - (geometry?.homeY ?? cardY)).abs() <
              .4);

  void configure(TapRidePassGeometry layout) {
    final g = geometry;
    if (g == null || !g.same(layout)) {
      geometry = layout;
      if (mode == 0) {
        cardX = layout.homeX;
        cardY = layout.homeY;
      }
    }
  }

  /// The loop frozen at [t]: the script's pose, with the cadence and the tilt spring replayed at 60 Hz.
  void pin(double t, TapRidePassGeometry layout) {
    configure(layout);
    scripted = true;
    mode = 0;
    loopTime = breathingTime = now = 0;
    tickPhase = 0;
    lastTickTime = -10;
    cardX = layout.homeX;
    cardY = layout.homeY;
    velocityX = velocityY = tiltDegrees = tiltVelocity = lift = ticketProgress =
        roll = proximity = 0;
    tapAge = -10;
    final target = math.max(0.0, t);
    final frames = (target * 60).floor();
    for (var i = 0; i < frames; i++) {
      step(1 / 60, layout, true);
    }
    final remainder = target - frames / 60;
    if (remainder > 1e-10) step(remainder, layout, true);
    loopTime = target % _M.loop;
    breathingTime = loopTime;
    _M.script(loopTime, layout, this);
    cues.clear();
  }

  /// Advances by [dt] seconds in steps of at most 0.05 s.
  void sample(double dt, TapRidePassGeometry layout, bool autoplay) {
    configure(layout);
    var remaining = math.min(math.max(0.0, dt), 1.0);
    while (remaining > 1e-9) {
      final h = math.min(remaining, .05);
      step(h, layout, autoplay && !reduceMotion);
      remaining -= h;
    }
  }

  void step(double dt, TapRidePassGeometry layout, bool autoplay) {
    now += dt;
    final previousX = cardX;
    if (autoplay &&
        !scripted &&
        mode == 0 &&
        now - lastTouchTime > 2 &&
        ticketProgress < .001) {
      final phase = breathingTime % 3;
      if (phase < 1.15) {
        loopTime = phase;
        scripted = true;
      } else if (phase >= 2.3) {
        loopTime = phase + 6;
        scripted = true;
      }
    }
    if (scripted) {
      loopTime = (loopTime + dt) % 9;
      breathingTime = loopTime;
      _M.script(loopTime, layout, this);
      velocityX = (cardX - previousX) / dt;
    } else {
      breathingTime = (breathingTime + dt) % 9;
      final substeps = math.max(1, (dt * 240).ceil());
      final h = dt / substeps;
      for (var i = 0; i < substeps; i++) {
        var targetX = layout.homeX,
            targetY = layout.homeY,
            duration = .5,
            ratio = .8;
        if (mode == 1) {
          final dx = layout.readerX - fingerX, dy = layout.readerY - fingerY;
          final d = _hypot(dx, dy);
          final pull = .6 * math.pow(_M.smooth(150, 40, d), 1.4);
          targetX = fingerX + dx * pull;
          targetY = fingerY + dy * pull;
          duration = .12;
          ratio = .95;
        } else if (mode == 3) {
          targetX = layout.readerX;
          targetY = layout.readerY;
          duration = .7;
          ratio = .88;
        } else if (mode == 4 || (mode == 5 && now - tapTime < .43)) {
          targetX = layout.readerX;
          targetY = layout.readerY;
          duration = .3;
          ratio = .66;
        }
        final x = _M.spring(cardX, velocityX, targetX, duration, ratio, h);
        cardX = x.$1;
        velocityX = x.$2;
        final y = _M.spring(cardY, velocityY, targetY, duration, ratio, h);
        cardY = y.$1;
        velocityY = y.$2;
      }
      final targetLift = mode == 3 || (held && mode <= 2) ? 1.0 : 0.0;
      lift +=
          (targetLift - lift) *
          (1 - math.exp(-dt * (targetLift > lift ? 18 : 12)));
      if ((mode == 1 || mode == 3) &&
          _hypot(cardX - layout.readerX, cardY - layout.readerY) < 46) {
        mode = 4;
        dockTime = now;
        held = false;
        cues.add(TapRidePassCue.dock);
      }
      if (mode == 4 && now - dockTime > .55) {
        mode = 5;
        tapTime = now;
        cues.add(TapRidePassCue.read);
      }
      if (mode == 5) {
        final age = now - tapTime;
        ticketProgress = reduceMotion
            ? (age > .3 ? 1 : 0)
            : _M.ticketAfter(age);
        roll = _M.rollAfter(age);
      }
      if (mode == 6) {
        final amount = _M.easeInOut(
          _M.segment(now - closeTime, 0, reduceMotion ? .25 : .75),
        );
        ticketProgress = closeProgress * (1 - amount);
        if (amount >= 1 &&
            (cardX - layout.homeX).abs() + (cardY - layout.homeY).abs() < .4) {
          mode = 0;
          ticketProgress = 0;
          roll = 0;
          tapTime = -10;
        }
      }
      if (mode == 2 &&
          (cardX - layout.homeX).abs() + (cardY - layout.homeY).abs() < .4 &&
          velocityX.abs() + velocityY.abs() < 4) {
        mode = 0;
        cardX = layout.homeX;
        cardY = layout.homeY;
        velocityX = velocityY = 0;
      }
      tapAge = tapTime > 0 ? now - tapTime : -10;
    }
    final tilt = _M.spring(
      tiltDegrees,
      tiltVelocity,
      reduceMotion ? 0 : (velocityX * .01).clamp(-6.0, 6.0),
      .5,
      .7,
      dt,
    );
    tiltDegrees = tilt.$1;
    tiltVelocity = tilt.$2;
    // A settled tilt is zero, not 1e-14: a card a hair off square rasterizes its edge differently.
    if (tiltDegrees.abs() + tiltVelocity.abs() < 1e-6)
      tiltDegrees = tiltVelocity = 0;
    final nearness =
        1 -
        math.min(
          1.0,
          _hypot(cardX - layout.readerX, cardY - layout.readerY) /
              layout.homeDistance,
        );
    final sensing = scripted ? loopTime < 3.12 : mode >= 1 && mode <= 4;
    proximity = sensing ? math.pow(nearness, 1.3).toDouble() : 0;
    final rate = proximity > .05 && !reduceMotion
        ? 1.2 + 7.3 * math.pow(proximity, 1.6)
        : 0.0;
    final previousTick = tickPhase.floor();
    tickPhase += rate * dt;
    if (tickPhase.floor() != previousTick) {
      lastTickTime = now;
      if (!scripted) cues.add(TapRidePassCue.tick);
    }
    if (scripted && loopTime < .05) tickPhase = 0;
  }

  /// Hands the current scripted phase to touch control without changing the visible pose.
  void interrupt() {
    lastTouchTime = now;
    if (!scripted) return;
    scripted = false;
    if (loopTime >= 7.05 && ticketProgress > .001) {
      mode = 6;
      closeTime = now;
      closeProgress = ticketProgress;
    } else if (loopTime >= 3.12) {
      mode = 5;
      tapTime = now - (loopTime - 3.12);
    } else if (loopTime >= 2.8) {
      mode = 4;
      dockTime = now - (loopTime - 2.8) * .5;
    } else {
      mode = 2;
    }
  }

  /// Sends a resting or returning card to the reader (a tap, or assistive technology).
  void assist() {
    interrupt();
    if (mode == 0 || mode == 2) mode = 3;
  }

  /// Starts the ticket's return and charges the fare for a ride completed by hand.
  void close() {
    if (!scripted) balance = balanceAfterFare;
    interrupt();
    if (mode == 5 || ticketProgress > .001) {
      mode = 6;
      closeTime = now;
      closeProgress = ticketProgress;
    }
  }

  void begin() {
    interrupt();
    held = true;
    _dragStarted = false;
  }

  /// Follows the translation from touch-down; the magnetic pull is applied while integrating.
  void drag(double tx, double ty) {
    lastTouchTime = now;
    if (!_dragStarted && _hypot(tx, ty) >= 3) {
      _dragStarted = true;
      if (mode == 0 || mode == 2 || mode == 3) {
        mode = 1;
        dragStartX = fingerX = cardX;
        dragStartY = fingerY = cardY;
      }
    }
    if (mode == 1) {
      fingerX = dragStartX + tx;
      fingerY = dragStartY + ty;
    }
  }

  /// Releases a drag toward home, or treats a touch that did not move as a tap.
  void end() {
    held = false;
    lastTouchTime = now;
    if (mode == 1) mode = 2;
    if (!_dragStarted) assist();
  }
}

/// One frame's drawing values: positions and sizes in points, rotations in radians, the rest 0…1.
class TapRidePassDrawing {
  double cardX = 0,
      cardY = 0,
      dockProgress = 0,
      cardScale = 1,
      rotationX = 0,
      rotationZ = 0,
      coil = 0;
  double ringAlpha = 0,
      ringSuccess = 0,
      rippleScale = 1,
      rippleAlpha = 0,
      flash = 0,
      shockScale = 1,
      shockAlpha = 0;
  double paperX = 0,
      paperY = 0,
      paperWidth = 0,
      paperHeight = 0,
      paperExpansion = 0;
  bool inSlot = true;

  void resolve(TapRidePassDriver d, TapRidePassGeometry l, bool reduceMotion) {
    final distance = _hypot(d.cardX - l.readerX, d.cardY - l.readerY);
    dockProgress = _M.smooth(
      0,
      1,
      1 - math.min(1.0, distance / l.homeDistance),
    );
    cardScale = (1 + (l.dockScale - 1) * dockProgress) * (1 + .035 * d.lift);
    rotationX = math.acos(105 / 166) * dockProgress;
    rotationZ = d.tiltDegrees * math.pi / 180 * (1 - dockProgress);
    cardX = d.cardX;
    cardY =
        d.cardY + _M.smooth(.45, .95, d.ticketProgress) * l.cardHeight * .78;
    final tickPulse =
        math.max(0.0, 1 - (d.now - d.lastTickTime) / .22) * d.proximity;
    coil = math.min(
      1.0,
      .85 * math.pow(d.proximity, 1.2) +
          .35 * tickPulse +
          (d.tapAge > 0 ? math.max(0.0, 1 - d.tapAge / .9) : 0),
    );
    ringAlpha = math.min(
      1.0,
      .32 +
          .1 * math.sin(2 * math.pi * d.breathingTime / 3) +
          .45 * d.proximity +
          .3 * math.max(0.0, 1 - (d.now - d.lastTickTime) / .25) * d.proximity +
          .5 * _M.smooth(0, .3, d.ticketProgress),
    );
    final success = d.tapAge > 0
        ? _M.smooth(.15, .45, d.tapAge) * (d.mode == 0 && !d.scripted ? 0 : 1)
        : 0.0;
    ringSuccess = math.min(
      success,
      d.scripted ? 1 - _M.smooth(7.05, 7.8, d.loopTime) : 1.0,
    );
    rippleScale =
        1 + .55 * _M.easeOut(_M.segment(d.now - d.lastTickTime, 0, .6));
    rippleAlpha = reduceMotion
        ? 0
        : math.max(0.0, 1 - (d.now - d.lastTickTime) / .6) * .7 * d.proximity;
    flash = d.tapAge < 0
        ? 0
        : _M.smooth(0, .05, d.tapAge) * (1 - _M.smooth(.05, .6, d.tapAge));
    shockScale = 1 + 3.2 * _M.easeOut(_M.segment(d.tapAge, 0, .8));
    shockAlpha = d.tapAge < 0 || reduceMotion
        ? 0
        : math.max(0.0, 1 - d.tapAge / .8) * .85;
    final rise = d.ticketProgress <= .36 ? 0.0 : (d.ticketProgress - .36) / .64;
    final exposed = d.ticketProgress <= .36
        ? l.printedExposure * d.ticketProgress / .36
        : l.printedExposure +
              (l.printedHeight + 6 - l.printedExposure) *
                  _M.smooth(0, .4, rise);
    final printedY = l.slotY - exposed + l.printedHeight / 2;
    paperExpansion = _M.smooth(.4, 1, rise);
    paperWidth =
        l.printedWidth + (l.ticketWidth - l.printedWidth) * paperExpansion;
    paperHeight = paperWidth * TapRidePassGeometry.ticketHeight / l.ticketWidth;
    paperX = l.readerX + (l.homeX - l.readerX) * paperExpansion;
    paperY = printedY + (l.ticketY - printedY) * paperExpansion;
    inSlot = _M.smooth(0, .4, rise) < 1;
  }
}
