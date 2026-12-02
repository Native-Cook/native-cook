import 'dart:math' as math;
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// A city the card types: its name, its bundled photo and the flat colour shown until the photo
/// is decoded.
class TypedDestinationCardCity {
  const TypedDestinationCardCity({
    required this.name,
    required this.photo,
    required this.tint,
  });

  final String name;

  /// The bundled photo's Unsplash id (Swift loads the same photo at 480 × 648 px).
  final String photo;
  final int tint;
}

const typedDestinationCardCities = [
  TypedDestinationCardCity(
    name: 'Paris',
    photo: '1502602898657-3e91760cbb34',
    tint: 0x8c818d,
  ),
  TypedDestinationCardCity(
    name: 'Tokyo',
    photo: '1540959733332-eab4deabeeaf',
    tint: 0x4a848e,
  ),
  TypedDestinationCardCity(
    name: 'New York',
    photo: '1496442226666-8d4d0e62e6e9',
    tint: 0x6e6469,
  ),
];

/// Swift's `Metrics`, and the pure functions of time.
abstract final class TypedDestinationCardMotion {
  static const width = 320.0;
  static const height = 418.0;

  static const photoWidth = 240.0;
  static const photoHeight = 324.0;
  static const photoRadius = 14.0;
  static const photoLeft = (width - photoWidth) / 2;

  static const pillWidth = 300.0;
  static const pillHeight = 76.0;
  static const pillLeft = (width - pillWidth) / 2;
  static const pillTop = (photoHeight - pillHeight) / 2;
  static const pillShadowOpacity = .14;
  static const pillShadowRadius = 18.0;
  static const pillShadowY = 10.0;
  static const pinWidth = 20.0;
  static const pinHeight = 27.0;
  static const pinHole = 3.7;
  static const pinLeft = 29.0;
  static const textLeft = 68.0;
  static const caretWidth = 2.0;
  static const caretHeight = 33.0;
  static const caretGap = 2.0;

  static const buttonTop = 364.0;
  static const buttonHeight = 54.0;
  static const buttonGap = 9.0;
  static const targetRing = 5.5;
  static const targetDot = 2.2;
  static const targetStroke = 1.8;

  /// Seconds before each key lands, repeated along the name.
  static const keyDelays = [.12, .085, .14, .095, .07, .16, .09, .11];
  static const deleteStep = .045;
  static const typePause = .2;

  /// Half a blink of the caret: this long shown, this long hidden.
  static const caretBlink = .53;

  static const fadeTime = .5;
  static const zoomTime = .7;
  static const zoom = .1;

  static const pinMass = 1.0;
  static const pinStiffness = 221.0;
  static const pinDamping = 10.0;
  static const pinKick = 170.0;

  static const firstAt = .8;
  static const loop = 7.8;
  static const cityTime = loop / 3;
  static const userHold = 2.0;

  /// Swift's `PressStyle` animation: `.timingCurve(0.23, 1, 0.32, 1, duration: 0.13)`.
  static const pressTime = .13;
  static const pressCurve = Cubic(.23, 1, .32, 1);

  /// The text `elapsed` s into an edit: which city's name and how many of its letters.
  static (int, int) typedText(
    double elapsed,
    int fromCity,
    int fromLength,
    int to,
    int toLength,
  ) {
    final deleteTime = fromLength * deleteStep;
    if (elapsed < deleteTime) {
      return (fromCity, fromLength - 1 - (elapsed / deleteStep).floor());
    }
    final typing = elapsed - deleteTime - typePause;
    var count = 0;
    var at = 0.0;
    while (count < toLength) {
      at += keyDelays[count % keyDelays.length];
      if (at > typing) break;
      count += 1;
    }
    return (to, count);
  }

  /// Seconds an edit takes: deleting what was there, a pause, one key after another.
  static double completeTime(int fromLength, int toLength) {
    var time = fromLength * deleteStep + typePause;
    for (var key = 0; key < toLength; key++) {
      time += keyDelays[key % keyDelays.length];
    }
    return time;
  }

  static double _clamp01(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);

  static double smooth(double t) {
    final p = _clamp01(t);
    return p * p * (3 - 2 * p);
  }

  static double easeOut(double t) {
    final p = 1 - _clamp01(t);
    return 1 - p * p * p;
  }

  /// The pin's height `since` s after a name is completed: a spring kicked upwards.
  static double pinHop(double since) {
    if (since <= 0) return 0;
    const decay = pinDamping / (2 * pinMass);
    final omega = math.sqrt(pinStiffness / pinMass - decay * decay);
    return -pinKick /
        omega *
        math.exp(-decay * since) *
        math.sin(omega * since);
  }

  /// A map pin, 20 × 27, with its tip at the bottom.
  static final Path pin = Path()
    ..moveTo(10, 0)
    ..cubicTo(4.48, 0, 0, 4.48, 0, 10)
    ..cubicTo(0, 17.5, 10, 27, 10, 27)
    ..cubicTo(10, 27, 20, 17.5, 20, 10)
    ..cubicTo(20, 4.48, 15.52, 0, 10, 0)
    ..close();

  /// The ring and four ticks of a "locate me" target in a 20 × 20 box.
  static final Path target = () {
    final p = Path()
      ..addOval(
        Rect.fromCircle(center: const Offset(10, 10), radius: targetRing),
      );
    const ticks = [
      (Offset(10, 1.2), Offset(10, 4.5)),
      (Offset(10, 15.5), Offset(10, 18.8)),
      (Offset(1.2, 10), Offset(4.5, 10)),
      (Offset(15.5, 10), Offset(18.8, 10)),
    ];
    for (final (a, b) in ticks) {
      p
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
    }
    return p;
  }();
}

typedef _M = TypedDestinationCardMotion;

/// Swift's `Simulation`: what is being typed. The text left from [fromCity] is deleted, then
/// [to] is typed; [base] is the photo under the one fading in.
class TypedDestinationCardSim {
  double time = 0;
  bool looping = false;
  double nextAt = _M.firstAt;
  double startedAt = 0;
  int fromCity = 0;
  int fromLength = 0;
  int to = 0;
  int base = 0;

  /// Moves the clock on by [dt], starting every edit the loop reaches on the way.
  void advance(double dt, List<int> lengths, bool reduced) {
    if (dt <= 0) return;
    time += dt;
    while (looping && time >= nextAt) {
      begin(nextAt, lengths, reduced);
      nextAt += _M.cityTime;
    }
  }

  /// Starts deleting whatever is shown at [now] and typing the next city.
  void begin(double now, List<int> lengths, bool reduced) {
    if (lengths.length <= 1) return;
    final shown = _M.typedText(
      now - startedAt,
      fromCity,
      fromLength,
      to,
      lengths[to],
    );
    if (now - startedAt >= _M.completeTime(fromLength, lengths[to])) base = to;
    fromCity = shown.$1;
    fromLength = shown.$2;
    to = (to + 1) % lengths.length;
    // Under reduced motion the name is swapped at once and only the photo fades.
    startedAt = reduced ? now - _M.completeTime(fromLength, lengths[to]) : now;
  }

  /// The first city fully typed, the caret at the start of a blink (Swift's `rest`).
  void rest(List<int> lengths) {
    fromCity = 0;
    fromLength = 0;
    to = 0;
    base = 0;
    startedAt =
        time -
        _M.completeTime(0, lengths.isEmpty ? 0 : lengths.first) -
        _M.caretBlink * 8;
    nextAt = time + _M.firstAt;
  }

  /// The autoplay's steady state at loop time 0: the last city of the previous round typed over
  /// the one before it, the first edit [_M.firstAt] s away. From here every [_M.loop] s repeats
  /// exactly, so the loop closes (Swift starts from [rest]; only the caret's phase differs during
  /// the first 0.8 s).
  void steady(List<int> lengths) {
    final n = lengths.length;
    if (n <= 1) return rest(lengths);
    // Edit -1 (city 0 typed over city n - 1) began a city's time before the first edit.
    to = 0;
    fromCity = n - 1;
    fromLength = lengths[n - 1];
    base = n - 1;
    startedAt = time + _M.firstAt - _M.cityTime;
    nextAt = time + _M.firstAt;
  }
}
