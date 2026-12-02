import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _T = CpfTheme;
typedef _M = CpfMotion;

/// All artwork in pin pixels (the 736 px drawing), as the Swift `CashbackPickFiveArt` draws it.
class CpfArt {
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _blur18 = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
  final _blur10 = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  final _path = Path();
  static final _circle32 = RRect.fromRectAndRadius(
    Rect.fromCircle(center: Offset.zero, radius: 32),
    const Radius.circular(32),
  );
  final _styles = <int, TextStyle>{};
  late final _bannerShader = ui.Gradient.linear(
    const Offset(_T.bannerX, 0),
    const Offset(_T.bannerX + _T.bannerW, 0),
    [rgb(_T.bannerA), rgb(_T.bannerB)],
  );
  final _plusShaders = <int, Shader>{};
  final _sheen = Paint();

  static const _weights = ['Regular', 'Medium', 'Bold', 'ExtraBold'];

  /// [weight]: 0 Regular, 1 Medium, 2 Bold, 3 ExtraBold. Alpha is quantised to 1/50 so the
  /// text cache stays small.
  TextStyle _style(double size, int weight, int ink, double alpha) {
    final a = (clamp01(alpha) * 50).round();
    final key = Object.hash(size, weight, ink, a);
    return _styles[key] ??= TextStyle(
      fontFamily: 'CashbackPickFiveInter${_weights[weight]}',
      fontSize: size,
      color: rgb(ink, a / 50),
      fontFeatures: const [ui.FontFeature.disable('kern')],
    );
  }

  /// Text with its baseline at `cy + size * .36` and its anchor [ax] (0 left … 1 right) at [x].
  /// Returns its width.
  double text(
    Canvas canvas,
    String s,
    double x,
    double cy,
    double size,
    int weight,
    int ink, [
    double alpha = 1,
    double ax = 0,
  ]) {
    final painter = textPainter(s, _style(size, weight, ink, 1));
    if (alpha > .01) {
      final p = alpha >= .99
          ? painter
          : textPainter(s, _style(size, weight, ink, alpha));
      paintBaseline(canvas, p, x - painter.width * ax, cy + size * .36);
    }
    return painter.width;
  }

  double width(String s, double size, int weight) =>
      textPainter(s, _style(size, weight, _T.ink, 1)).width;

  void _line(
    Canvas c,
    double x,
    double y,
    double xx,
    double yy,
    int ink,
    double w, [
    double alpha = 1,
  ]) {
    _stroke
      ..color = rgb(ink, alpha)
      ..strokeWidth = w;
    c.drawLine(Offset(x, y), Offset(xx, yy), _stroke);
  }

  void _strokeCircle(
    Canvas c,
    double x,
    double y,
    double r,
    int ink,
    double w, [
    double alpha = 1,
  ]) {
    _stroke
      ..color = rgb(ink, alpha)
      ..strokeWidth = w;
    c.drawCircle(Offset(x, y), r, _stroke);
  }

  Paint _ink(int hex, [double alpha = 1]) => _fill
    ..shader = null
    ..color = rgb(hex, alpha);

  static RRect _rr(double x, double y, double w, double h, [double r = 0]) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  void _star4(Canvas c, double x, double y, double r, double alpha) {
    _path
      ..reset()
      ..moveTo(x, y - r)
      ..quadraticBezierTo(x, y, x + r, y)
      ..quadraticBezierTo(x, y, x, y + r)
      ..quadraticBezierTo(x, y, x - r, y)
      ..quadraticBezierTo(x, y, x, y - r)
      ..close();
    c.drawPath(_path, _ink(0xFFFFFF, alpha));
  }

  void plusMark(Canvas c, double x, double y, double r) {
    final shader = _plusShaders[Object.hash(x, y, r)] ??= ui.Gradient.linear(
      Offset(x - r, y - r),
      Offset(x + r, y + r),
      [rgb(0xFF7EB3), rgb(0xB04CFF), rgb(0x6A3BFF)],
      const [0, .55, 1],
    );
    c.drawCircle(
      Offset(x, y),
      r,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = shader,
    );
    _fill.shader = null;
    c
      ..save()
      ..translate(x, y)
      ..rotate(-18 * math.pi / 180);
    _line(c, -r * .45, 0, r * .45, 0, 0xFFFFFF, r * .26);
    _line(c, 0, -r * .45, 0, r * .45, 0xFFFFFF, r * .26);
    c.restore();
  }

  void catIcon(Canvas c, int index, double x, double y, double radius) {
    c.drawCircle(Offset(x, y), radius, _ink(_T.cats[index].color));
    final scale = radius / 32;
    c
      ..save()
      ..translate(x, y)
      ..scale(scale);
    const white = 0xFFFFFF;
    // The RN stroke is established before the icon transform, so preserve its extra scale.
    final ws = 3.4 * scale;
    final p = _path..reset();
    switch (index) {
      case 0:
        _stroke
          ..color = rgb(white)
          ..strokeWidth = 3;
        c.drawRRect(_rr(-11, -15, 22, 30, 5), _stroke);
        text(c, '%', 0, 1, 26, 2, 0x7A3F8E, 1, .5);
      case 1:
        _line(c, -7, -14, -7, 14, white, ws);
        _line(c, -11, -14, -11, -4, white, 2.4);
        _line(c, -3, -14, -3, -4, white, 2.4);
        p
          ..moveTo(7, 14)
          ..lineTo(7, -14)
          ..quadraticBezierTo(14, -8, 12, 2)
          ..lineTo(7, 2);
        c.drawPath(p, _ink(white));
        _line(c, 7, 0, 7, 14, white, ws);
      case 2:
        p
          ..moveTo(0, -6)
          ..cubicTo(-16, -14, -18, 8, -6, 14)
          ..quadraticBezierTo(0, 11, 6, 14)
          ..cubicTo(18, 8, 16, -14, 0, -6)
          ..close();
        c.drawPath(p, _ink(white));
        _line(c, 1, -7, 4, -15, white, 2.6);
      case 3:
        p
          ..moveTo(-6, -13)
          ..quadraticBezierTo(0, -9, 6, -13)
          ..lineTo(15, -7)
          ..lineTo(11, -1)
          ..lineTo(8, -3)
          ..lineTo(8, 13)
          ..lineTo(-8, 13)
          ..lineTo(-8, -3)
          ..lineTo(-11, -1)
          ..lineTo(-15, -7)
          ..close();
        c.drawPath(p, _ink(white));
      case 4:
        c.clipRRect(_circle32);
        p
          ..moveTo(-32, 32)
          ..lineTo(32, 32)
          ..lineTo(-32, -2)
          ..close();
        c.drawPath(p, _ink(0x16161A));
        for (var q = 0; q < 3; q++) {
          c.drawRect(Rect.fromLTWH(-26 + q * 12.0, 18, 6, 6), _ink(0xFFD60A));
        }
      case 5:
        c.drawRRect(_rr(-14, -6, 28, 18, 3), _ink(0xFF7A1A));
        p
          ..moveTo(-14, -9)
          ..lineTo(14, -15)
          ..lineTo(15, -10)
          ..lineTo(-13, -4)
          ..close();
        c.drawPath(p, _ink(0xFF7A1A));
        _line(c, -6, -10, -2, -6, 0x16161A, 2);
        _line(c, 3, -12, 7, -8, 0x16161A, 2);
      case 6:
        c
          ..drawRRect(_rr(-4.5, -14, 9, 28, 2), _ink(white))
          ..drawRRect(_rr(-14, -4.5, 28, 9, 2), _ink(white));
      case 7:
        c.drawRRect(_rr(-6, -2, 12, 16, 2), _ink(white));
        p
          ..moveTo(-5, -2)
          ..lineTo(-5, -10)
          ..lineTo(5, -16)
          ..lineTo(5, -2)
          ..close();
        c.drawPath(p, _ink(white));
      default:
        p
          ..moveTo(0, -15)
          ..cubicTo(6, -6, 12, 0, 12, 6)
          ..cubicTo(12, 13, 6, 16, 0, 16)
          ..cubicTo(-6, 16, -12, 13, -12, 6)
          ..cubicTo(-12, 0, -6, -6, 0, -15)
          ..close();
        c.drawPath(p, _ink(white));
    }
    c.restore();
  }

  void checkbox(
    Canvas c,
    double x,
    double y,
    double on,
    double at,
    double now,
    double nope,
  ) {
    final progress = _M.clamp01((now - at) / .3);
    final pop = at > _M.never
        ? math.sin(math.pi * progress) * (1 - progress)
        : 0.0;
    final scale = 1 + .18 * pop;
    final shake = nope > 0
        ? 7 * math.sin(nope * 40) * math.exp(-nope * 6)
        : 0.0;
    c
      ..save()
      ..translate(x + shake, y)
      ..scale(scale);
    c.drawRRect(_rr(-24, -24, 48, 48, 10), _ink(_mixHex(_T.box, _T.boxOn, on)));
    if (nope > 0 && nope < .5) {
      _stroke
        ..color = rgb(0xFF5A5A, 1 - nope * 2)
        ..strokeWidth = 3;
      c.drawRRect(_rr(-24, -24, 48, 48, 10), _stroke);
    }
    if (on > .02) {
      final k = _M.clamp01(on * 1.2);
      final l1 = math.sqrt(7 * 7 + 8 * 8), l2 = math.sqrt(12 * 12 + 16 * 16);
      final distance = k * (l1 + l2);
      _path
        ..reset()
        ..moveTo(-9, 0);
      if (distance <= l1) {
        _path.lineTo(
          _M.mix(-9, -2, distance / l1),
          _M.mix(0, 8, distance / l1),
        );
      } else {
        _path
          ..lineTo(-2, 8)
          ..lineTo(
            _M.mix(-2, 10, (distance - l1) / l2),
            _M.mix(8, -8, (distance - l1) / l2),
          );
      }
      _stroke
        ..color = const Color(0xFFFFFFFF)
        ..strokeWidth = 3.6;
      c.drawPath(_path, _stroke);
    }
    c.restore();
  }

  static int _mixHex(int a, int b, double k) {
    int ch(int s) =>
        (_M
                .mix(
                  ((a >> s) & 255).toDouble(),
                  ((b >> s) & 255).toDouble(),
                  k,
                )
                .round() &
            255) <<
        s;
    return ch(16) | ch(8) | ch(0);
  }

  static double rowY(int index, double scroll) =>
      _T.listTop + index * _T.pitch - scroll;

  static double panelK(CpfFrame f) {
    if (f.state.panelAt <= _M.never) return 0;
    final k = _M.spring(f.now - f.state.panelAt, .5, .86);
    return f.state.panelUp ? k : 1 - k;
  }

  static Offset slotPos(int index, double k) => Offset(
    _T.buttonX + _T.buttonW - 48 - (_T.maxPicks - 1 - index) * 52,
    _M.mix(_T.disabledY + _T.disabledH / 2, _T.buttonY + _T.buttonH / 2, k),
  );

  /// The whole screen: [size] in points, drawn in pin pixels.
  void drawScene(Canvas canvas, Size size, CpfFrame f) {
    final scale = size.width / _T.pinW;
    canvas
      ..save()
      ..scale(scale);
    final height = size.height / scale;
    canvas.drawRect(Rect.fromLTWH(0, 0, _T.pinW, height), _ink(_T.bg));
    _drawPage(canvas, height, f);
    const bx = _T.backX, by = _T.backY;
    _line(canvas, bx - 14, by, bx + 14, by, _T.ink, 3.6);
    _line(canvas, bx - 14, by, bx - 4, by - 10, _T.ink, 3.6);
    _line(canvas, bx - 14, by, bx - 4, by + 10, _T.ink, 3.6);
    final brandWidth = width(_T.brand, 33, 3);
    plusMark(canvas, _T.logoX - brandWidth / 2 - 8, _T.logoY, 20);
    text(
      canvas,
      _T.brand,
      _T.logoX - brandWidth / 2 + 18,
      _T.logoY,
      33,
      3,
      _T.ink,
    );
    _drawBottom(canvas, height, f);
    _drawFlights(canvas, f);
    canvas.restore();
  }

  static const _stars = [
    (520.0, 24.0, 0.0),
    (600.0, 104.0, 1.7),
    (460.0, 112.0, 3.1),
    (640.0, 22.0, 4.4),
    (570.0, 58.0, 5.6),
  ];

  void _drawPage(Canvas canvas, double height, CpfFrame f) {
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 222, _T.pinW, height - 222))
      ..translate(0, -f.scroll);
    for (var i = 0; i < 2; i++) {
      text(canvas, _T.title[i], _T.titleX, _T.titleY[i], 44, 2, _T.ink);
    }
    const bY = _T.bannerY;
    canvas.drawRRect(
      _rr(_T.bannerX, bY, _T.bannerW, _T.bannerH, 30),
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = _bannerShader,
    );
    _fill.shader = null;
    plusMark(canvas, 91, bY + 67, 33);
    final bannerWidth = text(canvas, _T.banner, 150, bY + 50, 30, 0, _T.ink);
    _strokeCircle(canvas, 150 + bannerWidth + 18, bY + 50, 10, _T.grey, 2);
    final chipWidth = width(_T.bannerSub, 21, 0);
    canvas.drawRRect(_rr(146, bY + 70, chipWidth + 16, 32, 10), _ink(_T.chip));
    text(canvas, _T.bannerSub, 154, bY + 86, 21, 0, 0x5C5470);
    canvas.drawRRect(_rr(630, bY + 43, 48, 48, 10), _ink(0xE7E2F6));
    final twinkle = 2 * math.pi * f.amb / _M.loop;
    for (var i = 0; i < _stars.length; i++) {
      final (sx, sy, phase) = _stars[i];
      final tk = math.max(0.0, math.sin(twinkle * 2 + phase));
      final burst = f.sparkle >= 0
          ? math.sin(math.pi * _M.clamp01((f.sparkle - i * .08) / .7))
          : 0.0;
      final alpha = .35 * tk * tk + burst;
      if (alpha > .02)
        _star4(canvas, sx, bY + sy, 6 + 8 * burst + 2 * tk, math.min(1, alpha));
    }
    final sectionWidth = text(
      canvas,
      _T.section,
      44,
      _T.sectionY,
      30,
      1,
      _T.ink,
    );
    canvas.drawRRect(
      _rr(44 + sectionWidth + 14, _T.sectionY - 17, 34, 34, 8),
      _ink(_T.pay),
    );
    text(
      canvas,
      'O',
      44 + sectionWidth + 31,
      _T.sectionY,
      26,
      2,
      0xFFFFFF,
      1,
      .5,
    );
    text(
      canvas,
      _T.payCopy,
      44 + sectionWidth + 58,
      _T.sectionY,
      30,
      1,
      _T.ink,
    );
    canvas.drawRRect(
      _rr(_T.listX, _T.listY, _T.listW, _T.cats.length * _T.pitch + 40, 30),
      _ink(_T.card),
    );
    final s = f.state;
    for (var i = 0; i < _T.cats.length; i++) {
      final cat = _T.cats[i];
      final cy = _T.listTop + i * _T.pitch;
      final ty = cat.sub == null ? cy : cy - 12;
      catIcon(canvas, i, _T.iconX, cy, _T.iconR);
      final rowWidth = text(
        canvas,
        '${cat.pct} ${cat.name}',
        _T.textX,
        ty,
        29,
        0,
        _T.ink,
      );
      _strokeCircle(canvas, _T.textX + rowWidth + 18, ty, 10, 0xB8BCC8, 2);
      text(canvas, '?', _T.textX + rowWidth + 18, ty, 21, 0, 0xB8BCC8, 1, .5);
      if (cat.sub != null)
        text(canvas, cat.sub!, _T.textX, cy + 20, 21, 0, _T.grey);
      final checked = s.checked[i] == 1;
      final on = checked
          ? _M.smooth((f.now - s.checkAt[i]) / .18)
          : 1 - _M.smooth((f.now - s.checkAt[i]) / .18);
      final value = s.checkAt[i] <= _M.never ? (checked ? 1.0 : 0.0) : on;
      checkbox(
        canvas,
        _T.boxX,
        cy,
        value,
        s.checkAt[i],
        f.now,
        s.nopeRow == i ? f.now - s.nopeAt : -1,
      );
    }
    canvas.restore();
  }

  void _drawBottom(Canvas canvas, double height, CpfFrame f) {
    final k = panelK(f);
    final s = f.state;
    if (k < .999) {
      canvas.drawRect(
        Rect.fromLTWH(0, _T.disabledY - 40, _T.pinW, height),
        _ink(_T.bg, 1 - k),
      );
    }
    if (k > .001) {
      final top = _M.mix(height + 40, _T.panelY, k);
      final panel = _rr(0, top, _T.pinW, height - top + 60, 36);
      canvas
        ..drawRRect(panel, _blur18..color = rgb(0x2A2F45, .12))
        ..drawRRect(panel, _ink(_T.panel));
      final alpha = _M.smooth((k - .4) / .6);
      const bx = 64.0;
      final by = _T.toggle + (1 - k) * 60;
      _path
        ..reset()
        ..moveTo(bx + 4, by - 18)
        ..lineTo(bx - 8, by + 3)
        ..lineTo(bx, by + 3)
        ..lineTo(bx - 4, by + 18)
        ..lineTo(bx + 8, by - 3)
        ..lineTo(bx, by - 3)
        ..close();
      canvas.drawPath(_path, _ink(_T.purple, alpha));
      for (var i = 0; i < 2; i++) {
        text(
          canvas,
          _T.connect[i],
          104,
          by - 14 + i * 30,
          25,
          0,
          _T.ink,
          alpha,
        );
      }
      canvas
        ..drawRRect(_rr(612, by - 23, 82, 46, 23), _ink(_T.purple, alpha))
        ..drawCircle(Offset(671, by), 18, _ink(0xFFFFFF, alpha));
      for (var i = 0; i < 2; i++) {
        text(
          canvas,
          _T.fineCopy[i],
          _T.pinW / 2,
          _T.fineY[i] + (1 - k) * 60,
          17,
          0,
          _T.fine,
          alpha,
          .5,
        );
      }
    }
    final bx = _M.mix(_T.disabledX, _T.buttonX, k);
    final by = _M.mix(_T.disabledY, _T.buttonY, k);
    final nope = s.nopeAt > _M.never ? f.now - s.nopeAt : -1.0;
    final shake = nope >= 0
        ? 11 * math.sin(nope * 42) * math.exp(-nope * 6)
        : 0.0;
    canvas
      ..save()
      ..translate(shake, 0);
    final button = _rr(bx, by, _T.buttonW, _T.buttonH, 30);
    canvas.drawRRect(button, _ink(_mixHex(_T.disabled, _T.button, k)));
    if (s.pickCount == _T.maxPicks &&
        s.countAt > _M.never &&
        f.now - s.countAt < 1.2) {
      // The fifth pick sweeps a shine across the button. Swift tints it violet; here it reads as a
      // white flash, as the owner wants for every premium button.
      final q = (f.now - s.countAt) / 1.2;
      final gx = _M.mix(bx - 120, bx + _T.buttonW + 120, _M.easeInOut(q));
      canvas
        ..save()
        ..clipRRect(button)
        ..translate(gx, 0)
        ..drawRect(
          Rect.fromLTWH(-90, by, 180, _T.buttonH),
          _sheen..shader = _sheenShader,
        )
        ..restore();
    }
    final cy = by + _T.buttonH / 2;
    if (k < .5)
      text(
        canvas,
        _T.choose,
        bx + _T.buttonW / 2,
        cy,
        32,
        1,
        _T.disabledText,
        1 - k * 2,
        .5,
      );
    if (k > .2) {
      final count = s.pickCount, from = s.countFrom;
      final roll = s.countAt > _M.never
          ? _M.smooth((f.now - s.countAt) / .28)
          : 1.0;
      final alpha = _M.smooth((k - .2) / .5);
      const lead = 'Choose', tail = 'of ${_T.maxPicks}';
      final space = width(' ', 32, 1);
      final gap = space > 0 ? space : 32 * .28;
      final lw = width(lead, 32, 1) + gap;
      final nw = width('0', 32, 1);
      final tw = width(tail, 32, 1) + gap;
      final tx = bx + 200 - (lw + nw + tw) / 2;
      text(canvas, lead, tx, cy, 32, 1, 0xFFFFFF, alpha);
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(tx + lw - 2, cy - 26, nw + 4, 52));
      final direction = count > from ? 1.0 : -1.0;
      if (roll < 1 && count != from) {
        text(
          canvas,
          _digits[math.max(0, from)],
          tx + lw,
          cy - direction * 40 * roll,
          32,
          1,
          0xFFFFFF,
          alpha,
        );
        text(
          canvas,
          _digits[count],
          tx + lw,
          cy + direction * 40 * (1 - roll),
          32,
          1,
          0xFFFFFF,
          alpha,
        );
      } else {
        text(
          canvas,
          _digits[math.max(1, count)],
          tx + lw,
          cy,
          32,
          1,
          0xFFFFFF,
          alpha,
        );
      }
      canvas.restore();
      text(canvas, tail, tx + lw + nw + gap, cy, 32, 1, 0xFFFFFF, alpha);
      final ring = .28 * _M.smooth((k - .3) / .7);
      for (var i = 0; i < _T.maxPicks; i++) {
        final p = slotPos(i, k);
        _strokeCircle(canvas, p.dx, p.dy, 21, 0xFFFFFF, 2, ring);
      }
      for (var slot = 0; slot < s.pickCount; slot++) {
        final row = s.picks[slot];
        var flying = false;
        var land = 0.0;
        for (var j = 0; j < s.flightCount; j++) {
          if (s.fRow[j] != row || s.fDir[j] != 1) continue;
          if (f.now - s.fAt[j] < _M.fly) flying = true;
          land = f.now - s.fAt[j] - _M.fly;
        }
        if (flying) continue;
        final slide = s.slotAt[row] > _M.never
            ? _M.spring(f.now - s.slotAt[row], .4, .75)
            : 1.0;
        final fromPoint = slotPos(s.slotFrom[row], k);
        final to = slotPos(slot, k);
        final squash = land >= 0 && land < .35
            ? math.sin(math.pi * land / .35) * (1 - land / .35)
            : 0.0;
        if (land >= 0 && land < .45) {
          final lq = land / .45;
          _strokeCircle(
            canvas,
            to.dx,
            to.dy,
            21 + 14 * _M.easeOut(lq),
            0xB48CFF,
            3 * (1 - lq),
            .9 * (1 - lq),
          );
        }
        canvas
          ..save()
          ..translate(
            _M.mix(fromPoint.dx, to.dx, slide),
            _M.mix(fromPoint.dy, to.dy, slide),
          )
          ..scale(1 + .25 * squash, 1 - .18 * squash);
        catIcon(canvas, row, 0, 0, 19);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  static double _bez(double e, double p0, double p1, double p2) {
    final inv = 1 - e;
    return inv * inv * p0 + 2 * inv * e * p1 + e * e * p2;
  }

  static const _digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

  late final Shader _sheenShader = ui.Gradient.linear(
    const Offset(-90, 0),
    const Offset(90, 0),
    [rgb(0xFFFFFF, 0), rgb(0xFFFFFF, .4), rgb(0xFFFFFF, 0)],
    const [0, .5, 1],
  );

  void _drawFlights(Canvas canvas, CpfFrame f) {
    final k = panelK(f);
    final s = f.state;
    for (var j = 0; j < s.flightCount; j++) {
      final progress = (f.now - s.fAt[j]) / _M.fly;
      if (progress < 0 || progress >= 1) continue;
      final dir = s.fDir[j], row = s.fRow[j];
      final eased = _M.easeInOut(progress);
      final rowPoint = Offset(_T.iconX, rowY(row, f.scroll));
      final slot = slotPos(dir == 1 ? s.fTo[j] : s.fFrom[j], k);
      final a = dir == 1 ? rowPoint : slot;
      final b = dir == 1 ? slot : rowPoint;
      final controlX = (a.dx + b.dx) / 2;
      final controlY = math.min(a.dy, b.dy) - 240;

      for (var g = 3; g >= 1; g--) {
        final eg = _M.easeInOut(math.max(0, progress - g * .055));
        final gr =
            (dir == 1 ? _M.mix(32, 19, eg) : _M.mix(19, 32, eg)) *
            (1 - g * .12);
        canvas.drawCircle(
          Offset(
            _bez(eg, a.dx, controlX, b.dx),
            _bez(eg, a.dy, controlY, b.dy),
          ),
          gr,
          _ink(
            _T.cats[row].color,
            .16 * (4 - g) * math.sin(math.pi * progress),
          ),
        );
      }
      final radius = dir == 1 ? _M.mix(32, 19, eased) : _M.mix(19, 32, eased);
      final lift = math.sin(math.pi * progress);
      canvas
        ..save()
        ..translate(
          _bez(eased, a.dx, controlX, b.dx),
          _bez(eased, a.dy, controlY, b.dy),
        )
        ..rotate(dir * 2 * math.pi * _M.easeOut(progress) * .5)
        ..scale(1 + .25 * lift)
        ..drawCircle(
          Offset(0, 14 * lift),
          radius,
          _blur10..color = rgb(0x2A2F45, .18 * lift),
        );
      catIcon(canvas, row, 0, 0, radius);
      canvas.restore();
    }
  }
}
