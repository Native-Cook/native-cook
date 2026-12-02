import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _card = 0xf6f6f8;
const _secondary = 0x8e8e93;
const _pill = 0xeeeeef;
const _decimals = 0xbebec0;
const _link = 0x6d6d72;

/// What the painter needs besides the frame: presses and the Reduce Motion fade.
class WfdLook {
  final frame = WfdFrame();
  double bannerPress = 0;
  double cardPress = 0;
  double opacity = 1;
}

/// The whole wallet on Swift's 1206 px reference sheet: backdrop
/// (`WalletFirstDepositBackdrop`), labels and odometers (`WalletFirstDepositText`) and
/// the debit card (`WalletFirstDepositDebitCard`), in that order.
class WfdPainter extends CustomPainter {
  WfdPainter(this.look, {required Listenable repaint})
    : super(repaint: repaint);

  final WfdLook look;

  final _fill = Paint()..isAntiAlias = true;
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _shadow = Paint();
  final _dash = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _dashButt = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt;
  final _path = Path();
  final _path2 = Path();
  final _dashes = Float32List(4 * 400);
  final _shaders = <Object, Shader>{};
  Object? _fillKey;
  Shader? _fillShader;

  WfdFrame get f => look.frame;

  Shader _cached(Object key, Shader Function() make) =>
      _shaders[key] ??= make();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / WfdMotion.referenceWidth;
    final y0 = -WfdMotion.referenceInset * scale;
    canvas.drawRect(Offset.zero & size, Paint()..color = rgb(0xffffff));
    paintGroup(canvas, Offset.zero & size, look.opacity, () {
      canvas.save();
      canvas.translate(0, y0);
      canvas.scale(scale);
      _header(canvas);
      _banner(canvas);
      _pills(canvas);
      _transactions(canvas);
      _recent(canvas);
      _analytics(canvas);
      _text(canvas, scale);
      _debitCard(canvas);
      canvas.restore();
    });
  }

  // MARK: shapes

  void _rounded(
    Canvas canvas,
    Rect rect,
    double radius,
    int color, [
    double opacity = 1,
  ]) {
    _fill
      ..shader = null
      ..color = rgb(color, opacity);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
      _fill,
    );
  }

  void _circle(
    Canvas canvas,
    Offset c,
    double r,
    int color, [
    double opacity = 1,
  ]) {
    _fill
      ..shader = null
      ..color = rgb(color, opacity);
    canvas.drawCircle(c, r, _fill);
  }

  void _header(Canvas canvas) {
    _circle(canvas, const Offset(1097, 269), 60, _card);
    _path.reset();
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3 - math.pi / 2;
      final x = 1098 + math.cos(a) * 21, y = 267.5 + math.sin(a) * 21;
      i == 0 ? _path.moveTo(x, y) : _path.lineTo(x, y);
    }
    _path.close();
    _stroke
      ..shader = null
      ..strokeWidth = 19
      ..color = rgb(0xc4c4c6);
    canvas.drawPath(_path, _stroke);
    _circle(canvas, const Offset(1098, 267.5), 9.5, _card);
    _orb(canvas, 100, 268, 54.5, 0);
    if (f.dot < 1) {
      final d = 11 * (1 - .5 * f.dot);
      _circle(canvas, const Offset(141.5, 226.5), d / 2, 0xd9474c, 1 - f.dot);
    }
  }

  void _bannerTransform(Canvas canvas) {
    const center = Offset(22.25 + 1159.25 / 2, 745 + 313.8 / 2);
    final s = (1 - .03 * f.banner) * (1 - .03 * look.bannerPress);
    canvas.translate(0, -30 * f.banner);
    canvas.translate(center.dx, center.dy);
    canvas.scale(s);
    canvas.translate(-center.dx, -center.dy);
  }

  void _banner(Canvas canvas) {
    final alpha = 1 - f.banner;
    if (alpha <= .001) return;
    canvas.save();
    _bannerTransform(canvas);
    _rounded(
      canvas,
      const Rect.fromLTWH(22.25, 745, 1159.25, 313.8),
      48,
      _card,
      alpha,
    );
    const track = Rect.fromLTWH(57, 994.5, 1091, 12);
    _rounded(canvas, track, 6, 0xdadadc, alpha);
    final fraction = WfdMotion.lerp(.428, 1, f.fill);
    final fillWidth = track.width * fraction;
    if (_fillKey != f.fill) {
      final fade = math.min(80 * (1 - f.fill), fillWidth);
      final fadeStart = math.max(.01, (fillWidth - fade) / fillWidth);
      _fillKey = f.fill;
      _fillShader = ui.Gradient.linear(
        Offset(track.left, track.center.dy),
        Offset(track.left + fillWidth, track.center.dy),
        [rgb(0x1455ba), rgb(0x1a98e6), rgb(0x1a98e6, 0)],
        [0, fadeStart, 1],
      );
    }
    _fill
      ..shader = _fillShader
      ..color = rgb(0xffffff, alpha);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(track.left, track.top, fillWidth, track.height),
        const Radius.circular(6),
      ),
      _fill,
    );
    _fill.shader = null;
    canvas.restore();
  }

  void _pills(Canvas canvas) {
    for (var i = 0; i < 2; i++) {
      final p = i == 0 ? f.pill0 : f.pill1;
      if (p <= .001) continue;
      final rect = i == 0
          ? const Rect.fromLTWH(46.3, 722.4, 330.9, 127.2)
          : const Rect.fromLTWH(394.2, 722.4, 330.5, 127.2);
      final icon = i == 0
          ? const Offset(125.5, 786.5)
          : const Offset(500.5, 786.5);
      final alpha = math.min(1.0, p * 2);
      paintAbout(canvas, rect.center, scale: .9 + .1 * p, () {
        _rounded(canvas, rect, rect.height / 2, 0x000000, alpha);
        _arrow(icon.dx, icon.dy, 24, i == 0);
        _stroke
          ..shader = null
          ..strokeWidth = 6.2
          ..color = rgb(0xffffff, alpha);
        canvas.drawPath(_path, _stroke);
      });
    }
  }

  void _transactions(Canvas canvas) {
    double rise(double p) => 48 * (1 - p);
    if (f.txHead > .001) {
      _rounded(
        canvas,
        Rect.fromLTWH(984.8, 942.9 + rise(f.txHead), 168.2, 85.1),
        42.55,
        _pill,
        f.txHead,
      );
    }
    if (f.txCard > .001) {
      final dy = rise(f.txCard);
      _rounded(
        canvas,
        Rect.fromLTWH(22.25, 1051.7 + dy, 1159.25, 436.2),
        72,
        _card,
        f.txCard,
      );
      _fill
        ..shader = null
        ..color = rgb(0xe7e7ea, f.txCard);
      canvas.drawRect(Rect.fromLTWH(22.25, 1264.75 + dy, 1159.25, 1.5), _fill);
    }
    if (f.txRow0 > .001) _cafe(canvas, 1160 + rise(f.txRow0), f.txRow0);
    if (f.txRow1 > .001) {
      _orb(canvas, 129.5, 1380 + rise(f.txRow1), 61, 1, f.txRow1);
    }
  }

  void _cafe(Canvas canvas, double cy, double opacity) {
    const cx = 130.0, r = 60.5;
    _circle(canvas, Offset(cx, cy), r, 0x0b7449, opacity);
    _stroke
      ..shader = null
      ..strokeWidth = 3
      ..color = rgb(0xffffff, .9 * opacity);
    canvas.drawCircle(Offset(cx, cy), r * .84, _stroke);
    const hh = r * .42, hw = r * .3;
    final butt = _dashButt
      ..strokeWidth = 7.5
      ..color = rgb(0xffffff, opacity);
    _path
      ..reset()
      ..moveTo(cx - hw, cy - hh * .55)
      ..lineTo(cx - hw, cy + hh)
      ..moveTo(cx + hw, cy - hh * .55)
      ..lineTo(cx + hw, cy + hh)
      ..moveTo(cx - hw, cy + hh * .15)
      ..lineTo(cx + hw, cy + hh * .15);
    canvas.drawPath(_path, butt);
    _path
      ..reset()
      ..moveTo(cx - hw * 1.45, cy - hh * .35)
      ..lineTo(cx, cy - hh * 1.15)
      ..lineTo(cx + hw * 1.45, cy - hh * .35);
    _stroke
      ..strokeWidth = 6
      ..color = rgb(0xffffff, opacity);
    canvas.drawPath(_path, _stroke);
  }

  static const _orbColors = [
    [0x0a0596, 0x2336b5, 0x4196d9, 0x70c4e7, 0xc3ebfc],
    [0x0a63a8, 0x1a82c1, 0x55b9d0, 0x97d6c5, 0xeaf8b4],
    [0x08a606, 0x5e9e78, 0xbb8ddc, 0xdeaedb, 0xf7e5c1],
    [0x7fa012, 0x77b07a, 0x63bbc6, 0x94d7bd, 0xe5fab6],
    [0xb02baf, 0x8c3cb9, 0x3f60c9, 0x759ebe, 0xd8eeb5],
    [0xa70300, 0xc01d0d, 0xf84535, 0xf28c4b, 0xe8ea7e],
  ];

  /// A gradient orb drawn about its centre; [palette] indexes [_orbColors].
  void _orb(
    Canvas canvas,
    double cx,
    double cy,
    double radius,
    int palette, [
    double opacity = 1,
  ]) {
    if (opacity <= .001) return;
    canvas.save();
    canvas.translate(cx, cy);
    final linear = _cached(('orb', palette, radius), () {
      final k = radius * .72;
      return ui.Gradient.linear(
        Offset(-k, k),
        Offset(k, -k),
        [for (final c in _orbColors[palette]) rgb(c)],
        const [0, .22, .5, .72, 1],
      );
    });
    final shade = _cached(('orbShade', radius), () {
      return ui.Gradient.radial(
        Offset(radius * .35, -radius * .35),
        radius * 1.45,
        [rgb(0x0a1040, 0), rgb(0x0a1040, 0), rgb(0x0a1040, .22)],
        const [0, .62, 1],
      );
    });
    _fill
      ..color = rgb(0xffffff, opacity)
      ..shader = linear;
    canvas.drawCircle(Offset.zero, radius, _fill);
    _fill.shader = shade;
    canvas.drawCircle(Offset.zero, radius, _fill);
    _fill.shader = null;
    canvas.restore();
  }

  void _recent(Canvas canvas) {
    double cards(int i) => i == 0 ? f.card0 : (i == 1 ? f.card1 : f.card2);
    for (var i = 0; i < 3; i++) {
      final from = Rect.fromLTWH(22.25 + i * 388.85, 1234.8, 381.6, 414.6);
      final to = Rect.fromLTWH(22.25 + i * 291.3, 1665, 285.3, 307);
      _rounded(
        canvas,
        Rect.lerp(from, to, cards(i))!,
        WfdMotion.lerp(81, 72, cards(i)),
        _card,
      );
    }
    if (f.card3 > .001) {
      _rounded(
        canvas,
        Rect.fromLTWH(896.15 + 150 * (1 - f.card3), 1665, 285.3, 307),
        72,
        _card,
        f.card3,
      );
    }
    if (f.names > .001) {
      _rounded(
        canvas,
        const Rect.fromLTWH(983.3, 1555.3, 169.5, 84.7),
        42.35,
        _pill,
        f.names,
      );
    }

    final iconAlpha = 1 - f.actionsOut;
    if (iconAlpha > .001) {
      final a2 = iconAlpha * iconAlpha;
      const xs = [120.5, 509.1, 898.45];
      for (var i = 0; i < 3; i++) {
        final c = Offset(xs[i], 1335.5);
        paintAbout(canvas, c, scale: .94 + .06 * iconAlpha, () {
          _stroke
            ..strokeWidth = 10
            ..color = rgb(0xffffff, a2);
          if (i == 0) {
            const half = 40.0;
            _stroke.shader = _cached(
              'plusH',
              () => ui.Gradient.linear(
                c - const Offset(half, 0),
                c + const Offset(half, 0),
                [rgb(0x5e9488), rgb(0xd19aef)],
              ),
            );
            canvas.drawLine(
              c - const Offset(half, 0),
              c + const Offset(half, 0),
              _stroke,
            );
            _stroke.shader = _cached(
              'plusV',
              () => ui.Gradient.linear(
                c - const Offset(0, half),
                c + const Offset(0, half),
                [rgb(0xd69cf2), rgb(0x5e8c78)],
              ),
            );
            canvas.drawLine(
              c - const Offset(0, half),
              c + const Offset(0, half),
              _stroke,
            );
          } else {
            final upRight = i == 1;
            _arrow(c.dx, c.dy, 66, !upRight);
            _stroke.shader = _cached(('arrow', i), () {
              final start = upRight
                  ? c + const Offset(-33, 33)
                  : c + const Offset(33, -33);
              final end = upRight
                  ? c + const Offset(33, -33)
                  : c + const Offset(-33, 33);
              return ui.Gradient.linear(
                start,
                end,
                upRight
                    ? [rgb(0x6cc77a), rgb(0x6fd3db)]
                    : [rgb(0x4d82e0), rgb(0xa33cc8)],
              );
            });
            canvas.drawPath(_path, _stroke);
          }
          _stroke.shader = null;
        });
      }
    }

    double pops(int i) => switch (i) {
      0 => f.orb0,
      1 => f.orb1,
      2 => f.orb2,
      _ => f.orb3,
    };
    for (var i = 0; i < 4; i++) {
      if (pops(i) <= .001) continue;
      final c = Offset(164.9 + i * 291.3, 1785.5);
      final alpha = math.min(1.0, pops(i) * 3);
      paintAbout(canvas, c, scale: .6 + .4 * pops(i), () {
        _orb(canvas, c.dx, c.dy, 61, 2 + i, alpha);
        final b = c + const Offset(34, 34);
        _circle(canvas, b, 23, 0xffffff, alpha);
        _badgeGlyph(canvas, i, b, 19, alpha);
      });
    }
  }

  void _badgeGlyph(
    Canvas canvas,
    int index,
    Offset c,
    double size,
    double opacity,
  ) {
    if (index == 3) {
      _rounded(
        canvas,
        Rect.fromLTWH(
          c.dx - size * .42,
          c.dy - size * .3,
          size * .84,
          size * .6,
        ),
        size * .12,
        0x111111,
        opacity,
      );
      _fill.color = rgb(0xffffff, opacity);
      canvas.drawRect(
        Rect.fromLTWH(
          c.dx - size * .42,
          c.dy - size * .12,
          size * .84,
          size * .12,
        ),
        _fill,
      );
      return;
    }
    _path.reset();
    if (index == 0) {
      _path
        ..moveTo(c.dx - size * .35, c.dy - size * .35)
        ..lineTo(c.dx + size * .35, c.dy - size * .35)
        ..lineTo(c.dx - size * .05, c.dy + size * .4)
        ..moveTo(c.dx - size * .2, c.dy + size * .02)
        ..lineTo(c.dx + size * .18, c.dy + size * .02);
    } else if (index == 1) {
      _path
        ..moveTo(c.dx - size * .42, c.dy - size * .35)
        ..lineTo(c.dx - size * .12, c.dy + size * .38)
        ..lineTo(c.dx + size * .18, c.dy - size * .35);
      _circle(
        canvas,
        Offset(c.dx + size * .42, c.dy + size * .3),
        size * .11,
        0x111111,
        opacity,
      );
    } else {
      _path
        ..moveTo(c.dx - size * .3, c.dy + size * .4)
        ..quadraticBezierTo(
          c.dx - size * .35,
          c.dy - size * .4,
          c.dx + size * .35,
          c.dy - size * .38,
        )
        ..quadraticBezierTo(
          c.dx + size * .3,
          c.dy + size * .35,
          c.dx - size * .3,
          c.dy + size * .4,
        );
    }
    _stroke
      ..shader = null
      ..strokeWidth = size * .2
      ..color = rgb(0x111111, opacity);
    canvas.drawPath(_path, _stroke);
  }

  void _analytics(Canvas canvas) {
    final top = WfdMotion.lerp(1823.2, 2147.5, f.reflow2);
    final bottom = top + WfdMotion.lerp(476.8, 427.5, f.plot);
    _rounded(canvas, Rect.fromLTWH(22.25, top, 1159.25, 582.3), 78, _card);
    _rounded(
      canvas,
      Rect.fromLTWH(1007, WfdMotion.lerp(1715.5, 2039.4, f.reflow2), 146, 84),
      42,
      _pill,
    );
    final emptyAlpha = 1 - f.plotA;
    if (emptyAlpha > .001) {
      final topY = top + 294.8;
      final band = Rect.fromLTRB(72, topY, 1128, bottom);
      canvas.save();
      canvas.translate(band.left, band.top);
      canvas.scale(1, band.height);
      _fill
        ..color = rgb(0xffffff, emptyAlpha)
        ..shader = _cached(
          'band',
          () => ui.Gradient.linear(Offset.zero, const Offset(0, 1), [
            rgb(0xe3e3e5),
            rgb(_card),
          ]),
        );
      canvas.drawRect(Rect.fromLTWH(0, 0, band.width, 1), _fill);
      _fill.shader = null;
      canvas.restore();
      // Dashed hairline: 6 on, 4 off, butt caps.
      var n = 0;
      for (var x = 72.0; x < 1128 && n < _dashes.length - 4; x += 10) {
        _dashes[n++] = x;
        _dashes[n++] = topY;
        _dashes[n++] = math.min(x + 6, 1128);
        _dashes[n++] = topY;
      }
      _dashButt
        ..strokeWidth = 2.5
        ..color = rgb(0xcfcfd3, emptyAlpha);
      canvas.drawRawPoints(
        ui.PointMode.lines,
        Float32List.sublistView(_dashes, 0, n),
        _dashButt,
      );
    }
    _chart(canvas, top, bottom);
  }

  static const _linePoints = <double>[
    72,
    2569,
    146,
    2569,
    244,
    2486,
    262,
    2475,
    282,
    2466,
    314,
    2466,
    350,
    2430,
    366,
    2423,
    390,
    2421,
    400,
    2418,
    416,
    2418,
    464,
    2408,
    470,
    2407,
  ];
  static const _forecastPoints = <double>[
    470,
    2434,
    608,
    2433,
    638,
    2420,
    722,
    2422,
    736,
    2411,
    758,
    2403,
    810,
    2399,
    826,
    2395,
    854,
    2384,
    950,
    2383,
    962,
    2375,
    998,
    2355,
    1058,
    2344,
    1070,
    2336,
    1134,
    2330,
  ];
  static const _trendPoints = <double>[
    72,
    2569,
    146,
    2569,
    250,
    2492,
    318,
    2484,
    352,
    2442,
    470,
    2434,
  ];

  void _chartPath(Path path, List<double> pts, double dy, double sy) {
    path.reset();
    for (var i = 0; i < pts.length; i += 2) {
      final x = pts[i], y = 2575 + (pts[i + 1] - 2575) * sy + dy;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
  }

  /// Core Graphics' [6, 4] dash along a polyline, phase carried across corners.
  void _dashed(
    Canvas canvas,
    List<double> pts,
    double dy,
    double sy,
    Paint paint,
  ) {
    var n = 0;
    var phase = 0.0; // distance into the 10-unit pattern
    for (var i = 2; i < pts.length; i += 2) {
      final ax = pts[i - 2], ay = 2575 + (pts[i - 1] - 2575) * sy + dy;
      final bx = pts[i], by = 2575 + (pts[i + 1] - 2575) * sy + dy;
      final len = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
      if (len <= 0) continue;
      var s = 0.0;
      while (s < len && n < _dashes.length - 4) {
        final inPattern = phase % 10;
        if (inPattern < 6) {
          final e = math.min(len, s + 6 - inPattern);
          _dashes[n++] = ax + (bx - ax) * s / len;
          _dashes[n++] = ay + (by - ay) * s / len;
          _dashes[n++] = ax + (bx - ax) * e / len;
          _dashes[n++] = ay + (by - ay) * e / len;
          phase += e - s;
          s = e;
        } else {
          final e = math.min(len, s + 10 - inPattern);
          phase += e - s;
          s = e;
        }
      }
    }
    canvas.drawRawPoints(
      ui.PointMode.lines,
      Float32List.sublistView(_dashes, 0, n),
      paint,
    );
  }

  void _chart(Canvas canvas, double top, double bottom) {
    if (f.line <= .001 && f.forecast <= .001) return;
    final sy = .35 + .65 * f.plot;
    final dy = bottom - 2575;
    if (f.forecast > .001) {
      _chartPath(_path, _forecastPoints, dy, sy);
      _path
        ..lineTo(1134, bottom)
        ..lineTo(470, bottom)
        ..close();
      canvas.save();
      canvas.translate(0, bottom);
      _path2
        ..reset()
        ..addPath(_path, Offset(0, -bottom));
      _fill
        ..color = rgb(0xffffff, f.forecast)
        ..shader = _cached(
          'forecast',
          () => ui.Gradient.linear(const Offset(800, -245), Offset.zero, [
            rgb(0xe5e5e7),
            rgb(_card),
          ]),
        );
      canvas.drawPath(_path2, _fill);
      _fill.shader = null;
      canvas.restore();
      _dash
        ..strokeWidth = 2.5
        ..color = rgb(0xcfcfd3, f.forecast);
      _dashed(canvas, _forecastPoints, dy, sy, _dash);
      _dash.color = rgb(0xcfcfd3, .8 * f.forecast);
      _dashed(canvas, _trendPoints, dy, sy, _dash);
    }
    if (f.line > .001) {
      _chartPath(_path, _linePoints, dy, sy);
      _path2
        ..reset()
        ..addPath(_path, Offset.zero)
        ..lineTo(470, bottom)
        ..lineTo(72, bottom)
        ..close();
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(68, top, 406 * f.line, bottom + 40 - top));
      _fill
        ..shader = null
        ..color = rgb(0xf7dcc8, .95);
      canvas.drawPath(_path2, _fill);
      _stroke
        ..shader = null
        ..strokeWidth = 4.5
        ..color = rgb(0xef8838);
      canvas.drawPath(_path, _stroke);
      canvas.restore();
    }
  }

  /// Swift's `arrow(cx:cy:size:downLeft:)`, written into [_path].
  void _arrow(double cx, double cy, double size, bool downLeft) {
    final h = size / 2;
    _path.reset();
    if (downLeft) {
      _path
        ..moveTo(cx + h, cy - h)
        ..lineTo(cx - h, cy + h)
        ..moveTo(cx - h, cy - h * .15)
        ..lineTo(cx - h, cy + h)
        ..lineTo(cx + h * .15, cy + h);
    } else {
      _path
        ..moveTo(cx - h, cy + h)
        ..lineTo(cx + h, cy - h)
        ..moveTo(cx - h * .15, cy - h)
        ..lineTo(cx + h, cy - h)
        ..lineTo(cx + h, cy + h * .15);
    }
  }

  // MARK: text

  static double _q(double a) => (a.clamp(0.0, 1.0) * 50).round() / 50;

  TextPainter _painter(
    String text,
    double size,
    int color, {
    double alpha = 1,
    bool medium = false,
    double tracking = 0,
  }) {
    return textPainter(
      text,
      typeStyle(
        size * 3,
        rgb(color, _q(alpha)),
        weight: medium ? FontWeight.w500 : FontWeight.w400,
        kerning: tracking * 3,
        family: systemFamily(size),
      ),
    );
  }

  void _label(
    Canvas canvas,
    String text,
    double x,
    double baseline,
    double size, {
    int color = 0x000000,
    double alpha = 1,
    bool medium = false,
    double tracking = 0,
    double anchor = 0,
  }) {
    if (_q(alpha) <= 0) return;
    final p = _painter(
      text,
      size,
      color,
      alpha: alpha,
      medium: medium,
      tracking: tracking,
    );
    paintBaseline(canvas, p, x, baseline, anchor: anchor);
  }

  void _text(Canvas canvas, double scale) {
    _label(canvas, 'Total balance', 45, 474, 13.3, medium: true, tracking: -.2);
    _odometer(canvas, true, f.balance, 50, 635, scale);
    _bannerText(canvas);
    _pillText(canvas, 'Receive', 0);
    _pillText(canvas, 'Send', 1);
    _transactionText(canvas);
    _recentText(canvas);
    _analyticsText(canvas, scale);
  }

  void _bannerText(Canvas canvas) {
    final group = 1 - f.banner;
    if (group <= .001) return;
    canvas.save();
    _bannerTransform(canvas);
    final old = group * (1 - f.copy);
    _label(
      canvas,
      'You’ll be able to set up your debit card once',
      57,
      842,
      12.7,
      medium: true,
      alpha: old,
    );
    final first = _painter(
      'your verification is completed.',
      12.7,
      0x000000,
      alpha: old,
      medium: true,
    );
    if (_q(old) > 0) {
      paintBaseline(canvas, first, 56, 898);
      _label(
        canvas,
        ' This usually',
        56 + first.width,
        898,
        12.7,
        color: _secondary,
        alpha: old,
      );
    }
    _label(
      canvas,
      'takes a few hours. Please wait…',
      55,
      953,
      12.7,
      color: _secondary,
      alpha: old,
    );
    _label(
      canvas,
      'Verified. Your card is ready.',
      57,
      842 + 12 * (1 - f.copy),
      12.7,
      medium: true,
      alpha: group * f.copy,
    );
    canvas.restore();
  }

  void _pillText(Canvas canvas, String value, int index) {
    final p = index == 0 ? f.pill0 : f.pill1;
    if (p <= .001) return;
    final rect = index == 0
        ? const Rect.fromLTWH(46.3, 722.4, 330.9, 127.2)
        : const Rect.fromLTWH(394.2, 722.4, 330.5, 127.2);
    paintAbout(canvas, rect.center, scale: .9 + .1 * p, () {
      _label(
        canvas,
        value,
        index == 0 ? 172 : 546,
        800,
        13.3,
        color: 0xffffff,
        medium: true,
        alpha: math.min(1.0, p * 2),
      );
    });
  }

  void _transactionText(Canvas canvas) {
    final h = f.txHead, dh = 48 * (1 - h);
    _label(
      canvas,
      'Transactions',
      45,
      1002 + dh,
      13.3,
      medium: true,
      tracking: -.2,
      alpha: h,
    );
    _label(
      canvas,
      'See all',
      1015,
      1000 + dh,
      13.3,
      medium: true,
      color: _link,
      alpha: h,
    );
    final r0 = f.txRow0, d0 = 48 * (1 - r0);
    _label(
      canvas,
      'Hearth Coffee',
      237,
      1150 + d0,
      16.4,
      medium: true,
      alpha: r0,
    );
    _label(
      canvas,
      'Purchase. Yesterday 8:10 am',
      239,
      1207 + d0,
      13.3,
      color: _secondary,
      tracking: -.35,
      alpha: r0,
    );
    _label(
      canvas,
      r'$4.85',
      1132,
      1180 + d0,
      17.4,
      medium: true,
      tracking: -1.2,
      alpha: r0,
      anchor: 1,
    );
    final r1 = f.txRow1, d1 = 48 * (1 - r1);
    _label(canvas, 'Dieter E.', 239, 1369 + d1, 16.4, medium: true, alpha: r1);
    _label(
      canvas,
      'Received. 12 Nov 9:20 am',
      239,
      1427 + d1,
      13.3,
      color: _secondary,
      tracking: -.35,
      alpha: r1,
    );
    final g = _q(f.green);
    final green =
        ((31 * g).round() << 16) | ((159 * g).round() << 8) | (59 * g).round();
    _label(
      canvas,
      r'+ $109.25',
      1132,
      1400 + d1,
      17.4,
      medium: true,
      tracking: -1.2,
      color: green,
      alpha: r1,
      anchor: 1,
    );
  }

  void _recentText(Canvas canvas) {
    _label(
      canvas,
      'Recent payees',
      WfdMotion.lerp(51, 46, f.reflow),
      WfdMotion.lerp(1173, 1615, f.reflow),
      13.3,
      medium: true,
      tracking: -.2,
    );
    final a = 1 - f.actionsOut, da = -10 * f.actionsOut;
    const actions = [
      ('Invite friends', 'Share the app', 78.75),
      ('Send money', 'Start transfer', 467.6),
      ('Receive funds', 'Share details', 856.45),
    ];
    for (final (title, subtitle, x) in actions) {
      _label(
        canvas,
        title,
        x,
        1519 + da,
        13.3,
        medium: true,
        tracking: -.2,
        alpha: a,
      );
      _label(canvas, subtitle, x, 1573 + da, 13.3, color: _secondary, alpha: a);
    }
    final n = f.names, dn = 18 * (1 - n);
    const names = ['Konstantin', 'Vasya', 'Aleksa', 'Joshua'];
    for (var i = 0; i < 4; i++) {
      _label(
        canvas,
        names[i],
        164.9 + i * 291.3,
        1901 + dn,
        13.3,
        medium: true,
        tracking: -.2,
        alpha: n,
        anchor: .5,
      );
    }
    _label(
      canvas,
      'See all',
      1014,
      1612 + dn,
      13.3,
      medium: true,
      color: _link,
      alpha: n,
    );
  }

  void _analyticsText(Canvas canvas, double scale) {
    final cardTop = WfdMotion.lerp(1823.2, 2147.5, f.reflow2);
    final spentY = cardTop + WfdMotion.lerp(88.8, 87.5, f.plot);
    final valueY = cardTop + WfdMotion.lerp(164.8, 156.5, f.plot);
    final labelY = cardTop + WfdMotion.lerp(256.8, 157.5, f.plot);
    _label(
      canvas,
      'Analytics',
      45,
      WfdMotion.lerp(1773, 2097, f.reflow2),
      13.3,
      medium: true,
      tracking: -.2,
    );
    _label(
      canvas,
      'More',
      1038,
      WfdMotion.lerp(1771, 2096, f.reflow2),
      13.3,
      medium: true,
      color: _link,
    );
    _label(
      canvas,
      'Spent this week',
      WfdMotion.lerp(76, 69, f.plot),
      spentY,
      13.8,
      color: _secondary,
    );
    _odometer(
      canvas,
      false,
      f.spentValue,
      WfdMotion.lerp(74, 68, f.plot),
      valueY,
      scale,
    );
    _label(
      canvas,
      r'$312',
      1123,
      labelY - 16 * f.label,
      13.1,
      color: 0x9c9ca0,
      tracking: -1.2,
      alpha: 1 - f.label,
      anchor: 1,
    );
    _label(
      canvas,
      r'$1,92k',
      1128,
      labelY + 16 * (1 - f.label),
      10.5,
      color: 0x9c9ca0,
      tracking: -.4,
      alpha: f.label,
      anchor: 1,
    );
    const axis = <double>[81.0, 251, 425.5, 599, 774.5, 947.5, 1120];
    final base = cardTop + WfdMotion.lerp(519.8, 470.5, f.plot);
    for (var i = 0; i < 7; i++) {
      _label(
        canvas,
        '${i + 1}',
        axis[i],
        base,
        11.8,
        color: 0xc5c5c9,
        anchor: .5,
      );
    }
  }

  // Odometer slots: (character, end digit, cycles, enters, grey).
  static const _balanceSlots = <(String?, int, int, bool, bool)>[
    (r'$', 0, 0, false, false),
    (null, 6, 0, true, false),
    (',', 0, 0, true, false),
    (null, 7, 0, true, false),
    (null, 9, 0, true, false),
    (null, 0, 1, false, false),
    ('.', 0, 0, false, true),
    (null, 2, 1, false, true),
    (null, 2, 1, false, true),
  ];
  static const _spentSlots = <(String?, int, int, bool, bool)>[
    (r'$', 0, 0, false, false),
    (null, 9, 0, true, false),
    (null, 8, 0, true, false),
    (null, 3, 0, false, false),
  ];
  static const _digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

  /// `WalletFirstDepositOdometer`: two visible glyphs per reel, widths blended by the roll.
  void _odometer(
    Canvas canvas,
    bool balance,
    double progress,
    double x0,
    double baseline,
    double scale,
  ) {
    final size = balance ? 49.0 : 19.4;
    final tracking = balance ? -3.4 : -1.2;
    final slots = balance ? _balanceSlots : _spentSlots;
    // Swift: lineHeight = ceil(size * pointScale * 1.2) points, here in sheet units.
    final lineHeight = (size * scale * 3 * 1.2).ceilToDouble() / scale;
    final sizeRef = size * 3;
    final top = baseline - .953 * sizeRef;
    final span = balance ? 1.0 : .8;
    final count = slots.length;
    final duration = 1 - (count - 1) * .03 / span;
    var x = x0;
    for (var index = 0; index < count; index++) {
      final (character, end, cycles, enters, grey) = slots[index];
      final q = WfdMotion.clamp(
        (progress - (count - 1 - index) * .03 / span) / duration,
      );
      final presence = enters
          ? 1 + 2.2 * math.pow(q - 1, 3) + 1.2 * math.pow(q - 1, 2)
          : 1.0;
      final alpha = enters ? math.min(1.0, q * 1.6) : 1.0;
      final color = grey ? _decimals : 0x000000;
      double advance(String s) =>
          _painter(s, size, color, medium: true, tracking: tracking).width;
      double width;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(x, top, sizeRef, lineHeight));
      if (character != null) {
        _reelGlyph(
          canvas,
          character,
          x,
          baseline,
          size,
          color,
          alpha,
          tracking,
        );
        width = advance(character);
      } else {
        final value = (end + 10 * cycles) * WfdMotion.out(q);
        final number = value % 10;
        final low = number.floor();
        final fraction = number - low;
        final a = _digits[low], b = _digits[(low + 1) % 10];
        _reelGlyph(
          canvas,
          a,
          x,
          baseline - fraction * lineHeight,
          size,
          color,
          alpha,
          tracking,
        );
        _reelGlyph(
          canvas,
          b,
          x,
          baseline + (1 - fraction) * lineHeight,
          size,
          color,
          alpha,
          tracking,
        );
        width = advance(a) * (1 - fraction) + advance(b) * fraction;
      }
      canvas.restore();
      x += width * presence;
    }
  }

  void _reelGlyph(
    Canvas canvas,
    String s,
    double x,
    double baseline,
    double size,
    int color,
    double alpha,
    double tracking,
  ) {
    if (_q(alpha) <= 0) return;
    paintBaseline(
      canvas,
      _painter(s, size, color, alpha: alpha, medium: true, tracking: tracking),
      x,
      baseline,
    );
  }

  // MARK: debit card

  static const _cardStops = <(int, double)>[
    (0x2062d8, 0),
    (0x134bca, .09),
    (0x155dd3, .22),
    (0x1174e2, .38),
    (0x0c8cf2, .54),
    (0x0c9fff, .7),
    (0x09b5f9, .79),
    (0x11e4fe, .87),
    (0x12fdfe, .92),
    (0x2ff5ec, 1),
  ];

  void _debitCard(Canvas canvas) {
    const w = 232.0, h = 147.0;
    final flight = f.flight;
    final inv = 1 - flight;
    var x =
        inv * inv * 1005.5 + 2 * flight * inv * 960 + flight * flight * 595.5;
    var y = inv * inv * 882 + 2 * flight * inv * 190 + flight * flight * 268.5;
    var s =
        WfdMotion.lerp(1, .752, flight) *
        (1 + .08 * f.lift) *
        (1 - f.cardSqueeze);
    s *= 1 - .03 * look.cardPress * WfdMotion.clamp(flight);
    if (flight < .05 && look.bannerPress > 0) {
      final p = 1 - .03 * look.bannerPress;
      x = 601.875 + (x - 601.875) * p;
      y = 901.9 + (y - 901.9) * p;
      s *= p;
    }
    final fly = WfdMotion.clamp(flight);
    final ambientBlur = WfdMotion.lerp(WfdMotion.lerp(9, 4, fly), 20, f.lift);
    final ambientAlpha = WfdMotion.lerp(
      WfdMotion.lerp(.42, .2, fly),
      .26,
      f.lift,
    );
    final ambientY = WfdMotion.lerp(WfdMotion.lerp(13, 5, fly), 34, f.lift);
    final contactAlpha = WfdMotion.lerp(
      WfdMotion.lerp(.22, .16, fly),
      0,
      f.lift,
    );

    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(f.tilt * math.pi / 180);
    canvas.scale(s);
    canvas.translate(-w / 2, -h / 2);
    const corner = Radius.circular(18);

    _shadow
      ..color = rgb(0x2a4466, ambientAlpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, ambientBlur);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(w * .06, ambientY + h * .06, w * .88, h * .9),
        corner,
      ),
      _shadow,
    );
    if (contactAlpha > .001) {
      _shadow
        ..color = rgb(0x1a2a40, contactAlpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          Rect.fromLTWH(w * .02, 2, w * .96, h),
          corner,
        ),
        _shadow,
      );
    }

    const body = Rect.fromLTWH(0, 0, w, h);
    final shape = RSuperellipse.fromRectAndRadius(body, corner);
    canvas.save();
    canvas.clipRSuperellipse(shape);
    _fill
      ..color = rgb(0xffffff)
      ..shader = _cached(
        'cardBody',
        () => ui.Gradient.linear(
          Offset.zero,
          const Offset(0, h),
          [for (final s in _cardStops) rgb(s.$1)],
          [for (final s in _cardStops) s.$2],
        ),
      );
    canvas.drawRect(body, _fill);
    _fill.shader = _cached(
      'cardGlow',
      () => ui.Gradient.radial(const Offset(w * .55, h * 1.05), w * .75, [
        rgb(0x7ff6ff, .35),
        rgb(0x7ff6ff, 0),
      ]),
    );
    canvas.drawRect(body, _fill);
    _fill.shader = _cached(
      'cardTop',
      () => ui.Gradient.linear(Offset.zero, const Offset(0, 3), [
        rgb(0xffffff, .28),
        rgb(0xffffff, 0),
      ]),
    );
    canvas.drawRect(const Rect.fromLTWH(0, 0, w, 3), _fill);
    if (f.sheen > 0 && f.sheen < 1) {
      final sx = WfdMotion.lerp(-.6, 1.6, WfdMotion.inOut(f.sheen)) * w;
      canvas.save();
      canvas.translate(sx, 0);
      _fill.shader = _cached(
        'sheen',
        () => ui.Gradient.linear(
          const Offset(-.22 * w, 0),
          const Offset(.22 * w, .35 * h),
          [rgb(0xffffff, 0), rgb(0xffffff, .55), rgb(0xffffff, 0)],
          const [0, .5, 1],
        ),
      );
      canvas.drawRect(body.shift(Offset(-sx, 0)), _fill);
      canvas.restore();
    }
    _fill.shader = null;
    canvas.restore();

    // The chip-less face: a white asterisk and the two-square network mark.
    _stroke
      ..shader = null
      ..strokeWidth = 6
      ..color = rgb(0xffffff);
    for (var i = 0; i < 3; i++) {
      final a = i * math.pi / 3 + math.pi / 2;
      final dx = math.cos(a) * 11.5, dy = math.sin(a) * 11.5;
      canvas.drawLine(
        Offset(32 - dx, 33 - dy),
        Offset(32 + dx, 33 + dy),
        _stroke,
      );
    }
    const mx = 192.0, my = 28.0;
    _rounded(
      canvas,
      const Rect.fromLTWH(mx - 19, my - 13.5, 38, 27),
      8,
      0xffffff,
      .95,
    );
    _rounded(
      canvas,
      const Rect.fromLTWH(mx - 16.5, my - 10.5, 21, 21),
      6,
      0xf23b2e,
    );
    _rounded(
      canvas,
      const Rect.fromLTWH(mx - 4.5, my - 10.5, 21, 21),
      6,
      0xffa41c,
      .9,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WfdPainter oldDelegate) =>
      oldDelegate.look != look;
}
