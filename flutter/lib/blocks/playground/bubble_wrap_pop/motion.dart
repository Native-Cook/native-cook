import 'dart:math' as math;
import 'dart:ui';

import 'sheet.dart';

typedef _P = BubbleWrapPopPhysics;

abstract final class BubbleWrapPopMetrics {
  // Layout: the sheet sits `side` pt from the screen's sides, between the counter and the hint.
  static const side = 18.0;
  static const header = 118.0;
  static const footer = 64.0;
  static const sheetRadius = 26.0;

  // autoPlay (seconds): eight presses pop a smiley, a finger sweeps every row, and once the sheet
  // is empty a fresh one slides in before the loop ends.
  static const loop = 12.0;
  static const smileAt = .5;
  static const smileStep = .6;
  static const pressHold = .56;
  static const sweepAt = 5.75;
  static const sweepRow = .3;
  static const scriptID = 1000;
  static const userHold = 3.0;

  static double clamp01(double v) => math.min(1, math.max(0, v));

  static double easeInOut(double t) {
    final x = clamp01(t);
    return x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  /// Where autoPlay's fingers go on a sheet at rest: a smiley of presses, then a sweep.
  static List<BubbleWrapPopStroke> script(BubbleWrapPopSheet s) {
    final w = s.right - s.left;
    final h = s.bottom - s.top;
    final targets = <(double, double)>[(.33, .3), (.67, .3)];
    for (var k = 0; k < 6; k++) {
      final a = (20 + k * 28) * math.pi / 180;
      targets.add((.5 - math.cos(a) * .27, .52 + math.sin(a) * .2));
    }
    final used = <int>[];
    final out = <BubbleWrapPopStroke>[];
    for (var k = 0; k < targets.length; k++) {
      final target = targets[k];
      var best = -1;
      var bestD = double.infinity;
      for (var i = 0; i < s.count; i++) {
        if (used.contains(i)) continue;
        final dx = s.bx[i] - target.$1 * w, dy = s.by[i] - target.$2 * h;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      used.add(best);
      out.add(
        BubbleWrapPopStroke(smileAt + k * smileStep, pressHold, [
          s.left + s.bx[best],
          s.top + s.by[best],
        ]),
      );
    }
    // The sweep: from the first bubble of the top row, across each row and down, side to side.
    final rows = s.rowOf[s.count - 1] + 1;
    final pts = <double>[];
    final x0 = s.left + s.bx[0] - s.radius * .6;
    final x1 = s.left + s.bx[s.count - 1] + s.radius * .6;
    for (var r = 0; r < rows; r++) {
      final y = s.top + s.by[r * _P.columns];
      final leftToRight = r.isEven;
      pts.addAll([leftToRight ? x0 : x1, y, leftToRight ? x1 : x0, y]);
    }
    out.add(BubbleWrapPopStroke(sweepAt, rows * sweepRow, pts));
    return out;
  }

  /// A point along a stroke's polyline, `u` of the way by length.
  static Offset along(List<double> pts, double u) {
    final n = pts.length ~/ 2;
    if (n == 1) return Offset(pts[0], pts[1]);
    double seg(int i) {
      final dx = pts[2 * i] - pts[2 * i - 2],
          dy = pts[2 * i + 1] - pts[2 * i - 1];
      return math.sqrt(dx * dx + dy * dy);
    }

    var total = 0.0;
    for (var i = 1; i < n; i++) {
      total += seg(i);
    }
    var d = clamp01(u) * total;
    for (var i = 1; i < n; i++) {
      final l = seg(i);
      if (d <= l || i == n - 1) {
        final t = l > 0 ? math.min(1.0, d / l) : 0.0;
        return Offset(
          pts[2 * i - 2] + (pts[2 * i] - pts[2 * i - 2]) * t,
          pts[2 * i - 1] + (pts[2 * i + 1] - pts[2 * i - 1]) * t,
        );
      }
      d -= l;
    }
    return Offset(pts[pts.length - 2], pts[pts.length - 1]);
  }
}

class BubbleWrapPopStroke {
  const BubbleWrapPopStroke(this.at, this.dur, this.pts);
  final double at, dur;
  final List<double> pts;
}

typedef _M = BubbleWrapPopMetrics;

/// Steps the sheet once a frame like the RN frame callback, plays the script, and takes touches.
/// Events (pops by hand, a fresh sheet after a hand pop) are left in [popsByUser] / [swapped]
/// for the widget to turn into haptics.
class BubbleWrapPopEngine {
  BubbleWrapPopEngine({required this.autoPlay});

  final bool autoPlay;
  BubbleWrapPopSheet? sheet;
  List<BubbleWrapPopStroke> _script = const [];
  List<bool> _strokeDown = const [];

  /// Seconds the backdrop has drifted; counted in frames when stepped at 60 Hz for a preview.
  double elapsed = 0;
  double _clock = 0;
  late bool looping = autoPlay;
  double hold = 0;
  bool popsByUser = false, swapped = false;

  /// Makes (or keeps) the sheet for this layout.
  void configure({
    required double width,
    required double top,
    required double bottom,
    required bool calm,
  }) {
    final current = sheet;
    if (current != null &&
        current.width == width &&
        current.top == top &&
        current.bottom == bottom)
      return;
    final s = BubbleWrapPopSheet(
      width: width,
      left: _M.side,
      top: top,
      right: width - _M.side,
      bottom: bottom,
      calm: calm,
    );
    sheet = s;
    _script = _M.script(s);
    _strokeDown = List.filled(_script.length, false);
  }

  bool get moving => looping || hold > 0 || !(sheet?.still ?? true);

  void step(double frameDt) {
    final dt = math.min(math.max(frameDt, 0.0), 1.0 / 30);
    final s = sheet;
    if (s == null || dt <= 0) return;
    // Under Reduce Motion the backdrop's pools hold still.
    if (!s.calm) elapsed += dt;
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) _clock = 0;
    } else if (looping) {
      final t = (_clock + dt) % _M.loop;
      _clock = t;
      for (var i = 0; i < _script.length; i++) {
        final k = _script[i];
        final u = (t - k.at) / k.dur;
        final p = _M.along(k.pts, u);
        if (u >= 0 && u < 1) {
          if (!_strokeDown[i]) {
            s.down(_M.scriptID + i, p.dx, p.dy, scripted: true);
            _strokeDown[i] = true;
          } else {
            s.move(_M.scriptID + i, p.dx, p.dy);
          }
        } else if (_strokeDown[i]) {
          s.up(_M.scriptID + i);
          _strokeDown[i] = false;
        }
      }
    }
    s.step(dt);
    if (s.events != 0) {
      if (s.eventsByUser && s.events & _P.eventPop != 0) popsByUser = true;
      if (s.events & _P.eventSwap != 0 && s.userFingers() == 0 && hold > 0)
        swapped = true;
      s
        ..events = 0
        ..eventsByUser = false;
    }
  }

  /// A real touch pauses the loop and lifts autoPlay's fingers.
  void _touched() {
    hold = _M.userHold;
    final s = sheet;
    if (s == null) return;
    s.cancelScripted();
    for (var i = 0; i < _strokeDown.length; i++) {
      _strokeDown[i] = false;
    }
  }

  void touchDown(int id, double x, double y) {
    _touched();
    sheet?.down(id, x, y, scripted: false);
  }

  void touchMove(int id, double x, double y) {
    final s = sheet;
    if (s == null) return;
    hold = _M.userHold;
    s.move(id, x, y);
  }

  void touchUp(int id) => sheet?.up(id);
}
