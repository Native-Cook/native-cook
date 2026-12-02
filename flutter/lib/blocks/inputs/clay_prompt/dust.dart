import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

typedef _M = ClayPromptMotion;

/// Swift's `ClayPromptDust`: six reusable slots of 256 particles, integrated on the CPU. A word's dust
/// flies from the word to its token; a ring swirls round the blob while it melts and blows out when
/// the picture opens. Drawn additively with one radial stamp per colour.
class ClayPromptDust {
  static const count = 1536, _slot = 256;

  final _px = Float64List(count), _py = Float64List(count);
  final _vx = Float64List(count), _vy = Float64List(count);
  final _gx = Float64List(count), _gy = Float64List(count);
  final _life = Float64List(count), _age = Float64List(count);
  final _size = Float64List(count), _seed = Float64List(count);
  final _hue = Int8List(count), _mode = Int8List(count);
  int spawned = 0;
  bool _alive = false;

  final _xforms = Float32List(count * 4), _rects = Float32List(count * 4);
  final _colors = Int32List(count);
  final _paint = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;

  bool get alive => _alive;

  static double hash(double x, double y) {
    final v = math.sin(x * 127.1 + y * 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  void reset() {
    _life.fillRange(0, count, 0);
    spawned = 0;
    _alive = false;
  }

  void spawn(Offset from, Offset to, int kind, double time, double blobR) {
    final slot = spawned % 6;
    spawned++;
    _alive = true;
    for (var i = slot * _slot; i < (slot + 1) * _slot; i++) {
      final fi = i.toDouble();
      final r1 = hash(fi, time),
          r2 = hash(fi + 17, time * 1.3),
          r3 = hash(fi + 41, time * .7);
      final a = r1 * 6.2831853,
          dx = math.cos(a),
          dy = math.sin(a),
          sr = math.sqrt(r2);
      _life[i] = 1;
      _age[i] = 0;
      _seed[i] = r3;
      _size[i] = 1.2 + r3 * r3 * 2.6;
      if (kind >= 0) {
        _mode[i] = 0;
        _hue[i] = kind;
        _px[i] = from.dx + dx * sr * 12;
        _py[i] = from.dy + dy * sr * 12;
        _gx[i] = to.dx + dx * sr * 14;
        _gy[i] = to.dy + dy * sr * 14;
        final ex = to.dx - from.dx + .001,
            ey = to.dy - from.dy + .001,
            m = math.sqrt(ex * ex + ey * ey);
        final ax = ex / m, ay = ey / m, sx = -ay, sy = ax;
        final along = 120 + r2 * 220, side = (r1 - .5) * 520;
        _vx[i] = ax * along + sx * side;
        _vy[i] = ay * along + sy * side - 140 - r3 * 160;
      } else {
        _mode[i] = 1;
        _hue[i] = (r3 * 3.999).floor();
        final rr = blobR * (1.25 + r2 * .9) + 18;
        _px[i] = from.dx + dx * rr;
        _py[i] = from.dy + dy * rr;
        _gx[i] = from.dx;
        _gy[i] = from.dy;
        final sp = 260 + r1 * 200;
        _vx[i] = -dy * sp;
        _vy[i] = dx * sp;
      }
    }
  }

  /// One step of [dt] seconds with the scene at [g] and its wipe at [clear].
  void step(double dt, double g, double clear, double cx, double cy) {
    if (!_alive) return;
    dt = math.min(.033, math.max(0, dt));
    if (dt <= 0) return;
    final blobR = _M.look(g).blobR;
    final open = _M.smooth(.48, .62, g);
    var any = false;
    for (var i = 0; i < count; i++) {
      if (_life[i] <= 0) continue;
      final age = _age[i] += dt;
      final seed = _seed[i];
      if (_mode[i] == 0) {
        final ex = _gx[i] - _px[i], ey = _gy[i] - _py[i];
        final wx = math.sin(age * 9 + seed * 20) * 260,
            wy = math.cos(age * 7 + seed * 13) * 260;
        final pull = _M.smooth(0, .35, age) * 30;
        final damp = 2.2 + pull * .18, wander = 1 - _M.smooth(.1, .5, age);
        _vx[i] += (ex * pull - _vx[i] * damp + wx * wander) * dt;
        _vy[i] += (ey * pull - _vy[i] * damp + wy * wander) * dt;
        final near = _M.smooth(26, 4, math.sqrt(ex * ex + ey * ey));
        _life[i] = _M.clamp01(
          _life[i] - dt * (.45 + 4 * near * _M.smooth(.25, .4, age)),
        );
      } else {
        final ox = _px[i] - cx, oy = _py[i] - cy;
        final r = math.max(math.sqrt(ox * ox + oy * oy), .001),
            dx = ox / r,
            dy = oy / r;
        final start = math.max(blobR, 24) * (1.35 + .5 * seed),
            end = 520 * (.6 + seed);
        final ringR = start + (end - start) * open;
        final swirl = (520 * (1 - open * .7)) / (1 + r / 140),
            hold = (ringR - r) * (8 + open * 10);
        _vx[i] += (-dy * swirl + dx * hold - _vx[i] * 2.4) * dt;
        _vy[i] += (dx * swirl + dy * hold - _vy[i] * 2.4) * dt;
        _life[i] = _M.clamp01(_life[i] - dt * (.35 + 1.4 * open));
      }
      _px[i] += _vx[i] * dt;
      _py[i] += _vy[i] * dt;
      _life[i] *= 1 - clear;
      if (_life[i] > 0) any = true;
    }
    _alive = any;
  }

  void draw(Canvas canvas, ui.Image atlas) {
    if (!_alive) return;
    var n = 0;
    for (var i = 0; i < count; i++) {
      final life = _life[i];
      if (life <= .004) continue;
      final r = _size[i] * (.55 + .45 * life) * 4;
      final k = r / 32;
      final j = n * 4;
      _xforms[j] = k;
      _xforms[j + 1] = 0;
      _xforms[j + 2] = _px[i] - r;
      _xforms[j + 3] = _py[i] - r;
      _rects[j] = _hue[i] * 64.0;
      _rects[j + 1] = 0;
      _rects[j + 2] = _hue[i] * 64.0 + 64;
      _rects[j + 3] = 64;
      final a = (life * 255).round();
      _colors[n] = a << 24 | a << 16 | a << 8 | a;
      n++;
    }
    if (n == 0) return;
    canvas.drawRawAtlas(
      atlas,
      Float32List.sublistView(_xforms, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_colors, 0, n),
      BlendMode.modulate,
      null,
      _paint,
    );
  }

  /// The four stamps (ginger, blue, yellow, green), 64 px each, side by side: the reference fragment's two
  /// exponential lobes, premultiplied, as radial gradients.
  static ui.Image makeAtlas() {
    const colors = [
      (1.0, .63, .35),
      (.44, .64, 1.0),
      (1.0, .85, .42),
      (.45, .85, .51),
    ];
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const steps = 48;
    for (var h = 0; h < 4; h++) {
      final (cr, cg, cb) = colors[h];
      final cols = <Color>[], stops = <double>[];
      for (var s = 0; s <= steps; s++) {
        final f = s / steps, u = f * 4, r2 = u * u;
        final core = math.exp(-r2 * 1.6), glow = math.exp(-r2 * .22) * .32;
        final m = core * .65, sum = core + glow;
        final r = (cr + (1 - cr) * m) * sum,
            g = (cg + (1 - cg) * m) * sum,
            b = (cb + (1 - cb) * m) * sum;
        final a = math.min(1.0, math.max(r, math.max(g, b)));
        cols.add(
          a <= 0
              ? const Color(0x00000000)
              : Color.from(
                  alpha: a,
                  red: math.min(1, r / a),
                  green: math.min(1, g / a),
                  blue: math.min(1, b / a),
                ),
        );
        stops.add(f);
      }
      final c = Offset(h * 64 + 32, 32);
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(h * 64.0, 0, 64, 64))
        ..drawRect(
          Rect.fromLTWH(h * 64.0, 0, 64, 64),
          Paint()..shader = ui.Gradient.radial(c, 32, cols, stops),
        )
        ..restore();
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(256, 64);
    picture.dispose();
    return image;
  }
}
