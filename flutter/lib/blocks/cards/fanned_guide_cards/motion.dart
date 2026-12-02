import 'dart:math' as math;

/// The numbers of the Swift `Metrics` enum (points, seconds, degrees).
abstract final class FannedGuideCardsMetrics {
  /// The box the fan is laid out in; the side cards reach a little beyond it.
  static const width = 350.0, height = 330.0;

  static const cardWidth = 200.0, cardHeight = 300.0, radius = 20.0;

  /// The white frame around the photo.
  static const frame = 8.0;
  static const photoWidth = 184.0, photoHeight = 216.0, photoRadius = 14.0;
  static const nameHeight = 34.0, buttonHeight = 34.0;

  /// The round badge in the photo's top right corner: its radius, its inset from the card's edges,
  /// the gap the photo leaves around it and the radius that rounds the cut's shoulders.
  static const badge = 16.0, badgeInset = 6.0, badgeGap = 4.0, shoulder = 5.0;

  // The spring every card moves on (mass 1), and when it counts as settled.
  static const stiffness = 180.0, damping = 16.0, settled = 1.4;

  /// In a swap the card that leaves the front starts this long after the one that comes in, and the
  /// third card is nudged this long after that.
  static const swapStagger = .04;

  /// How far the third card leans away from a swap, in points and degrees.
  static const kickX = 9.0, kickAngle = 4.0;

  // Dragging the front card.
  static const dragY = .3, tiltPerPoint = .07, tiltMax = 12.0, dragThrow = 70.0;
  static const dragSlop = 8.0;

  // On appear the cards deal out from one pile.
  static const dealAt = [.35, .43, .51];
  static const pileScale = .8;
  static const pileAngles = [-7.0, 0.0, 5.0];

  /// autoPlay: taps on the right, left, left and right card bring every card to the front once and
  /// leave the fan as it started.
  static const tapsAt = [1.5, 3.7, 5.9, 8.1];
  static const tapSides = [2, 0, 0, 2];
  static const loop = 8.8;

  /// After a touch the loop waits this long before it starts again from rest.
  static const userHold = 2.0;

  /// A frame longer than this is clamped, as the Swift simulation does.
  static const maxStep = .064;

  /// The button's press: scale and duration of `timingCurve(0.23, 1, 0.32, 1)`.
  static const pressScale = .97, pressTime = .13;
}

typedef _M = FannedGuideCardsMetrics;

/// Where a card is drawn: offset from the fan's centre, angle (degrees), scale and how far in
/// front it is (1 in front, 0 at the sides).
class FannedGuideCardsPose {
  FannedGuideCardsPose(this.x, this.y, this.angle, this.scale, this.front);
  double x, y, angle, scale, front;

  void setFrom(FannedGuideCardsPose p) {
    x = p.x;
    y = p.y;
    angle = p.angle;
    scale = p.scale;
    front = p.front;
  }
}

class _Card {
  _Card(this.slot, this.from, this.at);

  /// 0 left, 1 front, 2 right.
  final int slot;
  final FannedGuideCardsPose from;

  /// When it set off for its slot.
  final double at;

  /// A nudge away from a swap it took no part in: its direction and when it began.
  double kick = 0, kickAt = 0;
}

/// A spring let go at 0 and heading for 1, [t] seconds on (zero before it starts).
double fannedSpringStep(double t) {
  if (t <= 0) return 0;
  if (t >= _M.settled) return 1;
  const decay = _M.damping / 2;
  final pulse = math.sqrt(_M.stiffness - decay * decay);
  return 1 -
      math.exp(-decay * t) *
          (math.cos(pulse * t) + decay / pulse * math.sin(pulse * t));
}

/// The same spring struck at rest: it swings out and back to 0.
double fannedSpringKick(double t) {
  if (t <= 0 || t >= _M.settled) return 0;
  const decay = _M.damping / 2;
  final pulse = math.sqrt(_M.stiffness - decay * decay);
  return math.exp(-decay * t) * math.sin(pulse * t);
}

/// Where the three cards are and how they got there. A card's place is a function of time: it
/// springs from the pose it had when it last changed slot to the pose of its slot.
class FannedGuideCardsDeck {
  /// The fan at rest, or, with [dealtAt], a pile that deals itself out from that moment.
  FannedGuideCardsDeck({double? dealtAt}) {
    for (var i = 0; i < 3; i++) {
      final slot = slots[i];
      if (dealtAt == null) {
        _cards[i] = _Card(i, slot, -10);
      } else {
        final pile = FannedGuideCardsPose(
          0,
          slots[1].y,
          _M.pileAngles[i],
          _M.pileScale,
          slot.front,
        );
        _cards[i] = _Card(i, pile, dealtAt + _M.dealAt[i]);
      }
    }
  }

  static final slots = [
    FannedGuideCardsPose(-100, -26, -8, .7, 0),
    FannedGuideCardsPose(0, 6, -3, .9, 1),
    FannedGuideCardsPose(100, 12, 12, .7, 0),
  ];

  final _cards = List<_Card?>.filled(3, null);

  /// The card under the finger (-1 for none) and the finger's travel.
  int dragCard = -1;
  double dragX = 0, dragY = 0;

  int slotOf(int index) => _cards[index]!.slot;
  int cardAt(int slot) => _cards.indexWhere((c) => c!.slot == slot);

  /// Whether any spring still moves at [time].
  bool animating(double time) {
    for (final c in _cards) {
      if (time - c!.at < _M.settled ||
          time - c.kickAt < _M.settled && c.kick != 0)
        return true;
    }
    return false;
  }

  /// Writes the pose of card [index] at [time] into [out].
  void pose(int index, double time, bool calm, FannedGuideCardsPose out) {
    final card = _cards[index]!;
    final to = slots[card.slot];
    final from = card.from;
    // Reduced motion: a card jumps to its slot.
    final p = calm
        ? (time >= card.at ? 1.0 : 0.0)
        : fannedSpringStep(time - card.at);
    final nudge = calm ? 0.0 : card.kick * fannedSpringKick(time - card.kickAt);
    out
      ..x = from.x + (to.x - from.x) * p + _M.kickX * nudge
      ..y = from.y + (to.y - from.y) * p
      ..angle = from.angle + (to.angle - from.angle) * p + _M.kickAngle * nudge
      ..scale = from.scale + (to.scale - from.scale) * p
      ..front = from.front + (to.front - from.front) * p;
    if (dragCard == index) {
      out
        ..x += dragX
        ..y += dragY * _M.dragY
        ..angle += (dragX * _M.tiltPerPoint).clamp(-_M.tiltMax, _M.tiltMax);
    }
  }

  FannedGuideCardsPose _snapshot(int index, double time, bool calm) {
    final p = FannedGuideCardsPose(0, 0, 0, 1, 0);
    pose(index, time, calm, p);
    return p;
  }

  /// The card at [side] (0 left, 2 right) comes to the front, the front card takes its slot and the
  /// third card leans away for a moment.
  void swap(int side, double time, bool calm) {
    final coming = cardAt(side), leaving = cardAt(1);
    if (coming < 0 || leaving < 0) return;
    final third = 3 - coming - leaving;
    final comingFrom = _snapshot(coming, time, calm),
        leavingFrom = _snapshot(leaving, time, calm);
    _cards[coming] = _Card(1, comingFrom, time);
    _cards[leaving] = _Card(side, leavingFrom, time + _M.swapStagger);
    _cards[third]!
      ..kick = side == 2 ? -1 : 1
      ..kickAt = time + _M.swapStagger * 2;
    dragCard = -1;
    dragX = dragY = 0;
  }

  /// The dragged card is let go and springs back to its slot.
  void settle(double time, bool calm) {
    if (dragCard < 0) return;
    final index = dragCard;
    final from = _snapshot(index, time, calm);
    _cards[index] = _Card(_cards[index]!.slot, from, time);
    dragCard = -1;
    dragX = dragY = 0;
  }

  /// The deck the loop shows at loop time [t]: the fan at rest, the previous loop's taps and then
  /// this loop's taps up to [t] (the last swap of a loop is still settling when the next begins).
  static FannedGuideCardsDeck at(double t) {
    final deck = FannedGuideCardsDeck();
    for (var cycle = -1; cycle <= 0; cycle++) {
      for (var i = 0; i < _M.tapsAt.length; i++) {
        final at = _M.tapsAt[i] + cycle * _M.loop;
        if (at <= t) deck.swap(_M.tapSides[i], at, false);
      }
    }
    return deck;
  }
}

/// The Swift `Simulation`: the loop's clock and the deck it taps.
class FannedGuideCardsSim {
  double time = 0, clock = 0, hold = 0;
  bool looping = false, touching = false;
  FannedGuideCardsDeck deck = FannedGuideCardsDeck();

  void advance(double rawDt, bool calm) {
    final dt = math.min(rawDt, _M.maxStep);
    if (dt <= 0) return;
    final now = time + dt;
    if (touching) {
      hold = _M.userHold;
    } else if (hold > 0) {
      hold -= dt;
      // Time is up: the loop starts again from rest.
      if (hold <= 0 && looping) clock = 0;
    } else if (looping) {
      var t = clock + dt;
      if (t >= _M.loop) t -= _M.loop;
      for (var i = 0; i < _M.tapsAt.length; i++) {
        final at = _M.tapsAt[i];
        if (clock < at && t >= at) deck.swap(_M.tapSides[i], now, calm);
      }
      clock = t;
    }
    time = now;
  }
}
