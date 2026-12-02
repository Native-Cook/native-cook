import 'dart:math' as math;
import 'dart:ui';

/// The loop and the map's layout. Double precision and the exact polynomial/phase boundaries of
/// the source.
abstract final class QuestMapUnrollMotion {
  static const loop = 9.0;
  static const current = 2.0;
  static const names = [
    'Intro to spells',
    'Stone bridge',
    'Pumpkin patch',
    'Crystal cave',
    'Giant mushroom',
    'Wizard tower',
  ];
  static const stars = [3, 3, 2, 0, 0, 0];

  /// The levels on the 900 x 1300 page.
  static const landmarks = [
    (316.0, 1160.0),
    (599.0, 945.0),
    (319.0, 750.0),
    (606.0, 595.0),
    (318.0, 412.0),
    (555.0, 261.0),
  ];

  static double clamp(double x) => math.min(1, math.max(0, x));

  static double smoother(double k) {
    final x = clamp(k);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  static double backOut(double k) {
    final x = clamp(k) - 1;
    return 1 + 3.2 * x * x * x + 2.2 * x * x;
  }

  /// The loop at [time]: unroll 0.6–2.4 s, the wisp flies to the next level 3–4.2 s, its card
  /// shows 4.3–6 s, the map rolls up 6.6–8.2 s.
  static void at(double time, QuestMapUnrollFrame f) {
    final t = time % loop;
    f
      ..u = 0
      ..wisp = current
      ..t = time
      ..card = 0
      ..level = 3;
    if (t >= .6 && t < 2.4) {
      f.u = smoother((t - .6) / 1.8);
    } else if (t >= 2.4 && t < 6.6) {
      f.u = 1;
    } else if (t >= 6.6 && t < 8.2) {
      f.u = 1 - smoother((t - 6.6) / 1.6);
    }
    if (t >= 3 && t < 6.6) f.wisp = current + smoother((t - 3) / 1.2);
    if (t >= 4.3 && t < 6)
      f.card = smoother((t - 4.3) / .4) * (1 - smoother((t - 5.6) / .4));
  }
}

class QuestMapUnrollFrame {
  double u = 0, wisp = QuestMapUnrollMotion.current, t = 0, card = 0;
  int level = 3;
}

class QuestMapUnrollGeometry {
  QuestMapUnrollGeometry(this.size, this.top, this.bottom) {
    final mw = size.width - 40;
    final mh = (mw * 1300 / 900).roundToDouble();
    final sc = math.min(1.0, (size.height - top - 96 - bottom - 120) / mh);
    final w = (mw * sc).roundToDouble(), h = (mh * sc).roundToDouble();
    final x = ((size.width - w) / 2).roundToDouble(), y = top + 96;
    rect = Rect.fromLTWH(x, y, w, h);
    nodes = [
      for (final (nx, ny) in QuestMapUnrollMotion.landmarks)
        Offset(x + nx / 900 * w, y + ny / 1300 * h),
    ];
  }

  final Size size;
  final double top, bottom;
  late final Rect rect;
  late final List<Offset> nodes;

  Offset along(double f) {
    final i = math.max(0, math.min(nodes.length - 2, f.floor()));
    final k = QuestMapUnrollMotion.clamp(f - i);
    final a = nodes[i], b = nodes[i + 1];
    final bend = math.sin(k * math.pi) * 18 * (i.isOdd ? 1 : -1);
    return Offset(a.dx + (b.dx - a.dx) * k + bend, a.dy + (b.dy - a.dy) * k);
  }

  bool sameAs(Size s, double t, double b) =>
      s == size && t == top && b == bottom;
}
