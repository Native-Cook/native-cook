import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'trips.dart';

typedef _M = ExpandingTripCardMotion;

const _ink = 0x14171A,
    _mute = 0x9A9FA6,
    _lineColor = 0xE1E3E7,
    _mint = 0x5ED3B0,
    _blue = 0x7F9CF5;
const _pink = 0xF0688A, _pinkPale = 0xFDE4EA;

Path _svg(String d) {
  final path = Path();
  final tokens = RegExp(
    r'[MLCZ]|-?\d*\.?\d+',
  ).allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    switch (tokens[i++]) {
      case 'M':
        path.moveTo(n(), n());
      case 'L':
        path.lineTo(n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      default:
        path.close();
    }
  }
  return path;
}

final _searchIcon = _svg(
  'M9 2.8 C12.42 2.8 15.2 5.58 15.2 9 C15.2 12.42 12.42 15.2 9 15.2 C5.58 15.2 2.8 12.42 2.8 9 C2.8 5.58 5.58 2.8 9 2.8 Z M13.6 13.6 L17.5 17.5',
);
final _backIcon = _svg('M12.5 4.5 L7 10 L12.5 15.5');
final _bootIcon = _svg(
  'M5 3 L9 3 L9 8.5 L13.5 10.5 C14.6 11 15.2 11.8 15.2 13 L15.2 13.8 L3.6 13.8 L3.6 10.5 C3.6 9.4 5 8.6 5 7 Z M2.8 15.6 L15.6 15.6',
);
final _arrivalIcon = _svg('M5 5 L13 13 M13 7 L13 13 L7 13 M4 16.5 L16 16.5');
final _tabIcons = [
  _svg(
    'M11 3.5 C15.14 3.5 18.5 6.86 18.5 11 C18.5 15.14 15.14 18.5 11 18.5 C6.86 18.5 3.5 15.14 3.5 11 C3.5 6.86 6.86 3.5 11 3.5 Z M3.5 11 L18.5 11 M11 3.5 C8 6 8 16 11 18.5 C14 16 14 6 11 3.5',
  ),
  _svg('M6.5 4 L15.5 4 L15.5 18 L11 14.5 L6.5 18 Z'),
  _svg(
    'M6 15 L6 10 C6 7 8 5 11 5 C14 5 16 7 16 10 L16 15 L17.5 16.5 L4.5 16.5 Z M9.5 18.5 L12.5 18.5',
  ),
];
final _mapWater = _svg(
  'M70 0 L126 0 L126 30 C110 34 96 22 84 26 C76 28 72 12 70 0 Z',
);
final _mapRoute = _svg('M10 44 C30 30 44 46 62 34 C74 26 80 30 88 22');
final _mapPin = _svg(
  'M88 24 C84 19 82.5 17 82.5 14.5 C82.5 11.5 85 9 88 9 C91 9 93.5 11.5 93.5 14.5 C93.5 17 92 19 88 24 Z',
);
final _mapDot = _svg(
  'M88 12.7 C89 12.7 89.8 13.5 89.8 14.5 C89.8 15.5 89 16.3 88 16.3 C87 16.3 86.2 15.5 86.2 14.5 C86.2 13.5 87 12.7 88 12.7 Z',
);

TextStyle _type(
  double size,
  int hex,
  FontWeight weight, {
  double tracking = 0,
  double alpha = 1,
}) => typeStyle(
  size,
  rgb(hex, alpha),
  weight: weight,
  lineHeight: size * 1.1934,
  kerning: tracking,
);

/// Draws the 340 x 600 panel for `pos`, `open` and `stage` (the reference's `ExpandingTripCardFace`).
class ExpandingTripCardFace {
  final _fill = Paint()..isAntiAlias = true;
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _layer = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _top = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 150), [
      rgb(0, .34),
      rgb(0, 0),
    ]);
  final _line = Path();

  bool _fade(Canvas canvas, Rect bounds, double alpha) {
    if (alpha >= 1) return false;
    _layer.color = Color.fromRGBO(255, 255, 255, alpha);
    canvas.saveLayer(bounds, _layer);
    return true;
  }

  /// [text] centred vertically in a frame [h] tall whose top-left is ([x], [top]).
  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double top,
    double h, {
    double right = -1,
  }) {
    final t = textPainter(text, style);
    t.paint(
      canvas,
      Offset(right >= 0 ? right - t.width : x, top + (h - t.height) / 2),
    );
  }

  void _icon(
    Canvas canvas,
    Path icon,
    Offset at,
    int hex,
    double width, {
    double alpha = 1,
  }) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    _stroke
      ..color = rgb(hex, alpha)
      ..strokeWidth = width;
    canvas.drawPath(icon, _stroke);
    canvas.restore();
  }

  void paint(
    Canvas canvas, {
    required List<ExpandingTripCardTrip> trips,
    required String heading,
    required String activitiesLabel,
    required String tabLabel,
    required double pos,
    required double open,
    required double stage,
    required int openIndex,
    required bool reduced,
  }) {
    const panel = Rect.fromLTWH(0, 0, _M.width, _M.height);
    canvas.drawRect(panel, _fill..color = const Color(0xFFFFFFFF));
    final o = open.clamp(0.0, 1.0);
    final double base = 1 - math.min(1.0, o * 2);
    final grown = reduced ? (open > .5 ? 1.0 : 0.0) : open;

    if (base > 0) {
      final faded = _fade(canvas, panel, base);
      _header(canvas, heading);
      _drawLine(canvas, trips.length, pos);
      for (var i = 0; i < trips.length; i++) {
        final alpha = math.max(0.0, 1 - (i - pos).abs() * 1.6);
        if (alpha > 0)
          _arrival(canvas, trips[i], (i - pos) * _M.arrivalShift, alpha);
      }
      _tabs(canvas, tabLabel);
      for (var i = 0; i < trips.length; i++) {
        if (i != openIndex)
          _card(
            canvas,
            trips[i],
            i,
            0,
            pos,
            o,
            stage,
            openIndex,
            activitiesLabel,
            reduced,
          );
      }
      if (faded) canvas.restore();
    }
    if (openIndex < trips.length) {
      _card(
        canvas,
        trips[openIndex],
        openIndex,
        grown,
        pos,
        o,
        stage,
        openIndex,
        activitiesLabel,
        reduced,
      );
    }
  }

  void _header(Canvas canvas, String heading) {
    canvas.drawCircle(
      const Offset(_M.width - 40, 40),
      18,
      _fill..color = rgb(_mint),
    );
    _icon(canvas, _searchIcon, const Offset(_M.width - 50, 30), 0xFFFFFF, 1.7);
    _text(
      canvas,
      heading,
      _type(13, _ink, FontWeight.w800, tracking: 1.2),
      _M.cardLeft,
      76,
      16,
    );
  }

  /// A hairline with a bump under the current card; the bump shrinks as its card leaves.
  void _drawLine(Canvas canvas, int count, double pos) {
    const y = _M.lineY;
    _line
      ..reset()
      ..moveTo(0, y);
    for (var i = 0; i < count; i++) {
      final h = _M.notchHeight * math.max(0.0, 1 - (i - pos).abs());
      final x = _M.cardLeft + _M.notchX + (i - pos) * _M.step;
      if (h <= .01 || x <= 16 || x >= _M.width - 16) continue;
      _line
        ..lineTo(x - 16, y)
        ..cubicTo(x - 8, y, x - 6, y - h, x, y - h)
        ..cubicTo(x + 6, y - h, x + 8, y, x + 16, y);
    }
    _line.lineTo(_M.width, y);
    _stroke
      ..color = rgb(_lineColor)
      ..strokeWidth = 1.2;
    canvas.drawPath(_line, _stroke);
  }

  void _arrival(
    Canvas canvas,
    ExpandingTripCardTrip trip,
    double dx,
    double alpha,
  ) {
    final x = _M.cardLeft + dx, top = _M.arrivalTop;
    canvas.drawCircle(
      Offset(x + 20, top + 21),
      20,
      _fill..color = rgb(_pinkPale, alpha),
    );
    _icon(
      canvas,
      _arrivalIcon,
      Offset(x + 10, top + 11),
      _pink,
      1.6,
      alpha: alpha,
    );
    final left = x + 52;
    _text(
      canvas,
      trip.arrivalLabel,
      _type(8, _pink, FontWeight.w800, tracking: 1, alpha: alpha),
      left,
      top,
      11,
    );
    _text(
      canvas,
      trip.arrivalPlace,
      _type(12.5, _ink, FontWeight.w800, tracking: .8, alpha: alpha),
      left,
      top + 11,
      16,
    );
    _text(
      canvas,
      trip.arrivalTime,
      _type(11, _mute, FontWeight.w400, alpha: alpha),
      left,
      top + 27,
      15,
    );
  }

  void _tabs(Canvas canvas, String label) {
    for (var i = 0; i < 3; i++) {
      _icon(
        canvas,
        _tabIcons[i],
        Offset(68 + i * 102 - 11, _M.tabY - 11),
        i == 0 ? _ink : 0xB9BCC2,
        1.5,
      );
    }
    final t = textPainter(label, _type(9, _ink, FontWeight.w700));
    t.paint(canvas, Offset(68 - t.width / 2, _M.tabY + 20 - t.height / 2));
  }

  /// One trip; [g] runs from 0, a card in the row, to 1, the photo filling the panel.
  void _card(
    Canvas canvas,
    ExpandingTripCardTrip trip,
    int index,
    double g,
    double pos,
    double o,
    double stage,
    int openIndex,
    String activitiesLabel,
    bool reduced,
  ) {
    final left = _M.cardLeft + (index - pos) * _M.step;
    final w = _M.cardWidth + (_M.width - _M.cardWidth) * g;
    final h = _M.cardHeight + (_M.height - _M.cardHeight) * g;
    final x = left * (1 - g), y = _M.cardTop * (1 - g);
    if (x > _M.width || x + w < 0) return;
    final rect = Rect.fromLTWH(0, 0, w, h);
    canvas.save();
    canvas.translate(x, y);
    final r = _M.cardRadius + (_M.radius - _M.cardRadius) * g.clamp(0.0, 1.0);
    canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
    canvas.drawRect(rect, _fill..color = rgb(trip.tint));
    final photo = ExpandingTripCardPhotos.images[trip.photo];
    if (photo != null) {
      final iw = photo.width.toDouble(), ih = photo.height.toDouble();
      final s = math.max(w / iw, h / ih);
      canvas.drawImageRect(
        photo,
        Rect.fromLTWH(0, 0, iw, ih),
        Rect.fromCenter(center: rect.center, width: iw * s, height: ih * s),
        _image,
      );
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, w, 150), _top);

    // Title and dates, scaled about their top-left as they move to the open place.
    canvas.save();
    canvas.translate(16 + 8 * g, 16 + 62 * g);
    final scale = 1 + (_M.openTitleScale - 1) * g;
    canvas.scale(scale);
    final title = textPainter(
      trip.title,
      _type(23, 0xFFFFFF, FontWeight.w800, tracking: 1.5),
    );
    title.paint(canvas, Offset.zero);
    textPainter(
      trip.dates,
      _type(10, 0xFFFFFF, FontWeight.w700, tracking: 1),
    ).paint(canvas, Offset(0, title.height + 6));
    canvas.restore();

    // The badges.
    final double badges = 1 - math.min(1.0, math.max(0.0, g) * 2.5);
    if (badges > 0) {
      final top = h - 52;
      canvas.drawCircle(
        Offset(33, top + 19),
        19,
        _fill..color = rgb(_blue, badges),
      );
      _icon(
        canvas,
        _bootIcon,
        Offset(24, top + 10),
        0xFFFFFF,
        1.4,
        alpha: badges,
      );
      canvas.drawCircle(
        Offset(77, top + 19),
        19,
        _fill..color = rgb(_pink, badges),
      );
      final n = textPainter(
        trip.length,
        _type(13, 0xFFFFFF, FontWeight.w800, alpha: badges),
      );
      n.paint(
        canvas,
        Offset(77 - n.width / 2, top + 8.5 + (14 - n.height) / 2),
      );
      final unit = textPainter(
        trip.lengthUnit,
        _type(5.5, 0xFFFFFF, FontWeight.w800, tracking: .5, alpha: badges),
      );
      unit.paint(
        canvas,
        Offset(77 - unit.width / 2, top + 22.5 + (7 - unit.height) / 2),
      );
    }

    if (index == openIndex) {
      final close = (o * 2 - 1).clamp(0.0, 1.0);
      if (close > 0) {
        canvas.drawCircle(
          const Offset(38, 40),
          18,
          _fill..color = Color.fromRGBO(20, 24, 28, .36 * close),
        );
        _icon(
          canvas,
          _backIcon,
          const Offset(28, 30),
          0xFFFFFF,
          1.8,
          alpha: close,
        );
      }
      final label = ((stage - .2) / .25).clamp(0.0, 1.0);
      if (label > 0) {
        _text(
          canvas,
          activitiesLabel,
          _type(10, 0xFFFFFF, FontWeight.w800, tracking: 1.5, alpha: label),
          _M.dayLeft,
          _M.activitiesY,
          13,
        );
      }
      for (var j = 0; j < trip.days.length; j++) {
        final e = _M.dayProgress(stage, j, reduced);
        final alpha = (e * 2.5).clamp(0.0, 1.0);
        if (alpha <= 0) continue;
        final dx = _M.dayLeft + j * (_M.dayWidth + _M.dayGap);
        final dy = _M.dayTop + (reduced ? 0 : (1 - e) * _M.dayRise);
        canvas.save();
        canvas.translate(dx, dy);
        final faded = _fade(
          canvas,
          const Rect.fromLTWH(0, 0, _M.dayWidth, _M.dayHeight),
          alpha,
        );
        _dayCard(canvas, trip.days[j]);
        if (faded) canvas.restore();
        canvas.restore();
      }
    }
    canvas.restore();
  }

  void _dayCard(Canvas canvas, ExpandingTripCardDay day) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _M.dayWidth, _M.dayHeight),
        const Radius.circular(10),
      ),
      _fill..color = const Color(0xFFFFFFFF),
    );
    _text(
      canvas,
      day.label,
      _type(7.5, _ink, FontWeight.w800, tracking: .8),
      12,
      12,
      10,
    );
    _text(canvas, day.date, _type(17, _ink, FontWeight.w700), 12, 25, 22);
    _text(canvas, day.activity, _type(10, _ink, FontWeight.w600), 12, 62, 13);
    canvas.save();
    canvas.translate(12, 82);
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _M.mapWidth, _M.mapHeight),
        const Radius.circular(6),
      ),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, _M.mapWidth, _M.mapHeight),
      _fill..color = rgb(0xCFE8C6),
    );
    canvas.drawPath(_mapWater, _fill..color = rgb(0xB9DEF0));
    _stroke
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 2;
    canvas.drawPath(_mapRoute, _stroke);
    canvas.drawPath(_mapPin, _fill..color = rgb(0x1C1F24));
    canvas.drawPath(_mapDot, _fill..color = const Color(0xFFFFFFFF));
    canvas.restore();
    final style = _type(9, _ink, FontWeight.w700);
    _text(canvas, day.duration, style, 12, 148, 12);
    _text(canvas, day.distance, style, 0, 148, 12, right: 12 + _M.mapWidth);
  }
}
