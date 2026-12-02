import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// The little people, drawn in code (Swift's GuestCountFiguresArt). Each figure stands with its feet on (0, 0),
/// x centred, up is negative y, in points. Every part is a rounded rectangle or an ellipse filled with a left-lit
/// gradient (14 % lighter on the left, 22 % darker on the right).
abstract final class GuestCountFiguresArt {
  static const _adult = _Body(118, 17, 19, -92, -56, 24, 7, 10, 13, 5, 6, 3);
  static const _child = _Body(76, 15.5, 16.5, -58, -33, 19, 6, 8, 11, 4, 5, 0);

  static const looks = [
    _Look(
      false,
      1.0,
      0xC68A62,
      0x3A2A22,
      _Hair.beanie,
      0xF1ECE2,
      0xC68A62,
      0x8C8648,
      0x5A3B28,
      hat: 0x2FB5A8,
      extra: _Extra.bag,
      extraColor: 0x6B4A33,
    ),
    _Look(
      false,
      1.04,
      0xE2B48E,
      0x6B4428,
      _Hair.short,
      0x9FC0DE,
      0x9FC0DE,
      0xC49A5A,
      0x2B2B2B,
      outer: _Outer.vest,
      outerColor: 0x263447,
      extra: _Extra.lanyard,
      extraColor: 0x3A6FD8,
    ),
    _Look(
      false,
      0.97,
      0x8D5A3C,
      0x1F1A1A,
      _Hair.bun,
      0xEDE6DA,
      0xD9A33A,
      0x3C3F48,
      0x1E1E1E,
      outer: _Outer.coat,
      outerColor: 0xD9A33A,
    ),
    _Look(
      false,
      1.0,
      0xF0C9A8,
      0xA2512E,
      _Hair.long,
      0xB9A3D6,
      0xB9A3D6,
      0x4B6A93,
      0xECE8E1,
    ),
    _Look(
      true,
      1.0,
      0x7A4B32,
      0x2A1E1A,
      _Hair.puffs,
      0xF08CA6,
      0x7A4B32,
      0xF08CA6,
      0xF2C94C,
      shorts: true,
      extra: _Extra.ring,
      extraColor: 0x6FD3C2,
    ),
    _Look(
      true,
      0.9,
      0xD9A07A,
      0x3B2A20,
      _Hair.short,
      0xE8873A,
      0xE8873A,
      0x5B4A8C,
      0x2B2B2B,
      extra: _Extra.dots,
      extraColor: 0xF7C58F,
    ),
    _Look(
      true,
      0.95,
      0xF2CBAA,
      0xE3B04B,
      _Hair.short,
      0xD9534F,
      0xD9534F,
      0x2E3A59,
      0x3D7DD8,
      shorts: true,
    ),
  ];

  static double scaleOf(int i) => looks[i].scale;

  static final _pictures = List<ui.Picture?>.filled(7, null);

  /// Figure [i], recorded once.
  static ui.Picture figure(int i) => _pictures[i] ??= _record(looks[i]);

  static Color color(int v, [double a = 1]) =>
      Color((v & 0xFFFFFF) | ((a.clamp(0.0, 1.0) * 255).round() << 24));

  static Color _lighten(int v, double k) {
    final c = color(v);
    return Color.from(
      alpha: 1,
      red: c.r + (1 - c.r) * k,
      green: c.g + (1 - c.g) * k,
      blue: c.b + (1 - c.b) * k,
    );
  }

  static Color _darken(int v, double k) {
    final c = color(v);
    return Color.from(
      alpha: 1,
      red: c.r * (1 - k),
      green: c.g * (1 - k),
      blue: c.b * (1 - k),
    );
  }

  static int _darkenHex(int v, double k) {
    final r = (((v >> 16) & 255) / 255 * (1 - k) * 255).round();
    final g = (((v >> 8) & 255) / 255 * (1 - k) * 255).round();
    final b = ((v & 255) / 255 * (1 - k) * 255).round();
    return (r << 16) | (g << 8) | b;
  }

  static final _paint = Paint();
  static final _pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static Paint _shade(int v, Rect r) => _paint
    ..shader = ui.Gradient.linear(
      Offset(r.left, r.center.dy),
      Offset(r.right, r.center.dy),
      [_lighten(v, .14), color(v), _darken(v, .22)],
      const [0, .45, 1],
    );

  static void _rr(
    Canvas c,
    double x,
    double y,
    double w,
    double h,
    double r,
    int v,
  ) {
    final rect = Rect.fromLTWH(x, y, w, h);
    var radius = r < w / 2 ? r : w / 2;
    if (radius > h / 2) radius = h / 2;
    c.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      _shade(v, rect),
    );
  }

  static void _el(Canvas c, double x, double y, double w, double h, int v) {
    final rect = Rect.fromLTWH(x, y, w, h);
    c.drawOval(rect, _shade(v, rect));
  }

  static void _line(
    Canvas c,
    double x0,
    double y0,
    double x1,
    double y1,
    double w,
    int v,
  ) {
    c.drawLine(
      Offset(x0, y0),
      Offset(x1, y1),
      _pen
        ..color = color(v)
        ..strokeWidth = w,
    );
  }

  static ui.Picture _record(_Look look) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final b = look.kid ? _child : _adult;
    final headTop = -b.h + b.headDrop;
    final headCY = headTop + b.headH / 2;

    // Hair behind the head.
    switch (look.hairKind) {
      case _Hair.long:
        _rr(
          c,
          -b.headW / 2 - 1.5,
          headTop - 1,
          b.headW + 3,
          b.headH + 12,
          9,
          look.hair,
        );
      case _Hair.bun:
        _el(c, -5.5, headTop - 7.5, 11, 10, look.hair);
      case _Hair.puffs:
        _el(c, -b.headW / 2 - 5, headTop + 1, 10, 10, look.hair);
        _el(c, b.headW / 2 - 5, headTop + 1, 10, 10, look.hair);
      default:
        break;
    }

    // Legs and shoes.
    final legTop = b.torsoBot - 4;
    for (final s in const [-1.0, 1.0]) {
      final lx = s * (b.legW / 2 + .5);
      if (look.shorts) {
        final lw = b.legW * .78;
        _rr(
          c,
          lx - lw / 2,
          legTop,
          lw,
          -legTop - b.shoeH + 1.5,
          lw / 2,
          look.skin,
        );
        _rr(
          c,
          lx - b.legW / 2 - .5,
          legTop,
          b.legW + 1,
          -legTop * .36,
          3,
          look.bottom,
        );
      } else {
        _rr(
          c,
          lx - b.legW / 2,
          legTop,
          b.legW,
          -legTop - b.shoeH + 1.5,
          b.legW * .4,
          look.bottom,
        );
      }
      _rr(
        c,
        lx - b.shoeW / 2 + s * 1,
        -b.shoeH,
        b.shoeW,
        b.shoeH,
        b.shoeH / 2,
        look.shoes,
      );
    }
    // Hips.
    _rr(c, -b.torsoW / 2 + 1, b.torsoBot - 6, b.torsoW - 2, 10, 4, look.bottom);

    // Arms, then hands.
    final sleeve = look.outer == _Outer.coat ? look.outerColor : look.sleeve;
    for (final s in const [-1.0, 1.0]) {
      final ax = s * (b.torsoW / 2 + b.armW / 2 - 1.5);
      _rr(
        c,
        ax - b.armW / 2,
        b.torsoTop + 1,
        b.armW,
        b.torsoBot - b.torsoTop + 1,
        b.armW / 2,
        sleeve,
      );
      final hr = b.armW * .55;
      _el(c, ax - hr, b.torsoBot + 3 - hr, 2 * hr, 2 * hr, look.skin);
    }

    // Neck and torso.
    final neckTop = headCY + b.headH * .3;
    _rr(
      c,
      -b.neckW / 2,
      neckTop,
      b.neckW,
      b.torsoTop + 3 - neckTop,
      1,
      look.skin,
    );
    _rr(
      c,
      -b.torsoW / 2,
      b.torsoTop,
      b.torsoW,
      b.torsoBot - b.torsoTop + 2,
      b.torsoW * .3,
      look.top,
    );

    switch (look.outer) {
      case _Outer.coat:
        _rr(
          c,
          -b.torsoW / 2 - 1,
          b.torsoTop,
          b.torsoW + 2,
          b.torsoBot - b.torsoTop + 22,
          7,
          look.outerColor,
        );
        _line(c, .5, b.torsoTop + 5, .5, b.torsoBot + 20, .9, 0xA8761F);
        _rr(c, -3.5, b.torsoTop - .5, 7, 5, 2.5, look.top);
      case _Outer.vest:
        final hw = b.torsoW / 2 - 2;
        _rr(
          c,
          -b.torsoW / 2 - .5,
          b.torsoTop + 1,
          hw,
          b.torsoBot - b.torsoTop,
          5,
          look.outerColor,
        );
        _rr(
          c,
          b.torsoW / 2 + .5 - hw,
          b.torsoTop + 1,
          hw,
          b.torsoBot - b.torsoTop,
          5,
          look.outerColor,
        );
        for (final y in [b.torsoTop + 13, b.torsoTop + 23]) {
          _line(c, -b.torsoW / 2 + 1, y, -2.5, y, .8, 0x18212E);
          _line(c, 2.5, y, b.torsoW / 2 - 1, y, .8, 0x18212E);
        }
      case _Outer.none:
        break;
    }

    switch (look.extra) {
      case _Extra.bag:
        _line(
          c,
          -b.torsoW / 2 + 2,
          b.torsoTop + 2,
          b.torsoW / 2 + 2,
          b.torsoBot - 6,
          2,
          look.extraColor,
        );
        _rr(c, b.torsoW / 2 - 2, b.torsoBot - 9, 9, 8, 2, look.extraColor);
      case _Extra.lanyard:
        _line(c, -3, b.torsoTop + 1, 0, b.torsoTop + 13, .9, look.extraColor);
        _line(c, 3, b.torsoTop + 1, 0, b.torsoTop + 13, .9, look.extraColor);
        _rr(c, -3, b.torsoTop + 13, 6, 8, 1, 0xF7F5F0);
      case _Extra.dots:
        for (final (dx, dy) in const [
          (-5.0, 6.0),
          (3.5, 10.0),
          (-2.0, 16.0),
          (5.0, 19.0),
          (-6.0, 21.0),
        ]) {
          _el(c, dx - 1.3, b.torsoTop + dy - 1.3, 2.6, 2.6, look.extraColor);
        }
      case _Extra.ring:
        final y = b.torsoBot - 6;
        _el(c, -17, y - 7, 34, 14, look.extraColor);
        _el(c, -10.5, y - 4, 21, 6, 0x3FA595);
        _el(c, -17, y - 1, 34, 8, look.extraColor);
        for (final dx in const [-11.0, 0.0, 11.0]) {
          _rr(c, dx - 1.3, y, 2.6, 6, 1.3, 0xF7FFFD);
        }
        _el(c, 12.5, y - 13, 9, 10, look.extraColor);
        _el(c, 17.8, y - 10, 1.8, 1.8, 0x1E3B36);
      case _Extra.none:
        break;
    }

    // Head, face, hair in front.
    _el(c, -b.headW / 2, headTop, b.headW, b.headH, look.skin);
    final eyeY = headCY + 1.5;
    final eye = Paint()..color = color(0x2A1E1A, .75);
    c.drawOval(Rect.fromLTWH(-3.6 - .8, eyeY - .8, 1.6, 1.6), eye);
    c.drawOval(Rect.fromLTWH(3.0 - .8, eyeY - .8, 1.6, 1.6), eye);

    switch (look.hairKind) {
      case _Hair.beanie:
        _rr(c, -b.headW / 2 - .5, headTop + 5, 3.5, 8, 1.5, look.hair);
        _rr(c, b.headW / 2 - 3, headTop + 5, 3.5, 8, 1.5, look.hair);
        _rr(c, -b.headW / 2 - 1, headTop - 3, b.headW + 2, 11, 7, look.hat);
        _rr(
          c,
          -b.headW / 2 - 1.5,
          headTop + 5,
          b.headW + 3,
          4,
          2,
          _darkenHex(look.hat, .18),
        );
      default:
        _el(
          c,
          -b.headW / 2 - .5,
          headTop - 1.5,
          b.headW + 1,
          b.headH * .46,
          look.hair,
        );
        _rr(
          c,
          -b.headW / 2 - .5,
          headTop + 2,
          3,
          b.headH * .38,
          1.5,
          look.hair,
        );
        _rr(
          c,
          b.headW / 2 - 2.5,
          headTop + 2,
          3,
          b.headH * .38,
          1.5,
          look.hair,
        );
    }
    _paint.shader = null;
    return recorder.endRecording();
  }

  /// The soft shadow blob, a radial gradient on a unit circle; draw it scaled, faded with the paint's alpha.
  static final shadowShader = ui.Gradient.radial(
    Offset.zero,
    1,
    [color(0x2A2420), color(0x2A2420, .45), color(0x2A2420, 0)],
    const [0, .5, 1],
  );
}

class _Body {
  const _Body(
    this.h,
    this.headW,
    this.headH,
    this.torsoTop,
    this.torsoBot,
    this.torsoW,
    this.armW,
    this.legW,
    this.shoeW,
    this.shoeH,
    this.neckW,
    this.headDrop,
  );
  final double h,
      headW,
      headH,
      torsoTop,
      torsoBot,
      torsoW,
      armW,
      legW,
      shoeW,
      shoeH,
      neckW,
      headDrop;
}

enum _Hair { beanie, short, bun, long, puffs }

enum _Outer { none, vest, coat }

enum _Extra { none, bag, lanyard, ring, dots }

class _Look {
  const _Look(
    this.kid,
    this.scale,
    this.skin,
    this.hair,
    this.hairKind,
    this.top,
    this.sleeve,
    this.bottom,
    this.shoes, {
    this.hat = 0,
    this.outer = _Outer.none,
    this.outerColor = 0,
    this.shorts = false,
    this.extra = _Extra.none,
    this.extraColor = 0,
  });
  final bool kid, shorts;
  final double scale;
  final int skin, hair, hat, top, sleeve, outerColor, bottom, shoes, extraColor;
  final _Hair hairKind;
  final _Outer outer;
  final _Extra extra;
}
