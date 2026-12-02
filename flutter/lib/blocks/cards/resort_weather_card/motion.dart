import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// A resort on the card. [photo] is the Unsplash id of its bundled photo.
class ResortWeatherCardResort {
  const ResortWeatherCardResort({
    required this.name,
    required this.region,
    required this.temperature,
    required this.likes,
    required this.runs,
    required this.distance,
    required this.lifts,
    required this.photo,
    required this.tint,
  });

  final String name, region;

  /// Degrees Celsius, between -99 and 99: the display ticks to it, and colder resorts get more snow.
  final int temperature;
  final String likes, runs, distance, lifts;
  final String photo;

  /// The flat colour shown until the photo is decoded.
  final int tint;
}

class ResortWeatherCardFan {
  const ResortWeatherCardFan(this.initials, this.color);
  final String initials;
  final int color;
}

const resortWeatherCardResorts = [
  ResortWeatherCardResort(
    name: 'Obertauern Ski Resort',
    region: 'Austria, Salzburg',
    temperature: -8,
    likes: '198 frosties',
    runs: '26 ski runs',
    distance: '112 km',
    lifts: '8 types',
    photo: '1454496522488-7a8e488e8606',
    tint: 0x8ea3bf,
  ),
  ResortWeatherCardResort(
    name: 'St. Anton Ski Resort',
    region: 'Austria, Tyrol',
    temperature: -14,
    likes: '342 frosties',
    runs: '88 ski runs',
    distance: '305 km',
    lifts: '9 types',
    photo: '1519681393784-d120267933ba',
    tint: 0x3a4a78,
  ),
  ResortWeatherCardResort(
    name: 'Kitzsteinhorn Glacier',
    region: 'Austria, Salzburg',
    temperature: 2,
    likes: '87 frosties',
    runs: '17 ski runs',
    distance: '61 km',
    lifts: '5 types',
    photo: '1506905925346-21bda4d32df4',
    tint: 0x7c8fb0,
  ),
  ResortWeatherCardResort(
    name: 'Hintertux Ski Resort',
    region: 'Austria, Tyrol',
    temperature: -11,
    likes: '256 frosties',
    runs: '34 ski runs',
    distance: '196 km',
    lifts: '7 types',
    photo: '1531366936337-7c912a4589a7',
    tint: 0x2f5a6e,
  ),
];

const resortWeatherCardFans = [
  ResortWeatherCardFan('LM', 0x6f8fd8),
  ResortWeatherCardFan('AK', 0xd99a4e),
  ResortWeatherCardFan('JT', 0x58a98c),
];

/// The bundled photos, decoded once.
abstract final class ResortWeatherCardPhotos {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == resortWeatherCardResorts.length;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final resort in resortWeatherCardResorts) {
      final data = await rootBundle.load(
        'lib/blocks/cards/resort_weather_card/assets/photo-${resort.photo}.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[resort.photo] = (await codec.getNextFrame()).image;
    }
  }
}

/// Every number of the Swift block's `Metrics`.
abstract final class ResortWeatherCardMotion {
  static const width = 340.0, height = 600.0, radius = 34.0;
  static const headerY = 38.0;
  static const thumbY = 96.0, thumb = 44.0, thumbPicked = 60.0;
  static const thumbRadius = 12.0, thumbPickedRadius = 16.0, thumbGap = 8.0;

  static const cardTop = 138.0;
  static const cardSize = Size(320, 440);
  static const cardRadius = 36.0;
  static const photo = Rect.fromLTWH(6, 6, 308, 250);
  static const photoRadius = 30.0;
  static const dotsY = 272.0, nameY = 302.0, regionY = 330.0;
  static const facts = Rect.fromLTWH(20, 364, 280, 52);
  static const fact = 0x6c6f73;

  static const pill = Size(178, 40);
  static const fanSpots = [
    (14.0, 170.0, 36.0),
    (60.0, 192.0, 40.0),
    (50.0, 142.0, 46.0),
  ];
  static const likes = Size(118, 32);

  static const glyph = Size(11, 20);
  static const glyphPitch = 16.0,
      degreeX = 49.0,
      degreeWidth = 6.0,
      unitX = 60.0;
  static const segment = 1.8, segmentGap = 1.6;
  static const display = Size(73, 22);
  static const digits = [
    0x3f,
    0x06,
    0x5b,
    0x4f,
    0x66,
    0x6d,
    0x7d,
    0x07,
    0x7f,
    0x6f,
  ];

  static const wipeSeconds = .75, feather = 90.0;
  static const tickAt = .05, tickSeconds = .8;
  static const nameAt = .1, regionAt = .16, factsAt = .22, factsGap = .05;
  static const rollSeconds = .4, changeSeconds = .9;
  static const pickStiffness = 170.0, pickDamping = 20.0;

  static const flakes = 56;
  static const flakesAtZero = 12.0, flakesPerDegree = 3.0, flakesLeast = 8.0;

  /// autoPlay: the next resort every loop / count, starting at [first].
  static const first = .8, loop = 8.8;

  /// After a touch the loop waits this long, returns to the first resort, and starts over.
  static const idle = 2.5, settle = 1.2;

  static const backIcon = 'M17 10 L3 10 M8.5 4.5 L3 10 L8.5 15.5';
  static const pinIcon =
      'M7 1.5 C9.5 1.5 11.5 3.5 11.5 6 C11.5 8.5 9.5 10.5 7 10.5 C4.5 10.5 2.5 8.5 2.5 6 C2.5 3.5 4.5 1.5 7 1.5 Z M7 10.5 L7 15';
  static const flakeIcon = 'M7 1 L7 13 M1.8 4 L12.2 10 M1.8 10 L12.2 4';
  static const heartIcon =
      'M6 10.6 C2.6 8.2 1 6.5 1 4.5 C1 3 2.2 1.9 3.6 1.9 C4.6 1.9 5.4 2.4 6 3.3 C6.6 2.4 7.4 1.9 8.4 1.9 C9.8 1.9 11 3 11 4.5 C11 6.5 9.4 8.2 6 10.6 Z';
  static const runsIcon =
      'M11.5 3.2 C12.3 3.2 12.9 3.8 12.9 4.6 C12.9 5.4 12.3 6 11.5 6 C10.7 6 10.1 5.4 10.1 4.6 C10.1 3.8 10.7 3.2 11.5 3.2 Z M4.5 7 L8.5 8.6 L11.6 7.8 M8.5 8.6 L10.6 12.4 L7 13.6 M2.5 13 L14.5 17 M13.2 16.6 L15.8 15.6';
  static const distanceIcon =
      'M2 15.5 L7.2 6 L10.2 11 L12 8.5 L16 15.5 Z M13.6 2.6 C14.6 2.6 15.4 3.4 15.4 4.4 C15.4 5.4 14.6 6.2 13.6 6.2 C12.6 6.2 11.8 5.4 11.8 4.4 C11.8 3.4 12.6 2.6 13.6 2.6 Z';
  static const liftsIcon =
      'M3.5 4.5 L14.5 4.5 C15.6 4.5 16 5 16 6 L16 12 C16 13 15.6 13.5 14.5 13.5 L3.5 13.5 C2.4 13.5 2 13 2 12 L2 6 C2 5 2.4 4.5 3.5 4.5 Z M2 8 L16 8';

  /// How far the text of resort [i] has rolled, [t] seconds into its turn: (shift in line heights, opacity).
  static (double, double) roll(int i, int from, int to, double t) {
    final p = (t / rollSeconds).clamp(0.0, 1.0);
    final e = 1 - math.pow(1 - p, 3).toDouble();
    if (i == to) return (1 - e, from == to ? 1 : e);
    if (i == from) return (-e, 1 - e);
    return (0, 0);
  }

  /// The number on the display [t] seconds into a change: every degree in between, slowing down.
  static int degrees(int from, int to, double t) {
    final p = ((t - tickAt) / tickSeconds).clamp(0.0, 1.0);
    final e = 1 - (1 - p) * (1 - p);
    return (from + (to - from) * e).round();
  }

  static double flakeCount(int temperature) => math.min(
    flakes.toDouble(),
    math.max(flakesLeast, flakesAtZero - temperature * flakesPerDegree),
  );

  /// The wipe's ease (cubic in-out) at [t] seconds.
  static double wipe(double t) {
    final p = (t / wipeSeconds).clamp(0.0, 1.0);
    return p < .5 ? 4 * p * p * p : 1 - math.pow(-2 * p + 2, 3) / 2;
  }
}

/// The flakes, from a fixed Park–Miller sequence: x, start, falls, swings, sway, radius, phase per flake.
final resortWeatherCardFlakes = () {
  var seed = 11.0;
  double next() {
    seed = (seed * 16807) % 2147483647;
    return seed / 2147483647;
  }

  final out = <double>[];
  for (var i = 0; i < ResortWeatherCardMotion.flakes; i++) {
    final x = next(), start = next();
    final falls = 1 + (next() * 3).floorToDouble();
    final swings = 2 + (next() * 4).floorToDouble();
    final sway = 3 + next() * 7,
        radius = .8 + next() * 1.2,
        phase = next() * 2 * math.pi;
    out.addAll([x, start, falls, swings, sway, radius, phase]);
  }
  return out;
}();

/// A number on a spring of mass 1 (stiffness 170, damping 20), as Swift's `ResortWeatherCardSpring`.
class ResortWeatherCardSpring {
  ResortWeatherCardSpring(this.target);

  double _offset = 0, _velocity = 0, target, _start = -1e9;

  static const _decay = ResortWeatherCardMotion.pickDamping / 2;
  static final _omega = math.sqrt(
    ResortWeatherCardMotion.pickStiffness - _decay * _decay,
  );

  double value(double at) {
    final t = at - _start;
    if (t >= 10) return target;
    final swing = (_velocity + _decay * _offset) / _omega;
    return target +
        math.exp(-_decay * t) *
            (_offset * math.cos(_omega * t) + swing * math.sin(_omega * t));
  }

  double _speed(double at) {
    final t = at - _start;
    if (t >= 10) return 0;
    final swing = (_velocity + _decay * _offset) / _omega;
    return math.exp(-_decay * t) *
        ((_omega * swing - _decay * _offset) * math.cos(_omega * t) -
            (_omega * _offset + _decay * swing) * math.sin(_omega * t));
  }

  /// Seconds until it is still to the eye.
  bool settled(double at) => at - _start > 1.6;

  void set(double v) {
    target = v;
    _offset = 0;
    _velocity = 0;
    _start = -1e9;
  }

  void retarget(double v, double at) {
    _offset = value(at) - v;
    _velocity = _speed(at);
    target = v;
    _start = at;
  }

  void copyFrom(ResortWeatherCardSpring o, double shift) {
    _offset = o._offset;
    _velocity = o._velocity;
    target = o.target;
    _start = o._start + shift;
  }
}

/// The resort state: who is leaving, who is arriving, since when, and the selection spring.
class ResortWeatherCardModel {
  int from = 0, to = 0;
  double changedAt = -1e9;
  final selection = ResortWeatherCardSpring(0);

  /// The film's state at loop time 0: the last change of the previous loop is long over.
  void resetFilm(int count) {
    from = count - 1;
    to = 0;
    changedAt =
        ResortWeatherCardMotion.first +
        (count - 1) * ResortWeatherCardMotion.loop / count -
        ResortWeatherCardMotion.loop;
    selection.set(0);
  }

  /// Replays the autoplay film up to loop time [t].
  void replay(double t, int count) {
    resetFilm(count);
    final gap = ResortWeatherCardMotion.loop / count;
    for (var k = 0; k < count; k++) {
      final at = ResortWeatherCardMotion.first + k * gap;
      if (at > t) break;
      select((k + 1) % count, at, false);
    }
  }

  /// Returns false when [index] is already arriving.
  bool select(int index, double at, bool reduced) {
    if (index == to) return false;
    from = to;
    to = index;
    changedAt = at;
    if (reduced) {
      selection.set(index.toDouble());
    } else {
      selection.retarget(index.toDouble(), at);
    }
    return true;
  }

  void copyFrom(ResortWeatherCardModel o, double shift) {
    from = o.from;
    to = o.to;
    changedAt = o.changedAt + shift;
    selection.copyFrom(o.selection, shift);
  }

  bool settled(double at) =>
      at - changedAt > ResortWeatherCardMotion.changeSeconds &&
      selection.settled(at);
}
