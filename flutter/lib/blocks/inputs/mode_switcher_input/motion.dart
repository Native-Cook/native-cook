import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Sizes and timings of the composer, the same numbers as the Swift and Kotlin versions.
abstract final class ModeSwitcherInputMetrics {
  static const width = 350.0;
  static const height = 100.0;
  static const radius = 22.0;

  /// The glows overflow the composer by this much on every side.
  static const bleed = 160.0;
  static const control = 32.0;
  static const pill = 30.0;

  /// Height of one line in a pill's rolling label.
  static const rollHeight = 18.0;
  static const menuWidth = 172.0;
  static const rowHeight = 34.0;
  static const blink = .53;
  static const placeholderDelay = .2;
  static const rimWidth = 7.0;
  static const rimBlur = 7.0;
  static const breathPeriod = 5.0;
  static const swayPeriod = 10.0;
  static const shift = .6;
  static const lap = 1.2;

  /// The light starts at the send button: degrees clockwise from three o'clock.
  static const lapStart = 16.0;

  /// `interpolatingSpring(mass: 1, stiffness:, damping:)` of the rolls and of the menu.
  static const rollStiffness = 300.0, rollDamping = 24.0;
  static const menuStiffness = 380.0, menuDamping = 26.0;

  /// `.timingCurve(0.23, 1, 0.32, 1, duration: 0.13)` of a press.
  static const press = .13;

  // autoPlay loop, in seconds from its start.
  static const openAt = .8;
  static const pressLead = .15;
  static const pointAfter = .9;
  static const chooseAfter = 1.15;
  static const focusAt = 2.9;
  static const typeAt = 3.2;
  static const typeSpan = 2.2;
  static const sendAt = 5.9;
  static const reopenAt = 7.3;
  static const loop = 10.0;

  /// After the last touch, the loop waits this long before it starts again.
  static const resume = 3.0;

  /// Milliseconds before each key, used in turn: uneven like a hand, the same in every loop.
  static const rhythm = [
    90.0,
    60,
    110,
    70,
    50,
    130,
    80,
    60,
    100,
    70,
    150,
    60,
    90,
  ];

  /// The moment each letter of the script lands.
  static List<double> keyTimes(int count) {
    var total = 0.0;
    final sums = <double>[];
    for (var i = 0; i < count; i++) {
      total += rhythm[i % rhythm.length] / 1000;
      sums.add(total);
    }
    final pace = total > typeSpan ? typeSpan / total : 1.0;
    return [for (final s in sums) typeAt + s * pace];
  }
}

enum ModeSwitcherInputIcon { bolt, scales, bulb, flask }

class ModeSwitcherInputMode {
  const ModeSwitcherInputMode({
    required this.label,
    required this.short,
    required this.icon,
    required this.warm,
    required this.cool,
  });

  /// The name in the menu, and the shorter one on the pill.
  final String label, short;
  final ModeSwitcherInputIcon icon;

  /// The colours this mode gives the glows and the border: left end and right end.
  final int warm, cool;
}

/// A colour kept as its three channels, so two of them can be mixed frame by frame.
class ModeSwitcherInputTint {
  const ModeSwitcherInputTint(this.r, this.g, this.b);
  ModeSwitcherInputTint.hex(int hex)
    : r = ((hex >> 16) & 0xff) / 255,
      g = ((hex >> 8) & 0xff) / 255,
      b = (hex & 0xff) / 255;

  final double r, g, b;

  /// Halfway to white: the colour of what a glow lights up.
  ModeSwitcherInputTint get pale =>
      mixed(const ModeSwitcherInputTint(1, 1, 1), .55);

  ModeSwitcherInputTint mixed(ModeSwitcherInputTint o, double k) =>
      ModeSwitcherInputTint(
        r + (o.r - r) * k,
        g + (o.g - g) * k,
        b + (o.b - b) * k,
      );

  Color color([double opacity = 1]) =>
      Color.from(alpha: clamp01(opacity), red: r, green: g, blue: b);
}

/// One animated value: a SwiftUI animation retargeted from where it stands, as a closed form of
/// the time since it started (timing curve or `interpolatingSpring`), with an optional delay.
class ModeSwitcherInputSlot {
  ModeSwitcherInputSlot(double value) : from = value, to = value;

  double from, to, start = -1e9;
  bool _spring = false;
  Curve _curve = Curves.linear;
  double _duration = 1, _stiffness = 1, _damping = 1, _velocity = 0;

  double at(double now) {
    if (from == to) return to;
    final time = now - start;
    if (time <= 0) return from;
    if (_spring) {
      return spring(
        from,
        to,
        time,
        velocity: _velocity,
        stiffness: _stiffness,
        damping: _damping,
      );
    }
    return from + (to - from) * _curve.transform(clamp01(time / _duration));
  }

  double _slope(double now) {
    if (from == to || now - start <= 0) return 0;
    return (at(now + 1e-4) - at(now - 1e-4)) / 2e-4;
  }

  double get _span => _spring
      ? springSettleTime(stiffness: _stiffness, damping: _damping)
      : _duration;

  bool settled(double now) => from == to || now - start >= _span;

  void jump(double value) {
    from = value;
    to = value;
  }

  void timing(
    double target,
    double now,
    Curve curve,
    double duration, [
    double delay = 0,
  ]) {
    if (target == to && from == to) return;
    if (target == to && !_spring && _curve == curve) return;
    from = at(now);
    to = target;
    start = now + delay;
    _spring = false;
    _curve = curve;
    _duration = duration;
  }

  /// `interpolatingSpring(mass: 1, stiffness:, damping:)` (damping as SwiftUI's coefficient),
  /// keeping the velocity it had when retargeted.
  void springTo(double target, double now, double stiffness, double damping) {
    if (target == to) return;
    final v = _slope(now);
    from = at(now);
    to = target;
    start = now;
    _spring = true;
    _velocity = v;
    _stiffness = stiffness;
    _damping = damping / (2 * math.sqrt(stiffness));
  }
}

/// Outlines in 16 pt boxes (the chevron in a 10 pt one), the same strings in the three stacks.
abstract final class ModeSwitcherInputGlyph {
  static const plus = 'M 8 3.6 L 8 12.4 M 3.6 8 L 12.4 8';
  static const feather =
      'M 12.8 3.2 C 9.6 2.6 6.6 3.8 5.4 6.4 C 4.8 7.8 4.9 9.4 5.4 10.6 L 8.6 10.6 C 10.6 10.2 12.2 8.8 12.8 6.8 C 13.2 5.6 13.2 4.4 12.8 3.2 Z M 2.8 13.2 L 9.6 6.4';
  static const wave =
      'M 2.8 6.6 L 2.8 9.4 M 5.4 4.6 L 5.4 11.4 M 8 2.8 L 8 13.2 M 10.6 5.2 L 10.6 10.8 M 13.2 6.8 L 13.2 9.2';
  static const plane = 'M 13.6 2.4 L 2.4 6.9 L 6.9 9.1 L 9.1 13.6 Z';
  static const check = 'M 3.4 8.4 L 6.6 11.4 L 12.6 4.8';
  static const chevron = 'M 2.5 3.8 L 5 6.3 L 7.5 3.8';

  static String mode(ModeSwitcherInputIcon icon) => switch (icon) {
    ModeSwitcherInputIcon.bolt =>
      'M 9 1.8 L 3.8 9 L 7.6 9 L 7 14.2 L 12.2 7 L 8.4 7 Z',
    ModeSwitcherInputIcon.scales =>
      'M 8 2.6 L 8 13.4 M 4.8 13.4 L 11.2 13.4 M 3.2 4.6 L 12.8 4.6 M 1.6 9.2 L 3.4 4.8 L 5.2 9.2 C 5.2 10.03 4.39 10.7 3.4 10.7 C 2.41 10.7 1.6 10.03 1.6 9.2 M 10.8 9.2 L 12.6 4.8 L 14.4 9.2 C 14.4 10.03 13.59 10.7 12.6 10.7 C 11.61 10.7 10.8 10.03 10.8 9.2',
    ModeSwitcherInputIcon.bulb =>
      'M 6 10.4 C 4.6 9.6 3.8 8.2 3.8 6.6 C 3.8 4.3 5.7 2.4 8 2.4 C 10.3 2.4 12.2 4.3 12.2 6.6 C 12.2 8.2 11.4 9.6 10 10.4 L 10 11.6 L 6 11.6 Z M 6.6 13.8 L 9.4 13.8',
    ModeSwitcherInputIcon.flask =>
      'M 6 2.4 L 10 2.4 M 6.8 2.4 L 6.8 6.4 L 3.4 12 C 2.9 12.9 3.5 13.8 4.5 13.8 L 11.5 13.8 C 12.5 13.8 13.1 12.9 12.6 12 L 9.2 6.4 L 9.2 2.4 M 5 10.2 L 11 10.2',
  };

  static final _cache = <String, Path>{};

  /// "M x y L x y C x1 y1 x2 y2 x y Z": absolute commands, separated by spaces.
  static Path path(String d) => _cache[d] ??= () {
    final path = Path();
    var command = 'M';
    final n = <double>[];
    for (final token in d.split(' ')) {
      final number = double.tryParse(token);
      if (number == null) {
        command = token;
        n.clear();
        if (command == 'Z') path.close();
        continue;
      }
      n.add(number);
      if (command == 'M' && n.length == 2) path.moveTo(n[0], n[1]);
      if (command == 'L' && n.length == 2) path.lineTo(n[0], n[1]);
      if (command == 'C' && n.length == 6) {
        path.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
      }
    }
    return path;
  }();
}
