import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _T = CadTheme;
typedef _M = CadMotion;

/// The text styles of the Swift resources: Manrope face and size per role.
enum CadFont {
  title('Bold', 34),
  room('Medium', 25),
  pm('Medium', 30),
  value('Bold', 70),
  stat('SemiBold', 34),
  unit('Regular', 34),
  cap('SemiBold', 27),
  label('Bold', 25),
  sub('Medium', 24),
  badge('Bold', 20);

  const CadFont(this.face, this.size);
  final String face;
  final double size;
}

/// The dust motes: radius, angle, spin factor, wobble amplitude, frequency, phase, size, alpha.
class _Dust {
  _Dust() {
    double hash(int i, double k) {
      final h = math.sin((i + 1) * 12.9898 + k * 78.233) * 43758.5453;
      return h - h.floorToDouble();
    }

    for (var i = 0; i < _T.dust; i++) {
      final radius = math.sqrt(hash(i, 1)) * (_T.disk - 14);
      r[i] = radius;
      th[i] = hash(i, 2) * _M.tau;
      k[i] = radius < _T.disk * .55 ? 2 : 1;
      wa[i] = 4 + 10 * hash(i, 3);
      wf[i] = 1 + (hash(i, 4) * 3).floorToDouble();
      wp[i] = hash(i, 5) * _M.tau;
      size[i] = 4 + 6 * hash(i, 6) * hash(i, 6);
      a[i] = .3 + .55 * hash(i, 7);
    }
  }

  final r = Float64List(_T.dust),
      th = Float64List(_T.dust),
      k = Float64List(_T.dust);
  final wa = Float64List(_T.dust),
      wf = Float64List(_T.dust),
      wp = Float64List(_T.dust);
  final size = Float64List(_T.dust), a = Float64List(_T.dust);
}

/// The whole screen in the pin's pixel coordinates, as the Swift `CleanAirDialArt` draws it.
class CadArt {
  static final _dust = _Dust();
  static ui.Image? _dot;

  /// The soft dust sprite: a 32 px white radial fade, made once.
  static ui.Image get dot => _dot ??= () {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawCircle(
      const Offset(16, 16),
      16,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(16, 16),
          16,
          [
            const Color(0xFFFFFFFF),
            const Color(0xCCFFFFFF),
            const Color(0x00FFFFFF),
          ],
          const [0, .45, 1],
        ),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(32, 32);
    picture.dispose();
    return image;
  }();

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _swirlPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 3;
  final _path = Path();
  final _styles = <int, TextStyle>{};
  final _transforms = Float32List(_T.dust * 4);
  final _rects = Float32List(_T.dust * 4);
  final _colors = Int32List(_T.dust);
  final _atlas = Paint();

  static final _swirl = () {
    final p = Path();
    for (var step = 0; step <= 24; step++) {
      final u = step / 24;
      final radius = _M.mix(_T.disk * .9, _T.disk * .25, u);
      final angle = u * 2.2;
      final x = math.cos(angle) * radius, y = math.sin(angle) * radius;
      step == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
    return p;
  }();

  /// The conic gradient of a swirl arm, its start on the arm's own angle (the canvas is turned to it).
  static final _swirlShader = ui.Gradient.sweep(
    Offset.zero,
    [rgb(0xFFFFFF, 0), rgb(0x9FE8C0), rgb(0xFFFFFF, 0), rgb(0xFFFFFF, 0)],
    const [0, .08, .25, 1],
  );
  static final _diskShader = ui.Gradient.linear(
    const Offset(0, _T.dialY - _T.disk),
    const Offset(0, _T.dialY + _T.disk),
    [rgb(_T.diskTop), rgb(_T.diskBot)],
  );
  static final _waveShader = ui.Gradient.radial(
    Offset.zero,
    1,
    [
      rgb(_T.quality[0].color, 0),
      rgb(_T.quality[0].color, .35),
      rgb(_T.quality[0].color, 0),
    ],
    const [.6, .9, 1],
  );
  static final _pullShader = ui.Gradient.radial(
    const Offset(_T.dialX, _T.dialY),
    60,
    [rgb(0x9FE8C0, .12), rgb(0x9FE8C0, 0)],
  );
  static final _diskShape = Rect.fromCircle(
    center: const Offset(_T.dialX, _T.dialY),
    radius: _T.disk - 2,
  );
  static final _capShape = Rect.fromCircle(
    center: const Offset(_T.dialX, _T.capCy),
    radius: _T.capR,
  );

  CadArt() {
    for (var i = 0; i < _T.dust; i++) {
      _rects[i * 4 + 2] = 32;
      _rects[i * 4 + 3] = 32;
    }
  }

  TextStyle _style(CadFont font, int ink, double alpha) {
    final a = (clamp01(alpha) * 50).round();
    return _styles[Object.hash(font, ink, a)] ??= TextStyle(
      fontFamily: 'CleanAirDialManrope${font.face}',
      fontSize: font.size,
      color: rgb(ink, a / 50),
    );
  }

  /// Text with its baseline at `cy + size * .36`, its anchor [ax] (0 left, .5 centre) at [x].
  void _text(
    Canvas c,
    String s,
    double x,
    double cy,
    CadFont font,
    int ink, [
    double alpha = 1,
    double ax = 0,
  ]) {
    if (alpha < .01) return;
    final p = textPainter(s, _style(font, ink, alpha));
    paintBaseline(c, p, x - p.width * ax, cy + font.size * .36);
  }

  double _width(String s, CadFont font) =>
      textPainter(s, _style(font, _T.white, 1)).width;

  Paint _ink(int hex, [double alpha = 1]) => _fill
    ..shader = null
    ..color = rgb(hex, alpha);

  Paint _mixInk(int a, int b, double k, [double alpha = 1]) =>
      _ink(_mixHex(a, b, k), alpha);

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

  void _line(
    Canvas c,
    double x0,
    double y0,
    double x1,
    double y1,
    int ink,
    double w, [
    double alpha = 1,
  ]) {
    _stroke
      ..color = rgb(ink, alpha)
      ..strokeWidth = w;
    c.drawLine(Offset(x0, y0), Offset(x1, y1), _stroke);
  }

  void _circle(Canvas c, double x, double y, double r, Paint p) =>
      c.drawCircle(Offset(x, y), r, p);

  void _pill(Canvas c, Paint p) => c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(-_T.chipW / 2, -_T.chipH / 2, _T.chipW, _T.chipH),
      const Radius.circular(_T.chipH / 2),
    ),
    p,
  );

  void drawScene(Canvas c, Size size, CadFrame f) {
    c.drawRect(Offset.zero & size, _ink(_T.bg));
    c
      ..save()
      ..scale(size.width / _T.refW)
      ..translate(0, _T.y0)
      ..scale(_T.s)
      ..translate(-_T.x0, 0);
    _path
      ..reset()
      ..moveTo(_T.x0 + 52, _T.headerY - 16)
      ..lineTo(_T.x0 + 36, _T.headerY)
      ..lineTo(_T.x0 + 52, _T.headerY + 16);
    _stroke
      ..color = rgb(_T.white)
      ..strokeWidth = 4;
    c.drawPath(_path, _stroke);
    _text(c, _T.title, 600, _T.headerY - 8, CadFont.title, _T.white, 1, .5);
    _text(c, _T.room, 600, _T.headerSub + 2, CadFont.room, _T.label, 1, .5);
    for (var i = 0; i < 3; i++) {
      _circle(c, _T.x0 + 670 - 64 + i * 12, _T.headerY, 3.6, _ink(_T.white));
    }
    _drawDial(c, f);
    _drawChips(c, f);
    _drawBottom(c, f);
    c.restore();
  }

  void _drawTicks(Canvas c, CadFrame f) {
    for (var k = 0; k < _T.ticks; k++) {
      final tick = k.toDouble();
      final angle = tick / _T.ticks * _M.tau - math.pi / 2;
      final on = _M.clamp01(f.g - tick + .5);
      final near = f.drag >= 0
          ? math.max(0.0, 1 - (tick - f.drag).abs() / 3.5)
          : 0.0;
      final lead = on > 0 && on < 1
          ? 1.0
          : math.max(0.0, 1 - (tick - (f.g - .5)).abs());
      final r0 = _T.r0 - 3 * near;
      final r1 = _T.r1 + 12 * near + 3 * lead * (1 - f.hush);
      final ca = math.cos(angle), sa = math.sin(angle);
      if (lead > .3 && on > 0) {
        _line(
          c,
          _T.dialX + ca * r0,
          _T.dialY + sa * r0,
          _T.dialX + ca * r1,
          _T.dialY + sa * r1,
          _T.green,
          _T.tickW * 3,
          .18 * lead * (1 - f.hush),
        );
      }
      _line(
        c,
        _T.dialX + ca * r0,
        _T.dialY + sa * r0,
        _T.dialX + ca * r1,
        _T.dialY + sa * r1,
        _mixHex(_T.tick, _T.green, on * (1 - f.hush)),
        _T.tickW,
        1 - .45 * f.hush,
      );
    }
  }

  void _drawDust(Canvas c, CadFrame f) {
    final d = _dust;
    final reach = f.f * _T.baseDust * 1.15;
    const band = _T.baseDust * .15;
    final wob = _M.tau * f.amb / _M.loop;
    final dim = 1 - .6 * f.hush;
    var n = 0;
    for (var i = 0; i < _T.dust; i++) {
      double pull;
      if (i < _T.baseDust) {
        pull = _M.clamp01((reach - i) / band);
      } else {
        final visibility = _M.clamp01((-f.f * 80 - (i - _T.baseDust)) / 10);
        if (visibility <= 0) continue;
        pull = 1 - visibility;
      }
      var radius = d.r[i];
      var angle = d.th[i] + d.k[i] * f.phi;
      var alpha = d.a[i];
      var size = d.size[i];
      if (pull > 0) {
        if (f.ret == 1 || i >= _T.baseDust) {
          radius = _M.mix(d.r[i], _T.disk + 10, pull);
          alpha *= 1 - pull;
        } else {
          radius = d.r[i] * math.pow(1 - pull, 1.5);
          angle += pull * pull * _M.tau * 1.2;
          alpha *= 1 - _M.smooth((pull - .65) / .35);
          size *= 1 - .5 * pull;
        }
      }
      if (alpha < .01) continue;
      final wx = d.wa[i] * math.sin(d.wf[i] * wob + d.wp[i]);
      final wy = d.wa[i] * math.cos(d.wf[i] * wob + d.wp[i] * 1.3);
      final x = _T.dialX + math.cos(angle) * radius + wx * (1 - pull);
      final y = _T.dialY + math.sin(angle) * radius + wy * (1 - pull);
      final j = n * 4;
      _transforms[j] = size / 32;
      _transforms[j + 1] = 0;
      _transforms[j + 2] = x - size / 2;
      _transforms[j + 3] = y - size / 2;
      _colors[n] = ((clamp01(alpha * dim) * 255).round() << 24) | _T.dustInk;
      n++;
    }
    if (n == 0) return;
    c.drawRawAtlas(
      dot,
      Float32List.sublistView(_transforms, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_colors, 0, n),
      BlendMode.modulate,
      null,
      _atlas,
    );
  }

  void _drawSwirl(Canvas c, CadFrame f) {
    final speed = _M.clamp01(
      (f.g - _T.levels[1].ticks) / (_T.levels[3].ticks - _T.levels[1].ticks),
    );
    final alpha = .05 + .18 * speed;
    if (alpha * (1 - f.hush) < .02) return;
    _swirlPaint
      ..shader = _swirlShader
      ..color = Color.fromRGBO(255, 255, 255, clamp01(alpha * (1 - f.hush)));
    for (var k = 0; k < 4; k++) {
      final base = f.phi * 2 + k * _M.tau / 4;
      c
        ..save()
        ..translate(_T.dialX, _T.dialY)
        ..rotate(base)
        ..drawPath(_swirl, _swirlPaint)
        ..restore();
    }
  }

  void _drawDial(Canvas c, CadFrame f) {
    _drawTicks(c, f);
    c.drawCircle(
      const Offset(_T.dialX, _T.dialY),
      _T.disk,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = _diskShader,
    );
    _stroke
      ..color = rgb(_T.rim)
      ..strokeWidth = 3;
    c
      ..drawCircle(const Offset(_T.dialX, _T.dialY), _T.disk, _stroke)
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(_diskShape, const Radius.circular(_T.disk - 2)),
      );
    _drawSwirl(c, f);
    _drawDust(c, f);
    const goodF = (12.0 - 6.5) / 13;
    final wave = f.ret == 0 ? _M.clamp01((f.f - goodF) / .14) : 0.0;
    if (wave > 0 && wave < 1) {
      final w1 = 1 - wave;
      final rr = _M.mix(30, _T.disk, 1 - w1 * w1 * w1);
      final unit = rr + 16;
      _stroke
        ..shader = _waveShader
        ..color = Color.fromRGBO(255, 255, 255, 1 - wave)
        ..strokeWidth = _M.mix(26, 6, wave) / unit;
      c
        ..save()
        ..translate(_T.dialX, _T.dialY)
        ..scale(unit)
        ..drawCircle(Offset.zero, rr / unit, _stroke)
        ..restore();
      _stroke.shader = null;
    }
    final pm = _M.pmOf(f.f);
    const qs = _T.quality;
    var q = qs.length - 1;
    for (var i = 0; i < qs.length; i++) {
      if (pm < qs[i].max) {
        q = i;
        break;
      }
    }
    final lo = q > 0 ? qs[q - 1].max : -10.0;
    final hi = qs[q].max;
    final kLo = q > 0 ? _M.smooth((pm - lo) / .8 + .5) : 1.0;
    final kHi = q < qs.length - 1 ? _M.smooth((hi - pm) / .8 + .5) : 1.0;
    final capAlpha = 1 - .55 * f.hush;
    final Paint cap;
    if (kLo < 1) {
      cap = _mixInk(qs[q - 1].color, qs[q].color, kLo, capAlpha);
    } else if (kHi < 1) {
      cap = _mixInk(qs[q + 1].color, qs[q].color, kHi, capAlpha);
    } else {
      cap = _ink(qs[q].color, capAlpha);
    }
    c
      ..drawCircle(_capShape.center, _T.capR, cap)
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(_capShape, const Radius.circular(_T.capR)),
      );
    if (kLo < 1) {
      _text(
        c,
        qs[q - 1].word,
        _T.dialX,
        _T.capText - 26 * kLo,
        CadFont.cap,
        _T.capInk,
        1 - kLo,
        .5,
      );
      _text(
        c,
        qs[q].word,
        _T.dialX,
        _T.capText + 26 * (1 - kLo),
        CadFont.cap,
        _T.capInk,
        kLo,
        .5,
      );
    } else if (kHi < 1) {
      _text(
        c,
        qs[q + 1].word,
        _T.dialX,
        _T.capText + 26 * kHi,
        CadFont.cap,
        _T.capInk,
        1 - kHi,
        .5,
      );
      _text(
        c,
        qs[q].word,
        _T.dialX,
        _T.capText - 26 * (1 - kHi),
        CadFont.cap,
        _T.capInk,
        kHi,
        .5,
      );
    } else {
      _text(c, qs[q].word, _T.dialX, _T.capText, CadFont.cap, _T.capInk, 1, .5);
    }
    c
      ..restore()
      ..restore();
    final pulling = f.ret == 0 && f.f > .01 && f.f < _M.fHigh + .3
        ? _M.clamp01(f.f / .15) * _M.clamp01((_M.fHigh + .25 - f.f) / .25)
        : 0.0;
    if (pulling > .01) {
      c.drawCircle(
        const Offset(_T.dialX, _T.dialY),
        60,
        _fill
          ..shader = _pullShader
          ..color = Color.fromRGBO(255, 255, 255, pulling),
      );
      _fill.shader = null;
    }
    _line(
      c,
      _T.dialX - _T.disk + 2,
      _T.dividerY,
      _T.dialX + _T.disk - 2,
      _T.dividerY,
      _T.divider,
      2,
    );
    _text(c, _T.pm, _T.dialX, _T.pmY, CadFont.pm, _T.label);
    final n0 = pm.floor();
    final fraction = _M.smooth(pm - n0);
    final now = _three(n0), next = _three(n0 + 1);
    var x = _T.dialX - _width(now, CadFont.value) / 2;
    c
      ..save()
      ..clipRect(const Rect.fromLTWH(_T.dialX - 160, _T.pmValue - 40, 320, 80));
    final inkAlpha = 1 - .5 * f.hush;
    for (var i = 0; i < 3; i++) {
      final a = _digit[now.codeUnitAt(i) - 48],
          b = _digit[next.codeUnitAt(i) - 48];
      if (a == b || fraction < .001) {
        _text(c, a, x, _T.pmValue, CadFont.value, _T.white, inkAlpha);
      } else {
        _text(
          c,
          a,
          x,
          _T.pmValue + fraction * 74,
          CadFont.value,
          _T.white,
          inkAlpha,
        );
        _text(
          c,
          b,
          x,
          _T.pmValue - (1 - fraction) * 74,
          CadFont.value,
          _T.white,
          inkAlpha,
        );
      }
      x += _width(a, CadFont.value);
    }
    c.restore();
    for (var i = 0; i < 3; i++) {
      final sx = _T.statX[i];
      final value = _T.statValue[i], unit = _T.statUnit[i];
      final vw = _width(value, CadFont.stat), uw = _width(unit, CadFont.unit);
      _text(c, value, sx - (vw + uw) / 2, _T.statV, CadFont.stat, _T.white);
      _text(c, unit, sx - (vw + uw) / 2 + vw, _T.statV, CadFont.unit, _T.unit);
      if (i == 0) {
        _snowflake(c, sx, _T.statIcon);
      } else if (i == 1) {
        _drop(c, sx, _T.statIcon);
      } else {
        _dots(c, sx, _T.statIcon);
      }
    }
    for (final dx in _T.statDiv) {
      _line(c, dx, _T.statDivY[0], dx, _T.statDivY[1], _T.divider, 2);
    }
  }

  static const _digit = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  static final _threes = List.generate(22, (i) => i.toString().padLeft(3, '0'));
  static String _three(int n) =>
      n >= 0 && n < _threes.length ? _threes[n] : n.toString().padLeft(3, '0');

  void _snowflake(Canvas c, double x, double y) {
    for (var i = 0; i < 3; i++) {
      final angle = i * math.pi / 3;
      final dx = math.cos(angle) * 15, dy = math.sin(angle) * 15;
      _line(c, x - dx, y - dy, x + dx, y + dy, _T.white, 3);
      for (var s = 0; s < 2; s++) {
        final sign = s == 0 ? -1.0 : 1.0;
        final ex = x + sign * dx * .62, ey = y + sign * dy * .62;
        for (final offset in const [.6, -.6]) {
          final branch = angle + (sign > 0 ? math.pi : 0) + offset;
          _line(
            c,
            ex,
            ey,
            ex + math.cos(branch) * 6,
            ey + math.sin(branch) * 6,
            _T.white,
            3,
          );
        }
      }
    }
  }

  void _drop(Canvas c, double x, double y) {
    _path
      ..reset()
      ..moveTo(x, y - 15)
      ..cubicTo(x + 4, y - 8, x + 12, y - 2, x + 12, y + 5)
      ..cubicTo(x + 12, y + 12, x + 6, y + 16, x, y + 16)
      ..cubicTo(x - 6, y + 16, x - 12, y + 12, x - 12, y + 5)
      ..cubicTo(x - 12, y - 2, x - 4, y - 8, x, y - 15)
      ..close();
    _stroke
      ..color = rgb(_T.white)
      ..strokeWidth = 3;
    c
      ..drawPath(_path, _stroke)
      ..save()
      ..clipPath(_path)
      ..drawRect(Rect.fromLTWH(x - 14, y + 4, 28, 14), _ink(_T.white))
      ..restore();
  }

  void _dots(Canvas c, double x, double y) {
    for (var row = -2; row <= 2; row++) {
      for (var column = -2; column <= 2; column++) {
        if (row.abs() + column.abs() > 2 &&
            !(row.abs() == 1 && column.abs() == 1))
          continue;
        if ((row + column) % 2 != 0) continue;
        _circle(c, x + column * 6.5, y + row * 6.5, 3.6, _ink(_T.white));
      }
    }
  }

  void _fan(Canvas c, double x, double y, double s, double angle) {
    c
      ..save()
      ..translate(x, y)
      ..rotate(angle);
    for (var i = 0; i < 4; i++) {
      c
        ..save()
        ..rotate(i * math.pi / 2);
      _path
        ..reset()
        ..moveTo(0, 0)
        ..cubicTo(-3 * s, -6 * s, -2 * s, -15 * s, 5 * s, -16 * s)
        ..cubicTo(10 * s, -16 * s, 9 * s, -8 * s, 2 * s, -2 * s)
        ..close();
      c
        ..drawPath(_path, _ink(_T.white))
        ..restore();
    }
    _circle(c, 0, 0, 3 * s, _ink(_T.white));
    c.restore();
  }

  void _stopwatch(Canvas c, double hand) {
    _stroke
      ..color = rgb(_T.white)
      ..strokeWidth = 3.4;
    c.drawCircle(const Offset(0, 2), 15, _stroke);
    _line(c, -5, -19, 5, -19, _T.white, 3.4);
    _line(c, 0, -19, 0, -13, _T.white, 3);
    final angle = hand * math.pi / 180 - math.pi / 2;
    _line(c, 0, 2, math.cos(angle) * 9, 2 + math.sin(angle) * 9, _T.white, 3.2);
  }

  void _moon(Canvas c, double x, double y, double wob, int background) {
    c
      ..save()
      ..translate(x, y)
      ..rotate(wob * math.pi / 180);
    _circle(c, 0, 0, 15, _ink(_T.white));
    _circle(c, 8, -7, 13, _ink(background));
    _circle(c, -6, 11, 6, _ink(_T.white));
    _circle(c, 1, 13, 5, _ink(_T.white));
    _circle(c, -12, 14, 4.5, _ink(_T.white));
    c.restore();
  }

  void _power(Canvas c, int ink) {
    _stroke
      ..color = rgb(ink)
      ..strokeWidth = 3.6;
    c.drawArc(
      Rect.fromCircle(center: const Offset(0, 2), radius: 15),
      -50 * math.pi / 180,
      280 * math.pi / 180,
      false,
      _stroke,
    );
    _line(c, 0, -18, 0, -2, ink, 3.6);
  }

  static final _gear = () {
    final p = Path();
    for (var i = 0; i < 16; i++) {
      final a0 = i / 16 * _M.tau, a1 = (i + 1) / 16 * _M.tau;
      final radius = i.isEven ? 18.0 : 13.5;
      if (i == 0) p.moveTo(math.cos(a0) * radius, math.sin(a0) * radius);
      p
        ..lineTo(math.cos(a0 + .12) * radius, math.sin(a0 + .12) * radius)
        ..lineTo(math.cos(a1 - .12) * radius, math.sin(a1 - .12) * radius);
    }
    return p..close();
  }();

  static final _badge = () {
    final p = Path();
    for (var i = 0; i <= 24; i++) {
      final angle = i / 24 * _M.tau;
      final radius = 17 + (i.isEven ? 1.6 : -1.2);
      final x = math.cos(angle) * radius, y = math.sin(angle) * radius;
      i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
    return p..close();
  }();

  void _drawChips(Canvas c, CadFrame f) {
    for (var i = 0; i < 3; i++) {
      final x = _T.chipX[i];
      final press = f.press == i ? f.pressK : 0.0;
      c
        ..save()
        ..translate(x, _T.chipY)
        ..scale(1 - .04 * press);
      final bg = i == 0 ? _T.blue : (i == 2 ? _T.purple : _T.chip);
      final on = i == 0 ? f.power : (i == 1 ? f.timer : f.scenes);
      _pill(
        c,
        i == 1 ? _mixInk(_T.chip, 0x2A2A2A, on) : _mixInk(_T.chip, bg, on),
      );
      if (i == 0) {
        _fan(c, -32, 0, 1.25, f.phi * 4);
        for (final sign in const [-1.0, 1.0]) {
          _path
            ..reset()
            ..moveTo(28, sign * 9)
            ..lineTo(36, sign * 17)
            ..lineTo(44, sign * 9)
            ..close();
          c.drawPath(_path, _ink(0xFFFFFF, .55));
        }
      } else if (i == 1) {
        _stopwatch(
          c,
          f.timer > 0 ? math.min(360.0, f.timerAt * 240) * f.timer : 0,
        );
      } else {
        _moon(
          c,
          -25,
          0,
          6 * math.sin(_M.tau * 2 * f.amb / _M.loop),
          _mixHex(_T.chip, _T.purple, on),
        );
        _path
          ..reset()
          ..moveTo(38, -8)
          ..lineTo(45, 0)
          ..lineTo(38, 8);
        _stroke
          ..color = const Color(0xFFFFFFFF)
          ..strokeWidth = 3.2;
        c.drawPath(_path, _stroke);
      }
      c.restore();
      _text(c, _T.chips[i], x, _T.chipLabel, CadFont.label, _T.white, 1, .5);
    }
    var shown = false;
    final levels = _T.levels;
    for (var level = 0; level < levels.length; level++) {
      final entry = levels[level];
      final delta =
          (f.g - entry.ticks) /
          math.max(
            1.0,
            level < levels.length - 1
                ? levels[level + 1].ticks - entry.ticks
                : 9,
          );
      final alpha = _M.clamp01(1 - (f.g - entry.ticks).abs() / 4.5);
      if (alpha < .02) continue;
      shown = true;
      _text(
        c,
        f.power < .5 ? 'Off' : entry.name,
        _T.chipX[0],
        _T.chipSub - delta * 30,
        CadFont.sub,
        _T.sub,
        alpha,
        .5,
      );
    }
    if (!shown) {
      _text(
        c,
        levels[_M.levelAt(math.max(0, f.g))].name,
        _T.chipX[0],
        _T.chipSub,
        CadFont.sub,
        _T.sub,
        1,
        .5,
      );
    }
    _text(
      c,
      f.timer > .5 ? _T.timerOn : _T.timerOff,
      _T.chipX[1],
      _T.chipSub,
      CadFont.sub,
      _T.sub,
      1,
      .5,
    );
    _text(
      c,
      f.scenes > .5 ? 'On' : 'Off',
      _T.chipX[2],
      _T.chipSub,
      CadFont.sub,
      _T.sub,
      1,
      .5,
    );
  }

  void _drawBottom(Canvas c, CadFrame f) {
    for (var i = 0; i < 3; i++) {
      final press = f.press == 3 + i ? f.pressK : 0.0;
      c
        ..save()
        ..translate(_T.bottomX[i], _T.bottomY)
        ..scale(1 - .04 * press);
      if (i == 1) {
        _pill(c, _mixInk(_T.chip, _T.power, f.power));
        _power(c, f.power > .5 ? 0x151515 : _T.white);
      } else if (i == 0) {
        _pill(c, _mixInk(_T.chip, 0xE9E9E9, f.auto));
        c.drawPath(_badge, _ink(f.auto > .5 ? 0x151515 : _T.white));
        _text(
          c,
          'A',
          0,
          0,
          CadFont.badge,
          f.auto > .5 ? 0xE9E9E9 : _T.chip,
          1,
          .5,
        );
      } else {
        _pill(c, _ink(_T.chip));
        c.drawPath(_gear, _ink(_T.white));
        _circle(c, 0, 0, 6, _ink(_T.chip));
      }
      c.restore();
    }
  }
}
