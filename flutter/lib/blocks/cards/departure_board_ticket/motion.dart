import 'dart:math' as math;
import 'dart:typed_data';

/// Numbers and pure functions of the departure board ticket (the Swift `Metrics`, script and glyphs).
abstract final class DepartureBoardTicketMotion {
  static const width = 328.0, height = 574.0, radius = 24.0;

  /// Where the perforation runs.
  static const tearY = 480.0;
  static const notch = 13.0, hole = 3.0, holes = 28, holeInset = 26.0;
  static const pad = 30.0, stubPad = 22.0, fieldInset = 14.0;

  // The board: a 5 x 7 grid of square dots per letter.
  static const cell = 8.0, dot = 6.6, letterGap = 9.0;
  static const originTop = 104.0, destinationTop = 299.0;
  static const smallCell = 1.55, smallDot = 1.15, barcodeWidth = 92.0;
  static const paleFrom = 440.0;

  static const flapStep = .075;
  static const flaps = 8, flapStagger = 2, fieldFlaps = 6, flapSteps = 18;
  static const gridIn = .12, gridOut = .45;

  static const tearAt = 46.0, swing = 6.5, drop = 20.0, tilt = 2.5, follow = .5;
  static const stiffness = 240.0, damping = 19.0;

  static const flapAt = .8,
      tearStart = 2.5,
      pullTime = 1.0,
      pullMax = 84.0,
      releaseAt = 4.7;
  static const loop = 7.0, userHold = 2.0, appearFlapAt = .3;

  /// The longest frame the native simulation integrates.
  static const maxStep = .064;

  static double easeInOut(double t) => t * t * (3 - 2 * t);

  /// How far the loop's finger has pulled the stub down at [t].
  static double scriptPull(double t) {
    if (t < tearStart || t >= releaseAt) return 0;
    return pullMax * easeInOut(math.min(1, (t - tearStart) / pullTime));
  }

  /// Seconds since the board last flapped, [t] into the loop (the previous loop's flap before 0.8 s).
  static double sinceFlap(double t) =>
      t >= flapAt ? t - flapAt : t + loop - flapAt;

  /// How visible the unlit dots are [elapsed] seconds into a flap.
  static double gridGlow(double elapsed) {
    final rise = (elapsed / gridIn).clamp(0.0, 1.0);
    final fall = ((elapsed - flapSteps * flapStep) / gridOut).clamp(0.0, 1.0);
    return rise * (1 - fall);
  }

  /// The stub's targets for a pull: (drop, angle in degrees).
  static (double, double) targets(double pull, bool detached) => (
    detached ? drop + (pull - tearAt) * follow : 0,
    detached ? tilt : swing * easeInOut(math.min(1, pull / tearAt)),
  );

  static const _rate = 240.0;

  /// The stub over one loop from rest (drop, its speed, angle, its speed), integrated once at 240 Hz
  /// the way the native simulation does it per frame.
  static final List<Float64List> _table = () {
    final n = (loop * _rate).round() + 1;
    final out = List.generate(4, (_) => Float64List(n));
    var d = 0.0, dv = 0.0, a = 0.0, av = 0.0;
    for (var i = 1; i < n; i++) {
      final pull = scriptPull(i / _rate);
      final (dt, at) = targets(pull, pull >= tearAt);
      dv += (stiffness * (dt - d) - damping * dv) / _rate;
      d += dv / _rate;
      av += (stiffness * (at - a) - damping * av) / _rate;
      a += av / _rate;
      out[0][i] = d;
      out[1][i] = dv;
      out[2][i] = a;
      out[3][i] = av;
    }
    return out;
  }();

  /// Column [k] of the loop's stub at [t] (0 drop, 1 drop speed, 2 angle, 3 angle speed).
  static double stubAt(int k, double t) {
    final column = _table[k], x = t * _rate;
    final i = x.floor();
    if (i < 0) return 0;
    if (i >= column.length - 1) return column.last;
    return column[i] + (column[i + 1] - column[i]) * (x - i);
  }

  // 5 x 7 dot letters A to Z, one number per row with the left dot as the high bit.
  static const glyphs = <List<int>>[
    [14, 17, 17, 31, 17, 17, 17],
    [30, 17, 17, 30, 17, 17, 30],
    [14, 17, 16, 16, 16, 17, 14],
    [30, 17, 17, 17, 17, 17, 30],
    [31, 16, 16, 30, 16, 16, 31],
    [31, 16, 16, 30, 16, 16, 16],
    [14, 17, 16, 23, 17, 17, 14],
    [17, 17, 17, 31, 17, 17, 17],
    [14, 4, 4, 4, 4, 4, 14],
    [7, 2, 2, 2, 2, 18, 12],
    [17, 18, 20, 24, 20, 18, 17],
    [16, 16, 16, 16, 16, 16, 31],
    [17, 27, 21, 21, 17, 17, 17],
    [17, 25, 21, 19, 17, 17, 17],
    [14, 17, 17, 17, 17, 17, 14],
    [30, 17, 17, 30, 16, 16, 16],
    [14, 17, 17, 17, 21, 18, 13],
    [30, 17, 17, 30, 20, 18, 17],
    [15, 16, 16, 14, 1, 1, 30],
    [31, 4, 4, 4, 4, 4, 4],
    [17, 17, 17, 17, 17, 17, 14],
    [17, 17, 17, 17, 17, 10, 4],
    [17, 17, 17, 21, 21, 27, 17],
    [17, 17, 10, 4, 10, 17, 17],
    [17, 17, 10, 4, 4, 4, 4],
    [31, 1, 2, 4, 8, 16, 31],
  ];
  static const blank = [0, 0, 0, 0, 0, 0, 0];

  static const letterShifts = [7, 19, 3, 14, 23, 10, 5, 17, 12, 21];
  static const digitShifts = [3, 7, 1, 8, 5, 9, 2, 6];

  static int? letterIndex(int code) =>
      code >= 65 && code <= 90 ? code - 65 : null;

  static List<int> glyphRows(int code) {
    final i = letterIndex(code);
    return i == null ? blank : glyphs[i];
  }

  /// The glyph the board shows for letter [code], the [position]-th letter on the ticket, [step]
  /// steps into a flap.
  static List<int> flapGlyph(int code, int position, int step) {
    final last = letterIndex(code);
    if (last == null) return blank;
    final local = step - position * flapStagger;
    if (local < 0 || local >= flaps) return glyphs[last];
    return glyphs[(last +
            letterShifts[(position + local) % letterShifts.length]) %
        26];
  }

  /// A field's value [step] steps into a flap.
  static String flapText(String value, int field, int step) {
    final local = step - (field + 1) * flapStagger;
    if (local < 0 || local >= fieldFlaps) return value;
    final out = StringBuffer();
    final codes = value.codeUnits;
    for (var n = 0; n < codes.length; n++) {
      final c = codes[n];
      if (c >= 48 && c <= 57) {
        out.writeCharCode(
          48 + (c - 48 + digitShifts[(n + local) % digitShifts.length]) % 10,
        );
      } else if (c >= 65 && c <= 90) {
        out.writeCharCode(
          65 + (c - 65 + letterShifts[(n + local) % letterShifts.length]) % 26,
        );
      } else if (c >= 97 && c <= 122) {
        out.writeCharCode(
          97 + (c - 97 + letterShifts[(n + local) % letterShifts.length]) % 26,
        );
      } else {
        out.writeCharCode(c);
      }
    }
    return out.toString();
  }

  static const barcode = [
    2,
    1,
    1,
    3,
    1,
    2,
    1,
    1,
    2,
    3,
    1,
    1,
    2,
    1,
    3,
    1,
    1,
    2,
    2,
    1,
    1,
    3,
    1,
    2,
    1,
    1,
    2,
    1,
    3,
    1,
    2,
    1,
    1,
    2,
    1, //
  ];
}
