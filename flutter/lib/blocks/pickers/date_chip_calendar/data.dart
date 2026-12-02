import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// One month of the grid. Days are serials: days since 1970-01-01 UTC.
class DccMonth {
  const DccMonth(this.title, this.first, this.offset, this.days);
  final String title;

  /// Serial of the 1st; weekday of the 1st (Sunday = 0); days in the month.
  final int first, offset, days;
  int get last => first + days - 1;

  static const names = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  /// [month] is 0-based, as in JavaScript.
  static int serial(int year, int month, int day) =>
      DateTime.utc(year, month + 1, day).millisecondsSinceEpoch ~/ 86400000;

  static List<DccMonth> months(int year, int month, int count) =>
      List.generate(count, (i) {
        final date = DateTime.utc(year, month + 1 + i);
        final days = DateTime.utc(date.year, date.month + 1, 0).day;
        return DccMonth(
          '${names[date.month - 1]} ${date.year}',
          serial(date.year, date.month - 1, 1),
          date.weekday % 7,
          days,
        );
      });

  static String formatDay(int value) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      value * 86400000,
      isUtc: true,
    );
    return '${names[date.month - 1].substring(0, 3)} ${date.day}';
  }

  static String formatRange(int start, int end) =>
      '${formatDay(start)} – ${formatDay(end)}';
}

/// The stay the demo books: Saltline Cottage, from November 2026.
abstract final class DccStay {
  static final months = DccMonth.months(2026, 10, 7);
  static const december = 1;
  static final today = DccMonth.serial(2026, 10, 24);
  static final blocked = [
    DccMonth.serial(2026, 11, 3),
    DccMonth.serial(2026, 11, 4),
    DccMonth.serial(2026, 11, 5),
    DccMonth.serial(2026, 11, 26),
    DccMonth.serial(2026, 11, 27),
  ];
  static final scriptStart = DccMonth.serial(2026, 11, 9);
  static final scriptEnd = DccMonth.serial(2026, 11, 21);
  static final scriptLabel = DccMonth.formatRange(scriptStart, scriptEnd);

  static const factValue = ['2', '4.9', '40 m'];
  static const factLabel = ['Bedrooms', 'Guest rating', 'To the water'];

  static const rate = 179, breakfast = 18;

  static final _totals = <int, String>{};

  static String totalLabel(int nights, bool breakfast) =>
      _totals[nights * 2 + (breakfast ? 1 : 0)] ??= () {
        final total = nights * (rate + (breakfast ? DccStay.breakfast : 0));
        final digits = total.toString();
        final out = StringBuffer();
        for (var i = 0; i < digits.length; i++) {
          if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
          out.write(digits[i]);
        }
        return '\$$out · $nights ${nights == 1 ? 'night' : 'nights'}';
      }();
}

/// One continuous rounded shape through the weeks of a month, written into a reused path.
class DccRange {
  final _pts = Float64List(16), _clean = Float64List(16);

  void _rounded(Path path, Float64List p, int n, double radius) {
    if (n < 3) return;
    for (var i = 0; i < n; i++) {
      final px = p[i * 2], py = p[i * 2 + 1];
      final j = (i + n - 1) % n, k = (i + 1) % n;
      final inX = px - p[j * 2], inY = py - p[j * 2 + 1];
      final outX = p[k * 2] - px, outY = p[k * 2 + 1] - py;
      final inLen = math.max(math.sqrt(inX * inX + inY * inY), .0001);
      final outLen = math.max(math.sqrt(outX * outX + outY * outY), .0001);
      final r = math.min(radius, math.min(inLen / 2, outLen / 2));
      final ax = px - inX / inLen * r, ay = py - inY / inLen * r;
      if (i == 0) {
        path.moveTo(ax, ay);
      } else {
        path.lineTo(ax, ay);
      }
      path.quadraticBezierTo(
        px,
        py,
        px + outX / outLen * r,
        py + outY / outLen * r,
      );
    }
    path.close();
  }

  void _pill(
    Path path,
    double x0,
    double x1,
    double top,
    double bottom,
    double radius,
  ) {
    _pts
      ..[0] = x0
      ..[1] = top
      ..[2] = x1
      ..[3] = top
      ..[4] = x1
      ..[5] = bottom
      ..[6] = x0
      ..[7] = bottom;
    _rounded(path, _pts, 4, radius);
  }

  /// The range from day [start] to the (fractional) day [head], clipped to [month], into [path].
  void build(
    Path path,
    double start,
    double head,
    DccMonth month,
    double cell,
    double row,
    double inset,
  ) {
    path.reset();
    if (start < 0) return;
    final first = month.first.toDouble(), offset = month.offset.toDouble();
    final lo = math.min(start, head), hi = math.max(start, head);
    final last = first + month.days - 1;
    if (hi < first || lo > last) return;
    final from = math.max(lo, first) - first + offset;
    final to = math.min(hi, last) - first + offset + 1;
    final rowA = (from / 7).floorToDouble();
    final rowB = ((to - .0001) / 7).floorToDouble();
    final xA = (from - rowA * 7) * cell, xB = (to - rowB * 7) * cell;
    final width = cell * 7;
    final radius = (row - inset * 2) / 2;
    final topA = rowA * row + inset, bottomA = (rowA + 1) * row - inset;
    final topB = rowB * row + inset, bottomB = (rowB + 1) * row - inset;
    if (rowA == rowB) return _pill(path, xA, xB, topA, bottomA, radius);
    if (rowB == rowA + 1 && xB <= xA + radius) {
      _pill(path, xA, width, topA, bottomA, radius);
      _pill(path, 0, xB, topB, bottomB, radius);
      return;
    }
    const n = 8;
    _pts
      ..[0] = xA
      ..[1] = topA
      ..[2] = width
      ..[3] = topA
      ..[4] = width
      ..[5] = topB - inset * 2
      ..[6] = xB
      ..[7] = topB - inset * 2
      ..[8] = xB
      ..[9] = bottomB
      ..[10] = 0
      ..[11] = bottomB
      ..[12] = 0
      ..[13] = bottomA + inset * 2
      ..[14] = xA
      ..[15] = bottomA + inset * 2;
    // Drops repeated points and points on a straight line, which would round into nothing.
    var m = 0;
    for (var i = 0; i < n; i++) {
      final j = (i + n - 1) % n, k = (i + 1) % n;
      final px = _pts[i * 2], py = _pts[i * 2 + 1];
      final qx = _pts[j * 2],
          qy = _pts[j * 2 + 1],
          rx = _pts[k * 2],
          ry = _pts[k * 2 + 1];
      final same = (px - qx).abs() < .01 && (py - qy).abs() < .01;
      final straight =
          ((qx - px).abs() < .01 && (px - rx).abs() < .01) ||
          ((qy - py).abs() < .01 && (py - ry).abs() < .01);
      if (!same && !straight) {
        _clean[m * 2] = px;
        _clean[m * 2 + 1] = py;
        m++;
      }
    }
    _rounded(path, _clean, m, radius);
  }
}
