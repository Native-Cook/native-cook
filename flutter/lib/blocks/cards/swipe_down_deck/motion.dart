import 'dart:math' as math;

import 'package:flutter/animation.dart';

import 'cards.dart';

class _QuadInOut extends Curve {
  const _QuadInOut();
  @override
  double transformInternal(double t) =>
      t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
}

/// The curves of the Swift block.
abstract final class SwipeDownDeckEase {
  static const fly = Cubic(.4, 0, .2, 1);
  static const drag = Cubic(.45, 0, .25, 1);
  static const quadInOut = _QuadInOut();
  static const easeInOut = Cubic(.42, 0, .58, 1);
  static const timing = Cubic(.25, .1, .25, 1);
}

enum _Kind { still, tween, spring }

/// A number that is set, eased over a duration or carried by a spring (mass 1, stiffness 195,
/// damping 23.74), sampled at the model's clock: Swift's `SwipeDownDeckValue`.
class SwipeDownDeckValue {
  SwipeDownDeckValue(double value) : _from = value, target = value;

  static const stiffness = 195.0;
  static const damping = 23.74;
  static const settle = 1.2;

  _Kind _kind = _Kind.still;
  double _from;
  double target;
  double _v0 = 0, _start = -1e9, _duration = 0;
  Curve _curve = Curves.linear;

  double value(double now) {
    final t = now - _start;
    switch (_kind) {
      case _Kind.still:
        return target;
      case _Kind.tween:
        if (_duration <= 0 || t >= _duration) return target;
        return _from +
            (target - _from) *
                _curve.transform(
                  (math.max(0.0, t) / _duration).clamp(0.0, 1.0),
                );
      case _Kind.spring:
        if (t >= settle) return target;
        final tt = math.max(0.0, t);
        final w0 = math.sqrt(stiffness);
        final zeta = damping / (2 * w0);
        final wd = w0 * math.sqrt(1 - zeta * zeta);
        final a = _from - target;
        final b = (_v0 + zeta * w0 * a) / wd;
        return target +
            math.exp(-zeta * w0 * tt) *
                (a * math.cos(wd * tt) + b * math.sin(wd * tt));
    }
  }

  double velocity(double now) {
    if (_kind == _Kind.still) return 0;
    const h = .004;
    return (value(now + h) - value(now - h)) / (2 * h);
  }

  /// When the value stops moving.
  double get end => switch (_kind) {
    _Kind.still => -1e9,
    _Kind.tween => _start + _duration,
    _Kind.spring => _start + settle,
  };

  void set(double value) {
    _kind = _Kind.still;
    _from = value;
    target = value;
  }

  void tween(double to, double duration, double now, Curve curve) {
    _from = value(now);
    target = to;
    _start = now;
    _duration = duration;
    _curve = curve;
    _kind = _Kind.tween;
  }

  /// Springs from where the value is now, keeping its speed unless [velocity] is given.
  void spring(double to, double now, {double? velocity, bool still = false}) {
    if (still) return set(to);
    final v = velocity ?? this.velocity(now);
    _from = value(now);
    _v0 = v;
    target = to;
    _start = now;
    _kind = _Kind.spring;
  }
}

enum SwipeDownDeckCue { press, land, select }

enum _Step { stash, next }

enum _Mode { none, browse, pull }

class _Timer {
  _Timer(this.at, this.tag, this.run);
  final double at;
  final int tag;
  final void Function() run;
}

/// A card's pose: offset from its place, scale, rotation in degrees, opacity.
class SwipeDownDeckPose {
  double x = 0, y = 0, s = 1, r = 0, o = 1;
}

const _loopTag = 1, _restoreTag = 2;

/// The whole state of the screen with its own clock (Swift's `@State`s, the `runLoop` task and the
/// implicit animations), so the loop can be replayed to any time.
class SwipeDownDeckModel {
  SwipeDownDeckModel({
    this.cards = SwipeDownDeckCard.samples,
    this.chips = const ['All', 'New', 'Protocols', 'Supplements', 'Diets'],
    this.autoPlay = true,
  }) : slots = [
         for (var i = 0; i < cards.length; i++)
           SwipeDownDeckValue(i.toDouble()),
       ],
       depths = [for (final _ in cards) SwipeDownDeckValue(0)],
       presences = [for (final _ in cards) SwipeDownDeckValue(1)],
       wasShown = [for (final _ in cards) true],
       tints = [
         for (var i = 0; i < cards.length; i++)
           SwipeDownDeckValue(i == 0 ? 1 : 0),
       ],
       chipOn = [
         for (var i = 0; i < chips.length; i++)
           SwipeDownDeckValue(i == 0 ? 1 : 0),
       ] {
    _refresh();
    if (autoPlay) _startLoop(0);
  }

  final List<SwipeDownDeckCard> cards;
  final List<String> chips;
  final bool autoPlay;
  bool reduced = false;

  // Layout, in points.
  static const margin = 24.0,
      peek = 6.0,
      header = 44.0,
      chipsGap = 4.0,
      chipHeight = 32.0;
  static const cardGap = 16.0,
      cardRatio = 1.4,
      trayHeight = 92.0,
      trayGap = 28.0;
  static const deckTop = 18.0,
      deckStep = 7.0,
      deckScale = .9,
      deckShrink = .04,
      deckShown = 3.0;
  static const pillY = 52.0, lift = 8.0, glowHeight = 160.0;
  // The drag.
  static const stashAt = 130.0,
      stashMin = 50.0,
      fling = 900.0,
      browseAt = 70.0,
      rubber = .3;
  static const lean = .35, dragShrink = .1, tiltBy = 3.0;
  // Motion, in seconds.
  static const fly = .42,
      pulseOut = .7,
      presence = .22,
      tintFade = .4,
      clearFor = .5,
      clearStagger = .06;
  static const clearTotal = clearFor + clearStagger * 3;
  static const veilOut = .3, veilIn = .45, veilDrop = 14.0, veilShrink = .05;
  // The loop.
  static const loop = 10.0;
  static const _script = [
    (0.9, _Step.stash),
    (2.5, _Step.stash),
    (4.1, _Step.next),
    (5.3, _Step.stash),
    (6.9, _Step.stash),
  ];
  static const clearAt = 8.55,
      dragFor = .55,
      dragX = 14.0,
      dragY = 170.0,
      browseFor = .34,
      browseX = 120.0;
  static const userHold = 3.0;

  double now = 0;
  double pitch = 372;
  int chip = 0;
  final stashed = <int>[];
  int focus = 0, landed = 0, epoch = 0, glowId = 0;
  final scroll = SwipeDownDeckValue(0);
  int scrollTarget = 0;
  final List<SwipeDownDeckValue> slots, depths, presences, tints, chipOn;
  final List<bool> wasShown;
  final pocket = SwipeDownDeckValue(1), pill = SwipeDownDeckValue(0);
  final bx = SwipeDownDeckValue(0),
      dx = SwipeDownDeckValue(0),
      dy = SwipeDownDeckValue(0);
  _Mode _mode = _Mode.none;
  bool dragging = false;
  int flyId = -1;
  double? flyStart;
  double _fromX = 0, _fromY = 0, _fromPull = 0, _fromTilt = 0;
  double? clearStart, veilOutStart, veilInStart;
  bool clearing = false, _scripted = false;
  double motionUntil = 0;
  final _timers = <_Timer>[];
  final cues = <SwipeDownDeckCue>[];
  final added = <int>[];
  final selected = <int>[];

  /// The cards in the carousel, in order.
  final visible = <int>[];

  bool get looping => _timers.any((t) => t.tag == _loopTag);
  bool get busy => now < motionUntil || dragging || _timers.isNotEmpty;
  bool get atRest => stashed.isEmpty && focus == 0 && chip == 0;

  List<int> visibleFor(int chip) => [
    for (var i = 0; i < cards.length; i++)
      if (!stashed.contains(i) &&
          (chip == 0 || cards[i].filters.contains(chips[chip])))
        i,
  ];

  void _refresh() {
    visible
      ..clear()
      ..addAll(visibleFor(chip));
  }

  void _after(double delay, int tag, void Function() run) {
    final timer = _Timer(now + delay, tag, run);
    var i = _timers.length;
    while (i > 0 && _timers[i - 1].at > timer.at) {
      i--;
    }
    _timers.insert(i, timer);
  }

  void _cancel(int tag) => _timers.removeWhere((t) => t.tag == tag);

  /// Moves the clock on, running what was due on the way at its own time.
  void advance(double dt) {
    final target = now + math.max(0.0, dt);
    while (_timers.isNotEmpty && _timers.first.at <= target) {
      final timer = _timers.removeAt(0);
      now = math.max(now, timer.at);
      timer.run();
      _implicit();
    }
    now = target;
  }

  /// The implicit animations of the SwiftUI views (tint, chips, the empty tray's hint, the pill).
  void _implicit() {
    for (var i = 0; i < cards.length; i++) {
      final on = focus == i && !stashed.contains(i) ? 1.0 : 0.0;
      if (tints[i].target != on)
        tints[i].tween(on, tintFade, now, SwipeDownDeckEase.easeInOut);
    }
    for (var i = 0; i < chips.length; i++) {
      final on = chip == i ? 1.0 : 0.0;
      if (chipOn[i].target != on)
        chipOn[i].tween(on, .2, now, SwipeDownDeckEase.timing);
    }
    final empty = stashed.isEmpty ? 1.0 : 0.0;
    if (pocket.target != empty)
      pocket.tween(empty, .25, now, SwipeDownDeckEase.timing);
    if (landed > 0 && pill.target != 1)
      pill.tween(1, .2, now, SwipeDownDeckEase.timing);
    if (landed == 0) pill.set(0);
    _keepMoving(.45);
  }

  double _duration(double seconds) => reduced ? 0 : seconds;

  void _keepMoving([double seconds = SwipeDownDeckValue.settle + .1]) {
    motionUntil = math.max(motionUntil, now + seconds);
  }

  // MARK: Poses

  static double progress(double dy) => (dy / stashAt).clamp(0.0, 1.0);
  static double tilt(double dx, double progress) =>
      tiltBy * progress + (dx / 120).clamp(-1.0, 1.0) * tiltBy;
  static double _mix(double a, double b, double t) => a + (b - a) * t;

  double flyProgress() {
    final start = flyStart;
    if (start == null) return 1;
    final d = _duration(fly);
    if (d <= 0) return 1;
    return SwipeDownDeckEase.fly.transform(((now - start) / d).clamp(0.0, 1.0));
  }

  /// Rises with the falling card and fades after it lands.
  double pulse() {
    final start = flyStart;
    if (start == null || reduced) return 0;
    final t = now - start;
    if (t < fly) return math.pow(math.max(0.0, t) / fly, 2).toDouble();
    final u = math.min(1.0, (t - fly) / pulseOut);
    return (1 - u) * (1 - u);
  }

  double glow() => math.max(progress(dy.value(now)), pulse());

  /// Seconds into the deck's slide out.
  double clear() {
    final start = clearStart;
    if (start == null) return 0;
    return reduced ? clearTotal : math.min(clearTotal, now - start);
  }

  double veil() {
    final inStart = veilInStart;
    if (inStart != null) {
      final d = _duration(veilIn);
      final u = d > 0 ? ((now - inStart) / d).clamp(0.0, 1.0) : 1.0;
      return math.pow(1 - u, 3).toDouble();
    }
    final outStart = veilOutStart;
    if (outStart != null) {
      final d = _duration(veilOut);
      final u = d > 0 ? ((now - outStart) / d).clamp(0.0, 1.0) : 1.0;
      return u * u;
    }
    return 0;
  }

  /// Card [i]'s pose on a screen of [width] with cards [cardW] × [cardH] at [cardTop] and the tray at [trayTop].
  void pose(
    int i,
    SwipeDownDeckPose p,
    double width,
    double cardH,
    double cardTop,
    double trayTop,
  ) {
    final flying = flyId == i;
    if (stashed.contains(i) || flying) {
      final d = depths[i].value(now);
      final lifted = lift * glow();
      final scale = deckScale - d * deckShrink;
      final top = trayTop + deckTop - d * deckStep - lifted;
      final deckY = top + cardH * scale / 2 - (cardTop + cardH / 2);
      final out = ((clear() - d * clearStagger) / clearFor).clamp(0.0, 1.0);
      final deckX = -(width + 40) * out * out * out;
      final t = flying ? flyProgress() : 1.0;
      p
        ..x = _mix(_fromX, deckX, t)
        ..y = _mix(_fromY, deckY, t)
        ..s = _mix(1 - dragShrink * _fromPull, scale, t)
        ..r = _mix(_fromTilt, 0, t)
        ..o = (deckShown - d).clamp(0.0, 1.0);
      return;
    }
    final v = veil();
    p
      ..x = (slots[i].value(now) - scroll.value(now)) * pitch + bx.value(now)
      ..y = veilDrop * v
      ..s = 1 - veilShrink * v
      ..r = 0;
    if (focus == i) {
      final ddx = dx.value(now), ddy = dy.value(now);
      final pr = progress(ddy);
      p
        ..x += ddx * lean
        ..y += ddy
        ..s *= 1 - dragShrink * pr
        ..r = tilt(ddx, pr);
    }
    p.o = (presences[i].value(now) * (1 - v)).clamp(0.0, 1.0);
  }

  // MARK: Behaviour

  /// Brings every card's place, depth and presence in step with the state, with springs unless [snap].
  void _sync({bool snap = false}) {
    _refresh();
    final list = visible;
    final still = reduced;
    for (var i = 0; i < cards.length; i++) {
      final place = list.indexOf(i);
      final shown = place >= 0;
      if (shown) {
        if (snap || !wasShown[i]) {
          slots[i].set(place.toDouble());
        } else if (slots[i].target != place) {
          slots[i].spring(place.toDouble(), now, still: still);
        }
      }
      final target = shown ? 1.0 : 0.0;
      if (snap) {
        presences[i].set(target);
      } else if (presences[i].target != target) {
        presences[i].tween(
          target,
          _duration(presence),
          now,
          SwipeDownDeckEase.quadInOut,
        );
      }
      final order = stashed.indexOf(i);
      if (order >= 0 && !snap) {
        final depth = (stashed.length - 1 - order).toDouble();
        if (depths[i].target != depth)
          depths[i].spring(depth, now, still: still);
      } else {
        depths[i].set(0);
      }
      wasShown[i] = shown;
    }
    final target = math.max(0, list.indexOf(focus));
    if (scrollTarget != target) {
      scrollTarget = target;
      scroll.spring(target.toDouble(), now, still: still);
    }
    _keepMoving();
    _implicit();
  }

  void dragBegan(bool vertical) {
    dragging = true;
    touched();
    if (!visible.contains(focus)) {
      _mode = _Mode.none;
      return;
    }
    _mode = vertical ? _Mode.pull : _Mode.browse;
    if (vertical) glowId = focus;
  }

  void dragChanged(double tx, double ty) {
    switch (_mode) {
      case _Mode.pull:
        dx.set(tx);
        dy.set(ty > 0 ? ty : ty * rubber);
      case _Mode.browse:
        final last = visible.length - 1;
        bx.set(
          (scrollTarget <= 0 && tx > 0) || (scrollTarget >= last && tx < 0)
              ? tx * rubber
              : tx,
        );
      case _Mode.none:
        break;
    }
  }

  void dragEnded(double vx, double vy) {
    dragging = false;
    _release(vx, vy, auto: false, force: false);
  }

  /// Ends a drag: a card pulled far enough drops into the deck, a sideways drag pages. [force] makes the
  /// outcome certain whatever the distance: the add button, and the loop.
  void _release(
    double vx,
    double vy, {
    required bool auto,
    required bool force,
  }) {
    final kind = _mode;
    _mode = _Mode.none;
    final ids = List<int>.of(visible);
    final still = reduced;
    if (kind == _Mode.pull || (force && kind == _Mode.none)) {
      final id = focus;
      final y = dy.value(now);
      final k = ids.indexOf(id);
      if (k >= 0 &&
          flyProgress() >= 1 &&
          (force || y > stashAt || (vy > fling && y > stashMin))) {
        final x = dx.value(now);
        final p = progress(y);
        _fromX = x * lean;
        _fromY = y;
        _fromPull = p;
        _fromTilt = tilt(x, p);
        dx.set(0);
        dy.set(0);
        final next = k + 1 < ids.length
            ? ids[k + 1]
            : (k > 0 ? ids[k - 1] : -1);
        flyId = id;
        flyStart = now;
        stashed.add(id);
        focus = next;
        _sync();
        _keepMoving(fly + pulseOut + .1);
        if (!auto) cues.add(SwipeDownDeckCue.press);
        added.add(id);
        if (next >= 0) selected.add(next);
        final round = epoch;
        _after(_duration(fly), 0, () {
          if (round != epoch || flyId != id) return;
          landed += 1;
          if (!auto) cues.add(SwipeDownDeckCue.land);
        });
        return;
      }
      dx.spring(0, now, still: still);
      dy.spring(0, now, still: still);
      _keepMoving();
      return;
    }
    if (kind == _Mode.browse) {
      final k = scrollTarget;
      final offset = bx.value(now);
      var target = k;
      if (force || offset < -browseAt || vx < -fling) {
        target = k + 1;
      } else if (offset > browseAt || vx > fling) {
        target = k - 1;
      }
      target = target.clamp(0, ids.length - 1);
      // The drag becomes part of the position, so the spring starts where the finger let go.
      scroll.set(scroll.value(now) - offset / pitch);
      bx.set(0);
      scrollTarget = target;
      scroll.spring(
        target.toDouble(),
        now,
        velocity: -vx / pitch,
        still: still,
      );
      _keepMoving();
      if (target != k) {
        focus = ids[target];
        if (!auto) cues.add(SwipeDownDeckCue.select);
        selected.add(ids[target]);
      }
      _implicit();
    }
  }

  /// The add button on card [id].
  void add(int id) {
    touched();
    if (focus != id) return;
    glowId = id;
    _release(0, 0, auto: false, force: true);
  }

  /// Pages the carousel by [direction] (assistive technology's increase and decrease).
  void browse(int direction) {
    touched();
    final target = scrollTarget + direction;
    if (target < 0 || target >= visible.length) return;
    _mode = _Mode.browse;
    _release(
      direction > 0 ? -fling - 1 : fling + 1,
      0,
      auto: false,
      force: false,
    );
  }

  void selectChip(int index) {
    touched();
    if (index == chip) return;
    cues.add(SwipeDownDeckCue.select);
    final next = visibleFor(index);
    chip = index;
    if (!next.contains(focus)) focus = next.isEmpty ? -1 : next.first;
    _sync();
  }

  /// A touch takes over from the loop, which starts again from rest a while later.
  void touched() {
    _cancel(_loopTag);
    if (autoPlay) _after(userHold, _loopTag, _resume);
    if (_scripted) {
      _scripted = false;
      _mode = _Mode.none;
      dx.spring(0, now, still: reduced);
      dy.spring(0, now, still: reduced);
      bx.spring(0, now, still: reduced);
      _keepMoving();
    }
    if (clearing) _restore();
  }

  void _resume() {
    if (dragging) {
      _after(.5, _loopTag, _resume);
      return;
    }
    var origin = now;
    if (!atRest) {
      // Back to rest the way the loop ends, then the loop starts over from there.
      _clearDeck();
      origin += loop - clearAt;
    }
    _startLoop(origin);
  }

  /// Slides the deck out to the left and fades the carousel, then puts every card back.
  void _clearDeck() {
    clearing = true;
    clearStart = now;
    veilInStart = null;
    veilOutStart = now;
    _keepMoving(clearTotal + veilIn + .1);
    _cancel(_restoreTag);
    _after(clearTotal, _restoreTag, _restore);
  }

  void _restore() {
    _cancel(_restoreTag);
    clearing = false;
    flyId = -1;
    flyStart = null;
    scroll.set(0);
    scrollTarget = 0;
    bx.set(0);
    dx.set(0);
    dy.set(0);
    _mode = _Mode.none;
    stashed.clear();
    focus = cards.isEmpty ? -1 : 0;
    landed = 0;
    chip = 0;
    epoch += 1;
    clearStart = null;
    veilOutStart = null;
    veilInStart = now;
    _sync(snap: true);
    _keepMoving(veilIn + .1);
  }

  /// The loop's hand: starts the same drags a finger makes.
  void _play(_Step step) {
    if (!visible.contains(focus)) return;
    _scripted = true;
    switch (step) {
      case _Step.stash:
        glowId = focus;
        _mode = _Mode.pull;
        dx.tween(dragX, _duration(dragFor), now, SwipeDownDeckEase.drag);
        dy.tween(dragY, _duration(dragFor), now, SwipeDownDeckEase.drag);
      case _Step.next:
        _mode = _Mode.browse;
        bx.tween(-browseX, _duration(browseFor), now, SwipeDownDeckEase.drag);
    }
    _keepMoving();
  }

  void _letGo() {
    if (!_scripted) return;
    _scripted = false;
    _release(0, 0, auto: true, force: true);
  }

  void _startLoop(double origin) {
    for (final (time, step) in _script) {
      _after(origin + time - now, _loopTag, () => _play(step));
      _after(
        origin + time + (step == _Step.stash ? dragFor : browseFor) - now,
        _loopTag,
        _letGo,
      );
    }
    _after(origin + clearAt - now, _loopTag, _clearDeck);
    _after(origin + loop - now, _loopTag, () => _startLoop(origin + loop));
  }
}
