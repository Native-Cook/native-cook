import 'dart:math' as math;
import 'dart:ui';

/// The voice's levels at one moment: how warm the mood is, how much it listens and speaks, and
/// the clock its oscillations read.
class MoodMaskVoiceLevels {
  const MoodMaskVoiceLevels({
    this.mood = 0,
    this.listen = 0,
    this.speak = 0,
    this.osc = 0,
  });

  final double mood, listen, speak, osc;
}

/// Numbers and pure functions of time, the same as the Swift and Kotlin versions.
/// Loop (8 s): 0–1 rest; 1–3.4 listen (0.3 s fades); 3.4–4 warm; 3.8–6.4 speak (0.3 s fades);
/// 6.4–7.4 cool; 7.4–8 rest.
abstract final class MoodMaskVoiceMotion {
  static const loop = 8.0;
  static const faceWidth = 236.0;
  static const faceHeight = 354.0;

  /// A release resumes the loop here, at the reply.
  static const replyAt = 3.4;
  static const bars = 28;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double segment(double t, double a, double b) =>
      clamp((t - a) / (b - a));
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double cubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static MoodMaskVoiceLevels at(double t) => MoodMaskVoiceLevels(
    mood: cubic(segment(t, 3.4, 4)) * (1 - cubic(segment(t, 6.4, 7.4))),
    listen: smooth(segment(t, 1, 1.3)) * (1 - smooth(segment(t, 3.1, 3.4))),
    speak: smooth(segment(t, 3.8, 4.1)) * (1 - smooth(segment(t, 6.1, 6.4))),
    osc: t,
  );

  /// RN rounds each interpolated sRGB channel before drawing.
  static Color mix(int a, int b, double u) {
    int channel(int shift) {
      final start = (a >> shift) & 255, end = (b >> shift) & 255;
      return (start * (1 - u) + end * u).round();
    }

    return Color.fromARGB(255, channel(16), channel(8), channel(0));
  }
}
