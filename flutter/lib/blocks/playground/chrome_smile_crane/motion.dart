/// Loop and timing of Chrome Smile Crane, as in the Swift block. Every frame is a pure
/// function of the loop time `t`: the claw rides left, drops, grips the sunglasses smile,
/// carries it back and lets it fall into the prize window, where it fades and reappears.
abstract final class CraneMotion {
  static const double loop = 8;
  static const double width = 393, height = 852;

  /// The claw's rest position, also where a finger's guidance blends back to.
  static const double restX = 260, restY = 426;

  /// Swift's quintic smoothstep.
  static double smooth(double value) {
    final u = value < 0 ? 0.0 : (value > 1 ? 1.0 : value);
    return u * u * u * (10 + u * (-15 + 6 * u));
  }

  static double seg(double t, double a, double b) => smooth((t - a) / (b - a));
}

/// One frame's inputs: loop time and the guiding finger (design points), blended by Swift's
/// `strength` into the claw's x.
class CraneFrame {
  double t = 0;
  double tx = CraneMotion.restX;
  double ty = CraneMotion.restY;
  bool touching = false;
}
