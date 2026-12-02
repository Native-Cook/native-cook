import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'driver.dart';
import 'motion.dart';

// One particle world for the habitat, in two layers: behind the creatures (depth < 0) and in
// front of them (HabitatParticleWorld.kt of the Kotlin twin; the Swift build runs the same
// simulation as a Metal compute pass). 520 particles on the CPU, each live one a quad drawn with
// the mote shader.
// - Ambient motes belong to the habitat they float in: embers in fire, bubbles in water, pollen in
//   grass; the habitat front passing one morphs it into the new habitat's mote.
// - A finger stirs everything it passes, a tap sends a ring of air out, a landing kicks a gust.
// - A signature move spawns its own particles from the posed body: embers off the flame's tip,
//   spray off the cannons that lands and splashes, leaves and pollen off the bulb.
// It runs only while the block plays live; a frozen frame keeps the signature shader's analytic
// particles instead, so any moment can be drawn.

const int hscParticleAmbient = 120;
const int hscParticleCount = 520;
const int _embers = 96, _drops = 256, _leafSlots = 280;
const double _move = 1.8, _leafSpan = 9, _tau = 6.28318530718, _pi = 3.14159265;
const int _stride = 18;
const int _posX = 0,
    _posY = 1,
    _velX = 2,
    _velY = 3,
    _life = 4,
    _span = 5,
    _kind = 6,
    _look = 7,
    _prev = 8;
const int _morph = 9,
    _depth = 10,
    _seed = 11,
    _angle = 12,
    _turn = 13,
    _phase = 14,
    _ground = 15,
    _heat = 16;
const int _size = 17;

/// The screen as the particle layers need it, in points.
class HscLayout {
  HscLayout({
    required this.width,
    required this.height,
    required this.heroTop,
    required this.heroHeight,
    required this.screenHeight,
    required this.scale,
    required this.size,
    required this.left,
    required this.top,
    required this.pad,
  });

  final double width,
      height,
      heroTop,
      heroHeight,
      screenHeight,
      scale,
      size,
      left,
      top,
      pad;
}

/// Where each move leaves the posed body (source-art pixels) and where it aims.
const hscEmitters = <List<double>>[
  [452, 402, 452, 402, 0, -1, 0, -1],
  [99, 154, 409, 196, -.67, -.74, 1, -.06],
  [377, 152, 352, 215, 0, -1, 0, -1],
];

/// A point of the performer's source art on screen (the posed body), into out[at], out[at + 1].
typedef HscBodyPoint =
    void Function(double x, double y, Float64List out, int at);

class HscParticleWorld {
  final _p = Float32List(hscParticleCount * _stride);
  double _canvasW = 0,
      _dt = 0,
      _clockT = 0,
      _clockPosition = 0,
      _clockFrame = 0,
      _clockPhase = 0;
  double _stageH = 0, _stageTop = 0, _stageBottom = 0, _stageDrift = 0;
  double _touchX = 0,
      _touchY = 0,
      _touchVX = 0,
      _touchVY = 0,
      _pressContact = 0,
      _pressPet = 0,
      _pressReach = 0;
  double _tapX = 0,
      _tapY = 0,
      _tapSince = -1,
      _landX = 0,
      _landY = 0,
      _landSince = -1;
  final double _downX = 0, _downY = 1;
  double _fxLast = -1, _fxNow = -1, _fxPerformer = 0, _fxUnit = 1;
  final _emitA = Float64List(4), _emitB = Float64List(4);
  final _points = Float64List(8);
  double _tipX = 0, _tipY = 0, _tipHalf = 0, _tipFloor = 0;
  double _contact = 0, _lastFx = -1;
  int _frameNumber = 0;

  /// Every particle starts dead, so the first step spawns the ambient ones where they belong.
  void reset() {
    _p.fillRange(0, _p.length, 0);
    _contact = 0;
    _lastFx = -1;
  }

  // ---- Random (PCG), the Metal kernel's hash ----

  static int _pcg(int v) {
    final s = (v * 747796405 + 2891336453) & 0xFFFFFFFF;
    final w = (((s >> ((s >> 28) + 4)) ^ s) * 277803737) & 0xFFFFFFFF;
    return ((w >> 22) ^ w) & 0xFFFFFFFF;
  }

  static double _rand(int a, int b) =>
      _pcg((a * 1973 + _pcg(b + 17)) & 0xFFFFFFFF) / 4294967295.0;

  double _fixed(int slot, int k) => _rand(slot + 7919, k * 104729);
  double _fresh(int i, int k) => _rand(i, k + _clockFrame.toInt() * 31);

  // ---- The front ----

  static double _seam(double y, double f, double phase, double arriving) {
    final bow = math.sin(_pi * f);
    var seam =
        1.08 -
        1.16 * f +
        bow *
            (.040 * math.sin(y * 5.5 + phase) +
                .018 * math.sin(y * 14.0 - phase * 2.0 + 1.3));
    if (arriving > 1.5) seam -= .011 * math.sin(y * 46.0 + phase).abs() * bow;
    return seam;
  }

  static double _wrap3(double x) => x - 3.0 * (x / 3.0).floorToDouble();

  double _elementAt(double x, double y) {
    final q = _wrap3(_clockPosition);
    final leaving = q.floorToDouble();
    final f = q - leaving;
    if (f < .0005) return leaving;
    final arriving = _wrap3(leaving + 1);
    return x < _seam(y / _stageH, f, _clockPhase, arriving) * _canvasW
        ? leaving
        : arriving;
  }

  double _sideDrift = 0;

  /// Which side of the front a world is on (1 shown, 0 wiped); its parallax drift into _sideDrift.
  double _worldSide(double world, double x, double y) {
    final q = _wrap3(_clockPosition);
    final leaving = q.floorToDouble();
    final f = q - leaving;
    _sideDrift = 0;
    if (f < .0005) return (world - leaving).abs() < .5 ? 1 : 0;
    final arriving = _wrap3(leaving + 1);
    final edge = x - _seam(y / _stageH, f, _clockPhase, arriving) * _canvasW;
    final side = _smooth(-1, 1, edge);
    if ((world - leaving).abs() < .5) {
      _sideDrift = -.5 * f * f * _stageDrift;
      return 1 - side;
    }
    if ((world - arriving).abs() < .5) {
      _sideDrift = (1 - f) * (1 - f) * _stageDrift;
      return side;
    }
    return 0;
  }

  static double _smooth(double a, double b, double x) {
    final t = math.max(0.0, math.min(1.0, (x - a) / (b - a)));
    return t * t * (3 - 2 * t);
  }

  // ---- Forces ----

  static double _stream(double x, double y, double t) =>
      38.0 * math.sin(x * .031 + t * .9) * math.cos(y * .027 - t * .7) +
      17.0 * math.sin(x * .067 - t * 1.3 + y * .041);

  double _curlX = 0, _curlY = 0;

  void _curl(double x, double y, double t) {
    const e = 1.5;
    _curlX = (_stream(x, y + e, t) - _stream(x, y - e, t)) / (2 * e);
    _curlY = -(_stream(x + e, y, t) - _stream(x - e, y, t)) / (2 * e);
  }

  double _stirX = 0, _stirY = 0, _stirZ = 0;

  void _stir(int i) {
    final p = _p, o = i * _stride;
    var accX = 0.0, accY = 0.0;
    final reach = _pressReach;
    final dx = p[o + _posX] - _touchX, dy = p[o + _posY] - _touchY;
    final r2 = dx * dx + dy * dy;
    final near = math.exp(-r2 / (reach * reach)) * _pressContact;
    final dist = math.sqrt(r2) + .001;
    final awayX = dx / dist, awayY = dy / dist;
    accX += (_touchVX - p[o + _velX]) * near * 7;
    accY += (_touchVY - p[o + _velY]) * near * 7;
    final speed = math.min(
      math.sqrt(_touchVX * _touchVX + _touchVY * _touchVY),
      900.0,
    );
    accX += -awayY * speed * near * 1.6 + awayX * 260 * near;
    accY += awayX * speed * near * 1.6 + awayY * 260 * near;
    final held = _pressPet * math.exp(-r2 / (reach * reach * 4));
    final orbit = _smooth(0, reach, dist);
    accX += (-awayY * 70 - awayX * 50 * orbit) * held;
    accY += (awayX * 70 - awayY * 50 * orbit) * held;
    if (_tapSince >= 0 && _tapSince < .6) {
      final ddx = p[o + _posX] - _tapX, ddy = p[o + _posY] - _tapY;
      final l = math.sqrt(ddx * ddx + ddy * ddy) + .001;
      final x = (l - _tapSince * 520) / 26;
      final ring = math.exp(-x * x) * (1 - _tapSince / .6);
      accX += ddx / l * 2400 * ring;
      accY += ddy / l * 2400 * ring;
    }
    if (_landSince >= 0 && _landSince < .5) {
      final ddx = p[o + _posX] - _landX, ddy = p[o + _posY] - _landY;
      final l = math.sqrt(ddx * ddx + ddy * ddy) + .001;
      final x = (l - _landSince * 380) / 30;
      final ring =
          math.exp(-x * x) * (1 - _landSince / .5) * math.exp(-ddy.abs() / 60);
      accX += ddx / l * 1500 * ring;
      accY += (ddy / l - .6) * 1500 * ring;
    }
    _stirX = accX;
    _stirY = accY;
    _stirZ = near + held * .5;
  }

  // ---- Ambient motes ----

  void _spawnAmbient(int i) {
    final p = _p, o = i * _stride;
    final px = _fresh(i, 1) * _canvasW;
    var py = _stageTop + (_stageBottom - _stageTop) * _fresh(i, 2);
    final element = _elementAt(px, py);
    if (element < .5) {
      py = _stageBottom - _fresh(i, 3) * (_stageBottom - _stageTop) * .35;
    } else if (element < 1.5) {
      py = _stageBottom - _fresh(i, 3) * (_stageBottom - _stageTop) * .3;
    }
    p[o + _posX] = px;
    p[o + _posY] = py;
    p[o + _velX] = 0;
    p[o + _velY] = element < .5 ? -40 : 0;
    p[o + _life] = 0;
    p[o + _span] = element < .5
        ? 1.3 + 1.6 * _fresh(i, 4)
        : element < 1.5
        ? 3.0 + 3.0 * _fresh(i, 4)
        : 4.0 + 4.0 * _fresh(i, 4);
    p[o + _kind] = 0;
    p[o + _look] = element;
    p[o + _prev] = element;
    p[o + _morph] = 1;
    p[o + _depth] = _fresh(i, 5) * 2 - 1;
    p[o + _seed] = _fresh(i, 6);
    p[o + _angle] = 0;
    p[o + _turn] = 0;
    p[o + _phase] = _fresh(i, 7) * _tau;
    p[o + _ground] = 0;
    p[o + _heat] = 0;
    p[o + _size] = 0;
  }

  void _ambientStep(int i) {
    final p = _p, o = i * _stride;
    final out =
        p[o + _posX] < -30 ||
        p[o + _posX] > _canvasW + 30 ||
        p[o + _posY] < _stageTop - 90 ||
        p[o + _posY] > _stageBottom + 30;
    if (p[o + _span] <= 0 || p[o + _life] > p[o + _span] || out) {
      _spawnAmbient(i);
      return;
    }
    final element = _elementAt(p[o + _posX], p[o + _posY]);
    if ((element - p[o + _look]).abs() > .5) {
      p[o + _prev] = p[o + _morph] < .5 ? p[o + _prev] : p[o + _look];
      p[o + _look] = element;
      p[o + _morph] = 0;
      p[o + _span] = math.max(
        p[o + _span],
        p[o + _life] + (element < .5 ? 1.6 : 3.0),
      );
    }
    p[o + _morph] = math.min(1.0, p[o + _morph] + _dt / .45);
    final upX = -_downX, upY = -_downY, t = _clockT;
    var accX = 0.0, accY = 0.0, drag = 0.0;
    for (var k = 0; k < 2; k++) {
      final e = k == 1 ? p[o + _look] : p[o + _prev];
      final w = k == 1 ? p[o + _morph] : 1 - p[o + _morph];
      if (e < .5) {
        _curl(p[o + _posX], p[o + _posY], t);
        accX += (upX * 120 + _curlX * 2.2) * w;
        accY += (upY * 120 + _curlY * 2.2) * w;
        drag += 1.4 * w;
      } else if (e < 1.5) {
        accX += (upX * 95 + math.sin(t * 4.5 + p[o + _seed] * 20) * 38) * w;
        accY += upY * 95 * w;
        drag += 2.4 * w;
      } else {
        _curl(p[o + _posX], p[o + _posY], t * .6);
        accX += (34 + upX * 6 + _curlX * .8) * w;
        accY +=
            (math.sin(t * 1.7 + p[o + _seed] * 9) * 14 +
                upY * 6 +
                _curlY * .8) *
            w;
        drag += 1.7 * w;
      }
    }
    _stir(i);
    final depth = .7 + .3 * (p[o + _depth] * .5 + .5);
    p[o + _velX] += (accX + _stirX) * _dt * depth;
    p[o + _velY] += (accY + _stirY) * _dt * depth;
    final damp = math.exp(-drag * _dt);
    p[o + _velX] *= damp;
    p[o + _velY] *= damp;
    p[o + _posX] += p[o + _velX] * _dt;
    p[o + _posY] += p[o + _velY] * _dt;
    p[o + _heat] = math.max(0.0, p[o + _heat] - _dt * 1.8) + _stirZ * _dt * 6;
    p[o + _life] += _dt;
  }

  // ---- A move's particles ----

  double _birthAt = 0, _birthWorld = 0;

  void _birth(int s) {
    if (s < _embers) {
      _birthAt = (.12 + .52 * _fixed(s, 1)) * _move;
      _birthWorld = 0;
    } else if (s < _drops) {
      _birthAt = (.15 + .40 * _fixed(s, 1)) * _move + .012 + .09 * _fixed(s, 2);
      _birthWorld = 1;
    } else if (s < _leafSlots) {
      _birthAt = .56 + .022 * (s - _drops) + .02 * _fixed(s, 1);
      _birthWorld = 2;
    } else {
      _birthAt = (.36 + .30 * _fixed(s, 1)) * _move;
      _birthWorld = 2;
    }
  }

  void _spawnSignature(int i, int s, double world) {
    final p = _p, o = i * _stride, u = _fxUnit;
    p[o + _life] = 0;
    p[o + _look] = world;
    p[o + _prev] = world;
    p[o + _morph] = 1;
    p[o + _seed] = _fixed(s, 3);
    p[o + _angle] = 0;
    p[o + _turn] = 0;
    p[o + _phase] = _fixed(s, 4) * _tau;
    p[o + _ground] = 0;
    p[o + _heat] = 0;
    p[o + _depth] = _fixed(s, 5) * 2 - 1;
    if (s < _embers) {
      p[o + _kind] = 1;
      p[o + _posX] = _tipX + (_fixed(s, 6) - .5) * _tipHalf;
      p[o + _posY] = _tipY;
      p[o + _velX] = (_fixed(s, 7) - .62) * 95 * u;
      p[o + _velY] = -(110 + 150 * _fixed(s, 8)) * u;
      p[o + _span] = .5 + .4 * _fixed(s, 9);
      p[o + _size] = (1.1 + 1.5 * _fixed(s, 10)) * u;
      p[o + _depth] = p[o + _depth].abs();
    } else if (s < _drops) {
      p[o + _kind] = 2;
      final emit = (s & 1) == 1 ? _emitB : _emitA;
      final len = math.sqrt(emit[2] * emit[2] + emit[3] * emit[3]);
      final aimX = emit[2] / len, aimY = emit[3] / len;
      final speed = 640 * u;
      final shed = .012 + .09 * _fixed(s, 2);
      final g = 1500 * u;
      final jetX = aimX * speed, jetY = aimY * speed + g * shed;
      final spread = (_fixed(s, 6) - .5) * 1.2;
      final cs = math.cos(spread), sn = math.sin(spread);
      p[o + _posX] = emit[0] + aimX * speed * shed;
      p[o + _posY] = emit[1] + aimY * speed * shed + .5 * g * shed * shed;
      final keep = .06 + .34 * _fixed(s, 7);
      p[o + _velX] = (jetX * cs - jetY * sn) * keep;
      p[o + _velY] = (jetX * sn + jetY * cs) * keep;
      p[o + _span] = 3;
      p[o + _size] = (1.8 + 2.4 * _fixed(s, 8)) * u;
    } else if (s < _leafSlots) {
      p[o + _kind] = 4;
      final k = (s - _drops).toDouble();
      final launch =
          -1.5708 + ((k + .5) / 24 - .5) * 2.6 + (_fixed(s, 6) - .5) * .24;
      p[o + _posX] = _emitA[0];
      p[o + _posY] = _emitA[1];
      final speed = (220 + 90 * _fixed(s, 7)) * u;
      p[o + _velX] = math.cos(launch) * speed;
      p[o + _velY] = math.sin(launch) * speed;
      p[o + _span] = _leafSpan;
      p[o + _size] = u;
      p[o + _angle] = _fixed(s, 8) * _tau;
      p[o + _turn] = (_fixed(s, 9) - .5) * 24;
    } else {
      p[o + _kind] = 5;
      final angle = -1.5708 + (_fixed(s, 6) - .5) * 2.5;
      p[o + _posX] = _emitA[0];
      p[o + _posY] = _emitA[1];
      final speed = (120 + 220 * _fixed(s, 7)) * u;
      p[o + _velX] = math.cos(angle) * speed;
      p[o + _velY] = math.sin(angle) * speed;
      p[o + _span] = 1.45;
      p[o + _size] = (1.3 + 1.8 * _fixed(s, 8)) * u;
    }
  }

  double _floorAt(int o) {
    final depth = _p[o + _depth];
    return _tipFloor +
        (depth >= 0 ? 3 + 18 * depth : -(4 + 14 * depth.abs())) * _fxUnit;
  }

  void _signatureStep(int i) {
    final p = _p, o = i * _stride, s = i - hscParticleAmbient;
    _birth(s);
    if ((_fxPerformer - _birthWorld).abs() < .5 &&
        _fxLast < _birthAt &&
        _birthAt <= _fxNow) {
      _spawnSignature(i, s, _birthWorld);
      return;
    }
    if (p[o + _span] <= 0 || p[o + _life] > p[o + _span]) {
      p[o + _span] = 0;
      return;
    }
    final u = _fxUnit;
    _stir(i);
    final stX = _stirX, stY = _stirY, stZ = _stirZ;
    p[o + _life] += _dt;
    final kind = p[o + _kind];
    if (kind < 1.5) {
      _curl(p[o + _posX], p[o + _posY], _clockT);
      p[o + _velX] += (-_downX * 120 * u + _curlX * 1.5 + stX) * _dt;
      p[o + _velY] += (-_downY * 120 * u + _curlY * 1.5 + stY) * _dt;
      final damp = math.exp(-.6 * _dt);
      p[o + _velX] *= damp;
      p[o + _velY] *= damp;
      p[o + _posX] += p[o + _velX] * _dt;
      p[o + _posY] += p[o + _velY] * _dt;
      p[o + _heat] = stZ;
    } else if (kind < 2.5) {
      p[o + _velX] += (_downX * 1500 * u + stX * .6) * _dt;
      p[o + _velY] += (_downY * 1500 * u + stY * .6) * _dt;
      p[o + _posX] += p[o + _velX] * _dt;
      p[o + _posY] += p[o + _velY] * _dt;
      final floorY = _floorAt(o);
      if (p[o + _posY] >= floorY) {
        p[o + _posY] = floorY;
        p[o + _kind] = 3;
        p[o + _life] = 0;
        p[o + _span] = .34;
        p[o + _velX] = 0;
        p[o + _velY] = 0;
      }
      if (p[o + _posX] < -40 || p[o + _posX] > _canvasW + 40) p[o + _span] = 0;
    } else if (kind < 3.5) {
      // A splash ring spreads on the floor and fades.
    } else if (kind < 4.5) {
      final floorY = _floorAt(o);
      if (p[o + _ground] > 0) {
        p[o + _ground] += _dt;
        if (stZ > .35) {
          p[o + _ground] = 0;
          final kickX = _touchVX * .35, kickY = _touchVY * .35 - 160 * u;
          final scale = math.min(
            1.0,
            420 * u / math.max(math.sqrt(kickX * kickX + kickY * kickY), 1.0),
          );
          p[o + _velX] = kickX * scale;
          p[o + _velY] = kickY * scale;
          p[o + _life] = .21;
        }
        if (p[o + _ground] > 1.05) p[o + _span] = 0;
      } else {
        final drag = 2.3 + .8 * p[o + _seed];
        final fall = (210 + 70 * _fixed(s, 11)) * u;
        final goalX = _downX * fall + (14 + 14 * _fixed(s, 12)) * u;
        final goalY = _downY * fall;
        p[o + _velX] += ((goalX - p[o + _velX]) * drag + stX) * _dt;
        p[o + _velY] += ((goalY - p[o + _velY]) * drag + stY) * _dt;
        p[o + _posX] += p[o + _velX] * _dt;
        p[o + _posY] += p[o + _velY] * _dt;
        p[o + _turn] *= math.exp(-drag * _dt);
        p[o + _angle] += p[o + _turn] * _dt;
        p[o + _phase] += _tau / (.85 + .45 * _fixed(s, 13)) * _dt;
        if (p[o + _posY] >= floorY && p[o + _life] > .2) {
          p[o + _posY] = floorY;
          p[o + _ground] = .001;
          p[o + _velX] = 0;
          p[o + _velY] = 0;
        }
      }
    } else {
      p[o + _velX] += (26 * u + stX) * _dt;
      p[o + _velY] += (10 * u + stY) * _dt;
      final damp = math.exp(-2.6 * _dt);
      p[o + _velX] *= damp;
      p[o + _velY] *= damp;
      p[o + _posX] += p[o + _velX] * _dt;
      p[o + _posY] += p[o + _velY] * _dt;
    }
  }

  // ---- One frame ----

  /// Steps the world once: [dtMs] since the last frame, [nowMs] the driver's clock. [body] places
  /// a point of the performer's art, [flameGrow] is the performer's flame swell.
  void step(
    HscDriver motion,
    HscLayout layout,
    double dtMs,
    double nowMs,
    HscBodyPoint body,
    double flameGrow,
  ) {
    final width = layout.width, unit = layout.size / 344, k = layout.size / 512;
    final heroTop = layout.heroTop, scale = layout.scale;
    final dtSeconds = math.min(dtMs, 50.0) / 1000;
    final t = motion.time, index = motion.powerIndex, fx = motion.fx.value;
    _contact +=
        ((motion.touch[4] > 0 ? 1 : 0) - _contact) *
        math.min(1.0, dtSeconds * 14);
    _frameNumber = (_frameNumber + 1) % 1000000;
    _canvasW = width;
    _dt = dtSeconds;
    _clockT = t * hscLoop;
    _clockPosition = motion.position;
    _clockFrame = _frameNumber.toDouble();
    _clockPhase = math.pi * 2 * (t % 1);
    _stageH = layout.screenHeight;
    _stageTop = heroTop - 22 * scale;
    _stageBottom = heroTop + layout.heroHeight + 8 * scale;
    _stageDrift = hscExchangeDrift * width;
    _touchX = motion.touch[0];
    _touchY = motion.touch[1] + heroTop;
    _touchVX = motion.touch[2];
    _touchVY = motion.touch[3];
    _pressContact = _contact;
    _pressPet = motion.pet.value;
    _pressReach = 70 * scale;
    _tapX = motion.tapAt[0];
    _tapY = motion.tapAt[1] + heroTop;
    _tapSince = motion.tapAt[2] > 0 ? (nowMs - motion.tapAt[2]) / 1000 : -1;
    final landing = motion.landing.value;
    _landX = width / 2;
    _landY = heroTop + layout.top + hscRigs[motion.landingIndex].feet * k;
    _landSince = landing < 1 ? landing * hscLandMs / 1000 : -1;
    _fxLast = _lastFx > fx ? -1 : _lastFx;
    _fxNow = fx;
    _fxPerformer = index.toDouble();
    _fxUnit = unit;
    _lastFx = fx;
    final e = hscEmitters[index];
    final q = _points;
    body(e[0], e[1], q, 0);
    body(e[2], e[3], q, 2);
    body(e[0] + e[4] * 24, e[1] + e[5] * 24, q, 4);
    body(e[2] + e[6] * 24, e[3] + e[7] * 24, q, 6);
    _emitA
      ..[0] = q[0]
      ..[1] = q[1]
      ..[2] = q[4] - q[0]
      ..[3] = q[5] - q[1];
    _emitB
      ..[0] = q[2]
      ..[1] = q[3]
      ..[2] = q[6] - q[2]
      ..[3] = q[7] - q[3];
    final flame = hscRigs[0].flame!;
    if (index == 0) {
      body(flame[0], flame[1] - flame[2] * (1 + 1.25 * flameGrow) * .95, q, 0);
    }
    _tipX = q[0];
    _tipY = q[1];
    _tipHalf = 15 * unit * (1 + .6 * flameGrow);
    _tipFloor = heroTop + layout.top + hscRigs[index].feet * k;
    for (var i = 0; i < hscParticleCount; i++) {
      if (i < hscParticleAmbient) {
        _ambientStep(i);
      } else {
        _signatureStep(i);
      }
    }
  }

  // ---- Drawing ----

  /// Draws one layer (0 behind the creatures, 1 in front) with the mote [shader] and [paint]
  /// (whose shader is set). Each particle's quad is built as the Metal vertex stage builds it.
  void draw(
    ui.Canvas canvas,
    int layer,
    ui.FragmentShader shader,
    ui.Paint paint,
  ) {
    final p = _p;
    // canvas, clock (floats 16..23), set once.
    shader
      ..setFloat(16, _canvasW)
      ..setFloat(17, _stageH)
      ..setFloat(18, _stageTop)
      ..setFloat(19, _stageBottom)
      ..setFloat(20, _clockPosition)
      ..setFloat(21, _clockPhase)
      ..setFloat(22, _stageDrift)
      ..setFloat(23, 0);
    for (var i = 0; i < hscParticleCount; i++) {
      final o = i * _stride;
      final span = p[o + _span];
      final back = p[o + _depth] < 0;
      if (span <= 0 || back != (layer == 0)) continue;
      final lf = p[o + _life] / span;
      final depthScale = back ? .86 : 1.0;
      var cx = p[o + _posX].toDouble(), cy = p[o + _posY].toDouble();
      var half = 1.0,
          stretch = 1.0,
          ax = 1.0,
          ay = 0.0,
          radius = 1.0,
          roll = 0.0;
      final vx = p[o + _velX], vy = p[o + _velY];
      final speed = math.sqrt(vx * vx + vy * vy);
      if (speed > 1) {
        ax = vx / speed;
        ay = vy / speed;
      }
      final kind = p[o + _kind];
      if (kind < .5) {
        radius =
            (_ambientSize(p[o + _prev], p[o + _seed]) * (1 - p[o + _morph]) +
                _ambientSize(p[o + _look], p[o + _seed]) * p[o + _morph]) *
            depthScale *
            (1 + p[o + _heat] * .4);
        final fiery =
            (p[o + _prev] < .5 ? 1 - p[o + _morph] : 0.0) +
            (p[o + _look] < .5 ? p[o + _morph] : 0.0);
        stretch = 1 + math.min(speed, 400.0) * .004 * fiery;
        half = radius * 2.4;
      } else if (kind < 1.5 || kind > 4.5) {
        radius = p[o + _size] * depthScale;
        stretch = 1 + math.min(speed, 400.0) * .003;
        half = radius * 6;
      } else if (kind < 2.5) {
        radius = p[o + _size].toDouble();
        stretch = 1 + math.min(speed, 900.0) * .0012;
        half = radius * 3;
      } else if (kind < 3.5) {
        radius = p[o + _size] * (1.6 + 4 * lf);
        ax = 1;
        ay = 0;
        half = radius * 2.2;
      } else {
        final u = _fxUnit;
        final ground = p[o + _ground];
        final rest = ground > 0
            ? 1 - math.pow(1 - math.min(1.0, ground / .26), 3)
            : 0.0;
        final flutter =
            math.pow(1 - math.exp(-2.5 * p[o + _life]), 2) * (1 - rest);
        final swing = (11 + 11 * p[o + _seed]) * u;
        cx += swing * flutter * math.sin(p[o + _phase]);
        cy += swing * .22 * flutter * math.cos(2 * p[o + _phase]);
        final level = (p[o + _angle] / _pi + .5).floorToDouble() * _pi;
        final aMix =
            p[o + _angle] +
            (level - p[o + _angle]) * math.max(flutter, rest) +
            .55 * flutter * math.cos(p[o + _phase]) +
            .14 * math.sin(rest * _tau) * (1 - rest);
        ax = math.cos(aMix);
        ay = math.sin(aMix);
        final rolling =
            (p[o + _seed] - .5) *
                18 *
                (1 - math.exp(-2.3 * p[o + _life])) /
                2.3 +
            .75 * flutter * math.sin(p[o + _phase]);
        roll =
            rolling +
            ((math.cos(rolling) > 0 ? 1.05 : _pi - 1.05) - rolling) * rest;
        radius =
            u *
            (1 + p[o + _depth] * 20 / 260) *
            (.62 + .38 * _smooth(0, .14, p[o + _life]));
        half = 22 * radius;
      }
      final side = _worldSide(p[o + _look], cx, cy);
      if (kind > .5) cx += _sideDrift;
      if (kind > .5 && side <= 0) continue;
      shader
        ..setFloat(0, kind)
        ..setFloat(1, p[o + _look])
        ..setFloat(2, p[o + _prev])
        ..setFloat(3, p[o + _morph])
        ..setFloat(4, radius)
        ..setFloat(5, lf)
        ..setFloat(6, p[o + _heat])
        ..setFloat(7, p[o + _seed])
        ..setFloat(8, roll)
        ..setFloat(9, p[o + _ground])
        ..setFloat(10, p[o + _depth])
        ..setFloat(11, stretch)
        ..setFloat(12, cx)
        ..setFloat(13, cy)
        ..setFloat(14, ax)
        ..setFloat(15, ay);
      canvas
        ..save()
        ..translate(cx, cy)
        ..rotate(math.atan2(ay, ax))
        ..scale(stretch, 1)
        ..drawRect(ui.Rect.fromLTRB(-half, -half, half, half), paint)
        ..restore();
    }
  }

  static double _ambientSize(double element, double seed) {
    if (element < .5) return 1 + 1.3 * seed;
    if (element < 1.5) return 1.8 + 3.4 * seed;
    return .85 + 1.0 * seed;
  }
}
