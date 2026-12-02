import 'dart:math' as math;

abstract final class PixelTrophyUnlockTheme {
  static const recent = ['supernova', 'superstar', 'sorcerer'];
  static const titles = [
    ['STEP', 'SUPERNOVA'],
    ['STEP', 'SUPERSTAR'],
    ['STEP', 'SORCERER'],
  ];
  static const frames = [0x67e23c, 0x3d7bff, 0x3d7bff];
  static const grid = [
    'stepstar',
    'tenfold',
    'fastest',
    'momentum',
    'nightrun',
    'hillclimb',
    'streak',
    'superstar',
  ];
  static const names = [
    'Step Star',
    'Tenfold Triumph',
    'Fastest 1km',
    'Momentum Maker',
    'Night Owl',
    'Hill Seeker',
    'Week on Fire',
    'City Lights',
  ];
}

/// What one frame shows (PixelTrophyUnlockMotion.Channels).
class PixelTrophyChannels {
  double pulse = 0,
      colour = 0,
      fly = 0,
      shift = 0,
      bounce = 0,
      gone = 0,
      sweep = -1;
  bool earned = false;
}

abstract final class PixelTrophyUnlockMotion {
  static const loop = 8.0;
  static double clamp(double x) => math.min(1, math.max(0, x));
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double k) {
    final x = clamp(k);
    return x * x * (3 - 2 * x);
  }

  static double ease(double k) {
    final x = clamp(k);
    return x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  static double back(double k) {
    final x = clamp(k);
    return 1 + 2.4 * math.pow(x - 1, 3) + 1.4 * math.pow(x - 1, 2);
  }

  /// [a]: seconds since the unlock began (negative: none); [b]: since the relock began.
  static PixelTrophyChannels channels(
    double a,
    double b,
    PixelTrophyChannels into, [
    bool reduced = false,
  ]) {
    final pulse = a >= 0 && a < .3 ? math.sin(a / .3 * math.pi) : 0.0;
    var colour = smooth((a - .2) / .7),
        fly = ease((a - .95) / .9),
        shift = back((a - 1.25) / .62);
    final land = a - 1.85;
    final bounce = land >= 0 && land < .5
        ? math.sin(land * 18) * math.exp(-land * 9) * .06
        : 0.0;
    var earned = a >= 1.85;
    var gone = 0.0;
    if (b >= 0) {
      gone = smooth(b / .45);
      shift *= 1 - ease((b - .2) / .6);
      colour *= 1 - smooth(b / .6);
      if (b >= .4) earned = false;
      if (b > .8) fly = 0;
    }
    return into
      ..pulse = reduced ? 0 : pulse
      ..colour = colour
      ..fly = reduced ? 0 : fly
      ..shift = shift
      ..bounce = bounce
      ..gone = gone
      ..sweep = reduced ? -1 : (a >= .2 && a < 1 ? (a - .2) / .8 : -1)
      ..earned = earned;
  }

  static PixelTrophyChannels at(
    double t,
    PixelTrophyChannels into, [
    bool reduced = false,
  ]) => channels(t >= 1 ? t - 1 : -1, t >= 6.6 ? t - 6.6 : -1, into, reduced);
}

typedef _M = PixelTrophyUnlockMotion;

/// Haptics the clock asks for: 0 light, 1 medium, 2 success, 3 warning.
typedef PixelTrophyBuzz = void Function(int kind);

/// The loop and the finger (PixelTrophyUnlockClock); the Swift build's sounds are left out.
class PixelTrophyClock {
  PixelTrophyClock([this.buzz]);
  PixelTrophyBuzz? buzz;
  double time = 0, now = 0, last = -10, a0 = -100, b0 = -100;
  int shake = -1;
  double shakeAt = -10;
  bool _landed = false;
  final channels = _M.channels(-1, -1, PixelTrophyChannels());
  bool autoPlaying = false;
  double _a = -1, _b = -1;

  void step(double dt, bool auto, bool reduced) {
    now += math.min(.5, math.max(0, dt));
    var a = -1.0, b = -1.0;
    autoPlaying = auto && now - last >= 2 && a0 < -50;
    if (autoPlaying) {
      time = (time + dt) % _M.loop;
      a = time >= 1 ? time - 1 : -1;
      b = time >= 6.6 ? time - 6.6 : -1;
    } else {
      a = a0 > -50 ? now - a0 : -1;
      b = b0 > -50 ? now - b0 : -1;
      if (b > 1.4) {
        a0 = -100;
        b0 = -100;
      }
    }
    _a = a;
    _b = b;
    final c = _M.channels(a, b, channels, reduced);
    if (c.earned && !_landed && a0 > -50) buzz?.call(2);
    _landed = c.earned;
  }

  /// Whether the next frame can differ from this one.
  bool moving(bool auto) =>
      autoPlaying ||
      auto && a0 < -50 ||
      a0 > -50 && (_a < 2.35 || (_b >= 0 && _b < 1.45)) ||
      now - shakeAt < .45 ||
      now - last < 2;

  void tap(int? index) {
    last = now;
    if (index == null) return;
    if (index == 1) {
      if (!channels.earned && a0 < -50) {
        a0 = now;
        b0 = -100;
        buzz?.call(1);
      } else if (channels.earned) {
        if (a0 < -50) a0 = now - 3;
        b0 = now;
        buzz?.call(0);
      }
    } else if (index != 0) {
      shake = index;
      shakeAt = now;
      buzz?.call(3);
    }
  }
}
