import 'dart:math' as math;

import '../../../shared/paint_kit.dart';

/// The weather of one hour: the clay scene's parameters.
class StormCloudWeatherWeather {
  StormCloudWeatherWeather(
    this.r,
    this.g,
    this.b,
    this.moon,
    this.sun,
    this.bolt,
    this.rain,
    this.puff,
  );
  double r, g, b, moon, sun, bolt, rain, puff;
}

class StormCloudWeatherCopy {
  const StormCloudWeatherCopy(
    this.label,
    this.temp,
    this.wind,
    this.humidity,
    this.sky,
  );
  final String label;
  final int temp, wind, humidity;
  final String sky;
}

/// One drawn moment: which hour the scene is leaving and reaching, how far, the camera's turn, the
/// drops' clock, the cloud banks' phase and the lightning.
class StormCloudWeatherFrame {
  int from = 0, to = 0;
  double m = 1, yaw = 0, time = 0, phase = 0, flash = 0;
  final weather = StormCloudWeatherWeather(0, 0, 0, 0, 0, 0, 0, 0);

  /// Fills [weather] with the blend of the two hours.
  void blend() => StormCloudWeatherMotion.blend(from, to, m, weather);

  int number(int Function(StormCloudWeatherCopy c) key) {
    final copy = StormCloudWeatherMotion.copy;
    return (StormCloudWeatherMotion.mix(
              key(copy[from]).toDouble(),
              key(copy[to]).toDouble(),
              m,
            ) +
            .5)
        .floor();
  }
}

/// Values and cubic segments translated directly from the RN worklet script (Swift's
/// `StormCloudWeatherMotion`).
abstract final class StormCloudWeatherMotion {
  static const loop = 9.0;
  static const morph = 0.8;

  static final states = [
    StormCloudWeatherWeather(0.21, 0.22, 0.26, 1, 0, 1, 1, 0),
    StormCloudWeatherWeather(0.86, 0.89, 0.95, 0, 0, 0, 1, 0.6),
    StormCloudWeatherWeather(0.95, 0.96, 0.99, 0, 1, 0, 0, 1),
  ];

  static const copy = [
    StormCloudWeatherCopy('Now', 26, 14, 82, 'Thunderstorm'),
    StormCloudWeatherCopy('2:00', 28, 9, 74, 'Showers'),
    StormCloudWeatherCopy('4:00', 34, 6, 52, 'Partly sunny'),
  ];

  static double mix(double a, double b, double k) => a + (b - a) * k;

  static double ease(double k) {
    final x = clamp01(k);
    return x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  static void blend(int from, int to, double k, StormCloudWeatherWeather out) {
    final a = states[from], b = states[to];
    out
      ..r = mix(a.r, b.r, k)
      ..g = mix(a.g, b.g, k)
      ..b = mix(a.b, b.b, k)
      ..moon = mix(a.moon, b.moon, k)
      ..sun = mix(a.sun, b.sun, k)
      ..bolt = mix(a.bolt, b.bolt, k)
      ..rain = mix(a.rain, b.rain, k)
      ..puff = mix(a.puff, b.puff, k);
  }

  /// The scripted loop at [t] seconds.
  static void at(double t, StormCloudWeatherFrame f, [bool reduced = false]) {
    f
      ..from = 0
      ..to = 0
      ..m = 1;
    if (t >= 8) {
      f
        ..from = 2
        ..to = 0
        ..m = ease((t - 8) / morph);
    } else if (t >= 5.6) {
      f
        ..from = 1
        ..to = 2
        ..m = ease((t - 5.6) / morph);
    } else if (t >= 2.6) {
      f
        ..from = 0
        ..to = 1
        ..m = ease((t - 2.6) / morph);
    }
    f
      ..time = t
      ..phase = t
      ..yaw = reduced ? 0 : 0.32 * math.sin(2 * math.pi * t / loop)
      ..flash = reduced
          ? 0
          : math.exp(-math.pow((t - 1.2) / 0.06, 2)) +
                0.6 * math.exp(-math.pow((t - 1.38) / 0.05, 2));
  }
}

typedef _M = StormCloudWeatherMotion;

/// The live clock (Swift's `StormCloudWeatherClock`): the script while nobody touches, else picks,
/// a sprung camera turn and lightning at seeded random intervals. Sounds are not played.
class StormCloudWeatherClock {
  double now = 0, time = 0, last = -10;
  int from = 0, to = 0;
  double morphAt = -10, m = 1, flash = 0, nextFlash = 1.2;
  double yaw = 0, velocity = 0, startYaw = 0;
  bool held = false;
  int _flashes = 0;

  /// Advances by [raw] seconds of wall time and fills [f].
  void sample(
    double raw, {
    required bool auto,
    required bool reduced,
    required StormCloudWeatherFrame f,
  }) {
    // Wall time drives the script; only physics clamps dt.
    final elapsed = math.min(0.5, math.max(0.0, raw));
    final dt = math.min(elapsed, 0.05);
    now += elapsed;
    final scripted = auto && !held && now - last >= 2;
    if (scripted) {
      time = (time + elapsed) % _M.loop;
      _M.at(time, f, reduced);
      from = f.from;
      to = f.to;
      m = f.m;
      flash = f.flash;
      yaw = f.yaw;
    } else {
      m = reduced ? 1 : _M.ease((now - morphAt) / _M.morph);
      if (to == 0 && !reduced && now > nextFlash) {
        nextFlash = now + 3.2 + 2 * hash01(41, _flashes++);
        flash = 1;
      }
      flash *= math.exp(-dt * 9);
      if (!held) {
        velocity += (-120 * yaw - 2 * math.sqrt(120) * 0.35 * velocity) * dt;
        yaw += velocity * dt;
      }
    }
    f
      ..from = from
      ..to = to
      ..m = m
      ..yaw = yaw
      ..time = time + (auto ? 0 : now)
      ..phase = auto ? time : now
      ..flash = to == 0 ? flash : 0;
  }

  /// Whether the turn has settled (reduced motion then stops the clock).
  bool get still =>
      !held &&
      yaw.abs() < 1e-4 &&
      velocity.abs() < 1e-3 &&
      now - morphAt >= _M.morph;

  /// Picks hour [i]; returns whether it changed.
  bool pick(int i, {required bool reduced}) {
    last = now;
    if (i == to) return false;
    from = m >= 0.5 ? to : from;
    to = i;
    morphAt = now;
    m = reduced ? 1 : 0;
    nextFlash = now + 1.2;
    return true;
  }

  void began() {
    held = true;
    startYaw = yaw;
    last = now;
  }

  void changed(double translation) {
    last = now;
    yaw = math.max(-0.9, math.min(0.9, startYaw + translation / 220));
  }

  void ended(double velocity) {
    held = false;
    this.velocity = velocity / 220;
    last = now;
  }
}
