import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'glyphs.dart';
import 'motion.dart';

typedef _M = ParticleWordMorphMetrics;

/// One glyph of Avenir Next Heavy at 1000 pt: advance, ink box and outline commands
/// (0 move, 1 line, 2 quad, 3 cubic, 4 close, each followed by its points).
class _Glyph {
  _Glyph(this.advance, this.ink, this.ops);
  final double advance;
  final List<double>? ink;
  final List<double> ops;

  static final _cache = <String, _Glyph>{};

  static _Glyph of(String c) => _cache.putIfAbsent(c, () {
    final data = particleWordMorphGlyphs[c] ?? particleWordMorphGlyphs[' ']!;
    final ops = <double>[];
    for (final token in data.$3.split(' ')) {
      if (token.isEmpty) continue;
      final code = switch (token[0]) {
        'M' => 0.0,
        'L' => 1.0,
        'Q' => 2.0,
        'C' => 3.0,
        _ => 4.0,
      };
      ops.add(code);
      if (code < 4) {
        ops.addAll(token.substring(1).split(',').map(double.parse));
      }
    }
    return _Glyph(data.$1, data.$2, ops);
  });
}

/// The particles' places inside each word, as Swift's `ParticleWordMorphSampler`.
abstract final class ParticleWordMorphSampler {
  static List<_Glyph> _glyphs(String word) => [
    for (final rune in word.runes) _Glyph.of(String.fromCharCode(rune)),
  ];

  /// `word`'s outline set from the origin on a baseline at y = 0, glyph by glyph at their advances.
  static Path outline(String word, double size) {
    final path = Path();
    final k = size / 1000;
    var pen = 0.0;
    for (final g in _glyphs(word)) {
      final o = g.ops;
      var i = 0;
      while (i < o.length) {
        final code = o[i++];
        if (code == 0) {
          path.moveTo(pen + o[i] * k, o[i + 1] * k);
          i += 2;
        } else if (code == 1) {
          path.lineTo(pen + o[i] * k, o[i + 1] * k);
          i += 2;
        } else if (code == 2) {
          path.quadraticBezierTo(
            pen + o[i] * k,
            o[i + 1] * k,
            pen + o[i + 2] * k,
            o[i + 3] * k,
          );
          i += 4;
        } else if (code == 3) {
          path.cubicTo(
            pen + o[i] * k,
            o[i + 1] * k,
            pen + o[i + 2] * k,
            o[i + 3] * k,
            pen + o[i + 4] * k,
            o[i + 5] * k,
          );
          i += 6;
        } else {
          path.close();
        }
      }
      pen += g.advance * k;
    }
    return path;
  }

  /// The ink box of `word` at `size`, or null when it has no ink.
  static Rect? inkBox(String word, double size) {
    final k = size / 1000;
    var pen = 0.0;
    Rect? box;
    for (final g in _glyphs(word)) {
      final ink = g.ink;
      if (ink != null) {
        final r = Rect.fromLTRB(
          pen + ink[0] * k,
          ink[1] * k,
          pen + ink[2] * k,
          ink[3] * k,
        );
        box = box == null ? r : box.expandToInclude(r);
      }
      pen += g.advance * k;
    }
    return box;
  }

  /// The width of `word`'s ink as Skia measures it: each glyph's outline rounded out to whole
  /// points plus one on every side, joined across the word.
  static double measure(String word, double size) {
    final k = size / 1000;
    var pen = 0.0;
    var left = double.infinity;
    var right = -double.infinity;
    for (final g in _glyphs(word)) {
      final ink = g.ink;
      if (ink != null) {
        left = math.min(left, pen + (ink[0] * k).floorToDouble() - 1);
        right = math.max(right, pen + (ink[2] * k).ceilToDouble() + 1);
      }
      pen += g.advance * k;
    }
    return right > left ? right - left : 0;
  }

  /// Points filling `word`'s glyphs, `count` of them, centred at (cx, cy), sorted left to right so
  /// particle i lands at about the same place in every word's reading order.
  static (Float64List, Float64List) sample(
    String word,
    double size,
    double cx,
    double cy,
    int seed,
  ) {
    const n = _M.count;
    final xs = Float64List(n);
    final ys = Float64List(n);
    if (word.isEmpty || !size.isFinite || size <= 0) {
      xs.fillRange(0, n, cx);
      ys.fillRange(0, n, cy);
      return (xs, ys);
    }
    final path = outline(word, size);
    final box = inkBox(word, size) ?? Rect.zero;
    final dx = cx - (box.left + box.width / 2);
    final dy = cy - (box.top + box.height / 2);
    final rand = ParticleWordMorphRandom(seed);
    final inside = <(double, double)>[];
    var y = box.top;
    while (y <= box.top + box.height) {
      var x = box.left;
      while (x <= box.left + box.width) {
        final jx = x + (rand.next() - .5) * _M.sampleStep * .8;
        final jy = y + (rand.next() - .5) * _M.sampleStep * .8;
        if (path.contains(Offset(jx, jy))) inside.add((jx + dx, jy + dy));
        x += _M.sampleStep;
      }
      y += _M.sampleStep;
    }
    // Shuffle, then take `count` (repeating with a nudge if a word is small).
    for (var i = inside.length - 1; i > 0; i--) {
      final j = (rand.next() * (i + 1)).floor();
      final t = inside[i];
      inside[i] = inside[j];
      inside[j] = t;
    }
    if (inside.isEmpty) inside.add((cx, cy));
    final px = Float64List(n);
    final py = Float64List(n);
    for (var k = 0; k < n; k++) {
      final (x, y) = inside[k % inside.length];
      if (k >= inside.length) {
        final nx = (rand.next() - .5) * 1.6;
        final ny = (rand.next() - .5) * 1.6;
        px[k] = x + nx;
        py[k] = y + ny;
      } else {
        px[k] = x;
        py[k] = y;
      }
    }
    final order = List<int>.generate(n, (i) => i)
      ..sort((a, b) {
        final ka = px[a] + py[a] * .18;
        final kb = px[b] + py[b] * .18;
        return ka != kb ? ka.compareTo(kb) : a.compareTo(b);
      });
    for (var i = 0; i < n; i++) {
      xs[i] = px[order[i]];
      ys[i] = py[order[i]];
    }
    return (xs, ys);
  }

  static final _targets = <String, List<(Float64List, Float64List)>>{};

  /// Every word's targets on a screen of `size`, sampled once and kept.
  static List<(Float64List, Float64List)> targets(
    Size size,
    List<String> words,
  ) {
    final key = '${size.width}x${size.height}:${words.join('\u0001')}';
    return _targets.putIfAbsent(key, () {
      var widest = 1.0;
      for (final w in words) {
        widest = math.max(widest, measure(w, 100));
      }
      final fontSize = math.max(
        12.0,
        math.min(
          _M.wordMax,
          100 * math.max(40.0, size.width - _M.wordMargin * 2) / widest,
        ),
      );
      return [
        for (var k = 0; k < words.length; k++)
          sample(
            words[k],
            fontSize,
            size.width / 2,
            size.height * _M.wordAt,
            17 + k * 101,
          ),
      ];
    });
  }
}

/// The particles, stepped once a frame like the RN frame callback, and the finger that pushes them.
/// Ported line by line from Swift's `ParticleWordMorphEngine`; the clock of the loop also wraps the
/// engine's own time, so the shimmer and the field repeat with the loop.
class ParticleWordMorphEngine {
  ParticleWordMorphEngine() {
    final rand = ParticleWordMorphRandom(7);
    for (var i = 0; i < _M.count; i++) {
      delay[i] =
          (i / _M.count + (rand.next() - .5) * .18).clamp(0.0, 1.0) * _M.spread;
      scale[i] = _M.spriteScale * (.55 + rand.next() * .75);
      phase[i] = rand.next() * math.pi * 2;
      turn[i] = rand.next() < .5 ? -1 : 1;
    }
  }

  static const n = _M.count;
  final delay = Float64List(n);
  final scale = Float64List(n);
  final phase = Float64List(n);
  final turn = Float64List(n);

  List<(Float64List, Float64List)> _targets = const [];
  String? _targetsKey;
  final _fromX = Float64List(n);
  final _fromY = Float64List(n);
  int _word = 0;
  double _start = -10;
  final _ox = Float64List(n);
  final _oy = Float64List(n);
  final _vx = Float64List(n);
  final _vy = Float64List(n);
  final px = Float64List(n);
  final py = Float64List(n);

  double _elapsed = 0;
  double _clock = 0;
  bool _looping = false;
  double _hold = 0;
  bool? _configuredAuto;
  double _fingerX = 0;
  double _fingerY = 0;
  double _fingerOn = 0;
  double _fingerTarget = 0;
  int _colorFrom = 0;
  int _colorTo = 0;
  double _colorStart = -10;
  int shown = 0;
  Size _size = Size.zero;
  double mark = 0;
  double _markSpeed = 0;
  bool reducedMotion = false;
  double rowY = 0;
  List<double> labelX = const [];
  List<double> labelW = const [];
  double _labelsWidth = -1;
  List<String> words = _M.words;
  List<(int, int)> palettes = _M.palettes;

  /// Set when a tap starts a word; the widget fires its callback and the haptic.
  int? tapped;

  bool get ready => _targets.isNotEmpty;

  /// True while something on screen moves (the shimmer never rests unless motion is reduced).
  bool get moving {
    if (!reducedMotion) return true;
    return _elapsed - _start < _M.spread + _M.travel + .1 || _hold > 0;
  }

  /// The colours of this moment: the gradient's two ends (the glow is the second).
  (Color, Color) get colors {
    final shift = ((_elapsed - _colorStart) / _M.colorTime).clamp(0.0, 1.0);
    final a = palettes[_colorFrom % palettes.length];
    final b = palettes[_colorTo % palettes.length];
    return (_M.mixColor(a.$1, b.$1, shift), _M.mixColor(a.$2, b.$2, shift));
  }

  /// Size, insets, words and labels for this frame; a new size puts every particle on the first word.
  void configure({
    required Size size,
    required double bottomInset,
    required List<String> words,
    required List<(int, int)> palettes,
    required List<double> labelWidths,
    required bool autoPlay,
  }) {
    this.words = words.isEmpty ? _M.words : words;
    this.palettes = palettes.isEmpty ? _M.palettes : palettes;
    _size = size;
    final key = '${size.width}x${size.height}:${this.words.join('\u0001')}';
    if (_targetsKey != key) {
      _targetsKey = key;
      _targets = ParticleWordMorphSampler.targets(size, this.words);
      _word = 0;
      _fromX.setAll(0, _targets.first.$1);
      _fromY.setAll(0, _targets.first.$2);
      px.setAll(0, _fromX);
      py.setAll(0, _fromY);
      _start = -10;
      _ox.fillRange(0, n, 0);
      _oy.fillRange(0, n, 0);
      _vx.fillRange(0, n, 0);
      _vy.fillRange(0, n, 0);
      shown = 0;
      _colorFrom = 0;
      _colorTo = 0;
      mark = 0;
      _markSpeed = 0;
    }
    rowY = size.height - (bottomInset.isFinite ? bottomInset : 0) - _M.rowAbove;
    if (!identical(labelW, labelWidths) || _labelsWidth != size.width) {
      _labelsWidth = size.width;
      labelW = labelWidths;
      final total =
          labelW.fold(0.0, (a, b) => a + b) +
          _M.labelGap * math.max(0, labelW.length - 1);
      var x = (size.width - total) / 2;
      final xs = <double>[];
      for (final w in labelW) {
        xs.add(x);
        x += w + _M.labelGap;
      }
      labelX = xs;
    }
    final auto = autoPlay && !reducedMotion;
    if (_configuredAuto != auto) {
      _configuredAuto = auto;
      _looping = auto;
      _clock = 0;
      _hold = 0;
    }
  }

  /// Starts every particle towards word `next` from wherever it is now.
  void _morph(int next) {
    if (!ready || next < 0 || next >= _targets.length) return;
    for (var i = 0; i < n; i++) {
      _fromX[i] = px[i] - _ox[i];
      _fromY[i] = py[i] - _oy[i];
    }
    _word = next;
    _start = _elapsed;
    _colorFrom = _colorTo;
    _colorTo = next;
    _colorStart = _elapsed;
    shown = next;
  }

  static bool _passed(double before, double now, double at) =>
      (before < at && now >= at) ||
      (now < before && (at > before || at <= now));

  void advance(double dt) {
    if (!ready || dt <= 0) return;
    var now = _elapsed + dt;
    _elapsed = now;
    final count = _targets.length;

    var ghost = false;
    if (_hold > 0) {
      _hold -= dt;
      // The loop picks up from the word on screen, so it never jumps.
      if (_hold <= 0) _clock = shown * _M.wordEvery;
    } else if (_looping) {
      final before = _clock;
      var t = (before + dt) % _M.loop;
      if (t > _M.loop - 1e-9) t = 0;
      _clock = t;
      if (t < before) {
        // The loop came round: the engine's own clock comes round with it.
        _elapsed -= _M.loop;
        _start -= _M.loop;
        _colorStart -= _M.loop;
        now = _elapsed;
      }
      for (var k = 0; k < count; k++) {
        if (_passed(before, t, _M.firstMorph + k * _M.wordEvery))
          _morph((k + 1) % count);
      }
      if (t >= _M.ghostFrom && t <= _M.ghostFrom + _M.ghostTime) {
        // The ghost finger's path across the third word: left to right, a little uphill, eased.
        final p = _M.ease((t - _M.ghostFrom) / _M.ghostTime);
        _fingerX = _size.width * (.1 + .8 * p);
        _fingerY =
            _size.height *
            (_M.wordAt + .05 - .08 * p + .03 * math.sin(p * math.pi * 2));
        ghost = true;
      }
    }
    // The indicator's mark follows the word on screen (one semi-implicit spring step).
    final goal = shown.toDouble();
    if (reducedMotion) {
      mark = goal;
      _markSpeed = 0;
    } else {
      final speed =
          _markSpeed +
          (_M.markStiffness * (goal - mark) - _M.markDamping * _markSpeed) * dt;
      final m = mark + speed * dt;
      mark = m.isFinite ? m : goal;
      _markSpeed = speed.isFinite ? speed : 0;
    }

    final want = ghost ? 1.0 : _fingerTarget;
    final on =
        _fingerOn + (want - _fingerOn) * (dt / _M.fingerEase).clamp(0.0, 1.0);
    _fingerOn = reducedMotion ? 0 : on;

    final fx = _fingerX;
    final fy = _fingerY;
    final push = _fingerOn;
    final to = _word < _targets.length ? _targets[_word] : _targets[0];
    final tx0 = to.$1;
    final ty0 = to.$2;
    final since = now - _start;
    final s1 = now * 1.7;
    final s2 = now * 1.3;
    final f1 = now * .5;
    final f2 = now * .4;
    for (var i = 0; i < n; i++) {
      final tx = tx0[i];
      final ty = ty0[i];
      var bx = tx;
      var by = ty;
      final p = ((since - delay[i]) / _M.travel).clamp(0.0, 1.0);
      if (p < 1) {
        final sx = _fromX[i];
        final sy = _fromY[i];
        if (reducedMotion) {
          bx = p < .5 ? sx : tx;
          by = p < .5 ? sy : ty;
        } else {
          final e = _M.easeInOut.transform(p);
          bx = sx + (tx - sx) * e;
          by = sy + (ty - sy) * e;
          // Bow off the straight line along a direction from a slowly turning field.
          final angle =
              math.sin(bx * .009 + f1) * 2.2 +
              math.cos(by * .011 - f2) * 2.2 +
              phase[i] * .35;
          final bow =
              math.sin(math.pi * e) *
              _M.swirl *
              turn[i] *
              (.6 + .4 * math.sin(phase[i] * 3));
          bx += math.cos(angle) * bow;
          by += math.sin(angle) * bow;
        }
      }
      if (!reducedMotion) {
        bx += math.sin(s1 + phase[i]) * _M.shimmer;
        by += math.cos(s2 + phase[i] * 1.3) * _M.shimmer;
      }

      // The finger's push, and the spring that returns each particle.
      var ax = -_M.stiffness * _ox[i] - _M.damping * _vx[i];
      var ay = -_M.stiffness * _oy[i] - _M.damping * _vy[i];
      if (push > .01) {
        final ddx = bx + _ox[i] - fx;
        final ddy = by + _oy[i] - fy;
        final d = math.sqrt(ddx * ddx + ddy * ddy) + .001;
        if (d < _M.reach) {
          final k = (1 - d / _M.reach) * (1 - d / _M.reach) * _M.push * push;
          ax += ddx / d * k;
          ay += ddy / d * k;
        }
      }
      _vx[i] += ax * dt;
      _vy[i] += ay * dt;
      _ox[i] += _vx[i] * dt;
      _oy[i] += _vy[i] * dt;
      px[i] = bx + _ox[i];
      py[i] = by + _oy[i];
    }
  }

  // Touch tracking for the tap that forms the next word.
  double? _touchStart;
  Offset _touchOrigin = Offset.zero;
  double _touchTravel = 0;

  /// A finger down or moving at `at` (seconds of the pointer's clock).
  void touchChanged(Offset location, double at, {bool down = false}) {
    if (down || _touchStart == null) {
      _touchStart = at;
      _touchOrigin = location;
      _touchTravel = 0;
    }
    _touchTravel = math.max(_touchTravel, (location - _touchOrigin).distance);
    _hold = _M.userHold;
    _fingerX = location.dx;
    _fingerY = location.dy;
    _fingerTarget = 1;
  }

  /// The touch is over, ended or cancelled: the finger stops pushing.
  void touchCancelled() {
    _fingerTarget = 0;
    _touchStart = null;
  }

  void touchEnded(Offset location, double at) {
    _fingerTarget = 0;
    final began = _touchStart ?? at;
    _touchStart = null;
    _touchTravel = math.max(_touchTravel, (location - _touchOrigin).distance);
    // A short touch that stayed put is a tap: the next word starts to form.
    if (at - began > .3 || _touchTravel > 12 || !ready) return;
    _hold = _M.userHold;
    var next = (shown + 1) % _targets.length;
    // A tap on the indicator picks that word.
    final x = location.dx;
    final y = location.dy;
    if ((y - rowY).abs() < 22) {
      final m = math.min(
        _targets.length,
        math.min(labelX.length, labelW.length),
      );
      for (var k = 0; k < m; k++) {
        if (labelW[k] > 0 &&
            x > labelX[k] - _M.labelGap / 2 &&
            x < labelX[k] + labelW[k] + _M.labelGap / 2) {
          if (k == shown) return;
          next = k;
          break;
        }
      }
    }
    _morph(next);
    tapped = next;
  }
}
