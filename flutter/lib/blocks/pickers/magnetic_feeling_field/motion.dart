import 'dart:math' as math;
import 'dart:typed_data';

/// One drawn glyph of the mood word, including an interrupted transition's exact pose.
class MagneticFeelingFieldGlyph {
  MagneticFeelingFieldGlyph(this.character, this.center, this.width);

  String character;
  double center, width;
  double scaleX = 1, blur = 0, opacity = 1;

  void copy(MagneticFeelingFieldGlyph o) {
    character = o.character;
    center = o.center;
    width = o.width;
    scaleX = o.scaleX;
    blur = o.blur;
    opacity = o.opacity;
  }

  void set(String c, double x, double w, double sx, double b, double o) {
    character = c;
    center = x;
    width = w;
    scaleX = sx;
    blur = b;
    opacity = o;
  }
}

/// Measures a word's glyphs (centre and width of each character, tracking included). Set by the widget from
/// `TextPainter`s; the defaults are SF Pro Semibold 20.5 pt with −0.4 tracking.
typedef MagneticFeelingFieldMeasure =
    List<(double, double)> Function(String word);

/// The mood word's per-letter transition (Swift `MagneticFeelingFieldLabelTransition`).
class MagneticFeelingFieldLabelTransition {
  MagneticFeelingFieldLabelTransition(this.from, this.target, this.started);

  final List<MagneticFeelingFieldGlyph> from;
  final int target;
  final double started;

  static const stagger = .019, duration = .12;
  static const names = ['Serene', 'Wonder', 'Tender'];

  /// The three words' glyph layouts; replace with [measure] once fonts are known.
  static List<List<MagneticFeelingFieldGlyph>> layouts = _layout(
    _fallbackMeasure,
  );
  static List<MagneticFeelingFieldLabelTransition> _events = _buildEvents();

  static List<(double, double)> _fallbackMeasure(String word) {
    final out = <(double, double)>[];
    var x = 0.0;
    for (var i = 0; i < word.length; i++) {
      const w = 11.6;
      out.add((x + w / 2, w));
      x += w;
    }
    return out;
  }

  static List<List<MagneticFeelingFieldGlyph>> _layout(
    MagneticFeelingFieldMeasure measure,
  ) => [
    for (final name in names)
      [
        for (final (i, (c, w)) in measure(name).indexed)
          MagneticFeelingFieldGlyph(name[i], c, w),
      ],
  ];

  /// Lays the words out again with real metrics (and rebuilds the loop's transitions).
  static void measure(MagneticFeelingFieldMeasure measure) {
    layouts = _layout(measure);
    _events = _buildEvents();
  }

  static List<MagneticFeelingFieldGlyph> word(int mood) => layouts[mood];
  static MagneticFeelingFieldLabelTransition get rest =>
      MagneticFeelingFieldLabelTransition(word(0), 0, 0);

  /// The pose at [time], written into [out] (six glyphs).
  void pose(double time, List<MagneticFeelingFieldGlyph> out) {
    final destination = word(target);
    for (var i = 0; i < from.length; i++) {
      final old = from[i], next = destination[i], o = out[i];
      final u = math.min(
        1.0,
        math.max(0.0, (time - started - i * stagger) / duration),
      );
      if (u <= 0) {
        o.copy(old);
        continue;
      }
      if (u >= 1) {
        o.copy(next);
        continue;
      }
      final travel = MagneticFeelingFieldMotion.smooth(u);
      final center = old.center + (next.center - old.center) * travel;
      if (old.character == next.character) {
        o.set(
          next.character,
          center,
          next.width,
          old.scaleX + (1 - old.scaleX) * travel,
          old.blur * (1 - travel),
          old.opacity + (1 - old.opacity) * travel,
        );
      } else if (u < .5) {
        final p = MagneticFeelingFieldMotion.smooth(u * 2);
        o.set(
          old.character,
          center,
          old.width,
          old.scaleX + (.25 - old.scaleX) * p,
          old.blur + (3 - old.blur) * p,
          old.opacity + (.38 - old.opacity) * p,
        );
      } else {
        final p = MagneticFeelingFieldMotion.smooth((u - .5) * 2);
        o.set(
          next.character,
          center,
          next.width,
          .25 + .75 * p,
          3 * (1 - p),
          .38 + .62 * p,
        );
      }
    }
  }

  /// A frozen copy of the pose at [time] (used as the next transition's start).
  List<MagneticFeelingFieldGlyph> snapshot(double time) {
    final out = [
      for (var i = 0; i < 6; i++) MagneticFeelingFieldGlyph('', 0, 0),
    ];
    pose(time, out);
    return out;
  }

  /// The film's mood crossings, found once by sampling and bisecting the route.
  static List<MagneticFeelingFieldLabelTransition> _buildEvents() {
    final result = [rest];
    var previous = 0;
    for (var step = 1; step <= 1920; step++) {
      final time = step / 240;
      final next = MagneticFeelingFieldMotion.mood(
        MagneticFeelingFieldMotion.scriptX(time),
      );
      if (next == previous) continue;
      var lower = (step - 1) / 240, upper = time;
      for (var i = 0; i < 24; i++) {
        final mid = (lower + upper) / 2;
        if (MagneticFeelingFieldMotion.mood(
              MagneticFeelingFieldMotion.scriptX(mid),
            ) ==
            previous) {
          lower = mid;
        } else {
          upper = mid;
        }
      }
      final start = (lower + upper) / 2;
      result.add(
        MagneticFeelingFieldLabelTransition(
          result.last.snapshot(start),
          next,
          start,
        ),
      );
      previous = next;
    }
    return result;
  }

  /// The film's label at loop time [raw], into [out].
  static void loopPose(double raw, List<MagneticFeelingFieldGlyph> out) {
    final t = ((raw % 8) + 8) % 8;
    var event = _events.first;
    for (final e in _events) {
      if (e.started <= t) event = e;
    }
    event.pose(t, out);
  }

  /// Where in the return's smoothstep the finger's x crosses back into Serene (no per-frame state).
  static double? returnCrossing(double x) {
    if (!(x > .65 || x < .35)) return null;
    final p = x > .65 ? (x - .65) / (x - .5) : (.35 - x) / (.5 - x);
    var lower = 0.0, upper = 1.0;
    for (var i = 0; i < 24; i++) {
      final mid = (lower + upper) / 2;
      if (MagneticFeelingFieldMotion.smooth(mid) < p) {
        lower = mid;
      } else {
        upper = mid;
      }
    }
    return (lower + upper) / 2;
  }
}

/// The route of the film, the tone wheel and the moods (Swift `MagneticFeelingField` statics).
abstract final class MagneticFeelingFieldMotion {
  static const double loop = 8;

  static double smooth(double value) {
    final t = math.min(1.0, math.max(0.0, value));
    return t * t * (3 - 2 * t);
  }

  static int mood(double x) => x > .65 ? 1 : (x < .35 ? 2 : 0);

  static const _px = [.5, .82, .38, .20, .60, .85, .80, .72, .5];
  static const _py = [.5, .42, .18, .66, .82, .36, .68, .48, .5];
  static const _times = [1.1, 1.85, 2.6, 3.4, 4.2, 5.0, 5.8, 6.5, 7.45];

  static double _script(double t, List<double> p) {
    if (t <= _times[0]) return p[0];
    for (var i = 1; i < _times.length; i++) {
      if (t < _times[i]) {
        final u = smooth((t - _times[i - 1]) / (_times[i] - _times[i - 1]));
        return p[i - 1] + (p[i] - p[i - 1]) * u;
      }
    }
    return p.last;
  }

  static double scriptX(double t) => _script(t, _px);
  static double scriptY(double t) => _script(t, _py);

  static const _wheel = [
    .45, .72, .80, .55, .63, .83, .68, .59, .79, //
    .83, .58, .73, .88, .61, .57, .88, .73, .43, //
    .73, .78, .35, .47, .76, .66, .45, .72, .80,
  ];

  /// The tone of a point of the field (a hue wheel round its centre), written into [out] as rgb 0…1.
  static void tone(double x, double y, Float64List out) {
    final angle = (math.atan2(y - .5, x - .5) / (2 * math.pi) + 1) % 1;
    final position = angle * 8;
    final index = math.min(7, position.floor());
    final u = position - index;
    for (var c = 0; c < 3; c++) {
      final a = _wheel[index * 3 + c], b = _wheel[(index + 1) * 3 + c];
      out[c] = a + (b - a) * u;
    }
  }
}
