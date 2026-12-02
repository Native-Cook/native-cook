import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Timing, colours and the S itself.
abstract final class WeightBreathingGlyphMotion {
  /// Two breaths of [breath] seconds.
  static const loop = 8.0;
  static const breath = 4.0;

  /// Seconds after the finger lifts before the weight eases back, and the length of that ease.
  static const idle = 2.0;
  static const back = .8;

  /// SwiftUI's `.easeInOut`.
  static const backCurve = Cubic(.42, 0, .58, 1);

  static final paper = rgb(0xEBEAE6);
  static final ink = rgb(0x0B0B0B);

  /// The weight of the self-playing loop: 100 at 0, 4 and 8 s, 900 at 2 and 6 s.
  static double weightAt(double t) =>
      100 + 800 * (.5 - .5 * math.cos(2 * math.pi * t / breath));

  static const _names = [
    'Thin',
    'ExtraLight',
    'Light',
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
    'Black',
  ];

  static String styleName(double weight) =>
      _names[((weight / 100).round() - 1).clamp(0, 8)];
}

/// Inter Tight's S at weights 100, 400 and 900 (font units, y up), and its outline at any weight
/// between: the font has no avar table, so a weight between two masters is the linear blend.
abstract final class WeightBreathingGlyphOutline {
  static const blackAdvance = 1316.0;
  static const advances = [1254.0, 1210.0, 1316.0];

  static const thin = <double>[
    622,
    -24,
    486,
    -24,
    283,
    71,
    165,
    240,
    158,
    350,
    204,
    350,
    211,
    253,
    317,
    106,
    500,
    24,
    622,
    24,
    751,
    24,
    943,
    113,
    1050,
    273,
    1050,
    378,
    1050,
    458,
    980,
    579,
    831,
    673,
    710,
    710,
    542,
    762,
    366,
    817,
    192,
    999,
    192,
    1128,
    192,
    1238,
    307,
    1412,
    507,
    1512,
    634,
    1512,
    762,
    1512,
    955,
    1410,
    1069,
    1233,
    1076,
    1118,
    1030,
    1118,
    1019,
    1270,
    807,
    1466,
    634,
    1466,
    521,
    1466,
    341,
    1379,
    238,
    1226,
    238,
    1128,
    238,
    1053,
    306,
    932,
    446,
    841,
    552,
    808,
    722,
    756,
    818,
    726,
    959,
    652,
    1051,
    560,
    1096,
    447,
    1096,
    378,
    1096,
    262,
    977,
    80,
    764,
    -24,
  ];
  static const regular = <double>[
    604,
    -26,
    444,
    -26,
    210,
    77,
    77,
    262,
    68,
    384,
    254,
    384,
    262,
    300,
    361,
    190,
    515,
    136,
    604,
    136,
    707,
    136,
    872,
    204,
    968,
    326,
    968,
    408,
    968,
    482,
    884,
    574,
    749,
    632,
    670,
    654,
    488,
    706,
    313,
    756,
    110,
    943,
    110,
    1094,
    110,
    1219,
    245,
    1406,
    476,
    1510,
    618,
    1510,
    762,
    1510,
    986,
    1407,
    1118,
    1230,
    1122,
    1118,
    946,
    1118,
    933,
    1228,
    748,
    1350,
    612,
    1350,
    514,
    1350,
    366,
    1286,
    284,
    1174,
    284,
    1102,
    284,
    1023,
    382,
    926,
    517,
    872,
    572,
    856,
    722,
    814,
    780,
    798,
    923,
    744,
    1056,
    652,
    1142,
    509,
    1142,
    404,
    1142,
    284,
    1016,
    89,
    776,
    -26,
  ];
  static const black = <double>[
    678,
    -18,
    484,
    -18,
    195,
    97,
    35,
    337,
    34,
    524,
    418,
    524,
    422,
    456,
    483,
    362,
    594,
    314,
    672,
    314,
    737,
    314,
    825,
    346,
    870,
    403,
    870,
    440,
    870,
    474,
    827,
    525,
    729,
    567,
    646,
    584,
    496,
    616,
    299,
    658,
    72,
    861,
    72,
    1036,
    72,
    1178,
    226,
    1391,
    497,
    1510,
    674,
    1510,
    855,
    1510,
    1118,
    1389,
    1261,
    1170,
    1262,
    1024,
    874,
    1024,
    869,
    1097,
    772,
    1178,
    674,
    1178,
    612,
    1178,
    532,
    1149,
    494,
    1097,
    494,
    1064,
    494,
    1029,
    535,
    976,
    624,
    937,
    694,
    922,
    816,
    896,
    939,
    870,
    1116,
    784,
    1229,
    669,
    1282,
    525,
    1282,
    440,
    1282,
    293,
    1137,
    88,
    867,
    -18,
  ];
  static const on = <bool>[
    true,
    false,
    false,
    false,
    true,
    true,
    false,
    false,
    false,
    true,
    false,
    false,
    false,
    true,
    false,
    false,
    false,
    true,
    true,
    false,
    false,
    true,
    false,
    false,
    false,
    true,
    false,
    false,
    false,
    true,
    true,
    false,
    false,
    true,
    false,
    false,
    false,
    true,
    false,
    false,
    false,
    true,
    true,
    false,
    false,
    false,
    false,
    true,
    false,
    false,
    false,
  ];

  static const count = 51;

  /// Writes the outline at [weight] (100 … 900) into [out] (x, y pairs) and returns its advance.
  static double at(double weight, Float64List out) {
    final w = weight.clamp(100.0, 900.0);
    final low = w <= 400;
    final a = low ? thin : regular, b = low ? regular : black;
    final t = low ? (w - 100) / 300 : (w - 400) / 500;
    for (var i = 0; i < count * 2; i++) {
      out[i] = a[i] + (b[i] - a[i]) * t;
    }
    return low
        ? advances[0] + (advances[1] - advances[0]) * (w - 100) / 300
        : advances[1] + (advances[2] - advances[1]) * (w - 400) / 500;
  }

  /// The closed quadratic contour through [xy] (screen points) into [path]; two off-curve points
  /// in a row have an implied on-curve point half-way.
  static void contour(Path path, Float64List xy) {
    path.reset();
    const n = count;
    final first = on.indexOf(true);
    path.moveTo(xy[first * 2], xy[first * 2 + 1]);
    var i = 1;
    while (i <= n) {
      final index = (first + i) % n;
      if (on[index]) {
        path.lineTo(xy[index * 2], xy[index * 2 + 1]);
        i += 1;
      } else {
        final next = (first + i + 1) % n;
        if (on[next]) {
          path.quadraticBezierTo(
            xy[index * 2],
            xy[index * 2 + 1],
            xy[next * 2],
            xy[next * 2 + 1],
          );
          i += 2;
        } else {
          path.quadraticBezierTo(
            xy[index * 2],
            xy[index * 2 + 1],
            (xy[index * 2] + xy[next * 2]) / 2,
            (xy[index * 2 + 1] + xy[next * 2 + 1]) / 2,
          );
          i += 1;
        }
      }
    }
    path.close();
  }
}
