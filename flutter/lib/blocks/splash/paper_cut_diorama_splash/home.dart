import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'art.dart';

/// The home screen the camera flies into (Swift `PaperCutDioramaSplashHome`): static, recorded
/// once per layout into a picture; the timeline only fades and scales it. The tab icons are
/// drawn as paths in the place of SF Symbols (moon.fill, books.vertical.fill, person.fill).
abstract final class PaperCutHome {
  static const shelf = [
    ('The Moth Who Kept Time', '8 min · Chapter 2 of 5', 0x5B4F86),
    ('Seven Paper Boats', '10 min · New tonight', 0x3F6470),
    ("Grandpa's Kite", '6 min · Finished twice', 0xF0AE88),
    ('Under the Willow Bridge', '14 min · Saved for Sunday', 0x7E9C68),
  ];
  static const tabs = ['Tonight', 'Library', 'Profile'];

  static TextStyle _style(
    double size,
    Color color,
    FontWeight weight, {
    double kerning = 0,
    bool tabular = false,
  }) => typeStyle(
    size,
    color,
    weight: weight,
    kerning: kerning,
    tabular: tabular,
  );

  static ui.Picture record(PaperCutLayout l, double dpr) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final w = l.w, h = l.h;
    c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = rgb(0xFBF2E2));

    // The column.
    const x = 24.0;
    var y = l.top + 16;
    void text(TextPainter p, double left, double top) =>
        p.paint(c, Offset(left, top));

    final fable = textPainter(
      'FABLE',
      _style(12, PaperCutPalette.rust, FontWeight.w700, kerning: 2.4),
    );
    text(fable, x, y);
    y += fable.height + 4;
    final greet = textPainter(
      'Good evening, Mira',
      _style(30, PaperCutPalette.ink, FontWeight.w700, kerning: -.6),
    );
    text(greet, x, y);
    y += greet.height + 2;
    final sub = textPainter(
      "Tonight's story is ready · 12 min",
      _style(15, PaperCutPalette.mute, FontWeight.w500),
    );
    text(sub, x, y);
    y += sub.height + 20;
    _card(c, Rect.fromLTWH(x, y, w - 48, 220));
    y += 220 + 28;
    final shelfTitle = textPainter(
      'Your shelf',
      _style(20, PaperCutPalette.ink, FontWeight.w700),
    );
    text(shelfTitle, x, y);
    y += shelfTitle.height + 8;
    for (final (title, meta, color) in shelf) {
      final tp = textPainter(
        title,
        _style(17, PaperCutPalette.ink, FontWeight.w600),
      );
      final mp = textPainter(
        meta,
        _style(14, PaperCutPalette.mute, FontWeight.w500, tabular: true),
      );
      final textH = tp.height + 2 + mp.height;
      final rowH = math.max(52.0, textH);
      final top = y + 10;
      final sq = RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(x, top + (rowH - 52) / 2, 52, 52),
        const Radius.circular(14),
      );
      c.drawRSuperellipse(sq, Paint()..color = rgb(color));
      // A 1 pt top highlight (white 25 % → clear over the first tenth).
      final rim = sq.outerRect.deflate(.5);
      c.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(rim, const Radius.circular(13.5)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = ui.Gradient.linear(
            rim.topCenter,
            Offset(rim.center.dx, rim.top + rim.height * .1),
            [const Color(0x40FFFFFF), const Color(0x00FFFFFF)],
          ),
      );
      final tx = x + 52 + 14, ty = top + (rowH - textH) / 2;
      text(tp, tx, ty);
      text(mp, tx, ty + tp.height + 2);
      y += rowH + 20;
    }

    // The tab bar.
    const iconBox = 22.0;
    final label = textPainter(
      'Tonight',
      _style(11, PaperCutPalette.rust, FontWeight.w600),
    );
    final barH = 10 + iconBox + 3 + label.height + l.bottom + 6;
    final bar = Rect.fromLTWH(0, h - barH, w, barH);
    c.drawRect(bar, Paint()..color = rgb(0xF6EBD9));
    c.drawRect(
      Rect.fromLTWH(0, bar.top, w, 1 / dpr),
      Paint()..color = rgb(0x2A2230, .14),
    );
    final cell = w / tabs.length;
    for (var k = 0; k < tabs.length; k++) {
      final cx = cell * (k + .5);
      final icon = k == 0 ? PaperCutPalette.rust : rgb(0x2A2230, .45);
      final ink = k == 0 ? PaperCutPalette.rust : rgb(0x2A2230, .5);
      _icon(c, k, Offset(cx, bar.top + 10 + iconBox / 2), icon);
      final lp = textPainter(tabs[k], _style(11, ink, FontWeight.w600));
      text(lp, cx - lp.width / 2, bar.top + 10 + iconBox + 3);
    }
    return recorder.endRecording();
  }

  /// "The Lantern Fox": a dusk card with paper hills, a moon and Continue.
  static void _card(Canvas c, Rect r) {
    final shape = RSuperellipse.fromRectAndRadius(r, const Radius.circular(24));
    final sh = Paint()..color = _rgba(40, 30, 50, .18);
    c.drawRSuperellipse(
      shape.shift(const Offset(0, 16)),
      sh..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    c.drawRSuperellipse(
      shape.shift(const Offset(0, 2)),
      Paint()
        ..color = _rgba(40, 30, 50, .18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
    );
    c.drawRSuperellipse(shape, Paint()..color = rgb(0xFBF2E2));
    c.save();
    c.clipRSuperellipse(shape);
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topCenter,
          r.bottomCenter,
          [rgb(0x26315A), rgb(0x7A6496), rgb(0xF0AE88)],
          [0, .55, 1],
        ),
    );
    c.drawPath(_hills(0, r), Paint()..color = rgb(0x7F74A8, .9));
    c.drawPath(_hills(1, r), Paint()..color = rgb(0x34545F));
    c.drawPath(_hills(2, r), Paint()..color = rgb(0x2F5137));
    final moon = Offset(r.left + r.width - 56 - 17, r.top + 40 + 17);
    c.drawCircle(
      moon,
      17,
      Paint()
        ..color = _rgba(255, 230, 190, .7)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5),
    );
    c.drawCircle(moon, 17, Paint()..color = rgb(0xFCE9C6));
    final title = textPainter(
      'The Lantern Fox',
      _style(24, rgb(0xFFF6E8), FontWeight.w700, kerning: -.4),
    );
    title.paint(c, Offset(r.left + 20, r.top + 22));
    final sub = textPainter(
      'Chapter 3 · read by Juno Vale',
      _style(14, rgb(0xFFF6E8, .75), FontWeight.w500),
    );
    sub.paint(c, Offset(r.left + 20, r.top + 22 + title.height + 4));
    final cont = textPainter(
      'Continue',
      _style(15, PaperCutPalette.ink, FontWeight.w700),
    );
    final pill = Rect.fromLTWH(
      r.left + 20,
      r.bottom - 18 - 36,
      cont.width + 32,
      36,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(18)),
      Paint()..color = rgb(0xFBF2E2),
    );
    cont.paint(c, Offset(pill.left + 16, pill.center.dy - cont.height / 2));
    c.restore();
  }

  /// The card's three paper hills (a 345 × 220 box, stretched).
  static Path _hills(int index, Rect r) {
    final sx = r.width / 345, sy = r.height / 220;
    Offset p(double x, double y) => Offset(r.left + x * sx, r.top + y * sy);
    final path = Path();
    void move(Offset o) => path.moveTo(o.dx, o.dy);
    void curve(Offset to, Offset a, Offset b) =>
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, to.dx, to.dy);
    switch (index) {
      case 0:
        move(p(0, 150));
        curve(p(170, 128), p(60, 120), p(110, 140));
        curve(p(345, 120), p(230, 116), p(290, 136));
      case 1:
        move(p(0, 175));
        curve(p(190, 166), p(70, 160), p(120, 178));
        curve(p(345, 160), p(250, 156), p(300, 172));
      default:
        move(p(0, 200));
        curve(p(220, 194), p(80, 188), p(150, 204));
        curve(p(345, 192), p(280, 186), p(320, 198));
    }
    final end = p(345, 220), start = p(0, 220);
    return path
      ..lineTo(end.dx, end.dy)
      ..lineTo(start.dx, start.dy)
      ..close();
  }

  /// The three tab glyphs, about 17 pt, centred on [o].
  static void _icon(Canvas c, int k, Offset o, Color color) {
    final paint = Paint()..color = color;
    switch (k) {
      case 0: // moon.fill: a crescent.
        final disc = Path()
          ..addOval(
            Rect.fromCircle(center: o + const Offset(-.5, 0), radius: 8),
          );
        final bite = Path()
          ..addOval(
            Rect.fromCircle(center: o + const Offset(4.5, -4), radius: 7),
          );
        c.drawPath(Path.combine(PathOperation.difference, disc, bite), paint);
      case 1: // books.vertical.fill: three spines, the last leaning.
        final base = o.dy + 8;
        c.drawRRect(
          RRect.fromLTRBR(
            o.dx - 8,
            base - 15,
            o.dx - 4,
            base,
            const Radius.circular(1),
          ),
          paint,
        );
        c.drawRRect(
          RRect.fromLTRBR(
            o.dx - 3,
            base - 13,
            o.dx + 1.5,
            base,
            const Radius.circular(1),
          ),
          paint,
        );
        c.save();
        c.translate(o.dx + 5, base);
        c.rotate(-.32);
        c.drawRRect(
          RRect.fromLTRBR(0, -15, 4, 0, const Radius.circular(1)),
          paint,
        );
        c.restore();
      default: // person.fill: head and shoulders.
        c.drawCircle(o + const Offset(0, -4), 4.2, paint);
        c.drawRRect(
          RRect.fromLTRBAndCorners(
            o.dx - 7.5,
            o.dy + 2,
            o.dx + 7.5,
            o.dy + 8.5,
            topLeft: const Radius.circular(7),
            topRight: const Radius.circular(7),
            bottomLeft: const Radius.circular(1.5),
            bottomRight: const Radius.circular(1.5),
          ),
          paint,
        );
    }
  }
}

Color _rgba(double r, double g, double b, double a) =>
    Color.from(alpha: a, red: r / 255, green: g / 255, blue: b / 255);
