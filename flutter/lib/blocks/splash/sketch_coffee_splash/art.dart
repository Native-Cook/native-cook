import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'sketch.dart';
import 'strokes.dart';

typedef _S = SketchCoffeeMotion;

/// Swift's `SketchCoffeeSplashArt` constants and the prepared ink, built once.
abstract final class SketchCoffeeArt {
  static const cupRadius = 46.0;
  static const stirRadius = 17.0;
  static const pinchRest = Offset(52, -50);
  static const armDirection = Offset(.75, .66);
  static const armAway = 460.0;

  static final cupInk = SketchRibbons.prepare(sketchCup);
  static final splashInk = SketchRibbons.prepare(sketchSplash);
  static final dropInk = SketchRibbons.prepare(sketchDrops);
  static final topInk = SketchRibbons.prepare(sketchTop);
  static final swirlInk = SketchRibbons.prepare(sketchSwirl);
  static final handInk = SketchRibbons.prepare(sketchHand);
  static final thumbInk = SketchRibbons.prepare(sketchThumb);

  /// Where each drop rests, in the cup's frame.
  static final dropCentres = [
    for (final stroke in sketchDrops)
      () {
        var x = 0.0, y = 0.0;
        final n = stroke.points.length ~/ 2;
        for (var i = 0; i < n; i++) {
          x += stroke.points[2 * i];
          y += stroke.points[2 * i + 1];
        }
        return Offset(x / n, y / n);
      }(),
  ];
}

typedef _A = SketchCoffeeArt;

/// Where things sit for a screen: Swift's `SketchCoffeeSplashLayout`.
class SketchCoffeeLayout {
  const SketchCoffeeLayout(this.width, this.height, this.top, this.bottom);
  final double width, height, top, bottom;
  Offset get cupCentre => Offset(width / 2, height * .5);
  Offset get rim => Offset(width * .656, height - 258);
  Offset get button => Offset(38, height - 52);
}

/// The bundled fonts' families (`sync_pubspec.py` names them after the block and the file).
abstract final class SketchCoffeeFonts {
  static const hand = 'SketchCoffeeSplashCoveredByYourGrace';
  static const pen = 'SketchCoffeeSplashReenieBeanie';
}

/// Swift's `SketchCoffeeSplashRenderer`: every frame is a function of the loop time [t].
class SketchCoffeeRenderer {
  static final ground = rgb(0x2641a8);
  static const ink = Color(0xFFFFFFFF);
  static final shadow = rgb(0xb2d6f6);

  final _fill = Paint();
  final _chevron = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _chevronPath = Path();
  final _spoon = SketchSpoon();

  late final _title = typeStyle(50, ink, weight: FontWeight.w500, kerning: -1);
  late final _haven = const TextStyle(
    fontFamily: SketchCoffeeFonts.hand,
    fontSize: 78,
    color: ink,
  );
  late final _shop = typeStyle(
    14,
    ink.withValues(alpha: .9),
    weight: FontWeight.w500,
  );
  late final _address = typeStyle(14, ink.withValues(alpha: .8));
  late final _hours = const TextStyle(
    fontFamily: SketchCoffeeFonts.pen,
    fontSize: 26,
    color: ink,
  );
  late final _note = typeStyle(15, ink.withValues(alpha: .9));
  final Map<int, TextStyle> _pctStyles = {};

  void paint(
    Canvas canvas,
    double t,
    double ambient,
    bool still,
    SketchCoffeeLayout layout,
  ) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, layout.width, layout.height),
      _fill..color = ground,
    );
    final variant = still
        ? 0
        : (ambient * _S.boilRate).floor() % SketchRibbons.variants;
    _welcomeArt(canvas, t, still ? 0 : ambient, variant, layout);
    _welcomeText(canvas, t, layout);
    _button(canvas, t, layout);
    _loader(canvas, t, variant, layout);
  }

  void _ink(Canvas canvas, List<SketchInk> inks) {
    for (final item in inks) {
      final fill = item.fill;
      if (fill != null)
        canvas.drawPath(fill, _fill..color = item.fillKind == 1 ? ground : ink);
      final line = item.line;
      if (line != null) canvas.drawPath(line, _fill..color = ink);
    }
  }

  /// Where the paper cup is and how far it is turned (degrees), leaving and coming back.
  (Offset, double) _cupPlacement(double t, SketchCoffeeLayout l) {
    final rest = l.rim;
    if (t < 5) {
      final u = _S.easeIn(_S.span(t, _S.exitAt, .65));
      final lift = 14 * math.sin(math.pi * _S.span(t, _S.exitAt, .3));
      return (
        Offset(rest.dx + l.width * .8 * u, rest.dy + l.height * .34 * u - lift),
        _S.restTilt + 30 * u,
      );
    }
    final p = _S.spring(_S.span(t, _S.cupBackAt, .9));
    final from = Offset(rest.dx + l.width * .62, rest.dy + l.height * .36);
    return (
      Offset(
        from.dx + (rest.dx - from.dx) * p,
        from.dy + (rest.dy - from.dy) * p,
      ),
      _S.restTilt + 32 * (1 - p),
    );
  }

  void _welcomeArt(
    Canvas canvas,
    double t,
    double ambient,
    int variant,
    SketchCoffeeLayout l,
  ) {
    if (t >= 1.95 && t < _S.cupBackAt) return;
    final (at, tilt) = _cupPlacement(t, l);
    final back = t >= 5;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(tilt * math.pi / 180);

    final grow = back ? _S.spring(_S.span(t, _S.splashAt, .8)) : 1.0;
    if (grow > .001) {
      const base = Offset(-60, -6);
      final sx = .55 + .45 * grow;
      canvas
        ..save()
        ..translate(base.dx, base.dy)
        ..scale(sx, grow)
        ..translate(-base.dx, -base.dy);
      _ink(canvas, _A.splashInk[variant]);
      canvas.restore();
    }

    const launch = Offset(-40, -20);
    final centres = _A.dropCentres;
    for (var i = 0; i < centres.length; i++) {
      final centre = centres[i];
      final u = back ? _S.span(t, _S.dropsAt + .04 * i, .6) : 1.0;
      if (u <= 0) continue;
      final q = _S.backOut(u, 1.4);
      final bob = 2.4 * math.sin(2 * math.pi * ambient / 2.5 + i * 1.7);
      final x = launch.dx + (centre.dx - launch.dx) * q;
      final y = launch.dy + (centre.dy - launch.dy) * q + bob;
      final scale = .35 + .65 * _S.easeOut(u);
      canvas
        ..save()
        ..translate(x, y)
        ..scale(scale)
        ..translate(-centre.dx, -centre.dy);
      final item = _A.dropInk[variant][i];
      final fill = item.fill, line = item.line;
      if (fill != null)
        canvas.drawPath(fill, _fill..color = item.fillKind == 1 ? ground : ink);
      if (line != null) canvas.drawPath(line, _fill..color = ink);
      canvas.restore();
    }

    _ink(canvas, _A.cupInk[variant]);
    canvas.restore();
  }

  /// How far a block of text is pushed off screen: out while leaving, back in while returning.
  double _slide(double t, double outAt, double inAt, double distance) {
    if (t < 5) return distance * _S.easeIn(_S.span(t, outAt, .5));
    return distance * (1 - _S.easeOutQuint(_S.span(t, inAt, .75)));
  }

  /// SwiftUI's `context.draw(text, at:, anchor:)` with the anchor's x ([ax]) and the line box's middle.
  void _text(
    Canvas canvas,
    String s,
    TextStyle style,
    double x,
    double y,
    double ax,
  ) {
    final painter = textPainter(s, style);
    painter.paint(
      canvas,
      Offset(x - ax * painter.width, y - painter.height / 2),
    );
  }

  void _welcomeText(Canvas canvas, double t, SketchCoffeeLayout l) {
    if (t >= 1.95 && t < _S.titleInAt) return;
    final w = l.width, top = l.top, h = l.height;
    for (var i = 0; i < 5; i++) {
      final dx = _slide(
        t,
        _S.exitAt + .05 + .04 * i,
        _S.titleInAt + .05 * i,
        w * 1.1,
      );
      switch (i) {
        case 0:
          _text(canvas, 'Welcome to', _title, 20 + dx, top + 66, 0);
        case 1:
          _text(canvas, 'our coffee', _title, w - 22 + dx, top + 116, 1);
        case 2:
          _text(canvas, 'haven!', _haven, w - 18 + dx, top + 176, 1);
        case 3:
          _text(canvas, 'Inkpot Coffee Co.', _shop, w - 203 + dx, top + 230, 0);
        case 4:
          _text(
            canvas,
            '12 Linden Row, Old Town',
            _address,
            w - 203 + dx,
            top + 250,
            0,
          );
      }
    }
    const notes = ['7 am - 8 pm', 'Coffee', 'Milkshakes', 'Desserts'];
    final ys = [h - 232, h - 203, h - 179, h - 155];
    for (var i = 0; i < 4; i++) {
      final dx = _slide(
        t,
        _S.exitAt + .1 + .03 * i,
        _S.notesInAt + .04 * i,
        -w * .6,
      );
      final style = i == 0 ? _hours : _note;
      _text(canvas, notes[i], style, 20 + dx, ys[i], 0);
      // The pen line is thin: a second pass a hair to the right gives it a marker's weight.
      if (i == 0) _text(canvas, notes[i], style, 20.7 + dx, ys[i] + .3, 0);
    }
  }

  void _button(Canvas canvas, double t, SketchCoffeeLayout l) {
    var scale = 1.0, alpha = 1.0;
    if (t < 5) {
      scale = 1 - .8 * _S.easeIn(_S.span(t, _S.exitAt, .22));
      alpha = 1 - _S.span(t, _S.exitAt + .22, .13);
    } else {
      alpha = _S.span(t, _S.buttonInAt, .08);
      scale = .2 + .8 * _S.backOut(_S.span(t, _S.buttonInAt + .08, .3), 2.2);
    }
    if (alpha <= .001 || scale <= .001) return;
    final c = l.button;
    canvas.drawCircle(
      c,
      24 * scale,
      _fill..color = ink.withValues(alpha: alpha),
    );
    final chevron = _S.clamp01((scale - .6) / .4);
    if (chevron > 0) {
      _chevronPath
        ..reset()
        ..moveTo(c.dx - 4 * scale, c.dy - 9 * scale)
        ..lineTo(c.dx + 5 * scale, c.dy)
        ..lineTo(c.dx - 4 * scale, c.dy + 9 * scale);
      canvas.drawPath(
        _chevronPath,
        _chevron..color = ground.withValues(alpha: alpha * chevron),
      );
    }
  }

  void _loader(Canvas canvas, double t, int variant, SketchCoffeeLayout l) {
    if (t < _S.cupInAt || t >= _S.cupOutAt + .32) return;
    final c = l.cupCentre;
    final grow = _S.backOut(_S.span(t, _S.cupInAt, .4), 2.0);
    final shrink = 1 - _S.backIn(_S.span(t, _S.cupOutAt, .3), 2.2);
    final scale = math.max(0.0, grow * shrink);

    final pctAlpha =
        _S.span(t, _S.cupInAt + .15, .25) * (1 - _S.span(t, _S.cupOutAt, .25));
    if (pctAlpha > 0) {
      // The alpha in 1/50 steps keeps the text cache small.
      final key = (pctAlpha * 50).round();
      final style = _pctStyles[key] ??= TextStyle(
        fontFamily: SketchCoffeeFonts.pen,
        fontSize: 40,
        letterSpacing: 2,
        color: ink.withValues(alpha: key / 50),
      );
      final label = '${_S.percent(t).floor()}%';
      _text(canvas, label, style, c.dx, c.dy + 96, .5);
      _text(canvas, label, style, c.dx + .8, c.dy + 96.3, .5);
    }
    if (scale <= .001) return;

    const r = _A.cupRadius;
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(scale)
      ..drawOval(
        const Rect.fromLTWH(-r - 2, -r + 6, 2 * r, 2 * r),
        _fill..color = shadow,
      )
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(r - 4, -2, 22, 13),
          const Radius.circular(5),
        ),
        _fill,
      )
      ..drawOval(
        const Rect.fromLTWH(-r, -r, 2 * r, 2 * r),
        _fill..color = ground,
      )
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(r - 2, -6, 20, 12),
          const Radius.circular(5),
        ),
        _fill,
      );
    _ink(canvas, _A.topInk[variant]);

    final theta = math.pi + _S.omega * _S.stirTravel(t);
    final swirlAlpha = _S.stirSpeed(t);
    if (swirlAlpha > .01) {
      canvas
        ..save()
        ..rotate(theta);
      for (final item in _A.swirlInk[variant]) {
        final line = item.line;
        if (line != null)
          canvas.drawPath(
            line,
            _fill..color = ink.withValues(alpha: swirlAlpha),
          );
      }
      canvas.restore();
    }
    canvas.restore();

    final enter = 1 - _S.easeOut(_S.span(t, _S.handInAt, .6));
    final leave = _S.easeIn(_S.span(t, _S.handOutAt, .45));
    final away = _A.armAway * (enter + leave);
    if (enter + leave >= 1) return;
    const dir = _A.armDirection;
    final tipRel = Offset(
      _A.stirRadius * math.cos(theta),
      _A.stirRadius * math.sin(theta),
    );
    final tip = Offset(
      c.dx + tipRel.dx + dir.dx * away,
      c.dy + tipRel.dy + dir.dy * away,
    );
    final pinch = Offset(
      c.dx + _A.pinchRest.dx + .35 * tipRel.dx + dir.dx * away,
      c.dy + _A.pinchRest.dy + .35 * tipRel.dy + dir.dy * away,
    );
    final shoulder = Offset(
      c.dx + _A.pinchRest.dx + dir.dx * 420,
      c.dy + _A.pinchRest.dy + dir.dy * 420,
    );
    final restAngle = math.atan2(dir.dy, dir.dx);
    final nowAngle = math.atan2(shoulder.dy - pinch.dy, shoulder.dx - pinch.dx);
    final handTurn = (nowAngle - restAngle) * (1 - enter - leave);
    canvas
      ..save()
      ..translate(pinch.dx, pinch.dy)
      ..rotate(handTurn);
    _ink(canvas, _A.handInk[variant]);
    canvas.restore();

    canvas.drawPath(_spoon.build(tip, pinch, variant), _fill..color = ink);
    final angle = math.atan2(pinch.dy - tip.dy, pinch.dx - tip.dx);
    canvas
      ..save()
      ..translate(tip.dx, tip.dy)
      ..rotate(angle)
      ..drawOval(const Rect.fromLTWH(-5.5, -4.2, 11, 8.4), _fill)
      ..restore()
      ..save()
      ..translate(pinch.dx, pinch.dy)
      ..rotate(handTurn);
    _ink(canvas, _A.thumbInk[variant]);
    canvas.restore();
  }
}
