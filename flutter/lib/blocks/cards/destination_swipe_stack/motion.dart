import 'dart:math' as math;

/// Where and how one card is drawn.
class DestinationSwipeStackPose {
  double x = 0, y = 0, rotation = 0, scale = 1;

  /// Opacity of the whole card, of the grey ghost body, and of the dark face.
  double alpha = 1, ghost = .34, face = 0, blur = 0, z = 1;

  void reset() {
    x = y = rotation = 0;
    scale = alpha = 1;
    ghost = DestinationSwipeStackMotion.ghostA.$5;
    face = blur = 0;
    z = 1;
  }
}

/// Numbers and pure functions of the destination swipe stack (the Swift `Metrics` and helpers).
abstract final class DestinationSwipeStackMotion {
  static const width = 340.0, height = 615.0, centerY = 270.0;
  static const cardWidth = 236.0,
      cardHeight = 342.0,
      cardRadius = 20.0,
      iconSize = 18.0;
  static const bleed = 40.0,
      fade = 96.0,
      glowRadius = 250.0,
      glowStretch = 1.15;

  // Slots: (x, y, rotation, scale, ghost opacity).
  static const ghostA = (16.0, -8.0, 12.0, .97, .34);
  static const ghostB = (-18.0, 2.0, -15.0, .94, .2);
  static const dropX = 12.0,
      dropY = 359.0,
      dropRotation = -7.0,
      dropScale = .84,
      dropAlpha = .5,
      dropBlur = 5.0;

  static const swipe = 1.1, swipeReduced = .35;
  static const loop = 8.0, first = .8, step = loop / 4, userHold = 2.5;

  static const stiffness = 160.0, damping = 15.0, mass = 1.0;
  static const returnStiffness = 260.0, returnDamping = 24.0;
  static const dragGain = .55, dragGainUp = .2, dragTilt = .06, commit = 56.0;

  /// The longest frame the native deck integrates.
  static const maxStep = .064;

  static int wrapIndex(int index, int count) =>
      ((index % count) + count) % count;
  static double segment(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);
  static double easeOut(double t) => 1 - math.pow(1 - t, 3).toDouble();
  static double easeInOut(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(2 - 2 * t, 3) / 2;
  static double smooth(double t) => t * t * (3 - 2 * t);
  static double mix(double a, double b, double t) => a + (b - a) * t;

  /// Step response of the arriving cards' spring: 0 to 1 with one overshoot.
  static double springStep(double s) {
    if (s <= 0) return 0;
    final omega = math.sqrt(stiffness / mass);
    final zeta = damping / (2 * math.sqrt(stiffness * mass));
    final damped = omega * math.sqrt(1 - zeta * zeta);
    return 1 -
        math.exp(-zeta * omega * s) *
            (math.cos(damped * s) +
                zeta * omega / damped * math.sin(damped * s));
  }

  static double settle(double part, double delay) =>
      mix(springStep((part - delay) * swipe), 1, smooth(segment(part, .85, 1)));

  /// Cards swiped away [clock] seconds into the loop (four cards).
  static double script(double clock, int count) {
    var done = 0.0;
    for (var i = 0; i < count; i++) {
      done += segment(clock, first + step * i, first + step * i + swipe);
    }
    return done;
  }

  /// Place of card [index]: 0 in front, 1 and 2 the ghosts, `count - 1` the dropped card.
  static double relative(int index, double pos, int count) {
    final n = count.toDouble();
    var place = (index - pos).remainder(n);
    if (place <= -1) place += n;
    if (place > n - 1) place -= n;
    return place;
  }

  static double glowWeight(double place) =>
      smooth(math.max(0, 1 - place.abs()));

  static void pose(
    DestinationSwipeStackPose p,
    double place,
    int count,
    double dragX,
    double dragY,
    bool reduced,
  ) {
    var fade = 1.0;
    if (reduced) {
      final nearest = place.roundToDouble();
      fade = 1 - 2 * (place - nearest).abs();
      place = nearest;
      dragX = 0;
      dragY = 0;
    }
    p.reset();
    final last = count - 1.0;
    if (place <= 0) {
      // The front card on its way down: a quick tilt one way, then the fall turns it the other way.
      final t = -place;
      final fall = easeInOut(segment(t, 0, .62));
      p
        ..x = dropX * fall + dragX
        ..y = dropY * fall + dragY
        ..rotation =
            10 * easeOut(segment(t, 0, .28)) +
            (dropRotation - 10) * easeInOut(segment(t, .22, .8)) +
            dragX * dragTilt
        ..scale = mix(1, dropScale, fall)
        ..alpha = mix(1, dropAlpha, smooth(segment(t, .1, .62)))
        ..blur = dropBlur * smooth(segment(t, .08, .6))
        ..face = 1
        ..z = 4;
    } else if (place <= 1) {
      // The first ghost turns upright and becomes the front card, with a small lift on the way.
      final part = 1 - place, s = settle(part, .1);
      p
        ..x = ghostA.$1 * (1 - s)
        ..y = ghostA.$2 * (1 - s)
        ..rotation = ghostA.$3 * (1 - s)
        ..scale =
            mix(ghostA.$4, 1, s) +
            .035 * math.sin(math.pi * segment(part, .1, .75))
        ..face = easeOut(segment(part, .08, .5))
        ..z = 3;
    } else if (place <= 2) {
      // The second ghost swings over to the first ghost's angle a moment later.
      final s = settle(2 - place, .2);
      p
        ..x = mix(ghostB.$1, ghostA.$1, s)
        ..y = mix(ghostB.$2, ghostA.$2, s)
        ..rotation = mix(ghostB.$3, ghostA.$3, s)
        ..scale = mix(ghostB.$4, ghostA.$4, s)
        ..ghost = mix(ghostB.$5, ghostA.$5, s)
        ..z = 2;
    } else if (place > last - 1 && last - place < .3) {
      // The dropped card sinks out of sight before it comes back as a ghost.
      final gone = segment(last - place, 0, .3);
      p
        ..x = dropX
        ..y = dropY + 26 * gone
        ..rotation = dropRotation
        ..scale = dropScale
        ..alpha = dropAlpha * (1 - gone)
        ..blur = dropBlur
        ..face = 1
        ..z = 4;
    } else {
      // A new ghost swings in at the back of the stack.
      final part = 3 - place, s = settle(part, .36);
      p
        ..x = ghostB.$1 - 14 * (1 - s)
        ..y = ghostB.$2 + 10 * (1 - s)
        ..rotation = ghostB.$3 - 16 * (1 - s)
        ..scale = ghostB.$4 - .03 * (1 - s)
        ..alpha = easeOut(segment(part, .36, .8))
        ..ghost = ghostB.$5;
    }
    p.alpha *= fade;
  }
}
