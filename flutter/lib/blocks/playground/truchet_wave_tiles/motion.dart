import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/animation.dart' show Cubic;

/// A two-colour palette, as 0–255 sRGB components.
class TwPalette {
  const TwPalette(this.name, this.ground, this.ink);
  final String name;
  final List<double> ground, ink;
}

/// Layout, timings and the script (TruchetWaveTilesMetrics in Swift).
abstract final class TwMetrics {
  static const palettes = [
    TwPalette('Ink', [16, 26, 46], [239, 228, 206]),
    TwPalette('Kiln', [190, 80, 46], [248, 234, 210]),
    TwPalette('Moss', [28, 56, 45], [222, 196, 122]),
    TwPalette('Cobalt', [240, 234, 222], [38, 58, 182]),
  ];
  static const styles = ['Arcs', 'Diagonals', 'Triangles'];

  static const columns = 8;
  static const arcWidth = .2;
  static const diagonalWidth = .13;
  static const kappa = .5523;

  static const omega = 2 * math.pi / .62;
  static const damping = .52;
  static const substep = 1 / 240;
  static const lift = .12;
  static const liftShadow = 7.0;
  static const waveSpeed = 520.0;
  static const ringLife = 1.6;
  static const maxWaves = 6;

  static const styleDuration = 1.1, styleDamping = .92;
  static const thumbDuration = .42, thumbDamping = .82;
  static const paletteTime = 1.2;
  static const easeInOut = Cubic(.77, 0, .175, 1);
  static const userHold = 4.0;

  // autoPlay: four waves (every tile turns a full 360°), arcs → diagonals → triangles → arcs, four palettes.
  static const loop = 16.0;
  static const wavesAt = [.6, 4.4, 8.2, 12.0];
  static const waveFrom = [(.3, .34), (.78, .68), (.22, .8), (.7, .18)];
  static const styleAt = [2.4, 6.2, 10.0];
  static const styleTo = [1, 2, 0];
  static const paletteAt = [3.3, 7.1, 10.9, 14.6];

  static const segmentWidth = 92.0;
  static const segmentHeight = 36.0;
  static const barPad = 4.0;
  static const swatch = segmentHeight + barPad * 2;
  static const controlsGap = 10.0;
  static const controlsBottom = 18.0;
  static const controlsWidth =
      segmentWidth * 3 + barPad * 2 + controlsGap + swatch;

  static const grainStrength = .09;
  static const background = Color(0xFF101A2E);

  /// The opening pattern: each tile turned 0–3 quarters, from a fixed seed.
  static final List<int> opening = () {
    final random = TwRandom(7);
    return List.generate(512, (_) => (random.next() * 4).floor());
  }();

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  static double smooth(double t) {
    final x = clamp01(t);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  /// The tile style at [s] (0 arcs, 1 diagonals, 2 triangles): reach, round, fill, width.
  static (double, double, double, double) style(double s) {
    if (s <= 1) {
      final e = smooth(s);
      return (.5 + .5 * e, 1 - e, 0, arcWidth + (diagonalWidth - arcWidth) * e);
    }
    final e = smooth(s - 1);
    return (1, 0, e, diagonalWidth * (1 - e));
  }

  static TwPalette palette(int i) {
    final n = palettes.length;
    return palettes[((i % n) + n) % n];
  }

  static Color color(
    List<double> a,
    List<double> b,
    double t, [
    double alpha = 1,
  ]) => Color.from(
    alpha: alpha.clamp(0.0, 1.0),
    red: (a[0] + (b[0] - a[0]) * t) / 255,
    green: (a[1] + (b[1] - a[1]) * t) / 255,
    blue: (a[2] + (b[2] - a[2]) * t) / 255,
  );
}

/// mulberry32, as the React Native version seeds the opening pattern.
class TwRandom {
  TwRandom(this._s);
  int _s;

  double next() {
    _s = (_s + 0x6d2b79f5) & 0xffffffff;
    var t = _s;
    t = _mul(t ^ (t >> 15), t | 1);
    t ^= (t + _mul(t ^ (t >> 7), t | 61)) & 0xffffffff;
    return ((t ^ (t >> 14)) & 0xffffffff) / 4294967296;
  }

  static int _mul(int a, int b) {
    // 32-bit wrapping multiply without losing bits in 64-bit ints.
    final lo = (a & 0xffff) * b;
    final hi = ((a >> 16) & 0xffff) * b;
    return (lo + ((hi & 0xffff) << 16)) & 0xffffffff;
  }
}

/// Reanimated's `withSpring` with a duration and a damping ratio: the stiffness is solved so the
/// energy falls to the threshold after 1.5 × the duration; each frame moves along the exact solution.
class TwSpring {
  TwSpring(this.value) : target = value;

  double value, velocity = 0, target;
  double _zeta = 1, _omega0 = 0, _omega1 = 0, _stiffness = 0, _energy0 = 0;
  bool moving = false;
  static const _threshold = 6e-9;

  void springTo(double next, double duration, double dampingRatio) {
    target = next;
    final v = moving ? velocity : 0.0;
    final x0 = value - next;
    _zeta = dampingRatio;
    final settling = duration * 1.5;
    double energy(double x, double v, double k) => .5 * k * x * x + .5 * v * v;
    double difference(double k) {
      final w = math.sqrt(k) * dampingRatio;
      final a = x0 + (v + x0 * w) * settling;
      final xt = a * math.exp(-w * settling);
      final vt =
          a * math.exp(-w * settling) * -w +
          (v + x0 * w) * math.exp(-w * settling);
      return energy(xt, vt, k) / energy(x0, v, k) - _threshold;
    }

    var low = 2.220446049250313e-16;
    var high = 8e3;
    final rising = difference(high) >= difference(low);
    var k = (low + high) / 2;
    var left = 100;
    while ((difference(k)).abs() > _threshold * 1e-3 && left > 0) {
      left--;
      if ((difference(k) < 0) == rising) {
        low = k;
      } else {
        high = k;
      }
      k = (low + high) / 2;
    }
    if (!k.isFinite) k = 170;
    _stiffness = k;
    _omega0 = math.sqrt(k);
    _omega1 = _zeta < 1 ? _omega0 * math.sqrt(1 - _zeta * _zeta) : 0;
    velocity = v;
    _energy0 = energy(x0, v, k);
    moving = _energy0 > 0;
    if (!moving) value = next;
  }

  void step(double dt) {
    if (!moving) return;
    final x0 = value - target;
    final v0 = velocity;
    if (_zeta < 1) {
      final sin1 = math.sin(_omega1 * dt), cos1 = math.cos(_omega1 * dt);
      final envelope = math.exp(-_zeta * _omega0 * dt);
      final frag =
          envelope *
          (sin1 * ((v0 + _zeta * _omega0 * x0) / _omega1) + x0 * cos1);
      value = target + frag;
      velocity =
          -_zeta * _omega0 * frag +
          envelope * (cos1 * (v0 + _zeta * _omega0 * x0) - _omega1 * x0 * sin1);
    } else {
      final envelope = math.exp(-_omega0 * dt);
      value = target + envelope * (x0 + (v0 + _omega0 * x0) * dt);
      velocity =
          envelope * -_omega0 * (x0 + (v0 + _omega0 * x0) * dt) +
          envelope * (v0 + _omega0 * x0);
    }
    final now =
        .5 * _stiffness * (target - value) * (target - value) +
        .5 * velocity * velocity;
    if (now / _energy0 <= _threshold) {
      value = target;
      velocity = 0;
      moving = false;
    }
  }
}

/// A value moving to a target over a fixed time on a curve, like `withTiming`.
class TwTiming {
  TwTiming(this.value) : _from = value, _to = value;

  double value, _from, _to, _t = 1, _duration = 1;
  double Function(double) _curve = _linear;
  static double _linear(double t) => t;

  bool get moving => _t < 1;

  void timeTo(double next, double duration, double Function(double) curve) {
    _from = value;
    _to = next;
    _t = 0;
    _duration = duration;
    _curve = curve;
  }

  void step(double dt) {
    if (_t >= 1) return;
    _t = math.min(1, _t + dt / _duration);
    value = _from + (_to - _from) * _curve(_t);
  }
}

class TwWave {
  TwWave(this.x, this.y, this.at, int count) : hit = List.filled(count, false);
  final double x, y, at;
  final List<bool> hit;
}

/// The grid's state, stepped once a frame (TruchetWaveTilesEngine).
class TwEngine {
  static double _paletteCurve(double t) => TwMetrics.easeInOut.transform(t);
  static double _quadInOut(double t) =>
      t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;

  List<double> angle = [], _velocity = [];
  List<int> turns = [];
  List<TwWave> waves = [];
  double elapsed = 0;

  TwSpring _morph = TwSpring(0);
  TwTiming _morphTiming = TwTiming(0);
  bool _morphTimed = false;
  double get morphValue => _morphTimed ? _morphTiming.value : _morph.value;
  final thumb = TwSpring(0);
  final palette = TwTiming(0);
  int selected = 0;

  double clock = 0, hold = 0;
  bool? _lastAuto;

  double side = 1, top = 0, width = 0, height = 0;
  int rows = 0;
  int get count => TwMetrics.columns * rows;

  // The touch under way.
  bool _down = false, _panning = false;
  double _downAt = 0, _startX = 0, _startY = 0, _lastX = 0, _lastY = 0;
  int _lastTile = -1;

  /// Haptics the last call caused: 1 light impact, 2 selection.
  int felt = 0;

  /// Something still moves (a tile, a wave, a spring, a fade, the hold).
  bool get active {
    if (hold > 0 || waves.isNotEmpty || _morph.moving || _morphTiming.moving) {
      return true;
    }
    if (thumb.moving || palette.moving) return true;
    for (var i = 0; i < angle.length; i++) {
      if (_velocity[i] != 0 || angle[i] != turns[i] * 90 || turns[i] >= 4) {
        return true;
      }
    }
    return false;
  }

  /// Sets the grid's geometry; a new tile count starts over in the opening pattern.
  void resize(double w, double h) {
    if (w <= 0 || (w == width && h == height)) return;
    width = w;
    height = h;
    side = w / TwMetrics.columns;
    rows = (h / side).ceil() + 1;
    top = (h - rows * side) / 2;
    if (angle.length != count) {
      turns = List.generate(
        count,
        (i) => TwMetrics.opening[i % TwMetrics.opening.length],
      );
      angle = [for (final t in turns) t * 90.0];
      _velocity = List.filled(count, 0);
      waves = [];
    }
  }

  void step(double raw, {required bool autoPlay, required bool reduced}) {
    final dt = math.min(raw, .05);
    if (_lastAuto != autoPlay) {
      _lastAuto = autoPlay;
      clock = 0;
    }
    if (width <= 0 || dt <= 0 || angle.length != count) return;
    final now = elapsed + dt;
    elapsed = now;
    _morph.step(dt);
    _morphTiming.step(dt);
    thumb.step(dt);
    palette.step(dt);

    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) clock = 0;
    } else if (autoPlay) {
      final before = clock;
      final t = (before + dt) % TwMetrics.loop;
      clock = t;
      bool passed(double at) =>
          (before < at && t >= at) || (t < before && (at > before || at <= t));
      for (var k = 0; k < TwMetrics.wavesAt.length; k++) {
        if (passed(TwMetrics.wavesAt[k])) {
          final (fx, fy) = TwMetrics.waveFrom[k];
          _sendWave(fx * width, fy * height);
        }
      }
      for (var k = 0; k < TwMetrics.styleAt.length; k++) {
        if (passed(TwMetrics.styleAt[k])) {
          chooseStyle(TwMetrics.styleTo[k], reduced: reduced);
        }
      }
      for (final at in TwMetrics.paletteAt) {
        if (passed(at)) nextPalette();
      }
    }

    // Wave fronts: every tile the front has reached since last frame starts its turn.
    if (waves.isNotEmpty) {
      final far = math.sqrt(width * width + height * height) + side;
      waves.removeWhere((w) {
        final reach = (now - w.at) * TwMetrics.waveSpeed;
        final n = math.min(count, w.hit.length);
        for (var i = 0; i < n; i++) {
          if (w.hit[i]) continue;
          final cx = (i % TwMetrics.columns + .5) * side;
          final cy = top + (i ~/ TwMetrics.columns + .5) * side;
          final dx = cx - w.x, dy = cy - w.y;
          if (dx * dx + dy * dy <= reach * reach) {
            w.hit[i] = true;
            _flip(i, reduced: reduced);
          }
        }
        return !(reach < far || now - w.at < TwMetrics.ringLife);
      });
    }

    // Springs towards each tile's quarter turn; a settled tile has its turns folded back to 0–3.
    if (!reduced) {
      final steps = math.max(1, (dt / TwMetrics.substep).ceil());
      final h = dt / steps;
      const w2 = TwMetrics.omega * TwMetrics.omega;
      const c = 2 * TwMetrics.damping * TwMetrics.omega;
      for (var i = 0; i < count; i++) {
        final target = turns[i] * 90.0;
        var a = angle[i];
        var v = _velocity[i];
        if ((target - a).abs() < .01 && v.abs() < .05) {
          if (turns[i] >= 4) {
            turns[i] -= 4;
            angle[i] = turns[i] * 90.0;
          }
          continue;
        }
        for (var k = 0; k < steps; k++) {
          v += (-w2 * (a - target) - c * v) * h;
          a += v * h;
        }
        if ((target - a).abs() < .01 && v.abs() < .05) {
          a = target;
          v = 0;
        }
        angle[i] = a;
        _velocity[i] = v;
      }
    }
  }

  void _flip(int i, {required bool reduced}) {
    if (i < 0 || i >= angle.length) return;
    if (reduced) {
      turns[i] = (turns[i] + 1) % 4;
      angle[i] = turns[i] * 90.0;
      _velocity[i] = 0;
      return;
    }
    // At most a full turn queued.
    if (turns[i] * 90 - angle[i] >= 360) return;
    turns[i] += 1;
  }

  void _sendWave(double x, double y) {
    if (waves.length >= TwMetrics.maxWaves) {
      waves = waves.sublist(waves.length - (TwMetrics.maxWaves - 1));
    }
    waves.add(TwWave(x, y, elapsed, count));
  }

  void chooseStyle(int i, {required bool reduced}) {
    thumb.springTo(
      i.toDouble(),
      TwMetrics.thumbDuration,
      TwMetrics.thumbDamping,
    );
    if (reduced) {
      _morphTiming = TwTiming(morphValue)..timeTo(i.toDouble(), .4, _quadInOut);
      _morphTimed = true;
    } else {
      if (_morphTimed) {
        _morph = TwSpring(morphValue);
        _morphTimed = false;
      }
      _morph.springTo(
        i.toDouble(),
        TwMetrics.styleDuration,
        TwMetrics.styleDamping,
      );
    }
    selected = i;
  }

  void nextPalette() => palette.timeTo(
    (palette.value + .5).floorToDouble() + 1,
    TwMetrics.paletteTime,
    _paletteCurve,
  );

  int tileAt(double x, double y) {
    final c = (x / side).floor();
    final r = ((y - top) / side).floor();
    if (c < 0 || c >= TwMetrics.columns || r < 0 || r >= rows) return -1;
    return r * TwMetrics.columns + c;
  }

  // MARK: touches

  /// A segment of the control, pressed in: acts at once.
  void pick(int i, {required bool reduced}) {
    if (i == selected) return;
    hold = TwMetrics.userHold;
    chooseStyle(i, reduced: reduced);
    felt |= 2;
  }

  /// The swatch, pressed in: the next palette.
  void cycle() {
    hold = TwMetrics.userHold;
    nextPalette();
    felt |= 2;
  }

  void touchDown(double x, double y) {
    _down = true;
    _panning = false;
    _downAt = elapsed;
    _startX = x;
    _startY = y;
  }

  /// A pan after 4 pt paints a trail of flips.
  void touchMove(double x, double y, {required bool reduced}) {
    if (!_down) return;
    if (!_panning) {
      final tx = x - _startX, ty = y - _startY;
      if (math.sqrt(tx * tx + ty * ty) < 4) return;
      _panning = true;
      hold = TwMetrics.userHold;
      _lastX = _startX;
      _lastY = _startY;
      _lastTile = tileAt(_lastX, _lastY);
      _flip(_lastTile, reduced: reduced);
      felt |= 1;
    }
    hold = TwMetrics.userHold;
    // Walk from the last point in half-tile steps, so a fast stroke leaves no gaps.
    final dx = x - _lastX, dy = y - _lastY;
    final steps = math.max(
      1,
      (math.sqrt(dx * dx + dy * dy) / (side * .5)).ceil(),
    );
    for (var k = 1; k <= steps; k++) {
      final i = tileAt(_lastX + dx * k / steps, _lastY + dy * k / steps);
      if (i != _lastTile) {
        _lastTile = i;
        _flip(i, reduced: reduced);
      }
    }
    _lastX = x;
    _lastY = y;
  }

  /// A touch lifted within 0.5 s that never went 10 pt is a tap: a ring wave from where it landed.
  /// [held] is how long the finger was down (the engine's clock may be stopped under reduced motion).
  void touchUp(double x, double y, double held) {
    if (!_down) return;
    final wasPan = _panning;
    _down = false;
    _panning = false;
    _lastTile = -1;
    final tx = x - _startX, ty = y - _startY;
    if (wasPan || held > .5 || math.sqrt(tx * tx + ty * ty) >= 10) return;
    hold = TwMetrics.userHold;
    _sendWave(x, y);
    felt |= 1;
  }

  void touchCancel() {
    _down = false;
    _panning = false;
    _lastTile = -1;
  }

  double get downAt => _downAt;
}
