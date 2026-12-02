import 'dart:typed_data';

/// Swift's `AgentStatusPill` numbers: four 2.2 s steps, each look and label cross-fading over its
/// last 0.4 s; ticks appear 0.2 s before each boundary and clear over 8.4–8.8 s.
abstract final class AgentStatusPillMotion {
  static const loop = 8.8;
  static const step = 2.2;
  static const fade = .4;

  /// Reduce Motion and `autoPlay: false` hold the reference's initial clock.
  static const rest = .6;

  static const pillWidth = 300.0;
  static const pillHeight = 84.0;

  static const labels = ['Thinking…', 'Searching…', 'Planning…', 'Writing…'];
  static const rows = [
    'Reading your request',
    'Searching flights and stays',
    'Planning a three-day route',
    'Writing your itinerary',
  ];

  static double smooth(double value) {
    final x = value < 0 ? 0.0 : (value > 1 ? 1.0 : value);
    return x * x * (3 - 2 * x);
  }

  /// The four material / label weights at [time], written into [out].
  static void modes(double time, Float64List out) {
    final index = (time / step).floor();
    final local = time - index * step;
    final w = smooth((local - (step - fade)) / fade);
    out.fillRange(0, 4, 0);
    out[index % 4] += 1 - w;
    out[(index + 1) % 4] += w;
  }

  static bool active(int i, double time) =>
      time >= i * step && time < (i + 1) * step;
  static bool reached(int i, double time) => time >= i * step;
  static bool done(int i, double time) => time > (i + 1) * step - fade / 2;
  static double clear(double time) => smooth((time - (loop - fade)) / fade);

  /// The spinner turns eight times a loop (radians).
  static double spin(double time) => time / loop * 2 * 3.141592653589793 * 8;

  /// Where a tap on the pill jumps: the current step's fade.
  static double skip(double time) {
    final next = ((time / step).floor() + 1) * step - fade;
    return next > time ? next % loop : time;
  }
}
