import 'dart:math' as math;

import 'motion.dart';

typedef _M = KeypadThemeWaveModel;

/// Where a touch began.
enum KeypadThemeWaveGrabKind { none, strip, key, delete, other }

/// The screen's geometry (Swift `KeypadThemeWaveGeo`): everything is placed from the full size and insets.
class KeypadThemeWaveGeo {
  KeypadThemeWaveGeo(this.w, this.h, this.top, this.bottom);

  final double w, h, top, bottom;

  double get cx => w / 2;
  double get cardX => 24;
  double get cardW => w - 48;
  double get cardTop => top + 45;
  double get cardH => 352;
  double get displayY => cardTop + 52;
  double get displayRight => cx + 117;
  double get stripY => cardTop + cardH + 64;
  double get titleY => stripY + 98;
  double get buttonY => h - math.max(bottom, 16) - 41;
  double get revealMax => math.sqrt(cardW * cardW + cardH * cardH) + 24;

  double keyX(int c) => cx + (c - 2) * _M.pitch;
  double keyY(int r) => cardTop + 124 + r * _M.pitch;

  /// The card corner a change's colour comes from.
  double cornerX(int dir) => dir > 0 ? cardX + cardW : cardX;
  double get cornerY => cardTop + cardH;

  /// What a touch at (x, y) grabs; for a key, [hitRow]/[hitCol] hold which.
  KeypadThemeWaveGrabKind hit(double x, double y) {
    if ((y - stripY).abs() < 34 && x > cardX - 8 && x < cardX + cardW + 8)
      return KeypadThemeWaveGrabKind.strip;
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 5; c++) {
        if (!_M.isKey(r, c)) continue;
        final dx = x - keyX(c), dy = y - keyY(r);
        if (math.sqrt(dx * dx + dy * dy) < _M.pitch / 2) {
          hitRow = r;
          hitCol = c;
          return KeypadThemeWaveGrabKind.key;
        }
      }
    }
    final dx = x - (cx + 134), dy = y - displayY;
    if (math.sqrt(dx * dx + dy * dy) < 22)
      return KeypadThemeWaveGrabKind.delete;
    return KeypadThemeWaveGrabKind.other;
  }

  int hitRow = 0, hitCol = 0;

  /// Which swatch (in steps from the centred one) sits under x.
  int swatchOffset(double x, double scroll) {
    final base = scroll.roundToDouble();
    var best = 0;
    var bestDist = double.infinity;
    for (var k = -6; k <= 6; k++) {
      final d = k + base - scroll;
      final dist = (cx + _M.swatchX(d) - x).abs();
      if (dist < bestDist) {
        bestDist = dist;
        best = k;
      }
    }
    return best;
  }
}

/// Turns the clock and the finger into scenes (Swift `KeypadThemeWaveDriver`). Times are the block's clock.
class KeypadThemeWaveDriver {
  double? _autoStart;
  bool manual = false;
  bool dragging = false;
  double _lastTouch = -1e9;
  double? _returnAt;

  int _base = _M.home;
  final changes = <KeypadThemeWaveChange>[];

  // The strip: a spring from (anchorX, anchorV) at anchorAt towards target, or the finger.
  double _target = _M.home.toDouble();
  double _anchorAt = -1e9, _anchorX = 0, _anchorV = 0;
  double _dragFrom = 0, _dragDx = 0;
  int _detent = 0;

  final calc = KeypadThemeWaveCalc();
  final presses = List<double>.filled(20, -1e9);

  final scene = KeypadThemeWaveScene();
  final _autoChanges = <KeypadThemeWaveChange>[];

  static const idleBeforeHome = 2.0;
  static const homeDur = 1.4;

  int get applied => changes.isNotEmpty ? changes.last.to : _base;

  void reset() {
    _autoStart = null;
    manual = false;
    dragging = false;
    _returnAt = null;
    _base = _M.home;
    changes.clear();
    _target = _M.home.toDouble();
    _anchorAt = -1e9;
    _anchorX = 0;
    _anchorV = 0;
    calc.clear();
    presses.fillRange(0, 20, -1e9);
  }

  double scroll(double now, bool reduced) {
    if (dragging) return _dragFrom - _dragDx / _M.swatchPitch;
    final tau = now - _anchorAt;
    if (reduced)
      return _target + _anchorX * (1 - _M.easeInOutCubic(_M.seg(tau, 0, .2)));
    return _target + _M.spring(_anchorX, _anchorV, tau);
  }

  double _velocity(double now, bool reduced) {
    if (dragging || reduced) return 0;
    return _M.springVelocity(_anchorX, _anchorV, now - _anchorAt);
  }

  /// The frame at [now]; the returned scene is reused.
  KeypadThemeWaveScene frame(
    double now, {
    required bool auto,
    required bool reduced,
  }) {
    if (auto && manual && !dragging) {
      if (_returnAt == null && now >= _lastTouch + idleBeforeHome)
        _goHome(now, reduced);
      final r = _returnAt;
      if (r != null && now >= r + homeDur) {
        manual = false;
        _returnAt = null;
        _autoStart = now;
        _base = _M.home;
        changes.clear();
      }
    }
    if (auto && !manual) {
      final start = _autoStart ??= now;
      final t = (now - start).remainder(_M.loop);
      _M.autoScene(t, scene, _autoChanges);
      return scene;
    }
    // Changes that are complete everywhere become the base.
    while (changes.isNotEmpty && now > changes.first.at + _M.settle) {
      _base = changes.first.to;
      changes.removeAt(0);
    }
    scene
      ..now = now
      ..base = _base
      ..changes = changes
      ..scroll = scroll(now, reduced)
      ..display = calc.display
      ..presses = presses
      ..reduced = reduced;
    return scene;
  }

  /// Whether the auto loop is showing (not a finger's model).
  bool get looping => !manual;

  /// The finger takes over from autoPlay: carry on from what the loop shows now.
  void touch(double now, bool auto) {
    _lastTouch = now;
    _returnAt = null;
    if (!auto || manual) return;
    manual = true;
    final start = _autoStart ?? now;
    final cycles = ((now - start) / _M.loop).floorToDouble();
    final loopStart = start + cycles * _M.loop;
    final t = now - loopStart;
    _base = _M.home;
    // A move that has started keeps its wave, even if the wave starts a moment later.
    changes.clear();
    for (final c in _M.autoChanges) {
      if (c.at - _M.waveAfterMove <= t)
        changes.add(KeypadThemeWaveChange(c.at + loopStart, c.to, c.dir));
    }
    final a = _M.autoScroll(t);
    _target = a.$3;
    _anchorAt = now;
    _anchorX = a.$1 - a.$3;
    _anchorV = a.$2;
  }

  bool _send(int to, int dir, double now) {
    if (to == applied) return false;
    changes.add(KeypadThemeWaveChange(now, to, dir >= 0 ? 1 : -1));
    return true;
  }

  void _settle(double t, double now, bool reduced) {
    final s = scroll(now, reduced);
    final v = _velocity(now, reduced);
    _target = t;
    _anchorAt = now;
    _anchorX = s - t;
    _anchorV = v;
  }

  void beginDrag(double now, bool auto, bool reduced) {
    touch(now, auto);
    _dragFrom = scroll(now, reduced);
    _dragDx = 0;
    _detent = _dragFrom.round();
    dragging = true;
  }

  /// Follows the finger; true when a swatch crosses the centre.
  bool drag(double dx, double now) {
    _lastTouch = now;
    _dragDx = dx;
    final d = (_dragFrom - dx / _M.swatchPitch).round();
    if (d != _detent) {
      _detent = d;
      return true;
    }
    return false;
  }

  void cancelDrag(double now) {
    if (!dragging) return;
    final s = _dragFrom - _dragDx / _M.swatchPitch;
    dragging = false;
    _target = s.roundToDouble();
    _anchorAt = now;
    _anchorX = s - _target;
    _anchorV = 0;
  }

  /// Snaps to the swatch the flick lands on; true when that sends a wave.
  bool endDrag(double vx, double now, bool reduced) {
    if (!dragging) return false;
    _lastTouch = now;
    final s = _dragFrom - _dragDx / _M.swatchPitch;
    final v = (-vx / _M.swatchPitch).clamp(-40.0, 40.0);
    dragging = false;
    var t = (s + v * .2).roundToDouble();
    t = t.clamp(s.roundToDouble() - 4, s.roundToDouble() + 4);
    _target = t;
    _anchorAt = now;
    _anchorX = s - t;
    _anchorV = reduced ? 0 : v;
    final dir = t > _dragFrom ? 1 : (t < _dragFrom ? -1 : (v >= 0 ? 1 : -1));
    return _send(_M.mod(t.toInt()), dir, now);
  }

  /// Picks the swatch [by] steps from the centred one; true when that sends a wave.
  bool tapSwatch(int by, double now, bool auto, bool reduced) {
    touch(now, auto);
    final s = scroll(now, reduced);
    final t = s.roundToDouble() + by;
    _settle(t, now, reduced);
    return _send(_M.mod(t.toInt()), by >= 0 ? 1 : -1, now);
  }

  void pressDown(int r, int c, double now, bool auto) {
    touch(now, auto);
    presses[r * 5 + c] = now;
  }

  void pressKey(int r, int c, double now) {
    _lastTouch = now;
    calc.press(_M.labels[r][c]);
  }

  void backspace(double now) {
    _lastTouch = now;
    calc.backspace();
  }

  /// Clear the display and glide the strip home to Classic.
  void _goHome(double now, bool reduced) {
    _returnAt = now;
    calc.clear();
    final s = scroll(now, reduced);
    final r = s.roundToDouble();
    final k = r - _M.mod(r.toInt()) + _M.home;
    var best = k;
    for (final cand in [k - _M.count, k + _M.count]) {
      if ((cand - s).abs() < (best - s).abs()) best = cand;
    }
    _settle(best, now, reduced);
    _send(_M.home, best >= s ? 1 : -1, now);
  }
}
