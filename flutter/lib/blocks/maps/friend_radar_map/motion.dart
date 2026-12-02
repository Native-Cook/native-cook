import 'dart:math' as math;

class FriendRadarMapFriend {
  const FriendRadarMapFriend(
    this.name,
    this.street,
    this.sooner,
    this.x,
    this.y,
    this.skew,
  );
  final String name, street, sooner;
  final double x, y, skew;
}

/// FriendRadarMapMotion.swift: the three friends, the eases and the frame of the 9 s loop.
abstract final class FriendRadarMapMotion {
  static const loop = 9.0;
  static const friends = [
    FriendRadarMapFriend(
      'ANASTASIA',
      'IS ON BERSON STREET NOW',
      'MEET HER 3 MIN SOONER',
      430,
      560,
      .16,
    ),
    FriendRadarMapFriend(
      'IGOR',
      'IS AT KILN AVENUE NOW',
      'MEET HIM 5 MIN SOONER',
      760,
      880,
      -.12,
    ),
    FriendRadarMapFriend(
      'DASHA',
      'IS BY PIER ROAD NOW',
      'MEET HER 2 MIN SOONER',
      330,
      1080,
      .08,
    ),
  ];
  static const glyphs = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#%&*+=?';

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double ease(double p) {
    final x = clamp(p);
    return x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  static double back(double p) {
    final x = clamp(p);
    return 1 + 2.5 * math.pow(x - 1, 3) + 1.5 * math.pow(x - 1, 2);
  }

  static double hash(double i) {
    final s = math.sin(i * 12.9898) * 43758.5453;
    return s - (s).floorToDouble();
  }

  static double random(double i) {
    final s = math.sin(i * 91.3458) * 47453.5453;
    return s - s.floorToDouble();
  }
}

/// One frame: the scripted loop time, seconds since the last change of friend, the hold fill.
class FriendRadarMapFrame {
  double time = 0, since = 10;
  int cur = 0, prev = 0;
  double fill = 0, burst = -10;

  int get labelIndex => since < .3 ? prev : cur;

  /// `Frame.at(t)`, keeping [fill] and [burst] (Swift's `mergingOrder`).
  void at(double t) {
    time = t % FriendRadarMapMotion.loop;
    final i = (time / 3).floor() % 3;
    since = time - i * 3;
    cur = i;
    prev = (i + 2) % 3;
  }

  /// The name shown and the scrambled text drawn over it.
  (String, String) decoded(bool reduced) {
    final out = !reduced && prev != cur && since < .3;
    final name = FriendRadarMapMotion.friends[out ? prev : cur].name;
    const g = FriendRadarMapMotion.glyphs;
    final text = StringBuffer();
    for (var i = 0; i < name.length; i++) {
      var ch = ' ';
      if (out) {
        final start = .03 + (name.length - 1 - i) * .025;
        if (since < start) {
          ch = name[i];
        } else if (since < start + .1) {
          ch =
              g[(FriendRadarMapMotion.hash(
                        i * 7 + (since * 30).floorToDouble(),
                      ) *
                      g.length)
                  .floor()];
        }
      } else {
        final start = .3 + i * .07;
        if (reduced || since >= start + .32) {
          ch = name[i];
        } else if (since >= start) {
          ch =
              g[(FriendRadarMapMotion.hash(
                        i * 13 + (since * 22).floorToDouble(),
                      ) *
                      g.length)
                  .floor()];
        }
      }
      text.write(ch);
    }
    return (name, text.toString());
  }
}
