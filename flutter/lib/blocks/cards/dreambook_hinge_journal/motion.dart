import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Smoothstep of a clamped value, the block's one ease.
double dhjEase(double v) {
  final u = v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
  return u * u * (3 - 2 * u);
}

double _mix(double a, double b, double p) => a + (b - a) * p;
double _clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// One frame of the journal: how open, how large, how full screen, and the screen around it.
class DreambookHingeJournalPose {
  DreambookHingeJournalPose({
    required this.openness,
    required this.expansion,
    required this.fullscreen,
    this.angle = 0,
    this.lift = 0,
    this.scale = 1,
    this.header = 1,
    this.calendar = 0,
    this.closing = 0,
  });

  double openness,
      expansion,
      fullscreen,
      angle,
      lift,
      scale,
      header,
      calendar,
      closing;

  static DreambookHingeJournalPose get rest =>
      DreambookHingeJournalPose(openness: 0, expansion: 0, fullscreen: 0);
  static DreambookHingeJournalPose get reading =>
      manual(openness: 1, expansion: 1, fullscreen: 0);
  static DreambookHingeJournalPose get full =>
      manual(openness: 1, expansion: 1, fullscreen: 1);
  static DreambookHingeJournalPose get reduced => reading
    ..header = 1
    ..calendar = 0;

  DreambookHingeJournalPose copy() => DreambookHingeJournalPose(
    openness: openness,
    expansion: expansion,
    fullscreen: fullscreen,
    angle: angle,
    lift: lift,
    scale: scale,
    header: header,
    calendar: calendar,
    closing: closing,
  );

  /// The page's rect on the 393 x 852 stage.
  Rect get pageFrame {
    final e = _clamp(expansion), q = _clamp(fullscreen);
    final x = _mix(68.41, 10.19, e), y = _mix(250.36, 189.22, e);
    final width = _mix(254.72, 372.62, e), height = _mix(356.61, 481.79, e);
    return Rect.fromLTWH(
      _mix(x, 0, q),
      _mix(y, 52, q),
      _mix(width, 393, q),
      _mix(height, 800, q),
    );
  }

  static DreambookHingeJournalPose manual({
    required double openness,
    required double expansion,
    required double fullscreen,
    double extraAngle = 0,
  }) {
    final e = _clamp(expansion), q = _clamp(fullscreen);
    return DreambookHingeJournalPose(
      openness: openness,
      expansion: e,
      fullscreen: q,
      angle: extraAngle,
      header: 1 - dhjEase((e - .05) / .6),
      calendar: dhjEase((e - .05) / .6),
    );
  }

  static DreambookHingeJournalPose transition(
    DreambookHingeJournalPose from,
    DreambookHingeJournalPose to,
    double age,
    double velocity,
  ) {
    final opening = to.openness > from.openness + .1;
    final closing = to.openness < from.openness - .1;
    final oAge = closing ? math.max(0.0, age - .14) : age;
    final spring = oAge >= .65
        ? 1.0
        : 1 -
              math.exp(-9 * oAge) *
                  (math.cos(15 * oAge) + .6 * math.sin(15 * oAge));
    final momentum = velocity * oAge * math.exp(-9 * oAge);
    final o = _mix(from.openness, to.openness, spring) + momentum;
    final e = _mix(
      from.expansion,
      to.expansion,
      dhjEase((age - (opening ? .30 : 0)) / .55),
    );
    final q = _mix(
      from.fullscreen,
      to.fullscreen,
      dhjEase((age - (opening ? .72 : 0)) / .50),
    );
    if (!opening && !closing) return from.blend(to, dhjEase(age / .5));
    final pose = manual(openness: o, expansion: e, fullscreen: q);
    pose.closing = _mix(
      from.closing,
      closing ? 1 : (opening ? 0 : to.closing),
      dhjEase(age / .18),
    );
    final settle = dhjEase(age / .22);
    pose.angle = _mix(from.angle, pose.angle, settle);
    pose.lift = _mix(from.lift, pose.lift, settle);
    pose.scale = _mix(from.scale, pose.scale, settle);
    pose.header = _mix(from.header, pose.header, dhjEase(age / .18));
    pose.calendar = _mix(from.calendar, pose.calendar, dhjEase(age / .18));
    return pose;
  }

  DreambookHingeJournalPose blend(
    DreambookHingeJournalPose other,
    double amount,
  ) => DreambookHingeJournalPose(
    openness: _mix(openness, other.openness, amount),
    expansion: _mix(expansion, other.expansion, amount),
    fullscreen: _mix(fullscreen, other.fullscreen, amount),
    angle: _mix(angle, other.angle, amount),
    lift: _mix(lift, other.lift, amount),
    scale: _mix(scale, other.scale, amount),
    header: _mix(header, other.header, amount),
    calendar: _mix(calendar, other.calendar, amount),
    closing: _mix(closing, other.closing, amount),
  );
}

/// The 8 s film: rest, open at the spine (1.2 s), go full screen (3.45 s), back (4.6 s), close (6.05 s).
abstract final class DreambookHingeJournalMotion {
  static const double loop = 8;

  static DreambookHingeJournalPose loopPose(double rawTime) {
    final t = (rawTime % loop + loop) % loop;
    final o = _clamp((t - 1.2) / (2 / 3)) * (1 - _clamp((t - 6.05) / (2 / 3)));
    final e = dhjEase((o - .45) / .55);
    final q = dhjEase((t - 3.45) / .55) * (1 - dhjEase((t - 4.60) / .55));
    final pose = DreambookHingeJournalPose.manual(
      openness: o,
      expansion: e,
      fullscreen: q,
    );
    pose.closing = t >= 6.05 && t < 6.05 + 2 / 3 ? 1 : 0;
    pose.header = math.min(
      1,
      1 - dhjEase((t - 1.20) / .35) + dhjEase((t - 6.35) / .40),
    );
    pose.calendar = dhjEase((t - 1.45) / .40) * (1 - dhjEase((t - 5.90) / .30));
    return pose;
  }

  static double rubberBand(double raw) {
    if (raw < 0) return raw / (1 + raw.abs() / .2) * .25;
    if (raw > 1) {
      final over = raw - 1;
      return 1 + over / (1 + over / .2) * .25;
    }
    return raw;
  }
}

/// Screen positions of the paper (6 points: the two panels share the crease 5-2), the cover and the
/// cover's reverse, sampled from the reference's traced tables. Reused: [update] overwrites it.
class DreambookHingeJournalMesh {
  final paper = Float64List(12);
  final cover = Float64List(8);
  final reverse = Float64List(8);
  double paperAlpha = 0, coverAlpha = 0, reverseAlpha = 0, ink = 0;

  final _a = Float64List(12), _b = Float64List(12), _depth = Float64List(1);

  Offset point(Float64List list, int i) => Offset(list[i * 2], list[i * 2 + 1]);

  void update(DreambookHingeJournalPose pose) {
    final o = _clamp(pose.openness),
        q = _clamp(pose.fullscreen),
        closing = _clamp(pose.closing);
    final source = .4 + o * (2 / 3);
    final returnSource = 5.3 + (1 - o) * (2 / 3);
    _sample(_T.opening, _T.openingStride, source, _a);
    _sample(_T.closing, _T.closingStride, returnSource, _b);
    final frame = pose.pageFrame;
    final flatten = dhjEase(q / .12);
    for (var i = 0; i < 12; i++) {
      final p = _mix(_a[i], _b[i], closing);
      final flat = switch (i) {
        0 || 8 || 10 => frame.left,
        2 || 4 || 6 => frame.right,
        1 || 3 => frame.top,
        5 || 11 => frame.center.dy,
        _ => frame.bottom,
      };
      paper[i] = _mix(p, flat, flatten);
    }
    _sample(_T.frontCover, _T.frontCoverStride, source, _a);
    _sample(_T.returnCover, _T.returnCoverStride, returnSource, _b);
    for (var i = 0; i < 8; i++) {
      cover[i] = _mix(_a[i], _b[i], closing);
    }
    paperAlpha =
        dhjEase((source - .42) / .06) * (1 - closing) +
        (1 - dhjEase((returnSource - 5.73333333) / (1 / 30))) * closing;
    coverAlpha =
        ((1 - dhjEase((source - .63333333) / .02666667)) * (1 - closing) +
            dhjEase((returnSource - 5.55) / (1 / 60)) * closing) *
        (1 - q);
    ink =
        dhjEase((source - .93333333) / (2 / 15)) * (1 - closing) +
        (1 - dhjEase((returnSource - 5.3) / .10)) * closing;
    final ex = paper[2] - paper[0], ey = paper[3] - paper[1];
    final length = math.max(.001, math.sqrt(ex * ex + ey * ey));
    _sample(_T.reverseDepth, _T.reverseDepthStride, source, _depth);
    final depth = _depth[0] * (1 - closing) + 3 * closing;
    final nx = ey / length * depth, ny = -ex / length * depth;
    reverse
      ..[0] = paper[0] + nx
      ..[1] = paper[1] + ny
      ..[2] = paper[2] + nx
      ..[3] = paper[3] + ny
      ..[4] = paper[2]
      ..[5] = paper[3]
      ..[6] = paper[0]
      ..[7] = paper[1];
    reverseAlpha = paperAlpha * (1 - coverAlpha) * (1 - q);
    _apply(paper, pose);
    _apply(cover, pose);
    _apply(reverse, pose);
  }

  static void _apply(Float64List points, DreambookHingeJournalPose pose) {
    if (pose.angle == 0 && pose.scale == 1 && pose.lift == 0) return;
    final angle = pose.angle * math.pi / 180;
    final c = math.cos(angle) * pose.scale, s = math.sin(angle) * pose.scale;
    for (var i = 0; i < points.length; i += 2) {
      final x = points[i] - 196.5, y = points[i + 1] - 429;
      points[i] = 196.5 + c * x - s * y;
      points[i + 1] = 429 + s * x + c * y + pose.lift;
    }
  }

  /// Monotone cubic Hermite through rows of (time, values...), clamped between neighbouring keys.
  static void _sample(Float64List rows, int stride, double t, Float64List out) {
    final count = rows.length ~/ stride;
    double time(int i) => rows[i * stride];
    double at(int i, int column) => rows[i * stride + column];
    if (t <= time(0)) {
      for (var c = 1; c < stride; c++) {
        out[c - 1] = at(0, c);
      }
      return;
    }
    if (t >= time(count - 1)) {
      for (var c = 1; c < stride; c++) {
        out[c - 1] = at(count - 1, c);
      }
      return;
    }
    var index = 0;
    while (index + 1 < count && time(index + 1) < t) {
      index++;
    }
    final dt = time(index + 1) - time(index);
    final u = (t - time(index)) / dt, u2 = u * u, u3 = u2 * u;
    double tangent(int i, int column) {
      if (i == 0) return (at(1, column) - at(0, column)) / (time(1) - time(0));
      if (i == count - 1)
        return (at(i, column) - at(i - 1, column)) / (time(i) - time(i - 1));
      final h0 = time(i) - time(i - 1), h1 = time(i + 1) - time(i);
      final d0 = (at(i, column) - at(i - 1, column)) / h0;
      final d1 = (at(i + 1, column) - at(i, column)) / h1;
      if (d0 * d1 <= 0) return 0;
      final w0 = 2 * h1 + h0, w1 = h1 + 2 * h0;
      return (w0 + w1) / (w0 / d0 + w1 / d1);
    }

    for (var c = 1; c < stride; c++) {
      final a = at(index, c), b = at(index + 1, c);
      final value =
          (2 * u3 - 3 * u2 + 1) * a +
          (u3 - 2 * u2 + u) * dt * tangent(index, c) +
          (-2 * u3 + 3 * u2) * b +
          (u3 - u2) * dt * tangent(index + 1, c);
      out[c - 1] = math.min(math.max(a, b), math.max(math.min(a, b), value));
    }
  }
}

/// SwiftUI's unit-square projective solve, as a canvas matrix that maps a [width] x [height] view
/// onto the quad [p] (four points from [offset] in [points]: top left, top right, bottom right, bottom left).
void dhjProjection(
  Float64List out,
  double width,
  double height,
  Float64List points,
  List<int> order,
) {
  double x(int i) => points[order[i] * 2];
  double y(int i) => points[order[i] * 2 + 1];
  final dx1 = x(1) - x(2), dx2 = x(3) - x(2);
  final dy1 = y(1) - y(2), dy2 = y(3) - y(2);
  final dx3 = x(0) - x(1) + x(2) - x(3);
  final dy3 = y(0) - y(1) + y(2) - y(3);
  final determinant = dx1 * dy2 - dx2 * dy1;
  var g = 0.0, h = 0.0;
  if (determinant.abs() > .000001) {
    g = (dx3 * dy2 - dx2 * dy3) / determinant;
    h = (dx1 * dy3 - dx3 * dy1) / determinant;
  }
  out.fillRange(0, 16, 0);
  out[0] = (x(1) - x(0) + g * x(1)) / width;
  out[1] = (y(1) - y(0) + g * y(1)) / width;
  out[3] = g / width;
  out[4] = (x(3) - x(0) + h * x(3)) / height;
  out[5] = (y(3) - y(0) + h * y(3)) / height;
  out[7] = h / height;
  out[10] = 1;
  out[12] = x(0);
  out[13] = y(0);
  out[15] = 1;
}

/// The traced tables of the reference (times in the reference's own seconds).
abstract final class _T {
  /// Rows of (time, values...): 2 floats a row.
  static final reverseDepth = Float64List.fromList(const [
    0.4,
    0.0,
    0.65,
    0.0,
    0.66666667,
    12.0,
    0.7,
    36.0,
    0.73333333,
    38.0,
    0.8,
    32.0,
    0.86666667,
    14.0,
    0.93333333,
    3.0,
    1.06666667,
    3.0,
  ]);
  static const reverseDepthStride = 2;

  /// Rows of (time, values...): 13 floats a row.
  static final opening = Float64List.fromList(const [
    0.4,
    318.77,
    606.97,
    318.77,
    250.36,
    320.22,
    250.36,
    323.13,
    250.36,
    323.13,
    606.97,
    320.22,
    606.97,
    0.46666667,
    314.4,
    620.07,
    320.22,
    260.54,
    327.5,
    264.91,
    331.87,
    269.28,
    324.59,
    615.7,
    320.22,
    618.61,
    0.53333333,
    253.27,
    621.52,
    295.48,
    267.82,
    308.58,
    282.38,
    353.7,
    314.4,
    311.49,
    620.07,
    279.47,
    636.08,
    0.6,
    142.64,
    644.81,
    251.81,
    276.56,
    279.47,
    301.3,
    382.81,
    339.14,
    273.64,
    669.56,
    171.76,
    637.53,
    0.66666667,
    24.74,
    582.22,
    196.5,
    278.01,
    235.8,
    298.39,
    423.57,
    400.28,
    234.34,
    703.03,
    66.96,
    605.51,
    0.73333333,
    -32.02,
    490.52,
    221.24,
    243.08,
    251.81,
    302.76,
    435.21,
    480.33,
    181.94,
    727.78,
    -1.46,
    550.2,
    0.8,
    -69.87,
    375.53,
    231.43,
    197.96,
    301.3,
    339.14,
    423.57,
    558.93,
    122.27,
    736.51,
    0.0,
    516.72,
    0.86666667,
    -65.5,
    275.1,
    276.56,
    158.66,
    347.88,
    372.62,
    413.38,
    598.23,
    71.32,
    714.68,
    5.82,
    489.07,
    0.93333333,
    -16.01,
    216.88,
    333.32,
    163.02,
    358.07,
    397.37,
    398.82,
    636.08,
    36.39,
    694.3,
    10.19,
    455.59,
    1.0,
    -4.37,
    197.96,
    366.8,
    179.03,
    369.71,
    420.66,
    391.54,
    665.19,
    18.92,
    684.11,
    16.01,
    439.58,
    1.06666667,
    10.19,
    189.22,
    382.81,
    189.22,
    372.62,
    427.93,
    382.81,
    671.01,
    10.19,
    671.01,
    18.92,
    427.93,
  ]);
  static const openingStride = 13;

  /// Rows of (time, values...): 13 floats a row.
  static final closing = Float64List.fromList(const [
    5.3,
    10.19,
    189.22,
    382.81,
    189.22,
    372.62,
    427.93,
    382.81,
    671.01,
    10.19,
    671.01,
    18.92,
    427.93,
    5.4,
    -17.47,
    267.82,
    368.26,
    237.26,
    368.26,
    420.66,
    391.54,
    660.82,
    20.38,
    682.66,
    16.01,
    443.94,
    5.46666667,
    -29.11,
    369.71,
    355.16,
    289.66,
    340.6,
    385.72,
    401.73,
    618.61,
    49.49,
    694.3,
    5.82,
    471.6,
    5.53333333,
    -13.1,
    477.42,
    330.41,
    342.06,
    317.31,
    362.43,
    410.47,
    576.4,
    82.97,
    707.4,
    0.0,
    499.26,
    5.6,
    23.29,
    592.41,
    328.96,
    359.52,
    334.78,
    393.0,
    416.29,
    483.24,
    135.37,
    707.4,
    55.31,
    611.33,
    5.66666667,
    123.72,
    665.19,
    353.7,
    365.34,
    360.98,
    387.18,
    397.37,
    411.92,
    183.4,
    700.12,
    142.64,
    666.64,
    5.8,
    315.86,
    606.97,
    317.31,
    250.36,
    318.77,
    250.36,
    323.13,
    250.36,
    323.13,
    606.97,
    318.77,
    606.97,
    5.96666667,
    318.77,
    606.97,
    318.77,
    250.36,
    320.22,
    250.36,
    323.13,
    250.36,
    323.13,
    606.97,
    320.22,
    606.97,
  ]);
  static const closingStride = 13;

  /// Rows of (time, values...): 9 floats a row.
  static final returnCover = Float64List.fromList(const [
    5.5666667,
    283.8,
    315.9,
    324.6,
    334.8,
    0.0,
    524.0,
    -42.2,
    505.1,
    5.6,
    257.6,
    296.9,
    331.9,
    353.7,
    16.0,
    595.3,
    -40.8,
    522.5,
    5.6666667,
    206.7,
    266.4,
    362.4,
    362.4,
    120.8,
    673.9,
    -16.0,
    542.9,
    5.7333333,
    154.3,
    247.4,
    377.0,
    337.7,
    221.2,
    679.7,
    5.8,
    573.5,
    5.8,
    112.1,
    246.0,
    362.4,
    302.8,
    279.5,
    650.6,
    32.0,
    592.4,
    5.9,
    77.1,
    250.4,
    329.0,
    260.5,
    312.9,
    615.7,
    61.1,
    604.1,
    5.9666667,
    68.4,
    251.8,
    323.1,
    251.8,
    323.1,
    607.0,
    68.4,
    607.0,
  ]);
  static const returnCoverStride = 9;

  /// Rows of (time, values...): 9 floats a row.
  static final frontCover = Float64List.fromList(const [
    0.4,
    68.4,
    251.8,
    323.1,
    251.8,
    323.1,
    607.0,
    68.4,
    607.0,
    0.4667,
    78.6,
    251.8,
    323.1,
    251.8,
    308.6,
    624.4,
    64.0,
    608.4,
    0.5333,
    103.3,
    253.3,
    299.8,
    262.0,
    248.9,
    647.7,
    53.9,
    608.4,
    0.6,
    144.1,
    259.1,
    257.6,
    267.8,
    141.2,
    652.1,
    40.8,
    604.1,
    0.6333,
    170.3,
    264.9,
    228.5,
    266.4,
    75.7,
    636.1,
    32.0,
    596.8,
  ]);
  static const frontCoverStride = 9;
}
