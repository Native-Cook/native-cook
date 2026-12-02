import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'motion.dart';

typedef _R = RrMath;

/// The card's state and choreography, stepped once per frame with a time in milliseconds.
class RrModel {
  RrModel({this.haptics = true});
  final bool haptics;

  List<bool> joined = [true, true, false, false, false, false, false];
  int focus = 2, shownTier = 0, capsuleIndex = 2, rewardIndex = 0;
  bool peekOpen = false,
      capsuleJoined = false,
      reduced = false,
      opaque = false,
      autoPlay = true;
  RrLayout? _layout;
  RrLayout get layout => _layout!;
  double capsuleCopyWidth = 144,
      capsuleCopyHeight = 46,
      capsuleStatusHeight = 20;
  int get count => joined.where((j) => j).length;
  bool get done => count == 7;

  final scroll = RrValue(2),
      peek = RrValue(0),
      actionPress = RrValue(0),
      capsuleShape = RrValue(0);
  final capsuleLabel = RrValue(0),
      enter = RrValue(0),
      pop = RrValue(0),
      kick = RrValue(0);
  final wave = RrValue(1),
      crest = RrValue(1),
      ripple = RrValue(1),
      glow = RrValue(0),
      flash = RrValue(0);
  final arcStart = RrValue(0),
      arcEnd = RrValue(2 / 3),
      lock = RrValue(0),
      follower = RrValue(2);
  final shape = RrValue(0),
      label = RrValue(0),
      press = RrValue(0),
      swap = RrValue(0);
  final comet = RrValue(1.2),
      flight = RrValue(1.2),
      level = RrValue(0),
      bump = RrValue(0),
      columns = RrValue(2);
  final turns = [RrValue(0), RrValue(5), RrValue(0)],
      shown = [RrValue(1), RrValue(1), RrValue(0)];
  final marks = [for (var i = 0; i < 7; i++) RrValue(i < 2 ? 1 : 0)];
  final targets = [0.0, 5.0, 0.0];
  final List<int?> digits = [0, 5, null];
  RrPath? path, basePath;
  bool fromCapsule = false;
  double capsuleLaunching = -1, phase = 0;

  late final List<RrValue> _all = [
    enter,
    scroll,
    peek,
    actionPress,
    capsuleShape,
    capsuleLabel,
    pop,
    kick,
    wave,
    crest,
    ripple,
    glow,
    flash,
    arcStart,
    arcEnd,
    lock,
    follower,
    ...marks,
    ...turns,
    ...shown,
    columns,
    bump,
    shape,
    label,
    press,
    swap,
    level,
    comet,
    flight,
  ];

  double now = 0,
      _started = 0,
      _last = 0,
      _phaseStart = 0,
      _nextBeat = double.infinity;
  bool live = false, _touched = false, _caught = false, _rewarded = false;
  int _smoothFrames = 0;
  double _catchArc = 2 / 3;
  bool hand = false, down = false, _wasRest = true;
  double _lastScroll = 2, _followerFrom = 2, _followerTo = 2, _followerTime = 0;
  double _dragOrigin = 2, _dragFrom = 2;
  bool _dragged = false, _verticalMoved = false, _canPeek = false;

  double get arrival => _R.out((enter.value - 80) / 380);
  double get loose =>
      _R.smooth((scroll.value - (scroll.value + .5).floorToDouble()).abs() * 2);
  double get rush => reduced
      ? 0
      : math.max((scroll.value - follower.value).abs() / .09 - 1.5, 0) +
            (!live ? 13 * math.max(1 - (now - _started) / 320, 0) : 0);
  String get capsuleStatus => capsuleJoined
      ? RrCopy.joined
      : (layout.width < 320 ? RrCopy.shortUnjoined : RrCopy.unjoined);
  double get capsuleShift => (layout.width / 2 - 66) * (1 - peek.value);
  bool get beating => _nextBeat.isFinite;

  void _haptic(int kind) {
    if (!haptics) return;
    switch (kind) {
      case 0:
        HapticFeedback.selectionClick();
      case 1:
        HapticFeedback.lightImpact();
      default:
        HapticFeedback.mediumImpact();
    }
  }

  void configure(RrLayout l) {
    if (identical(_layout, l)) return;
    _layout = l;
    _measureCapsule();
    basePath = RrPath(l.origin, l.centre);
  }

  void start(double at, {required bool autoPlay}) {
    this.autoPlay = autoPlay;
    now = _started = _last = _phaseStart = at;
  }

  void touch() {
    _touched = true;
    _nextBeat = double.infinity;
  }

  void setReduced(bool value) {
    if (reduced == value) return;
    reduced = value;
    if (!reduced) {
      _phaseStart = now;
      return;
    }
    _resetEffects();
    scroll.animate(rrTiming((scroll.value + .5).floorToDouble(), 200), now);
    arcStart.set(0);
    arcEnd.animate(rrTiming(_R.arc(count), 240), now);
    level.animate(rrTiming(_R.tier(count).toDouble(), 240), now);
    _updatePoints(count * 25, 0);
    for (var i = 0; i < 7; i++) {
      marks[i].animate(rrTiming(joined[i] ? 1 : 0, 200), now);
    }
  }

  /// One frame at [t] ms. Returns whether anything changed.
  bool tick(double t) {
    now = t;
    if (!live && (reduced || t - _started >= 320)) {
      _smoothFrames = t - _last < 34 ? _smoothFrames + 1 : 0;
      if (reduced || _smoothFrames >= 6 || t - _started > 1520) {
        live = true;
        _phaseStart = t;
        enter.animate(rrTiming(540, reduced ? 200 : 540, linear: !reduced), t);
        if (autoPlay && !_touched && !reduced) _nextBeat = t + 1400;
      }
    }
    _last = t;
    if (live && !reduced) phase = _R.wrap((t - _phaseStart) / 14800, 1);
    if (!reduced)
      follower.set(
        _followerFrom +
            (_followerTo - _followerFrom) * _R.clamp((t - _followerTime) / 90),
      );
    var changed = false;
    for (final v in _all) {
      if (v.tick(t)) changed = true;
    }
    if (scroll.value != _lastScroll) {
      if (!reduced) {
        _followerFrom = follower.value;
        _followerTo = scroll.value;
        _followerTime = t;
      }
      _lastScroll = scroll.value;
    }
    final who = _R.index(scroll.value);
    if (who != focus) {
      focus = who;
      if (hand) _haptic(0);
    }
    final rest =
        !down &&
        (scroll.value - (scroll.value + .5).floorToDouble()).abs() < .05;
    if (rest && !_wasRest && hand && !reduced) {
      lock.animate(rrSequence([rrTiming(1, 90), rrSpring(0, 420, .55)]), t);
    }
    _wasRest = rest;
    final p = path;
    if (p != null &&
        !_caught &&
        comet.value >= p.launch / p.total &&
        comet.value < 1.2) {
      _caught = true;
      pop.set(1);
      pop.animate(rrSpring(0, 520, .8), t);
      wave.set(0);
      wave.animate(rrTiming(1, 420), t);
      kick.animate(rrSequence([rrTiming(1, 120), rrSpring(0, 560, .5)]), t);
      glow.animate(rrSequence([rrTiming(1, 120), rrTiming(0, 720)]), t);
      arcEnd.animate(rrTiming(_catchArc, p.orbit), t);
      _haptic(1);
      changed = true;
    }
    if (!_rewarded && flash.value > .05) {
      _rewarded = true;
      _haptic(2);
    }
    shownTier = level.value.round();
    if (t + 1e-6 >= _nextBeat) {
      final c = count;
      final gap = c == 7
          ? 2000.0
          : c + 1 == 7
          ? 3200.0
          : (_R.tier(c + 1) > _R.tier(c) ? 2800.0 : 2000.0);
      activate();
      _nextBeat = t + gap;
    }
    return changed || !live;
  }

  /// Whether a frame is still needed (springs, the lamps, the beats or the arrival).
  bool get moving => !live || !reduced || _all.any((v) => v.active);

  void _resetEffects() {
    for (final v in [
      pop,
      kick,
      glow,
      flash,
      bump,
      shape,
      label,
      capsuleShape,
      capsuleLabel,
    ]) {
      v.set(0);
    }
    for (final v in [wave, crest, ripple]) {
      v.set(1);
    }
    comet.set(1.2);
    flight.set(1.2);
    capsuleLaunching = -1;
    _caught = false;
    _rewarded = false;
  }

  void activate() => done ? startOver() : invite();

  void invite({int? selected}) {
    if (selected != null && joined[selected]) return;
    final base = basePath;
    if (done || base == null) return;
    final c = count;
    final at = (scroll.value + .5).floorToDouble();
    var steps = 0;
    if (selected != null) {
      steps = _R.wrap(selected - at + 3).toInt() - 3;
    } else {
      while (joined[_R.index(at + steps)]) {
        steps++;
      }
    }
    final who = _R.index(at + steps);
    final next = c + 1;
    final filled = _R.tier(next) > _R.tier(c);
    final capsule = selected != null;
    final route = capsule
        ? RrPath(
            Offset(layout.actionX - (reduced ? 0 : capsuleShift), layout.lensY),
            layout.centre,
          )
        : base;
    final closing = peek.value > 0 ? 540.0 : 0.0;
    if (capsule) capsuleLaunching = peek.value;
    joined[who] = true;
    changePeek(false);
    hand = false;
    swap.animate(rrTiming(next == 7 ? 1 : 0, reduced ? 120 : 240), now);
    if (reduced) {
      scroll.animate(rrTiming(at + steps, 200), now);
      _updatePoints(next * 25, 0);
      marks[who].animate(rrTiming(1, 200), now);
      arcStart.set(0);
      arcEnd.animate(
        rrTiming(filled && next != 7 ? 0 : _R.arc(next), 240),
        now,
      );
      level.animate(rrTiming(_R.tier(next).toDouble(), 240), now);
      _haptic(filled ? 2 : 1);
      return;
    }
    final travel = steps == 0 ? 0.0 : 300 + (steps - 1) * 60.0;
    final launch = math.max(math.max(travel, 140.0), closing - route.launch);
    final caughtAt = launch + route.launch;
    final landed = launch + route.total;
    for (final v in [pop, kick, glow, flash, bump]) {
      v.set(0);
    }
    for (final v in [wave, crest, ripple]) {
      v.set(1);
    }
    flight.set(1.2);
    level.set(_R.tier(c).toDouble());
    arcStart.set(0);
    for (final v in [arcEnd, shape, label, capsuleShape, capsuleLabel]) {
      v.cancel();
    }
    fromCapsule = capsule;
    path = route;
    _caught = false;
    _rewarded = false;
    if (capsule) {
      for (final v in [capsuleShape, capsuleLabel, shape, label]) {
        v.set(0);
      }
    } else {
      capsuleLaunching = -1;
    }
    scroll.animate(rrSpring(at + steps, 440, 1), now);
    comet.set(-launch / route.total);
    comet.animate(rrTiming(1.2, launch + route.total * 1.2, linear: true), now);
    if (capsule) {
      capsuleShape.animate(rrTiming(1, 140), now);
      capsuleLabel.animate(rrTiming(1, 100), now);
    } else {
      shape.animate(
        rrSequence([
          rrTiming(1, 140),
          rrDelay(launch + 120 - 140, rrSpring(0, 420, .8)),
        ]),
        now,
      );
      label.animate(
        rrSequence([
          rrTiming(1, 100),
          rrDelay(launch + 120 - 100, rrTiming(0, 220)),
        ]),
        now,
      );
    }
    marks[who].animate(rrDelay(caughtAt + 40, rrSpring(1, 480, .6)), now);
    _updatePoints(next * 25, landed - 40);
    ripple.animate(
      rrDelay(
        landed - 30,
        rrSequence([rrTiming(0, 0), rrTiming(1, 420, linear: true)]),
      ),
      now,
    );
    bump.animate(
      rrDelay(landed, rrSequence([rrTiming(1, 110), rrSpring(0, 520, .55)])),
      now,
    );
    if (_R.arc(c) == 0) arcEnd.set(0);
    _catchArc = filled ? 1 : _R.arc(next);
    if (filled) {
      rewardIndex = _R.tier(next) - 1;
      final rewardLaunch = landed + 200, arrive = rewardLaunch + 440;
      flight.animate(
        rrDelay(
          rewardLaunch,
          rrSequence([rrTiming(0, 0), rrTiming(1.2, 528, linear: true)]),
        ),
        now,
      );
      flash.animate(
        rrDelay(arrive, rrSequence([rrTiming(1, 100), rrTiming(0, 640)])),
        now,
      );
      crest.animate(
        rrDelay(arrive, rrSequence([rrTiming(0, 0), rrTiming(1, 620)])),
        now,
      );
      level.animate(
        rrDelay(arrive, rrSpring(_R.tier(next).toDouble(), 560, .58)),
        now,
      );
      if (next != 7)
        arcStart.animate(
          rrDelay(arrive + 260, rrTiming(1, 520, inOut: true)),
          now,
        );
    }
  }

  void startOver() {
    final at = (scroll.value + .5).floorToDouble();
    final back = _R.wrap(2 - at + 3) - 3;
    joined = [true, true, false, false, false, false, false];
    changePeek(false);
    _resetEffects();
    hand = false;
    for (var i = 0; i < 7; i++) {
      marks[i].animate(rrTiming(i < 2 ? 1 : 0, 180), now);
    }
    _updatePoints(50, reduced ? 0 : 120);
    _haptic(0);
    arcStart.set(0);
    scroll.animate(
      reduced ? rrTiming(at + back, 200) : rrSpring(at + back, 560, .9),
      now,
    );
    arcEnd.animate(rrTiming(2 / 3, reduced ? 240 : 520, inOut: !reduced), now);
    level.animate(rrTiming(0, reduced ? 240 : 420), now);
    swap.animate(rrTiming(0, reduced ? 120 : 240), now);
  }

  void _updatePoints(int value, double delay) {
    final old =
        (digits[0] ?? 0) + (digits[1] ?? 0) * 10 + (digits[2] ?? 0) * 100;
    final rising = value > old;
    final cols = value >= 100 ? 3.0 : 2.0;
    columns.animate(
      rrDelay(delay, reduced ? rrTiming(cols, 200) : rrSpring(cols, 460, .85)),
      now,
    );
    for (var i = 0; i < 3; i++) {
      final int? d = i == 2 && value < 100
          ? null
          : (value ~/ math.pow(10, i)) % 10;
      final from = digits[i];
      if (from == d) continue;
      digits[i] = d;
      turns[i].cancel();
      shown[i].cancel();
      final wait = delay + i * 45;
      shown[i].animate(rrDelay(wait, rrTiming(d == null ? 0 : 1, 240)), now);
      if (d == null) continue;
      if (from != null) {
        targets[i] += rising
            ? ((d - from + 10) % 10).toDouble()
            : -((from - d + 10) % 10).toDouble();
        turns[i].animate(
          rrDelay(
            wait,
            rrTiming(targets[i], reduced ? 220 : 520, inOut: !reduced),
          ),
          now,
        );
      } else {
        targets[i] = d.toDouble();
        turns[i].set(d.toDouble());
      }
    }
  }

  void _measureCapsule() {
    capsuleCopyWidth = math.max(
      layout.width -
          48 -
          90 -
          20 -
          (capsuleJoined ? 0 : layout.actionWidth + 8),
      0,
    );
    capsuleStatusHeight = math.min(
      40,
      layout.textHeight(capsuleStatus, 13, 20, capsuleCopyWidth),
    );
    capsuleCopyHeight = 2 * ((22 + 4 + capsuleStatusHeight) / 2).ceilToDouble();
  }

  void changePeek(bool open) {
    if (open) {
      capsuleLaunching = -1;
      capsuleIndex = focus;
      capsuleJoined = joined[focus];
      _measureCapsule();
      _haptic(0);
    }
    peekOpen = open;
    peek.cancel();
    peek.animate(
      reduced
          ? rrTiming(open ? 1 : 0, 200)
          : rrSpring(
              open ? 1 : 0,
              open ? 520 : 360,
              open ? .78 : 1,
              clamp: !open,
            ),
      now,
    );
  }

  void step(int by) {
    touch();
    changePeek(false);
    hand = true;
    _settle((scroll.value + .5).floorToDouble() + by, 0, false);
  }

  bool hitsAction(Offset p) {
    if (!peekOpen || peek.value <= .5 || joined[focus]) return false;
    final scale = reduced ? 1.0 : .92 + .08 * _R.clamp((peek.value - .5) / .4);
    return (p.dx - (layout.actionX - (reduced ? 0 : capsuleShift))).abs() <=
            math.max(44, layout.actionWidth * scale) / 2 &&
        (p.dy - 112).abs() <= 22;
  }

  /// A finger on the rail ([start], [location] and [translation] in rail points).
  void gestureChanged(Offset start, Offset location, Offset translation) {
    if (!down) {
      touch();
      down = true;
      hand = true;
      _dragged = false;
      _verticalMoved = false;
      _canPeek =
          (scroll.value - (scroll.value + .5).floorToDouble()).abs() < .005 &&
          (reduced || (scroll.value - follower.value).abs() < .005);
      scroll.cancel();
      _dragOrigin = (scroll.value + .5).floorToDouble();
      _dragFrom = scroll.value;
      actionPress.set(hitsAction(start) ? 1 : 0);
    }
    if (!hitsAction(location) ||
        translation.dx.abs() > 4 ||
        translation.dy.abs() > 4)
      actionPress.set(0);
    if (translation.dy.abs() > 4) _verticalMoved = true;
    if (!_dragged && translation.dx.abs() > 4) {
      changePeek(false);
      _dragged = true;
    }
    if (translation.dx != 0) scroll.set(_dragFrom - translation.dx / 56);
  }

  void gestureEnded(Offset location, double velocityX) {
    actionPress.set(0);
    down = false;
    if (_dragged) {
      final v = -velocityX / 56;
      var to = (scroll.value + _R.clamp(v * .16, -3, 3) + .5).floorToDouble();
      if (v.abs() > 1.5 && to == _dragOrigin) to += v > 0 ? 1 : -1;
      _settle(to, v, true);
      return;
    }
    if (_verticalMoved) {
      changePeek(false);
      _settle((scroll.value + .5).floorToDouble(), 0, false);
      return;
    }
    if (peekOpen) {
      if (hitsAction(location)) {
        invite(selected: focus);
      } else {
        changePeek(false);
      }
      return;
    }
    final dx = location.dx - layout.width / 2, dy = location.dy - 112;
    final half = 42 + (layout.width / 2 - 66) * peek.value;
    final end = math.max(dx.abs() - (half - 42), 0.0);
    if (end * end + dy * dy <= 42 * 42 && (_canPeek || peek.value > 0)) {
      _settle((scroll.value + .5).floorToDouble(), 0, false);
      changePeek(true);
      return;
    }
    changePeek(false);
    final steps = dx.abs() < 42
        ? 0.0
        : (dx > 0 ? 1.0 : -1.0) *
              math.min(
                math.max(((dx.abs() - 6) / 56 + .5).floorToDouble(), 1.0),
                3.0,
              );
    _settle((scroll.value + .5).floorToDouble() + steps, 0, false);
  }

  void cancelGesture() {
    if (!down) return;
    down = false;
    actionPress.set(0);
    _settle((scroll.value + .5).floorToDouble(), 0, false);
  }

  void _settle(double to, double velocity, bool flick) => scroll.animate(
    reduced
        ? rrTiming(to, 200)
        : rrSpring(to, flick ? 400 : 380, flick ? .86 : 1, velocity: velocity),
    now,
  );

  void buttonDown(bool value) {
    if (value) {
      touch();
      press.animate(rrTiming(1, 120), now);
    } else {
      press.animate(reduced ? rrTiming(0, 120) : rrSpring(0, 300, .8), now);
    }
  }
}

/// The footer button's glass body this frame (shared by the shader and the white dot).
class RrButtonBody {
  void update(RrModel m) {
    final h = m.reduced ? 0.0 : m.shape.value;
    final l = m.layout;
    final clock = m.fromCapsule ? 1.2 : m.comet.value;
    final t = clock * (m.basePath?.total ?? 1);
    scale = 1 - .04 * m.press.value * (1 - h);
    width = l.buttonWidth + (12 - l.buttonWidth) * h;
    height = l.buttonHeight + (12 - l.buttonHeight) * h;
    final r = math.max(24.0, l.buttonHeight / 2);
    radius = r + (6 - r) * h;
    hidden = !m.reduced && (h >= 1 || (clock < 1 && t >= 0 && t < 120));
    arrived = RrMath.out((m.enter.value - 160) / 380);
  }

  double width = 0, height = 0, radius = 0, scale = 1, arrived = 0;
  bool hidden = false;
}
