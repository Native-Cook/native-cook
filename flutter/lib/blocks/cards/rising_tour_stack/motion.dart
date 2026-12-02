import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

class RisingTourDestination {
  const RisingTourDestination({
    required this.city,
    required this.title,
    required this.text,
    required this.rating,
    required this.price,
    required this.photo,
    required this.tint,
  });

  /// Set in huge capitals above the stack.
  final String city;
  final String title, text, rating, price;

  /// The Unsplash id of the bundled photo, and the flat colour shown until it is decoded.
  final String photo;
  final int tint;
}

const risingTourDestinations = [
  RisingTourDestination(
    city: 'PARIS',
    title: 'Eiffel Tower 2nd Floor or Summit Guided Tour',
    text:
        'Make the best use of your precious time in Paris with pre-reserved tickets to the Eiffel Tower. Choose from a guided tour of the 2nd floor or the summit.',
    rating: '4.5',
    price: '€ 99',
    photo: '1502602898657-3e91760cbb34',
    tint: 0x8a7f9c,
  ),
  RisingTourDestination(
    city: 'ROME',
    title: 'Colosseum Arena Floor and Roman Forum Tour',
    text:
        "Step onto the arena floor through the gladiators' gate, then follow your guide across the Roman Forum and up the Palatine Hill.",
    rating: '4.8',
    price: '€ 64',
    photo: '1552832230-c0197dd311b5',
    tint: 0x8d8478,
  ),
  RisingTourDestination(
    city: 'VENICE',
    title: 'Grand Canal Gondola Ride with Live Commentary',
    text:
        'Glide under the Rialto Bridge and along the quiet side canals while your gondolier points out the palaces that line the water.',
    rating: '4.6',
    price: '€ 38',
    photo: '1523906834658-6e24ef2386f9',
    tint: 0x7fa3ad,
  ),
];

/// The bundled photos, decoded once.
abstract final class RisingTourPhotos {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == risingTourDestinations.length;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final d in risingTourDestinations) {
      final data = await rootBundle.load(
        'lib/blocks/cards/rising_tour_stack/assets/photo-${d.photo}.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[d.photo] = (await codec.getNextFrame()).image;
    }
  }
}

/// Every number of the Swift block's `Metrics`.
abstract final class RisingTourStackMotion {
  static const width = 340.0, height = 600.0, radius = 32.0;
  static const barY = 36.0;
  static const nameY = 104.0,
      nameSize = 88.0,
      nameLine = 104.0,
      nameSqueeze = .62;
  static const letterFromX = 22.0, letterFromY = -10.0;
  static const letterSeconds = .45,
      letterGap = .07,
      typeSeconds = 1.2,
      nameFade = .18;

  static const cardWidth = 316.0,
      cardHeight = 290.0,
      cardTop = 232.0,
      cardRadius = 22.0;
  static const photoInset = 4.0, photoHeight = 178.0, photoRadius = 18.0;
  static const peek = 22.0, shrink = .115, lean = 3.0;
  static const away = 560.0, awayTurn = 7.0, rise = 380.0;
  static const coverRate = 1.2, coverNear = 0x9aa3a3, coverFar = 0x7d8787;

  static const stackTop = 180.0,
      buttonsTop = 536.0,
      buttonHeight = 44.0,
      buttonsRise = 8.0;
  static const throwDistance = 80.0, throwSpeed = 500.0;

  static const frontStiffness = 144.0, frontDamping = 23.5;
  static const riseAt = .1, riseStiffness = 120.0, riseDamping = 17.0;
  static const popAt = .55,
      popGap = .17,
      popStiffness = 260.0,
      popDamping = 16.0;
  static const buttonsAt = .95,
      buttonsSeconds = .35,
      dealSeconds = 1.8,
      dealPause = .45;
  static const heartStiffness = 420.0, heartDamping = 13.0;

  /// autoPlay (seconds): the first throw, then one per destination spread evenly, then the deal.
  static const first = .8, tail = 3.2, loop = 8.0;

  /// After a touch the loop waits this long before it deals again and starts over.
  static const idle = 2.5;

  static const star = 0xffe14d, heart = 0xff5a79;

  static const backIcon = 'M17 10 L3 10 M8.5 4.5 L3 10 L8.5 15.5';
  static const searchIcon =
      'M9 2.8 C12.42 2.8 15.2 5.58 15.2 9 C15.2 12.42 12.42 15.2 9 15.2 C5.58 15.2 2.8 12.42 2.8 9 C2.8 5.58 5.58 2.8 9 2.8 Z M13.6 13.6 L17.5 17.5';
  static const mapIcon =
      'M1.5 4 L6.5 2 L11.5 4 L16.5 2 L16.5 14 L11.5 16 L6.5 14 L1.5 16 Z M6.5 2 L6.5 14 M11.5 4 L11.5 16';
  static const starIcon =
      'M8 0.8 L9.82 5.49 L14.85 5.78 L10.95 8.96 L12.23 13.83 L8 11.1 L3.77 13.83 L5.05 8.96 L1.15 5.78 L6.18 5.49 Z';
  static const heartIcon =
      'M10 17 C4.5 13.2 2 10.4 2 7.3 C2 4.9 3.9 3.2 6.1 3.2 C7.7 3.2 9.1 4 10 5.4 C10.9 4 12.3 3.2 13.9 3.2 C16.1 3.2 18 4.9 18 7.3 C18 10.4 15.5 13.2 10 17 Z';

  /// Where a spring of mass 1 released at rest has got to after [t] seconds, on its way from 0 to 1.
  static double springAt(double t, double stiffness, double damping) {
    if (t <= 0) return 0;
    final decay = damping / 2;
    final omega = math.sqrt(stiffness - decay * decay);
    return 1 -
        math.exp(-decay * t) *
            (math.cos(omega * t) + decay / omega * math.sin(omega * t));
  }

  /// How far letter number [order] has arrived, [type] seconds after the name changed.
  static double letter(double type, int order) {
    final p = ((type - order * letterGap) / letterSeconds).clamp(0.0, 1.0);
    return 1 - math.pow(1 - p, 3).toDouble();
  }

  /// The buttons fade in at the end of a deal, and out while the last card leaves.
  static double buttons(double front, double deal, int count) {
    final p = ((deal - buttonsAt) / buttonsSeconds).clamp(0.0, 1.0);
    final leaving = ((front - (count - 1)) / .3).clamp(0.0, 1.0);
    return math.min(1 - math.pow(1 - p, 3).toDouble(), 1 - leaving);
  }
}

typedef _M = RisingTourStackMotion;

/// Where a card is: (shift, scale, rotation in degrees, opacity, cover, coverFar), written into [out].
void risingTourPose(
  List<double> out,
  int i,
  double front,
  double deal,
  bool reduced,
) {
  final rel = i - front;
  if (rel < 0) {
    // Thrown: up and away, turning a little. Under reduced motion it fades where it is.
    final gone = math.min(1.0, -rel);
    out[0] = reduced ? 0 : -gone * _M.away;
    out[1] = 1;
    out[2] = reduced ? 0 : gone * _M.awayTurn;
    out[3] = reduced ? 1 - gone : 1;
    out[4] = 0;
    out[5] = 0;
    return;
  }
  final moving = reduced ? _M.dealSeconds : deal;
  final rise = _M.springAt(
    moving - _M.riseAt,
    _M.riseStiffness,
    _M.riseDamping,
  );
  // A card behind stays hidden under the front one until its turn to pop up.
  final pop = i == 0
      ? 1.0
      : _M.springAt(
          moving - _M.popAt - (i - 1) * _M.popGap,
          _M.popStiffness,
          _M.popDamping,
        );
  final depth = math.min(rel, 2.0) * pop;
  final scale = 1 - _M.shrink * depth;
  out[0] =
      -_M.peek * depth - (1 - scale) * _M.cardHeight / 2 + (1 - rise) * _M.rise;
  out[1] = scale;
  out[2] = _M.lean * (depth - 1).clamp(0.0, 1.0);
  out[3] = rel > 2.5 ? 0 : (reduced ? math.min(1.0, deal / .2) : 1);
  out[4] = (depth * _M.coverRate).clamp(0.0, 1.0);
  out[5] = (depth - 1).clamp(0.0, 1.0);
}

/// A number on a spring of mass 1 (stiffness 144, damping 23.5), as Swift's `RisingTourSpring`.
class RisingTourSpring {
  double _offset = 0, _velocity = 0, target = 0, _start = -1e9;

  static const _decay = _M.frontDamping / 2;
  static final _omega = math.sqrt(_M.frontStiffness - _decay * _decay);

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

  bool settled(double at) => at - _start > 1.5;

  void set(double v) {
    target = v;
    _offset = 0;
    _velocity = 0;
    _start = -1e9;
  }

  void retarget(double v, double at, [double? velocity]) {
    _offset = value(at) - v;
    _velocity = velocity ?? _speed(at);
    target = v;
    _start = at;
  }

  void copyFrom(RisingTourSpring o, double shift) {
    _offset = o._offset;
    _velocity = o._velocity;
    target = o.target;
    _start = o._start + shift;
  }
}

/// The deck's state; every time is on the clock the model is read at.
class RisingTourModel {
  final front = RisingTourSpring();

  /// The card the stack is heading for; `count` once the last one is thrown.
  int at = 0;
  double dealStart = -1e9, typeStart = -1e9, heartStart = -1e9;
  int nameIndex = 0, prevIndex = -1;

  /// When the next deal is due after the last card left, or null.
  double? dealAt;

  /// The film's state at loop time 0: dealt 2.75 s earlier, as the loop before left it.
  void resetFilm() {
    at = 0;
    front.set(0);
    nameIndex = 0;
    prevIndex = -1;
    dealAt = null;
    // The last throw is at loop - tail, the deal dealPause later.
    dealStart = typeStart = _M.dealPause - _M.tail;
    heartStart = -1e9;
  }

  /// Replays the autoplay film up to loop time [t] for a deck of [count].
  void replay(double t, int count) {
    resetFilm();
    final gap = count > 1 ? (_M.loop - _M.tail - _M.first) / (count - 1) : 0.0;
    for (var i = 0; i < count; i++) {
      final e = _M.first + i * gap;
      if (e > t) break;
      update(e);
      advance(e, count, false);
    }
    update(t);
  }

  /// Runs a deal that has come due.
  void update(double now) {
    final due = dealAt;
    if (due != null && now >= due) {
      dealAt = null;
      deal(due);
    }
  }

  /// Throws the front card. The next destination takes its place, or the deck is dealt again.
  bool advance(double now, int count, bool reduced, [double velocity = 0]) {
    if (at >= count) return false;
    prevIndex = at;
    at += 1;
    nameIndex = at < count ? at : -1;
    typeStart = now;
    if (reduced) {
      front.set(at.toDouble());
    } else {
      front.retarget(at.toDouble(), now, velocity);
    }
    if (at == count) dealAt = now + _M.dealPause;
    return true;
  }

  void deal(double now, {bool instant = false}) {
    at = 0;
    front.set(0);
    prevIndex = -1;
    nameIndex = 0;
    dealStart = typeStart = instant ? -1e9 : now;
  }

  void copyFrom(RisingTourModel o, double shift) {
    front.copyFrom(o.front, shift);
    at = o.at;
    dealStart = o.dealStart + shift;
    typeStart = o.typeStart + shift;
    heartStart = o.heartStart + shift;
    nameIndex = o.nameIndex;
    prevIndex = o.prevIndex;
    dealAt = o.dealAt == null ? null : o.dealAt! + shift;
  }

  bool settled(double now) =>
      dealAt == null &&
      front.settled(now) &&
      now - dealStart > _M.dealSeconds &&
      now - typeStart > _M.typeSeconds &&
      now - heartStart > 1.2;
}
