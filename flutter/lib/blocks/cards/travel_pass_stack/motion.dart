import 'dart:math' as math;

/// Numbers of Travel Pass Stack (Swift `Metrics`).
abstract final class TravelPassStackMotion {
  static const panelWidth = 350.0, panelHeight = 620.0, panelRadius = 40.0;
  static const cardWidth = 310.0, cardHeight = 184.0, cardRadius = 18.0;
  static const header = 48.0, glyph = 20.0, glyphStroke = 1.6, glyphLeft = 22.0;
  static const titleLeft = 50.0, photoInset = 24.0;
  static const photoWidth = cardWidth - photoInset * 2, photoHeight = 116.0;
  static const photoRadius = 12.0, shadowOpacity = .3, shadowRadius = 16.0;

  /// Top of the first full-size card, and the distance from one card's top to the next.
  static const top = 84.0, step = 106.0;

  /// Cards that fit at full size.
  static const slots = 4;

  // A card pushed one step past the top: how far it still rises, and what is left of it.
  static const recedeLift = 62.0, recedeEase = 12.0, recedeScale = .19;
  static const recedeOpacity = .7, recedeBlur = 2.5, recedeFade = .7;
  static const parallaxRoom = 10.0, parallaxStep = 6.0;
  static const hazeHeight = 64.0, hazeOpacity = .5;

  // The snap after a release: a spring on the scroll position, in cards.
  static const mass = 1.0, stiffness = 180.0, damping = 20.0;
  static const throwTime = .15, rubber = .35;
  static const stretchGain = .03, stretchMax = .1, stretchRate = 10.0;

  // autoPlay loop (seconds): a drag up by two cards, a pause, a drag back down, a rest.
  static const autoCards = 2.0, dragUpAt = .8, dragDownAt = 3.4, dragTime = .9;
  static const dragShare = .85, flickAngle = 2.2, loop = 6.2;

  /// After a touch the loop waits [userHold], then goes home and rests [resumeRest] before it restarts.
  static const userHold = 2.0, resumeRest = 1.2;

  /// A finger's stroke, 0...1: it starts from rest, speeds up and is still moving when it lets go.
  static double flick(double p) =>
      (1 - math.cos(p * flickAngle)) / (1 - math.cos(flickAngle));

  /// Where the loop's finger holds the stack at [t], or null while it is lifted.
  static double? scriptFinger(double t, double travel) {
    if (t >= dragUpAt && t < dragUpAt + dragTime) {
      return travel * dragShare * flick((t - dragUpAt) / dragTime);
    }
    if (t >= dragDownAt && t < dragDownAt + dragTime) {
      return travel * (1 - dragShare * flick((t - dragDownAt) / dragTime));
    }
    return null;
  }

  /// The card a release lands on: the nearest one to where the speed would carry the stack.
  static double snapTarget(double scroll, double velocity, double limit) =>
      (scroll + velocity * throwTime).roundToDouble().clamp(0.0, limit);
}

typedef _M = TravelPassStackMotion;

/// Where a card sits for `u` = its index minus the scroll (0 is the top full-size slot, negative
/// values have been pushed past it and recede). Reused; no allocation.
class TpsPlacement {
  double top = 0, scale = 1, opacity = 1, blur = 0, parallax = 0;

  void set(double u, double stretch) {
    final r = (-u).clamp(0.0, 2.0);
    top =
        _M.top +
        math.max(u, 0) * _M.step -
        (_M.recedeLift * r - _M.recedeEase * r * r) +
        _M.step * stretch * (math.max(u, -2) - 1);
    opacity = r <= 1
        ? 1 - (1 - _M.recedeOpacity) * r
        : math.max(0, _M.recedeOpacity * (1 - (r - 1) / _M.recedeFade));
    parallax = ((1.5 - u) * _M.parallaxStep).clamp(
      -_M.parallaxRoom,
      _M.parallaxRoom,
    );
    scale = 1 - _M.recedeScale * r;
    blur = _M.recedeBlur * r;
  }
}

/// Per-frame state of the stack (Swift `Simulation`): `scroll` counts cards pushed past the top.
class TpsSimulation {
  double clock = 0;
  bool looping = false;

  /// Seconds the loop still waits after a touch.
  double hold = 0;
  bool dragging = false, scripted = false;
  double scroll = 0, seen = 0, velocity = 0, target = 0, stretch = 0;

  void sync({required bool looping}) {
    this.looping = looping;
    hold = 0;
    clock = 0;
    scripted = false;
    target = 0;
    if (looping) {
      scroll = 0;
      velocity = 0;
    }
  }

  /// One frame of [dt] seconds (at most 0.064).
  void advance(double dt, double limit, {required bool reduced}) {
    if (dt <= 0) return;
    if (dragging) {
      velocity += ((scroll - seen) / dt - velocity) * .5;
    } else {
      if (hold > 0) {
        hold -= dt;
        // Time is up: the stack goes home and the loop starts over from its rest.
        if (hold <= 0 && looping) {
          target = 0;
          clock = _M.loop - _M.resumeRest;
        }
      } else if (looping) {
        clock += dt;
        if (clock >= _M.loop - 1e-9) {
          clock = math.max(0, clock - _M.loop);
          scroll = 0;
          velocity = 0;
          target = 0;
        }
        final finger = _M.scriptFinger(clock, math.min(_M.autoCards, limit));
        if (finger != null) {
          velocity = (finger - scroll) / dt;
          scroll = finger;
          scripted = true;
        } else if (scripted) {
          scripted = false;
          target = _M.snapTarget(scroll, velocity, limit);
        }
      }
      if (!scripted) {
        if (reduced) {
          scroll = target;
          velocity = 0;
        } else {
          velocity +=
              (_M.stiffness * (target - scroll) - _M.damping * velocity) /
              _M.mass *
              dt;
          scroll += velocity * dt;
        }
      }
    }
    seen = scroll;
    final pull = reduced
        ? 0.0
        : math.min(velocity.abs() * _M.stretchGain, _M.stretchMax);
    stretch += (pull - stretch) * (1 - math.exp(-dt * _M.stretchRate));
  }

  /// A fresh looping stack stepped at 60 Hz up to loop time [t]: the frame `previewTime` shows.
  void replay(double t, double limit) {
    scroll = seen = velocity = target = stretch = 0;
    dragging = scripted = false;
    sync(looping: true);
    final steps = (t * 60).round();
    for (var i = 0; i < steps; i++) {
      advance(1 / 60, limit, reduced: false);
    }
  }

  bool get still =>
      !dragging &&
      !scripted &&
      hold <= 0 &&
      (scroll - target).abs() < 1e-4 &&
      velocity.abs() < 1e-3 &&
      stretch < 1e-4;
}
