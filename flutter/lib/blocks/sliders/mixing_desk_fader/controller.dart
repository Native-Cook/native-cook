import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

typedef _M = MixerMotion;

/// One value's motion: held, a timed ease (with a delay), or a spring with a starting velocity.
class _Track {
  _Track.held(this.to)
    : kind = 0,
      from = to,
      t0 = 0,
      dur = 0,
      bezier = false,
      v0 = 0;
  _Track.ease({
    required this.from,
    required this.to,
    required this.t0,
    required this.dur,
    required this.bezier,
  }) : kind = 1,
       v0 = 0;
  _Track.spring({
    required this.to,
    required double x0,
    required this.v0,
    required this.t0,
  }) : kind = 2,
       from = x0,
       dur = 0,
       bezier = false;

  final int kind;
  final double from, to, t0, dur, v0;
  final bool bezier;

  // stiffness 240, damping 26, mass 1
  static const z = 13.0;
  static final w = math.sqrt(240.0 - 13.0 * 13.0);

  double at(double now) {
    switch (kind) {
      case 0:
        return to;
      case 1:
        if (now <= t0) return from;
        if (now >= t0 + dur) return to;
        final x = (now - t0) / dur;
        final k = bezier
            ? MixerController.easeInOut(x)
            : (x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2);
        return from + (to - from) * k;
      default:
        final s = math.max(0.0, now - t0);
        if (s > 3) return to;
        return to +
            math.exp(-z * s) *
                (from * math.cos(w * s) +
                    (v0 + z * from) / w * math.sin(w * s));
    }
  }

  /// Whether it still changes after [now].
  bool movesAfter(double now) => switch (kind) {
    0 => false,
    1 => now < t0 + dur,
    _ => now - t0 <= 3,
  };
}

/// The block's one source of truth (MixingDeskFaderController.swift): the film's clock and what a
/// finger set. [frame] fills the public fields for one moment; the desk, the sheet and the film's
/// fingers all read them, so they never disagree.
///
/// Modes: the film (auto), a finger's mix (manual), and the way home 2 s after the last touch
/// (Intro is recalled, the camera's lean eases to 0, and 1.5 s later the film restarts at t = 0).
class MixerController {
  MixerController({required bool autoPlay, required this.reduced})
    : film = autoPlay && !reduced,
      _mode = autoPlay && !reduced ? _Mode.auto : _Mode.manual,
      _preset = reduced ? _M.reducedPreset : 0 {
    final p = _M.presets[reduced ? _M.reducedPreset : 0];
    for (var i = 0; i < _M.poseN; i++) {
      _tracks[i] = _Track.held(p[i]);
    }
    _thumb = _Track.held(_preset.toDouble());
  }

  /// cubic-bezier(0.65, 0, 0.35, 1).
  static double easeInOut(double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    double f(double a, double b, double s) =>
        3 * a * s * (1 - s) * (1 - s) + 3 * b * s * s * (1 - s) + s * s * s;
    var lo = 0.0, hi = 1.0, s = x;
    for (var i = 0; i < 24; i++) {
      final v = f(.65, .35, s);
      if ((v - x).abs() < 1e-6) break;
      if (v < x) {
        lo = s;
      } else {
        hi = s;
      }
      s = (lo + hi) / 2;
    }
    return f(0, 1, s);
  }

  static const _idle = 2.0;
  static const _returnTime = 1.5;
  static const _stall = .1;
  static const _frameTime = 1 / 60;

  /// A finger finds a fader within this distance (pt) of its track, and a mute button within muteReach.
  static const faderReach = 34.0;
  static const muteReach = 30.0;
  static const _flick = .08;
  static const _snapCatch = _M.snapZone * 1.3;

  final bool film;
  final bool reduced;
  _Mode _mode;
  bool _ready = false;
  double? _start;
  double? _lastNow;
  double _lastTouch = 0, _returnAt = 0;
  bool _dragging = false;

  final _tracks = List<_Track>.filled(_M.poseN, _Track.held(0));
  _Track _lean = _Track.held(0);
  _Track _thumb = _Track.held(0);
  int _preset;
  double _sigBase = 0, _sigT0 = 0;

  int _grab = -1;
  double _grabFrom = 0;
  Offset _axis = const Offset(0, 1);
  bool _inDetent = false;

  // MARK: the frame (filled by [frame])

  final pose = List<double>.filled(_M.poseN, 0);
  double lean = 0;
  double signal = 0;

  /// The film's (or the sheet's own) time, for the REC light and the film's fingers.
  double t = 0;
  int preset = 0;
  bool filming = false;

  /// The segmented control's thumb, 0..2.
  double thumb = 0;

  /// The model is drawn: the film may start.
  void markReady() => _ready = true;
  bool get ready => _ready;

  /// Whether anything but the meters still moves (the meters always do unless reduced).
  bool get filmMode => _mode == _Mode.auto;

  /// The film frozen at loop time [time] (a preview), without touching the live state.
  void preview(double time) {
    _M.filmPose(time, pose);
    lean = _M.leanAt(time);
    signal = time;
    t = time;
    preset = _M.filmPreset(time);
    thumb = _M.filmThumb(time);
    filming = true;
  }

  void frame(double now) {
    if (reduced) {
      // the Interview mix (or the finger's), meters standing still
      for (var i = 0; i < _M.poseN; i++) {
        pose[i] = _tracks[i].at(now);
      }
      lean = 0;
      signal = _M.stillT;
      t = 0;
      preset = _preset;
      thumb = _preset.toDouble();
      filming = false;
      return;
    }
    // a frame that arrives late is a stall: the film picks up where it was instead of skipping
    final last = _lastNow;
    if (last != null &&
        now - last > _stall &&
        _mode == _Mode.auto &&
        _start != null) {
      _start = _start! + now - last - _frameTime;
    }
    _lastNow = math.max(_lastNow ?? now, now);

    if (_mode == _Mode.auto) {
      var el = 0.0;
      if (_ready) {
        _start ??= now;
        var e = now - _start!;
        if (e >= _M.loop) {
          final n = (e / _M.loop).floorToDouble();
          _start = _start! + n * _M.loop;
          e -= n * _M.loop;
        }
        el = math.max(0, e);
      }
      preview(el);
      return;
    }
    if (_mode == _Mode.home && now - _returnAt >= _returnTime) {
      // Intro is back and the camera home: the film starts over from t = 0
      _mode = _Mode.auto;
      _start = now;
      frame(now);
      return;
    }
    if (_mode == _Mode.manual &&
        film &&
        !_dragging &&
        now - _lastTouch >= _idle) {
      // 2 s after the last touch: Intro is recalled and the camera's lean eases home
      _mode = _Mode.home;
      _returnAt = now;
      _setPreset(0, now);
      _recall(0, now);
      _lean = _Track.ease(
        from: _lean.at(now),
        to: 0,
        t0: now,
        dur: _returnTime - .1,
        bezier: true,
      );
    }
    final s = _sheetTime(now);
    for (var i = 0; i < _M.poseN; i++) {
      pose[i] = _tracks[i].at(now);
    }
    lean = _lean.at(now);
    signal = s;
    t = s;
    preset = _preset;
    thumb = _thumb.at(now);
    filming = false;
  }

  double _sheetTime(double now) {
    final s = (_sigBase + (now - _sigT0)) % _M.loop;
    return s < 0 ? s + _M.loop : s;
  }

  void _setPreset(int p, double now) {
    if (p == _preset && !_thumb.movesAfter(now)) return;
    _thumb = _ThumbTrack(_thumb.at(now), p.toDouble(), now);
    _preset = p;
  }

  /// Glide every fader, knob and mute to preset p, as a recall does.
  void _recall(int p, double now) {
    final target = _M.presets[p];
    for (var c = 0; c < _M.channels; c++) {
      for (final i in [c, 4 + c, 8 + c]) {
        final cur = _tracks[i].at(now);
        if (reduced) {
          _tracks[i] = _Track.held(target[i]);
        } else if (i >= 8) {
          _tracks[i] = _Track.ease(
            from: cur,
            to: target[i],
            t0: now + .1,
            dur: _M.muteMove,
            bezier: false,
          );
        } else {
          _tracks[i] = _Track.ease(
            from: cur,
            to: target[i],
            t0: now + c * _M.stagger,
            dur: _M.glide,
            bezier: true,
          );
        }
      }
    }
  }

  // MARK: touch

  /// A touch takes over from wherever the film (or the return) is: the desk keeps the pose it had.
  void _pause(double now) {
    if (_mode == _Mode.auto) {
      frame(now);
      for (var i = 0; i < _M.poseN; i++) {
        _tracks[i] = _Track.held(i >= 8 ? pose[i].roundToDouble() : pose[i]);
      }
      _lean = _Track.held(lean);
      _thumb = _Track.held(thumb);
      _preset = preset;
      _sigBase = t;
      _sigT0 = now;
      _start = null;
    } else if (_mode == _Mode.home) {
      _lean = _Track.held(_lean.at(now));
    }
    _mode = _Mode.manual;
    _lastTouch = now;
  }

  void choose(int p, double now) {
    _pause(now);
    if (reduced) {
      _preset = p;
      _thumb = _Track.held(p.toDouble());
    } else {
      _setPreset(p, now);
    }
    _recall(p, now);
  }

  /// A finger came down on the stage: the fader whose track is nearest, within reach (or -1).
  int pick(Offset pt, double width, double height, double now) {
    frame(now);
    final k = lean;
    var best = -1;
    var bestD = faderReach;
    for (var c = 0; c < _M.channels; c++) {
      final a = _M.capOnScreen(c, 0, k, width, height);
      final b = _M.capOnScreen(c, 1, k, width, height);
      final d = b - a;
      final l2 = d.dx * d.dx + d.dy * d.dy;
      final u = (((pt - a).dx * d.dx + (pt - a).dy * d.dy) / l2).clamp(
        -.1,
        1.1,
      );
      final dist = (a + d * u - pt).distance;
      if (dist < bestD) {
        bestD = dist;
        best = c;
        _axis = d;
      }
    }
    _grab = best;
    return best;
  }

  /// The drag became a fader's: it takes over at the value the cap shows.
  bool dragBegan(double now) {
    if (_grab < 0) return false;
    _pause(now);
    _dragging = true;
    final v = _tracks[_grab].at(now);
    _tracks[_grab] = _Track.held(v);
    _grabFrom = v;
    _inDetent = (v - _M.snapV).abs() < _M.snapZone * .5;
    return true;
  }

  /// The finger moved (pt from where it came down): true when the cap has just caught 0 dB.
  bool dragMoved(Offset tr, double now) {
    if (_grab < 0 || !_dragging) return false;
    _lastTouch = now;
    final l2 = _axis.dx * _axis.dx + _axis.dy * _axis.dy;
    final raw = _grabFrom + (tr.dx * _axis.dx + tr.dy * _axis.dy) / l2;
    final v = _M.faderFromDrag(raw);
    _tracks[_grab] = _Track.held(v);
    final caught = (v - _M.snapV).abs() < _M.snapZone * .5;
    final fresh = caught && !_inDetent;
    _inDetent = caught;
    return fresh;
  }

  /// The finger let go with this velocity (pt/s): the cap is carried a little and lands on a spring.
  (int, double)? dragEnded(Offset vel, double now) {
    final g = _grab;
    final was = _dragging;
    _dragging = false;
    _grab = -1;
    _lastTouch = now;
    if (g < 0 || !was) return null;
    final l2 = _axis.dx * _axis.dx + _axis.dy * _axis.dy;
    final v = (vel.dx * _axis.dx + vel.dy * _axis.dy) / l2;
    final cur = _tracks[g].at(now);
    var to = (cur + v * _flick).clamp(0.0, 1.0);
    if ((to - _M.snapV).abs() < _snapCatch) to = _M.snapV;
    _tracks[g] = reduced
        ? _Track.held(to)
        : _Track.spring(to: to, x0: cur - to, v0: v, t0: now);
    return (g, to);
  }

  void dragCancelled(double now) {
    _dragging = false;
    _grab = -1;
    _lastTouch = now;
  }

  /// A tap on the stage: the mute button within reach toggles (its channel and new state), or null.
  (int, bool)? tap(Offset pt, double width, double height, double now) {
    frame(now);
    final k = lean;
    var best = -1;
    var bestD = muteReach;
    for (var c = 0; c < _M.channels; c++) {
      final d = (_M.muteOnScreen(c, k, width, height) - pt).distance;
      if (d < bestD) {
        bestD = d;
        best = c;
      }
    }
    if (best < 0) return null;
    _pause(now);
    final cur = _tracks[8 + best].at(now);
    final to = cur > .5 ? 0.0 : 1.0;
    _tracks[8 + best] = reduced
        ? _Track.held(to)
        : _Track.ease(
            from: cur,
            to: to,
            t0: now,
            dur: _M.muteMove,
            bezier: false,
          );
    return (best, to == 1);
  }
}

enum _Mode { auto, manual, home }

/// The segmented control's thumb after a manual pick: the film's spring step from where it was.
class _ThumbTrack extends _Track {
  _ThumbTrack(double from, double to, double t0)
    : super.ease(from: from, to: to, t0: t0, dur: 1.5, bezier: false);

  @override
  double at(double now) => to + (from - to) * MixerMotion.thumbSpring(now - t0);
}
