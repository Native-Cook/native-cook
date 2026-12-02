import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/animation.dart';

import 'motion.dart';

typedef _M = EtchSketchSignatureMotion;

/// Layout (pt): the toy fills the space between the parcel details and the buttons.
class EtchSketchSignatureLayout {
  EtchSketchSignatureLayout(Size size, this.top, this.bottom)
    : width = size.width,
      height = size.height {
    const fx = 16.0;
    final fy = top + 124;
    final fw = math.max(200.0, size.width - 32);
    buttonsTop = size.height - bottom - 16 - 52;
    final fh = math.max(260.0, buttonsTop - 44 - fy);
    frame = Rect.fromLTWH(fx, fy, fw, fh);
    screen = Rect.fromLTWH(fx + 26, fy + 30, fw - 52, fh - 30 - 92);
    knobY = fy + fh - 46;
    knobLX = fx + 58;
    knobRX = fx + fw - 58;
    sig = _M.signature(screen);
  }

  static const knobR = 32.0;

  final double width, height, top, bottom;
  late final Rect frame, screen;
  late final double buttonsTop, knobY, knobLX, knobRX;
  late final EtchSketchSignatureSignature sig;

  Offset get toyCenter => frame.center;

  bool same(Size size, double top, double bottom) =>
      size.width == width &&
      size.height == height &&
      top == this.top &&
      bottom == this.bottom;
}

/// The loop's clock, and the finger's line (a port of the Swift model).
class EtchSketchSignatureModel {
  /// Seconds after the last touch before the loop starts again.
  static const _idleDelay = 2.0;

  /// Stylus travel per point of finger travel on a knob.
  static const _knobGain = .9;

  /// A user clear: wobble and sweep, seconds.
  static const _clearLen = 1.4;
  static const _back = Cubic(.77, 0, .175, 1);
  static const _maxPts = 3000;

  /// A light impact.
  void Function()? onHaptic;

  bool knobActive = false;
  bool? _looping;
  double _clock = 0;
  bool _user = false,
      _active = false,
      _clearing = false,
      _following = false,
      _returning = false;
  double _idle = 0, _clearT = 0, _clearDur = 1.4;
  final _pts = Float64List(_maxPts * 2);
  int _n = 0;
  final _path = Path();
  final _loopPath = Path();
  double _sx = 0,
      _sy = 0,
      _tx = 0,
      _ty = 0,
      _fromX = 0,
      _fromY = 0,
      _returnT = 0;
  double _prevKx = 0, _prevKy = 0;
  final etch = EtchSketchSignatureEtch();

  bool get resting => !_user && !_active;
  bool get user => _user;
  double get clock => _clock;

  EtchSketchSignatureEtch step(
    double raw,
    bool looping,
    EtchSketchSignatureLayout l,
  ) {
    if (_looping != looping) {
      _looping = looping;
      _clock = 0;
    }
    // A slow frame pauses the clock instead of skipping ahead.
    final dt = math.min(math.max(raw, 0.0), 1 / 30);
    final s = l.screen;
    if (_user) {
      if (_following) {
        // On the screen the stylus chases the finger, as fast as two quick hands could turn the knobs.
        final k = math.min(1.0, dt * 16);
        _scrape(_sx + (_tx - _sx) * k, _sy + (_ty - _sy) * k, l);
      }
      if (_clearing) {
        _clearT += dt;
        if (_clearT >= _clearDur) {
          _n = 0;
          _path.reset();
          _clearing = false;
          _clearT = 0;
        }
      }
      if (_returning) {
        _returnT += dt;
        final p = math.min(1.0, _returnT / .9);
        final e = _back.transform(p);
        _sx = _fromX + (l.sig.xs[0] - _fromX) * e;
        _sy = _fromY + (l.sig.ys[0] - _fromY) * e;
        if (p >= 1) {
          // Back in the loop where the screen is clear and the pen about to set off.
          _returning = false;
          _clock = _M.sweepEnd;
          _user = false;
        }
      } else if (!_active) {
        _idle += dt;
        if (_idle > _idleDelay) {
          if (_n > 0) _clearAll(.9);
          _returning = true;
          _fromX = _sx;
          _fromY = _sy;
          _returnT = 0;
        }
      }
      if (_user) {
        final c = _clearing ? math.min(1.0, _clearT / _clearDur) : 0.0;
        final sw = _M.easeInOut(_M.seg(c, .12, .85));
        etch
          ..reset()
          ..sx = _sx
          ..sy = _sy
          ..sweep = _clearing ? s.top - 30 + (s.height + 60) * sw : -1e4
          ..band = _clearing ? math.sin(math.pi * sw) : 0
          ..wobble = _clearing ? _M.shake(c * _clearLen, _clearLen) : 0
          ..signed = _n > 4 && !_clearing ? 1 : 0;
        return etch;
      }
    }
    if (looping) _clock = (_clock + dt) % _M.loop;
    _M.etchAt(_clock, l.sig, s.top, s.height, etch);
    return etch;
  }

  /// The line to draw now: the loop's signature, or the finger's own.
  Path line(EtchSketchSignatureLayout l, EtchSketchSignatureEtch e) {
    if (_user) return _path;
    _M.linePath(l.sig, e.drawn, _loopPath);
    return _loopPath;
  }

  void _add(double x, double y) {
    _pts[_n * 2] = x;
    _pts[_n * 2 + 1] = y;
    if (_n == 0) {
      _path.moveTo(x, y);
    } else {
      _path.lineTo(x, y);
    }
    _n += 1;
  }

  /// Moves the stylus, scraping a line behind it.
  void _scrape(double x, double y, EtchSketchSignatureLayout l) {
    final s = l.screen;
    final nx = math.min(s.right - 6, math.max(s.left + 6, x));
    final ny = math.min(s.bottom - 6, math.max(s.top + 6, y));
    if (math.sqrt((nx - _sx) * (nx - _sx) + (ny - _sy) * (ny - _sy)) < .8)
      return;
    final fx = _sx, fy = _sy;
    _sx = nx;
    _sy = ny;
    if (_clearing) return;
    if (_n == 0) _add(fx, fy);
    if (_n < _maxPts) _add(nx, ny);
  }

  final _tmp = EtchSketchSignatureEtch();

  /// The finger takes over: what the loop has drawn becomes the finger's own line.
  void _takeOver(EtchSketchSignatureLayout l) {
    if (_user) return;
    final e = _tmp;
    _M.etchAt(_clock, l.sig, l.screen.top, l.screen.height, e);
    _n = 0;
    _path.reset();
    if (e.sweep < -1000 && e.drawn > 0) {
      for (var k = 0; k < l.sig.run.length; k++) {
        if (l.sig.run[k] > e.drawn) break;
        _add(l.sig.xs[k], l.sig.ys[k]);
      }
      _add(e.sx, e.sy);
    }
    _sx = e.sx;
    _sy = e.sy;
    _clearing = false;
    _clearT = 0;
    _returning = false;
    _user = true;
  }

  /// Shake: the toy wobbles and the powder resettles from the top, wiping the line.
  void _clearAll(double duration) {
    if (_clearing) return;
    _clearing = true;
    _clearT = 0;
    _clearDur = duration;
  }

  void padStart(Offset p, int fingers, EtchSketchSignatureLayout l) {
    _takeOver(l);
    _active = true;
    _idle = 0;
    _tx = p.dx;
    _ty = p.dy;
    _following = fingers < 2;
  }

  void padMove(Offset p, int fingers, double moved) {
    _idle = 0;
    if (fingers > 1) {
      _following = false;
      if (moved > 24 && !_clearing) {
        _clearAll(_clearLen);
        onHaptic?.call();
      }
      return;
    }
    _tx = p.dx;
    _ty = p.dy;
  }

  void padEnd() {
    _following = false;
    _active = false;
  }

  void knobStart(EtchSketchSignatureLayout l) {
    knobActive = true;
    _prevKx = 0;
    _prevKy = 0;
    _takeOver(l);
    _active = true;
    _idle = 0;
    _following = false;
    onHaptic?.call();
  }

  void knobMove(
    Offset translation,
    bool horizontal,
    EtchSketchSignatureLayout l,
  ) {
    _idle = 0;
    final dx = translation.dx - _prevKx, dy = translation.dy - _prevKy;
    _prevKx = translation.dx;
    _prevKy = translation.dy;
    if (horizontal) {
      _scrape(_sx - dy * _knobGain + dx * .3, _sy, l);
    } else {
      _scrape(_sx, _sy + dy * _knobGain - dx * .3, l);
    }
  }

  void knobEnd() {
    knobActive = false;
    _active = false;
  }

  void clearButton(EtchSketchSignatureLayout l) {
    _takeOver(l);
    _idle = 0;
    _clearAll(_clearLen);
    onHaptic?.call();
  }
}
