import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PopupBurnSearchMotion;

/// Popup Burn Search — SupperSeek 99, an invented retro "ask the kitchen" search on a deep-blue
/// desktop: a black slanted search bar with a cream search button, a red comic starburst behind it,
/// white answer pop-ups with lilac title bars, a dock with the app's name and a clock.
///
/// The pop-ups pile up, then burn away bottom first: a jagged front climbs each window, a char rim
/// and scorch sit above it, a four-layer comic flame crown boils at 12 fps, embers and ash rise and a
/// warm glow lights the desktop. Autoplay (9 s): type → burst → click → six windows → burn →
/// select-all and clear. Tap the search button to spawn the windows, tap a window to burn it,
/// long-press to burn them all; 2 s after the last touch the rest burns and the loop restarts.
/// Reduce Motion: the query, burst and six windows stand still; taps fade windows out and back in.
class PopupBurnSearch extends StatefulWidget {
  const PopupBurnSearch({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [PopupBurnSearchMotion.loop]).
  final double? previewTime;

  @override
  State<PopupBurnSearch> createState() => PopupBurnSearchState();
}

class PopupBurnSearchState extends State<PopupBurnSearch>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = PopupBurnSearchDriver();
  final frame = PopupBurnSearchFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _PopupBurnPainter(this, _repaint);

  Size _size = const Size(393, 852);
  double _liveUntil = -1;
  double? _downAt;
  Offset _downPos = Offset.zero;
  bool _longFired = false;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || now < _liveUntil || _downAt != null);

  @override
  void onReducedMotion(bool reduced) => driver.reset();

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _compute();
  }

  @override
  void didUpdateWidget(PopupBurnSearch old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) driver.reset();
    _compute();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _compute() {
    final preview = widget.previewTime;
    if (preview != null) {
      if (reducedMotion) {
        frame.make(PopupBurnSearchStory.shown(0), 0, true);
      } else {
        frame.make(PopupBurnSearchStory.base(), preview % _M.loop, false);
      }
      return;
    }
    driver.frame(frame, now, auto: _auto, reduced: reducedMotion);
  }

  @override
  void onTick(double now, double dt) {
    final down = _downAt;
    if (down != null && !_longFired && now - down >= .45) {
      _longFired = true;
      driver.takeOver(now, auto: _auto);
      if (driver.burnAll(now)) HapticFeedback.lightImpact();
    }
    _compute();
    _repaint.value++;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _downAt != null) return;
    _downAt = now;
    _downPos = e.localPosition;
    _longFired = false;
    driver.takeOver(now, auto: _auto);
    _liveUntil = now + 9;
    wake();
  }

  void _up(PointerUpEvent e) {
    if (_downAt == null) return;
    final held = _longFired;
    _downAt = null;
    driver.takeOver(now, auto: _auto);
    _liveUntil = now + 9;
    if (!held && (e.localPosition - _downPos).distance < 10) {
      final p = e.localPosition;
      if (_M.buttonHit(p, _size.width, _size.height)) {
        if (driver.search(now)) HapticFeedback.lightImpact();
      } else if (driver.burn(p, now, _size.width, _size.height)) {
        HapticFeedback.lightImpact();
      }
    }
    _compute();
    _repaint.value++;
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    _downAt = null;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    _painter
      ..top = pad.top
      ..bottom = pad.bottom;
    return ColoredBox(
      color: rgb(0x12306A),
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Semantics(
            label: 'SupperSeek 99. What should I cook tonight? Six answers.',
            hint:
                'Search shows the answers; tap one to burn it, or long-press to burn them all.',
            button: true,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerUp: _up,
              onPointerCancel: _cancel,
              child: CustomPaint(painter: _painter, size: _size),
            ),
          );
        },
      ),
    );
  }
}

TextStyle _sys(double size, Color color, FontWeight weight, [double k = 0]) =>
    TextStyle(
      fontFamily: systemFamily(size),
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: k,
    );

TextStyle _mono(double size, Color color) => TextStyle(
  fontFamily: 'Menlo',
  fontFamilyFallback: const ['Courier', 'monospace'],
  fontSize: size,
  fontWeight: FontWeight.bold,
  color: color,
);

class _PopupBurnPainter extends CustomPainter {
  _PopupBurnPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final PopupBurnSearchState state;
  double top = 0, bottom = 0;

  static final _white = rgb(0xFFFFFF);
  static final _styles = <Object, TextStyle>{};
  static TextStyle _s(Object key, TextStyle Function() make) =>
      _styles[key] ??= make();

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _path = Path();
  final _edge = Float64List(48);
  final _particles = Float64List(17 * _M.particleStride);
  late final _arrow = _poly(const [
    Offset(0, 0),
    Offset(0, 17),
    Offset(4.2, 13.2),
    Offset(7, 19.6),
    Offset(9.8, 18.4),
    Offset(7.1, 12.2),
    Offset(12.4, 12.2),
  ]);

  Size? _dotsSize;
  Float32List _dots = Float32List(0);
  Size? _bgSize;
  Shader? _bgLinear, _bgRadial;

  static Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

  void _text(
    Canvas c,
    String s,
    TextStyle style,
    double x,
    double y, {
    double anchor = 0,
  }) {
    final p = textPainter(s, style);
    p.paint(c, Offset(x - anchor * p.width, y - p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.frame;
    final w = math.max(1.0, size.width), h = math.max(1.0, size.height);
    _background(canvas, w, h);
    _dotGrid(canvas, w, h);
    _glows(canvas, f, w, h);
    _header(canvas, w);
    _dock(canvas, w, h);
    _searchBar(canvas, f, w, h);
    for (var i = 0; i < 6; i++) {
      _window(canvas, i, f, w, h);
    }
    if (!f.reduced) {
      for (var i = 0; i < 6; i++) {
        _flames(canvas, i, f, w, h);
      }
    }
    _cursor(canvas, f, w, h);
  }

  void _background(Canvas c, double w, double h) {
    _fill.color = _white;
    final r = Rect.fromLTWH(0, 0, w, h);
    if (_bgSize != r.size) {
      _bgSize = r.size;
      _bgLinear = ui.Gradient.linear(
        Offset.zero,
        Offset(w, h),
        [rgb(0x0B1C3A), rgb(0x1C4890), rgb(0x3F86E2)],
        const [0, .55, 1],
      );
      _bgRadial = ui.Gradient.radial(Offset(w * .95, h * .3), w * .8, [
        rgb(0x6FB6FF, .35),
        rgb(0x6FB6FF, 0),
      ]);
    }
    c
      ..drawRect(r, _fill..shader = _bgLinear)
      ..drawRect(r, _fill..shader = _bgRadial);
    _fill
      ..shader = null
      ..color = _white;
  }

  /// A faint desktop dot grid, 24 pt apart.
  void _dotGrid(Canvas c, double w, double h) {
    if (_dotsSize != Size(w, h)) {
      _dotsSize = Size(w, h);
      final pts = <double>[];
      for (double y = 12; y < h; y += 24) {
        for (double x = 12; x < w; x += 24) {
          pts
            ..add(x)
            ..add(y);
        }
      }
      _dots = Float32List.fromList(pts);
    }
    c.drawRawPoints(
      ui.PointMode.points,
      _dots,
      Paint()
        ..color = rgb(0xFFFFFF, .07)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.square
        ..isAntiAlias = false,
    );
  }

  void _glows(Canvas c, PopupBurnSearchFrame f, double w, double h) {
    if (f.reduced) return;
    for (var i = 0; i < 6; i++) {
      final a = f.burnAge[i];
      if (a < 0 || a >= _M.burnLength) continue;
      final r = _M.windowRect(i, w, h);
      final g = clamp01(_M.flameGrow(a));
      final cy = math.min(math.max(_M.burnFront(a, r), r.top), r.bottom);
      final center = Offset(r.center.dx, cy);
      c.drawCircle(
        center,
        150,
        Paint()
          ..shader = ui.Gradient.radial(center, 150, [
            rgb(0xFF7A1A, .28 * g),
            rgb(0xFF7A1A, 0),
          ]),
      );
    }
  }

  static const _pixelIcon = [
    '.###...',
    '#...#..',
    '#...#..',
    '#...#..',
    '.###...',
    '....##.',
    '.....##',
  ];

  void _header(Canvas c, double w) {
    final y = top + 22;
    _fill.color = rgb(0xFFE03D);
    for (var row = 0; row < _pixelIcon.length; row++) {
      final s = _pixelIcon[row];
      for (var col = 0; col < s.length; col++) {
        if (s.codeUnitAt(col) != 0x23) continue;
        c.drawRect(
          Rect.fromLTWH(20 + col * 2.0, y - 7 + row * 2.0, 2, 2),
          _fill,
        );
      }
    }
    _text(
      c,
      'SupperSeek 99',
      _s('title', () => _sys(15, _white, FontWeight.w700)),
      42,
      y,
    );
    _text(
      c,
      'v1.0',
      _s('ver', () => _mono(11, rgb(0xFFFFFF, .55))),
      w - 20,
      y,
      anchor: 1,
    );
  }

  void _dock(Canvas c, double w, double h) {
    final r = Rect.fromLTWH(16, h - bottom - 46, w - 32, 36);
    c
      ..drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(4)),
        _fill..color = rgb(0x0A1838, .6),
      )
      ..drawRect(
        Rect.fromLTWH(r.left + 4, r.top, r.width - 8, 1),
        _fill..color = rgb(0xFFFFFF, .12),
      );
    final box = Rect.fromLTWH(r.left + 12, r.center.dy - 5, 10, 10);
    c
      ..drawRect(
        box,
        _stroke
          ..color = rgb(0xFFFFFF, .8)
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.miter
          ..strokeCap = StrokeCap.butt,
      )
      ..drawRect(box.deflate(3), _fill..color = rgb(0xFFE03D));
    final label = _s('dock', () => _mono(11, rgb(0xFFFFFF, .8)));
    _text(c, 'SUPPERSEEK', label, r.left + 30, r.center.dy);
    _text(c, '7:42 PM', label, r.right - 12, r.center.dy, anchor: 1);
  }

  void _searchBar(Canvas c, PopupBurnSearchFrame f, double w, double h) {
    final cx = w / 2, y = _M.barY(h), bx = _M.buttonX(w);

    _text(
      c,
      'Ask the kitchen.',
      _s('hero', () => _sys(34, _white, FontWeight.w800)),
      cx - 164,
      y - 72,
    );

    // Starburst behind the button.
    if (f.burstScale > .001) {
      _M.burstPath(f.burstQ, _path);
      c
        ..save()
        ..translate(bx + 4, y + 2)
        ..rotate(f.burstAngle * math.pi / 180)
        ..scale(f.burstScale)
        ..drawPath(_path, _fill..color = rgb(0xEF3B55))
        ..restore();
    }

    // Bar body.
    _path
      ..reset()
      ..moveTo(cx - 166, y - 16)
      ..lineTo(cx + 104, y - 16)
      ..lineTo(cx + 112, y + 16)
      ..lineTo(cx - 158, y + 16)
      ..close();
    c.drawPath(_path, _fill..color = rgb(0x08080C));

    // Query, select-all highlight and caret.
    final x0 = cx - 148;
    final typed = _M.query.substring(0, f.typed);
    final style = f.selected
        ? _s('qSel', () => _sys(11, rgb(0x0B1A3A), FontWeight.w800, .3))
        : _s('q', () => _sys(11, _white, FontWeight.w800, .3));
    final tp = typed.isEmpty ? null : textPainter(typed, style);
    // SwiftUI measures a kerned run without the last glyph's trailing tracking.
    final tw = tp == null ? 0.0 : tp.width - .3;
    if (f.selected && tw > 0) {
      c.drawRect(
        Rect.fromLTWH(x0 - 3, y - 9, tw + 6, 18),
        _fill..color = rgb(0xFBF0D2),
      );
    }
    if (tp != null) tp.paint(c, Offset(x0, y - tp.height / 2));
    if (f.caret) {
      c.drawRect(
        Rect.fromLTWH(x0 + tw + 3, y - 6.5, 2, 13),
        _fill..color = _white,
      );
    }

    // Button: dips and darkens on the click.
    final by = y + 2 * f.press;
    _path
      ..reset()
      ..moveTo(bx - 37, by - 24)
      ..lineTo(bx + 25, by - 24)
      ..lineTo(bx + 37, by + 24)
      ..lineTo(bx - 25, by + 24)
      ..close();
    c.drawPath(_path, _fill..color = rgb(0xFBF0D2));
    if (f.press > 0) {
      c.drawPath(_path, _fill..color = rgb(0x000000, .12 * f.press));
    }
    c
      ..drawPath(
        _path,
        _stroke
          ..color = rgb(0x08080C)
          ..strokeWidth = 1
          ..strokeJoin = StrokeJoin.miter
          ..strokeCap = StrokeCap.butt,
      )
      ..drawCircle(
        Offset(bx - 2, by - 2),
        6.5,
        _stroke
          ..color = rgb(0x121212)
          ..strokeWidth = 2.2,
      )
      ..drawLine(
        Offset(bx + 2.8, by + 2.8),
        Offset(bx + 7, by + 7),
        _stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    _stroke.strokeCap = StrokeCap.butt;

    // Status line.
    _text(
      c,
      _M.statuses[f.status],
      _s('status', () => _mono(10, rgb(0xFFFFFF, .72))),
      cx - 160,
      y + 40,
    );
  }

  void _edgeLine(Path p, {double dy = 0, bool insideOnly = false, Rect? r}) {
    p.reset();
    var started = false;
    for (var k = 0; k < 24; k++) {
      final x = _edge[k * 2], y = _edge[k * 2 + 1];
      if (insideOnly &&
          !(x >= r!.left - 1 && x <= r.right + 1 && y > r.top - 1)) {
        continue;
      }
      if (!started) {
        p.moveTo(x, y + dy);
        started = true;
      } else {
        p.lineTo(x, y + dy);
      }
    }
  }

  void _window(Canvas c, int i, PopupBurnSearchFrame f, double w, double h) {
    final s = f.spawnAge[i], a = f.burnAge[i];
    if (s < 0 || a >= _M.burnLength) return;
    final r = _M.windowRect(i, w, h);
    var alpha = 1.0, scale = 1.0, ox = 0.0, oy = 0.0;
    if (f.reduced) {
      alpha = _M.seg(s, 0, .25) * (a >= 0 ? 1 - _M.seg(a, 0, .3) : 1);
    } else {
      alpha = _M.seg(s, 0, .06);
      scale = .55 + .45 * _M.easeOutBack(_M.seg(s, 0, .26));
      final settle = 1 - _M.easeOutCubic(_M.seg(s, 0, .3));
      ox = (_M.hash(i * 5.1 + 1) - .5) * 20 * settle;
      oy = (_M.hash(i * 5.1 + 2) - .5) * 16 * settle;
    }
    if (alpha <= .001) return;
    final burning = !f.reduced && a >= 0;
    if (burning) _M.edgePoints(i, a, r, _edge);

    final layered = alpha < 1;
    if (layered) {
      c.saveLayer(
        r.inflate(40),
        Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
      );
    } else {
      c.save();
    }
    c
      ..translate(r.center.dx + ox, r.center.dy + oy)
      ..scale(scale)
      ..translate(-r.center.dx, -r.center.dy);
    if (burning) {
      _path
        ..reset()
        ..moveTo(r.left - 2, r.top - 2)
        ..lineTo(r.right + 14, r.top - 2);
      for (var k = 23; k >= 0; k--) {
        _path.lineTo(_edge[k * 2], _edge[k * 2 + 1]);
      }
      _path.close();
      c.clipPath(_path);
    }
    c
      ..drawRect(r.shift(const Offset(5, 5)), _fill..color = rgb(0x071226, .4))
      ..drawRect(r, _fill..color = rgb(0xFBFBFE))
      ..drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, _M.titleH),
        _fill..color = rgb(0x6C63E6),
      )
      ..drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, 1),
        _fill..color = rgb(0x9A94FF),
      );
    _titleButtons(c, r);
    final lines = _M.answers[i];
    final answer = _s('answer', () => _sys(26, rgb(0x111118), FontWeight.w400));
    for (var k = 0; k < lines.length; k++) {
      _text(c, lines[k], answer, r.left + 16, r.top + _M.titleH + 30 + k * 30);
    }
    c.drawRect(
      r,
      _stroke
        ..color = rgb(0x1B1B3A, .4)
        ..strokeWidth = 1
        ..strokeJoin = StrokeJoin.miter,
    );
    if (burning) {
      // Scorch above the edge, a hard char rim on it, and the rest of the paper charring to black.
      final u = _M.easeInOutSine(_M.seg(a, .15, 1.6));
      final front = _M.burnFront(a, r);
      final reach = 26 + 30 * u;
      c.drawRect(
        Rect.fromLTWH(r.left, front - reach, r.width, reach + 20),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, front - reach),
            Offset(0, front),
            [rgb(0x6B3A16, 0), rgb(0x4A2410, .9)],
          ),
      );
      final char = .85 * _M.seg(a, .7, 1.5);
      if (char > 0) c.drawRect(r, _fill..color = rgb(0x120A06, char));
      _edgeLine(_path);
      c.drawPath(
        _path,
        _stroke
          ..color = rgb(0x1A0D06)
          ..strokeWidth = 14
          ..strokeJoin = StrokeJoin.miter,
      );
    }
    c.restore();
    if (burning) {
      var inside = 0;
      for (var k = 0; k < 24; k++) {
        final x = _edge[k * 2], y = _edge[k * 2 + 1];
        if (x >= r.left - 1 && x <= r.right + 1 && y > r.top - 1) inside++;
      }
      if (inside > 1) {
        _edgeLine(_path, dy: 1, insideOnly: true, r: r);
        c.drawPath(
          _path,
          _stroke
            ..color = rgb(0xFF8C1A)
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round,
        );
        _stroke.strokeJoin = StrokeJoin.miter;
      }
    }
  }

  void _titleButtons(Canvas c, Rect r) {
    final ink = rgb(0x1B1B3A);
    _stroke
      ..color = ink
      ..strokeJoin = StrokeJoin.miter
      ..strokeCap = StrokeCap.butt;
    for (var k = 0; k < 3; k++) {
      final b = Rect.fromLTWH(
        r.right - 4 - 10 - (2 - k) * 12,
        r.top + 4,
        10,
        10,
      );
      c
        ..drawRect(b, _fill..color = _white)
        ..drawRect(b.deflate(.5), _stroke..strokeWidth = 1);
      switch (k) {
        case 0:
          c.drawRect(
            Rect.fromLTWH(b.left + 2.5, b.bottom - 3.5, 5, 1.2),
            _fill..color = ink,
          );
        case 1:
          c.drawRect(Rect.fromLTWH(b.left + 2.5, b.top + 2.5, 5, 5), _stroke);
        default:
          _stroke.strokeWidth = 1.2;
          c
            ..drawLine(
              Offset(b.left + 2.5, b.top + 2.5),
              Offset(b.right - 2.5, b.bottom - 2.5),
              _stroke,
            )
            ..drawLine(
              Offset(b.right - 2.5, b.top + 2.5),
              Offset(b.left + 2.5, b.bottom - 2.5),
              _stroke,
            );
      }
    }
  }

  static const _flameColors = [0xA80F28, 0xE8203A, 0xFF8C1A, 0xFFE03D];

  void _flames(Canvas c, int i, PopupBurnSearchFrame f, double w, double h) {
    final a = f.burnAge[i];
    if (f.spawnAge[i] < 0 || a < 0 || a >= _M.burnLength) return;
    final r = _M.windowRect(i, w, h);
    if (_M.flameGrow(a) > .01) {
      for (var l = 0; l < 4; l++) {
        _M.flameContour(
          i,
          l,
          a,
          r,
          _path,
          dx: l == 0 ? 3 : 0,
          dy: l == 0 ? 3 : 0,
        );
        c.drawPath(_path, _fill..color = rgb(_flameColors[l]));
      }
    }
    final n = _M.embers(i, a, r, _particles);
    for (var k = 0; k < n; k++) {
      final o = k * _M.particleStride;
      final x = _particles[o], y = _particles[o + 1], s = _particles[o + 2];
      final angle = _particles[o + 3];
      _fill.color = rgb(_particles[o + 4].toInt(), _particles[o + 5]);
      final rect = Rect.fromLTWH(-s / 2, -s / 2, s, s);
      c
        ..save()
        ..translate(x, y);
      if (angle != 0) c.rotate(angle);
      c
        ..drawRect(rect, _fill)
        ..restore();
    }
  }

  void _cursor(Canvas c, PopupBurnSearchFrame f, double w, double h) {
    if (f.cursorAlpha <= .001) return;
    final k = 1.4 * f.cursorSquish;
    final layered = f.cursorAlpha < 1;
    final x = _M.buttonX(w) + f.cursorX, y = _M.barY(h) + f.cursorY;
    if (layered) {
      c.saveLayer(
        Rect.fromLTWH(x - 4, y - 4, 26, 36),
        Paint()..color = Color.fromRGBO(255, 255, 255, f.cursorAlpha),
      );
    } else {
      c.save();
    }
    c
      ..translate(x, y)
      ..scale(k)
      ..drawPath(_arrow, _fill..color = _white)
      ..drawPath(
        _arrow,
        _stroke
          ..color = rgb(0x08080C)
          ..strokeWidth = 1.6 / 1.4
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
    _stroke.strokeJoin = StrokeJoin.miter;
  }

  @override
  bool shouldRepaint(_PopupBurnPainter old) => false;
}
