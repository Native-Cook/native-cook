import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

typedef _M = PopUpQuestCardMotion;

const _extraBold = 'PopUpQuestCardNunitoExtraBold';
const _black = 'PopUpQuestCardNunitoBlack';
const _icons = 'PopUpQuestCardIonicons';

Color _hex(String hex, [double alpha = 1]) {
  final n = int.parse(hex.substring(1), radix: 16);
  return Color(n | 0xFF000000).withValues(alpha: alpha);
}

class PopUpQuest {
  PopUpQuest(
    this.title,
    this.price,
    this.bg,
    this.tint,
    this.cats,
    this.acts,
    this.hinges,
    this.art,
  );
  final String title, price, bg, tint;
  final List<List<String>> cats;
  final List<Map<String, String>> acts;
  final List<double> hinges;

  /// One picture per paper layer, in the layer's 1200 x 900 local space (art offset by 100).
  final List<ui.Picture> art;
}

/// The four quests drawn from `art.json` (the React Native drawing commands) and the icon map.
abstract final class PopUpQuestResources {
  static final quests = <PopUpQuest>[];
  static final icons = <String, int>{};
  static final shadows = <ui.Picture>[];
  static Future<void>? _loading;
  static bool get ready => quests.length == 4;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final data =
        jsonDecode(
              await rootBundle.loadString(
                'lib/blocks/cards/pop_up_quest_card/assets/art.json',
              ),
            )
            as Map;
    (data['icons'] as Map).forEach((k, v) => icons[k as String] = v as int);
    for (final q in data['quests'] as List) {
      final layers = (q['layers'] as List).cast<Map>();
      final art = [
        for (final layer in layers)
          _record((c) {
            c.translate(100, 100);
            for (final command in layer['pic'] as List) {
              _draw(command as Map, c);
            }
          }),
      ];
      final hinges = [for (final l in layers) (l['hinge'] as num).toDouble()];
      quests.add(
        PopUpQuest(
          q['title'] as String,
          q['price'] as String,
          q['bg'] as String,
          q['tint'] as String,
          [for (final c in q['cats'] as List) (c as List).cast<String>()],
          [
            for (final a in q['acts'] as List)
              (a as Map).cast<String, String>(),
          ],
          hinges,
          art,
        ),
      );
      shadows.add(
        _record((c) {
          final p = Paint()..color = _hex('#1D2A3A');
          for (final h in hinges.skip(2)) {
            if (h < 700) c.drawOval(Rect.fromLTWH(250, h + 74, 700, 34), p);
          }
        }),
      );
    }
  }

  static ui.Picture _record(void Function(Canvas c) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  static double _n(Object? v) => (v as num).toDouble();

  static void _draw(Map command, Canvas c) {
    final op = command['op'] as String, args = command['args'] as List;
    final paint = args.last as Map;
    final path = Path();
    switch (op) {
      case 'drawRect' || 'drawRRect' || 'drawOval':
        final a = [for (final v in args[0] as List) _n(v)];
        final r = Rect.fromLTWH(a[0], a[1], a[2], a[3]);
        if (op == 'drawRect') {
          path.addRect(r);
        } else if (op == 'drawOval') {
          path.addOval(r);
        } else {
          path.addRRect(RRect.fromRectXY(r, a[4], a[5]));
        }
      case 'drawCircle':
        path.addOval(
          Rect.fromCircle(
            center: Offset(_n(args[0]), _n(args[1])),
            radius: _n(args[2]),
          ),
        );
      case 'drawLine':
        path
          ..moveTo(_n(args[0]), _n(args[1]))
          ..lineTo(_n(args[2]), _n(args[3]));
      case 'drawPath':
        for (final a in (args[0] as List).cast<List>()) {
          switch (a[0] as String) {
            case 'm':
              path.moveTo(_n(a[1]), _n(a[2]));
            case 'l':
              path.lineTo(_n(a[1]), _n(a[2]));
            case 'q':
              path.quadraticBezierTo(_n(a[1]), _n(a[2]), _n(a[3]), _n(a[4]));
            default:
              path.close();
          }
        }
      default:
        return;
    }
    final alpha = paint['alpha'] == null ? 1.0 : _n(paint['alpha']);
    final g = paint['gradient'] as Map?;
    if (g != null) {
      final a = g['a'] as Map, b = g['b'] as Map;
      final colors = [
        for (final s in g['colors'] as List) _hex(s as String, alpha),
      ];
      c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(_n(a['x']), _n(a['y'])),
            Offset(_n(b['x']), _n(b['y'])),
            colors,
          ),
      );
      return;
    }
    final p = Paint()
      ..color = _hex(paint['color'] as String? ?? '#000000', alpha);
    if (paint['style'] == 1) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = paint['width'] == null ? 1 : _n(paint['width'])
        ..strokeCap = StrokeCap.round;
    }
    c.drawPath(path, p);
  }
}

/// The quest list, the sheet and the back button as pictures cached by state
/// (PopUpQuestCardResources+Page).
class PopUpQuestArt {
  final _pictures = <String, ui.Picture>{};
  final _lines = <String, double>{};

  void drop() {
    for (final p in _pictures.values) {
      p.dispose();
    }
    _pictures.clear();
    _lines.clear();
  }

  void dispose() => drop();

  ui.Picture _cached(String key, void Function(Canvas c) draw) {
    final hit = _pictures[key];
    if (hit != null) return hit;
    if (_pictures.length > 60) drop();
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return _pictures[key] = recorder.endRecording();
  }

  static TextStyle _style(double size, bool black, String color) => TextStyle(
    fontFamily: black ? _black : _extraBold,
    fontSize: size,
    color: _hex(color),
  );

  /// The line box of the font at [size], rounded up to the 3x pixel grid.
  double line(double size, [bool black = false]) =>
      _lines.putIfAbsent('$size$black', () {
        final p = TextPainter(
          text: TextSpan(text: 'Ag', style: _style(size, black, '#000000')),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final h = (p.height * 3).ceilToDouble() / 3;
        p.dispose();
        return h;
      });

  void text(
    Canvas c,
    String s,
    double x,
    double y,
    double size, {
    bool black = false,
    String color = '#2A2633',
    double? width,
    bool center = false,
  }) {
    final p = TextPainter(
      text: TextSpan(text: s, style: _style(size, black, color)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width ?? double.infinity);
    final left = center ? x + ((width ?? p.width) - p.width) / 2 : x;
    p.paint(c, Offset(left, y));
    p.dispose();
  }

  void icon(
    Canvas c,
    String name,
    double x,
    double y,
    double size,
    String color,
  ) {
    final cp = PopUpQuestResources.icons[name];
    if (cp == null) return;
    final p = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(cp),
        style: TextStyle(
          fontFamily: _icons,
          fontSize: size,
          color: _hex(color),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final height = (p.height * 3).ceilToDouble() / 3;
    p.paint(c, Offset(x, y - (height - size) / 2));
    p.dispose();
  }

  static void rounded(
    Canvas c,
    Rect r,
    double radius,
    String color, [
    double alpha = 1,
  ]) => c.drawRRect(
    RRect.fromRectAndRadius(r, Radius.circular(radius)),
    Paint()..color = _hex(color, alpha),
  );

  static void _panel(
    Canvas c,
    Rect r,
    double radius,
    double alpha,
    double blur,
    double offset,
  ) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        r.shift(Offset(0, offset)),
        Radius.circular(radius),
      ),
      Paint()
        ..color = _hex('#3A2E1F', alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    rounded(c, r, radius, '#FFFFFF');
  }

  ui.Picture grid(PopUpQuestLayout l, int hidden, int pressed) => _cached(
    'grid-${l.w}-${l.h}-${l.top}-${l.bottom}-$hidden-$pressed',
    (c) {
      final h0 = line(14) + 2 + line(26, true);
      text(c, 'Hi, Mia & Theo', 20, l.top + 8, 14, color: '#8C8A93');
      text(c, 'Where to next?', 20, l.top + 8 + line(14) + 2, 26, black: true);
      final avatarY = ((l.top + 8 + (h0 - 44) / 2) * 3).roundToDouble() / 3;
      rounded(c, Rect.fromLTWH(l.w - 64, avatarY, 44, 44), 22, '#F6E3C8');
      icon(c, 'happy-outline', l.w - 53, avatarY + 11, 22, '#5A4A3A');
      _panel(c, Rect.fromLTWH(16, l.top + 74, l.w - 32, 50), 25, .06, 12, 4);
      icon(c, 'search', 34, l.top + 90, 18, '#8C8A93');
      text(
        c,
        'Search next adventure…',
        62,
        l.top + 74 + (50 - line(15)) / 2,
        15,
        color: '#A9A6B2',
      );
      text(c, 'Recommended for you!', 20, l.top + 140, 20, black: true);
      final quests = PopUpQuestResources.quests;
      for (var i = 0; i < quests.length; i++) {
        final q = quests[i], card = l.card(i), b = l.illustration(i);
        c.save();
        if (pressed == i) {
          c.translate(card.center.dx, card.center.dy);
          c.scale(.96);
          c.translate(-card.center.dx, -card.center.dy);
        }
        _panel(c, card, 26, .07, 14, 6);
        if (hidden != i) {
          c.save();
          c.clipRRect(RRect.fromRectAndRadius(b, const Radius.circular(18)));
          c.drawRect(b, Paint()..color = _hex(q.bg));
          final sc = math.max(b.width / 1000, b.height / 700);
          c.translate(b.center.dx - 500 * sc, b.bottom - 700 * sc);
          c.scale(sc);
          c.translate(-100, -100);
          for (final art in q.art) {
            c.drawPicture(art);
          }
          c.restore();
          rounded(
            c,
            Rect.fromLTWH(b.right - 36, b.top + 8, 28, 28),
            14,
            '#FFFFFF',
            .85,
          );
          icon(c, 'heart-outline', b.right - 29.5, b.top + 14.5, 15, '#3A3442');
        }
        text(
          c,
          q.title,
          card.left + 12,
          b.bottom + 10,
          15,
          black: true,
          width: card.width - 20,
        );
        text(
          c,
          q.price,
          card.left + 12,
          b.bottom + 10 + line(15, true) + 2,
          12,
          color: '#8C8A93',
        );
        c.restore();
      }
      final y = l.h - l.bottom - 68, width = l.w - 48;
      _panel(c, Rect.fromLTWH(24, y, width, 60), 30, .08, 16, 6);
      final gap = (width - 240) / 5;
      var x = 24 + gap / 2;
      const names = [
        'compass-outline',
        'heart-outline',
        'sparkles',
        'document-text-outline',
        'notifications-outline',
      ];
      for (var i = 0; i < names.length; i++) {
        final w = i == 2 ? 64.0 : 44.0;
        if (i == 2) rounded(c, Rect.fromLTWH(x, y + 8, w, 44), 22, '#2A2633');
        icon(
          c,
          names[i],
          x + (w - 21) / 2,
          y + 19.5,
          21,
          i == 2 ? '#FFFFFF' : '#6B6876',
        );
        x += w + gap;
      }
    },
  );

  (double, double, double) sheetPositions() {
    final cats = 29 + line(28, true) + 16;
    final sub = cats + 52 + 6 + line(12) + 20;
    return (cats, sub, sub + line(18, true) + 6);
  }

  ui.Picture sheetBase(PopUpQuestLayout l, int active, int pressed) =>
      _cached('sheet-${l.w}-${l.h}-${l.bottom}-$active-$pressed', (c) {
        final q = PopUpQuestResources.quests[active];
        final size = Size(l.w, l.h - l.sheetTop);
        c.drawRRect(
          RRect.fromRectAndCorners(
            Offset.zero & size,
            topLeft: const Radius.circular(32),
            topRight: const Radius.circular(32),
          ),
          Paint()..color = const Color(0xFFFFFFFF),
        );
        rounded(c, Rect.fromLTWH((l.w - 40) / 2, 10, 40, 5), 3, '#E6E1EA');
        text(c, '${q.title}!', 20, 29, 28, black: true);
        text(c, 'Activities:', 20, sheetPositions().$2, 18, black: true);
        final y = size.height - l.bottom - 68;
        c.save();
        if (pressed == 5) {
          final cx = 20 + (l.w - 108) / 2;
          c.translate(cx, y + 28);
          c.scale(.96);
          c.translate(-cx, -y - 28);
        }
        rounded(c, Rect.fromLTWH(20, y, l.w - 108, 56), 28, '#2A2633');
        text(
          c,
          'Book now · ${q.price.replaceAll('From ', '')}',
          20,
          y + (56 - line(17, true)) / 2,
          17,
          black: true,
          color: '#FFFFFF',
          width: l.w - 108,
          center: true,
        );
        c.restore();
        c.save();
        if (pressed == 6) {
          c.translate(l.w - 48, y + 28);
          c.scale(.96);
          c.translate(-l.w + 48, -y - 28);
        }
        rounded(c, Rect.fromLTWH(l.w - 76, y, 56, 56), 28, '#FDECEA');
        icon(c, 'calendar-outline', l.w - 59, y + 17, 22, '#E2574C');
        c.restore();
      });

  ui.Picture sheetItem(PopUpQuestLayout l, int active, int k) =>
      _cached('item-${l.w}-${l.h}-$active-$k', (c) {
        final q = PopUpQuestResources.quests[active];
        final (cats, _, acts) = sheetPositions();
        if (k < 4) {
          final x = 20 + k * ((l.w - 40 - 72) / 3), y = cats;
          rounded(c, Rect.fromLTWH(x + 10, y, 52, 52), 18, q.bg);
          icon(c, q.cats[k][0], x + 25, y + 15, 22, q.tint);
          text(
            c,
            q.cats[k][1],
            x,
            y + 58,
            12,
            color: '#6B6876',
            width: 72,
            center: true,
          );
        } else {
          final a = q.acts[k - 4], y = acts + (k - 4) * 72 + 8;
          rounded(c, Rect.fromLTWH(20, y, l.w - 40, 64), 20, '#FBF8F3');
          rounded(c, Rect.fromLTWH(32, y + 11, 42, 42), 14, q.bg);
          icon(c, a['icon']!, 43, y + 22, 20, q.tint);
          final textY = y + (64 - line(15, true) - 2 - line(12)) / 2;
          text(c, a['title']!, 86, textY, 15, black: true, width: l.w - 148);
          text(
            c,
            a['sub']!,
            86,
            textY + line(15, true) + 2,
            12,
            color: '#8C8A93',
            width: l.w - 148,
          );
          icon(c, 'chevron-forward', l.w - 50, y + 23, 18, '#B4B0BE');
        }
      });

  ui.Picture back() => _cached('back', (c) {
    rounded(c, const Rect.fromLTWH(0, 0, 44, 44), 22, '#FFFFFF', .92);
    icon(c, 'chevron-back', 11, 11, 22, '#2A2633');
  });

  final _matrix = Float64List(16);
  final _layer = Paint();

  /// The whole screen for one pose.
  void paint(
    Canvas c,
    PopUpQuestLayout l,
    PopUpQuestPose pose,
    int active,
    int pressed,
    bool reduced,
  ) {
    c.drawRect(Rect.fromLTWH(0, 0, l.w, l.h), Paint()..color = _hex('#FBF8F3'));
    if (!PopUpQuestResources.ready) return;
    final k = _M.smooth(0, .55, pose.o);
    final e = reduced ? 1.0 : pose.o;

    // The quest list behind, shrinking and fading as the card opens.
    if (k < 1) {
      c.save();
      c.translate(l.w / 2, l.h / 2);
      c.scale(1 - .04 * k);
      c.translate(-l.w / 2, -l.h / 2);
      _layer.color = Color.fromRGBO(0, 0, 0, 1 - k);
      c.saveLayer(Rect.fromLTWH(0, 0, l.w, l.h), _layer);
      c.drawPicture(grid(l, pose.o > .001 ? active : -1, pressed));
      c.restore();
      c.restore();
    }

    // The pop-up scene: five paper layers, each on its own projected plane.
    final q = PopUpQuestResources.quests[active];
    final clip = l.clip(pose, active, reduced);
    final heroAlpha = reduced ? _M.clamp(pose.o * 2) : 1.0;
    if (heroAlpha > 0) {
      c.save();
      c.clipRRect(
        RRect.fromRectAndRadius(
          clip,
          Radius.circular(math.max(0, 18 * (1 - e))),
        ),
      );
      if (heroAlpha < 1) {
        _layer.color = Color.fromRGBO(0, 0, 0, heroAlpha);
        c.saveLayer(clip, _layer);
      }
      c.drawRect(clip, Paint()..color = _hex(q.bg));
      for (var i = 0; i < 5; i++) {
        c.save();
        c.transform(
          l.projection(pose, active, reduced, i, q.hinges[i], _matrix),
        );
        c.drawPicture(q.art[i]);
        c.restore();
        if (i == 1 && !reduced) {
          final a = .14 * _M.smooth(.4, 1, pose.o);
          if (a > .001) {
            c.save();
            c.transform(l.projection(pose, active, reduced, i, 700, _matrix));
            _layer.color = Color.fromRGBO(0, 0, 0, a);
            c.saveLayer(const Rect.fromLTWH(0, 0, 1200, 900), _layer);
            c.drawPicture(PopUpQuestResources.shadows[active]);
            c.restore();
            c.restore();
          }
        }
      }
      if (heroAlpha < 1) c.restore();
      c.restore();
    }

    // The sheet, its items in turn, and the back button.
    final sheetY = l.sheetY(pose.o);
    if (sheetY < l.h) {
      c.save();
      c.translate(0, sheetY);
      c.drawPicture(sheetBase(l, active, pressed));
      c.restore();
      for (var i = 0; i < 6; i++) {
        final v = _M.smooth(.45 + i * .05, .8 + i * .05, pose.o);
        if (v <= 0) continue;
        c.save();
        c.translate(0, sheetY + (1 - v) * 12);
        _layer.color = Color.fromRGBO(0, 0, 0, v);
        c.saveLayer(Rect.fromLTWH(0, 0, l.w, l.h - l.sheetTop), _layer);
        c.drawPicture(sheetItem(l, active, i));
        c.restore();
        c.restore();
      }
    }
    final backAlpha = _M.smooth(.6, 1, pose.o);
    if (backAlpha > 0) {
      c.save();
      if (pressed == 4) {
        c.translate(38, l.top + 28);
        c.scale(.96);
        c.translate(-38, -l.top - 28);
      }
      c.translate(16, l.top + 6);
      _layer.color = Color.fromRGBO(0, 0, 0, backAlpha);
      c.saveLayer(const Rect.fromLTWH(0, 0, 44, 44), _layer);
      c.drawPicture(back());
      c.restore();
      c.restore();
    }
  }
}
