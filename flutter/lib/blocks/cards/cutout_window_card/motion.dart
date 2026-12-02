import 'dart:math' as math;
import 'dart:typed_data';

import '../../../shared/paint_kit.dart';

/// Numbers and pure functions of the cutout window card (the Swift `Metrics`, `Pager` and helpers).
abstract final class CutoutWindowCardMotion {
  static const width = 340.0, height = 580.0, radius = 28.0;
  static const cardWidth = 196.0, cardHeight = 300.0, cardRadius = 8.0;
  static const cardX = (width - cardWidth) / 2,
      cardY = (height - cardHeight) / 2;
  static const windowInset = 10.0;
  static const windowWidth = cardWidth - windowInset * 2,
      windowHeight = 118.0,
      windowRadius = 3.0;
  static const windowX = cardX + windowInset, windowY = cardY + windowInset;

  /// Points the picture lags behind its slide of the window over one page.
  static const windowDrift = 48.0;
  static const scrim = .16;

  static const titleY = 138.0, titleLine = 30.0, titleBox = 64.0;
  static const detailLine = 10.5, detailsBox = detailLine * 4;
  static const icon = 14.0, iconGap = 4.0, iconsWidth = icon * 4 + iconGap * 3;
  static const detailsWidth = cardWidth - 24 - iconsWidth - 6;

  /// Distance of the eye from the card in points.
  static const perspective = 800.0;
  static const tiltGain = 2.6, tiltMax = 13.0, tiltRate = 12.0;

  /// Points of the card's side that show per degree of turn.
  static const edge = .34;

  // The spring that carries the pages to rest (mass 1).
  static const stiffness = 150.0, dampingCoefficient = 20.0;
  static final damping = dampingCoefficient / (2 * math.sqrt(stiffness));
  static const dragSpan = 260.0, throwTime = .18;

  static const loop = 9.0, first = .8, step = loop / 3;
  static const userHold = 2.5;

  /// The longest frame the native pager integrates.
  static const maxStep = .064;

  /// Pages flicked [clock] seconds into the loop (three pages).
  static int flicks(double clock) {
    var done = 0;
    for (var i = 0; i < 3; i++) {
      if (clock >= first + step * i) done++;
    }
    return done;
  }

  /// The settling spring from [from] (with [velocity]) to [target], [time] seconds in, and its
  /// speed; snapped to the target as the native pager snaps it.
  static (double, double) settle(
    double from,
    double target,
    double time,
    double velocity,
  ) {
    double at(double s) => spring(
      from,
      target,
      s,
      velocity: velocity,
      stiffness: stiffness,
      damping: damping,
    );
    if (time <= 0) return (from, velocity);
    final pos = at(time);
    final v = (at(time + 1e-4) - at(time - 1e-4)) / 2e-4;
    if ((target - pos).abs() < .0004 && v.abs() < .004) return (target, 0);
    return (pos, v);
  }

  /// One step of the card's turn, which follows the slide's speed.
  static double tiltStep(double tilt, double velocity, double dt) {
    final lean = (-velocity * tiltGain).clamp(-tiltMax, tiltMax);
    var next = tilt + (lean - tilt) * (1 - math.exp(-dt * tiltRate));
    if (velocity == 0 && next.abs() < .01) next = 0;
    return next;
  }

  static const _tableRate = 240.0;

  /// The turn after one flick from rest, sampled once (the native follower, played at 240 Hz).
  static final Float64List _tiltTable = () {
    final n = (step * _tableRate).round() + 1;
    final table = Float64List(n);
    var tilt = 0.0;
    for (var i = 1; i < n; i++) {
      final v = settle(0, 1, i / _tableRate, 0).$2;
      tilt = tiltStep(tilt, v, 1 / _tableRate);
      table[i] = tilt;
    }
    return table;
  }();

  static double _tiltAfterFlick(double s) {
    final x = s * _tableRate;
    final i = x.floor();
    if (i >= _tiltTable.length - 1) return _tiltTable.last;
    if (i < 0) return 0;
    return _tiltTable[i] + (_tiltTable[i + 1] - _tiltTable[i]) * (x - i);
  }

  /// The loop at [t] from page 0: (position, speed in pages/s, turn in degrees, target).
  static (double, double, double, double) loopFrame(double t) {
    final done = flicks(t);
    if (done == 0) return (0, 0, 0, 0);
    final s = t - (first + step * (done - 1));
    final (pos, v) = settle(done - 1.0, done.toDouble(), s, 0);
    return (pos, v, _tiltAfterFlick(s), done.toDouble());
  }

  static int wrapIndex(int index, int count) =>
      ((index % count) + count) % count;

  /// Where page [index] stands: 0 in view, 1 one page to the right, -1 one to the left.
  static double relative(int index, double pos, int count) {
    final n = count.toDouble();
    var place = (index - pos).remainder(n);
    if (place <= -n / 2) place += n;
    if (place > n / 2) place -= n;
    return place;
  }

  static double rollFade(double place) => smoothstep((.75 - place.abs()) / .3);

  static double crossFade(double place) =>
      place.abs() <= .5 ? 1 : math.max(0, 1 - place.abs());

  static double popFade(double place, int order) =>
      smoothstep((.47 - .03 * order - place.abs()) / .2);
}
