import 'dart:math' as math;
import 'dart:typed_data';

/// One band of the day.
class DaypartWeatherBand {
  const DaypartWeatherBand({
    required this.label,
    required this.spoken,
    required this.hours,
    required this.temp,
    required this.feels,
    required this.condition,
    required this.note,
    required this.stats,
    required this.colors,
    required this.ink,
  });

  final String label, spoken, hours, temp, feels, condition, note;
  final List<(String, String)> stats;
  final List<int> colors;
  final int ink;

  static const bands = [
    DaypartWeatherBand(
      label: 'MORNING',
      spoken: 'Morning, minus 1 degree, sunny',
      hours: '6–11 AM',
      temp: '−1°',
      feels: 'Feels −4°',
      condition: 'Sunny',
      note: 'Clear and crisp until noon',
      stats: [('WIND', 'E 7 mph'), ('HUMIDITY', '91%'), ('PRECIP', '0%')],
      colors: [0xEDC897, 0xE3BB88, 0xD9AB79],
      ink: 0x5A2F1F,
    ),
    DaypartWeatherBand(
      label: 'DAY',
      spoken: 'Day, plus 3 degrees, partly cloudy',
      hours: '11 AM–5 PM',
      temp: '+3°',
      feels: 'Feels +1°',
      condition: 'Partly Cloudy',
      note: 'Clouds drift in after lunch',
      stats: [('WIND', 'N 5 mph'), ('HUMIDITY', '45%'), ('PRECIP', '10%')],
      colors: [0xE2A472, 0xDB9864, 0xCE8858],
      ink: 0x47210F,
    ),
    DaypartWeatherBand(
      label: 'EVENING',
      spoken: 'Evening, plus 1 degree, light rain',
      hours: '5–10 PM',
      temp: '+1°',
      feels: 'Feels −2°',
      condition: 'Light Rain',
      note: 'Showers ease off by nine',
      stats: [('WIND', 'W 12 mph'), ('HUMIDITY', '88%'), ('PRECIP', '70%')],
      colors: [0xBA7465, 0xB1695A, 0xA15D52],
      ink: 0xFFF2E6,
    ),
    DaypartWeatherBand(
      label: 'NIGHT',
      spoken: 'Night, minus 2 degrees, light snow',
      hours: '10 PM–6 AM',
      temp: '−2°',
      feels: 'Feels −6°',
      condition: 'Light Snow',
      note: 'Flurries settle before dawn',
      stats: [('WIND', 'NW 9 mph'), ('HUMIDITY', '84%'), ('PRECIP', '60%')],
      colors: [0x6B4D51, 0x5F4346, 0x4E363B],
      ink: 0xF7E9DD,
    ),
  ];
}

/// Pure motion of the bands (the Swift `DaypartWeatherBandsMotion`), spring overshoot included.
abstract final class DaypartWeatherBandsMotion {
  static const loop = 8.0;
  static const tau = 2 * math.pi;
  static const omega = tau / .45;
  static const damping = .78;
  static const move = .65;

  /// The tap / release spring (response 0.45 s, damping fraction 0.78).
  static const stiffness = omega * omega;

  /// Band height when closed, and the room under the open band.
  static const closed = 72.0;

  static double seg(double value, double a, double b) =>
      ((value - a) / (b - a)).clamp(0.0, 1.0);
  static double easeOutCubic(double v) => 1 - math.pow(1 - v, 3).toDouble();
  static double inOutQuad(double v) =>
      v < .5 ? 2 * v * v : 1 - math.pow(-2 * v + 2, 2) / 2;

  static double wrap(double t) {
    final r = t.remainder(loop);
    return r < 0 ? r + loop : r;
  }

  static double fract(double v) => v - v.floorToDouble();
  static double hash(int index) =>
      fract(math.sin(index * 12.9898 + 1.7) * 43758.5453);

  static double springStep(double s) {
    final wd = omega * math.sqrt(1 - damping * damping);
    return 1 -
        math.exp(-damping * omega * s) *
            (math.cos(wd * s) + (damping * omega / wd) * math.sin(wd * s));
  }

  static double handoff(double s) {
    if (s <= 0) return 0;
    if (s >= move) return 1;
    return springStep(s) + (1 - springStep(move)) * (s / move);
  }

  /// The loop's weights at [t] into [out]: each band holds two seconds, then hands over.
  static void autoWeights(double t, Float64List out) {
    final k = (t / 2).floor() % 4;
    final progress = handoff(t - k * 2 - 1.35);
    out.fillRange(0, 4, 0);
    out[k] = 1 - progress;
    out[(k + 1) % 4] += progress;
  }

  static void tentWeights(double focus, Float64List out) {
    for (var i = 0; i < 4; i++) {
      out[i] = math.max(0, 1 - (focus - i).abs());
    }
  }

  static double rubber(double focus) {
    if (focus < 0) {
      final over = -focus;
      return -(over * .55) / (1 + over * 1.2);
    }
    if (focus > 3) {
      final over = focus - 3;
      return 3 + (over * .55) / (1 + over * 1.2);
    }
    return focus;
  }

  static int dominant(Float64List w) {
    var best = 0;
    for (var i = 1; i < 4; i++) {
      if (w[i] > w[best]) best = i;
    }
    return best;
  }

  /// Top of each band in the stack, into [out].
  static void tops(Float64List w, double openHeight, Float64List out) {
    var y = 0.0;
    for (var i = 0; i < 4; i++) {
      out[i] = y;
      y += closed + (openHeight - closed) * w[i];
    }
  }
}
