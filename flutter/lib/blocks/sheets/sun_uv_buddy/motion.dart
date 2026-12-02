import 'dart:math' as math;

/// Layout of the reference sheet (402 × 874 pt; the canvas scales with the width), copy and colours.
abstract final class SunUvBuddyTheme {
  static const refW = 402.0;
  static const refH = 874.0;

  static const page = 0xF4F4F6,
      map = 0xC9CDD2,
      cardTop = 0xFFF8D9,
      cardBottom = 0xFFE9A6;
  static const ink = 0x1E1F24,
      grey = 0x8E9099,
      chip = 0xFFFFFF,
      chipOn = 0x24252B;
  static const sun = 0xFFD800, sunDeep = 0xFFC400, barLow = 0xEDEDF2;
  static const barMid = 0xFFE14D,
      barHigh = 0xFFB21E,
      green = 0x3CC665,
      yellow = 0xF7CF39;

  static const sheetY = 61.3, sheetR = 34.0, sheetBottom = 613.0;
  static const titleY = 84.6,
      titleSize = 19.0,
      placeY = 105.0,
      placeSize = 15.0;
  static const closeX = 370.0, closeY = 95.2, closeR = 20.0;
  static const chipsY = 148.0, chipsH = 35.0;
  static const chipsX = [-6.0, 74.0, 178.0, 262.0, 336.0];
  static const chipsW = [74.0, 98.0, 78.0, 68.0, 72.0];
  static const sunX = 198.8, sunY = 327.8, sunR = 84.0;
  static const headlineY = 446.0, headlineSize = 24.0;
  static const badgeX = 200.9, badgeY = 476.6, badgeR = 12.7;
  static const lineY = [512.5, 534.4];
  static const lineSize = 16.5;
  static const iconsY = 569.0;
  static const barsX0 = 20.4,
      barsW = 29.6,
      barsGap = 3.5,
      barsBottom = 765.6,
      barsLabelY = 787.5;
  static const barsH = [5.0, 26.8, 37.4, 48.0, 58.0, 68.0];
  static const learnY = 860.0;

  static const title = 'UV index',
      place = 'Riverside village',
      learn = 'What the UV index means';
  static const days = ['Today', 'Tomorrow', 'Thu, 2', 'Fri, 3', 'Sat, 4'];
  static const hours = [
    '09',
    '10',
    '11',
    '12',
    '13',
    '14',
    '15',
    '16',
    '17',
    '18',
    '19',
  ];
  static const List<List<double>> forecast = [
    [1.0, 2, 3, 4, 5, 5, 4, 3, 1, 0, 0],
    [1.0, 1, 2, 3, 4, 4, 3, 2, 1, 0, 0],
    [1.0, 1, 2, 3, 3, 3, 2, 1, 1, 0, 0],
    [0.0, 1, 1, 2, 3, 3, 2, 1, 1, 0, 0],
    [0.0, 1, 1, 1, 2, 2, 1, 1, 0, 0, 0],
  ];

  static (String, List<String>) words(double uv) {
    if (uv <= 0)
      return (
        'no UV at all',
        const ['The sun is going to bed.', 'Nothing to worry about now'],
      );
    if (uv <= 2)
      return (
        'low',
        const ['Barely any sun. Enjoy the day', 'without a second thought'],
      );
    if (uv <= 4)
      return (
        'moderate',
        const ['The sun is calm. But sunscreen', "and a cap won't hurt"],
      );
    return (
      'high',
      const ['Strong sun. Sunscreen, a cap', 'and some shade, please'],
    );
  }
}

typedef _T = SunUvBuddyTheme;

/// The script and the springs (Swift's `SunUvBuddyMotion`).
abstract final class SunUvBuddyMotion {
  static const loop = 9.0, resume = 2.0;
  static const restDay = 2, restHour = 3.0;
  static const toEvening = [1.0, 2.4], toNoon = [3.0, 3.9];
  static const today = 4.4,
      hourUp = [4.45, 5.0],
      thu = 6.6,
      hourDown = [6.6, 7.15];

  static double clamp01(double x) => math.min(1, math.max(0, x));
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double mix(double a, double b, double p) => a + (b - a) * p;
  static double easeInOut(double x) {
    final p = clamp01(x);
    return p < 0.5 ? 4 * p * p * p : 1 - math.pow(-2 * p + 2, 3) / 2;
  }

  static double smooth(double x) {
    final p = clamp01(x);
    return p * p * (3 - 2 * p);
  }

  static double spring(double tau, double response, double damping) {
    if (tau <= 0) return 0;
    final w = 2 * math.pi / response;
    final zw = damping * w;
    final wd = w * math.sqrt(1 - damping * damping);
    return 1 -
        math.exp(-zw * tau) *
            (math.cos(wd * tau) + (zw / wd) * math.sin(wd * tau));
  }

  /// The scripted hour and day change at loop time [t]: (hour, from, to, at).
  static (double, int, int, double) loopState(double t) {
    double hour;
    if (t < toNoon[0]) {
      hour = mix(3, 9, easeInOut(seg(t, toEvening[0], toEvening[1])));
    } else if (t < today) {
      hour = mix(9, 3, easeInOut(seg(t, toNoon[0], toNoon[1])));
    } else if (t < thu) {
      hour = mix(3, 4, easeInOut(seg(t, hourUp[0], hourUp[1])));
    } else {
      hour = mix(4, 3, easeInOut(seg(t, hourDown[0], hourDown[1])));
    }
    if (t >= today && t < thu) return (hour, 2, 0, today);
    if (t >= thu) return (hour, 0, 2, thu);
    return (hour, 2, 2, -10);
  }

  static double barValue(int i, int from, int to, double tau) {
    if (from == to) return _T.forecast[to][i];
    return mix(
      _T.forecast[from][i],
      _T.forecast[to][i],
      spring(tau - i * 0.035, 0.42, 0.62),
    );
  }

  static double uvAt(double hour, int from, int to, double tau) {
    final h = math.max(0.0, math.min(10.0, hour));
    final i = h.floor();
    final j = math.min(10, i + 1);
    return mix(barValue(i, from, to, tau), barValue(j, from, to, tau), h - i);
  }

  static double sizeFor(double uv) {
    if (uv <= 3) return mix(0.62, 1, smooth(uv / 3) * 0.6 + (uv / 3) * 0.4);
    return 1 + 0.06 * math.min(2, uv - 3);
  }
}

typedef _M = SunUvBuddyMotion;

/// Stepped like the reference's frame callback: the script, or after a touch the hour's spring and the
/// return to rest; the sun's size is a spring on top of either.
class SunUvBuddyDriver {
  double t = 0, last = -10, amb = 0;
  int mode = 0;
  double hour = 3, hourV = 0, hourAim = 3;
  bool dragging = false;
  int from = 2, to = 2;
  double at = -10;
  double size = 1, sizeV = 0, squishAt = -1;

  double step(double dt, double now, bool auto) {
    amb = (amb + dt) % _M.loop;
    var base = now;
    if (mode == 0) {
      if (auto) t = (t + dt) % _M.loop;
      final s = _M.loopState(t);
      hourV = dt > 0 ? _M.mix(hourV, (s.$1 - hour) / dt, 0.5) : 0;
      hour = s.$1;
      from = s.$2;
      to = s.$3;
      at = s.$4;
      base = t;
    } else {
      if (!dragging) {
        const k = 120.0;
        final c = 2 * 0.8 * math.sqrt(k);
        hourV += (-k * (hour - hourAim) - c * hourV) * dt;
        hour += hourV * dt;
      }
      if (auto && !dragging && now - last >= _M.resume) {
        if (to != 2) {
          from = to;
          to = 2;
          at = now;
        }
        hourAim = _M.restHour;
        if ((hour - _M.restHour).abs() < 0.01 && now - at > 0.9) {
          mode = 0;
          t = 7.6;
        }
      }
    }
    final uv = _M.uvAt(hour, from, to, base - at);
    const k = 170.0;
    final c = 2 * 0.32 * math.sqrt(k);
    sizeV += (-k * (size - _M.sizeFor(uv)) - c * sizeV) * dt;
    size += sizeV * dt;
    return base;
  }

  void takeOver(double now) {
    last = now;
    if (mode == 2) return;
    mode = 2;
    if (at > -9) at = now - (t - at);
    hourAim = hour.roundToDouble();
    hourV = 0;
  }

  bool pickDay(int day, double now) {
    if (day == to) return false;
    from = to;
    to = day;
    at = now;
    return true;
  }
}

/// What one frame draws.
class SunUvBuddyLive {
  double amb = 0,
      hour = 3,
      hourV = 0,
      tau = 10,
      size = 1,
      squish = -1,
      dayPress = 0;
  int from = 2, to = 2;
}
