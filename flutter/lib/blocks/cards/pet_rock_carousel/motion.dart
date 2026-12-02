import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// One rock of the carousel (PetRockCarouselRock).
class PetRock {
  const PetRock(
    this.name,
    this.tone,
    this.seed,
    this.aspect,
    this.tilt,
    this.face,
  );
  final String name;
  final int tone, seed, face;
  final double aspect, tilt;
}

const petRocks = [
  PetRock('Gus', 0x8b8680, 7, .9, -.1, 0),
  PetRock('Marlo', 0x998a78, 21, .95, .06, 1),
  PetRock('Dot', 0x948a80, 33, .92, .04, 2),
  PetRock('Sven', 0x86898b, 48, .82, -.05, 3),
  PetRock('Ruby', 0x9e8e7e, 59, .96, .08, 4),
  PetRock('Otis', 0x8e8a84, 71, .88, -.04, 5),
];

/// PetRockCarouselMetrics: sizes in pt, times in s.
abstract final class PetRockCarouselMotion {
  static const bigMax = 250.0,
      bigShare = .62,
      small = .46,
      gap = 22.0,
      gapFar = 16.0;
  static const centreAt = .5, titleRock = 50.0, titleSize = 38.0, titleAt = .46;
  static const split = 110.0,
      splitLag = .07,
      photoZoom = 1.7,
      grainOpacity = 1.0;
  static const dragSlop = 8.0,
      tapMaxDuration = .4,
      rubber = .55,
      throwTime = .16;
  static const snapStiffness = 170.0,
      snapDamping = 21.0,
      arrivedAt = .02,
      arrivedSpeed = .25;
  static const introStiffness = 120.0, introDamping = 17.0, fadeTime = .28;
  static const morphDelay = .22,
      morphTime = .72,
      morphBlur = 9.0,
      morphPop = .035;
  static const morphEase = Cubic(.45, 0, .2, 1);
  static const squashX = .12, squashY = .15, wobble = .14;
  static const pupilRest = .35,
      pupilStiffness = 70.0,
      pupilDamping = 4.5,
      pupilBounce = 1.6;
  static const pupilFromScroll = .0024,
      pupilFromWobble = .035,
      pupilFromSquash = .02;
  static const loop = 14.0,
      pressAt = .95,
      enterAt = 1.1,
      wiggleAt = 6.9,
      exitAt = 12.0;
  static const stepAt = [3.0, 5.0, 8.0, 10.0], stepTo = [1, 2, 3, 0];
  static const userHold = 6.0, captionIn = .24, captionOut = .14;
  static const faceCount = 6;
  static const moods = [
    'all eyes',
    'in a mood',
    'smitten',
    'freshly tagged',
    'giddy',
    'half asleep',
  ];

  static double clamp(double x, double lo, double hi) =>
      math.min(hi, math.max(lo, x));
  static double round(double x) => (x + .5).floorToDouble();
  static double inOutQuad(double t) =>
      t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
  static double outQuad(double t) => 1 - (1 - t) * (1 - t);
  static double band(double x) => rubber * (1 - 1 / (1 + (x * 1.8) / rubber));
  static double rubberBand(double raw, double last) =>
      raw < 0 ? -band(-raw) : (raw > last ? last + band(raw - last) : raw);
}

typedef _M = PetRockCarouselMotion;

class PetRockLayout {
  PetRockLayout(this.width, this.height, this.titleX)
    : big = math.min(_M.bigMax, width * _M.bigShare),
      centreY = height * _M.centreAt,
      titleY = height * _M.titleAt {
    near = big / 2 + _M.gap + big * _M.small / 2;
    far = big * _M.small + _M.gapFar;
  }
  final double width, height, big, centreY, titleX, titleY;
  late final double near, far;

  static const _scales = [1.0, _M.small, _M.small * .93, _M.small * .86];

  double slotY(double p) {
    if (!p.isFinite) return centreY;
    final a = p.abs();
    final offset = a <= 1 ? a * near : near + (a - 1) * far;
    return centreY + p.sign * offset;
  }

  double slotScale(double p) {
    if (!p.isFinite) return 1;
    final c = math.min(p.abs(), 3.0);
    final k = math.min(c.floor(), 2);
    return _scales[k] + (_scales[k + 1] - _scales[k]) * (c - k);
  }
}

enum _Kind { spring, timing }

class _Step {
  const _Step.spring(this.to, this.stiffness, this.damping)
    : kind = _Kind.spring,
      duration = 0,
      curve = 0,
      delay = 0;
  const _Step.timing(this.to, this.duration, {this.curve = 0, this.delay = 0})
    : kind = _Kind.timing,
      stiffness = 0,
      damping = 0;
  final _Kind kind;
  final double to, stiffness, damping, duration, delay;

  /// 0 in-out quad, 1 out quad, 2 the morph's bezier.
  final int curve;

  double ease(double p) => switch (curve) {
    1 => _M.outQuad(p),
    2 => p >= 1 ? 1 : _M.morphEase.transform(p),
    _ => _M.inOutQuad(p),
  };
}

/// A number driven like a Reanimated shared value, stepped once a frame (PetRockCarouselAnim).
class PetRockAnim {
  PetRockAnim(this.value);
  double value, velocity = 0;
  final _steps = <_Step>[];
  double _from = 0, _t = 0;

  bool get running => _steps.isNotEmpty;

  void jump(double to) {
    value = to;
    velocity = 0;
    _steps.clear();
  }

  void run(List<_Step> steps, {double? velocity}) {
    if (velocity != null) this.velocity = velocity;
    _steps
      ..clear()
      ..addAll(steps);
    _begin();
  }

  void _begin() {
    _from = value;
    _t = 0;
    if (_steps.isNotEmpty && _steps.first.kind == _Kind.timing) velocity = 0;
  }

  bool step(double dt) {
    if (_steps.isEmpty) return false;
    final s = _steps.first;
    var done = false;
    if (s.kind == _Kind.spring) {
      var left = dt;
      while (left > 0) {
        final h = math.min(left, 1 / 240);
        velocity += (-s.stiffness * (value - s.to) - s.damping * velocity) * h;
        value += velocity * h;
        left -= h;
      }
      if (velocity.abs() < .002 && (value - s.to).abs() < .0005) {
        value = s.to;
        velocity = 0;
        done = true;
      }
    } else {
      _t += dt;
      final p = _M.clamp((_t - s.delay) / s.duration, 0, 1);
      value = _from + (s.to - _from) * s.ease(p);
      if (p >= 1) {
        velocity = 0;
        done = true;
      }
    }
    if (!done) return false;
    _steps.removeAt(0);
    if (_steps.isEmpty) return true;
    _begin();
    return false;
  }
}

/// A rock's face in two slots that crossfade through a blur (PetRockCarouselMorph).
class PetRockMorph {
  PetRockMorph(int face) : a = face, b = face;
  int a, b;
  bool showB = false, morphing = false;
  final mix = PetRockAnim(0);

  void show(int face) {
    final shown = showB ? b : a;
    if (shown == face) return;
    if (showB) {
      a = face;
      showB = false;
    } else {
      b = face;
      showB = true;
    }
    morphing = true;
    mix.run([
      _Step.timing(showB ? 1 : 0, _M.morphTime, curve: 2, delay: _M.morphDelay),
    ]);
  }

  void step(double dt) {
    if (mix.step(dt)) morphing = false;
  }
}

class PetRockCaption {
  const PetRockCaption(this.focus, this.face, this.at);
  final int focus, face;
  final double at;
}

/// Haptics the engine asks for.
abstract interface class PetRockHost {
  void selection();
  void light();
  void medium();
  void soft();
  void focused(String name);
}

/// The carousel's state, stepped once a frame like the RN frame callback, and the gestures that drive
/// it (PetRockCarouselEngine).
class PetRockEngine {
  PetRockEngine([this.host]) {
    for (var k = 0; k < petRocks.length; k++) {
      faces.add(petRocks[k].face);
      morphs.add(PetRockMorph(petRocks[k].face));
    }
    caption = PetRockCaption(0, faces[0], -1);
  }

  PetRockHost? host;
  final double _last = petRocks.length - 1.0;
  bool reducedMotion = false;
  PetRockLayout layout = PetRockLayout(393, 852, 196);

  final scroll = PetRockAnim(0),
      intro = PetRockAnim(0),
      squash = PetRockAnim(0);
  final wobble = PetRockAnim(0), press = PetRockAnim(1);
  final morphs = <PetRockMorph>[];
  final faces = <int>[];
  bool inCarousel = false;
  int focus = 0;
  double px = 0, py = _M.pupilRest;
  double _pvx = 0, _pvy = 0;
  int _jolts = 0;
  double? _joltAt, _softAt;
  double _mS = 0, _mV = 0, _mW = 0, _mWv = 0, _mQ = 0, _mQv = 0;
  bool _entered = false, _dragging = false;
  double _dragFrom = 0;
  int? _arriving;
  bool _arrivingByUser = false, _byUser = false;
  int _settledAt = 0, _lastFront = 0;
  double _clock = 0, _hold = 0;
  bool _looping = false;
  double elapsed = 0;
  late PetRockCaption caption;
  PetRockCaption? oldCaption;

  void setAutoPlay(bool on) {
    _looping = on;
    _clock = 0;
    _hold = 0;
  }

  /// Whether anything still moves (the native timeline always runs; this lets the ticker sleep).
  bool get busy =>
      _looping ||
      _hold > 0 ||
      scroll.running ||
      intro.running ||
      squash.running ||
      wobble.running ||
      press.running ||
      _dragging ||
      _joltAt != null ||
      _softAt != null ||
      morphs.any((m) => m.morphing) ||
      elapsed - caption.at < _M.captionIn ||
      !reducedMotion &&
          (_pvx.abs() > .002 ||
              _pvy.abs() > .002 ||
              px.abs() > .0005 ||
              (py - _M.pupilRest).abs() > .0005);

  void step(double dt) {
    if (dt <= 0) return;
    elapsed += dt;
    scroll.step(dt);
    intro.step(dt);
    squash.step(dt);
    wobble.step(dt);
    press.step(dt);
    for (final m in morphs) {
      m.step(dt);
    }
    final softAt = _softAt;
    if (softAt != null && elapsed >= softAt) {
      _softAt = null;
      host?.soft();
    }

    if (_hold > 0) {
      _hold -= dt;
      if (_hold <= 0 && _looping) {
        if (_entered) {
          _exit();
          _clock = _M.exitAt;
        } else {
          _clock = 0;
        }
      }
    } else if (_looping) {
      final before = _clock;
      final t = (before + dt) % _M.loop;
      _clock = t;
      bool passed(double at) =>
          (before < at && t >= at) || (t < before && (at > before || at <= t));
      if (passed(_M.pressAt)) {
        press.run(const [_Step.timing(.96, .11), _Step.timing(1, .18)]);
      }
      if (passed(_M.enterAt)) _enter(false);
      for (var i = 0; i < _M.stepAt.length; i++) {
        if (passed(_M.stepAt[i]) && _entered) _goTo(_M.stepTo[i], 0, false);
      }
      if (passed(_M.wiggleAt) && _entered) _wiggle(false);
      if (passed(_M.exitAt)) _exit();
    }

    final s = scroll.value;
    final v = (s - _mS) / dt;
    final smooth = _mV + (v - _mV) * .5;
    final accel = (smooth - _mV) / dt;
    final w = wobble.value;
    final wv = (w - _mW) / dt;
    final wa = (wv - _mWv) / dt;
    final q = squash.value;
    final qv = (q - _mQ) / dt;
    final qa = (qv - _mQv) / dt;
    _mS = s;
    _mV = smooth;
    _mW = w;
    _mWv = wv;
    _mQ = q;
    _mQv = qv;
    final goal = _arriving;
    if (goal != null &&
        !_dragging &&
        (s - goal).abs() < _M.arrivedAt &&
        smooth.abs() < _M.arrivedSpeed) {
      _arriving = null;
      _settled(goal, _arrivingByUser);
    }

    final front = _M.clamp(_M.round(s), 0, _last).toInt();
    if (front != _lastFront) {
      _lastFront = front;
      if (_entered) {
        _setFocus(front);
        if (_byUser) host?.selection();
      }
    }

    if (reducedMotion) return;
    final joltAt = _joltAt;
    if (joltAt != null && elapsed >= joltAt) {
      _joltAt = null;
      final flip = _jolts.isEven ? 1.0 : -1.0;
      _jolts += 1;
      _pvx += 7 * flip;
      _pvy -= 6;
    }
    final fx = -wa * _M.pupilFromWobble;
    final fy =
        accel * layout.near * _M.pupilFromScroll + qa * _M.pupilFromSquash;
    _pvx +=
        (-_M.pupilStiffness * px -
            _M.pupilDamping * _pvx +
            _M.clamp(fx, -400, 400)) *
        dt;
    _pvy +=
        (-_M.pupilStiffness * (py - _M.pupilRest) -
            _M.pupilDamping * _pvy +
            _M.clamp(fy, -400, 400)) *
        dt;
    var x = px + _pvx * dt;
    var y = py + _pvy * dt;
    final r = math.sqrt(x * x + y * y);
    if (r > 1) {
      x /= r;
      y /= r;
      final along = _pvx * x + _pvy * y;
      if (along > 0) {
        _pvx -= _M.pupilBounce * along * x;
        _pvy -= _M.pupilBounce * along * y;
      }
    }
    px = x;
    py = y;
  }

  void _setFocus(int index) {
    focus = index;
    _refreshCaption();
  }

  void _refreshCaption() {
    final face = faces[focus];
    if (caption.focus == focus && caption.face == face) return;
    oldCaption = PetRockCaption(caption.focus, caption.face, elapsed);
    caption = PetRockCaption(focus, face, elapsed);
  }

  void _settled(int index, bool user) {
    _setFocus(index);
    host?.focused(petRocks[index].name);
    if (index == _settledAt) return;
    _settledAt = index;
    var next = faces[index];
    bool near(int f) {
      for (final i in [index - 2, index - 1, index + 1, index + 2]) {
        if (i >= 0 && i < faces.length && faces[i] == f) return true;
      }
      return false;
    }

    do {
      next = (next + 1) % _M.faceCount;
    } while (near(next));
    _setFace(index, next);
    _refreshCaption();
    _joltAt = elapsed + _M.morphDelay + .016;
    if (user) _softAt = elapsed + _M.morphDelay;
  }

  void _setFace(int index, int face) {
    faces[index] = face;
    morphs[index].show(face);
  }

  void _goTo(int target, double velocity, bool user) {
    _byUser = user;
    final to = _M.clamp(target.toDouble(), 0, _last).toInt();
    _arriving = to;
    _arrivingByUser = user;
    if (reducedMotion) {
      scroll.run([_Step.timing(to.toDouble(), .2)]);
    } else {
      scroll.run([
        _Step.spring(to.toDouble(), _M.snapStiffness, _M.snapDamping),
      ], velocity: velocity == 0 ? null : velocity);
    }
  }

  void _enter(bool user) {
    if (_entered) return;
    _entered = true;
    scroll.jump(0);
    if (reducedMotion) {
      intro.run(const [_Step.timing(1, _M.fadeTime)]);
    } else {
      intro.run(const [_Step.spring(1, _M.introStiffness, _M.introDamping)]);
    }
    inCarousel = true;
    if (user) host?.light();
  }

  void _exit() {
    if (!_entered) return;
    _entered = false;
    _dragging = false;
    _arriving = null;
    if (reducedMotion) {
      scroll.run(const [_Step.timing(0, _M.fadeTime)]);
      intro.run(const [_Step.timing(0, _M.fadeTime)]);
    } else {
      scroll.run(const [_Step.spring(0, _M.snapStiffness, _M.snapDamping)]);
      intro.run(const [_Step.spring(0, _M.introStiffness, _M.introDamping)]);
    }
    inCarousel = false;
    focus = 0;
    _settledAt = 0;
    for (var k = 0; k < petRocks.length; k++) {
      _setFace(k, petRocks[k].face);
    }
    _refreshCaption();
  }

  void _wiggle(bool user) {
    if (user) host?.medium();
    if (reducedMotion) return;
    squash.run(const [_Step.timing(1, .09, curve: 1), _Step.spring(0, 380, 8)]);
    wobble.run(const [_Step.timing(1, .08, curve: 1), _Step.spring(0, 240, 6)]);
  }

  void touched() => _hold = _M.userHold;

  void enterPressed() {
    touched();
    _enter(true);
  }

  void titlePressed() {
    touched();
    _exit();
  }

  // Gestures, in pt.
  bool _panning = false;
  double? _touchStart;

  void touchDown(double time) {
    _touchStart = time;
    _panning = false;
    touched();
  }

  void touchMoved(double tx, double ty) {
    if (_touchStart == null) return;
    if (!_panning) {
      if (math.sqrt(tx * tx + ty * ty) < _M.dragSlop) return;
      _panning = true;
      if (!_entered) return;
      _byUser = true;
      _arriving = null;
      _dragFrom = scroll.value;
      _dragging = true;
    }
    if (!_dragging) return;
    scroll.jump(_M.rubberBand(_dragFrom - ty / layout.near, _last));
  }

  void touchEnded(double time, double x, double y, double velocityY) {
    final start = _touchStart;
    _touchStart = null;
    final panning = _panning;
    _panning = false;
    if (panning) {
      if (!_dragging) return;
      _dragging = false;
      final raw = -velocityY / layout.near;
      final velocity = raw.isFinite ? raw : 0.0;
      final s = scroll.value;
      final outside = s < 0 || s > _last;
      final target = _M.clamp(
        _M.round(s + (outside ? 0 : velocity * _M.throwTime)),
        0,
        _last,
      );
      _goTo(target.toInt(), outside ? velocity * .3 : velocity, true);
      return;
    }
    if (start == null || time - start > _M.tapMaxDuration) return;
    if (!_entered) {
      if ((y - layout.titleY).abs() < _M.titleRock &&
          (x - layout.titleX).abs() < _M.titleRock)
        _wiggle(true);
      return;
    }
    final dy = y - layout.centreY;
    if (dy.abs() < layout.big * .45) {
      _wiggle(true);
    } else {
      _goTo(
        _M.clamp(_M.round(scroll.value), 0, _last).toInt() + (dy > 0 ? 1 : -1),
        0,
        true,
      );
    }
  }

  void touchCancelled() {
    if (_touchStart == null) return;
    _touchStart = null;
    _panning = false;
    if (_dragging) {
      _dragging = false;
      _goTo(_M.clamp(_M.round(scroll.value), 0, _last).toInt(), 0, true);
    }
  }
}
