import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// Colours, copy and the plans of the hero (Swift's statics and `RotatingWordHeadlinePlan`).
abstract final class RotatingWordHeadlineScene {
  static const ink = 0x1F1C18;
  static const mute = 0x6D665C;
  static const words = ['week', 'launch', 'wedding', 'sprint'];
  static const accents = [0xE0663A, 0x3A6FD8, 0xC64B7C, 0x22936A];
  static const lead = 'Plan your';
  static const tail = 'calmly.';
  static const paragraph =
      'Calendars, checklists and timelines in one shared plan, so nobody has to ask what happens next.';
  static const footnote = 'Free for up to 5 people · No card needed';

  static const plans = [
    RotatingWordHeadlinePlan('This week', 'Nov 24 – 30 · 9 items', [
      ('Groceries and meal prep', 'Mon · 6:30 pm', 'AL', true),
      ('Dentist for Theo', 'Wed · 9:15 am', 'MK', false),
      ('Send the rent transfer', 'Fri · due', 'AL', false),
    ]),
    RotatingWordHeadlinePlan('App launch', 'Ships Dec 12 · 18 days left', [
      ('Freeze the release build', 'Dec 3 · Engineering', 'JR', true),
      ('Store screenshots, 6 sizes', 'Dec 5 · Design', 'SP', false),
      ('Press note to 40 writers', 'Dec 10 · Marketing', 'NO', false),
    ]),
    RotatingWordHeadlinePlan('Our wedding', 'June 7 · 64 guests', [
      ('Book the florist', r'Deposit $480', 'EM', true),
      ('Final menu tasting', 'Jan 18 · 2 pm', 'DR', false),
      ('Seating plan, draft 2', '12 tables', 'EM', false),
    ]),
    RotatingWordHeadlinePlan('Sprint 23', '2 weeks · 31 points', [
      ('Offline sync for notes', '8 pts · In review', 'KT', true),
      ('Search across calendars', '5 pts · In progress', 'BW', false),
      ('Fix the reminder drift', '3 pts · To do', 'KT', false),
    ]),
  ];

  static Color mixColor(int a, int b, double u) =>
      Color.lerp(rgb(a), rgb(b), u.clamp(0.0, 1.0))!;
}

class RotatingWordHeadlinePlan {
  const RotatingWordHeadlinePlan(this.title, this.sub, this.tasks);
  final String title, sub;

  /// (title, meta, who, done).
  final List<(String, String, String, bool)> tasks;

  String get spoken =>
      '$title, $sub. ${[for (final t in tasks) '${t.$1}, ${t.$2}${t.$4 ? ', done' : ''}'].join('. ')}';
}

typedef _S = RotatingWordHeadlineScene;

final _hair = Color.fromRGBO(60, 45, 30, .12);
final _fill = Paint();
final _stroke = Paint()..style = PaintingStyle.stroke;

/// Draws one plan inside the card's content box (Swift's `RotatingWordHeadlinePlanView`, padding 16).
void paintPlan(
  Canvas canvas,
  Rect card,
  RotatingWordHeadlinePlan plan,
  int accentHex,
) {
  final accent = rgb(accentHex);
  final left = card.left + 16, right = card.right - 16;
  var y = card.top + 16;

  // Header: the accent bar, title over sub, "Shared" on the right.
  final title = textPainter(
    plan.title,
    typeStyle(17, rgb(_S.ink), weight: FontWeight.w700, kerning: -.2),
  );
  final sub = textPainter(plan.sub, typeStyle(13, rgb(_S.mute), tabular: true));
  final stackH = title.height + 1 + sub.height;
  final headH = math.max(30.0, stackH);
  final mid = y + headH / 2;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(left, mid - 15, 10, 30),
      const Radius.circular(5),
    ),
    _fill..color = accent,
  );
  title.paint(canvas, Offset(left + 22, mid - stackH / 2));
  sub.paint(canvas, Offset(left + 22, mid - stackH / 2 + title.height + 1));
  final shared = textPainter(
    'Shared',
    typeStyle(13, rgb(_S.mute), weight: FontWeight.w600),
  );
  shared.paint(canvas, Offset(right - shared.width, mid - shared.height / 2));
  y += headH + 8;

  for (final (name, meta, who, done) in plan.tasks) {
    canvas.drawRect(
      Rect.fromLTWH(left, y, right - left, 1 / 3),
      _fill..color = _hair,
    );
    final cy = y + 25;
    final c = Offset(left + 11, cy);
    if (done) {
      canvas.drawCircle(c, 11, _fill..color = accent);
      // The tick: the left and bottom edges of a 9 x 5 box, turned -45 deg, 1 pt up.
      canvas
        ..save()
        ..translate(c.dx, c.dy - 1)
        ..rotate(-math.pi / 4);
      final tick = Path()
        ..moveTo(-3.5, -2.5)
        ..lineTo(-3.5, 1.5)
        ..lineTo(4.5, 1.5);
      canvas.drawPath(
        tick,
        _stroke
          ..color = const Color(0xFFFFFFFF)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.butt
          ..strokeJoin = StrokeJoin.miter,
      );
      canvas.restore();
    } else {
      canvas.drawCircle(
        c,
        10.25,
        _stroke
          ..color = const Color.fromRGBO(60, 45, 30, .3)
          ..strokeWidth = 1.5,
      );
    }
    final nameP = textPainter(
      name,
      typeStyle(
        15,
        rgb(done ? _S.mute : _S.ink),
        weight: FontWeight.w600,
      ).copyWith(
        decoration: done ? TextDecoration.lineThrough : null,
        decorationColor: rgb(_S.mute),
      ),
      maxLines: 1,
    );
    final metaP = textPainter(
      meta,
      typeStyle(12.5, rgb(_S.mute), tabular: true),
    );
    final h = nameP.height + 1 + metaP.height;
    nameP.paint(canvas, Offset(left + 34, cy - h / 2));
    metaP.paint(canvas, Offset(left + 34, cy - h / 2 + nameP.height + 1));
    final av = Offset(right - 15, cy);
    canvas.drawCircle(av, 15, _fill..color = rgb(accentHex, 0x22 / 255));
    final whoP = textPainter(
      who,
      typeStyle(11.5, accent, weight: FontWeight.w700),
    );
    whoP.paint(canvas, av - Offset(whoP.width / 2, whoP.height / 2));
    y += 50;
  }
}

/// Warm paper: a three-stop wash, a warm glow top right, a cool one bottom left and 2600 seeded grain dots.
ui.Picture recordPaper(Size size) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final w = size.width, h = size.height;
  final r = Offset.zero & size;
  canvas
    ..drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          [rgb(0xF8F5EF), rgb(0xF3EEE6), rgb(0xECE5DA)],
          const [0, .55, 1],
        ),
    )
    ..drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * .92, h * .08),
          w * .95,
          const [
            Color.fromRGBO(240, 170, 120, .22),
            Color.fromRGBO(236, 196, 160, .08),
            Color.fromRGBO(255, 255, 255, 0),
          ],
          const [0, .55, 1],
        ),
    )
    ..drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * .05, h * .78),
          w * .9,
          const [
            Color.fromRGBO(130, 160, 220, .12),
            Color.fromRGBO(150, 170, 210, .04),
            Color.fromRGBO(255, 255, 255, 0),
          ],
          const [0, .5, 1],
        ),
    );
  final dots = Path();
  for (var i = 0; i < 2600; i++) {
    final x = ((math.sin(i * 12.9898) * 43758.5453).remainder(1)).abs();
    final y = ((math.sin(i * 78.233 + 3.1) * 12543.871).remainder(1)).abs();
    dots.addOval(Rect.fromLTWH(x * w - .55, y * h - .55, 1.1, 1.1));
  }
  canvas.drawPath(dots, Paint()..color = const Color.fromRGBO(60, 45, 30, .05));
  return recorder.endRecording();
}
