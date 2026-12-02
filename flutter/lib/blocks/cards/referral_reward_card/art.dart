import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/painting.dart';

import 'motion.dart';

/// The seven portraits and the glass shader, loaded once.
abstract final class ReferralRewardResources {
  static final portraits = List<ui.Image?>.filled(7, null);
  static ui.FragmentProgram? glass;
  static Future<void>? _loading;

  static bool get ready => glass != null && portraits.every((p) => p != null);

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      glass = await ui.FragmentProgram.fromAsset(
        'lib/blocks/cards/referral_reward_card/glass.frag',
      );
    } catch (_) {
      glass = null; // the plain surface stands in
    }
    for (var i = 0; i < 7; i++) {
      final data = await rootBundle.load(
        'lib/blocks/cards/referral_reward_card/assets/${RrFriend.all[i].name.toLowerCase()}.png',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      portraits[i] = (await codec.getNextFrame()).image;
    }
  }
}

Path _polyline(List<List<double>> lines) {
  final p = Path();
  for (final l in lines) {
    p.moveTo(l[0], l[1]);
    for (var i = 2; i < l.length; i += 2) {
      p.lineTo(l[i], l[i + 1]);
    }
  }
  return p;
}

/// The three reward icons (24-point line art) and the spark on the gift disc.
abstract final class RrIcons {
  static final gift = Path()
    ..moveTo(6, 9)
    ..lineTo(18, 9)
    ..quadraticBezierTo(20, 9, 20, 11)
    ..lineTo(20, 19)
    ..quadraticBezierTo(20, 21, 18, 21)
    ..lineTo(6, 21)
    ..quadraticBezierTo(4, 21, 4, 19)
    ..lineTo(4, 11)
    ..quadraticBezierTo(4, 9, 6, 9)
    ..close()
    ..moveTo(4, 13)
    ..lineTo(20, 13)
    ..moveTo(12, 9)
    ..lineTo(12, 21)
    ..moveTo(12, 9)
    ..cubicTo(12, 5.5, 10, 3, 8, 3)
    ..cubicTo(5, 3, 5, 7, 8, 8)
    ..lineTo(12, 9)
    ..cubicTo(12, 5.5, 14, 3, 16, 3)
    ..cubicTo(19, 3, 19, 7, 16, 8)
    ..lineTo(12, 9);
  static final ticket = Path()
    ..moveTo(5, 4.5)
    ..lineTo(19, 4.5)
    ..quadraticBezierTo(21, 4.5, 21, 6.5)
    ..lineTo(21, 9)
    ..cubicTo(19.5, 9, 18, 10.5, 18, 12)
    ..cubicTo(18, 13.5, 19.5, 15, 21, 15)
    ..lineTo(21, 17.5)
    ..quadraticBezierTo(21, 19.5, 19, 19.5)
    ..lineTo(5, 19.5)
    ..quadraticBezierTo(3, 19.5, 3, 17.5)
    ..lineTo(3, 15)
    ..cubicTo(4.5, 15, 6, 13.5, 6, 12)
    ..cubicTo(6, 10.5, 4.5, 9, 3, 9)
    ..lineTo(3, 6.5)
    ..quadraticBezierTo(3, 4.5, 5, 4.5)
    ..close()
    ..moveTo(14, 7.5)
    ..lineTo(14, 10)
    ..moveTo(14, 14)
    ..lineTo(14, 16.5);
  static final crown = Path()
    ..moveTo(3, 7)
    ..lineTo(7.5, 11)
    ..lineTo(12, 4)
    ..lineTo(16.5, 11)
    ..lineTo(21, 7)
    ..lineTo(18, 16.5)
    ..lineTo(18, 18)
    ..quadraticBezierTo(18, 20, 16, 20)
    ..lineTo(8, 20)
    ..quadraticBezierTo(6, 20, 6, 18)
    ..lineTo(6, 16.5)
    ..close()
    ..moveTo(6, 16.5)
    ..lineTo(18, 16.5);
  static final spark = Path()
    ..moveTo(12, 7)
    ..quadraticBezierTo(13, 11, 17, 12)
    ..quadraticBezierTo(13, 13, 12, 17)
    ..quadraticBezierTo(11, 13, 7, 12)
    ..quadraticBezierTo(11, 11, 12, 7)
    ..close();
  static final rewards = [gift, ticket, crown];
  static final check = _polyline([
    [-3.3, .2, -1, 2.5, 3.4, -2.2],
  ]);
  static final checkMetric = check.computeMetrics().first;
}

/// The comet's ribbon: 41 samples back along a route, tapered, capped round at its head. The scratch
/// arrays are kept; only the outline `Path` is new each frame.
class RrRibbon {
  final _x = Float64List(41),
      _y = Float64List(41),
      _r = Float64List(41),
      _nx = Float64List(41),
      _ny = Float64List(41);
  final _pt = [0.0, 0.0];

  /// A route: the referral path, or the reward's arc from [from] to [to].
  void _point(RrPath? path, Offset from, Offset to, double u) {
    if (path != null) {
      path.at(u, _pt);
      return;
    }
    final w = RrMath.inOut(u), r = 1 - w;
    _pt[0] = r * r * from.dx + 2 * r * w * from.dx + w * w * to.dx;
    _pt[1] = r * r * from.dy + 2 * r * w * (to.dy + 18) + w * w * to.dy;
  }

  Path? build(
    double progress,
    double initialRadius,
    RrPath? path, [
    Offset from = Offset.zero,
    Offset to = Offset.zero,
  ]) {
    var n = 0;
    for (var s = 0; s <= 40; s++) {
      final sp = progress - s * .005;
      if (sp < 0 || sp >= 1) continue;
      _point(path, from, to, sp);
      final reach = math.min(40.0, math.max(progress / .005, 1.0));
      final taper = math.pow(math.max(1 - s / reach, 0.0), 1.3).toDouble();
      final born = math.min(progress / .06, 1.0);
      _x[n] = _pt[0];
      _y[n] = _pt[1];
      _r[n] =
          (initialRadius * (1 - born) + 3.2 * born) *
          taper *
          (sp > .9 ? (1 - sp) / .1 : 1);
      n++;
    }
    if (n < 2) {
      if (n == 1 && initialRadius > 0 && _r[0] > 0) {
        return Path()..addOval(
          Rect.fromCircle(center: Offset(_x[0], _y[0]), radius: _r[0]),
        );
      }
      return null;
    }
    for (var i = 0; i < n; i++) {
      final a = math.max(i - 1, 0), b = math.min(i + 1, n - 1);
      final dx = _x[a] - _x[b], dy = _y[a] - _y[b];
      final len = math.max(math.sqrt(dx * dx + dy * dy), 1e-300);
      _nx[i] = -dy / len;
      _ny[i] = dx / len;
    }
    final p = Path()..moveTo(_x[0] + _nx[0] * _r[0], _y[0] + _ny[0] * _r[0]);
    for (var i = 1; i < n; i++) {
      p.lineTo(_x[i] + _nx[i] * _r[i], _y[i] + _ny[i] * _r[i]);
    }
    for (var i = n - 1; i >= 0; i--) {
      p.lineTo(_x[i] - _nx[i] * _r[i], _y[i] - _ny[i] * _r[i]);
    }
    for (var j = 1; j < 6; j++) {
      final phi = j * math.pi / 6, c = math.cos(phi), s = math.sin(phi);
      p.lineTo(
        _x[0] + _r[0] * (-_nx[0] * c + _ny[0] * s),
        _y[0] + _r[0] * (-_ny[0] * c - _nx[0] * s),
      );
    }
    return p..close();
  }
}
