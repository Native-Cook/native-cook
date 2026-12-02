import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _families = {
  'ExtraBold': 'TapRidePassArchivoExtraBold',
  'SemiBold': 'TapRidePassArchivoSemiBold',
  'Medium': 'TapRidePassArchivoMedium',
  'Mono': 'TapRidePassJetBrainsMonoMedium',
};

/// The screen's hairline at 3x.
const tapRidePassPixel = 1 / 3;

/// The text of the pass, the ticket and the headers, placed the way Swift's Core Text helper places it.
abstract final class TapRidePassType {
  static TextPainter painter(
    String text,
    String face,
    double size,
    int hex, [
    double tracking = 0,
  ]) => textPainter(
    text,
    typeStyle(size, rgb(hex), family: _families[face], kerning: tracking),
  );

  /// The native line height rounded to the pixel grid.
  static double height(String face, double size) =>
      (painter('Hg', face, size, 0).height / tapRidePassPixel).ceil() *
      tapRidePassPixel;

  static double width(
    String text,
    String face,
    double size, [
    double tracking = 0,
  ]) => painter(text, face, size, 0, tracking).width;

  /// Draws [text] in a top-aligned line box at [rowY] (or with its baseline there when [baseline]),
  /// right-aligned on [x] when [right].
  static void draw(
    Canvas c,
    String text,
    double x,
    double rowY,
    String face,
    double size,
    int hex, {
    double tracking = 0,
    double? lineHeight,
    bool right = false,
    bool baseline = false,
  }) {
    final p = painter(text, face, size, hex, tracking);
    final ascent = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final base = baseline
        ? rowY
        : rowY + ascent + ((lineHeight ?? height(face, size)) - p.height) / 2;
    p.paint(c, Offset(x - (right ? p.width : 0), base - ascent));
  }

  /// The line badge.
  static void roundel(
    Canvas c,
    Paint fill,
    double x,
    double rowY,
    double size,
  ) {
    fill.color = rgb(0xE8452C);
    c.drawOval(Rect.fromLTWH(x, rowY, size, size), fill);
    final fontSize = size * .42;
    final w = width('R2', 'ExtraBold', fontSize);
    draw(
      c,
      'R2',
      x + (size - w) / 2,
      rowY,
      'ExtraBold',
      fontSize,
      0xffffff,
      lineHeight: size,
    );
  }
}

typedef _T = TapRidePassType;

String tapRidePassMoney(double value) => '\$${value.toStringAsFixed(2)}';

/// The card's printing for a card [w] × [h] showing [balance], recorded once.
ui.Picture tapRidePassCardFace(double w, double h, double balance) {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  final fill = Paint()..color = rgb(0xE8452C);
  c.drawOval(const Rect.fromLTWH(50, 52, 20, 20), fill);
  // Skia measured glyph bounds with a pixel of rim on each side: the advance + 2.
  _T.draw(
    c,
    'R2',
    60 - (_T.width('R2', 'ExtraBold', 8.5) + 2) / 2,
    65.2,
    'ExtraBold',
    8.5,
    0xffffff,
    baseline: true,
  );
  _T.draw(c, 'RIVERLINE', 77, 66, 'Mono', 11, 0xF3EEE6, baseline: true);
  _T.draw(
    c,
    '30 DAYS',
    w - 58 - _T.width('30 DAYS', 'Mono', 11) - 2,
    66,
    'Mono',
    11,
    0xC9BFB1,
    baseline: true,
  );
  final rowY = h * .47;
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..color = rgb(0xE8452C);
  c.drawLine(Offset(104, rowY), Offset(w - 60, rowY), stroke);
  for (var i = 0; i < 6; i++) {
    c.drawCircle(
      Offset(104 + (w - 164) / 5 * i, rowY),
      i == 2 ? 4.2 : 2.6,
      fill,
    );
  }
  _T.draw(
    c,
    'HBG · OML · 4 STOPS',
    104,
    rowY + 20,
    'Mono',
    9,
    0xC9BFB1,
    baseline: true,
  );
  _T.draw(c, 'Commuter', 104, h - 72, 'SemiBold', 15, 0xF3EEE6, baseline: true);
  _T.draw(c, '0417 2048', 104, h - 55, 'Mono', 11, 0xC9BFB1, baseline: true);
  _T.draw(
    c,
    'BALANCE',
    w - 58 - _T.width('BALANCE', 'Mono', 9) - 2,
    h - 82,
    'Mono',
    9,
    0xC9BFB1,
    baseline: true,
  );
  final money = tapRidePassMoney(balance);
  _T.draw(
    c,
    money,
    w - 58 - _T.width(money, 'ExtraBold', 24) - 2,
    h - 55,
    'ExtraBold',
    24,
    0xF3EEE6,
    baseline: true,
  );
  return recorder.endRecording();
}

const _bars = [
  2,
  1,
  1,
  3,
  1,
  2,
  1,
  1,
  2,
  3,
  1,
  1,
  2,
  1,
  3,
  1,
  2,
  2,
  1,
  1,
  3,
  1,
  1,
  2,
  1,
  2,
  3,
  1,
  1,
  2,
  1,
  1,
  2,
  3,
  1,
  2,
];
const _stationY = 118.0;

double _gridY() => _stationY + _T.height('Medium', 13) + 22;

/// The y of the balance's line on the ticket.
double tapRidePassRollY() =>
    _gridY() + tapRidePassPixel + 12 + _T.height('Mono', 10);

/// The centre of the gate dot on the ticket.
double tapRidePassGateCentreY() =>
    TapRidePassGeometry.ticketHeight * .74 + 20 + _T.height('SemiBold', 18) / 2;

/// The ticket's printing for a ticket [tw] wide (without the balance, which rolls), recorded once.
ui.Picture tapRidePassTicketFace(double tw) {
  const th = TapRidePassGeometry.ticketHeight;
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  final fill = Paint();
  const hairline = tapRidePassPixel;
  const codeY = 66.0;
  final gridY = _gridY();
  final labelHeight = _T.height('Mono', 10);
  final row1 = 12 + labelHeight + 4 + 32 + 10 + hairline;
  final row2 = 12 + labelHeight + 4 + 26 + 10;
  _T.roundel(c, fill, 22, 22, 18);
  _T.draw(
    c,
    'SINGLE RIDE',
    48,
    22,
    'Mono',
    10.5,
    0x7C746A,
    tracking: 1.4,
    lineHeight: 18,
  );
  _T.draw(
    c,
    '31 OCT · 08:42',
    tw - 22,
    22,
    'Mono',
    10.5,
    0x7C746A,
    tracking: 1.4,
    lineHeight: 18,
    right: true,
  );
  _T.draw(
    c,
    'HBG',
    22,
    codeY,
    'ExtraBold',
    46,
    0x17140F,
    tracking: -1.2,
    lineHeight: 50,
  );
  _T.draw(
    c,
    'OML',
    tw - 22,
    codeY,
    'ExtraBold',
    46,
    0x17140F,
    tracking: -1.2,
    lineHeight: 50,
    right: true,
  );
  _T.draw(c, 'Harbor Gate', 22, _stationY, 'Medium', 13, 0x7C746A);
  _T.draw(
    c,
    'Old Mill',
    tw - 22,
    _stationY,
    'Medium',
    13,
    0x7C746A,
    right: true,
  );
  final left = 22 + _T.width('HBG', 'ExtraBold', 46, -1.2);
  final right = tw - 22 - _T.width('OML', 'ExtraBold', 46, -1.2);
  final arrowX = (left + right - 60) / 2;
  const arrowY = codeY + 18;
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..color = rgb(0xE8452C)
    ..strokeWidth = 2.2;
  c.drawLine(
    Offset(arrowX, arrowY + 10),
    Offset(arrowX + 52, arrowY + 10),
    stroke,
  );
  for (final x in const [14.0, 27, 40]) {
    final r = Rect.fromLTWH(arrowX + x - 2.8, arrowY + 7.2, 5.6, 5.6);
    fill.color = rgb(0xF4F0E8);
    c.drawOval(r, fill);
    stroke.strokeWidth = 1.8;
    c.drawOval(r, stroke);
  }
  stroke
    ..strokeWidth = 2.2
    ..strokeJoin = StrokeJoin.round;
  c.drawPath(
    Path()
      ..moveTo(arrowX + 51, arrowY + 4)
      ..lineTo(arrowX + 58, arrowY + 10)
      ..lineTo(arrowX + 51, arrowY + 16),
    stroke,
  );
  stroke
    ..color = rgb(0, .18)
    ..strokeWidth = 1 / 3;
  for (final y in [
    gridY + hairline / 2,
    gridY + hairline + row1 - hairline / 2,
  ]) {
    c.drawLine(Offset(22, y), Offset(tw - 22, y), stroke);
  }
  c.drawLine(
    Offset(tw / 2 + hairline / 2, gridY + hairline),
    Offset(tw / 2 + hairline / 2, gridY + hairline + row1 + row2),
    stroke,
  );
  for (final (title, value, x, y, fare) in [
    ('FARE', '\$2.75', 22.0, gridY + hairline, true),
    ('BALANCE', '', tw / 2 + 16 + hairline, gridY + hairline, false),
    ('STOPS', '4 · 11 min', 22.0, gridY + hairline + row1, false),
    ('GATE', '3', tw / 2 + 16 + hairline, gridY + hairline + row1, false),
  ]) {
    _T.draw(c, title, x, y + 12, 'Mono', 10, 0x7C746A, tracking: 1.6);
    if (value.isNotEmpty) {
      _T.draw(
        c,
        value,
        x,
        y + 12 + labelHeight + 4,
        fare ? 'ExtraBold' : 'SemiBold',
        fare ? 28 : 19,
        0x17140F,
        tracking: fare ? -.4 : 0,
        lineHeight: fare ? 32 : 26,
      );
    }
  }
  final stubY = th * .74 + 20;
  final gateHeight = _T.height('SemiBold', 18);
  final total = gateHeight + 6 + _T.height('Mono', 10.5);
  fill.color = rgb(0x1FAF6A);
  c.drawOval(Rect.fromLTWH(22, stubY + (gateHeight - 9) / 2, 9, 9), fill);
  _T.draw(c, 'Gate 3 open', 40, stubY, 'SemiBold', 18, 0x17140F);
  _T.draw(
    c,
    'Valid until 10:42',
    22,
    stubY + gateHeight + 6,
    'Mono',
    10.5,
    0x7C746A,
    tracking: .4,
  );
  var barcode = 0.0;
  for (var i = 0; i < _bars.length; i++) {
    barcode += _bars[i] + (i % 3 == 0 ? 1.5 : 1);
  }
  var x = tw - 22 - barcode;
  fill.color = rgb(0x17140F);
  for (var i = 0; i < _bars.length; i++) {
    if (i.isEven)
      c.drawRect(
        Rect.fromLTWH(x, stubY + (total - 38) / 2, _bars[i].toDouble(), 38),
        fill,
      );
    x += _bars[i] + (i % 3 == 0 ? 1.5 : 1);
  }
  return recorder.endRecording();
}
