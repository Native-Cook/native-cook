import 'dart:math' as math;

import 'sim.dart';

/// The numbers of the block, as in Swift's `FractalTreeBloomTuning`.
abstract final class FractalTreeBloomTuning {
  // Growth, in levels of branches per second, and the rate the tree draws back into its seed.
  static const growRate = 1.9;
  static const recedeRate = 6.0;
  // Blossoms open over bloomTime s once the tree is grown, each a little after the last.
  static const bloomTime = 1.3;
  // One season to the next, s.
  static const seasonTime = 1.8;
  // Dragging this far across bends the wind fully; past it the drag gives less and less.
  static const windDrag = 150.0;
  static const windMax = 1.6;
  // The mound: its height and spread (share of the width), above the bottom inset.
  static const moundHeight = 26.0;
  static const moundSpread = 0.42;
  static const groundAbove = 64.0;

  static const tick = 1.0 / 120;
  static const maxTicks = 4;

  // autoPlay, s.
  static const loop = 17.4;
  static const growAt = 0.4;
  static const gustFrom = 5.8;
  static const gustTo = 7.0;
  static const summerAt = 7.4;
  static const autumnAt = 9.6;
  static const winterAt = 12.0;
  static const replantAt = 15.0;
  static const userHold = 4.0;

  // What happened during a frame, for haptics.
  static const eventTurned = 1;
  static const eventPlanted = 2;

  /// Whether a time `at` was passed going from `before` to `t` on a looping clock.
  static bool crossed(double before, double t, double at) =>
      (before < at && t >= at) || (t < before && (at > before || at <= t));
}

typedef _T = FractalTreeBloomTuning;
typedef _S = FractalTreeBloomSimTuning;

/// The frame loop of the block (Swift's `FractalTreeBloomEngine`), step for step: growth, bloom,
/// the season, the wind and what falls, on one fixed 120 Hz tick.
class FractalTreeBloomEngine {
  FractalTreeBloomEngine({
    required bool auto,
    required this.reduced,
    required this.seed,
  }) : _looping = auto,
       growth = auto ? 0 : _S.maxDepth + 1.0,
       bloom = auto ? 0 : 2,
       weather = FractalTreeBloomWeather(seed * 7 + 1);

  final bool reduced;
  final int seed;
  FractalTreeBloomTree? tree;
  final FractalTreeBloomWeather weather;
  final particles = FractalTreeBloomParticles();
  FractalTreeBloomGround ground = const FractalTreeBloomGround(0, 0, 0, 1);
  double rootX = 0, rootY = 0, width = 0;

  double _acc = 0;

  /// Growth (0 … maxDepth + 1), whether it is growing (1), drawing back (−1) or still (0), bloom.
  double growth;
  int growing = 0;
  double bloom;

  /// The season, and its move from one to the next.
  double season = 0;
  double _seasonFrom = 0, _seasonTo = 0, _seasonT = 1;

  /// The season's name (0 spring … 3 winter), the one before it, and when it changed (s).
  int shownSeason = 0, previousSeason = 0;
  double seasonChangedAt = -100;

  /// Ticks run so far, and the engine's time counted from them.
  int ticks = 0;
  double get time => ticks * _T.tick;

  bool _dragging = false;
  double clock = 0;
  double hold = 0;
  bool _looping;

  /// What happened since the events were last read (`FractalTreeBloomTuning.event…` bits).
  int events = 0;

  /// Whether the picture can still change without a touch (the clock sleeps when not).
  bool get busy =>
      _looping ||
      hold > 0 ||
      _dragging ||
      growing != 0 ||
      _seasonT < 1 ||
      (bloom < 2 && growth >= _S.maxDepth + 0.6) ||
      particles.count > 0 ||
      time - seasonChangedAt < .6;

  /// Restarts the autoPlay clock (autoPlay switched on or off).
  void setAuto(bool auto) {
    _looping = auto;
    clock = 0;
    hold = 0;
  }

  /// Moves on to the next season.
  void _nextSeason() {
    final to = (_seasonTo + 0.5).floorToDouble() + 1;
    _seasonFrom = season;
    _seasonTo = to;
    _seasonT = 0;
  }

  /// Draws the tree back into its seed (it grows again from there) and turns the year to spring.
  void _replant() {
    growing = -1;
    final to = (_seasonTo / 4 - 1e-6).ceilToDouble() * 4;
    if (to > _seasonTo) {
      _seasonFrom = season;
      _seasonTo = to;
      _seasonT = 0;
    }
  }

  /// One step of the autoPlay script, from `before` to `t` s into the loop.
  void _script(double before, double t) {
    if (_T.crossed(before, t, _T.growAt)) {
      growth = 0;
      growing = 1;
      bloom = 0;
    }
    if (t >= _T.gustFrom && t < _T.gustTo) {
      // A finger draws the wind to the right, then lets go.
      final k = (t - _T.gustFrom) / (_T.gustTo - _T.gustFrom);
      weather.target = 0.95 * math.sin(math.min(1, k * 1.6) * math.pi * 0.5);
    }
    if (_T.crossed(before, t, _T.gustTo)) weather.target = 0;
    if (_T.crossed(before, t, _T.summerAt) ||
        _T.crossed(before, t, _T.autumnAt) ||
        _T.crossed(before, t, _T.winterAt)) {
      _nextSeason();
    }
    if (_T.crossed(before, t, _T.replantAt)) _replant();
  }

  /// Makes the tree and the ground for a screen `width` × `height` pt with `bottomInset`.
  void prepare(double width, double height, double bottomInset) {
    if (tree != null || width == 0) return;
    tree = FractalTreeBloomTree(seed);
    final base = height - bottomInset - _T.groundAbove;
    ground = FractalTreeBloomGround(
      base,
      width / 2,
      _T.moundHeight,
      width * _T.moundSpread,
    );
    rootX = width / 2;
    rootY = ground.y(width / 2) + 2;
    this.width = width;
  }

  /// One frame `frameDt` s after the last one: as many whole ticks as fit, at most four.
  void frame(double frameDt) {
    if (tree == null) return;
    final dt = math.min(frameDt, _T.maxTicks * _T.tick);
    var pending = _acc + dt;
    var n = 0;
    while (pending >= _T.tick && n < _T.maxTicks) {
      pending -= _T.tick;
      n += 1;
      step();
    }
    _acc = math.min(pending, _T.tick);
  }

  /// One fixed tick.
  void step() {
    final tree = this.tree!;
    ticks += 1;
    const maxGrowth = _S.maxDepth + 1.0;
    if (hold > 0) {
      if (!_dragging) hold -= _T.tick;
      if (hold <= 0) {
        // Pick the loop up where the tree is: still growing from a replant, at the same point of
        // the growth; otherwise from the replant, drawing it back to grow it again.
        if (growing > 0) {
          clock = _T.growAt + 0.01 + growth / _T.growRate;
        } else {
          clock = _T.replantAt - 0.01;
        }
      }
    } else if (_looping) {
      final before = clock;
      final t = (before + _T.tick) % _T.loop;
      clock = t;
      _script(before, t);
    }
    // Growth, level by level, and the bloom once it is grown.
    final g = growth;
    if (growing > 0) {
      final next = reduced
          ? maxGrowth
          : math.min(maxGrowth, g + _T.growRate * _T.tick);
      growth = next;
      if (next >= maxGrowth) growing = 0;
    } else if (growing < 0) {
      final next = reduced ? 0.0 : math.max(0.0, g - _T.recedeRate * _T.tick);
      growth = next;
      if (next <= 0) {
        // Back in the seed: it rests a moment, then grows again (unless the script grows it).
        growing = _looping && hold <= 0 ? 0 : 2;
        particles.count = 0;
        bloom = 0;
      }
    } else if (growing == 2) {
      growing = 1;
    }
    if (growth >= _S.maxDepth + 0.6 && growing >= 0) {
      bloom = math.min(2, bloom + _T.tick / _T.bloomTime);
    }
    // The season's move.
    if (_seasonT < 1) {
      final k = math.min(
        1.0,
        _seasonT + _T.tick / (reduced ? 0.6 : _T.seasonTime),
      );
      _seasonT = k;
      season =
          _seasonFrom +
          (_seasonTo - _seasonFrom) * FractalTreeBloomEase.inOut(k);
      if (k >= 1 && _seasonTo >= 4) {
        // Whole years change nothing: keep the numbers small.
        final years = (_seasonTo / 4).floorToDouble() * 4;
        _seasonTo -= years;
        _seasonFrom -= years;
        season -= years;
        tree.siteSeen.fillRange(0, tree.sites, -1);
      }
    }
    weather.step(_T.tick);
    tree.layout(weather, rootX, rootY, growth, reduced ? 0 : 1);
    particles.step(
      tree,
      weather,
      season,
      _T.tick,
      width,
      ground,
      !reduced && growing >= 0,
    );
    final rounded = (season + 0.5).floorToDouble();
    final name = rounded.isFinite ? ((rounded.toInt() % 4) + 4) % 4 : 0;
    if (name != shownSeason) {
      previousSeason = shownSeason;
      shownSeason = name;
      seasonChangedAt = time;
    }
  }

  // Gestures.

  void _touched() => hold = _T.userHold;

  void windStart() {
    _touched();
    _dragging = true;
  }

  /// The drag is `translationX` pt across.
  void windMove(double translationX) {
    if (tree == null) return;
    // Rubber-banded: the further the drag, the less each point adds.
    final raw = translationX / _T.windDrag;
    final sign = raw < 0 ? -1.0 : 1.0;
    final a = raw.abs();
    weather.target =
        sign * (a < 1 ? a : 1 + (_T.windMax - 1) * (1 - math.exp(-(a - 1))));
  }

  /// Let go at `velocityX` pt/s: the wind springs back, carrying the finger's speed.
  void windEnd(double velocityX, {bool cancelled = false}) {
    if (tree != null) {
      weather.target = 0;
      if (!cancelled && velocityX.isFinite) {
        weather.windSpeed += (velocityX / _T.windDrag) * 0.35;
      }
    }
    _dragging = false;
  }

  void tap() {
    _touched();
    _nextSeason();
    events |= _T.eventTurned;
  }

  void longPress() {
    _touched();
    _replant();
    events |= _T.eventPlanted;
  }
}
