import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

typedef _M = PrvMotion;

/// Cues the widget turns into haptics (touch only; the loop is silent).
enum PrvCue { onset, release, part, cross, answer }

/// The Swift `ParticleRibbonVoiceDriver`: the loop plays [PrvMotion.frameAt] (a pure function of the loop
/// time) with its caption layers and the request's words; a finger hands everything to the live engine,
/// and two seconds after the last touch the live frame blends back to the loop's rest in 0.6 s.
class PrvEngine {
  PrvEngine({required bool autoPlay, required bool reduce}) {
    reset(autoPlay: autoPlay, reduce: reduce);
  }

  void Function(PrvCue cue)? onCue;

  final frame = PrvFrame();
  final cap = Float64List(_M.captionLayers);
  final ask = Float64List(_M.askLayers);
  PrvLive _live = _M.liveRest();
  final _resumeFrom = PrvFrame();
  final _rest = PrvFrame();
  bool autoPlay = false, reduce = false, playing = false;
  double loopT = 0, clock = 0, _rLevel = 0, _resume = -1;
  int mode = 0, _lastWords = 0, _lastCross = 0;

  PrvLive get live => _live;

  void reset({required bool autoPlay, required bool reduce}) {
    this.autoPlay = autoPlay;
    this.reduce = reduce;
    _live = _M.liveRest();
    playing = autoPlay && !reduce;
    loopT = 0;
    _resume = -1;
    _rLevel = 0;
    _M.captionAt(0, cap);
    _M.askAt(0, ask);
    if (reduce) {
      _M.reducedFrame(0, 0, 1, frame);
    } else {
      _M.frameAt(0, frame);
    }
    mode = 0;
    _lastWords = 0;
    _lastCross = 0;
  }

  /// Whether another frame would change the picture.
  bool get moving {
    if (!reduce)
      return true; // the sheet drifts on its own clock, as in the Swift timeline
    final l = _live;
    return l.mode != 0 ||
        l.talk > 0 ||
        (l.level - _rLevel).abs() > 1e-3 ||
        l.quiet < 1;
  }

  /// The frozen loop at time [t] (previewTime).
  void preview(double t) {
    final at = _M.wrap(t);
    _M.frameAt(at, frame);
    _M.captionAt(at, cap);
    _M.askAt(at, ask);
    clock = at;
    mode = _M.stateAt(at);
  }

  void step(double dtRaw) {
    if (dtRaw <= 0) return;
    if (playing && !reduce) {
      // the loop is a pure function of time: the raw dt, so a long frame lands where it should
      clock += dtRaw;
      loopT = _M.wrap(loopT + dtRaw);
      if (_M.loop - loopT < 1e-9) loopT = 0;
      _M.frameAt(loopT, frame);
      _M.captionAt(loopT, cap);
      _M.askAt(loopT, ask);
      mode = _M.stateAt(loopT);
      return;
    }
    final dt = math.min(dtRaw, .05);
    clock += dt;
    final tr = _resume;
    final live = _live;
    _M.liveStep(live, dt);
    final ease = 1 - math.exp(-dt / .06);
    final held = live.talk > 0 || live.mode == 1 ? 1.0 : 0.0;
    for (var i = 0; i < _M.maxWords; i++) {
      ask[i] *= 1 - ease;
    }
    ask[_M.maxWords] += (held - ask[_M.maxWords]) * ease;
    mode = live.mode;
    if (live.cross > _lastCross) onCue?.call(PrvCue.cross);
    _lastCross = live.cross;
    if (live.words == 1 && _lastWords == 0 && !playing && !reduce)
      onCue?.call(PrvCue.answer);
    _lastWords = live.words;
    if (reduce) {
      _rLevel += (live.level - _rLevel) * (1 - math.exp(-dt / .07));
      _M.reducedFrame(
        live.mode,
        _rLevel,
        .5 + .5 * math.sin(2 * math.pi * clock / 2.4),
        frame,
      );
      cap.setAll(0, live.cap);
    } else if (autoPlay &&
        live.mode == 0 &&
        live.quiet >= _M.resumeAfter &&
        live.talk == 0) {
      if (tr < 0) {
        _M.liveFrame(live, _resumeFrom);
        _resume = 0;
        frame.copyFrom(_resumeFrom);
        cap.setAll(0, live.cap);
      } else {
        final next = tr + dt / _M.resumeEase;
        if (next >= 1) {
          _resume = -1;
          loopT = 0;
          playing = true;
          _M.frameAt(0, frame);
          _M.captionAt(0, cap);
          _M.askAt(0, ask);
          mode = 0;
        } else {
          _resume = next;
          final k = _M.smooth(0, 1, next);
          _M.frameAt(0, _rest);
          _M.blendFrame(_resumeFrom, _rest, k, frame);
          _M.captionAt(0, _restCap);
          for (var i = 0; i < _M.captionLayers; i++) {
            cap[i] = live.cap[i] + (_restCap[i] - live.cap[i]) * k;
          }
        }
      }
    } else {
      if (tr >= 0) _resume = -1;
      _M.liveFrame(live, frame);
      cap.setAll(0, live.cap);
    }
  }

  final _restCap = Float64List(_M.captionLayers);

  void _takeOver() {
    _resume = -1;
    if (playing) {
      playing = false;
      _M.liveFromLoop(_live, loopT);
    }
  }

  /// A finger comes down at design point ([x], [y]) (y on the 874 pt canvas).
  void down(int id, double x, double y) {
    _takeOver();
    final c = _M.lineY(x, frame);
    final twist = _M.twistBase(x, frame);
    final result = _M.liveDown(_live, id, x, y, c, !reduce, twist);
    if (result == 1) {
      onCue?.call(PrvCue.onset);
    } else if (result == 2) {
      onCue?.call(PrvCue.part);
    }
  }

  void move(int id, double x, double y) {
    _M.liveMove(_live, id, x, y, _M.lineY(x, frame));
  }

  void up(int id) {
    if (_M.liveUp(_live, id) == 1) onCue?.call(PrvCue.release);
  }

  /// VoiceOver / TalkBack: toggles listening (no cue and no loop hand-off, as in Swift).
  void toggle() {
    playing = false;
    _resume = -1;
    if (_live.mode == 1) {
      _M.liveMode(_live, 2);
    } else {
      _live
        ..talkLevel = .6
        ..talk = 0;
      _M.liveMode(_live, 1);
    }
  }
}
