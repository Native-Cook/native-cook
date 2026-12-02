import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

const _bold = 'HoloCashCardInterBold';
const _medium = 'HoloCashCardInterMedium';
const _anton = 'HoloCashCardAntonRegular';

/// The Swift `HoloCashCardLayout` plus every hit rect, in screen points (the canvas spans the
/// whole screen, insets included).
class HoloCashLayout {
  HoloCashLayout(this.width, this.height, this.topInset, this.bottomInset);
  final double width, height, topInset, bottomInset;

  double get cw => width - 36;
  late final double ch = (cw / 1.6).roundToDouble();
  double get top => topInset + 6;
  double get cardY => top + 52;
  double get balanceY => cardY + ch + 8;
  double get actionsY => balanceY + 136;
  double get loyalY => balanceY + 196;
  double get tabsY => height - bottomInset - 8 - 64;

  /// The card's touch surface (also its clip: the shadow fits in it).
  Rect get cardZone => Rect.fromLTWH(-8, cardY - 26, cw + 52, ch + 52);
  Rect get eye => Rect.fromLTWH(18 + cw - 86, top, 40, 40);
  Rect get chat => Rect.fromLTWH(18 + cw - 40, top, 40, 40);
  double get actionWidth => (cw - 10) / 2;
  Rect get add => Rect.fromLTWH(18, actionsY, actionWidth, 50);
  Rect get withdraw =>
      Rect.fromLTWH(18 + actionWidth + 10, actionsY, actionWidth, 50);
  Rect get balance => Rect.fromLTWH(18, balanceY, cw, 126);

  /// The boost sticker's box before its turn and pop.
  Rect sticker(bool boosted) {
    final a = textPainter(
      boosted ? 'BOOSTED' : 'BOOST TO',
      HoloCashStyles.boostTop,
    );
    final b = textPainter(boosted ? 'ON' : '8%', HoloCashStyles.boostBig);
    final w = math.max(a.width, b.width) + 14, h = a.height + 20 + 8;
    return Rect.fromLTWH(18 + cw - 18 - w, balanceY + 42, w, h);
  }
}

TextStyle _style(
  String family,
  double size,
  int color, {
  double tracking = 0,
  bool tabular = false,
  bool plain = false,
}) => TextStyle(
  fontFamily: family,
  fontSize: size,
  color: rgb(color),
  letterSpacing: tracking,
  fontFeatures: [
    if (tabular) const ui.FontFeature.tabularFigures(),
    if (plain) ...const [
      ui.FontFeature.disable('kern'),
      ui.FontFeature.disable('liga'),
    ],
  ],
);

/// Every text style of the screen, made once so the shared painter cache keeps hitting.
abstract final class HoloCashStyles {
  static final lc = _style(_bold, 11, 0xFFFFFF);
  static final label = _style(_bold, 14, 0x111111);
  static final medium13 = _style(_medium, 13, 0x111111);
  static final pill = _style(_bold, 12, 0xFFFFFF);
  static final dollar = _style(_bold, 20, 0x111111);
  static final big = _style(_bold, 38, 0x111111, tracking: -1, tabular: true);
  static final dot = _style(_bold, 20, 0x111111, tabular: true);
  static final small = _style(_bold, 20, 0x111111, tabular: true);
  static final grey = _style(_bold, 20, 0xA5A5AA, tabular: true);
  static final hidden = _style(_bold, 30, 0x111111, tracking: 2);
  static final note = _style(_medium, 12, 0x8A8A8F);
  static final boostTop = _style(_bold, 7, 0x111111);
  static final boostBig = _style(_anton, 18, 0x111111);
  static final action = _style(_bold, 15, 0x111111);
  static final points = _style(_bold, 20, 0x111111, tabular: true);
  static final send = _style(_anton, 20, 0xFFFFFF, tracking: .5);
  static final refer = _style(_bold, 8, 0x111111);
  static final card = _style(_bold, 10, 0xFFFFFF, plain: true);
}

typedef _S = HoloCashStyles;

const _digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

/// What the painter reads besides the model: shaders, pressed buttons.
class HoloCashPaintInput {
  ui.FragmentShader? lines, rim, foil;
  HoloCashState state = HoloCashState();
  HoloCashLayout? layout;
  int pressed = -1;
  double pressAt = 0, releaseAt = -1, now = 0;
}

/// Paints the whole screen: the bar, the balance with its odometer, the holographic card in
/// perspective, the actions, the loyalty panel and the tab bar.
class HoloCashPainter extends CustomPainter {
  HoloCashPainter(this.input, Listenable repaint) : super(repaint: repaint);
  final HoloCashPaintInput input;

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _ring = Paint()..style = PaintingStyle.stroke;
  final _shader = Paint();
  final _rimPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final _srcIn = Paint()..blendMode = BlendMode.srcIn;
  final _layer = Paint();
  final _shadow = Paint()
    ..color = const Color(0x42000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  final _matrix = Float64List(16);
  TextStyle? _wordStyle;
  double _wordSize = -1;

  static double _ascent(TextPainter p) =>
      p.computeDistanceToActualBaseline(TextBaseline.alphabetic);

  /// SwiftUI `Text` in a box of height [line] (natural when null), nudged by [dy]: draws with its
  /// box's top-left at ([x], [top]).
  static void _box(
    Canvas canvas,
    TextPainter p,
    double x,
    double top, {
    double? line,
    double dy = 0,
  }) {
    final h = line ?? p.height;
    p.paint(canvas, Offset(x, top + (h - p.height) / 2 + dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = input.layout;
    if (l == null) return;
    final s = input.state;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0xEEEEEF));
    _bar(canvas, l);
    _balance(canvas, l, s);
    _card(canvas, l, s);
    _actions(canvas, l);
    _loyalty(canvas, l);
    _tabs(canvas, l);
  }

  void _whiteBox(Canvas canvas, Rect r, double radius) {
    _fill.color = rgb(0xFFFFFF);
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(radius)),
      _fill,
    );
  }

  void _bar(Canvas canvas, HoloCashLayout l) {
    final c = Offset(18 + 15, l.top + 20);
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(-6 * math.pi / 180);
    _fill.color = rgb(0x111111);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 30, height: 30),
        const Radius.circular(8),
      ),
      _fill,
    );
    final lc = textPainter('LC', _S.lc);
    lc.paint(canvas, Offset(-lc.width / 2, -lc.height / 2));
    canvas.restore();
    for (final (r, icon) in [(l.eye, 'eye'), (l.chat, 'chat')]) {
      _whiteBox(canvas, r, 12);
      HoloCashCardIcons.draw(canvas, _stroke, icon, r.left + 9, r.top + 9);
    }
  }

  void _digitColumn(
    Canvas canvas,
    double disp,
    TextStyle style,
    double x,
    double top,
    double lh,
    double dy,
  ) {
    final m = (disp % 10 + 10) % 10;
    final n = m.floor();
    final w = textPainter('0', style).width;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(x, top, w, lh));
    for (var j = n; j <= n + 1 && j <= 10; j++) {
      final cell = top + (j - m) * lh;
      _box(
        canvas,
        textPainter(_digits[j % 10], style),
        x,
        cell,
        line: lh,
        dy: dy,
      );
    }
    canvas.restore();
  }

  void _balance(Canvas canvas, HoloCashLayout l, HoloCashState s) {
    final p = l.balance;
    _whiteBox(canvas, p, 16);
    final left = p.left + 14, right = p.right - 14;

    // Row 1: "Balance (i)" and "Rewards of [3%] APY", centred in 18 pt.
    final rowTop = p.top + 12, mid = rowTop + 9;
    final balance = textPainter('Balance', _S.label);
    _box(canvas, balance, left, mid - balance.height / 2);
    HoloCashCardIcons.draw(
      canvas,
      _stroke,
      'info',
      left + balance.width + 6,
      mid - 7.5,
      size: 15,
      color: rgb(0x8A8A8F),
      width: 2,
    );
    final apy = textPainter('APY', _S.medium13);
    final pct = textPainter('%', _S.pill);
    final three = textPainter('3', _S.pill), eight = textPainter('8', _S.pill);
    final colW = math.max(three.width, eight.width);
    final pillW = 4 + colW + pct.width + 4;
    final rewards = textPainter('Rewards of', _S.medium13);
    final apyX = right - apy.width, pillX = apyX - 6 - pillW;
    final rewardsX = pillX - 6 - rewards.width;
    _box(canvas, rewards, rewardsX, mid - rewards.height / 2);
    _box(canvas, apy, apyX, mid - apy.height / 2);
    _fill.color = rgb(0xE93AD8);
    canvas.drawRRect(
      RRect.fromLTRBR(
        pillX,
        rowTop,
        pillX + pillW,
        rowTop + 18,
        const Radius.circular(4),
      ),
      _fill,
    );
    final roll = -((s.apy - 3) / 5) * 18;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(pillX + 4, rowTop, colW, 18));
    _box(
      canvas,
      three,
      pillX + 4 + (colW - three.width) / 2,
      rowTop + roll,
      line: 18,
      dy: 1 / 3,
    );
    _box(
      canvas,
      eight,
      pillX + 4 + (colW - eight.width) / 2,
      rowTop + 18 + roll,
      line: 18,
      dy: 1 / 3,
    );
    canvas.restore();
    _box(canvas, pct, pillX + 4 + colW, rowTop, line: 18, dy: 1 / 3);

    // Row 2: the odometer, bottoms on one line, centred.
    final bottom = rowTop + 18 + 12 + 42;
    final dollar = textPainter(r'$', _S.dollar);
    final bigW = textPainter('0', _S.big).width;
    final comma = textPainter(',', _S.big);
    final dot = textPainter('.', _S.dot);
    final smallW = textPainter('0', _S.small).width;
    final total =
        dollar.width + 2 + 4 * bigW + comma.width + dot.width + 5 * smallW;
    var x = left + (right - left - total) / 2;
    paintGroup(
      canvas,
      Rect.fromLTRB(p.left, bottom - 60, p.right, bottom + 8),
      1 - s.hide,
      () {
        var cx = x;
        _box(canvas, dollar, cx, bottom - 30, line: 30);
        cx += dollar.width + 2;
        _digitColumn(
          canvas,
          s.odo.disp[0],
          _S.big,
          cx,
          bottom - 40,
          40,
          -8 / 3,
        );
        cx += bigW;
        // RCTText's comma ink: scaled about its box's bottom right, advance unchanged.
        canvas
          ..save()
          ..translate(cx + comma.width, bottom)
          ..scale(.95, .875)
          ..translate(-cx - comma.width, -bottom);
        _box(canvas, comma, cx, bottom - comma.height, dy: 3);
        canvas.restore();
        cx += comma.width;
        for (var k = 1; k <= 3; k++) {
          _digitColumn(
            canvas,
            s.odo.disp[k],
            _S.big,
            cx,
            bottom - 40,
            40,
            -8 / 3,
          );
          cx += bigW;
        }
        final low = bottom - 4;
        _box(canvas, dot, cx, low - 24, line: 24);
        cx += dot.width;
        for (var k = 4; k <= 5; k++) {
          _digitColumn(canvas, s.odo.disp[k], _S.small, cx, low - 24, 24, 0);
          cx += smallW;
        }
        final gx = cx;
        paintGroup(
          canvas,
          Rect.fromLTWH(gx, low - 30, 3 * smallW, 40),
          (1 - s.dip) * (1 - s.hide),
          () {
            var dx = gx;
            for (var k = 6; k <= 8; k++) {
              _digitColumn(
                canvas,
                s.odo.disp[k],
                _S.grey,
                dx,
                low - 24 + s.dip * 6,
                24,
                0,
              );
              dx += smallW;
            }
          },
        );
      },
    );
    if (s.hide > 0.001) {
      final hidden = textPainter(r'$ • • • • •', _S.hidden);
      paintGroup(
        canvas,
        Rect.fromLTRB(p.left, bottom - 50, p.right, bottom),
        s.hide,
        () {
          _box(
            canvas,
            hidden,
            (left + right - hidden.width) / 2,
            bottom - 4 - hidden.height,
          );
        },
      );
    }

    // Row 3: two centred notes.
    for (final (i, text) in const [
      (0, r'Total rewarded: $100'),
      (1, 'Balance is held in full in dUSD'),
    ]) {
      final note = textPainter(text, _S.note);
      _box(
        canvas,
        note,
        (left + right - note.width) / 2,
        bottom + i * 16,
        line: 16,
        dy: 1 / 3,
      );
    }

    // The boost sticker over the panel's top-right corner.
    final r = l.sticker(s.boost);
    final top = textPainter(s.boost ? 'BOOSTED' : 'BOOST TO', _S.boostTop);
    final big = textPainter(s.boost ? 'ON' : '8%', _S.boostBig);
    canvas
      ..save()
      ..translate(r.center.dx, r.center.dy)
      ..scale(s.stickerScale)
      ..rotate((12 - s.boostK * 6) * math.pi / 180)
      ..translate(-r.center.dx, -r.center.dy);
    _fill.color = rgb(0xF5EC3D);
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(3)),
      _fill,
    );
    _box(canvas, top, r.center.dx - top.width / 2, r.top + 4, dy: 1 / 3);
    _box(
      canvas,
      big,
      r.center.dx - big.width / 2,
      r.top + 4 + top.height,
      line: 20,
      dy: -10 / 3,
    );
    canvas.restore();
  }

  void _projection(double x, double y, double cx, double cy) {
    final zx = -math.cos(x) * math.sin(y), zy = math.sin(x);
    final a = math.cos(y),
        b = 0.0,
        d = math.sin(x) * math.sin(y),
        e = math.cos(x);
    final w0 = 1 + (zx * cx + zy * cy) / 700;
    _matrix
      ..fillRange(0, 16, 0)
      ..[0] = a - cx * zx / 700
      ..[4] = b - cx * zy / 700
      ..[12] = -a * cx - b * cy + cx * w0
      ..[1] = d - cy * zx / 700
      ..[5] = e - cy * zy / 700
      ..[13] = -d * cx - e * cy + cy * w0
      ..[3] = -zx / 700
      ..[7] = -zy / 700
      ..[15] = w0
      ..[10] = 1;
  }

  void _card(Canvas canvas, HoloCashLayout l, HoloCashState s) {
    final cw = l.cw, ch = l.ch;
    canvas
      ..save()
      ..clipRect(l.cardZone);
    canvas.drawRRect(
      RRect.fromLTRBR(
        26 - s.ry * .5,
        l.cardY + 12 + s.rx * .5,
        26 - s.ry * .5 + cw - 16,
        l.cardY + 12 + s.rx * .5 + ch - 10,
        const Radius.circular(16),
      ),
      _shadow,
    );
    final tx = s.rx * math.pi / 180, ty = s.ry * math.pi / 180;
    _projection(tx, ty, cw / 2, ch / 2);
    canvas
      ..translate(18, l.cardY)
      ..transform(_matrix);
    final shape = RRect.fromLTRBR(0, 0, cw, ch, const Radius.circular(16));
    _fill.color = rgb(0x0B0B0D);
    canvas.drawRRect(shape, _fill);

    final lines = input.lines, rim = input.rim, foil = input.foil;
    if (lines != null && rim != null && foil != null) {
      lines
        ..setFloat(0, cw)
        ..setFloat(1, ch)
        ..setFloat(2, tx)
        ..setFloat(3, ty)
        ..setFloat(4, s.boostK);
      canvas.drawRRect(shape, _shader..shader = lines);

      rim
        ..setFloat(0, cw)
        ..setFloat(1, ch)
        ..setFloat(2, tx)
        ..setFloat(3, ty);
      _rimPaint
        ..shader = rim
        ..color = Color.fromRGBO(255, 255, 255, .5 + .3 * s.boostK);
      canvas.drawRRect(
        RRect.fromLTRBR(
          .75,
          .75,
          cw - .75,
          ch - .75,
          const Radius.circular(15.5),
        ),
        _rimPaint,
      );

      // LOUDCASH, fitted to the card's width, filled with the foil.
      final wordSize = ch * .58;
      if (_wordSize != wordSize) {
        _wordSize = wordSize;
        _wordStyle = _style(_anton, wordSize, 0xFFFFFF, plain: true);
      }
      final word = textPainter('LOUDCASH', _wordStyle!);
      final sx = (cw - 28) / word.width;
      foil
        ..setFloat(0, cw)
        ..setFloat(1, ch)
        ..setFloat(2, tx)
        ..setFloat(3, ty)
        ..setFloat(4, s.boostK);
      canvas.saveLayer(Offset.zero & Size(cw, ch), _layer);
      canvas
        ..translate(14, ch * .69)
        ..scale(sx, 1);
      final ascent = _ascent(word);
      word.paint(canvas, Offset(0, -ascent));
      canvas.drawRect(
        Rect.fromLTWH(-2, -ascent - 2, word.width + 4, word.height + 4),
        _srcIn..shader = foil,
      );
      canvas.restore();
    }

    final a = textPainter('YOUR BANK', _S.card);
    final b = textPainter("WON'T DO THIS", _S.card);
    final c = textPainter('DEBIT', _S.card);
    paintBaseline(canvas, a, 14, ch - 26);
    paintBaseline(canvas, b, 14, ch - 14);
    paintBaseline(canvas, c, cw - 14 - c.width, ch - 14);
    canvas.restore();
  }

  double _press(int i) {
    if (input.pressed == i) {
      return 1 - .03 * clamp01((input.now - input.pressAt) / .1);
    }
    return 1;
  }

  void _actions(Canvas canvas, HoloCashLayout l) {
    for (final (i, r, icon, text) in [
      (0, l.add, 'down', 'Add Balance'),
      (1, l.withdraw, 'up', 'Withdraw'),
    ]) {
      final scale = _press(i);
      canvas
        ..save()
        ..translate(r.center.dx, r.center.dy)
        ..scale(scale)
        ..translate(-r.center.dx, -r.center.dy);
      _whiteBox(canvas, r, 14);
      final label = textPainter(text, _S.action);
      final w = 18 + 8 + label.width, x = r.center.dx - w / 2;
      HoloCashCardIcons.draw(
        canvas,
        _stroke,
        icon,
        x,
        r.center.dy - 9,
        size: 18,
      );
      _box(canvas, label, x + 26, r.center.dy - label.height / 2, dy: -1 / 3);
      canvas.restore();
    }
  }

  void _loyalty(Canvas canvas, HoloCashLayout l) {
    final r = Rect.fromLTWH(18, l.loyalY, l.cw, 76);
    _whiteBox(canvas, r, 16);
    final left = r.left + 14, right = r.right - 14, rowTop = r.top + 12;
    final mid = rowTop + 9;
    final title = textPainter('Loyalty program', _S.label);
    _box(canvas, title, left, mid - title.height / 2, dy: -1 / 3);
    final cash = textPainter('Cashback', _S.medium13);
    final one = textPainter('1%', _S.pill);
    final cashX = right - cash.width, pillX = cashX - 6 - (one.width + 8);
    _fill.color = rgb(0xE93AD8);
    canvas.drawRRect(
      RRect.fromLTRBR(
        pillX,
        rowTop,
        pillX + one.width + 8,
        rowTop + 18,
        const Radius.circular(4),
      ),
      _fill,
    );
    _box(canvas, one, pillX + 4, rowTop, line: 18, dy: 1 / 3);
    _box(canvas, cash, cashX, mid - cash.height / 2);

    final points = textPainter('2,000', _S.points);
    final row = rowTop + 18 + 8, cy = row + points.height / 2;
    _box(canvas, points, left, row, dy: 1 / 3);
    final dot = Offset(left + points.width + 6 + 6, cy + 1 / 3);
    _fill.color = rgb(0x2D6BFF);
    canvas.drawCircle(dot, 6, _fill);
    _ring
      ..color = rgb(0xBCD0FF)
      ..strokeWidth = 2;
    canvas.drawCircle(dot, 5, _ring);
  }

  void _tabs(Canvas canvas, HoloCashLayout l) {
    final x0 = 18.0, y0 = l.tabsY, cw = l.cw;
    _whiteBox(canvas, Rect.fromLTWH(x0, y0, cw, 64), 22);
    final gap = (cw - 64 - 88) / 5, grey = rgb(0x9A9AA0);
    HoloCashCardIcons.draw(canvas, _stroke, 'wallet', x0 + gap / 2, y0 + 21);
    HoloCashCardIcons.draw(
      canvas,
      _stroke,
      'grid',
      x0 + gap * 1.5 + 22,
      y0 + 21,
      color: grey,
    );
    HoloCashCardIcons.draw(
      canvas,
      _stroke,
      'ring',
      x0 + gap * 3.5 + 108,
      y0 + 21,
      color: grey,
    );
    HoloCashCardIcons.draw(
      canvas,
      _stroke,
      'check',
      x0 + gap * 4.5 + 130,
      y0 + 21,
      color: grey,
    );

    final send = Offset(x0 + cw / 2, y0 - 14 + 33);
    canvas
      ..save()
      ..translate(send.dx, send.dy)
      ..rotate(-10 * math.pi / 180);
    _fill.color = rgb(0xF04FD8);
    canvas.drawCircle(Offset.zero, 33, _fill);
    _ring
      ..color = rgb(0xFFFFFF)
      ..strokeWidth = 3;
    canvas.drawCircle(Offset.zero, 31.5, _ring);
    final label = textPainter('SEND', _S.send);
    _box(canvas, label, -label.width / 2, -label.height / 2, dy: -1 / 3);
    canvas.restore();

    final a = textPainter('REFER', _S.refer),
        b = textPainter('AND EARN', _S.refer);
    final w = math.max(a.width, b.width) + 12, h = 9 * 2 + 8.0;
    final r = Rect.fromLTWH(x0 + cw + 6 - w, y0 - 26, w, h);
    canvas
      ..save()
      ..translate(r.center.dx, r.center.dy)
      ..rotate(14 * math.pi / 180)
      ..translate(-r.center.dx, -r.center.dy);
    _fill.color = rgb(0x5EC8F2);
    canvas.drawRect(r, _fill);
    _box(canvas, a, r.center.dx - a.width / 2, r.top + 4, line: 9);
    _box(canvas, b, r.center.dx - b.width / 2, r.top + 13, line: 9);
    canvas.restore();
  }

  @override
  bool shouldRepaint(HoloCashPainter old) => false;
}
