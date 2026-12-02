import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

typedef _H = FbdTheme;
typedef _M = FbdMotion;

/// The two programs and the dust sprite, made once.
abstract final class FbdResources {
  static ui.FragmentProgram? scene, light;
  static ui.Image? dot;
  static Future<void>? _loading;

  static bool get ready => scene != null && light != null && dot != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    const dir = 'lib/blocks/cards/filament_bulb_dimmer';
    scene = await ui.FragmentProgram.fromAsset('$dir/scene.frag');
    light = await ui.FragmentProgram.fromAsset('$dir/light.frag');
    final rec = ui.PictureRecorder();
    Canvas(rec).drawCircle(
      const Offset(32, 32),
      31,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    dot = await rec.endRecording().toImage(64, 64);
  }
}

double _rad(double deg) => deg * math.pi / 180;

/// The shapes of `FilamentBulbDimmerResources` (20 x 24 icon boxes).
abstract final class FbdShapes {
  static final back = Path()
    ..moveTo(10, 2)
    ..lineTo(2, 10)
    ..lineTo(10, 18);
  static final clock = Path()
    ..addOval(const Rect.fromLTWH(1.5, 1.5, 13, 13))
    ..moveTo(8, 4.5)
    ..lineTo(8, 8)
    ..lineTo(10.5, 9.5);
  static final bulb = () {
    const c = Rect.fromLTWH(10 - 6.5, 9.5 - 6.5, 13, 13);
    final a1 = math.acos(-3.8 / 6.5), a2 = math.acos(3.8 / 6.5);
    return Path()
      ..moveTo(10, 3)
      ..arcTo(c, _rad(-90), -(_rad(-90) - (a1 - 2 * math.pi)), false)
      ..lineTo(6.2, 17)
      ..lineTo(13.8, 17)
      ..lineTo(13.8, 14.8)
      ..arcTo(c, a2, -(a2 - _rad(-90)), false)
      ..close()
      ..moveTo(7.2, 20)
      ..lineTo(12.8, 20);
  }();
  static final switchBulb = () {
    const c = Rect.fromLTWH(2, 1.5, 10, 10);
    final a = math.atan2(-5.0, 0),
        b = math.atan2(4.0, -3),
        d = math.atan2(4.0, 3);
    return Path()
      ..moveTo(7, 1.5)
      ..arcTo(c, a, -(a - (b - 2 * math.pi)), false)
      ..lineTo(4, 12)
      ..lineTo(10, 12)
      ..lineTo(10, 10.5)
      ..arcTo(c, d, -(d - a), false)
      ..close()
      ..moveTo(5, 14)
      ..lineTo(9, 14);
  }();
  static final rays = Path()
    ..moveTo(10, 0)
    ..lineTo(10, 1.5)
    ..moveTo(2, 3)
    ..lineTo(3, 4)
    ..moveTo(18, 3)
    ..lineTo(17, 4)
    ..moveTo(0, 10)
    ..lineTo(1.5, 10)
    ..moveTo(20, 10)
    ..lineTo(18.5, 10);
}

/// Inter at its four weights, measured like the Swift labels (a box [height] tall from [y]).
class _Labels {
  static const _families = [
    'FilamentBulbDimmerInterRegular',
    'FilamentBulbDimmerInterMedium',
    'FilamentBulbDimmerInterSemiBold',
    'FilamentBulbDimmerInterBold',
  ];
  final _cache = <Object, TextPainter>{};

  TextPainter painter(
    String s,
    int weight,
    double size,
    double height,
    Color color, {
    double tracking = 0,
  }) {
    if (_cache.length > 300) _clear();
    return _cache[(s, weight, size, height, color, tracking)] ??= TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: _families[weight],
          fontSize: size,
          height: height / size,
          leadingDistribution: TextLeadingDistribution.even,
          letterSpacing: tracking,
          color: color,
          fontFeatures: weight == 3
              ? const [ui.FontFeature.tabularFigures()]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
  }

  void _clear() {
    // Painters may still be painted this frame: let them go without disposing.
    _cache.clear();
  }

  void reset() => _clear();

  void draw(
    Canvas c,
    String s,
    int weight,
    double size,
    double height,
    double x,
    double y,
    Color color, {
    bool center = false,
    double tracking = 0,
  }) {
    final p = painter(s, weight, size, height, color, tracking: tracking);
    p.paint(c, Offset(x - (center ? p.width / 2 : 0), y));
  }
}

/// The page art of `FilamentBulbDimmerArt` (Swift) and the dust of the Kotlin twin.
class FbdArt {
  final labels = _Labels();
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _blurFill = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
  final _glow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  final _cut = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..blendMode = BlendMode.dstOut
    ..color = const Color(0xFFFFFFFF);
  final _hill = Path();
  FbdLayout? _bandLayout;
  Path _band = Path();

  static Color _q(Color c, double a) =>
      c.withValues(alpha: (a.clamp(0.0, 1.0) * 50).round() / 50);

  Path _bandOf(FbdLayout l) {
    if (_bandLayout != l) {
      _bandLayout = l;
      final rm = (l.rOut + l.rIn) / 2;
      _band = Path()
        ..moveTo(l.cx - rm, l.cy + l.leg)
        ..lineTo(l.cx - rm, l.cy)
        ..arcTo(
          Rect.fromCircle(center: Offset(l.cx, l.cy), radius: rm),
          math.pi,
          math.pi,
          false,
        )
        ..lineTo(l.cx + rm, l.cy + l.leg);
    }
    return _band;
  }

  void _icon(Canvas c, double x, double y, bool on) {
    c
      ..save()
      ..translate(x - 13, y - 17)
      ..scale(26 / 20, 31 / 24)
      ..drawPath(
        FbdShapes.bulb,
        _fill..color = on ? _H.color(0xFFF8D6, .92) : _H.color(0xFFFFFF, .32),
      )
      ..drawPath(
        FbdShapes.bulb,
        _stroke
          ..strokeWidth = 1.2
          ..color = _H.color(0xFFFFFF, on ? .95 : .4),
      );
    if (on) c.drawPath(FbdShapes.rays, _stroke..color = _H.color(0xFFFFFF, .9));
    c.restore();
  }

  void draw(Canvas c, FbdLayout l, FbdFrame f, {double backPress = 1}) {
    final sw = f.colour, glow = _M.lum(f.heat) / _M.lum(.78);
    final band = _bandOf(l);
    final rr = RRect.fromRectAndRadius;
    c.drawRRect(
      rr(l.tab, const Radius.circular(32)),
      _fill..color = _H.color(0x282832),
    );
    c
      ..save()
      ..translate(32 * l.sx, l.tab.center.dy - .5)
      ..rotate(-math.pi / 2);
    labels.draw(
      c,
      'Energy Usage',
      1,
      22,
      27,
      0,
      -13.5,
      _H.color(0x3D3C46),
      center: true,
    );
    c.restore();
    for (final (rect, label) in [(l.chipL, '4 kwh'), (l.chipR, '18° C')]) {
      c.drawRRect(
        rr(rect, const Radius.circular(16)),
        _fill..color = _H.color(0x2B2A32),
      );
      labels.draw(
        c,
        label,
        1,
        18,
        22,
        rect.center.dx,
        rect.center.dy - 11,
        _H.color(0xECE8EE),
        center: true,
      );
    }
    final bw = l.rOut - l.rIn;
    final shader = ui.Gradient.linear(
      Offset(l.cx - l.rOut, 0),
      Offset(l.cx + l.rOut, 0),
      [_H.accent(sw, 0), _H.accent(sw, 1), _H.accent(sw, 2)],
      const [0, .5, 1],
    );
    // The band's outer glow (blurred, the band itself cut out).
    final glowAlpha = (.42 * math.min(1.4, glow)).clamp(0.0, 1.0);
    if (glowAlpha > .002) {
      final bounds = Rect.fromLTRB(
        l.cx - l.rOut - 50,
        l.cy - l.rOut - 50,
        l.cx + l.rOut + 50,
        l.cy + l.leg + bw + 50,
      );
      c.saveLayer(
        bounds,
        Paint()..color = Color.fromRGBO(255, 255, 255, glowAlpha),
      );
      c.drawPath(
        band,
        _glow
          ..strokeWidth = bw
          ..shader = shader,
      );
      c
        ..drawPath(band, _cut..strokeWidth = bw)
        ..restore();
    }
    c.drawPath(
      band,
      _stroke
        ..strokeWidth = bw
        ..strokeCap = StrokeCap.round
        ..shader = shader
        ..color = Color.fromRGBO(
          0,
          0,
          0,
          (.42 + .58 * math.min(1.0, glow)).clamp(0.0, 1.0),
        ),
    );
    _stroke.shader = null;
    final knob = l.arcPoint(f.level),
        a = math.atan2(knob.dy - l.cy, knob.dx - l.cx),
        dialR = 46 * l.sx;
    c.drawLine(
      Offset(
        l.cx + math.cos(a) * (l.rIn - 6),
        l.cy + math.sin(a) * (l.rIn - 6),
      ),
      Offset(
        l.cx + math.cos(a) * (dialR + 6),
        l.cy + math.sin(a) * (dialR + 6),
      ),
      _stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.butt
        ..color = _H.color(0xFFFFFF, .35),
    );
    _stroke.strokeCap = StrokeCap.round;
    final kr = 17 + 3 * f.knobPress;
    c
      ..drawCircle(knob, kr, _blurFill..color = const Color(0xFFFFFFFF))
      ..drawCircle(knob, kr, _fill..color = const Color(0xFFFFFFFF))
      ..drawCircle(
        knob,
        7.5 - 1.5 * f.knobPress,
        _fill..color = _H.accent(sw, 4),
      );
    final dy = l.cy - 12 * l.k;
    c.drawCircle(
      Offset(l.cx, dy),
      dialR,
      _fill..color = const Color(0xFFFFFFFF),
    );
    labels.draw(
      c,
      'Intensity',
      0,
      11,
      14,
      l.cx,
      dy - 21,
      _H.color(0xA3A1A6),
      center: true,
    );
    _percent(c, l.cx, dy - 7, f.shownPct);
    final rm = (l.rOut + l.rIn) / 2;
    _icon(c, l.cx - rm, l.cy + l.leg - 6, false);
    _icon(c, l.cx + rm, l.cy + l.leg - 6, true);

    final hx = _H.dotX(l.sx, f.trail),
        hillH = l.h - l.dotsY + 42,
        y = l.dotsY - 42;
    _hill
      ..reset()
      ..moveTo(hx - 70, y + hillH)
      ..cubicTo(hx - 30, y + hillH, hx - 26, y, hx, y)
      ..cubicTo(hx + 26, y, hx + 30, y + hillH, hx + 70, y + hillH)
      ..close();
    c
      ..drawPath(_hill, _fill..color = _H.color(0x36363E))
      ..drawLine(
        Offset(hx, y + 56),
        Offset(hx, l.h),
        _stroke
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.butt
          ..color = _H.color(0xFFFFFF, .12),
      );
    _stroke.strokeCap = StrokeCap.round;
    final lead = _H.dotX(l.sx, f.lead), trail = _H.dotX(l.sx, f.trail);
    final ring = Rect.fromLTWH(
      math.min(lead, trail) - 11.5,
      l.dotsY - 11.5,
      (lead - trail).abs() + 23,
      23,
    );
    c.drawRRect(
      rr(ring, const Radius.circular(11.5)),
      _stroke
        ..strokeWidth = 1.2 - .35 * math.min(1.0, (f.lead - f.trail).abs())
        ..color = _H.accent(sw, 5),
    );
    for (var i = 0; i < 5; i++) {
      c.drawCircle(
        Offset(_H.xs[i] * l.sx, l.dotsY),
        6,
        _fill..color = _H.color(_H.dots[i]),
      );
    }
    // The back chevron (its button presses to 0.96).
    final bc = Offset(43 * l.sx, l.y(65));
    c
      ..save()
      ..translate(bc.dx, bc.dy)
      ..scale(backPress)
      ..translate(-6, -10)
      ..drawPath(
        FbdShapes.back,
        _stroke
          ..strokeWidth = 2
          ..color = _H.color(0xE9E5EB),
      )
      ..restore();
    labels.draw(
      c,
      'Lamp Details',
      1,
      18,
      22,
      l.w / 2,
      l.y(65) - 11,
      _H.color(0xE9E5EB),
      center: true,
    );
    c.drawRRect(
      rr(l.card, const Radius.circular(24)),
      _fill..color = _H.color(0x3D383F),
    );
    labels.draw(
      c,
      'Living Room Lamp',
      2,
      29,
      36,
      54 * l.sx,
      l.y(160) - 18,
      const Color(0xFFFFFFFF),
      tracking: -.2,
    );
    _lampSwitch(c, l, f, glow);
    final clock = Rect.fromLTWH(168 * l.sx, l.y(198), 34, 34);
    c
      ..drawCircle(clock.center, 17, _fill..color = _H.color(0x4A444C))
      ..save()
      ..translate(clock.center.dx - 8, clock.center.dy - 8)
      ..drawPath(
        FbdShapes.clock,
        _stroke
          ..strokeWidth = 1.4
          ..color = _H.color(0xD8D3DA),
      )
      ..restore();
    labels.draw(
      c,
      '9:00 pm to 5:00 am',
      1,
      13,
      18,
      211 * l.sx,
      l.y(198) + 8,
      _H.color(0xECE8EE),
    );
  }

  void _percent(Canvas c, double x, double y, double value) {
    const ink = Color(0xFF141217);
    final w100 = 15.4 * (value - 99).clamp(0.0, 1.0),
        w10 = 15.4 * (value - 9).clamp(0.0, 1.0);
    var left = x - (w100 + w10 + 15.4 + 22) / 2;
    final v = math.max(0.0, value);
    for (var index = 0; index < 3; index++) {
      final place = index == 0 ? 100.0 : (index == 1 ? 10.0 : 1.0);
      final width = index == 0 ? w100 : (index == 1 ? w10 : 15.4);
      if (width > .01) {
        final pos = place == 1
            ? v % 10
            : (v / place).floorToDouble() % 10 +
                  math.max(0.0, v % place - (place - 1));
        c
          ..save()
          ..clipRect(Rect.fromLTWH(left, y, width, 30));
        final alpha = width / 15.4;
        final lo = math.max(0, pos.floor()), hi = math.min(10, lo + 1);
        for (var n = lo; n <= hi; n++) {
          labels.draw(
            c,
            '${n % 10}',
            3,
            25,
            30,
            left + width / 2,
            y + (n - pos) * 30,
            _q(ink, alpha),
            center: true,
          );
        }
        c.restore();
      }
      left += width;
    }
    labels.draw(c, '%', 3, 25, 30, left + 11, y, ink, center: true);
  }

  void _lampSwitch(Canvas c, FbdLayout l, FbdFrame f, double glow) {
    final t = f.tog,
        r = l.toggle,
        h = r.height,
        w = r.width,
        kd = h - 6,
        stretch = 4 * t * (1 - t) * 12;
    final accent = _H.accent(f.colour, 3);
    c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(h / 2)),
      _fill..color = _H.mix(0x4A444C, accent, t),
    );
    final onA = t.clamp(0.0, 1.0), offA = (1 - t).clamp(0.0, 1.0);
    if (onA > .01) {
      labels.draw(
        c,
        'On',
        1,
        15,
        19,
        r.left + 16 + (1 - t) * -6,
        r.center.dy - 9.5,
        _q(const Color(0xFFFFFFFF), onA),
      );
    }
    if (offA > .01) {
      final offW = labels
          .painter('Off', 1, 15, 19, const Color(0xFFFFFFFF))
          .width;
      labels.draw(
        c,
        'Off',
        1,
        15,
        19,
        r.right - 14 - offW + t * 6,
        r.center.dy - 9.5,
        _q(const Color(0xFFFFFFFF), offA),
      );
    }
    final knob = Rect.fromLTWH(
      r.left + 3 + t * (w - kd - 6) - stretch / 2,
      r.top + 3,
      kd + stretch,
      kd,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(knob, Radius.circular(kd / 2)),
      _fill..color = const Color(0xFFFFFFFF),
    );
    final ic = _H.mix(0x8B858D, accent, math.min(1.0, glow * 1.3));
    c
      ..save()
      ..translate(knob.center.dx - 7, knob.center.dy - 8)
      ..drawPath(FbdShapes.switchBulb, _fill..color = ic)
      ..drawPath(
        FbdShapes.switchBulb,
        _stroke
          ..strokeWidth = 1.2
          ..color = ic,
      )
      ..restore();
  }
}

/// The air round the bulb (600 motes, as the Kotlin twin; Swift draws 2600 on the GPU): a slow
/// wander in whole cycles per loop, pushed by the bulb's last 48 positions, lit by the filament.
class FbdDust {
  static const count = 600;
  FbdLayout? _layout;
  final _homes = Float64List(count * 8);
  final history = Float64List(96);
  final _transforms = Float32List(count * 4);
  final _rects = Float32List(count * 4);
  final _colors = Int32List(count);
  final _paint = Paint()..blendMode = BlendMode.plus;
  final _pose = List<double>.filled(5, 0);
  final _lc = [0.0, 0.0, 0.0];

  void prepare(FbdLayout l) {
    if (_layout == l) return;
    _layout = l;
    var seed = 1234567.0;
    double rnd() {
      seed = (seed * 1103515245 + 12345) % 4294967296.0;
      seed = (seed.toInt() & 0x7fffffff).toDouble();
      return seed / 2147483647;
    }

    double gauss() =>
        math.sqrt(-2 * math.log(math.max(1e-6, rnd()))) *
        math.cos(2 * math.pi * rnd());
    final fx = l.anchorX, fy = l.restY + 2.55 * l.r, zl = 2.4 * l.r;
    for (var i = 0; i < count; i++) {
      double x, y;
      if (i % 10 < 7) {
        x = fx + gauss() * 2.4 * l.r;
        y = fy + gauss() * 2.2 * l.r;
      } else {
        x = rnd() * l.w;
        y = l.anchorY - 20 + rnd() * (l.cy - l.anchorY + 20);
      }
      final z = zl + l.r * (-2.2 + 7.5 * math.pow(rnd(), 1.6));
      final size = .35 + .85 * math.pow(rnd(), 3);
      final o = i * 8;
      _homes[o] = x;
      _homes[o + 1] = y;
      _homes[o + 2] = z;
      _homes[o + 3] = size;
      for (var k = 4; k < 8; k++) {
        _homes[o + k] = rnd();
      }
    }
    for (var k = 0; k < 48; k++) {
      history[k * 2] = fx;
      history[k * 2 + 1] = fy;
    }
    for (var i = 0; i < count; i++) {
      _rects
        ..[i * 4] = 0
        ..[i * 4 + 1] = 0
        ..[i * 4 + 2] = 64
        ..[i * 4 + 3] = 64;
    }
  }

  /// Pushes the filament's place of frame [f] into the air's memory.
  void push(FbdLayout l, FbdFrame f) {
    prepare(l);
    l.pose(f, _pose);
    for (var k = 47; k >= 1; k--) {
      history[k * 2] = history[k * 2 - 2];
      history[k * 2 + 1] = history[k * 2 - 1];
    }
    history[0] = _pose[2];
    history[1] = _pose[3];
  }

  /// The memory a frozen loop time [t] would have: the film sampled on a 1/60 s grid.
  void replay(FbdLayout l, double t, FbdFrame scratch) {
    prepare(l);
    final n = (math.max(0.0, t) * 60).floor();
    for (var k = 0; k < 48; k++) {
      _M.frameAt(math.max(0.0, (n - k) / 60), scratch);
      l.pose(scratch, _pose);
      history[k * 2] = _pose[2];
      history[k * 2 + 1] = _pose[3];
    }
  }

  void draw(Canvas c, FbdLayout l, FbdFrame f, ui.Image dot) {
    prepare(l);
    final t = f.time, r = l.r, zl = 2.4 * r;
    _H.lightColor(f.heat, f.colour, _lc);
    final lum = _M.lum(f.heat);
    if (lum < 1e-4) return;
    final cr = (math.pow(_lc[0], 1 / 2.2) * 255).toInt(),
        cg = (math.pow(_lc[1], 1 / 2.2) * 255).toInt(),
        cb = (math.pow(_lc[2], 1 / 2.2) * 255).toInt();
    final fx = history[0], fy = history[1];
    final r17 = (1.7 * r) * (1.7 * r);
    var n = 0;
    for (var i = 0; i < count; i++) {
      final o = i * 8;
      final n1 = 1 + (_homes[o + 6] * 2.99).floorToDouble(),
          n2 = 1 + (_homes[o + 7] * 2.99).floorToDouble();
      var x =
          _homes[o] +
          12 * math.sin(2 * math.pi * (n1 * t / 10 + _homes[o + 4])) +
          5 * math.sin(2 * math.pi * (2 * t / 10 + _homes[o + 5]));
      var y =
          _homes[o + 1] +
          9 * math.sin(2 * math.pi * (n2 * t / 10 + _homes[o + 5])) -
          4 * math.cos(2 * math.pi * (t / 10 + _homes[o + 6]));
      final z =
          _homes[o + 2] +
          .35 * r * math.sin(2 * math.pi * (t / 10 + _homes[o + 7]));
      final zz = (z - zl) / (2.4 * r), zf = math.exp(-zz * zz);
      var ox = 0.0, oy = 0.0;
      if (zf > 1e-3) {
        for (var k = 0; k < 47; k++) {
          final hx = history[k * 2], hy = history[k * 2 + 1];
          final dx = x - hx, dy = y - hy, d2 = dx * dx + dy * dy;
          if (d2 > 9 * r17) continue;
          final vx = (hx - history[k * 2 + 2]) * 60,
              vy = (hy - history[k * 2 + 3]) * 60;
          if (vx == 0 && vy == 0) continue;
          final g = math.exp(-d2 / r17) * zf;
          final w = math.exp(-k / 16.0) / 60;
          final curl = (dx * vy - dy * vx).sign;
          ox += (vx - vy * curl * .5) * w * g;
          oy += (vy + vx * curl * .5) * w * g;
        }
      }
      x += ox * 1.15;
      y += oy * 1.15;
      final dx = x - fx, dy = y - fy, dz = z - zl;
      final dist = math.max(1.0, math.sqrt(dx * dx + dy * dy + dz * dz));
      if (dist < 1.08 * r) continue;
      final ct = dz / dist;
      const gg = .55;
      final hg =
          (1 - gg * gg) /
          math.pow(1 + gg * gg - 2 * gg * ct, 1.5) *
          (1 - gg) *
          (1 - gg) /
          (1 + gg);
      final dd = dist / (2.3 * r);
      final bright = lum * (.18 + 1.6 * hg) / (1 + dd * dd);
      final glint = math.pow(
        .5 +
            .5 *
                math.sin(
                  2 *
                      math.pi *
                      ((1 + (_homes[o + 4] * 3.99).floor()) * t / 10 +
                          _homes[o + 7] * 7),
                ),
        24,
      );
      final coc = dz.abs() / r * 1.5;
      final radius = _homes[o + 3] + coc;
      final e = _homes[o + 3] / radius;
      final gain = bright * (1 + 2.5 * glint) * e * e * 2.4;
      final alpha = (gain * 160).round().clamp(0, 255);
      if (alpha == 0) continue;
      final scale = radius / 31;
      _transforms
        ..[n * 4] = scale
        ..[n * 4 + 1] = 0
        ..[n * 4 + 2] = x - 32 * scale
        ..[n * 4 + 3] = y - 32 * scale;
      _colors[n] = alpha << 24 | cr << 16 | cg << 8 | cb;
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
      _paint,
    );
  }
}
