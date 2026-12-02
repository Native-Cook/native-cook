import 'dart:math' as math;

/// Numbers and pure functions of time of Mist Glass Splash (Swift `MistGlassSplash`).
abstract final class MistGlassMotion {
  /// One period of the film, in seconds.
  static const loop = 8.0;

  /// The legible welcome: held under reduced motion and after a tap.
  static const welcome = 4.8;

  /// A drag maps the finger's x across the width to 0...[scrubSpan].
  static const scrubSpan = 7.4;

  /// Under this many points a release is a tap.
  static const tapSlop = 8.0;

  /// Held after a release, then eased back to rest by [settle], then the film restarts.
  static const hold = 2.0, settle = 2.6;

  /// The design canvas.
  static const width = 393.0, height = 852.0;

  /// Points of the ribbon's whole figure eight.
  static const ribbonSteps = 180;

  static double ease(double value) {
    final u = value < 0 ? 0.0 : (value > 1 ? 1.0 : value);
    return u * u * (3 - 2 * u);
  }

  /// Every value the frame draws at loop time [t] (Swift `draw(_:time:)`).
  static MistGlassPose pose(double t) {
    final reset = 1 - ease((t - 5.8) / 1.6);
    final lift = ease((t - 2.6) / 1.0) * reset;
    return MistGlassPose(
      trace: ease((t - .6) / 2.0) * reset,
      lift: lift,
      reveal: ease((t - 3.4) / .6) * (1 - ease((t - 5.8) / .5)),
      phase: ease((t - .6) / 6.8) * math.pi * 2,
      brand: ease((t - 1.8) / .6) * reset,
      side: 136 - 24 * lift,
      cy: 426 - 108 * lift,
    );
  }

  /// The ribbon's point [i] of [ribbonSteps]: a figure eight inside the tile.
  static double ribbonX(int i, double lift) =>
      196.5 + 35 * math.sin(_angle(i)) * (1 - .15 * lift);
  static double ribbonY(int i, double cy, double lift) =>
      cy + 20 * math.sin(2 * _angle(i)) * (1 - .15 * lift);
  static double _angle(int i) => i / ribbonSteps * math.pi * 2 - math.pi / 2;
}

class MistGlassPose {
  const MistGlassPose({
    required this.trace,
    required this.lift,
    required this.reveal,
    required this.phase,
    required this.brand,
    required this.side,
    required this.cy,
  });

  /// How much of the ribbon is drawn, 0...1.
  final double trace;

  /// The tile's rise and shrink, 0...1.
  final double lift;

  /// The welcome's fade and rise, 0...1.
  final double reveal;

  /// The mist's turn, 0...2π.
  final double phase;

  /// The wordmark's opacity.
  final double brand;

  /// The tile's side and centre y.
  final double side, cy;
}
