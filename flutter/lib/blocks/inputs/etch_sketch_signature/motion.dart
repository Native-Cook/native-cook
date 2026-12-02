import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// The signature script and the loop's timeline. The stylus position, the knobs and the drawn line
/// are pure functions of the loop time t; the frame at t = loop is the frame at 0.
abstract final class EtchSketchSignatureMotion {
  static const loop = 10.0;

  // The poster is the finished signature: it rests, is shaken clear, and is drawn again.
  static const shakeStart = 1.2;
  static const sweepStart = 1.4;
  static const sweepEnd = 2.4;
  static const shakeEnd = 2.6;
  static const drawStart = 2.9;
  static const drawEnd = 8.6;

  /// Points of travel per full turn of a knob.
  static const ptPerTurn = 120.0;

  static double clamp01(double x) => math.min(1, math.max(0, x));
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// The signature in screen shares: a stair-stepped "J" (the bar, the stem, the hook) and an
  /// underline flourish with a wave. Stairs turn the move into the alternating little steps two
  /// knobs make when turned in turns.
  static const _waypoints = <(double, double, bool)>[
    (.16, .24, false),
    (.5, .24, false),
    (.36, .24, false),
    (.36, .6, false),
    (.33, .68, true),
    (.26, .72, true),
    (.19, .69, true),
    (.15, .62, true),
    (.15, .8, false),
    (.55, .8, false),
    (.62, .67, true),
    (.69, .8, true),
    (.76, .67, true),
    (.83, .8, true),
    (.88, .8, false),
  ];

  /// The signature as points inside the screen rect, with their running length.
  static EtchSketchSignatureSignature signature(Rect r) {
    final xs = <double>[r.left + _waypoints[0].$1 * r.width];
    final ys = <double>[r.top + _waypoints[0].$2 * r.height];
    const step = 5.0;
    for (final w in _waypoints.skip(1)) {
      final tx = r.left + w.$1 * r.width, ty = r.top + w.$2 * r.height;
      if (!w.$3) {
        xs.add(tx);
        ys.add(ty);
        continue;
      }
      var cx = xs.last, cy = ys.last;
      final n = math.max(
        1,
        (math.max((tx - cx).abs(), (ty - cy).abs()) / step).round(),
      );
      final dx = (tx - cx) / n, dy = (ty - cy) / n;
      for (var i = 0; i < n; i++) {
        cx += dx;
        xs.add(cx);
        ys.add(cy);
        cy += dy;
        xs.add(cx);
        ys.add(cy);
      }
    }
    final run = Float64List(xs.length);
    for (var i = 1; i < xs.length; i++) {
      run[i] =
          run[i - 1] +
          math.sqrt(
            math.pow(xs[i] - xs[i - 1], 2) + math.pow(ys[i] - ys[i - 1], 2),
          );
    }
    return EtchSketchSignatureSignature(
      Float64List.fromList(xs),
      Float64List.fromList(ys),
      run,
    );
  }

  /// The point at running length d along the signature, into [out] (x, y).
  static void pointAt(
    EtchSketchSignatureSignature s,
    double d,
    Float64List out,
  ) {
    final n = s.run.length;
    if (d <= 0) {
      out[0] = s.xs[0];
      out[1] = s.ys[0];
      return;
    }
    if (d >= s.run[n - 1]) {
      out[0] = s.xs[n - 1];
      out[1] = s.ys[n - 1];
      return;
    }
    var k = 1;
    while (k < n - 1 && s.run[k] < d) {
      k += 1;
    }
    final f = (d - s.run[k - 1]) / math.max(.0001, s.run[k] - s.run[k - 1]);
    out[0] = s.xs[k - 1] + (s.xs[k] - s.xs[k - 1]) * f;
    out[1] = s.ys[k - 1] + (s.ys[k] - s.ys[k - 1]) * f;
  }

  /// A shake: a quick decaying wobble, [tau] seconds in.
  static double shake(double tau, double len) {
    if (tau <= 0 || tau >= len) return 0;
    return .045 *
        math.exp(-3.2 * tau / len) *
        math.sin(2 * math.pi * 5.5 * tau) *
        math.sin(math.pi * tau / len);
  }

  static final _at = Float64List(2), _end = Float64List(2);

  /// The whole loop for a screen of top [top] and height [h], into [e].
  static void etchAt(
    double t,
    EtchSketchSignatureSignature s,
    double top,
    double h,
    EtchSketchSignatureEtch e,
  ) {
    // The knobs turn with a gentle start and stop; the pen keeps its pace in between.
    final u = seg(t, drawStart, drawEnd);
    final pace = u < .08
        ? u * u / .16
        : u > .92
        ? 1 - (1 - u) * (1 - u) / .16
        : u;
    // Whole until the sweep has passed, then nothing until the pen sets off again.
    final drawn = t < sweepEnd ? s.total : s.total * clamp01(pace);
    pointAt(s, drawn, _at);
    // While the powder resettles, the stylus is wound back from the signature's end to its start.
    final home = easeInOut(seg(t, sweepStart, sweepEnd));
    pointAt(s, s.total, _end);
    final sweeping = t >= sweepStart && t < sweepEnd;
    e
      ..drawn = t >= sweepEnd && t < drawStart ? 0 : drawn
      ..sx = t < sweepEnd ? _end[0] + (s.xs[0] - _end[0]) * home : _at[0]
      ..sy = t < sweepEnd ? _end[1] + (s.ys[0] - _end[1]) * home : _at[1]
      ..sweep = sweeping ? top - 30 + (h + 60) * home : -1e4
      ..band = sweeping ? math.sin(math.pi * home) : 0
      ..wobble = shake(t - shakeStart, shakeEnd - shakeStart)
      ..signed =
          1 -
          seg(t, sweepStart, sweepStart + .3) +
          seg(t, drawStart + .3, drawStart + .6);
  }

  /// The drawn line into [p], from the signature's points up to running length [drawn].
  static void linePath(EtchSketchSignatureSignature s, double drawn, Path p) {
    p.reset();
    if (drawn <= .5) return;
    p.moveTo(s.xs[0], s.ys[0]);
    for (var k = 1; k < s.run.length; k++) {
      if (s.run[k] <= drawn) {
        p.lineTo(s.xs[k], s.ys[k]);
        continue;
      }
      final f =
          (drawn - s.run[k - 1]) / math.max(.0001, s.run[k] - s.run[k - 1]);
      p.lineTo(
        s.xs[k - 1] + (s.xs[k] - s.xs[k - 1]) * f,
        s.ys[k - 1] + (s.ys[k] - s.ys[k - 1]) * f,
      );
      break;
    }
  }

  /// The knob's grip: notches round the rim.
  static Path knobRidges(double r) {
    final p = Path();
    const n = 28;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      p
        ..moveTo(math.cos(a) * (r - 5), math.sin(a) * (r - 5))
        ..lineTo(math.cos(a) * (r - .8), math.sin(a) * (r - .8));
    }
    return p;
  }
}

class EtchSketchSignatureSignature {
  EtchSketchSignatureSignature(this.xs, this.ys, this.run);
  final Float64List xs, ys, run;
  double get total => run[run.length - 1];
}

class EtchSketchSignatureEtch {
  /// Length of the line drawn so far (pt), the stylus position.
  double drawn = 0, sx = 0, sy = 0;

  /// Front of the powder resettling (y, pt; very negative when none) and its glow 0…1.
  double sweep = -1e4, band = 0;

  /// Shake of the toy (rad).
  double wobble = 0;

  /// 0…1: the signature is there (enables the confirm button).
  double signed = 0;

  void reset() {
    drawn = 0;
    sx = 0;
    sy = 0;
    sweep = -1e4;
    band = 0;
    wobble = 0;
    signed = 0;
  }
}
