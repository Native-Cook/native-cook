import 'dart:math' as math;

import 'motion.dart';
import 'physics.dart';

typedef _M = ClayMetrics;
typedef _P = ClayPhysics;

class ClaySettings {
  const ClaySettings({
    required this.autoPlay,
    required this.reducedMotion,
    required this.paletteSize,
    required this.width,
    required this.height,
    required this.top,
    required this.bottom,
  });
  final bool autoPlay, reducedMotion;
  final int paletteSize;
  final double width, height, top, bottom;
}

/// The clay's state, stepped once a frame like the RN frame callback: the autoPlay script and the
/// touches that reach it. Ported from Swift's ClayPressBlobEngine.
class ClayEngine {
  ClaySim? sim;
  double _clock = 0;
  bool _looping = false;
  double hold = 0;
  bool? _lastAuto;
  final _strokeDown = List<bool>.filled(_M.script.length, false);

  int label = 0, previousLabel = -1;
  double elapsed = 0, labelAt = -10;

  /// Haptic events the user caused on the last step (Swift's `feel`), and a recolour by the user.
  int feltEvents = 0;
  int userRecolour = -1;

  /// Not configured yet, or the script runs, or a touch is being held: the clock must run.
  bool needsFrames(ClaySettings? settings) {
    final s = sim;
    if (settings == null || s == null || _lastAuto != settings.autoPlay)
      return true;
    if (_looping || hold > 0) return true;
    if ((elapsed - labelAt) < _M.labelDelay + _M.labelIn) return true;
    return s.restless;
  }

  void step(double dtIn, ClaySettings settings) {
    if (_lastAuto != settings.autoPlay) {
      _lastAuto = settings.autoPlay;
      _looping = settings.autoPlay;
      _clock = 0;
      hold = 0;
    }
    final dt = math.min(math.max(dtIn, 0.0), 1 / 30);
    if (settings.width <= 0) return;
    var s = sim;
    if (s == null ||
        s.right != settings.width - 20 ||
        s.bottom != settings.bottom ||
        s.top != settings.top) {
      final kept = math.min(
        math.max(s?.colourTo ?? 0, 0),
        math.max(settings.paletteSize - 1, 0),
      );
      s =
          ClaySim(
              width: settings.width,
              height: settings.height,
              top: settings.top,
              bottom: settings.bottom,
              paletteSize: settings.paletteSize,
              calm: settings.reducedMotion,
            )
            ..colourFrom = kept
            ..colourTo = kept;
      sim = s;
    }
    if (dt <= 0) return;
    elapsed += dt;
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) _clock = 0;
    } else if (_looping) {
      final t = (_clock + dt) % _M.loop;
      _clock = t;
      for (var i = 0; i < _M.script.length; i++) {
        final k = _M.script[i];
        final u = (t - k.at) / k.dur;
        final m = _M.clamp01(u / k.move);
        final e = k.easeIn ? m * m : _M.easeInOut(m);
        final x = s.homeX + (k.fromX + (k.toX - k.fromX) * e) * s.r0;
        final y = s.homeY + (k.fromY + (k.toY - k.fromY) * e) * s.r0;
        if (u >= 0 && u < 1) {
          if (!_strokeDown[i]) {
            s.touchDown(
              _M.scriptID + i,
              x,
              y,
              scripted: true,
              tapColour: k.tap,
            );
            _strokeDown[i] = true;
          } else {
            s.touchMove(_M.scriptID + i, x, y);
          }
        } else if (_strokeDown[i]) {
          s.touchMove(_M.scriptID + i, x, y);
          s.touchUp(_M.scriptID + i, cancelled: false);
          _strokeDown[i] = false;
        }
      }
    }
    s.step(dt);
    if (s.events != 0) {
      if (s.events & _P.eventRecolour != 0)
        _recoloured(s.colourTo, byUser: s.eventsByUser);
      if (s.eventsByUser) feltEvents |= s.events;
      s.events = 0;
    }
  }

  void _recoloured(int index, {required bool byUser}) {
    if (index != label) {
      previousLabel = label;
      label = index;
      labelAt = elapsed;
    }
    if (byUser) userRecolour = index;
  }

  /// A real touch pauses the loop and lifts autoPlay's fingers.
  void _touched() {
    hold = _M.userHold;
    final s = sim;
    if (s == null) return;
    s.cancelScripted();
    _strokeDown.fillRange(0, _strokeDown.length, false);
  }

  void touchDown(int id, double x, double y) {
    _touched();
    sim?.touchDown(id, x, y, scripted: false, tapColour: -1);
  }

  void touchMove(int id, double x, double y) {
    final s = sim;
    if (s == null) return;
    hold = _M.userHold;
    s.touchMove(id, x, y);
  }

  void touchUp(int id, {required bool cancelled}) =>
      sim?.touchUp(id, cancelled: cancelled);
}
