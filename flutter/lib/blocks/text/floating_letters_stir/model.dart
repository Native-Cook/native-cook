import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FloatingLettersStirMotion;

/// SF Rounded bold, the phrase's face.
TextStyle floatingLettersStirRounded(
  double size,
  Color color, [
  Paint? foreground,
]) => TextStyle(
  fontFamily: '.AppleSystemUIFontRounded',
  fontFamilyFallback: [systemFamily(size)],
  fontWeight: FontWeight.bold,
  fontSize: size,
  color: foreground == null ? color : null,
  foreground: foreground,
);

/// The phrase measured once per screen size: each glyph, where it rests, and what the scripted stir does to it.
class FloatingLettersStirLayout {
  FloatingLettersStirLayout(this.lines, double w, double h, double insetTop)
    : key = (lines.join('\n'), w, h, insetTop) {
    double advance(String ch, double size) => textPainter(
      ch,
      floatingLettersStirRounded(size, const Color(0xFF000000)),
    ).width;
    double widestLine(double size) {
      var widest = 0.0;
      for (final line in lines) {
        var x = 0.0;
        for (final ch in line.split('')) {
          x += advance(ch, size);
        }
        widest = math.max(widest, x + size * _tracking * (line.length - 1));
      }
      return widest;
    }

    var s = math.min(_maxSize, w * .245);
    var widest = widestLine(s);
    if (widest > w - _side * 2) {
      s = (s * (w - _side * 2) / widest).floorToDouble();
      widest = widestLine(s);
    }
    size = s;
    final gap = s * _lineGap;
    final block = gap * (lines.length - 1);
    final cy = math.max(insetTop + 96 + block / 2 + s * .5, h * .4);
    final first = cy - block / 2 + s * _pivotUp;
    final homes = <(double, double)>[];
    for (var l = 0; l < lines.length; l++) {
      final line = lines[l].split('');
      var total = 0.0;
      for (final ch in line) {
        total += advance(ch, s);
      }
      var x = (w - (total + s * _tracking * (line.length - 1))) / 2;
      final baseline = first + gap * l;
      for (final ch in line) {
        final adv = advance(ch, s);
        if (ch != ' ') {
          chars.add(ch);
          widths.add(adv);
          homes.add((x + adv / 2, baseline - s * _pivotUp));
        }
        x += adv + s * _tracking;
      }
    }
    this.homes = homes;
    geo = FlsGeo(
      w / 2,
      cy,
      math.min(w / 2 - 30, widest / 2 + 10),
      block / 2 + s * .46,
      w,
      h,
    );
    pushes = _M.makePushes(homes, geo);
    bottom = first + block + s * .3;
  }

  static const _maxSize = 96.0;
  static const _side = 34.0;
  static const _lineGap = 1.04;
  static const _tracking = .02;

  /// A glyph turns about the middle of its lowercase body: this far above the baseline, in em.
  static const pivotUp = .3;
  static const _pivotUp = pivotUp;

  final List<String> lines;
  final Object key;
  final chars = <String>[];
  final widths = <double>[];
  late final List<(double, double)> homes;
  late final List<FlsPush> pushes;
  late final FlsGeo geo;
  late final double size, bottom;
}

class FloatingLettersStirGlyphPose {
  double dx = 0, dy = 0, rot = 0, scale = 1, sx = 0, sy = 0;
}

/// Holds the clocks and, under a finger, the live simulation (Swift's `FloatingLettersStirModel`).
/// Times are the block clock's seconds.
class FloatingLettersStirModel {
  static const _idle = 2.0;
  static const _spawnEvery = 56.0;
  static const _tickSpeed = 900.0;
  static const _shadowRefract = 5.0;

  double _origin = 0, _loopStart = 0, _last = 0;
  bool touching = false;
  FlsSim _sim = FlsSim(0);
  final finger = FlsFinger();
  double _fingerAt = 0;
  bool _down = false;
  double _press = 0;
  double _idleFor = 0;
  final _liveRips = Float64List(_M.ripples * 4);
  int _ripIndex = 0;
  double _spawnedAt = -1e9;
  double _spawnX = 0, _spawnY = 0;
  bool _ticked = false;

  // The frame the painter draws.
  double amb = 0;
  final poses = <FloatingLettersStirGlyphPose>[];
  final rips = Float64List(_M.ripples * 4);
  final ghost = Float64List(3);
  final touch = Float64List(3);

  final _o = FlsPose();
  final _p = FlsPose();
  final _sw = Float64List(2);
  final _rp = Float64List(3);
  final _xy = Float64List(2);
  final _scripted = Float64List(_M.ripples * 4);

  void restart(double now) {
    _origin = now;
    _loopStart = now;
    _last = now;
    touching = false;
  }

  double loopTime(double now) => math.max(0.0, now - _loopStart) % _M.loop;

  /// Everything the screen draws at [now]; [preview] freezes the script at that loop time.
  void frame(
    double now,
    FloatingLettersStirLayout l, {
    required bool film,
    required bool reduced,
    double? preview,
  }) {
    final n = l.homes.length;
    while (poses.length < n) {
      poses.add(FloatingLettersStirGlyphPose());
    }
    final dt = math.min(math.max(0.0, now - _last), .05);
    _last = now;
    // A finger that rests sends no updates: its last velocity must not keep pushing.
    if (finger.on && now - _fingerAt > .08) {
      finger.vx = 0;
      finger.vy = 0;
    }
    _press += ((finger.on ? 1 : 0) - _press) * math.min(1, dt * 14);

    if (touching && _sim.x.length == n && preview == null) {
      if (!finger.on) _idleFor += dt;
      final settle = _idleFor > _idle;
      final steps = dt > 1 / 90 ? 2 : 1;
      for (var k = 0; k < steps; k++) {
        _M.stepSim(_sim, l.homes, finger, l.geo, dt / steps, settle: settle);
      }
      // Back to the script once the letters are home and the last ring has died: t = 0 is this rest.
      if (settle &&
          _M.simEnergy(_sim) < .3 &&
          now - _spawnedAt > _M.rippleLife) {
        touching = false;
        _loopStart = now;
      }
    } else if (touching) {
      touching = false;
      _loopStart = now;
    }

    final frozen = preview == null ? null : preview % _M.loop;
    amb = frozen ?? (reduced ? 0 : math.max(0.0, now - _origin) % _M.loop);
    final t = frozen ?? loopTime(now);
    ghost.fillRange(0, 3, 0);
    if (touching) {
      rips.fillRange(0, rips.length, 0);
      for (var k = 0; k < _M.ripples; k++) {
        final age = now - _liveRips[k * 4 + 2];
        if (_liveRips[k * 4 + 3] > 0 && age < _M.rippleLife) {
          rips[k * 4] = _liveRips[k * 4];
          rips[k * 4 + 1] = _liveRips[k * 4 + 1];
          rips[k * 4 + 2] = age;
          rips[k * 4 + 3] = _liveRips[k * 4 + 3];
        }
      }
      touch
        ..[0] = finger.x
        ..[1] = finger.y
        ..[2] = _press;
    } else {
      _M.autoRipples(t, l.geo, rips, on: film);
      if (film) {
        _M.stirPos(t, l.geo, _xy);
        ghost
          ..[0] = _xy[0]
          ..[1] = _xy[1]
          ..[2] = _M.ghostAt(t);
      }
      touch.setAll(0, ghost);
    }

    for (var i = 0; i < n; i++) {
      if (touching) {
        _o.set(_sim.x[i], _sim.y[i], _sim.r[i], 1);
      } else if (film) {
        _M.autoOffset(t, i, l.pushes[i], _o);
      } else {
        _o.set(0, 0, 0, 1);
      }
      _M.swellAt(amb, i, _sw);
      _M.ripplesAt(l.homes[i].$1 + _o.dx, l.homes[i].$2 + _o.dy, rips, _rp);
      poses[i]
        ..dx = _o.dx
        ..dy = _o.dy + _sw[0] - _M.bobLift * _rp[0]
        ..rot = _o.rot + _sw[1] + _M.bobTilt * _rp[1]
        ..scale = _o.scale
        ..sx = _shadowRefract * _rp[1]
        ..sy = _shadowRefract * _rp[2];
    }
  }

  // Touch: the finger is the stir

  void _spawn(double x, double y, double strength, double now) {
    _liveRips
      ..[_ripIndex * 4] = x
      ..[_ripIndex * 4 + 1] = y
      ..[_ripIndex * 4 + 2] = now
      ..[_ripIndex * 4 + 3] = strength;
    _ripIndex = (_ripIndex + 1) % _M.ripples;
    _spawnedAt = now;
    _spawnX = x;
    _spawnY = y;
  }

  void _takeOver(
    double now,
    FloatingLettersStirLayout l, {
    required bool film,
  }) {
    if (!touching) {
      final n = l.homes.length;
      final s = FlsSim(n);
      final t = loopTime(now);
      if (film) {
        // Start from where the script has the letters, moving as they were.
        const back = 1 / 60;
        for (var i = 0; i < n; i++) {
          _M.autoOffset(t, i, l.pushes[i], _o);
          _M.autoOffset(math.max(0, t - back), i, l.pushes[i], _p);
          s.x[i] = _o.dx;
          s.y[i] = _o.dy;
          s.r[i] = _o.rot;
          s.vx[i] = (_o.dx - _p.dx) / back;
          s.vy[i] = (_o.dy - _p.dy) / back;
          s.vr[i] = (_o.rot - _p.rot) / back;
        }
      }
      _sim = s;
      // The script's rings stay on the water: re-date them on the live clock.
      _M.autoRipples(t, l.geo, _scripted, on: film);
      for (var k = 0; k < _M.ripples; k++) {
        _liveRips[k * 4] = _scripted[k * 4];
        _liveRips[k * 4 + 1] = _scripted[k * 4 + 1];
        _liveRips[k * 4 + 2] = now - _scripted[k * 4 + 2];
        _liveRips[k * 4 + 3] = _scripted[k * 4 + 3];
      }
      _ripIndex = 0;
      touching = true;
    }
    _idleFor = 0;
  }

  /// A touch sample. Returns true once per stroke, when it first passes the haptic's speed.
  bool touchAt(
    double x,
    double y,
    double vx,
    double vy,
    double now,
    FloatingLettersStirLayout l, {
    required bool film,
  }) {
    if (!_down) {
      _down = true;
      _takeOver(now, l, film: film);
      finger
        ..x = x
        ..y = y
        ..vx = 0
        ..vy = 0
        ..on = true;
      _fingerAt = now;
      _spawn(x, y, .7, now);
      _ticked = false;
      return false;
    }
    finger
      ..x = x
      ..y = y
      ..vx = vx
      ..vy = vy
      ..on = true;
    _fingerAt = now;
    _idleFor = 0;
    final speed = math.sqrt(vx * vx + vy * vy);
    final dx = x - _spawnX, dy = y - _spawnY;
    if (math.sqrt(dx * dx + dy * dy) >= _spawnEvery)
      _spawn(x, y, .45 + .55 * _M.seg(speed, 100, 1100), now);
    if (!_ticked && speed > _tickSpeed) {
      _ticked = true;
      return true;
    }
    return false;
  }

  void lift() {
    _down = false;
    finger
      ..vx = 0
      ..vy = 0
      ..on = false;
    _idleFor = 0;
  }
}
