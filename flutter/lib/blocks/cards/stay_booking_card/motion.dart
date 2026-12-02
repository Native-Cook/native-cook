import 'dart:math' as math;

/// Layout numbers, timings and the per-frame pager of the stay card (Swift's `Metrics` and `Pager`).
abstract final class StayBookingCardMotion {
  static const width = 330.0;
  static const height = 440.0;
  static const radius = 26.0;
  static const pad = 16.0;

  /// The photo is wider than the card, so it can lag behind its slide without showing an edge.
  static const photoWidth = width * 1.6;

  /// Share of a card's width the photo stays behind over one stay.
  static const parallax = 0.3;

  // The photo is blurred from `blurFrom` down, fully so at `blurTo`; the tint starts at `tintY`.
  static const blur = 14.0;
  static const blurFrom = 250.0;
  static const blurTo = 304.0;
  static const tintY = 215.0;

  static const dotsY = 267.0;
  static const nameY = 293.0;
  static const addressY = 324.0;
  static const factsY = 349.0;

  /// The row with the price and the button.
  static const rowY = 382.0;
  static const rowHeight = 42.0;
  static const priceWidth = 82.0;
  static const buttonWidth = 204.0;
  static const digit = 12.5;
  static const priceLine = 26.0;

  /// How far the check moves left to make room for "Reserved", and where that word sits.
  static const checkShift = 37.0;
  static const reservedShift = 12.0;

  /// Points the name travels over one stay; each line below travels `stagger` more.
  static const travel = 70.0;
  static const stagger = 34.0;

  // The spring that carries the stays to rest (mass 1).
  static const stiffness = 150.0;
  static const damping = 20.0;

  /// Finger travel that changes one stay.
  static const dragSpan = 260.0;

  /// A release lands on the stay the slide would reach after this many seconds at its speed.
  static const throwTime = 0.18;

  /// Seconds the button takes to confirm, and to go back when the stay changes.
  static const reserve = 1.5;
  static const unreserve = 0.35;

  // autoPlay (seconds): a swipe at `first` and every `step` until the last stay, which is reserved
  // one step later and kept for `keep` before the swipe back to the first. With three stays one
  // round takes `loop`.
  static const loop = 9.6;
  static const first = 0.8;
  static const step = 2.2;
  static const keep = 2.4;

  /// After a touch the loop waits this long before it starts again.
  static const userHold = 2.5;

  /// The drag starts after this much finger travel (SwiftUI `minimumDistance`).
  static const dragSlop = 8.0;

  /// The loop period for [count] stays.
  static double loopFor(int count) => loop + step * (count - 3);
}

typedef _M = StayBookingCardMotion;

/// Per-frame state of the card. [pos] is the stay in view, with fractions while it slides.
class StayBookingCardPager {
  double pos = 0;
  double target = 0;

  /// Stays per second.
  double velocity = 0;

  /// The stay that is reserved, or −1, and how far its button has come, 0…1.
  int reserved = -1;
  double confirm = 0;
  bool looping = false;

  /// Where the loop started counting from, and its clock.
  double base = 0;
  double clock = 0;

  /// Seconds the loop still waits after a touch.
  double hold = 0;
  bool touching = false;

  /// Where the stays were when the finger took them.
  double grabbed = 0;
  double _previous = 0;

  void reset({required bool looping}) {
    pos = target = velocity = confirm = base = clock = hold = grabbed =
        _previous = 0;
    reserved = -1;
    touching = false;
    this.looping = looping;
  }

  /// Swift's `sync()`: the loop counts again from the stay in view.
  void sync({required bool looping}) {
    this.looping = looping;
    hold = 0;
    clock = 0;
    base = target;
  }

  void advance(double rawDt, int count) {
    final dt = math.min(rawDt, 0.064);
    if (dt <= 0) return;
    final n = count.toDouble();

    if (looping && hold <= 0) {
      final reserveAt = _M.first + _M.step * (n - 1);
      final backAt = reserveAt + _M.keep;
      final loop = _M.loopFor(count);
      clock += dt;
      if (clock >= loop) {
        // Once round the ring: the same stays under smaller numbers.
        clock -= loop;
        pos -= n;
        _previous -= n;
      }
      var swipes = clock >= backAt ? 1.0 : 0.0;
      for (var index = 0; index < count - 1; index++) {
        if (clock >= _M.first + _M.step * index) swipes += 1;
      }
      target = base + swipes;
      reserved = clock >= reserveAt && clock < backAt
          ? wrapIndex(base.toInt() + count - 1, count)
          : -1;
    } else if (hold > 0 && !touching) {
      hold -= dt;
      if (hold <= 0) {
        if (pos == target && (confirm == 0 || confirm == 1)) {
          base = wrapIndex(pos.round(), count).toDouble();
          pos = base;
          _previous = base;
          target = base;
          clock = 0;
        } else {
          hold = 0.01;
        }
      }
    }

    if (touching) {
      // The finger moves the stays; keep a smoothed speed for the release.
      velocity += ((pos - _previous) / dt - velocity) * math.min(1, dt * 30);
    } else {
      velocity += (_M.stiffness * (target - pos) - _M.damping * velocity) * dt;
      pos += velocity * dt;
      if ((target - pos).abs() < 0.0004 && velocity.abs() < 0.004) {
        pos = target;
        velocity = 0;
      }
    }
    _previous = pos;

    // The button confirms while its stay is the one in view, and goes back as soon as it is not.
    if (reserved >= 0 && reserved == wrapIndex(target.round(), count)) {
      confirm = math.min(1, confirm + dt / _M.reserve);
    } else {
      confirm = math.max(0, confirm - dt / _M.unreserve);
    }
  }

  /// Whether nothing would change on the next frame without the loop.
  bool get still =>
      !touching &&
      pos == target &&
      velocity == 0 &&
      (confirm == 0 || confirm == 1) &&
      hold <= 0;
}

int wrapIndex(int index, int count) => ((index % count) + count) % count;

double sbcSegment(double t, double from, double to) =>
    math.min(1, math.max(0, (t - from) / (to - from)));

double sbcEaseOut(double t) => 1 - math.pow(1 - t, 3).toDouble();

double sbcEaseInOut(double t) =>
    t < 0.5 ? 4 * t * t * t : 1 - math.pow(2 - 2 * t, 3) / 2;

/// Ease-out that runs about 10% past its end before it settles.
double sbcEaseOutBack(double t) =>
    1 + 2.70158 * math.pow(t - 1, 3) + 1.70158 * math.pow(t - 1, 2);

double sbcSmooth(double t) {
  final x = math.min(1.0, math.max(0.0, t));
  return x * x * (3 - 2 * x);
}

/// Where stay [index] stands: 0 in view, 1 one card to the right, −1 one card to the left.
double centered(int index, double pos, int count) {
  final n = count.toDouble();
  var place = (index - pos).remainder(n);
  if (place <= -n / 2) place += n;
  if (place > n / 2) place -= n;
  return place;
}

/// How much the stay at [place] is the one in view, 0…1.
double weight(double place) => sbcSmooth(1 - place.abs());

/// Opacity of text line number [order] of the stay at [place]: the lower the line, the sooner it goes.
double lineFade(double place, double order) =>
    sbcSmooth(1 - place.abs() * (2.2 + 0.5 * order));

/// Reduced motion: the photos stay in place and the one further away fades over the nearer one.
double crossFade(double place) =>
    place.abs() <= 0.5 ? 1 : math.max(0, 1 - place.abs());

/// Opacity of a digit that rolls through its column at [place]: it fades only as it leaves.
double rollFade(double place) => sbcSmooth((0.75 - place.abs()) / 0.3);

/// Each column of the price changes during its own part of the slide, the last digit first.
double columnPosition(double pos, int column, int digits) {
  final whole = pos.floorToDouble();
  final from = 0.1 * (digits - 1 - column);
  return whole + sbcEaseInOut(sbcSegment(pos - whole, from, from + 0.6));
}

/// The character of [price] in [column] of a right-aligned field [digits] wide.
String digitOf(int price, int column, int digits) {
  final text = '$price';
  final index = column - (digits - text.length);
  return index < 0 ? '' : text[index];
}
