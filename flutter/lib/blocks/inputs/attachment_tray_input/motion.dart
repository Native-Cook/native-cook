import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Swift's `Metrics`: the composer's sizes, springs and the autoplay script.
abstract final class AttachmentTrayInputMotion {
  static const width = 350.0;

  /// The composer with its tray open; the tray grows upwards inside this box.
  static const height = 174.0;
  static const radius = 24.0;
  static const pad = 4.0;
  static const trayHeight = 40.0;
  static const trayInset = 4.0;
  static const chipHeight = 32.0;
  static const chipGap = 6.0;
  static const nameMax = 118.0;
  static const cardRadius = 20.0;
  static const textHeight = 48.0;
  static const control = 36.0;
  static const tool = 30.0;
  static const previewWidth = 300.0;
  static const previewTop = 44.0;
  static const summaryHeight = 138.0;
  static const dropHeight = 22.0;
  static const hold = .3;
  static const retract = .16;
  static const foldDelay = .15;

  /// The card's height (14 + 48 + 12 + 36 + 12) and where it starts in the box: it is anchored
  /// to the bottom, so the tray grows upwards and the card never moves.
  static const cardHeight = 122.0;
  static const cardTop = height - pad - cardHeight;

  /// The preview card: 12 + 22 + 4 + 16 + 10 + 138 + 12.
  static const previewHeight = 214.0;

  // autoPlay loop, in seconds from its start.
  static const addAt = [.95, 1.85, 2.75];
  static const pressLead = .15;
  static const holdAt = 3.9;
  static const holdTime = .3;
  static const releaseAt = 6.5;
  static const removeAt = [7.3, 7.85, 8.4];
  static const loop = 10.0;

  /// After the last touch, the loop waits this long before it starts again.
  static const resume = 3.0;

  static const settle = Cubic(.23, 1, .32, 1);
}

/// One file the attach button adds.
class AttachmentTrayInputFile {
  const AttachmentTrayInputFile({
    required this.name,
    required this.kind,
    required this.meta,
    required this.title,
    required this.summary,
  });

  final String name;

  /// 0 pdf, 1 image, 2 folder.
  final int kind;
  final String meta;
  final String title;
  final String summary;

  static const defaults = [
    AttachmentTrayInputFile(
      name: 'folder 3',
      kind: 2,
      meta: 'FOLDER · 12 ITEMS · 48MB',
      title: 'Trip planning',
      summary:
          'Twelve files: three itineraries, two hotel confirmations, the car rental voucher and a shared budget sheet that was last edited on Jan 24.',
    ),
    AttachmentTrayInputFile(
      name: 'cloud.png',
      kind: 1,
      meta: 'PNG · 1.1MB · 2048 × 1365',
      title: 'Cloud over a ridge',
      summary:
          'A single cumulus cloud above a dark mountain ridge under a clear blue sky, lit from the left in the late afternoon. No people, no text.',
    ),
    AttachmentTrayInputFile(
      name: 'contract-agreement brief.pdf',
      kind: 0,
      meta: 'PDF · 2.3MB · 93 LINES',
      title: 'Service Agreement',
      summary:
          'This Service Agreement is entered into as of Jan 27, by and between the Client and the Provider, each with a mailing address on file. The Provider agrees to perform the services described in Exhibit A, in accordance with the terms and conditions of this Agreement, by the dates set out in its schedule.',
    ),
  ];
}

/// One SwiftUI animated value as a closed form of the block's clock: retargeting starts from where
/// the value is at that moment (velocity is not carried over).
class TrayAnim {
  TrayAnim(double value) : from = value, to = value;

  double from, to;
  double _start = -1e9, _k = 1, _z = 1, _dur = 0, _end = -1e9;
  Curve? _curve;

  double at(double now) {
    if (now >= _end) return to;
    final t = now - _start;
    if (t <= 0) return from;
    final curve = _curve;
    if (curve != null)
      return from + (to - from) * curve.transform(clamp01(t / _dur));
    return spring(from, to, t, stiffness: _k, damping: _z);
  }

  bool settled(double now) => now >= _end;

  /// SwiftUI `interpolatingSpring(mass: 1, stiffness: k, damping: c)`.
  void springTo(
    double target,
    double now,
    double k,
    double c, {
    double delay = 0,
  }) {
    if (_retarget(target, now)) return;
    _start = now + delay;
    _k = k;
    _z = c / (2 * math.sqrt(k));
    _curve = null;
    _end = _start + springSettleTime(stiffness: _k, damping: _z, epsilon: 1e-4);
  }

  void timingTo(
    double target,
    double now,
    Curve curve,
    double duration, {
    double delay = 0,
  }) {
    if (_retarget(target, now)) return;
    _start = now + delay;
    _dur = duration;
    _curve = curve;
    _end = _start + duration;
  }

  /// Jumps to [value] at once.
  void set(double value) {
    from = to = value;
    _end = -1e9;
  }

  bool _retarget(double target, double now) {
    if (target == to) return true;
    from = at(now);
    to = target;
    return false;
  }
}
