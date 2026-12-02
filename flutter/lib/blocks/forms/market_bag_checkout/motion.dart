import 'dart:math' as math;

/// One basket item: copy, price, weight and its slot in the bag (fractions of belly width and
/// length), its size in points and its resting rotation in radians.
class MbcItem {
  const MbcItem(
    this.key,
    this.name,
    this.meta,
    this.price,
    this.weight,
    this.slotX,
    this.slotY,
    this.size,
    this.rotation,
  );
  final String key, name, meta;
  final double price, weight, slotX, slotY, size, rotation;
}

/// Per-item flight fractions and landing/leaving times (seconds, -1 when absent). [hold] and
/// [reset] are fractions; [paid] is seconds since payment or -1; [bag] is the physics clock.
class MbcPose {
  final fly = List<double>.filled(5, 0);
  final land = List<double>.filled(5, -1);
  final leave = List<double>.filled(5, -1);
  double hold = 0, paid = -1, reset = 0, bag = 0;

  void clear() {
    for (var i = 0; i < 5; i++) {
      fly[i] = 0;
      land[i] = -1;
      leave[i] = -1;
    }
    hold = 0;
    paid = -1;
    reset = 0;
    bag = 0;
  }
}

/// Item data, timings and the closed-form bag physics shared by autoplay and touch
/// (MarketBagCheckoutMotion).
abstract final class MbcMotion {
  static const loop = 10.0;
  static const fly = .55;
  static const hold = 1.25;
  static const stretch = 34.0;

  static const items = [
    MbcItem(
      'avocado',
      'Hass avocado',
      '1 pc · ripe today',
      1.8,
      .22,
      -.3,
      .62,
      66,
      -.3,
    ),
    MbcItem(
      'milk',
      'Whole milk',
      '500 ml · glass bottle',
      2.4,
      .62,
      .24,
      .5,
      78,
      .06,
    ),
    MbcItem('lemons', 'Lemons', '2 pc · unwaxed', 1.1, .24, -.12, .74, 70, .15),
    MbcItem(
      'tomatoes',
      'Vine tomatoes',
      '3 pc · on the vine',
      2.9,
      .36,
      .12,
      .3,
      72,
      -.1,
    ),
    MbcItem(
      'baguette',
      'Country baguette',
      '1 · baked at 6 am',
      3.2,
      .26,
      -.18,
      .06,
      112,
      -.55,
    ),
  ];
  static const _totalWeight = .22 + .62 + .24 + .36 + .26;

  static double seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  static double smooth(double a, double b, double x) {
    final t = seg(x, a, b);
    return t * t * (3 - 2 * t);
  }

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double springStep(double t, double duration, double ratio) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / duration;
    final wd = w * math.sqrt(1 - ratio * ratio);
    return 1 -
        math.exp(-ratio * w * t) *
            (math.cos(wd * t) + (ratio * w / wd) * math.sin(wd * t));
  }

  /// Stretch as a fraction of the 34 pt full-load extension.
  static double bagStretch(MbcPose pose) {
    var amount = 0.0;
    for (var i = 0; i < 5; i++) {
      if (pose.land[i] < 0 || pose.bag < pose.land[i]) continue;
      final release = pose.leave[i] >= 0 && pose.bag > pose.leave[i]
          ? springStep(pose.bag - pose.leave[i], .42 * 1.3, .55)
          : 0.0;
      amount +=
          items[i].weight /
          _totalWeight *
          (springStep(pose.bag - pose.land[i], .42, .32) - release);
    }
    return amount;
  }

  /// The ten-second film: rest 0–1; staggered packing 1–2.83; hold 3–4.25; cinch and hop after
  /// payment; paid until 8.55; reverse stagger back to the list until 9.4; rest from 9.5.
  static void script(double t, MbcPose pose) {
    pose.clear();
    pose.bag = t;
    final rest = t >= 9.5;
    for (var i = 0; i < 5; i++) {
      final packStart = 1 + i * .32;
      final unpackStart = 8.55 + (4 - i) * .12;
      if (rest) continue;
      if (t < unpackStart) {
        pose.fly[i] = easeInOut(seg(t, packStart, packStart + fly));
        pose.land[i] = t >= packStart + fly ? packStart + fly : -1;
      } else {
        pose.fly[i] =
            1 - easeInOut(seg(t, unpackStart, unpackStart + fly * .8));
        pose.land[i] = packStart + fly;
        pose.leave[i] = unpackStart;
      }
    }
    final reset = seg(t, 8.55, 8.9);
    pose.hold = rest ? 0 : (t < 8.55 ? smooth(3, 4.25, t) : 1 - reset);
    pose.paid = !rest && t >= 4.25 ? t - 4.25 : -1;
    pose.reset = rest ? 0 : reset;
  }

  /// Bag half-width at normalised height [v]: flared rim, belly, rounded bottom.
  static double halfWidth(double v, double rim, double belly) {
    if (v < .5) return rim + (belly - rim) * math.sin(math.pi / 2 * (v / .5));
    final b = (v - .5) / .5;
    return belly * math.sqrt(math.max(0, 1 - b * b * .92));
  }
}

/// Screen geometry in points, matching the reference rows and bag anchors.
class MbcGeometry {
  const MbcGeometry(this.width, this.height, this.top, this.bottom);
  final double width, height, top, bottom;
  double get cardY => top + 108;
  double get cardWidth => width - 32;
  double get cardHeight => 12 + 46 * 5 + 46;
  double get buttonY => height - bottom - 16 - 56;
  double get hookY => cardY + cardHeight + 26;
  double get rimY => hookY + 56;
  double get bagLength =>
      math.max(120, math.min(160, buttonY - rimY - 34 - 34));
  double get centerX => width / 2;
  double rowY(int i) => cardY + 12 + 23 + 46 * i;

  @override
  bool operator ==(Object other) =>
      other is MbcGeometry &&
      other.width == width &&
      other.height == height &&
      other.top == top &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(width, height, top, bottom);
}

/// The packing clock (MarketBagCheckoutClock without its sounds): autoplay on the script, touch on
/// timestamps of a shared bag clock, so a gesture takes over the film's pose without a jump.
class MbcClock {
  bool automatic = false, holding = false;
  double loopTime = 0, bagTime = 0;
  double _lastTouch = -10, _paid = -10, _reset = -10;
  final _pack = List<double>.filled(5, -1),
      _unpack = List<double>.filled(5, -1);
  double _holdProgress = 0;
  int _ticks = 0;
  final pose = MbcPose();

  /// Haptic cues of the last [advance]: 0 selection tick, 1 light landing, 2 success.
  final cues = <int>[];

  bool get _anyPacked {
    for (var i = 0; i < 5; i++) {
      if (_pack[i] >= 0 && _unpack[i] < 0) return true;
    }
    return false;
  }

  bool _canResume(bool autoPlay, bool reduced) =>
      autoPlay && !reduced && !_anyPacked && _holdProgress < .001 && _paid < 0;

  /// Whether frames are needed: the film, motion of touch, or a pending return to the film.
  bool needsFrames(bool autoPlay, bool reduced) {
    if (automatic) return true;
    if (holding || (_holdProgress > 0 && _paid < 0)) return true;
    for (var i = 0; i < 5; i++) {
      if (_pack[i] >= 0 &&
          (bagTime - _pack[i] < 2 ||
              (_unpack[i] >= 0 && bagTime - _unpack[i] < 1.5)))
        return true;
    }
    if (_paid >= 0 && bagTime - _paid < 1.2) return true;
    if (_reset > 0 && bagTime - _reset < .4) return true;
    return _canResume(autoPlay, reduced);
  }

  void advance(double wall, bool autoPlay, bool reduced) {
    cues.clear();
    final wallSeconds = wall.clamp(0.0, 1.0);
    final delta = math.min(wallSeconds, .05);
    bagTime += delta;
    if (autoPlay &&
        !reduced &&
        !automatic &&
        !_anyPacked &&
        _holdProgress < .001 &&
        bagTime - _lastTouch > 2 &&
        _paid < 0 &&
        bagTime - _reset > 1.2) {
      automatic = true;
      loopTime = 0;
    }
    if (automatic) {
      loopTime += wallSeconds;
      if (loopTime >= MbcMotion.loop) loopTime -= MbcMotion.loop;
      MbcMotion.script(loopTime, pose);
      return;
    }
    if (_paid < 0) {
      if (holding) {
        _holdProgress = math.min(1, _holdProgress + delta / MbcMotion.hold);
        final step = (_holdProgress * 10).floor();
        if (step != _ticks) {
          _ticks = step;
          cues.add(0);
        }
        if (_holdProgress >= 1) {
          _paid = bagTime;
          holding = false;
          cues.add(2);
        }
      } else {
        _holdProgress = math.max(0, _holdProgress - delta * 2.4);
      }
    }
    pose.clear();
    pose.bag = bagTime;
    for (var i = 0; i < 5; i++) {
      final packTime = _pack[i], unpackTime = _unpack[i];
      if (packTime < 0) continue;
      if (unpackTime < 0) {
        pose.fly[i] = MbcMotion.easeInOut(
          MbcMotion.seg(bagTime - packTime, 0, MbcMotion.fly),
        );
        if (bagTime - packTime - delta < MbcMotion.fly &&
            bagTime - packTime >= MbcMotion.fly)
          cues.add(1);
        pose.land[i] = bagTime - packTime >= MbcMotion.fly
            ? packTime + MbcMotion.fly
            : -1;
      } else {
        final f =
            1 -
            MbcMotion.easeInOut(
              MbcMotion.seg(bagTime - unpackTime, 0, MbcMotion.fly * .8),
            );
        pose.fly[i] = f;
        pose.land[i] = packTime + MbcMotion.fly;
        pose.leave[i] = unpackTime;
        if (f <= 0 && bagTime - unpackTime > 1) {
          _pack[i] = -1;
          _unpack[i] = -1;
        }
      }
    }
    final reset = _reset > 0 ? MbcMotion.seg(bagTime - _reset, 0, .35) : 0.0;
    if (_reset > 0 && bagTime - _reset > .35) {
      _paid = -10;
      _holdProgress = 0;
    }
    pose.hold = _paid >= 0 ? 1 - reset : _holdProgress;
    pose.paid = _paid >= 0 ? bagTime - _paid : -1;
    pose.reset = reset;
  }

  void _interrupt() {
    _lastTouch = bagTime;
    if (!automatic) return;
    automatic = false;
    for (var i = 0; i < 5; i++) {
      final packStart = 1 + i * .32;
      final unpackStart = 8.55 + (4 - i) * .12;
      if (loopTime >= 9.5 || loopTime < packStart) {
        _pack[i] = -1;
        _unpack[i] = -1;
      } else {
        _pack[i] = bagTime - (loopTime - packStart);
        _unpack[i] = loopTime >= unpackStart
            ? bagTime - (loopTime - unpackStart)
            : -1;
      }
    }
    _holdProgress = pose.hold;
    _paid = loopTime >= 4.25 && loopTime < 8.55
        ? bagTime - (loopTime - 4.25)
        : -10;
    _reset = loopTime >= 8.55 && loopTime < 9.5
        ? bagTime - (loopTime - 8.55)
        : -10;
  }

  /// Packs an item, or returns a landed one to its row before payment.
  void toggle(int i) {
    _interrupt();
    if (_paid >= 0) return;
    if (_pack[i] < 0) {
      _pack[i] = bagTime;
      _unpack[i] = -1;
    } else if (_unpack[i] < 0 && bagTime - _pack[i] > MbcMotion.fly) {
      _unpack[i] = bagTime;
    }
  }

  /// Starts payment, staggering missing items into the bag; a paid basket begins unpacking instead.
  void holdStart() {
    _interrupt();
    if (_paid >= 0) {
      _reset = bagTime;
      for (var i = 0; i < 5; i++) {
        if (_pack[i] >= 0 && _unpack[i] < 0)
          _unpack[i] = bagTime + (4 - i) * .12;
      }
      return;
    }
    holding = true;
    _ticks = 0;
    var pending = 0;
    for (var i = 0; i < 5; i++) {
      if (_pack[i] < 0) {
        _pack[i] = bagTime + pending * .18;
        _unpack[i] = -1;
        pending++;
      }
    }
  }

  void holdEnd() {
    holding = false;
    _lastTouch = bagTime;
  }

  /// Back to the untouched start (Reduce Motion changes, a new autoplay setting).
  void reset() {
    automatic = false;
    holding = false;
    loopTime = 0;
    _lastTouch = bagTime - 10;
    _paid = -10;
    _reset = -10;
    _holdProgress = 0;
    for (var i = 0; i < 5; i++) {
      _pack[i] = -1;
      _unpack[i] = -1;
    }
    pose.clear();
    pose.bag = bagTime;
  }
}
