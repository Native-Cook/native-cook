import 'dart:math' as math;
import 'dart:typed_data';

import '../../../shared/paint_kit.dart' as kit;
import 'motion.dart';
import 'places.dart';

typedef _M = MoodCardShuffleMetrics;
typedef _D = MoodCardShuffleMath;

/// One card to draw in a slot of the frame.
class MoodCardShuffleItem {
  bool on = false;
  int mood = 0, place = 0;
  late MoodCardShufflePose pose;
  double alpha = 1, pop = 1;
  bool shadow = false, saved = false;
  final matrix = Float64List(16);
}

/// The deck's state, stepped once a frame like the RN frame callback, and the gestures that
/// move it (`MoodCardShuffleEngine`). Also keeps the chip row's pill and scroll, so a preview
/// replays them with the rest.
class MoodCardShuffleEngine {
  MoodCardShuffleEngine(this.moods, {required this.random});

  final List<MoodCardShuffleMood> moods;
  final math.Random random;

  /// Replays a fresh engine from t = 0 at 60 Hz up to [t]: the frozen frame of a preview.
  factory MoodCardShuffleEngine.film(
    List<MoodCardShuffleMood> moods,
    double t, {
    required double stageW,
    required double deckMidY,
    required List<double> chipX,
    required List<double> chipW,
    required double chipView,
    required double chipContent,
  }) {
    final e = MoodCardShuffleEngine(moods, random: math.Random(1))
      ..autoPlay = true
      ..stageW = stageW
      ..deckMidY = deckMidY;
    e.chipLayout(chipX, chipW, chipView, chipContent);
    final steps = (t * 60).round();
    for (var i = 0; i < steps; i++) {
      e.step(1 / 60);
    }
    final rest = t - steps / 60;
    if (rest > 1e-9) e.step(rest);
    e.compose();
    return e;
  }

  // Deck position in cards (grows by one per card turned to the left).
  double progress = 0;
  // 0 none, 1 timing, 2 spring.
  int _motion = 0;
  double _tFrom = 0, _tTo = 0, _tStart = 0, _tDuration = 0;
  int _tCurve = 0; // 0 inOutQuad, 1 advance, 2 linear
  bool _wrapOnDone = false;
  double _sTarget = 0, _sVelocity = 0, _sStartX0 = 0, _sEnergy = 0;

  double heading = 1;
  double _lastProgress = 0;
  double _grab = 0;
  bool dragging = false;
  double shuffle = 0;
  double _shuffleStart = 0;
  double _shuffleDuration = _M.shuffleTime;
  bool shuffling = false;
  int _pending = 0;
  int current = 0;
  int dealMood = 0;
  int dealOffset = 0;
  double _lastShuffle = 0;
  String _fadePhoto = '';
  double _fadeAt = -10;
  final saved = <String>{};
  String _popName = '';
  double _popAt = -10;
  double elapsed = 0;
  double _clock = 0;
  double _hold = 0;
  bool? _lastAuto;

  bool autoPlay = false;
  bool reduced = false;
  double stageW = 0;
  double deckMidY = 0;

  // Haptics and the mood announcement, drained by the widget after each frame.
  int lightHaptics = 0, selectionHaptics = 0;
  int? announced;

  // The touch under way.
  double? _touchStart;
  int _touchMode = 0; // 0 undecided, 1 pan, 2 pan failed (a tap may still land)

  // The chip row: the chosen mood's pill (spring) and the row's scroll (ease), both closed forms
  // of the time the mood was chosen.
  static final pillStiffness = MoodCardShuffleSpring.stiffness(
    _M.pillDuration,
    _M.pillDampingRatio,
  );
  static final _pillSettle = kit.springSettleTime(
    stiffness: pillStiffness,
    damping: _M.pillDampingRatio,
    epsilon: 1e-4,
  );
  List<double> _chipX = const [], _chipW = const [];
  double _chipView = 0, _chipContent = 0;
  int chosen = 0;
  double _chosenAt = -10;
  double _pillFromX = 0, _pillFromW = 0;
  double _scrollFrom = 0, _scrollTo = 0, _scrollAt = -10;

  // What one frame draws: up to three backdrops and seven card slots.
  final backdropPhoto = List<String>.filled(3, '');
  final backdropAlpha = Float64List(3);
  int backdrops = 0;
  final items = List.generate(7, (_) => MoodCardShuffleItem());
  final poses = List.generate(_M.count, (_) => MoodCardShufflePose());
  final _order = List<int>.filled(_M.count, 0);

  (double, double) get cardSize => _M.cardSize(stageW);
  double get _span => math.max(1, stageW * _M.dragSpan);
  double get cx => stageW / 2;
  double get cy => deckMidY;
  bool get _plays => autoPlay && !reduced;

  /// Whether another frame is needed.
  bool get busy =>
      _plays ||
      _motion != 0 ||
      shuffling ||
      dragging ||
      _touchStart != null ||
      elapsed - _popAt < .8 ||
      elapsed - _fadeAt < _M.backdropFade ||
      elapsed - _chosenAt < _pillSettle ||
      elapsed - _scrollAt < _M.chipScrollTime;

  /// Whether the pill or the chip row's scroll is still moving.
  bool get chipsMoving =>
      elapsed - _chosenAt < _pillSettle ||
      elapsed - _scrollAt < _M.chipScrollTime;

  void chipLayout(List<double> x, List<double> w, double view, double content) {
    final first = _chipX.isEmpty;
    _chipX = x;
    _chipW = w;
    _chipView = view;
    _chipContent = content;
    if (first) {
      _scrollFrom = _scrollTo = _scrollTarget(chosen);
    }
  }

  double get _maxScroll => math.max(0, _chipContent - _chipView);

  double _scrollTarget(int index) {
    if (index >= _chipX.length) return 0;
    return (_chipX[index] + _chipW[index] / 2 - _chipView / 2).clamp(
      0.0,
      _maxScroll,
    );
  }

  /// The chip row's scroll offset now.
  double get chipScroll {
    final age = elapsed - _scrollAt;
    if (age >= _M.chipScrollTime || reduced) return _scrollTo;
    return _scrollFrom +
        (_scrollTo - _scrollFrom) *
            kit.ease(_M.chipScrollEase, age / _M.chipScrollTime);
  }

  /// The finger scrolls the chip row.
  void scrollChips(double offset) {
    _scrollFrom = _scrollTo = offset.clamp(0.0, _maxScroll);
    _scrollAt = -10;
  }

  /// The pill's left edge and width in the row's content.
  (double, double) get pill {
    if (chosen >= _chipX.length) return (0, 0);
    final x = _chipX[chosen], w = _chipW[chosen];
    final age = elapsed - _chosenAt;
    if (reduced || age >= _pillSettle) return (x, w);
    return (_pillSpring(_pillFromX, x, age), _pillSpring(_pillFromW, w, age));
  }

  static double _pillSpring(double from, double to, double age) => kit.spring(
    from,
    to,
    age,
    stiffness: pillStiffness,
    damping: _M.pillDampingRatio,
  );

  void _announce(int next) {
    final (px, pw) = pill;
    final scroll = chipScroll;
    chosen = next;
    _pillFromX = px;
    _pillFromW = pw;
    _chosenAt = elapsed;
    _scrollFrom = scroll;
    _scrollTo = _scrollTarget(next);
    _scrollAt = elapsed;
    announced = next;
  }

  // MARK: Frame

  /// One step of the RN frame callback.
  void step(double dt) {
    if (_lastAuto != _plays) {
      _lastAuto = _plays;
      _clock = 0;
      _hold = 0;
    }
    if (dt <= 0) return;
    elapsed += dt;
    _stepMotion(dt);
    _stepShuffle();
    _frameCallback(dt);
  }

  double _curve(double t) => switch (_tCurve) {
    0 => _D.inOutQuad(t),
    1 => kit.ease(_M.advanceEase, t),
    _ => t,
  };

  void _stepMotion(double dt) {
    if (_motion == 1) {
      final runtime = elapsed - _tStart;
      if (runtime >= _tDuration) {
        progress = _tTo;
        _motion = 0;
        if (_wrapOnDone) _wrapProgress();
      } else {
        progress =
            _tFrom + (_tTo - _tFrom) * _curve(_D.clamp01(runtime / _tDuration));
      }
    } else if (_motion == 2) {
      MoodCardShuffleSpring.step(
        progress - _sTarget,
        _sVelocity,
        _M.deckStiffness,
        _M.deckDamping,
        _M.deckMass,
        dt,
      );
      final x = MoodCardShuffleSpring.x, v = MoodCardShuffleSpring.v;
      progress = _sTarget + x;
      final energy = .5 * _M.deckStiffness * x * x + .5 * _M.deckMass * v * v;
      if (_sEnergy == 0 ||
          energy / _sEnergy <= MoodCardShuffleSpring.energyThreshold ||
          !progress.isFinite) {
        progress = _sTarget;
        _motion = 0;
        if (_wrapOnDone) _wrapProgress();
      } else {
        _sVelocity = v;
      }
    }
  }

  /// Whole turns of the deck change nothing on screen, so the numbers are kept small.
  void _wrapProgress() {
    const n = _M.count * 1.0;
    progress = (progress.remainder(n) + n).remainder(n);
  }

  void _stepShuffle() {
    if (!shuffling) return;
    if (elapsed - _shuffleStart >= _shuffleDuration) {
      shuffle = 0;
      shuffling = false;
    } else {
      shuffle = _D.clamp01((elapsed - _shuffleStart) / _shuffleDuration);
    }
  }

  void _frameCallback(double dt) {
    final speed = (progress - _lastProgress) / dt;
    _lastProgress = progress;
    if (speed.abs() > .05 && speed.abs() < 40) {
      heading +=
          ((speed > 0 ? 1 : -1) - heading) *
          (1 - math.exp(-dt / _M.headingEase));
    }

    // Half way through a reshuffle, edge-on, the cards take the new mood's faces.
    final sh = shuffle;
    if (_lastShuffle < .5 && sh >= .5) {
      final front = _D.wrap(_D.jsRound(progress));
      _fadePhoto = _placeOf(dealMood, dealOffset, front).photo;
      _fadeAt = elapsed;
      dealMood = _pending;
      dealOffset = front;
    }
    _lastShuffle = sh;

    if (dragging) return;
    if (_hold > 0) {
      _hold -= dt;
      if (_hold <= 0) _clock = 0;
      return;
    }
    if (!_plays) return;
    final before = _clock;
    final t = (before + dt).remainder(_M.loop);
    _clock = t;
    for (var i = 0; i < _M.cueAt.length; i++) {
      final at = _M.cueAt[i];
      final passed =
          (before < at && t >= at) || (t < before && (at > before || at <= t));
      if (!passed) continue;
      final mood = _M.cueMood[i];
      if (mood < 0) {
        advance(1, byUser: false);
      } else {
        choose(mood, user: false);
      }
    }
  }

  // MARK: Animations

  void _startTiming(
    double target,
    double duration,
    int curve,
    bool wrapOnDone,
  ) {
    // Like Reanimated: a timing started over a running timing to the same value keeps its timeline.
    if (_motion == 1 && _tTo == target) {
      _tDuration = duration;
      _tCurve = curve;
      _wrapOnDone = wrapOnDone;
      return;
    }
    _motion = 1;
    _tFrom = progress;
    _tTo = target;
    _tStart = elapsed;
    _tDuration = duration;
    _tCurve = curve;
    _wrapOnDone = wrapOnDone;
  }

  void _startSpring(double target, double configVelocity, bool wrapOnDone) {
    const k = _M.deckStiffness;
    var startX0 = progress - target;
    double velocity;
    if (_motion == 2) {
      if (_sTarget == target) {
        startX0 = _sStartX0;
        velocity = _sVelocity;
      } else {
        velocity = _sVelocity + configVelocity;
      }
    } else if (_motion == 1) {
      velocity = 0;
    } else {
      velocity = configVelocity;
    }
    if (!velocity.isFinite) velocity = 0;
    if ((target > progress && velocity < 0) ||
        (target < progress && velocity > 0)) {
      velocity = 0;
    }
    _motion = 2;
    _sTarget = target;
    _sVelocity = velocity;
    _sStartX0 = startX0;
    _sEnergy =
        .5 * k * startX0 * startX0 +
        .5 * _M.deckMass * configVelocity * configVelocity;
    _wrapOnDone = wrapOnDone;
  }

  /// Turns the deck one card on: [step] 1 brings the right card forward, −1 the left one.
  void advance(double step, {required bool byUser}) {
    if (shuffling) return;
    final target = _D.jsRound(progress) + step;
    if (byUser) {
      _startSpring(target, 0, true);
    } else {
      _startTiming(
        target,
        reduced ? _M.reducedAdvanceTime : _M.advanceTime,
        1,
        true,
      );
    }
  }

  /// Picks a mood: the chip pill moves at once and the deck riffles and deals it.
  void choose(int next, {required bool user}) {
    if (shuffling || next == current || next < 0 || next >= moods.length) {
      return;
    }
    current = next;
    shuffling = true;
    _pending = next;
    if (user) selectionHaptics++;
    _announce(next);
    _motion = 0;
    _startTiming(_D.jsRound(progress), _M.settleTime, 0, false);
    shuffle = 0;
    _shuffleStart = elapsed;
    _shuffleDuration = reduced ? _M.reducedShuffleTime : _M.shuffleTime;
  }

  /// The chips and "Go Unexpected" were touched: autoPlay waits.
  void touched() => _hold = _M.userHold;

  /// Picks a random mood other than the chosen one.
  void surprise() {
    final count = moods.length;
    if (count <= 1) return;
    var next = random.nextInt(count - 1);
    if (next >= chosen) next += 1;
    choose(next, user: true);
  }

  // MARK: Gestures on the deck

  void touchChanged(double dx, double dy, double time) {
    if (_touchStart == null) {
      _touchStart = time;
      _touchMode = 0;
    }
    if (_touchMode == 0) {
      if (dy.abs() >= _M.panFail) {
        _touchMode = 2;
      } else if (dx.abs() >= _M.panSlop) {
        _touchMode = 1;
        _panStart();
      }
    }
    if (_touchMode == 1) _panUpdate(dx);
  }

  void touchEnded(
    double x,
    double y,
    double dx,
    double dy,
    double vx,
    double time,
  ) {
    if (_touchStart == null) touchChanged(dx, dy, time);
    if (_touchMode == 1) {
      _panUpdate(dx);
      _panEnd(vx);
    } else if (_touchStart != null &&
        time - _touchStart! <= _M.tapMaxDuration) {
      _tap(x, y);
    }
    _touchStart = null;
    _touchMode = 0;
  }

  void touchCancelled() {
    if (_touchMode == 1) _panEnd(0);
    _touchStart = null;
    _touchMode = 0;
  }

  void _panStart() {
    if (shuffling) return;
    touched();
    _motion = 0;
    _grab = progress;
    dragging = true;
  }

  void _panUpdate(double translationX) {
    if (!dragging || !translationX.isFinite) return;
    final g = _grab;
    final base = _D.jsRound(g);
    final raw = g - translationX / _span;
    final hi = base + 1, lo = base - 1;
    progress = raw > hi
        ? hi + (raw - hi) * _M.rubber
        : raw < lo
        ? lo + (raw - lo) * _M.rubber
        : raw;
  }

  void _panEnd(double velocityX) {
    if (!dragging) return;
    dragging = false;
    touched();
    final base = _D.jsRound(_grab);
    final velocity = velocityX.isFinite ? -velocityX / _span : 0.0;
    final projected = progress + velocity * _M.throwTime;
    final target = math.max(
      base - 1,
      math.min(base + 1, _D.jsRound(projected)),
    );
    if (target != base) lightHaptics++;
    _startSpring(target, velocity, true);
  }

  /// Taps on the deck: the bookmark on the front card, or a peeking card to bring it forward.
  void _tap(double x, double y) {
    if (shuffling) return;
    touched();
    final (cw, ch) = cardSize;
    if (cw <= 0) return;
    final right = cx + cw / 2;
    final topEdge = cy - ch / 2;
    final settled = (progress - _D.jsRound(progress)).abs() < .05;
    if (settled &&
        x > right - 56 &&
        x < right &&
        y > topEdge &&
        y < topEdge + 56) {
      final front = _D.wrap(_D.jsRound(progress));
      final name = _placeOf(dealMood, dealOffset, front).name;
      if (!saved.remove(name)) saved.add(name);
      _popName = name;
      _popAt = elapsed;
      lightHaptics++;
      return;
    }
    if (x > right) {
      lightHaptics++;
      advance(1, byUser: true);
    } else if (x < cx - cw / 2) {
      lightHaptics++;
      advance(-1, byUser: true);
    }
  }

  /// The front card's place (for semantics and tests).
  MoodCardShufflePlace get frontPlace =>
      _placeOf(dealMood, dealOffset, _D.wrap(_D.jsRound(progress)));

  int _placeIndex(int offset, int slot) =>
      ((slot - offset) % _M.count + _M.count) % _M.count;

  MoodCardShufflePlace _placeOf(int mood, int offset, int slot) =>
      moods[mood.clamp(0, moods.length - 1)].places[_placeIndex(offset, slot)];

  // MARK: Drawing

  /// Works out the frame: backdrops and card slots (`draw(photos:)`).
  void compose() {
    backdrops = 0;
    for (final item in items) {
      item.on = false;
    }
    final (cw, _) = cardSize;
    if (cw <= 0 || moods.isEmpty) return;
    final now = elapsed;
    final p = progress;
    final sh = shuffle;

    var near = 0, second = 1;
    var nearA = 9.0, secondA = 9.0;
    for (var i = 0; i < _M.count; i++) {
      final a = _D.signedOf(i, p).abs();
      if (a < nearA) {
        second = near;
        secondA = nearA;
        near = i;
        nearA = a;
      } else if (a < secondA) {
        second = i;
        secondA = a;
      }
    }
    final photos = MoodCardShuffleResources.photos;
    final nearPhoto = _placeOf(dealMood, dealOffset, near).photo;
    if (photos.containsKey(nearPhoto)) {
      backdropPhoto[backdrops] = nearPhoto;
      backdropAlpha[backdrops++] = 1;
    }
    final mix = nearA + secondA > 0 ? nearA / (nearA + secondA) : 0.0;
    final secondPhoto = _placeOf(dealMood, dealOffset, second).photo;
    if (mix > .002 && photos.containsKey(secondPhoto)) {
      backdropPhoto[backdrops] = secondPhoto;
      backdropAlpha[backdrops++] = _D.clamp01(mix);
    }
    final fade = 1 - (now - _fadeAt) / _M.backdropFade;
    if (fade > 0 && photos.containsKey(_fadePhoto)) {
      final alpha = _D.smooth(fade);
      if (alpha > .002) {
        backdropPhoto[backdrops] = _fadePhoto;
        backdropAlpha[backdrops++] = alpha;
      }
    }

    for (var i = 0; i < _M.count; i++) {
      _D.poseOf(
        poses[i],
        i,
        progress: p,
        heading: heading,
        shuffle: sh,
        reduced: reduced,
        cardW: cw,
      );
      _order[i] = i;
    }
    for (var i = 1; i < _M.count; i++) {
      final v = _order[i];
      var j = i - 1;
      while (j >= 0 && poses[_order[j]].key > poses[v].key) {
        _order[j + 1] = _order[j];
        j -= 1;
      }
      _order[j + 1] = v;
    }
    final popAge = now - _popAt;
    var slot = 0;
    for (var k = 0; k < _M.count; k++) {
      for (var pass = 0; pass < 2; pass++) {
        if (pass == 1 && k == 0) continue;
        final s = slot++;
        final index = pass == 0 ? _order[k] : _order[k - 1];
        final pose = poses[index];
        var ghost = 1.0;
        if (pass == 1) {
          final gap = poses[_order[k]].key - pose.key;
          if (gap >= _M.ghostBand) continue;
          ghost = .5 * (1 - gap / _M.ghostBand);
        }
        final alpha = pose.alpha * ghost;
        if (alpha <= .004) continue;
        if (math.cos(pose.turn * math.pi / 180).abs() < .002) continue;
        final placeIndex = _placeIndex(dealOffset, index);
        final place = moods[dealMood].places[placeIndex];
        var pop = 1.0;
        if (place.name == _popName && popAge < .8 && !reduced) {
          pop = _D.pop(popAge);
        }
        if (s < items.length) {
          final item = items[s]
            ..on = true
            ..mood = dealMood
            ..place = placeIndex
            ..pose = pose
            ..alpha = alpha
            ..shadow = pass == 0
            ..saved = saved.contains(place.name)
            ..pop = pop;
          _D.cardMatrix(item.matrix, pose, cx, cy);
        }
      }
    }
  }
}
