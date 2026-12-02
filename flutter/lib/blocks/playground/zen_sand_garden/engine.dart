import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import 'motion.dart';

typedef _M = ZsgMetrics;

Color _grey(double v) {
  final c = (v.clamp(0.0, 1.0) * 255).round();
  return Color(0xFF000000 | c << 16 | c << 8 | c);
}

/// The sand's shape: a grey image, 2 px per pt. Each frame's rake strips, rings and sweep are drawn
/// over the last image into one picture (the stones clipped out) and turned into the next image:
/// the map is only ever drawn into, as the Swift bitmap is.
class ZsgHeightMap {
  ZsgHeightMap(this.size)
    : pw = math.max(1, (size.width * _M.heightScale).ceil()),
      ph = math.max(1, (size.height * _M.heightScale).ceil()) {
    // Everything but the stones, slightly grown: sand is never drawn under a stone.
    _clip.addRect(Rect.fromLTWH(-10, -10, size.width + 20, size.height + 20));
    for (final s in _M.stones) {
      final c = s.centre(size);
      for (var i = 0; i <= 72; i++) {
        final th = i / 72 * math.pi * 2;
        final r = s.radius(th) + .5;
        final x = c.dx + math.cos(th) * r, y = c.dy + math.sin(th) * r;
        if (i == 0) {
          _clip.moveTo(x, y);
        } else {
          _clip.lineTo(x, y);
        }
      }
      _clip.close();
    }
    // Level, streaked sand to start with.
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_M.heightScale);
    canvas.drawRect(
      Rect.fromLTWH(-2, -2, size.width + 4, size.height + 4),
      _across,
    );
    final picture = recorder.endRecording();
    image = picture.toImageSync(pw, ph);
    picture.dispose();
  }

  final Size size;
  final int pw, ph;
  late ui.Image image;
  final _clip = Path()..fillType = PathFillType.evenOdd;
  final _retired = <ui.Image>[];
  ui.PictureRecorder? _recorder;
  Canvas? _canvas;
  final _vertices = <ui.Vertices>[];

  static final Paint _across = Paint()..shader = _streaks(true);
  static final Paint _down = Paint()..shader = _streaks(false);
  static final Paint _stampPaint = Paint()..isAntiAlias = false;
  static final Paint _fill = Paint();
  static final Paint _base = Paint()..filterQuality = FilterQuality.none;

  /// Faint broom stripes, one period of 14 stops repeating, running along the sweep.
  static Shader _streaks(bool across) {
    final n = _M.streaks.length;
    final colors = [
      for (var i = 0; i <= n; i++)
        _grey(_M.base + (_M.streaks[i % n] - .5) * _M.streakDepth),
    ];
    final stops = [for (var i = 0; i <= n; i++) i / n];
    return ui.Gradient.linear(
      Offset.zero,
      across
          ? const Offset(_M.streakPeriod, 0)
          : const Offset(0, _M.streakPeriod),
      colors,
      stops,
      TileMode.repeated,
    );
  }

  static final _pileColors = [
    _grey(_M.base),
    _grey(_M.base + _M.groove * .35),
    _grey(_M.base + _M.groove * 1.1),
    _grey(.98),
    _grey(_M.base + _M.groove * .4),
  ];
  static const _pileStops = <double>[0, .45, .76, .9, 1];

  // The rake's profile colours (both cross-sections) and the strip's triangles.
  static const _n = _M.profileSteps + 1;
  static final Int32List _profileColors = () {
    final colors = Int32List(_n * 2);
    for (var i = 0; i < _n; i++) {
      final c = _grey(
        _M.profile(-_M.rakeHalf + 2 * _M.rakeHalf * i / _M.profileSteps),
      ).toARGB32();
      colors[i] = c;
      colors[_n + i] = c;
    }
    return colors;
  }();
  static final Uint16List _strip = () {
    final strip = Uint16List(_M.profileSteps * 6);
    for (var i = 0; i < _M.profileSteps; i++) {
      final o = i * 6;
      strip[o] = i;
      strip[o + 1] = i + 1;
      strip[o + 2] = _n + i;
      strip[o + 3] = i + 1;
      strip[o + 4] = _n + i + 1;
      strip[o + 5] = _n + i;
    }
    return strip;
  }();
  final _positions = Float32List(_n * 4);
  final _ringColors = List<Color>.filled(
    _M.ringStops + 1,
    const Color(0xFF808080),
  );
  static final _ringStops = [
    for (var i = 0; i <= _M.ringStops; i++) i / _M.ringStops,
  ];

  /// Whether something was drawn since the last [commit].
  bool get dirty => _canvas != null;

  /// The canvas of this frame's drawing, in points, the stones clipped out; the last image first.
  Canvas get _draw {
    final existing = _canvas;
    if (existing != null) return existing;
    final recorder = _recorder = ui.PictureRecorder();
    final canvas = _canvas = Canvas(recorder);
    canvas
      ..drawImage(image, Offset.zero, _base)
      ..save()
      ..scale(_M.heightScale)
      ..clipPath(_clip, doAntiAlias: false);
    return canvas;
  }

  /// Turns what was drawn into the next image. The image it replaces is disposed two commits later
  /// (a frame may still be on its way to the screen with it).
  void commit() {
    final recorder = _recorder;
    if (recorder == null) return;
    _canvas!.restore();
    final picture = recorder.endRecording();
    _recorder = null;
    _canvas = null;
    for (final v in _vertices) {
      v.dispose();
    }
    _vertices.clear();
    _retired.add(image);
    image = picture.toImageSync(pw, ph);
    picture.dispose();
    while (_retired.length > 2) {
      _retired.removeAt(0).dispose();
    }
  }

  void dispose() {
    commit();
    for (final i in _retired) {
      i.dispose();
    }
    _retired.clear();
    image.dispose();
  }

  /// Fills the strip between two cross-sections (centre and unit normal) with the rake's profile.
  void stamp(Offset c0, Offset n0, Offset c1, Offset n1) {
    for (var i = 0; i < _n; i++) {
      final u = -_M.rakeHalf + 2 * _M.rakeHalf * i / _M.profileSteps;
      _positions[i * 2] = c0.dx + n0.dx * u;
      _positions[i * 2 + 1] = c0.dy + n0.dy * u;
      _positions[(_n + i) * 2] = c1.dx + n1.dx * u;
      _positions[(_n + i) * 2 + 1] = c1.dy + n1.dy * u;
    }
    final v = ui.Vertices.raw(
      VertexMode.triangles,
      _positions,
      colors: _profileColors,
      indices: _strip,
    );
    _vertices.add(v);
    _draw.drawVertices(v, BlendMode.dst, _stampPaint);
  }

  /// The rings round a stone, out to [front] pt from its centre, as a radial gradient of 73 stops.
  void ripple(ZsgStone s, double front) {
    final inner = s.reach + 3;
    if (front <= inner) return;
    for (var i = 0; i <= _M.ringStops; i++) {
      final r = i / _M.ringStops * front;
      var v = _M.base + _M.groove * .25;
      if (r >= inner) {
        // Rings start on a ridge, so the sand rises gently from the stone's collar.
        v =
            _M.base +
            _M.groove * math.cos(2 * math.pi * (r - inner) / _M.tineGap);
        // The leading edge is a berm of pushed sand.
        final lead = _M.clamp01(
          (r - (front - _M.tineGap * .6)) / (_M.tineGap * .6),
        );
        v += (_M.base + _M.groove * 1.15 - v) * lead;
      }
      _ringColors[i] = _grey(v);
    }
    final c = s.centre(size);
    _fill
      ..isAntiAlias = true
      ..shader = ui.Gradient.radial(c, front, _ringColors, _ringStops);
    _draw.drawCircle(c, front, _fill);
    _fill.shader = null;
  }

  /// One frame of the sweep: level, streaked sand behind the bank, the bank itself at [front] pt
  /// along the sweep's direction (1 down, 2 up, 3 right, 4 left).
  void sweep(int dir, double front) {
    final w = size.width, h = size.height;
    final vertical = dir <= 2;
    final extent = vertical ? h : w;
    final back = front - _M.pile;
    final forward = dir == 1 || dir == 3;
    final a = forward ? back : extent - back;
    final b = forward ? front : extent - front;
    final canvas = _draw;
    _fill.isAntiAlias = false;
    if (vertical) {
      final top = math.min(a, b);
      if (dir == 1) {
        canvas.drawRect(Rect.fromLTWH(0, -2, w, math.max(0, a + 2)), _across);
      } else {
        canvas.drawRect(
          Rect.fromLTWH(0, a, w, math.max(0, h + 2 - a)),
          _across,
        );
      }
      _fill.shader = ui.Gradient.linear(
        Offset(0, a),
        Offset(0, b),
        _pileColors,
        _pileStops,
      );
      canvas.drawRect(Rect.fromLTWH(0, top, w, _M.pile), _fill);
    } else {
      final left = math.min(a, b);
      if (dir == 3) {
        canvas.drawRect(Rect.fromLTWH(-2, 0, math.max(0, a + 2), h), _down);
      } else {
        canvas.drawRect(Rect.fromLTWH(a, 0, math.max(0, w + 2 - a), h), _down);
      }
      _fill.shader = ui.Gradient.linear(
        Offset(a, 0),
        Offset(b, 0),
        _pileColors,
        _pileStops,
      );
      canvas.drawRect(Rect.fromLTWH(left, 0, _M.pile, h), _fill);
    }
    _fill.shader = null;
  }
}

/// The garden's state, stepped once a frame like the Swift engine: the rake chasing the finger, the
/// rings, the sweep and the autoPlay script, all drawn into the height map.
class ZsgEngine {
  ZsgHeightMap? map;
  Size size = Size.zero;
  double elapsed = 0;

  // The rake: the finger (target), the head that follows it, its heading and the last section.
  bool fingerDown = false;
  Offset target = Offset.zero;
  Offset head = Offset.zero;
  double dirX = 1, dirY = 0;
  double rakeAlpha = 0;
  Offset? _lastC, _lastN;
  Offset _lastStamp = Offset.zero;
  bool _newStroke = true;

  // Ripples (start time per stone, < 0 when idle) and the sweep (direction 0 when idle).
  final ripples = <double>[-1, -1, -1];
  int sweepDir = 0;
  double _sweepFrom = 0;

  // autoPlay's clock, how long a touch still holds it, and whether its finger is down.
  double clock = 0;
  double hold = 0;
  bool autoFinger = false;

  // The touch under way.
  double? _touchStart;
  Offset _startLocation = Offset.zero;
  bool panning = false;
  bool _multi = false;
  bool _swept = false;
  bool _twoDown = false;

  /// Whether haptics fire (not in a preview replay).
  bool haptics = true;

  double get heading => math.atan2(dirY, dirX);

  /// Whether anything changes on the next step without a touch.
  bool get busy =>
      fingerDown ||
      hold > 0 ||
      sweepDir != 0 ||
      ripples.any((r) => r >= 0) ||
      rakeAlpha > .002;

  void dispose() => map?.dispose();

  /// One frame of [rawDt] seconds (clamped to 50 ms, as in Swift).
  void step(
    double rawDt,
    Size size, {
    required bool autoPlay,
    required bool reducedMotion,
  }) {
    final dt = math.min(rawDt, .05);
    if (size.width > 0 && (map == null || map!.size != size)) {
      map?.dispose();
      map = ZsgHeightMap(size);
      this.size = size;
    }
    final m = map;
    if (dt > 0 && m != null) _advance(dt, m, autoPlay, reducedMotion);
  }

  void _advance(
    double dt,
    ZsgHeightMap map,
    bool autoPlay,
    bool reducedMotion,
  ) {
    final w = size.width, h = size.height;
    final now = elapsed + dt;
    elapsed = now;

    if (hold > 0) {
      if (!fingerDown || autoFinger) hold -= dt;
      if (hold <= 0) clock = 0;
    } else if (autoPlay) {
      final before = clock;
      final t = (before + dt) % _M.loop;
      clock = t;
      bool passed(double at) =>
          (before < at && t >= at) || (t < before && (at > before || at <= t));
      final f = _scriptFinger(t, w, h);
      if (f != null) {
        if (!autoFinger) {
          autoFinger = true;
          _press(f);
        } else {
          target = f;
        }
      } else if (autoFinger) {
        autoFinger = false;
        fingerDown = false;
      }
      for (var k = 0; k < _M.ringAt.length; k++) {
        if (passed(_M.ringAt[k])) _ring(k);
      }
      if (passed(_M.sweepAt)) _sweep(1);
    }

    // The head chases the finger in small steps, never entering a stone.
    final down = fingerDown;
    if (down) {
      final steps = math.max(1, (dt / _M.substep).ceil());
      final k = math.min(1.0, _M.follow * (dt / steps));
      var hx = head.dx, hy = head.dy;
      for (var i = 0; i < steps; i++) {
        hx += (target.dx - hx) * k;
        hy += (target.dy - hy) * k;
        final kept = _keepOffStones(hx, hy);
        hx = kept.dx;
        hy = kept.dy;
      }
      head = Offset(hx, hy);
      final mx = hx - _lastStamp.dx, my = hy - _lastStamp.dy;
      final moved = math.sqrt(mx * mx + my * my);
      if (moved >= _M.stampStep) {
        final ux = mx / moved, uy = my / moved;
        var dx = dirX, dy = dirY;
        final turned = _newStroke || dx * ux + dy * uy < -.2;
        if (turned) {
          dx = ux;
          dy = uy;
        } else {
          final turn = math.min(1.0, _M.turn * dt);
          dx += (ux - dx) * turn;
          dy += (uy - dy) * turn;
          final l = math.sqrt(dx * dx + dy * dy);
          final d = l == 0 ? 1.0 : l;
          dx /= d;
          dy /= d;
        }
        dirX = dx;
        dirY = dy;
        final c = head, n = Offset(-dy, dx);
        final lc = _lastC, ln = _lastN;
        if (!turned && lc != null && ln != null) map.stamp(lc, ln, c, n);
        _lastC = c;
        _lastN = n;
        _lastStamp = head;
        _newStroke = false;
      }
    }
    final fade = math.min(1.0, dt / _M.fade);
    rakeAlpha += ((down ? 1 : 0) - rakeAlpha) * fade;
    if (!down && rakeAlpha < .002) rakeAlpha = 0;

    // Rings travelling out from struck stones.
    for (var k = 0; k < _M.stones.length; k++) {
      if (ripples[k] < 0) continue;
      final p = _M.clamp01(
        (now - ripples[k]) / (reducedMotion ? .01 : _M.rippleTime),
      );
      final s = _M.stones[k];
      final inner = s.reach + 3;
      final front =
          inner + (_M.rings * _M.tineGap + _M.tineGap * .6) * _M.easeOut(p);
      map.ripple(s, front);
      if (p >= 1) ripples[k] = -1;
    }

    // The sweep: across the whole garden, then done.
    if (sweepDir != 0) {
      final p = _M.clamp01(
        (now - _sweepFrom) / (reducedMotion ? .01 : _M.sweepTime),
      );
      final extent = sweepDir <= 2 ? h : w;
      map.sweep(
        sweepDir,
        -_M.pile + (extent + _M.pile * 2 + 4) * _M.easeInOut(p),
      );
      if (p >= 1) sweepDir = 0;
    }
  }

  /// Where autoPlay's finger is at [t] s into the loop, or null while it is up.
  Offset? _scriptFinger(double t, double w, double h) {
    final spiral = (t - _M.spiralFrom) / _M.spiralTime;
    if (spiral >= 0 && spiral <= 1) {
      final e = _M.easeInOut(spiral) * .85 + spiral * .15;
      final r = _M.spiralInner + (_M.spiralOuter - _M.spiralInner) * e;
      final a = -math.pi / 2 + e * _M.spiralTurns * math.pi * 2;
      return Offset(
        _M.spiralCentre.dx * w + math.cos(a) * r,
        _M.spiralCentre.dy * h + math.sin(a) * r,
      );
    }
    for (var row = 0; row < 3; row++) {
      final start = _M.rowsFrom + row * (_M.rowTime + _M.rowPause);
      final p = (t - start) / _M.rowTime;
      if (p >= 0 && p <= 1) {
        final e = p * .7 + _M.easeInOut(p) * .3;
        final forward = row.isEven;
        final x = forward ? -50 + (w + 100) * e : w + 50 - (w + 100) * e;
        final y =
            _M.rowTop * h +
            row * _M.rowGap +
            _M.rowWave * math.sin(2 * math.pi * x / _M.rowWavelength);
        return Offset(x, y);
      }
    }
    return null;
  }

  /// Puts the head outside every stone's clearance ring, sliding it round the outline.
  Offset _keepOffStones(double x, double y) {
    for (final s in _M.stones) {
      final c = s.centre(size);
      final qx = x - c.dx, qy = y - c.dy;
      final l = math.sqrt(qx * qx + qy * qy);
      final keep =
          s.radius(math.atan2(qy, qx)) + _M.rakeHalf * _M.stoneClearance;
      if (l < keep) {
        if (l < .001) {
          x = c.dx + keep;
          y = c.dy;
        } else {
          x = c.dx + qx * keep / l;
          y = c.dy + qy * keep / l;
        }
      }
    }
    return Offset(x, y);
  }

  void _press(Offset p) {
    fingerDown = true;
    target = p;
    head = _keepOffStones(p.dx, p.dy);
    _newStroke = true;
    _lastStamp = head;
  }

  void _ring(int k) => ripples[k] = elapsed;

  void _sweep(int d) {
    sweepDir = d;
    _sweepFrom = elapsed;
  }

  void _touched() {
    hold = _M.userHold;
    if (autoFinger) {
      autoFinger = false;
      fingerDown = false;
    }
  }

  // MARK: touches

  /// One finger: a pan after 4 pt rakes; a touch lifted within 0.5 s that never went 10 pt is a tap,
  /// which rings a stone when it lands within 1.2 of its radius.
  void touchChanged(Offset start, Offset location, double time) {
    if (_touchStart == null) {
      _touchStart = time;
      _startLocation = start;
      panning = false;
      if (!_twoDown) _multi = false;
    }
    if (_multi) return;
    if (!panning) {
      if ((location - _startLocation).distance < _M.panSlop) return;
      panning = true;
      _touched();
      _press(_startLocation);
      target = location;
      if (haptics) HapticFeedback.lightImpact();
    } else {
      target = location;
    }
  }

  void touchEnded(Offset location, double time) {
    final start = _touchStart;
    final wasTap =
        !_multi &&
        !panning &&
        start != null &&
        time - start <= _M.tapTime &&
        (location - _startLocation).distance < _M.tapSlop;
    _touchStart = null;
    panning = false;
    fingerDown = false;
    _multi = false;
    if (!wasTap) return;
    for (var k = 0; k < _M.stones.length; k++) {
      if (_M.stones[k].distance(location, size) < 1.2) {
        _touched();
        _ring(k);
        if (haptics) HapticFeedback.mediumImpact();
        return;
      }
    }
  }

  /// Two fingers: the rake lets go, and a swipe longer than 40 pt sweeps the sand in its direction.
  void twoFingersBegan() {
    _twoDown = true;
    _multi = true;
    _swept = false;
    _touched();
    fingerDown = false;
    panning = false;
  }

  void twoFingersMoved(Offset t) {
    if (!_multi || _swept || t.distance < _M.smoothSwipe) return;
    _swept = true;
    _sweep(t.dy.abs() >= t.dx.abs() ? (t.dy > 0 ? 1 : 2) : (t.dx > 0 ? 3 : 4));
    if (haptics) HapticFeedback.heavyImpact();
  }

  void twoFingersEnded() => _twoDown = false;
}
