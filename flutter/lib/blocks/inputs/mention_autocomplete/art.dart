import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'data.dart';
import 'motion.dart';

typedef _M = MentionMotion;

/// Swift's `MentionAutocompleteGeo`: colours and the screen's measured layout.
class MentionGeo {
  MentionGeo(this.w, this.h, this.top, double bottom)
    : margin = math.max(12, (w - 460) / 2),
      composerTop = h - math.max(bottom, 10) - 8 - pillH,
      popW = math.min(300, w - 24);

  static final accent = rgb(0x2F63D6);
  static final chipBg = rgb(0xE3EAFB);
  static final ink = rgb(0x1E1D1A);
  static final muted = rgb(0x7A766D);
  static final page = rgb(0xF5F4F0);
  static final bar = rgb(0xFBFAF7);
  static final card = rgb(0xFFFEFB);
  static const hairline = Color.fromRGBO(30, 28, 24, .12);
  static const pillH = 44.0;
  static const plus = 36.0;
  static const textPad = 14.0;
  static const send = 32.0;
  static const chipPad = 4.0;
  static const chipH = 24.0;
  static const headerH = 56.0;

  final double w, h, top, margin, composerTop, popW;
  double get pillLeft => margin + plus + 8;
  double get pillW => w - margin - pillLeft;
  double get textLeft => pillLeft + textPad;
  double get textW => pillW - textPad - send - 12;
  double get popBottom => composerTop - 8;

  /// Popover's left edge for the "@" at [x] from the start of the text.
  double popLeft(double x) =>
      math.min(math.max(textLeft + x - 26, margin), w - margin - popW);

  @override
  bool operator ==(Object other) =>
      other is MentionGeo &&
      other.w == w &&
      other.h == h &&
      other.top == top &&
      other.composerTop == composerTop;

  @override
  int get hashCode => Object.hash(w, h, top, composerTop);
}

Color mixColor(Color a, Color b, double t) => Color.lerp(a, b, clamp01(t))!;

// MARK: text

final _fieldStyle = typeStyle(16, MentionGeo.ink);
final _chipStyle = typeStyle(16, rgb(0x2452B9), weight: FontWeight.w600);

/// The composer's text as runs: plain text, and each chip's name in semibold accent (white while
/// selected, invisible while the chip layer draws it).
TextSpan mentionSpan(MentionDoc doc, {int hidden = -1}) => TextSpan(
  style: _fieldStyle,
  children: [
    for (final r in doc.runs)
      if (r.chip < 0)
        TextSpan(text: r.text)
      else
        TextSpan(
          text: r.text,
          style: _chipStyle.copyWith(
            color: r.chip == hidden
                ? const Color(0x00000000)
                : (doc.selected == r.chip ? rgb(0xFFFDF8) : rgb(0x2452B9)),
          ),
        ),
  ],
);

TextStyle get mentionFieldStyle => _fieldStyle;

final _widths = <Object, double>{};
bool _watching = false;

double _measure(Object key, TextSpan Function() span) {
  if (!_watching) {
    _watching = true;
    PaintingBinding.instance.systemFonts.addListener(_widths.clear);
  }
  if (_widths.length > 400) _widths.clear();
  return _widths[key] ??= () {
    final p = TextPainter(
      text: span(),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }();
}

/// Width of a doc's runs, as the field lays them out.
double docWidth(MentionDoc doc) => _measure(doc, () => mentionSpan(doc));

double textWidth(String s, {bool semibold = false}) => _measure((
  s,
  semibold,
), () => TextSpan(text: s, style: semibold ? _chipStyle : _fieldStyle));

// MARK: avatars and glyphs

final _fill = Paint();
final _stroke = Paint()..style = PaintingStyle.stroke;

/// A drawn avatar: initials on a three-stop gradient disc, a top highlight, an optional presence dot.
void paintAvatar(
  Canvas canvas,
  MentionPerson person,
  Offset topLeft,
  double size, {
  bool online = false,
  Color? ring,
}) {
  final r = size / 2;
  final c = topLeft + Offset(r, r);
  final box = topLeft & Size(size, size);
  canvas.drawCircle(
    c + const Offset(0, 1),
    r,
    _fill
      ..color = const Color.fromRGBO(30, 26, 20, .18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
  );
  _fill.maskFilter = null;
  canvas.drawCircle(
    c,
    r,
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset(box.left + .15 * size, box.top),
        Offset(box.left + .85 * size, box.bottom),
        [rgb(person.colors[0]), rgb(person.colors[1]), rgb(person.colors[2])],
        const [0, .55, 1],
      ),
  );
  _fill.shader = null;
  canvas.drawCircle(
    c,
    r - .5,
    _stroke
      ..strokeWidth = 1
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        box.topCenter,
        Offset(c.dx, box.top + .25 * size),
        const [
          Color.fromRGBO(255, 255, 255, .35),
          Color.fromRGBO(255, 255, 255, 0),
        ],
      ),
  );
  _stroke.shader = null;
  final initials = textPainter(
    person.initials,
    typeStyle(size * .38, rgb(0xFFFDF8), weight: FontWeight.w600, kerning: .2),
  );
  initials.paint(canvas, c - Offset(initials.width / 2, initials.height / 2));
  if (online) {
    final d = (size * .3).roundToDouble();
    final dot = Rect.fromLTWH(box.right + 1 - d, box.bottom + 1 - d, d, d);
    canvas
      ..drawOval(dot, _fill..color = rgb(0x3DAA63))
      ..drawOval(
        dot.deflate(1),
        _stroke
          ..strokeWidth = 2
          ..color = ring ?? MentionGeo.bar,
      );
  }
}

/// SF Symbols drawn as strokes in their point boxes (no icon font here).
abstract final class MentionGlyphs {
  static final plus = Path()
    ..moveTo(0, -7.5)
    ..lineTo(0, 7.5)
    ..moveTo(-7.5, 0)
    ..lineTo(7.5, 0);
  static final arrowUp = Path()
    ..moveTo(0, 6)
    ..lineTo(0, -6)
    ..moveTo(-5.2, -.8)
    ..lineTo(0, -6)
    ..lineTo(5.2, -.8);
  static final chevronLeft = Path()
    ..moveTo(5, -9)
    ..lineTo(-4, 0)
    ..lineTo(5, 9);
  static final photo = Path()
    ..addRRect(RRect.fromLTRBR(-9, -7, 9, 7, const Radius.circular(2.5)))
    ..moveTo(-9, 4)
    ..lineTo(-3, -1)
    ..lineTo(2, 3)
    ..lineTo(5, 1)
    ..lineTo(9, 4)
    ..addOval(Rect.fromCircle(center: const Offset(4, -3), radius: 1.6));
  static final doc = Path()
    ..moveTo(-6, -9)
    ..lineTo(2, -9)
    ..lineTo(7, -4)
    ..lineTo(7, 9)
    ..lineTo(-6, 9)
    ..close()
    ..moveTo(2, -9)
    ..lineTo(2, -4)
    ..lineTo(7, -4);
  static final chart = Path()
    ..addRRect(RRect.fromLTRBR(-8, 0, -4, 8, const Radius.circular(1)))
    ..addRRect(RRect.fromLTRBR(-2, -8, 2, 8, const Radius.circular(1)))
    ..addRRect(RRect.fromLTRBR(4, -4, 8, 8, const Radius.circular(1)));

  static void stroke(
    Canvas canvas,
    Path path,
    Offset at,
    Color color,
    double width,
  ) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..drawPath(
        path,
        _stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      )
      ..restore();
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
  }
}

// MARK: the popover

/// The people list that grows out of the caret, anchored at its bottom edge (Swift's
/// `MentionAutocompletePopover`), drawn in its own box of `popW` x `popMaxH`.
void paintPopover(
  Canvas canvas,
  MentionPose pose,
  String query,
  double width,
  double anchor,
  String channel,
) {
  const h = _M.popMaxH;
  final n = math.max(0.0, pose.count);
  final p = pose.pop;
  final opacity = clamp01(p * 2.2);
  if (opacity <= .001) return;
  final scale = 0.3 + 0.7 * p;
  final bounds = Rect.fromLTWH(-40, -40, width + 80, h + 80);
  paintGroup(canvas, bounds, opacity, () {
    paintAbout(canvas, Offset(anchor, h), scale: scale, () {
      final ch = _M.popHead + _M.popPad * 2 + n * _M.rowH;
      final card = RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(0, h - ch, width, ch),
        const Radius.circular(18),
      );
      final rr = RRect.fromRectAndRadius(
        card.outerRect,
        const Radius.circular(18),
      );
      canvas
        ..drawRRect(
          rr.shift(const Offset(0, 2)),
          _fill
            ..color = const Color.fromRGBO(30, 26, 20, .08)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
        )
        ..drawRRect(
          rr.shift(const Offset(0, 16)),
          _fill
            ..color = const Color.fromRGBO(30, 26, 20, .16)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
        );
      _fill.maskFilter = null;
      canvas
        ..drawRSuperellipse(card, _fill..color = MentionGeo.card)
        ..drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            card.outerRect.deflate(.25),
            const Radius.circular(18),
          ),
          _stroke
            ..strokeWidth = .5
            ..color = MentionGeo.hairline,
        );
      // Header: "People in #channel" and the hint.
      final headTop = h - _M.popPad - n * _M.rowH - _M.popHead;
      final head = textPainter(
        'People in ',
        typeStyle(12.5, rgb(0x7A766D), weight: FontWeight.w500),
      );
      final chan = textPainter(
        channel,
        typeStyle(12.5, rgb(0x3F3C36), weight: FontWeight.w600),
      );
      final hint = textPainter('return to pick', typeStyle(12, rgb(0xA7A297)));
      final mid = headTop + _M.popHead / 2;
      head.paint(canvas, Offset(14, mid - head.height / 2));
      chan.paint(canvas, Offset(14 + head.width, mid - chan.height / 2));
      hint.paint(
        canvas,
        Offset(width - 14 - hint.width, mid - hint.height / 2),
      );
      // The highlight on the top row.
      final hl = clamp01(n);
      if (hl > .001) {
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            Rect.fromLTWH(6, h - _M.popPad - n * _M.rowH, width - 12, _M.rowH),
            const Radius.circular(12),
          ),
          _fill..color = MentionGeo.accent.withValues(alpha: 20 / 255 * hl),
        );
      }
      for (var i = 0; i < MentionData.people.length; i++) {
        _row(canvas, i, n, pose, query, width, h);
      }
    });
  });
}

void _row(
  Canvas canvas,
  int i,
  double n,
  MentionPose pose,
  String query,
  double width,
  double h,
) {
  final aa = clamp01(pose.rowA[i]);
  if (aa <= .001) return;
  final yy = pose.rowY[i];
  final top = h - _M.popPad - (n - yy) * _M.rowH + 6 * (1 - aa);
  final rect = Rect.fromLTWH(6, top, width - 12, _M.rowH);
  final person = MentionData.people[i];
  paintGroup(canvas, rect.inflate(4), aa, () {
    paintAbout(canvas, rect.center, scale: 0.96 + 0.04 * aa, () {
      paintAvatar(
        canvas,
        person,
        Offset(rect.left + 9, rect.center.dy - 16),
        32,
        online: person.online,
        ring: MentionGeo.card,
      );
      final x = rect.left + 9 + 32 + 11;
      final name = _name(person, query);
      final role = textPainter(
        person.role + (person.online ? '' : ' · away'),
        typeStyle(13, rgb(0x8A857B)),
      );
      final total = name.height + 1 + role.height;
      final y0 = rect.center.dy - total / 2;
      name.paint(canvas, Offset(x, y0));
      role.paint(canvas, Offset(x, y0 + name.height + 1));
    });
  });
}

final _names = <(int, String), TextPainter>{};

TextPainter _name(MentionPerson p, String query) {
  if (_names.length > 120) {
    _names.clear();
  }
  final key = (MentionData.people.indexOf(p), query);
  return _names[key] ??= () {
    final full = p.fullName;
    final base = typeStyle(16, rgb(0x57534B), kerning: -.2);
    final r = MentionData.matchRange(p, query);
    final span = r == null
        ? TextSpan(text: full, style: base)
        : TextSpan(
            style: base,
            children: [
              TextSpan(text: full.substring(0, r.$1)),
              TextSpan(
                text: full.substring(r.$1, r.$2),
                style: base.copyWith(
                  fontWeight: FontWeight.w700,
                  color: rgb(0x1E1D1A),
                ),
              ),
              TextSpan(text: full.substring(r.$2)),
            ],
          );
    return TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
  }();
}

/// Drops the measured names (fonts arrived).
void clearMentionNames() => _names.clear();
