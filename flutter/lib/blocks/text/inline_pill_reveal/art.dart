import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = InlinePillRevealMotion;

/// The film grain tile (Swift's seeded 128 × 128 noise at scale 2), made once.
abstract final class InlinePillRevealResources {
  static ui.Image? grain;
  static Future<void>? _loading;
  static bool get ready => grain != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    const n = 128;
    final bytes = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final v = math.sin(i * 12.9898 + 78.233) * 43758.5453;
      final r = v - v.floorToDouble();
      final g = r > .5 ? 255 : 0;
      bytes[i * 4] = g;
      bytes[i * 4 + 1] = g;
      bytes[i * 4 + 2] = g;
      bytes[i * 4 + 3] = ((r - .5).abs() * 2 * 255).toInt();
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      bytes,
      n,
      n,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    grain = await done.future;
  }
}

/// A layer's rise (pt) and sideways factor.
typedef _Layer = (double d, double side);

/// The sunrise scene inside the pill, drawn in code: sky, sun, birds, three ridges with cypresses,
/// a farmhouse with a lit window, a road and mist (Swift's InlinePillRevealArt). Layers rise into
/// frame as the pill grows and slide sideways while it opens.
class InlinePillRevealArt {
  static const _Layer sun = (85, .15),
      birds = (40, .2),
      far = (0, .3),
      mid = (10, .55);
  static const _Layer near = (24, .8), fore = (40, 1.0), sky = (0, 0);

  /// The scene's zoom: small inside the inline pill, 1 at full bleed.
  static const zoomInline = .42;

  /// At the inline zoom the strip looks this far above the line's centre.
  static const lookUp = 60.0;

  static double farY(double x) =>
      -40 +
      10 * math.sin(2 * math.pi * 1.3 * x + .6) +
      6 * math.sin(2 * math.pi * 3.1 * x + 1.9);
  static double midY(double x) =>
      10 +
      16 * math.sin(2 * math.pi * .9 * x + 2.2) +
      7 * math.sin(2 * math.pi * 2.4 * x + .3);
  static double nearY(double x) =>
      120 +
      34 * math.sin(2 * math.pi * .6 * x + 4.0) +
      10 * math.sin(2 * math.pi * 1.7 * x + 1.0);
  static double foreY(double x) =>
      250 - 60 * x + 12 * math.sin(2 * math.pi * 1.1 * x);

  static const mistX = [-.18, .18, .55, .92, 1.36];
  static const mistY = [0.0, 6, -4, 8, 2];
  static const trees = [
    (-.36, 30.0),
    (-.31, 22.0),
    (.10, 34.0),
    (.14, 24.0),
    (.56, 42.0),
    (.60, 30.0),
    (.64, 36.0),
    (.90, 26.0),
    (1.24, 38.0),
    (1.29, 28.0),
    (1.52, 32.0),
  ];
  static const flock = [
    (.40, -205.0, 9.0, 0.0),
    (.46, -192.0, 10.0, 1.7),
    (.35, -186.0, 11.0, 3.1),
  ];

  final _fill = Paint();
  final _bird = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _path = Path();

  static Color _c(int hex, [double a = 1]) => rgb(hex, a);

  /// A ridge filled down past the bottom of the view, its edge sampled every 8 pt.
  Path _ridge(
    double w,
    Rect vis,
    double cy,
    Offset off,
    double Function(double) y,
  ) {
    final p = _path..reset();
    final x0 = (vis.left / 8).floorToDouble() * 8;
    final x1 = vis.right;
    final h = vis.bottom;
    p.moveTo(x0, h + 300);
    var x = x0;
    while (x <= x1 + .1) {
      p.lineTo(x, cy + y((x - off.dx) / w) + off.dy);
      x += 8;
    }
    p
      ..lineTo(x1, h + 300)
      ..close();
    return p;
  }

  void _vertical(Canvas c, Path path, double top, double bottom, int a, int b) {
    c.drawPath(
      path,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, bottom), [
          _c(a),
          _c(b),
        ]),
    );
    _fill.shader = null;
  }

  void _radial(
    Canvas c,
    Rect oval,
    Offset center,
    double radius,
    List<Color> colors,
  ) {
    final stops = [
      for (var i = 0; i < colors.length; i++) i / (colors.length - 1),
    ];
    c.drawOval(
      oval,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.radial(center, radius, colors, stops),
    );
    _fill.shader = null;
  }

  /// The whole scene at full bleed; [open] and [full] place the layers, [t] drives the idle life.
  void scene(
    Canvas c,
    double w,
    double h,
    double cy,
    double open,
    double full,
    double t,
  ) {
    final rise = .1 * open + .9 * full;
    final k = 1 - rise;
    final side = (1 - open) * 26;
    Offset off(_Layer l) => Offset(side * l.$2, k * l.$1);
    final loopPhase = 2 * math.pi * t / _M.loop;

    // Zoom about the line: screen = cy + (natural − (cy + look)) · zoom.
    final zp = .12 * open + .88 * full;
    final zoom = _M.lerp(zoomInline, 1, zp);
    final look = -lookUp * (1 - zp);
    c
      ..save()
      ..translate(w / 2, cy)
      ..scale(zoom)
      ..translate(-w / 2, -(cy + look));
    final vis = Rect.fromLTWH(
      w / 2 - w / 2 / zoom - 40,
      cy + look - cy / zoom - 40,
      w / zoom + 80,
      h / zoom + 80,
    );

    // Sky
    final so = off(sky);
    c.drawRect(
      vis,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(
          Offset(0, so.dy),
          Offset(0, cy - 30 + so.dy),
          [
            _c(0x4F6F96),
            _c(0x8EA3C0),
            _c(0xE4B8A2),
            _c(0xF7D3A8),
            _c(0xFBE2BD),
          ],
          [0, .45, .78, .93, 1],
        ),
    );
    _fill.shader = null;

    // Sun and its glow
    final sunO = off(sun);
    final sunC = Offset(.70 * w + sunO.dx, cy - 175 + sunO.dy);
    final glowR = 150 * (1 + .06 * math.sin(2 * loopPhase));
    _radial(c, Rect.fromCircle(center: sunC, radius: glowR), sunC, glowR, [
      _c(0xFFE2A8, .55),
      _c(0xFFE2A8, .18),
      _c(0xFFE2A8, 0),
    ]);
    c.drawCircle(sunC, 24, _fill..color = _c(0xFFF5DE));

    // Birds
    final bo = off(birds);
    _bird.color = _c(0x4E3436, .7);
    for (var i = 0; i < flock.length; i++) {
      final b = flock[i];
      final bx = b.$1 * w + bo.dx + 8 * math.sin(loopPhase + i);
      final by = cy + b.$2 + bo.dy + 3 * math.sin(2 * loopPhase + i * 2);
      final wing = math.sin(b.$3 * loopPhase + b.$4);
      final p = _path
        ..reset()
        ..moveTo(bx - 7, by - 2 - 3 * wing)
        ..quadraticBezierTo(bx - 3, by - 4 - 2 * wing, bx, by)
        ..quadraticBezierTo(
          bx + 3,
          by - 4 - 2 * wing,
          bx + 7,
          by - 2 - 3 * wing,
        );
      c.drawPath(p, _bird);
    }

    // Far ridge and mist
    final fo = off(far);
    _vertical(
      c,
      _ridge(w, vis, cy, fo, farY),
      cy - 52 + fo.dy,
      cy + 60 + fo.dy,
      0xC48F88,
      0xA9736D,
    );
    for (var i = 0; i < 5; i++) {
      final mx = mistX[i] * w + fo.dx + 14 * math.sin(loopPhase + i * 2.1);
      final my = cy - 12 + fo.dy + mistY[i];
      c
        ..save()
        ..translate(mx, my)
        ..scale(1, .14);
      _radial(
        c,
        Rect.fromCircle(center: Offset.zero, radius: 120),
        Offset.zero,
        120,
        [_c(0xFFF1E4, .30), _c(0xFFF1E4, 0)],
      );
      c.restore();
    }

    // Mid ridge with cypresses
    final mo = off(mid);
    _fill.color = _c(0x5A322C);
    for (final (x, th) in trees) {
      final tx = x * w + mo.dx;
      final base = cy + midY(x) + mo.dy + 5;
      final tw = th * .24;
      final p = _path
        ..reset()
        ..moveTo(tx - tw / 2, base)
        ..quadraticBezierTo(tx - tw * .62, base - th * .62, tx, base - th)
        ..quadraticBezierTo(tx + tw * .62, base - th * .62, tx + tw / 2, base)
        ..close();
      c.drawPath(p, _fill);
    }
    _vertical(
      c,
      _ridge(w, vis, cy, mo, midY),
      cy - 10 + mo.dy,
      cy + 120 + mo.dy,
      0xA35E54,
      0x86483F,
    );

    // Near hill with the farmhouse
    final no = off(near);
    _vertical(
      c,
      _ridge(w, vis, cy, no, nearY),
      cy + 80 + no.dy,
      cy + 240 + no.dy,
      0x7A4036,
      0x5D2E27,
    );
    final hx = .30 * w + no.dx;
    final hb = cy + nearY(.30) + no.dy + 7;
    final windowC = Offset(hx + 4, hb - 6);
    _radial(c, Rect.fromCircle(center: windowC, radius: 22), windowC, 22, [
      _c(0xFFD58F, .45),
      _c(0xFFD58F, 0),
    ]);
    c.drawRect(
      Rect.fromLTWH(hx - 11, hb - 13, 22, 13),
      _fill..color = _c(0xE6BFA2),
    );
    final roof = _path
      ..reset()
      ..moveTo(hx - 14, hb - 12)
      ..lineTo(hx - 4, hb - 21)
      ..lineTo(hx + 14, hb - 21)
      ..lineTo(hx + 15, hb - 12)
      ..close();
    c
      ..drawPath(roof, _fill..color = _c(0x5A2B24))
      ..drawRect(
        Rect.fromLTWH(windowC.dx - 2, windowC.dy - 2.5, 4, 5),
        _fill..color = _c(0xFFD58F),
      );

    // Foreground and the road
    final fg = off(fore);
    _vertical(
      c,
      _ridge(w, vis, cy, fg, foreY),
      cy + 200 + fg.dy,
      h + fg.dy,
      0x4A2622,
      0x2F1714,
    );
    c
      ..drawPath(_road(w, cy, fg), _fill..color = _c(0xF2C9A4, .32))
      ..restore();

    // Vignette and a soft scrim behind the second line
    final r = math.max(w, h) * .62;
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.radial(
          Offset(w / 2, cy),
          r,
          [_c(0, 0), _c(0, 0), _c(0x1A0C08, .26)],
          [0, .5, 1],
        ),
    );
    _fill.shader = null;
    c
      ..save()
      ..translate(w / 2, cy)
      ..scale(1, .45);
    _radial(
      c,
      Rect.fromCircle(center: Offset.zero, radius: 210),
      Offset.zero,
      210,
      [_c(0x2A1410, .22 * full), _c(0x2A1410, 0)],
    );
    c.restore();
  }

  final _roadPath = Path();
  final _left = Float64List(50), _right = Float64List(50);

  /// A road winding down the foreground, widening towards the viewer.
  Path _road(double w, double cy, Offset off) {
    const x0 = .42;
    final p0 = Offset(x0 * w + off.dx, cy + foreY(x0) + off.dy + 3);
    final p3 = Offset(.58 * w + off.dx, p0.dy + 260);
    final p1 = Offset(.30 * w + off.dx, p0.dy + 80);
    final p2 = Offset(.80 * w + off.dx, p0.dy + 150);
    const n = 24;
    for (var i = 0; i <= n; i++) {
      final s = i / n;
      final a = (1 - s) * (1 - s) * (1 - s),
          b = 3 * (1 - s) * (1 - s) * s,
          cc = 3 * (1 - s) * s * s,
          d = s * s * s;
      final px = a * p0.dx + b * p1.dx + cc * p2.dx + d * p3.dx;
      final py = a * p0.dy + b * p1.dy + cc * p2.dy + d * p3.dy;
      final da = -3 * (1 - s) * (1 - s),
          db = 3 * (1 - s) * (1 - s) - 6 * (1 - s) * s;
      final dc = 6 * (1 - s) * s - 3 * s * s, dd = 3 * s * s;
      final tx = da * p0.dx + db * p1.dx + dc * p2.dx + dd * p3.dx;
      final ty = da * p0.dy + db * p1.dy + dc * p2.dy + dd * p3.dy;
      final len = math.max(.001, math.sqrt(tx * tx + ty * ty));
      final hw = .8 + 13 * s * s;
      _left[i * 2] = px - ty / len * hw;
      _left[i * 2 + 1] = py + tx / len * hw;
      _right[i * 2] = px + ty / len * hw;
      _right[i * 2 + 1] = py - tx / len * hw;
    }
    final p = _roadPath
      ..reset()
      ..moveTo(_left[0], _left[1]);
    for (var i = 1; i <= n; i++) {
      p.lineTo(_left[i * 2], _left[i * 2 + 1]);
    }
    for (var i = n; i >= 0; i--) {
      p.lineTo(_right[i * 2], _right[i * 2 + 1]);
    }
    return p..close();
  }
}
