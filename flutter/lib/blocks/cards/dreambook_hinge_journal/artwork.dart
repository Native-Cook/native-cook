import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// SwiftUI's `.serif` design (New York); other platforms fall back.
const dhjSerif = '.AppleSystemUIFontSerif';
const _serifFallback = ['New York', 'Georgia', 'serif'];

/// New York's line height per point (close to SF's).
const _lineHeight = 1.2;

TextStyle dhjSerifStyle(
  double size,
  int hex, {
  FontWeight weight = FontWeight.w400,
  double? lineHeight,
}) => TextStyle(
  fontFamily: dhjSerif,
  fontFamilyFallback: _serifFallback,
  fontSize: size,
  fontWeight: weight,
  color: rgb(hex),
  height: (lineHeight ?? size * _lineHeight) / size,
  leadingDistribution: TextLeadingDistribution.even,
);

/// The reference's hash (`fract(sin(v * 12.9898) * 43758.5453)`).
double dhjHash(double value) {
  final n = math.sin(value * 12.9898) * 43758.5453;
  return n - n.floorToDouble();
}

/// SF Symbols the block uses, drawn as paths in a box of [size] points about [centre].
abstract final class DreambookHingeJournalSymbols {
  static Paint _stroke(Color colour, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = colour;

  /// `slider.horizontal.3`, ultra light.
  static void sliders(Canvas canvas, Offset c, double size, Color colour) {
    final s = size / 17, p = _stroke(colour, .9 * s);
    for (var i = -1; i <= 1; i++) {
      final y = c.dy + i * 5 * s;
      final knob = c.dx + (i == 0 ? -3.5 : 3.5) * s;
      canvas.drawLine(Offset(c.dx - 8 * s, y), Offset(knob - 1.8 * s, y), p);
      canvas.drawLine(Offset(knob + 1.8 * s, y), Offset(c.dx + 8 * s, y), p);
      canvas.drawCircle(Offset(knob, y), 1.8 * s, p);
    }
  }

  /// `circle.inset.filled`.
  static void insetCircle(Canvas canvas, Offset c, double size, Color colour) {
    final s = size / 16;
    canvas.drawCircle(c, 6.8 * s, _stroke(colour, .8 * s));
    canvas.drawCircle(c, 5.2 * s, Paint()..color = colour);
  }

  /// `pencil.line`, ultra light.
  static void pencilLine(Canvas canvas, Offset c, double size, Color colour) {
    final s = size / 24, p = _stroke(colour, .9 * s);
    final tip = Offset(c.dx - 7 * s, c.dy + 6 * s);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(tip.dx + 1 * s, tip.dy - 3.4 * s)
      ..lineTo(c.dx + 6.2 * s, c.dy - 8 * s)
      ..lineTo(c.dx + 8.4 * s, c.dy - 5.8 * s)
      ..lineTo(tip.dx + 3.4 * s, tip.dy - 1 * s)
      ..close();
    canvas.drawPath(path, p);
    canvas.drawLine(
      Offset(c.dx - 9 * s, c.dy + 9 * s),
      Offset(c.dx + 9 * s, c.dy + 9 * s),
      p,
    );
  }

  /// `sparkle`: a four-point star with concave sides.
  static void sparkle(
    Canvas canvas,
    Offset c,
    double size,
    Color colour, {
    bool fill = true,
  }) {
    final r = size * .42, k = r * .12;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(
      path,
      fill ? (Paint()..color = colour) : _stroke(colour, size / 26),
    );
  }

  /// `moon.stars.fill`.
  static void moonStars(Canvas canvas, Offset c, double size, Color colour) {
    final s = size / 23;
    final moon = Path.combine(
      ui.PathOperation.difference,
      Path()..addOval(
        Rect.fromCircle(center: c + Offset(-1.5 * s, 1.5 * s), radius: 8 * s),
      ),
      Path()..addOval(
        Rect.fromCircle(center: c + Offset(3.2 * s, -2.6 * s), radius: 7 * s),
      ),
    );
    final fill = Paint()..color = colour;
    canvas.drawPath(moon, fill);
    sparkle(canvas, c + Offset(5.5 * s, -6.5 * s), 7 * s, colour);
    sparkle(canvas, c + Offset(8.6 * s, -.6 * s), 4.6 * s, colour);
  }

  /// `xmark`.
  static void xmark(Canvas canvas, Offset c, double size, Color colour) {
    final r = size * .36, p = _stroke(colour, size * .1);
    canvas.drawLine(c + Offset(-r, -r), c + Offset(r, r), p);
    canvas.drawLine(c + Offset(r, -r), c + Offset(-r, r), p);
  }
}

/// The two cover faces and the screen's static layers, recorded once (fonts included).
class DreambookHingeJournalArt {
  ui.Picture? front, back, background, headerRow, calendar, footer;

  static const _coverShape = (2.0, 17.0); // leading radius, trailing radius

  static final coverRRect = RRect.fromRectAndCorners(
    const Rect.fromLTWH(0, 0, 253, 352),
    topLeft: Radius.circular(_coverShape.$1),
    bottomLeft: Radius.circular(_coverShape.$1),
    topRight: Radius.circular(_coverShape.$2),
    bottomRight: Radius.circular(_coverShape.$2),
  );

  bool get ready => front != null;

  void drop() {
    for (final p in [front, back, background, headerRow, calendar, footer]) {
      p?.dispose();
    }
    front = back = background = headerRow = calendar = footer = null;
  }

  void prepare() {
    if (ready) return;
    front = _record(_paintFront);
    back = _record(_paintBack);
    background = _record(_paintBackground);
    headerRow = _record(_paintHeaderRow);
    calendar = _record(_paintCalendar);
    footer = _record(_paintFooter);
  }

  static ui.Picture _record(void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  static void _grain(Canvas canvas) {
    final p = Paint()
      ..strokeWidth = .45
      ..color = rgb(0xFFFFFF, .03);
    for (var i = 0; i < 240; i++) {
      final x = dhjHash(i + 12.0) * 253, y = dhjHash(i + 39.0) * 352;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + 1 + dhjHash(i.toDouble()) * 4, y + .5),
        p,
      );
    }
  }

  static void _centred(Canvas canvas, TextPainter painter, Offset centre) =>
      painter.paint(
        canvas,
        centre - Offset(painter.width / 2, painter.height / 2),
      );

  void _paintFront(Canvas canvas) {
    final shape = coverRRect;
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      shape.outerRect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(253, 352),
          [rgb(0x4A484B), rgb(0x484649), rgb(0x454346)],
          [0, .5, 1],
        ),
    );
    _grain(canvas);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 12, 352),
      Paint()..color = rgb(0x373538, .35),
    );
    canvas.drawRect(
      const Rect.fromLTWH(10, 1, 1.2, 350),
      Paint()..color = rgb(0xFFFFFF, .035),
    );
    final title = textPainter('Night Atlas', dhjSerifStyle(24, 0xB8B4B9));
    final titleShadow = textPainter(
      'Night Atlas',
      dhjSerifStyle(24, 0x000000).copyWith(color: rgb(0, .5)),
    );
    _centred(canvas, titleShadow, const Offset(126.5, 74));
    _centred(canvas, title, const Offset(126.5, 73));
    _centred(
      canvas,
      textPainter('Notes from the night.', dhjSerifStyle(12, 0x99959B)),
      const Offset(126.5, 99),
    );
    DreambookHingeJournalSymbols.moonStars(
      canvas,
      const Offset(126.5, 316),
      23,
      rgb(0, .4),
    );
    DreambookHingeJournalSymbols.moonStars(
      canvas,
      const Offset(126.5, 315),
      23,
      rgb(0x8F8B91),
    );
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(.35),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = rgb(0xFFFFFF, .09),
    );
  }

  void _paintBack(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 0, 253, 352);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(253, 0), [
          rgb(0x514C52),
          rgb(0x413C43),
        ]),
    );
    _grain(canvas);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 12, 352),
      Paint()..color = rgb(0, .15),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(13).deflate(.5),
        const Radius.circular(4),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .035),
    );
  }

  void _paintBackground(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 0, 393, 852);
    canvas.drawRect(rect, Paint()..color = rgb(0x2A2629));
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 852),
          [rgb(0x242225, 0), rgb(0x242225, 0), rgb(0x242225, .65)],
          [0, .5, 1],
        ),
    );
  }

  /// The header's fixed row: date and the settings glyph.
  void _paintHeaderRow(Canvas canvas) {
    _centred(
      canvas,
      textPainter('Thursday, 15 October', dhjSerifStyle(16, 0xA5A1A5)),
      const Offset(196.5, 72),
    );
    DreambookHingeJournalSymbols.sliders(
      canvas,
      const Offset(365, 72),
      17,
      rgb(0xA5A1A5),
    );
  }

  void _paintCalendar(Canvas canvas) {
    canvas.translate(196.5 - 373 / 2, 777 - 132 / 2);
    final shape = RSuperellipse.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 373, 132),
      const Radius.circular(27),
    );
    canvas.drawRSuperellipse(shape, Paint()..color = rgb(0x454246));
    canvas.drawRSuperellipse(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .045),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(165.5, 9, 42, 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = rgb(0xFFFFFF, .25),
    );
    textPainter(
      'October 2026 ›',
      dhjSerifStyle(15, 0xCDC9CD, weight: FontWeight.w500),
    ).paint(canvas, const Offset(21, 24));
    DreambookHingeJournalSymbols.insetCircle(
      canvas,
      const Offset(338, 34),
      16,
      rgb(0xCDC9CD),
    );
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    for (var i = 0; i < 7; i++) {
      _centred(
        canvas,
        textPainter(days[i], dhjSerifStyle(10, 0xABA7AB)),
        Offset(15 + 49 * i + 24.5, 63 + 8.5),
      );
      final day = 12 + i;
      final centre = Offset(15 + 49 * i + 24.5, 82 + 14);
      if (day == 15)
        canvas.drawCircle(centre, 13, Paint()..color = rgb(0xFFFFFF, .08));
      _centred(
        canvas,
        textPainter(
          '$day',
          dhjSerifStyle(
            14,
            day == 15 ? 0xD8D4D8 : 0x8C888D,
            weight: day == 15 ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
        centre,
      );
    }
  }

  void _paintFooter(Canvas canvas) {
    final capsule = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(196.5, 767), width: 333, height: 94),
      const Radius.circular(47),
    );
    canvas.drawRRect(
      capsule.shift(const Offset(0, 2)),
      Paint()
        ..color = rgb(0, .16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    canvas.drawRRect(
      capsule,
      Paint()
        ..shader = ui.Gradient.linear(
          capsule.outerRect.topCenter,
          capsule.outerRect.bottomCenter,
          [rgb(0x858286), rgb(0x626064), rgb(0x4B484D)],
          [0, .5, 1],
        ),
    );
    canvas.drawRRect(
      capsule,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = ui.Gradient.linear(
          capsule.outerRect.topCenter,
          capsule.outerRect.bottomCenter,
          [rgb(0xFFFFFF, .6), rgb(0xFFFFFF, .04)],
        ),
    );
    canvas.drawRect(
      Rect.fromCenter(center: const Offset(196.5, 767), width: 1, height: 90),
      Paint()..color = rgb(0, .22),
    );
    canvas.drawRect(
      Rect.fromCenter(center: const Offset(197.3, 767), width: .7, height: 88),
      Paint()..color = rgb(0xFFFFFF, .08),
    );
    for (final (label, x, pencil) in const [
      ('Write', 113.25, true),
      ('Reflect', 279.75, false),
    ]) {
      final text = textPainter(label, dhjSerifStyle(18, 0xDBD7DC));
      final top = 767 - (30 + 3 + text.height) / 2;
      final colour = rgb(0xDBD7DC);
      if (pencil) {
        DreambookHingeJournalSymbols.pencilLine(
          canvas,
          Offset(x, top + 15),
          24,
          colour,
        );
      } else {
        DreambookHingeJournalSymbols.sparkle(
          canvas,
          Offset(x, top + 15),
          24,
          colour,
          fill: false,
        );
      }
      text.paint(canvas, Offset(x - text.width / 2, top + 33));
    }
  }
}

/// The journal's paper face for one pose, drawn at the page frame's size (its origin at 0, 0).
class DreambookHingeJournalFace {
  static final _flecks = Float64List.fromList([
    for (var i = 0; i < 90; i++) ...[dhjHash(i + 8.0), dhjHash(i + 63.0)],
  ]);

  static final _paper = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(1, 1),
      [rgb(0xC7C4C7), rgb(0xBDBABD), rgb(0xC6C3C6)],
      [0, .5, 1],
    );
  static const _foldMax = 1.12;
  static final _fold = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(0, 120),
      [
        rgb(0, 0),
        rgb(0, .025 * _foldMax),
        rgb(0, .13 * _foldMax),
        rgb(0xFFFFFF, .025 * _foldMax),
        rgb(0xFFFFFF, 0),
      ],
      [0, .30, .49, .56, 1],
    );
  static final _fleck = Paint()..color = rgb(0x756F77, .025);
  static final _rule = Paint()..strokeWidth = .5;
  static final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .65
    ..color = rgb(0xFFFFFF, .35);
  static final _layer = Paint();

  static const _body = [
    [
      'I found a quiet stairway above',
      'the clouds. At the top, a door',
      'was already open.',
    ],
    [
      'The door was already open. I stepped',
      'into a room of little stars, and',
      'every one of them felt familiar.',
    ],
  ];

  static double _mix(double a, double b, double p) => a + (b - a) * p;

  static void paint(
    Canvas canvas,
    DreambookHingeJournalPose pose,
    Size size, {
    required bool reflected,
    required double ink,
  }) {
    final e = pose.expansion, q = pose.fullscreen;
    final width = size.width, height = size.height;
    final corner = 17 + 7 * q;
    final shape = RSuperellipse.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(corner),
    );
    canvas.save();
    canvas.clipRSuperellipse(shape);
    canvas.save();
    canvas.scale(width, height);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 1, 1), _paper);
    canvas.restore();

    final inset = _mix(18, 24, e);
    final dateY = _mix(_mix(23, 27, e), 25, q);
    final bodyY = _mix(_mix(54, 59, e), 62, q);
    final dateSize = _mix(_mix(9, 12, e), 13, q);
    final bodySize = _mix(_mix(11, 15, e), 17, q);
    final lineHeight = _mix(_mix(15, 21, e), 25, q);
    final open = math.sin(math.pi * pose.openness.clamp(0.0, 1.0));
    final fold = 1 + .12 * open;

    // Rules (only full screen) and paper flecks.
    if (q > 0) {
      _rule.color = rgb(0xA8A4A9, .18 * q);
      final start = _mix(140, 190, e);
      for (var i = 0; i < 8; i++) {
        final y = start + i * 104;
        if (y < height - 30)
          canvas.drawLine(Offset(inset, y), Offset(width - inset, y), _rule);
      }
    }
    for (var i = 0; i < 90; i++) {
      canvas.drawCircle(
        Offset(_flecks[i * 2] * width + .3, _flecks[i * 2 + 1] * height + .3),
        .3,
        _fleck,
      );
    }

    if (ink > 0) {
      final layered = ink < 1;
      if (layered) {
        _layer.color = Color.fromRGBO(255, 255, 255, ink);
        canvas.saveLayer(Offset.zero & size, _layer);
      }
      _scaledLine(
        canvas,
        'Thursday, 15 October',
        13,
        dateSize,
        0x666267,
        FontWeight.w500,
        Offset(inset, dateY),
      );
      final lines = _body[reflected ? 1 : 0];
      for (var i = 0; i < 3; i++) {
        _scaledLine(
          canvas,
          lines[i],
          17,
          bodySize,
          0x514D52,
          FontWeight.w400,
          Offset(inset, bodyY + i * lineHeight),
        );
      }
      if (layered) canvas.restore();
      final footer = (1 - q) * ink;
      if (footer > 0) {
        final faded = footer < 1;
        if (faded) {
          _layer.color = Color.fromRGBO(255, 255, 255, footer);
          canvas.saveLayer(Offset.zero & size, _layer);
        }
        textPainter(
          'Tap to write',
          dhjSerifStyle(9, 0x969197),
        ).paint(canvas, Offset(inset, height - 34));
        final page = textPainter('1 / 1', dhjSerifStyle(9, 0x969197));
        page.paint(
          canvas,
          Offset(width - 32 - page.width / 2, height - 27 - page.height / 2),
        );
        if (faded) canvas.restore();
      }
    }

    if (q < 1) {
      _fold.color = Color.fromRGBO(0, 0, 0, fold / _foldMax * (1 - q));
      canvas.save();
      canvas.translate(0, height * .5 - 60);
      canvas.drawRect(Rect.fromLTWH(0, 0, width, 120), _fold);
      canvas.restore();
    }
    canvas.restore();
    canvas.drawRSuperellipse(shape, _rim);
  }

  /// One line laid out at [reference] points and drawn scaled to [size], its top at [topLeft].
  static void _scaledLine(
    Canvas canvas,
    String text,
    double reference,
    double size,
    int hex,
    FontWeight weight,
    Offset topLeft,
  ) {
    final painter = textPainter(
      text,
      dhjSerifStyle(reference, hex, weight: weight),
    );
    canvas.save();
    canvas.translate(topLeft.dx, topLeft.dy);
    canvas.scale(size / reference);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
  }
}
