import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// UIFont.systemFont line height per point size (17 pt -> 20.29).
const _lineHeight = 1.1934;

TextStyle _type(
  double size,
  int hex,
  FontWeight weight, {
  double alpha = 1,
  double kerning = 0,
}) => typeStyle(
  size,
  rgb(hex, alpha),
  weight: weight,
  lineHeight: size * _lineHeight,
  kerning: kerning,
);

/// The board's rects for one screen size and safe area.
class DotMatrixWidgetsLayout {
  DotMatrixWidgetsLayout(this.size, this.insets) {
    final full = size.width - 46;
    final half = (full - 17) / 2;
    final icon = (half - 17) / 2;
    final top = insets.top + 64;
    _tiles = [
      Rect.fromLTWH(23, top + 170 + half, full, 230),
      Rect.fromLTWH(23, top + 153, half, half),
      for (var kind = 0; kind < 4; kind++)
        Rect.fromLTWH(
          23 + half + 17 + (kind % 2) * (icon + 17),
          top + 153 + (kind ~/ 2) * (icon + 17),
          icon,
          icon,
        ),
      Rect.fromLTWH(23, top, full, 136),
    ];
  }

  final Size size;
  final EdgeInsets insets;
  late final List<Rect> _tiles;

  /// Tile [n]: 0 calendar, 1 weather, 2...5 icons, 6 map.
  Rect tile(int n) => _tiles[n];
}

/// The block's static art, recorded once per size and fonts, and the calendar drawn per frame.
class DotMatrixWidgetsArt {
  DotMatrixWidgetsLayout? layout;
  ui.Picture? backdrop;
  final _tiles = List<ui.Picture?>.filled(DotMatrixWidgetsMotion.tiles, null);

  final _fill = Paint()..isAntiAlias = true;
  final _days = [
    for (var day = 1; day < 32; day++)
      (
        '$day',
        _type(
          12,
          day >= 12 && day <= 15 ? 0x0B0B0D : 0xC9C9CF,
          day >= 12 && day <= 15 ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
  ];
  final _dayFills = <int, Paint>{};

  void drop() {
    backdrop?.dispose();
    backdrop = null;
    for (var i = 0; i < _tiles.length; i++) {
      _tiles[i]?.dispose();
      _tiles[i] = null;
    }
    layout = null;
  }

  void prepare(Size size, EdgeInsets insets) {
    final old = layout;
    if (old != null &&
        old.size == size &&
        old.insets == insets &&
        backdrop != null)
      return;
    drop();
    final l = layout = DotMatrixWidgetsLayout(size, insets);
    backdrop = _record((c) => _paintBackdrop(c, size, insets));
    _tiles[1] = _record((c) => _paintWeather(c, l.tile(1).size));
    for (var kind = 0; kind < 4; kind++) {
      _tiles[2 + kind] = _record(
        (c) => _paintIcon(c, l.tile(2 + kind).size, kind),
      );
    }
    _tiles[6] = _record((c) => _paintMap(c, l.tile(6).size));
  }

  ui.Picture tile(int n) => _tiles[n]!;

  static ui.Picture _record(void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  // MARK: backdrop and type

  void _paintBackdrop(Canvas canvas, Size size, EdgeInsets insets) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [rgb(0x2C7FB8), rgb(0x1B5D8E), rgb(0x123F63)],
          [0, .5, 1],
        ),
    );
    final grid = Path();
    for (var i = 0; i < 30; i++) {
      grid
        ..moveTo(0, i * 30.0)
        ..lineTo(size.width, i * 30.0);
    }
    for (var i = 0; i < 15; i++) {
      grid
        ..moveTo(i * 30.0, 0)
        ..lineTo(i * 30.0, 900);
    }
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawPath(
      grid,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .12),
    );
    canvas.restore();

    final w = size.width;
    final title = textPainter('Tiles', _type(20, 0xFFFFFF, FontWeight.w900));
    final edit = textPainter(
      'Edit home screen',
      _type(14, 0xFFFFFF, FontWeight.w600, alpha: .75),
    );
    final mid = insets.top + 8 + 17;
    title.paint(canvas, Offset(23, mid - title.height / 2));
    edit.paint(canvas, Offset(w - 23 - edit.width, mid - edit.height / 2));

    final body = textPainter(
      'Hold any tile to resize it, or drag it somewhere new.',
      typeStyle(15, rgb(0xFFFFFF, .8), lineHeight: 21, kerning: -.23),
      width: w - 46,
    );
    final heading = textPainter(
      'Your stack is ready',
      _type(26, 0xFFFFFF, FontWeight.w900, kerning: -.6),
    );
    final bodyTop = size.height - insets.bottom - 18 - body.height;
    body.paint(canvas, Offset(23, bodyTop));
    heading.paint(canvas, Offset(23, bodyTop - 6 - heading.height));
  }

  // MARK: tiles

  static RSuperellipse _shape(Size size, double radius) =>
      RSuperellipse.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(radius),
      );

  void _paintMap(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRSuperellipse(_shape(size, 26));
    canvas.drawColor(rgb(0xEEF0EC), BlendMode.src);
    canvas.save();
    final scale = math.min(size.width / 347, size.height / 136);
    canvas.translate(
      (size.width - 347 * scale) / 2,
      (size.height - 136 * scale) / 2,
    );
    canvas.scale(scale);
    final river = Path()
      ..moveTo(0, 96)
      ..cubicTo(80, 80, 140, 120, 220, 98)
      ..cubicTo(300, 76, 320, 70, 347, 82)
      ..lineTo(347, 104)
      ..cubicTo(300, 96, 250, 126, 200, 120)
      ..cubicTo(150, 114, 80, 104, 0, 116)
      ..close();
    canvas.drawPath(river, Paint()..color = rgb(0x9CCBF0));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(240, 14, 80, 46),
        const Radius.circular(10),
      ),
      Paint()..color = rgb(0xCDE8C3),
    );
    final road = Paint()..style = PaintingStyle.stroke;
    for (final (a, b, width, colour) in const [
      (Offset(0, 40), Offset(347, 30), 9.0, 0xFFFFFF),
      (Offset(120, 0), Offset(150, 136), 11.0, 0xFFFFFF),
      (Offset(0, 64), Offset(347, 60), 5.0, 0xFFFFFF),
      (Offset(210, 0), Offset(196, 136), 7.0, 0xFFD27A),
    ]) {
      road
        ..strokeWidth = width
        ..color = rgb(colour);
      canvas.drawLine(a, b, road);
    }
    const dot = Offset(140, 52);
    canvas.drawCircle(dot, 11, Paint()..color = rgb(0x1F7BFF));
    canvas.drawCircle(
      dot,
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = rgb(0xFFFFFF),
    );
    canvas.restore();

    final label = textPainter(
      '12 min to Studio',
      _type(12, 0x1C1C1E, FontWeight.w700),
    );
    final pill = Rect.fromLTWH(12, size.height - 10 - 26, label.width + 20, 26);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(pill, const Radius.circular(13)),
      Paint()..color = rgb(0xFFFFFF),
    );
    label.paint(
      canvas,
      Offset(pill.left + 10, pill.center.dy - label.height / 2),
    );
    canvas.restore();
  }

  void _paintWeather(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRSuperellipse(_shape(size, 26));
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
          rgb(0x4FA3FF),
          rgb(0x1F5BEA),
        ]),
    );
    var y = 14.0;
    final place = textPainter(
      'Harbourview ◂',
      _type(13, 0xFFFFFF, FontWeight.w700),
    );
    place.paint(canvas, Offset(14, y));
    y += place.height + 2;
    final degrees = textPainter('18°', _type(44, 0xFFFFFF, FontWeight.w300));
    degrees.paint(canvas, Offset(14, y));
    y += degrees.height + 4;
    canvas.drawCircle(Offset(22, y + 8), 8, Paint()..color = rgb(0xFFD34D));
    y += 16 + 6;
    final sky = textPainter(
      'Mostly sunny',
      _type(13, 0xFFFFFF, FontWeight.w700),
    );
    sky.paint(canvas, Offset(14, y));
    y += sky.height;
    textPainter(
      'H:21° L:12°',
      _type(12, 0xFFFFFF, FontWeight.w600, alpha: .8),
    ).paint(canvas, Offset(14, y));
    canvas.restore();
  }

  void _paintIcon(Canvas canvas, Size size, int kind) {
    canvas.save();
    canvas.clipRSuperellipse(_shape(size, 18));
    canvas.drawColor(rgb(kind == 3 ? 0x1C1C1E : 0xFFFFFF), BlendMode.src);
    canvas.clipRect(
      Rect.fromCenter(center: size.center(Offset.zero), width: 46, height: 46),
    );
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(23);
    final fill = Paint();
    final stroke = Paint()..style = PaintingStyle.stroke;
    switch (kind) {
      case 0:
        canvas.drawCircle(
          Offset.zero,
          .85,
          stroke
            ..strokeWidth = .08
            ..color = rgb(0xD7D9DE),
        );
        canvas.drawPath(
          Path()
            ..moveTo(.5, -.5)
            ..lineTo(.08, .08)
            ..lineTo(-.08, -.08)
            ..close(),
          fill..color = rgb(0xE8344A),
        );
        canvas.drawPath(
          Path()
            ..moveTo(-.5, .5)
            ..lineTo(-.08, -.08)
            ..lineTo(.08, .08)
            ..close(),
          fill..color = rgb(0x2F6BFF),
        );
      case 1:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-.85, -.55, 1.7, 1.2),
            const Radius.circular(.25),
          ),
          fill..color = rgb(0x1C1C1E),
        );
        canvas.drawCircle(
          const Offset(0, .05),
          .38,
          fill..color = rgb(0xFFFFFF),
        );
        canvas.drawCircle(
          const Offset(0, .05),
          .24,
          fill..color = rgb(0x1C1C1E),
        );
      case 2:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-.85, -.6, 1.7, 1.2),
            const Radius.circular(.2),
          ),
          fill..color = rgb(0x2F80FF),
        );
        canvas.drawPath(
          Path()
            ..moveTo(-.85, -.5)
            ..lineTo(0, .15)
            ..lineTo(.85, -.5),
          stroke
            ..strokeWidth = .12
            ..color = rgb(0xFFFFFF),
        );
      default:
        const start = -0.7571101181, sweep = 5.4695011867 + 0.7571101181;
        final note = Path()
          ..moveTo(-.2, .6)
          ..lineTo(-.2, -.6)
          ..lineTo(.6, -.8)
          ..lineTo(.6, .4)
          ..moveTo(-.2, .6)
          ..arcTo(
            Rect.fromCircle(
              center: const Offset(-0.381706700507647, 0.771706700507647),
              radius: .25,
            ),
            start,
            sweep,
            false,
          )
          ..moveTo(.6, .4)
          ..arcTo(
            Rect.fromCircle(
              center: const Offset(0.418293299492353, 0.571706700507647),
              radius: .25,
            ),
            start,
            sweep,
            false,
          );
        canvas.drawPath(
          note,
          stroke
            ..strokeWidth = .14
            ..color = rgb(0xFF4F7B),
        );
    }
    canvas.restore();
  }

  /// The dot-matrix calendar at loop time [clock]: only the streak's colours change.
  void paintCalendar(Canvas canvas, Size size, double clock) {
    canvas.save();
    canvas.clipRSuperellipse(_shape(size, 30));
    canvas.drawColor(rgb(0x0B0B0D), BlendMode.src);
    final month = textPainter(
      'OCTOBER',
      _type(18, 0xE8E8EC, FontWeight.w300, kerning: 1),
    );
    month.paint(canvas, Offset(20, 50 - month.height));
    final year = textPainter('2026', _type(22, 0xE8E8EC, FontWeight.w300));
    year.paint(canvas, Offset(size.width - 20 - year.width, 50 - year.height));
    _fill.color = rgb(0x1E1E22);
    for (var col = 0; col < 3; col++) {
      canvas.drawCircle(Offset(35.0 + col * 44, 65), 15, _fill);
    }
    for (var day = 1; day < 32; day++) {
      final index = day + 2;
      final centre = Offset(35.0 + index % 7 * 44, 65.0 + index ~/ 7 * 34);
      final hex = DotMatrixWidgetsMotion.dayColour(day, clock);
      canvas.drawCircle(
        centre,
        15,
        _dayFills[hex] ??= Paint()..color = rgb(hex),
      );
      final (text, style) = _days[day - 1];
      final painter = textPainter(text, style);
      painter.paint(
        canvas,
        centre - Offset(painter.width / 2, painter.height / 2),
      );
    }
    canvas.restore();
  }
}
