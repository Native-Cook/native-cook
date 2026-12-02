import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'motion.dart';

/// The smoke under the cloche: the Metal compute kernel's puffs, stepped on the CPU (as the Kotlin
/// port does: 512 puffs whose sprite carries the opacity of the source's 3,072).
class ScrvSmoke {
  static const count = 512;
  static const _stride = 8; // x, y, vx, vy, alpha, size, seed, age

  final _p = Float64List(count * _stride);
  final _transforms = Float32List(count * 4);
  final _colors = Int32List(count);
  ScrvLayout? _layout;

  /// The puffs' state, copied from [other] (a warm start for the live block).
  void copyFrom(ScrvSmoke other) {
    _p.setAll(0, other._p);
    _layout = other._layout;
  }

  void step(ScrvLayout l, ScrvFrame f) {
    final respawn = _layout != l || f.mode == 3;
    _layout = l;
    final dt = math.min(f.dt, 1 / 30);
    final r = l.radius, cx = l.cx, cy = l.cy;
    final rr = math.max(r, 1.0);
    final p = _p;
    for (var i = 0; i < count; i++) {
      final o = i * _stride;
      if (respawn || p[o + 6] == 0) {
        // Sample evenly across the reference's original id range.
        final id = i * 3072 / count;
        final a = _hash(id + 1) * math.pi * 2;
        final radius = math.sqrt(_hash(id + 2)) * r * .88;
        p[o] = cx + math.cos(a) * radius;
        p[o + 1] = cy + math.sin(a) * radius;
        p[o + 2] = 0;
        p[o + 3] = 0;
        p[o + 4] = 0;
        p[o + 5] = 14 + 16 * _hash(id + 3);
        p[o + 6] = .001 + _hash(id + 4);
        p[o + 7] = 0;
      }
      p[o + 7] += dt;
      final x = p[o], y = p[o + 1];
      var vx = p[o + 2], vy = p[o + 3];
      final rx = x - cx, ry = y - cy;
      final t = f.time * .25 + p[o + 6] * 3;
      final px = x * .012, py = y * .012;
      final qx = px + t * .6, qy = py - t * .4;
      final mx = px * 2.1 - t * .9 + 17, my = py * 2.1 + t * .7 + 17;
      final flowX =
          ((_noise(qx, qy + .5) - _noise(qx, qy - .5)) +
                  .5 * (_noise(mx, my + .5) - _noise(mx, my - .5))) *
              26 -
          ry / rr * 14;
      final flowY =
          (-(_noise(qx + .5, qy) - _noise(qx - .5, qy)) -
                  .5 * (_noise(mx + .5, my) - _noise(mx - .5, my))) *
              26 +
          rx / rr * 14;
      final follow = math.min(1.0, dt * 2.5);
      vx += (flowX - vx) * follow;
      vy += (flowY - vy) * follow;
      final rl = math.sqrt(rx * rx + ry * ry);
      if (f.mode != 1) {
        if (rl > r * .9) {
          final force = (rl - r * .9) * 12 * dt * 10 / math.max(rl, 1.0);
          vx -= rx * force;
          vy -= ry * force;
        }
        p[o + 4] = math.min(1.0, p[o + 4] + dt / .9);
      } else {
        final rl1 = math.max(rl, 1.0);
        final force =
            (40 + 200 * f.lift) * _smooth(.45, 1, rl1 / r) * dt * 3 / rl1;
        vx += rx * force;
        vy += ry * force;
        p[o + 5] += dt * (6 + 12 * f.lift);
        p[o + 4] = math.max(
          0.0,
          p[o + 4] -
              dt *
                  ((.14 + .22 * f.lift) * (.6 + .8 * p[o + 6]) +
                      2.2 * _smooth(r, 1.35 * r, rl1)),
        );
      }
      if (f.down) {
        final dx = x - f.fx, dy = y - f.fy;
        final distance = math.sqrt(dx * dx + dy * dy);
        if (distance < 60) {
          final k = 1 - distance / 60;
          final drag = .6 * k * k * dt * 8 / math.max(dt, .004);
          final d1 = math.max(distance, 1.0);
          vx += f.dx * drag - dy / d1 * 60 * k;
          vy += f.dy * drag + dx / d1 * 60 * k;
        }
      }
      p[o] = x + vx * dt;
      p[o + 1] = y + vy * dt;
      p[o + 2] = vx;
      p[o + 3] = vy;
    }
  }

  /// One `drawRawAtlas` of the soft [sprite] (96 px), each puff tinted only in alpha.
  void draw(ui.Canvas canvas, ui.Image sprite, ui.Paint paint) {
    var n = 0;
    final p = _p;
    final half = sprite.width / 2;
    for (var i = 0; i < count; i++) {
      final o = i * _stride;
      final alpha = p[o + 4];
      if (alpha <= .002) continue;
      final size = p[o + 5];
      final s = size / half;
      _transforms[n * 4] = s;
      _transforms[n * 4 + 1] = 0;
      _transforms[n * 4 + 2] = p[o] - size;
      _transforms[n * 4 + 3] = p[o + 1] - size;
      _colors[n] = ((alpha * 255).round().clamp(0, 255) << 24) | 0xFFFFFF;
      n++;
    }
    if (n == 0) return;
    canvas.drawRawAtlas(
      sprite,
      Float32List.sublistView(_transforms, 0, n * 4),
      _rects(sprite, n),
      Int32List.sublistView(_colors, 0, n),
      ui.BlendMode.modulate,
      null,
      paint,
    );
  }

  Float32List? _rectList;
  Float32List _rects(ui.Image sprite, int n) {
    var list = _rectList;
    if (list == null) {
      list = Float32List(count * 4);
      for (var i = 0; i < count; i++) {
        list[i * 4 + 2] = sprite.width.toDouble();
        list[i * 4 + 3] = sprite.height.toDouble();
      }
      _rectList = list;
    }
    return Float32List.sublistView(list, 0, n * 4);
  }

  static double _fract(double n) => n - n.floorToDouble();
  static double _hash(double n) => _fract(math.sin(n * 91.3458) * 47453.5453);
  static double _hash2(double x, double y) =>
      _fract(math.sin(x * 127.1 + y * 311.7) * 43758.5453);
  static double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static double _noise(double x, double y) {
    final ix = x.floorToDouble(), iy = y.floorToDouble();
    final fx = x - ix, fy = y - iy;
    final u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
    final a = _hash2(ix, iy) * (1 - u) + _hash2(ix + 1, iy) * u;
    final b = _hash2(ix, iy + 1) * (1 - u) + _hash2(ix + 1, iy + 1) * u;
    return a * (1 - v) + b * v;
  }

  /// The sprite: 96 × 96, the reference's soft puff (`exp(-r² 3.2)` with a soft edge), carrying
  /// 3,072 / 512 of its opacity, in the smoke's colour.
  static Future<ui.Image> sprite() {
    const n = 96;
    final pixels = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final u = (x + .5) / 48 - 1, v = (y + .5) / 48 - 1;
        final r2 = u * u + v * v;
        final a =
            (math.exp(-r2 * 3.2) *
                    (1 - _smooth(.8, 1, r2)) *
                    .05 *
                    3072 /
                    count)
                .clamp(0.0, 1.0);
        final i = (y * n + x) * 4;
        pixels[i] = (249 * a).round();
        pixels[i + 1] = (247 * a).round();
        pixels[i + 2] = (243 * a).round();
        pixels[i + 3] = (255 * a).round();
      }
    }
    return _decode(pixels, n);
  }

  static Future<ui.Image> _decode(Uint8List pixels, int n) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      n,
      n,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }
}
