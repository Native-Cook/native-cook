import 'dart:math' as math;

import '../../../shared/paint_kit.dart';

/// One photo of an album: its bundled file (keyed by the source's Unsplash id) and its main colour,
/// shown under the photo and as its smudge behind the frosted front.
class TripAlbumFolderPhoto {
  const TripAlbumFolderPhoto(this.id, this.tint);
  final String id;
  final int tint;
}

/// The flag on the postage stamp.
enum TripAlbumFolderFlag {
  /// A red disc on white.
  disc,

  /// A red cross edged in white on blue.
  cross,
}

/// The second sticker.
enum TripAlbumFolderEmblem {
  /// A red shrine gate.
  gate,

  /// Two snowy peaks.
  peak,
}

class TripAlbumFolderAlbum {
  const TripAlbumFolderAlbum({
    required this.title,
    required this.count,
    required this.photos,
    this.flag = TripAlbumFolderFlag.disc,
    this.emblem = TripAlbumFolderEmblem.gate,
  });

  final String title;
  final int count;

  /// Four photos, left to right.
  final List<TripAlbumFolderPhoto> photos;
  final TripAlbumFolderFlag flag;
  final TripAlbumFolderEmblem emblem;

  static const samples = [
    TripAlbumFolderAlbum(
      title: 'Japan 2024',
      count: 83,
      photos: [
        TripAlbumFolderPhoto('1540959733332-eab4deabeeaf', 0x4e8690),
        TripAlbumFolderPhoto('1493976040374-85c8e12f0c0e', 0x5b5353),
        TripAlbumFolderPhoto('1441974231531-c6227db76b6e', 0x645f3d),
        TripAlbumFolderPhoto('1519681393784-d120267933ba', 0x3b4a66),
      ],
    ),
    TripAlbumFolderAlbum(
      title: 'Iceland 2023',
      count: 124,
      photos: [
        TripAlbumFolderPhoto('1433086966358-54859d0ed716', 0x58683f),
        TripAlbumFolderPhoto('1531366936337-7c912a4589a7', 0x4e5c80),
        TripAlbumFolderPhoto('1504829857797-ddff29c27927', 0x8e9da3),
        TripAlbumFolderPhoto('1470071459604-3b5ec3a7fe05', 0x6e756c),
      ],
      flag: TripAlbumFolderFlag.cross,
      emblem: TripAlbumFolderEmblem.peak,
    ),
  ];
}

/// A photo or sticker's place in a flip.
enum TripAlbumFolderRole { hidden, leaving, entering }

/// Swift's `Metrics`: the 340 × 400 component's numbers and the flip's timings.
abstract final class TripAlbumFolderMotion {
  static const width = 340.0;
  static const height = 400.0;

  static const folderX = 44.0;
  static const folderY = 96.0;
  static const folderW = 252.0;
  static const folderH = 190.0;

  /// Y of the two embossed lines.
  static const lines = [160.0, 172.0];

  /// Top of the title, measured from the top of the component.
  static const textY = 310.0;
  static const textShift = 6.0;

  static const photoW = 104.0;
  static const photoH = 132.0;
  static const photoBorder = 6.0;
  static const photoRadius = 18.0;

  /// Each photo at rest: centre x from the folder's centre, top from the folder's top, degrees.
  static const rest = [
    (x: -100.0, y: 12.0, r: -11.0),
    (x: -52.0, y: -38.0, r: -3.0),
    (x: 36.0, y: -27.0, r: 5.0),
    (x: 102.0, y: 4.0, r: 9.0),
  ];

  /// What a full press adds to that.
  static const lift = [
    (x: -16.0, y: -20.0, r: -7.0),
    (x: -10.0, y: -30.0, r: -4.0),
    (x: 10.0, y: -30.0, r: 4.0),
    (x: 18.0, y: -22.0, r: 8.0),
  ];

  /// Back to front: the outer photos lie over their neighbours.
  static const drawOrder = [2, 1, 0, 3];
  static const dropPull = .45;
  static const dropY = 44.0;
  static const dropScale = .92;

  static const folderGrow = .04;
  static const photoGrow = .03;
  static const stickerGrow = .07;

  /// Opacity of a photo's smudge on the frosted front.
  static const smudge = .16;

  /// The two stickers on the folder: centre, degrees, and what a full press adds.
  static const stickers = [
    (x: 64.0, y: 78.0, r: -8.0, dx: -3.0, dy: -5.0, dr: -4.0),
    (x: 188.0, y: 112.0, r: 8.0, dx: 4.0, dy: -6.0, dr: 5.0),
  ];

  // The flip, in seconds from its start.
  static const dropTime = .26;
  static const dropStagger = .03;
  static const riseAt = .3;
  static const riseStagger = .07;
  static const riseStiffness = 180.0;
  static const riseDamping = 16.0;
  static const peelTime = .16;
  static const peelGrow = .15;
  static const stickAt = [.5, .62];
  static const stickFade = .1;
  static const stickGrow = .4;
  static const stickStiffness = 300.0;
  static const stickDamping = 18.0;
  static const textOut = .2;
  static const textAt = .26;
  static const textIn = .3;

  /// A second flip is ignored until this one has settled.
  static const flipTime = 1.2;

  /// Seconds after a flip's start until nothing of it moves any more.
  static const flipSettled = 2.0;

  /// Length of the cross-fade that replaces the flip under reduced motion.
  static const fadeTime = .25;

  /// A press shorter than this is a tap.
  static const tapWindow = .3;

  // autoPlay (seconds into one album's turn): a long press, then a tap that flips to the next album.
  static const pressAt = .8;
  static const releaseAt = 2.8;
  static const tapAt = 3.4;
  static const tapHold = .12;

  /// One loop goes through the default two albums and is back at the first.
  static const loop = 10.0;
  static const cycle = loop / 2;

  /// After a touch the loop waits this long, then starts over from the first album.
  static const resumeAfter = 2.0;

  // The press spring (mass 1, stiffness 210, damping 17).
  static const pressStiffness = 210.0;
  static const pressDamping = 17.0;

  /// Where a spring of mass 1 released at 0 towards 1 is after [t] seconds.
  static double settle(double t, double stiffness, double damping) {
    if (t <= 0) return 0;
    final omega = math.sqrt(stiffness), decay = damping / 2;
    final ring = math.sqrt(omega * omega - decay * decay);
    return 1 -
        math.exp(-decay * t) *
            (math.cos(ring * t) + decay / ring * math.sin(ring * t));
  }

  /// Ease-in that first backs up a little: the photos lift before they drop.
  static double backIn(double t) => t * t * (2.2 * t - 1.2);

  static double smooth(double t) => t * t * (3 - 2 * t);

  static double mix(double a, double b, double t) => a + (b - a) * t;
}

typedef _M = TripAlbumFolderMotion;

/// Swift's `Motion`: the press spring, restarted from its value and speed at every change, and the
/// flip (album left, album shown, when it began). Times are on whatever clock the caller keeps.
class TripAlbumFolderModel {
  double pressFrom = 0, pressTo = 0, pressSpeed = 0, pressStart = -1000;
  int from = 0, to = 0;
  double flipStart = -1000;

  void copyFrom(TripAlbumFolderModel o) {
    pressFrom = o.pressFrom;
    pressTo = o.pressTo;
    pressSpeed = o.pressSpeed;
    pressStart = o.pressStart;
    from = o.from;
    to = o.to;
    flipStart = o.flipStart;
  }

  void reset() {
    pressFrom = pressTo = pressSpeed = 0;
    pressStart = flipStart = -1000;
    from = to = 0;
  }

  /// Moves every stored time by [dt] (from loop time onto the engine's clock).
  void shift(double dt) {
    pressStart += dt;
    flipStart += dt;
  }

  /// The underdamped press spring's offset from `pressTo` and its speed, [time] after it started.
  (double, double) _spring(double time) {
    final x0 = pressFrom - pressTo;
    if (time <= 0) return (x0, pressSpeed);
    const w0 = 14.491376746189438; // sqrt(210)
    const zeta = _M.pressDamping / (2 * w0);
    final w1 = w0 * math.sqrt(1 - zeta * zeta);
    final b = (pressSpeed + zeta * w0 * x0) / w1;
    final e = math.exp(-zeta * w0 * time),
        c = math.cos(w1 * time),
        s = math.sin(w1 * time);
    final x = e * (x0 * c + b * s);
    final v = e * (-zeta * w0 * (x0 * c + b * s) + w1 * (b * c - x0 * s));
    return (x, v);
  }

  double press(double now) => pressTo + _spring(now - pressStart).$1;

  bool pressSettled(double now) {
    final (x, v) = _spring(now - pressStart);
    return x.abs() < 1e-4 && v.abs() < 1e-3;
  }

  void setPress(double target, double now) {
    final (x, v) = _spring(now - pressStart);
    pressFrom = pressTo + x;
    pressSpeed = v;
    pressTo = target;
    pressStart = now;
  }

  void flip(int album, double now) {
    from = to;
    to = album;
    flipStart = now;
  }

  TripAlbumFolderRole role(int album) => album == to
      ? TripAlbumFolderRole.entering
      : album == from
      ? TripAlbumFolderRole.leaving
      : TripAlbumFolderRole.hidden;

  /// The self-playing script at loop time [t] (0 <= t < loop) for [albums] albums, on the loop's own
  /// clock: replayed from one loop earlier, so the state at t = 0 is the steady one the loop ends in.
  void scripted(double t, int albums) {
    reset();
    for (var c = -2; c < 2; c++) {
      final start = c * _M.cycle;
      final events = [
        (start + _M.pressAt, 1.0, false),
        (start + _M.releaseAt, 0.0, false),
        (start + _M.tapAt, 1.0, false),
        (start + _M.tapAt + _M.tapHold, 0.0, true),
      ];
      for (final (at, target, flips) in events) {
        if (at > t) return;
        setPress(target, at);
        if (flips) flip((to + 1) % albums, at);
      }
    }
  }
}

/// Everything the painter needs from one moment: the model, the time on its clock, the press.
class TripAlbumFolderFrame {
  final model = TripAlbumFolderModel();
  double t = 0;
  double press = 0;
  bool reduced = false;

  double get since => t - model.flipStart;

  /// 0 down in the folder … 1 standing at rest; the spring carries it a little past 1 on the way up.
  double rise(TripAlbumFolderRole role, int slot) {
    switch (role) {
      case TripAlbumFolderRole.hidden:
        return 0;
      case TripAlbumFolderRole.leaving:
        if (reduced) return 1;
        return 1 -
            _M.backIn(clamp01((since - slot * _M.dropStagger) / _M.dropTime));
      case TripAlbumFolderRole.entering:
        if (reduced) return 1;
        return _M.settle(
          since - _M.riseAt - slot * _M.riseStagger,
          _M.riseStiffness,
          _M.riseDamping,
        );
    }
  }

  /// Under reduced motion the two albums cross-fade in place instead.
  double fade(TripAlbumFolderRole role) {
    switch (role) {
      case TripAlbumFolderRole.hidden:
        return 0;
      case TripAlbumFolderRole.leaving:
        return reduced ? 1 - clamp01(since / _M.fadeTime) : 1;
      case TripAlbumFolderRole.entering:
        return reduced ? clamp01(since / _M.fadeTime) : 1;
    }
  }

  double textOpacity(TripAlbumFolderRole role) {
    if (reduced) return fade(role);
    switch (role) {
      case TripAlbumFolderRole.hidden:
        return 0;
      case TripAlbumFolderRole.leaving:
        return 1 - clamp01(since / _M.textOut);
      case TripAlbumFolderRole.entering:
        return _M.smooth(clamp01((since - _M.textAt) / _M.textIn));
    }
  }

  /// A sticker is peeled off (grows and fades) and the next one is slapped on (lands from larger).
  (double, double) sticker(TripAlbumFolderRole role, int slot) {
    if (reduced) return (1, fade(role));
    switch (role) {
      case TripAlbumFolderRole.hidden:
        return (1, 0);
      case TripAlbumFolderRole.leaving:
        final u = clamp01(since / _M.peelTime);
        return (1 + _M.peelGrow * u, 1 - u);
      case TripAlbumFolderRole.entering:
        final s = since - _M.stickAt[slot];
        final landed = _M.settle(s, _M.stickStiffness, _M.stickDamping);
        return (1 + _M.stickGrow * (1 - landed), clamp01(s / _M.stickFade));
    }
  }

  /// Centre, rotation in degrees and scale of photo [i], between its place inside the folder
  /// (`rise` 0) and its place standing behind it (`rise` 1), fanned further out by `press`.
  ({double x, double y, double rotation, double scale}) photoPose(
    int i,
    double rise,
  ) {
    final rest = _M.rest[i], lift = _M.lift[i];
    return (
      x:
          _M.folderX +
          _M.folderW / 2 +
          _M.mix(rest.x * _M.dropPull, rest.x + lift.x * press, rise),
      y:
          _M.folderY +
          _M.photoH / 2 +
          _M.mix(_M.dropY, rest.y + lift.y * press, rise),
      rotation: (rest.r + lift.r * press) * rise,
      scale: _M.mix(_M.dropScale, 1 + _M.photoGrow * press, rise),
    );
  }
}
