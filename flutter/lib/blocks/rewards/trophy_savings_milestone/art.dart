import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'paper_data.dart';

/// The SVG subset of TrophySavingsMilestonePaths.parse (M L H V Q C Z, absolute).
Path tsmPath(String source) {
  final tokens = RegExp(
    r'[MLHVQCZmlhvqcz]|[-+]?(?:[0-9]*\.)?[0-9]+(?:[eE][-+]?[0-9]+)?',
  ).allMatches(source).map((m) => m.group(0)!).toList();
  var i = 0, command = 'M';
  final path = Path();
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  double number() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Za-z]').hasMatch(tokens[i])) command = tokens[i++];
    switch (command) {
      case 'M':
        x = number();
        y = number();
        path.moveTo(x, y);
        sx = x;
        sy = y;
        command = 'L';
      case 'L':
        x = number();
        y = number();
        path.lineTo(x, y);
      case 'H':
        x = number();
        path.lineTo(x, y);
      case 'V':
        y = number();
        path.lineTo(x, y);
      case 'Q':
        final cx = number(), cy = number();
        x = number();
        y = number();
        path.quadraticBezierTo(cx, cy, x, y);
      case 'C':
        final ax = number(), ay = number(), bx = number(), by = number();
        x = number();
        y = number();
        path.cubicTo(ax, ay, bx, by, x, y);
      case 'Z' || 'z':
        path.close();
        x = sx;
        y = sy;
        command = 'M';
      default:
        throw StateError('Unsupported trophy path command $command');
    }
  }
  return path;
}

Color _c(int r, int g, int b, [double a = 1]) => Color.fromRGBO(r, g, b, a);

/// Hero-space shapes (TrophySavingsMilestonePaths).
abstract final class TsmShapes {
  static final bowl = tsmPath(
    'M139 120C166 105 226 105 252 120C252 157 240 186 214 208C208 215 202 218 195.5 219C189 218 183 216 178 211C150 190 140 156 139 120Z',
  );
  static final facet = tsmPath(
    'M159 111C157 151 165 178 172 192C176 201 181 209 185 214C176 195 172 154 174 110Z',
  );
  static final glint = tsmPath(
    'M174 122L176.5 127.5L183.5 130L176.5 132.5L174 138L171.5 132.5L164.5 130L171.5 127.5Z',
  );
  static final gold = tsmPath(
    'M139 120C166 105 226 105 252 120C252 157 240 186 214 208C208 215 202 218 195.5 219C189 218 183 216 178 211C150 190 140 156 139 120Z M137.5 108.5C137.5 101.7 163.5 96.2 195.5 96.2C228.1 96.2 254.5 101.7 254.5 108.5L253 120C226 105 166 105 138.5 120Z M182.5 214.5H208.5Q211.5 214.5 211.5 217.5V221Q211.5 224 208.5 224H182.5Q179.5 224 179.5 221V217.5Q179.5 214.5 182.5 214.5Z M189 222C192 223 200 223 203.5 222V237C204.5 250 216 255 226.5 257V261C211 256 180 256 165 261V257C176 255 189 249 189 237Z M158.5 262C160.5 259 162.5 257.5 166.5 256.5C183 254.5 208 254.5 225 256.5C229 257.5 231.5 259 232.5 262L232 266H158.5Z',
  );
}

/// The flat faceted trophy (TrophySavingsMilestoneArtwork) in its 176 x 214 frame.
void tsmPaintArtwork(Canvas canvas) {
  final handleGold = _c(255, 179, 28);
  final handle = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = handleGold;
  canvas.drawPath(
    Path()
      ..moveTo(29.5, 27)
      ..lineTo(3.5, 27)
      ..cubicTo(3.3, 35, 4, 44, 7.3, 53)
      ..cubicTo(14.5, 70, 31.5, 81, 48.5, 88),
    handle,
  );
  canvas.drawPath(
    Path()
      ..moveTo(146.5, 27)
      ..lineTo(172.5, 27)
      ..cubicTo(172.7, 35, 172, 44, 168.7, 53)
      ..cubicTo(161.5, 70, 144.5, 81, 127.5, 88),
    handle,
  );
  final bowl = Path()
    ..moveTo(31, 24)
    ..cubicTo(58, 9, 118, 9, 144, 24)
    ..cubicTo(144, 61, 132, 90, 106, 112)
    ..cubicTo(100, 119, 94, 122, 87.5, 123)
    ..cubicTo(81, 122, 75, 120, 70, 115)
    ..cubicTo(42, 94, 32, 60, 31, 24)
    ..close();
  canvas.drawPath(bowl, Paint()..color = _c(255, 226, 102));
  canvas
    ..save()
    ..clipPath(bowl)
    ..drawPath(
      Path()
        ..moveTo(51, 15)
        ..cubicTo(49, 55, 57, 82, 64, 96)
        ..cubicTo(68, 105, 73, 113, 77, 118)
        ..cubicTo(68, 99, 64, 58, 66, 14)
        ..close(),
      Paint()..color = _c(255, 240, 171),
    )
    ..drawPath(
      Path()
        ..moveTo(135.5, 20.5)
        ..lineTo(144, 24)
        ..cubicTo(144, 61, 132, 90, 106, 112)
        ..cubicTo(100, 119, 94, 122, 87.5, 123)
        ..cubicTo(101, 114, 119, 94, 128, 70)
        ..cubicTo(133, 51, 135, 35, 135.5, 20.5)
        ..close(),
      Paint()..color = _c(255, 214, 50),
    )
    ..restore();

  final lip = Path()
    ..moveTo(29.5, 12.5)
    ..cubicTo(29.5, 5.7, 55.5, 0.2, 87.5, 0.2)
    ..cubicTo(120.1, 0.2, 146.5, 5.7, 146.5, 12.5)
    ..lineTo(145, 24)
    ..cubicTo(118, 9, 58, 9, 30.5, 24)
    ..close();
  canvas.drawPath(
    lip,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(29.5, 8),
        const Offset(146.5, 8),
        [_c(255, 211, 69), _c(255, 205, 65), _c(255, 207, 67)],
        [0, .55, 1],
      ),
  );
  canvas
    ..save()
    ..clipPath(lip)
    ..drawPath(
      Path()
        ..moveTo(51, 0)
        ..lineTo(67, 0)
        ..lineTo(66, 23)
        ..lineTo(50, 24)
        ..close(),
      Paint()..color = const Color.fromRGBO(255, 255, 255, .45),
    )
    ..restore();
  canvas.drawPath(
    Path()
      ..moveTo(30.5, 24)
      ..cubicTo(58, 9, 118, 9, 145, 24),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = _c(242, 182, 47),
  );
  canvas.drawPath(
    Path()
      ..moveTo(66, 26)
      ..lineTo(68.5, 31.5)
      ..lineTo(75.5, 34)
      ..lineTo(68.5, 36.5)
      ..lineTo(66, 42)
      ..lineTo(63.5, 36.5)
      ..lineTo(56.5, 34)
      ..lineTo(63.5, 31.5)
      ..close(),
    Paint()..color = const Color.fromRGBO(255, 255, 255, .88),
  );

  final stemGold = _c(255, 204, 69);
  canvas.drawPath(
    Path()
      ..moveTo(81, 126)
      ..cubicTo(84, 127, 92, 127, 95.5, 126)
      ..lineTo(95.5, 141)
      ..cubicTo(96.5, 154, 108, 159, 118.5, 161)
      ..lineTo(118.5, 165)
      ..cubicTo(103, 160, 72, 160, 57, 165)
      ..lineTo(57, 161)
      ..cubicTo(68, 159, 81, 153, 81, 141)
      ..close(),
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(88, 126),
        const Offset(88, 165),
        [_c(255, 207, 75), stemGold],
      ),
  );
  canvas
    ..drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(71.5, 118.5, 32, 9.5),
        const Radius.circular(3),
      ),
      Paint()..color = _c(243, 172, 44),
    )
    ..drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(73, 119.5, 29, 6.5),
        const Radius.circular(2),
      ),
      Paint()..color = _c(255, 210, 75),
    )
    ..drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(73.5, 120, 28, 2),
        const Radius.circular(1),
      ),
      Paint()..color = _c(255, 228, 119),
    );
  canvas.drawPath(
    Path()
      ..moveTo(50.5, 166)
      ..cubicTo(52.5, 163, 54.5, 161.5, 58.5, 160.5)
      ..cubicTo(75, 158.5, 100, 158.5, 117, 160.5)
      ..cubicTo(121, 161.5, 123.5, 163, 124.5, 166)
      ..lineTo(124, 171)
      ..lineTo(50.5, 171)
      ..close(),
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(88, 159),
        const Offset(88, 171),
        [_c(255, 210, 77), stemGold],
      ),
  );

  final base = RRect.fromRectAndRadius(
    const Rect.fromLTWH(43, 170, 91, 44),
    const Radius.circular(5),
  );
  canvas.drawRRect(
    base,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(88, 170),
        const Offset(88, 214),
        [_c(111, 87, 80), _c(108, 85, 79), _c(108, 85, 79), _c(105, 83, 77)],
        [0, .25, .8, 1],
      ),
  );
  final broad = Path()
    ..moveTo(85, 170)
    ..lineTo(100, 170)
    ..lineTo(66, 214)
    ..lineTo(51, 214)
    ..close();
  final narrow = Path()
    ..moveTo(114, 170)
    ..lineTo(121, 170)
    ..lineTo(87, 214)
    ..lineTo(80, 214)
    ..close();
  canvas
    ..save()
    ..clipRRect(base)
    ..drawRect(
      const Rect.fromLTWH(43, 170, 1.5, 44),
      Paint()..color = _c(99, 81, 73),
    )
    ..drawPath(broad, Paint()..color = _c(255, 246, 238, .35))
    ..drawPath(narrow, Paint()..color = _c(222, 209, 207, .45))
    ..restore();
  final plaque = RRect.fromRectAndRadius(
    const Rect.fromLTWH(59, 177.5, 58, 23),
    const Radius.circular(2),
  );
  canvas
    ..drawRRect(
      plaque,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(88, 177.5),
          const Offset(88, 200.5),
          [_c(255, 175, 40), _c(255, 173, 39)],
        ),
    )
    ..save()
    ..clipRRect(plaque)
    ..drawPath(broad, Paint()..color = _c(255, 255, 155, .7))
    ..drawPath(narrow, Paint()..color = _c(255, 233, 196, .45))
    ..restore();
}

/// The dart in the target beside the title (TrophySavingsMilestoneTargetGlyph), 32 x 26.
void tsmPaintTarget(Canvas canvas) {
  Rect ellipse(double x, double y, double rx, double ry) =>
      Rect.fromLTWH(x - rx, y - ry, 2 * rx, 2 * ry);
  canvas
    ..save()
    ..translate(11.1, 14.5)
    ..rotate(-43 * math.pi / 180)
    ..translate(-11.1, -14.5)
    ..drawOval(
      ellipse(11.45, 15.05, 9.25, 11.65),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(2.2, 3.4),
          const Offset(20.7, 26.7),
          [rgb(0xF05C60), rgb(0xC72E38), rgb(0x86232A)],
          [0, .48, 1],
        ),
    )
    ..drawOval(
      ellipse(10.85, 14.2, 8.9, 11.05),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(1.95, 3.15),
          const Offset(19.75, 25.25),
          [rgb(0xE54D52), rgb(0xD1353E), rgb(0xBB2732)],
          [0, .55, 1],
        ),
    )
    ..drawOval(
      ellipse(10.65, 13.95, 6.95, 8.95),
      Paint()..color = rgb(0xFFF0E4),
    )
    ..drawOval(ellipse(10.65, 13.95, 5.15, 6.9), Paint()..color = rgb(0xC52D36))
    ..drawOval(ellipse(10.5, 13.8, 3.25, 4.7), Paint()..color = rgb(0xFFF0E3))
    ..drawOval(ellipse(10.5, 13.8, 1.75, 2.65), Paint()..color = rgb(0xB6232D))
    ..restore();
  canvas
    ..drawPath(
      tsmPath('M11.25 14.85L12.8 10.7L15.05 12.5Z'),
      Paint()..color = rgb(0xA3672C),
    )
    ..drawPath(
      tsmPath('M13.25 12.25L23.9 2.7L25.55 4.5L14.5 13.6Z'),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(13.25, 13.6),
          const Offset(25.55, 2.7),
          [rgb(0x2A7380), rgb(0x54ADB5), rgb(0x87D1D2)],
          [0, .5, 1],
        ),
    )
    ..drawPath(
      tsmPath('M14.25 11.8L24.25 2.9'),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65
        ..color = rgb(0xA0DDDA),
    )
    ..drawPath(
      tsmPath('M22.15 3.85L23.55 .55L27.65 .25L26.55 3.75L24.55 5.6Z'),
      Paint()..color = rgb(0x6EBEC1),
    )
    ..drawPath(
      tsmPath('M22.15 3.85L24.55 5.6L26.55 3.75L24.55 2.6Z'),
      Paint()..color = rgb(0x3E939D),
    )
    ..drawPath(
      tsmPath('M24.3 4.55L27.7 3.9L31.65 5.6L31.6 7.25L27.65 7.1L24.1 5.85Z'),
      Paint()..color = rgb(0x2F737D),
    )
    ..drawPath(
      tsmPath('M25.1 4.8L28.15 4.65L31.65 5.6L27.7 5.8Z'),
      Paint()..color = rgb(0x58A4AC),
    )
    ..drawPath(
      tsmPath('M24.15 4.9L27.1 2.2'),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..strokeCap = StrokeCap.round
        ..color = rgb(0x276E78),
    );
}

/// The three metric icons: a 32 pt circle and one-point white strokes.
void tsmPaintMetricIcon(Canvas canvas, int kind, Color color) {
  canvas.drawOval(const Rect.fromLTWH(0, 0, 32, 32), Paint()..color = color);
  final path = Path();
  switch (kind) {
    case 0:
      path
        ..addOval(const Rect.fromLTWH(10, 10, 12, 12))
        ..addOval(const Rect.fromLTWH(12.5, 12.5, 7, 7))
        ..moveTo(16, 16)
        ..lineTo(22.5, 9.5)
        ..moveTo(19.5, 9.5)
        ..lineTo(22.5, 9.5)
        ..lineTo(22.5, 12.5);
    case 1:
      path
        ..addOval(const Rect.fromLTWH(10, 10, 12, 12))
        ..moveTo(16, 12.5)
        ..lineTo(16, 16.5)
        ..lineTo(18.5, 18);
    default:
      path
        ..moveTo(11, 13)
        ..lineTo(21, 13)
        ..moveTo(18, 10)
        ..lineTo(21, 13)
        ..lineTo(18, 16)
        ..moveTo(21, 19)
        ..lineTo(11, 19)
        ..moveTo(14, 16)
        ..lineTo(11, 19)
        ..lineTo(14, 22);
  }
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFFFFFFF),
  );
}

/// One confetti piece of the reference (TrophySavingsMilestonePaperField.Piece).
class TsmPiece {
  TsmPiece(
    this.x,
    this.y,
    this.length,
    this.width,
    this.angle,
    this.bend,
    this.color,
    this.kind,
    this.opacity,
  ) : face = Path(),
      fold = Path() {
    final h = length / 2, s = width / 2, b = bend;
    if (kind == 'yellowCurl') {
      face.addPath(
        tsmPath(
          'M10 -29C-2 -28 -7 -23 -2 -14C13 6 7 9 -5 16C-10 20 -12 23 -12 29',
        ),
        Offset.zero,
      );
    } else if (kind == 'greenCurl') {
      face.addPath(
        tsmPath(
          'M2 -23C-7 -22 -10 -8 0 -12C11 -18 13 -6 3 -6C-10 -7 -12 9 0 8C12 7 11 19 9 23',
        ),
        Offset.zero,
      );
    } else if (kind == 'speck') {
      face.addOval(Rect.fromLTWH(-s, -h, width, length));
    } else if (kind == 'arc') {
      face
        ..moveTo(-h, -s)
        ..quadraticBezierTo(0, -b - s, h, -s)
        ..lineTo(h, s)
        ..quadraticBezierTo(0, -b + s, -h, s)
        ..close();
    } else {
      face
        ..moveTo(-s, -h)
        ..quadraticBezierTo(0, -h + b, s, -h)
        ..cubicTo(s * 0.9, -h * 0.28, s * 0.3, h * 0.36, s * 0.8, h)
        ..quadraticBezierTo(0, h - b, -s, h)
        ..cubicTo(-s * 0.3, h * 0.26, -s * 1.3, -h * 0.24, -s, -h)
        ..close();
      fold
        ..moveTo(-s, -h)
        ..quadraticBezierTo(0, -h + b, s, -h)
        ..lineTo(s * 0.3, -h * 0.4)
        ..close();
    }
  }

  final double x, y, length, width, angle, bend, opacity;
  final int color;
  final String kind;
  final Path face, fold;
  bool get curl => kind == 'yellowCurl' || kind == 'greenCurl';
}

/// The confetti field over and under the cup, and the streamer.
class TsmPaper {
  static const _colors = [0xF37E87, 0xEF98CD, 0x68BFE8, 0xA5DC63, 0xF5D264];
  static final pieces = [
    for (final p in tsmPieces)
      TsmPiece(
        p.$1,
        p.$2,
        p.$3,
        p.$4,
        p.$5,
        p.$6,
        _colors[p.$7],
        tsmKinds[p.$8],
        p.$9,
      ),
  ];
  static const _travel = <(double, double, double)>[
    (-24, -22, -1),
    (-27, -14, 1),
    (28, -22, -1),
    (18, 30, 1),
    (-30, 12, -1),
    (26, 30, 1), //
    (-10, 10, 1),
    (12, -12, -1),
    (-6, -12, 1),
    (13, 6, -1),
    (12, 10, 1),
    (12, -8, -1), //
    (9, -9, 1),
    (-13, 12, -1),
    (-7, 12, -1),
    (-12, 11, 1),
    (-9, -8, 1),
    (10, 8, -1), //
  ];
  static const _crestFacing = [
    0.24,
    math.pi - 0.3,
    -0.32,
    math.pi + 0.24,
    0.36,
    -0.24,
  ];
  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _shadowBlur = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);

  static void _source(Canvas canvas, TsmPiece p, double alpha) {
    final color = rgb(p.color, p.opacity * alpha);
    if (p.curl) {
      canvas.drawPath(
        p.face,
        _stroke
          ..strokeWidth = p.width
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    } else {
      canvas.drawPath(p.face, _fill..color = color);
      if (p.kind != 'speck' && p.kind != 'arc') {
        canvas.drawPath(
          p.fold,
          _fill..color = Color.fromRGBO(255, 255, 255, .18 * p.opacity * alpha),
        );
      }
    }
  }

  /// The pieces that never move, recorded once.
  static ui.Picture recordStatic() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (var id = 0; id < pieces.length; id++) {
      if (tsmMovingIds.contains(id)) continue;
      final p = pieces[id];
      canvas
        ..save()
        ..translate(p.x, p.y)
        ..rotate(p.angle * math.pi / 180);
      _source(canvas, p, 1);
      canvas.restore();
    }
    return recorder.endRecording();
  }

  static double _smooth(double x) => TsmMotion.smooth(x);

  /// The rear glow behind the cup as the paper is fed.
  static void paintGlow(Canvas canvas, TsmScene scene) {
    final power = scene.active && !scene.reduced
        ? _smooth((scene.progress - 0.08) / 0.74)
        : 0.0;
    if (power <= 0) return;
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 393, 350),
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.radial(
          const Offset(196, 157),
          190,
          [
            rgb(0xFFD887, 0.35 * power),
            rgb(0xFFE3AD, 0.24 * power),
            rgb(0xFFF0CB, 0.055 * power),
            rgb(0xFFF0CB, 0),
          ],
          [0, .45, .82, 1],
        ),
    );
    _fill.shader = null;
  }

  static final _lip = Paint();

  /// One moving piece ([index] 0..5 near the viewer, 6..17 behind the cup).
  static void paintPiece(Canvas canvas, TsmScene scene, int index) {
    final piece = pieces[tsmMovingIds[index]];
    final near = index < 6;
    final start = scene.wakeStarts[index];
    final age = (scene.clock - start) / scene.cadence - (near ? 0 : 0.04);
    var px = 0.0,
        py = 0.0,
        rotation = 0.0,
        sx = 1.0,
        sy = 1.0,
        lift = 0.0,
        reverse = 0.0;
    if (scene.active && !scene.reduced && start >= 0 && age >= 0) {
      final flutter = age <= 0.72
          ? math.sin(math.pi * age / 0.72) * math.exp(-1.7 * age)
          : 0.0;
      final held = _smooth(scene.progress / 0.65) * _smooth(age / 0.16);
      final breeze = _smooth(age / 0.1) * (1 - _smooth((age - 0.56) / 0.28));
      final after =
          scene.contactStart >= 0 &&
          scene.clock - scene.contactStart > 0.12 * scene.cadence;
      final recoil = after
          ? _smooth((0.98 - scene.progress) / 0.25) *
                math.sin(math.pi * scene.progress)
          : 0.0;
      final wind = math.max(
        breeze * (0.25 + 0.75 * _smooth(scene.progress / 0.5)),
        0.6 * recoil,
      );
      final energy = TsmMotion.clamp(0.8 * held + 0.3 * flutter);
      final t = _travel[index];
      final scale = 1 + (near ? 0.64 : 0.22) * energy, i = index.toDouble();
      final raw =
          t.$3 *
          ((near ? 3.3 : 2.6) * wind * math.sin(age * 7.5 + i * 0.81) +
              1.8 * flutter);
      final crest = near
          ? _smooth((scene.progress - 0.78) / 0.22) * _smooth(age / 0.16)
          : 0.0;
      final flip =
          raw * (1 - 0.95 * crest) +
          (near ? _crestFacing[index] : 0) * crest +
          0.12 * wind * math.sin(age * 6 + i) * crest;
      final facing = math.cos(flip);
      final sf = math.sin(flip);
      px =
          t.$1 * energy +
          (near ? 10 : 5.5) * wind * math.sin(age * 9 + i * 0.81);
      py =
          t.$2 * energy +
          (near ? 9 : 5) * wind * math.cos(age * 7.5 + i * 0.67);
      rotation =
          t.$3 * 0.55 * energy +
          (near ? 1.05 : 0.75) * wind * math.sin(age * 8.5 + i * 0.73);
      sx =
          scale *
          math.max(0.075, facing.abs()) *
          (near ? 1 + 0.72 * energy : 1);
      sy = scale * (1 - 0.06 * sf * sf);
      lift = energy;
      reverse = _smooth(-facing / 0.16);
    }
    canvas
      ..save()
      ..translate(piece.x, piece.y);
    if (!near || lift != 0) {
      canvas.translate(px, py);
      final axis =
          (piece.angle + (piece.kind == 'arc' ? 90 : 0)) * math.pi / 180;
      canvas
        ..rotate(rotation + (near ? axis : 0))
        ..scale(sx, sy);
      if (near) canvas.rotate(-axis);
    }
    if (lift > 0) {
      canvas
        ..save()
        ..translate(1, near ? 3 : 1.5)
        ..rotate(piece.angle * math.pi / 180);
      final paint = near ? _shadowBlur : _fill;
      canvas.drawPath(
        piece.face,
        paint..color = rgb(0x66515A, lift * (near ? 0.19 : 0.07)),
      );
      canvas.restore();
    }
    canvas.rotate(piece.angle * math.pi / 180);
    _source(canvas, piece, 1);
    if (reverse > 0) {
      final factor = near ? 0.84 : 0.78, c = piece.color;
      final r = (((c >> 16) & 255) * factor).round(),
          g = (((c >> 8) & 255) * factor).round();
      final b = ((c & 255) * factor).round();
      canvas.drawPath(
        piece.face,
        _fill..color = Color.fromRGBO(r, g, b, reverse),
      );
    }
    if (near && lift > 0) {
      final arc = piece.kind == 'arc';
      final start = Offset(
        arc ? 0 : -piece.width / 2,
        arc ? -piece.width / 2 - piece.bend : 0,
      );
      final end = Offset(
        arc ? 0 : piece.width / 2,
        arc ? piece.width / 2 - piece.bend : 0,
      );
      final a = lift * 0.28;
      canvas.drawPath(
        piece.face,
        _lip
          ..color = const Color(0xFFFFFFFF)
          ..shader = ui.Gradient.linear(
            start,
            end,
            [
              const Color(0x00000000),
              const Color(0x00000000),
              Color.fromRGBO(255, 249, 237, 0.8 * a),
              Color.fromRGBO(80, 28, 58, 0.45 * a),
            ],
            [0, .72, .86, 1],
          ),
      );
      _lip.shader = null;
    }
    if (lift > 0) {
      canvas.drawPath(
        piece.face,
        _stroke
          ..strokeWidth = .55
          ..strokeCap = StrokeCap.butt
          ..color = rgb(0xFFF4DF, lift * (near ? 0.45 : 0.2)),
      );
    }
    canvas.restore();
  }
}

/// The pink paper streamer (TrophySavingsMilestoneRibbon), one layer at a time.
class TsmRibbon {
  static const _front = [0xFBA4BA, 0xF57D9E, 0xF57D9E, 0xD9507C];
  static const _reverse = [0xD25D82, 0xA92C56, 0xA92C56, 0x8E2048];
  static const _edge = [0xD25078, 0xC34C70, 0xC34C70, 0xB13E64];
  static const _seam = [0xD46C88, 0xD56D89, 0xED7A99, 0xEE7B9A];

  // Per span: 3 bands of 2 triangles = 18 vertices.
  static const _max = TsmStreamer.maxStations * 18;
  static final _positions = Float32List(_max * 2);
  static final _colors = Int32List(_max);
  static final _outline = Path();
  static final _coil = Path();
  static final _paint = Paint();
  static final _vertexPaint = Paint()..isAntiAlias = false;
  static final _stops = Float64List(4);
  static final _ca = Float64List(12), _cb = Float64List(12);

  static void _palette(TsmStreamer s, int i, Float64List out) {
    final f = s.sf[i];
    final source = f.abs() < 0.09 ? _edge : (f >= 0 ? _front : _reverse);
    final j = s.sj[i];
    for (var k = 0; k < 4; k++) {
      final a = source[k], b = _seam[k];
      for (var ch = 0; ch < 3; ch++) {
        final shift = 16 - ch * 8;
        final av = ((a >> shift) & 255).toDouble(),
            bv = ((b >> shift) & 255).toDouble();
        out[k * 3 + ch] = av + (bv - av) * j;
      }
    }
  }

  static void paint(
    Canvas canvas,
    TsmStreamer s,
    bool foreground,
    ui.Image? roll,
  ) {
    if (!foreground && s.coilOpacity > 0) _drawCoil(canvas, s);
    _silhouette(s, foreground);
    if (foreground && s.meshOpacity > 0) {
      canvas
        ..save()
        ..clipPath(TsmShapes.bowl)
        ..translate(0, 1.2)
        ..drawPath(
          _outline,
          _paint..color = Color.fromRGBO(92, 41, 31, 0.13 * s.meshOpacity),
        )
        ..restore();
    }
    if (s.meshOpacity > 0) {
      var n = 0;
      final alpha = (s.meshOpacity.clamp(0.0, 1.0) * 255).round() << 24;
      for (var i = 0; i + 1 < s.stations; i++) {
        if (!s.spanLive[i] || s.spanForeground[i] != foreground) continue;
        _palette(s, i, _ca);
        _palette(s, i + 1, _cb);
        final edgeWidth = math.min(
          0.08,
          0.65 / math.max(0.8, (s.sw[i] + s.sw[i + 1]) * 0.5),
        );
        _stops
          ..[0] = 0
          ..[1] = edgeWidth
          ..[2] = 1 - edgeWidth
          ..[3] = 1;
        for (var band = 0; band < 3; band++) {
          // Corners: a/b station, at stop band and band + 1.
          for (final corner in const [0, 1, 2, 1, 3, 2]) {
            final atB = corner == 1 || corner == 3;
            final k = band + (corner >= 2 ? 1 : 0);
            final idx = atB ? i + 1 : i;
            final half = s.sw[idx] * 0.5;
            final nx = -s.sty[idx], ny = s.stx[idx];
            final lx = s.sx[idx] + nx * half, ly = s.sy[idx] + ny * half;
            final rx = s.sx[idx] - nx * half, ry = s.sy[idx] - ny * half;
            final q = _stops[k];
            _positions[n * 2] = lx + (rx - lx) * q;
            _positions[n * 2 + 1] = ly + (ry - ly) * q;
            final r = (_ca[k * 3] + _cb[k * 3]) * .5,
                g = (_ca[k * 3 + 1] + _cb[k * 3 + 1]) * .5;
            final b = (_ca[k * 3 + 2] + _cb[k * 3 + 2]) * .5;
            _colors[n] = alpha | r.round() << 16 | g.round() << 8 | b.round();
            n++;
          }
        }
      }
      if (n > 0) {
        final vertices = ui.Vertices.raw(
          VertexMode.triangles,
          Float32List.sublistView(_positions, 0, n * 2),
          colors: Int32List.sublistView(_colors, 0, n),
        );
        canvas
          ..save()
          ..clipPath(_outline)
          ..drawVertices(vertices, BlendMode.dst, _vertexPaint)
          ..restore();
        vertices.dispose();
      }
    }
    final rollAlpha =
        s.rollOpacity * s.meshOpacity * TsmMotion.smooth((s.rollWidth - 3) / 6);
    if (roll != null && s.rollForeground == foreground && rollAlpha > 0) {
      canvas
        ..save()
        ..translate(s.rollX, s.rollY)
        ..rotate(math.atan2(s.rollTy, s.rollTx))
        ..scale(s.tipLength / 36, s.rollWidth / 34)
        ..drawImageRect(
          roll,
          Rect.fromLTWH(0, 0, roll.width.toDouble(), roll.height.toDouble()),
          const Rect.fromLTWH(-16, -25, 64, 64),
          _paint
            ..color = Color.fromRGBO(255, 255, 255, rollAlpha.clamp(0.0, 1.0))
            ..filterQuality = FilterQuality.medium,
        )
        ..restore();
    }
  }

  static double _lx(TsmStreamer s, int i) => s.sx[i] - s.sty[i] * s.sw[i] * .5;
  static double _ly(TsmStreamer s, int i) => s.sy[i] + s.stx[i] * s.sw[i] * .5;
  static double _rx(TsmStreamer s, int i) => s.sx[i] + s.sty[i] * s.sw[i] * .5;
  static double _ry(TsmStreamer s, int i) => s.sy[i] - s.stx[i] * s.sw[i] * .5;

  /// One closed outline per run of spans of this layer: left rail forward, right rail back.
  static void _run(TsmStreamer s, int first, int last) {
    if (first < 0) return;
    _outline.moveTo(_lx(s, first), _ly(s, first));
    for (var i = first + 1; i <= last + 1; i++) {
      _outline.lineTo(_lx(s, i), _ly(s, i));
    }
    for (var i = last + 1; i >= first; i--) {
      _outline.lineTo(_rx(s, i), _ry(s, i));
    }
    _outline.close();
  }

  static void _silhouette(TsmStreamer s, bool foreground) {
    _outline.reset();
    var first = -1, last = -1;
    for (var i = 0; i + 1 < s.stations; i++) {
      if (!s.spanLive[i]) continue;
      if (s.spanForeground[i] == foreground) {
        if (first < 0) first = i;
        last = i;
      } else {
        _run(s, first, last);
        first = -1;
      }
    }
    _run(s, first, last);
  }

  static void _drawCoil(Canvas canvas, TsmStreamer s) {
    final k = s.coilScale, jx = s.coilJointX, jy = s.coilJointY;
    const fx = TsmStreamer.feedJointX, fy = TsmStreamer.feedJointY;
    _coil
      ..reset()
      ..moveTo(jx + (44.08 - fx) * k, jy + (138.8 - fy) * k)
      ..quadraticBezierTo(
        jx + (44.76 - fx) * k,
        jy + (172.05 - fy) * k,
        jx + (40 - fx) * k,
        jy + (154 - fy) * k,
      )
      ..quadraticBezierTo(
        jx + (37.28 - fx) * k,
        jy + (141.65 - fy) * k,
        jx,
        jy,
      );
    canvas.drawPath(
      _coil,
      _paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.coilWidth
        ..strokeCap = StrokeCap.round
        ..color = rgb(0xFF7F8C, s.coilOpacity),
    );
    _paint
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.butt;
  }
}
