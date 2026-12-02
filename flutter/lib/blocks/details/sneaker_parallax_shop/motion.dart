import 'dart:math' as math;
import 'dart:ui';

/// One pose of the shop: [q] the shoe in front (0..2, fractional while swiping), [e] how far
/// its card has opened into the detail header, [detail] the shoe that opens.
class SpsFrame {
  const SpsFrame({this.q = 0, this.e = 0, this.detail = 2});
  final double q, e;
  final int detail;

  SpsFrame mixed(SpsFrame other, double t) => SpsFrame(
    q: q + (other.q - q) * t,
    e: e + (other.e - e) * t,
    detail: other.detail,
  );
}

abstract final class SpsMotion {
  static const loop = 7.5;

  static double clamp(double x, [double lo = 0, double hi = 1]) =>
      math.min(hi, math.max(lo, x));
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  /// The script: swipe to the second and third shoe, open the third, close it, swipe back.
  static SpsFrame automatic(double time) {
    final t = math.max(0.0, time) % loop;
    final q =
        smooth((t - .67) / .48) +
        smooth((t - 1.82) / .53) -
        2 * smooth((t - 5.271933) / 1.2);
    final e = clamp((t - 3) / .5) * (1 - clamp((t - 4.5) / .5));
    return SpsFrame(q: q, e: e, detail: 2);
  }

  static double spring(double progress) {
    if (progress >= 1) return 1;
    final u = math.max(0.0, progress);
    const a = 5.15, b = 3.59;
    final end = 1 - math.exp(-a) * (math.cos(b) + a / b * math.sin(b));
    return (1 -
            math.exp(-a * u) * (math.cos(b * u) + a / b * math.sin(b * u))) /
        end;
  }
}

/// The page's fixed content, in its 393 x 852 design space.
abstract final class SpsLayout {
  static const names = ['Crimson Lift', 'Dune Runner', 'Prism Court'];
  static const prices = ['₹8,895', '₹11,897', '₹12,995'];
  static const colors = [0xE24C4C, 0xFAB960, 0x4D80F4];
  static const catalogSizes = [254.06, 256.54, 293.08];
  static const catalogCenters = [
    Offset(223.8, 403),
    Offset(218.4, 410.1),
    Offset(197.8, 391.8),
  ];
  static const catalogAngles = [8.4, 3.5, -31.0];
  static const detailCenters = [
    Offset(187.66, 179.67),
    Offset(185.09, 169.01),
    Offset(175.2, 172.3),
  ];
  static const detailAngles = [29.8, 24.9, -9.6];
  static const chips = ['All', 'Court', 'Run', 'Trail', 'Daily'];
  static const chipWidths = [61.0, 82.0, 70.0, 78.0, 74.0];
}
