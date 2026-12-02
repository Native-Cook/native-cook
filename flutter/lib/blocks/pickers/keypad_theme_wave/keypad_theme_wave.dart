import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'driver.dart';
import 'motion.dart';

typedef _M = KeypadThemeWaveModel;

/// Keypad Theme Wave — the theme step of an invented calculator app's onboarding ("tallo").
///
/// A cream page with a preview card of the calculator (display, a 4 × 5 keypad of round keys, the wordmark),
/// a strip of striped swatches whose centred one is the selection, "Customize your calculator", a line of
/// help and a dark Continue button. When the selection changes the new theme sweeps across the card: a
/// circle from the corner the swatch came from reveals the card, and the keys follow on anti-diagonals, each
/// draining into its centre, standing as a hollow ring, then blooming in the new colours.
///
/// [autoPlay]: a 10 s loop Classic → Marigold → Lilac → Mint → Classic. Drag or flick the strip, tap a
/// swatch, tap the keys to calculate (the tag deletes a digit); 2 s after the last touch the display
/// clears, the strip glides home and the loop restarts. Reduce Motion: no loop, a change cross-fades in
/// 0.25 s.
class KeypadThemeWave extends StatefulWidget {
  const KeypadThemeWave({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<KeypadThemeWave> createState() => _KeypadThemeWaveState();
}

class _KeypadThemeWaveState extends State<KeypadThemeWave>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = KeypadThemeWaveDriver();
  final _repaint = ValueNotifier(0);
  late final _painter = _KeypadThemeWavePainter(this, _repaint);
  final _previewScene = KeypadThemeWaveScene();
  final _previewChanges = <KeypadThemeWaveChange>[];
  KeypadThemeWaveGeo? _geo;
  KeypadThemeWaveScene? _scene;

  double _liveUntil = -1;
  int? _pointer;
  KeypadThemeWaveGrabKind _grab = KeypadThemeWaveGrabKind.none;
  int _row = 0, _col = 0;
  Offset _start = Offset.zero;
  VelocityTracker? _velocity;
  int _applied = _M.home;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  /// What is drawn now (for tests).
  KeypadThemeWaveScene get scene => _sceneNow();

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || now < _liveUntil || driver.dragging || _pointer != null);

  KeypadThemeWaveScene _sceneNow() {
    final p = widget.previewTime;
    if (p != null) {
      _M.autoScene(p % _M.loop, _previewScene, _previewChanges);
      return _previewScene;
    }
    return _scene ??= driver.frame(now, auto: _auto, reduced: reducedMotion);
  }

  @override
  void onTick(double now, double dt) {
    _scene = driver.frame(now, auto: _auto, reduced: reducedMotion);
    _present();
  }

  void _present() {
    if (driver.applied != _applied && mounted)
      setState(() => _applied = driver.applied);
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reset();
    _scene = null;
  }

  @override
  void didUpdateWidget(KeypadThemeWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime) {
      driver.reset();
      _scene = null;
    }
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _wake() {
    _liveUntil = now + 1.8;
    _scene = driver.frame(now, auto: _auto, reduced: reducedMotion);
    _present();
    wake();
  }

  void _step(int by) {
    if (widget.previewTime != null) return;
    if (driver.tapSwatch(by, now, _auto, reducedMotion))
      HapticFeedback.lightImpact();
    _wake();
  }

  void _down(PointerDownEvent e) {
    final g = _geo;
    if (g == null || widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _grab = g.hit(_start.dx, _start.dy);
    switch (_grab) {
      case KeypadThemeWaveGrabKind.strip:
        driver.beginDrag(now, _auto, reducedMotion);
      case KeypadThemeWaveGrabKind.key:
        _row = g.hitRow;
        _col = g.hitCol;
        driver.pressDown(_row, _col, now, _auto);
      case KeypadThemeWaveGrabKind.delete:
        driver.touch(now, _auto);
      default:
        break;
    }
    _wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    if (_grab == KeypadThemeWaveGrabKind.strip) {
      if (driver.drag(e.localPosition.dx - _start.dx, now))
        HapticFeedback.selectionClick();
      _wake();
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final g = _geo!;
    final moved = (e.localPosition - _start).distance;
    final cancelled = e is PointerCancelEvent;
    switch (_grab) {
      case KeypadThemeWaveGrabKind.strip:
        if (moved < 8 || cancelled) {
          driver.cancelDrag(now);
          if (!cancelled) {
            final d = g.swatchOffset(
              e.localPosition.dx,
              driver.scroll(now, reducedMotion),
            );
            if (d != 0 && driver.tapSwatch(d, now, _auto, reducedMotion))
              HapticFeedback.lightImpact();
          }
        } else {
          final vx = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0.0;
          if (driver.endDrag(vx, now, reducedMotion))
            HapticFeedback.lightImpact();
        }
      case KeypadThemeWaveGrabKind.key:
        if (moved < 14 && !cancelled) {
          driver.pressKey(_row, _col, now);
          HapticFeedback.lightImpact();
        }
      case KeypadThemeWaveGrabKind.delete:
        if (moved < 14 && !cancelled) {
          driver.backspace(now);
          HapticFeedback.lightImpact();
        }
      default:
        break;
    }
    _grab = KeypadThemeWaveGrabKind.none;
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final g = _geo;
        if (g == null ||
            g.w != size.width ||
            g.h != size.height ||
            g.top != pad.top ||
            g.bottom != pad.bottom) {
          _geo = KeypadThemeWaveGeo(
            math.max(1, size.width),
            math.max(1, size.height),
            pad.top,
            pad.bottom,
          );
        }
        return Semantics(
          label:
              'Customize your calculator. Theme ${_M.themes[_applied].name}.',
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Next theme'): () => _step(1),
            const CustomSemanticsAction(label: 'Previous theme'): () =>
                _step(-1),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: RepaintBoundary(
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
          ),
        );
      },
    );
  }
}

class _KeypadThemeWavePainter extends CustomPainter {
  _KeypadThemeWavePainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final _KeypadThemeWaveState state;

  static const page = 0xFAF6F0, ink = 0x2A2622, muted = 0x77716A;
  static const title = ['Customize', 'your calculator'];
  static const subtitle = 'Swipe the strip to pick colors you love.';
  static const cta = 'Continue';

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _shadow = Paint();
  final _clip = Path();
  final _look = KeypadThemeWaveLook();
  final _itemI = List<int>.filled(40, 0);
  final _itemD = List<double>.filled(40, 0);

  KeypadThemeWaveGeo? _cached;
  late RSuperellipse _card;
  late Shader _fadeL, _fadeR;
  late final Path _tag = _buildTag();
  late final Path _cross = Path()
    ..moveTo(-1, -2.6)
    ..lineTo(4.2, 2.6)
    ..moveTo(4.2, -2.6)
    ..lineTo(-1, 2.6);

  static Path _buildTag() => Path()
    ..moveTo(-10, 0)
    ..lineTo(-5, -6.5)
    ..lineTo(8, -6.5)
    ..quadraticBezierTo(9.5, -6.5, 9.5, -5)
    ..lineTo(9.5, 5)
    ..quadraticBezierTo(9.5, 6.5, 8, 6.5)
    ..lineTo(-5, 6.5)
    ..close();

  void _prepare(KeypadThemeWaveGeo g) {
    if (identical(g, _cached)) return;
    _cached = g;
    final rect = Rect.fromLTWH(g.cardX, g.cardTop, g.cardW, g.cardH);
    _card = RSuperellipse.fromRectAndRadius(rect, const Radius.circular(26));
    final right = g.cardX + g.cardW;
    _fadeL = ui.Gradient.linear(Offset(g.cardX, 0), Offset(g.cardX + 30, 0), [
      rgb(page),
      rgb(page, 0),
    ]);
    _fadeR = ui.Gradient.linear(Offset(right - 30, 0), Offset(right, 0), [
      rgb(page, 0),
      rgb(page),
    ]);
  }

  /// Text centred vertically on [y], its [anchor] (0 leading, .5 centre, 1 trailing) at [x].
  static void _text(
    Canvas c,
    String s,
    double size,
    FontWeight weight,
    int hex,
    double alpha,
    double x,
    double y, {
    double anchor = 0,
    double tracking = 0,
  }) {
    if (alpha <= .004) return;
    final a = (alpha * 32).roundToDouble() / 32;
    final p = textPainter(
      s,
      typeStyle(size, rgb(hex, a), weight: weight, kerning: tracking),
    );
    p.paint(c, Offset(x - anchor * p.width, y - p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = state._geo;
    if (g == null) return;
    _prepare(g);
    final s = state._sceneNow();
    _fill
      ..color = rgb(page)
      ..maskFilter = null;
    canvas.drawRect(Offset.zero & size, _fill);
    _cardLayer(canvas, g, s);
    _keys(canvas, g, s);
    _strip(canvas, g, s);
    _copy(canvas, g);
  }

  void _cardLayer(Canvas c, KeypadThemeWaveGeo g, KeypadThemeWaveScene s) {
    _shadow
      ..color = rgb(0, .08)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15);
    c.drawRSuperellipse(_card.shift(const Offset(0, 14)), _shadow);
    _shadow
      ..color = rgb(0, .06)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    c.drawRSuperellipse(_card.shift(const Offset(0, 1)), _shadow);

    c.save();
    c.clipRSuperellipse(_card);
    _cardFace(c, g, s, _M.themes[s.base]);
    for (final ch in s.changes) {
      if (s.now < ch.at) continue;
      final tau = s.now - ch.at;
      final theme = _M.themes[ch.to];
      if (s.reduced) {
        final o = _M.easeInOutCubic(math.min(1, tau / _M.reducedDur));
        paintGroup(c, _card.outerRect, o, () => _cardFace(c, g, s, theme));
        continue;
      }
      final p = _M.reveal(tau);
      if (p <= 0) continue;
      final ox = g.cornerX(ch.dir), oy = g.cornerY;
      final r = p * g.revealMax;
      c.save();
      _clip
        ..reset()
        ..addOval(Rect.fromCircle(center: Offset(ox, oy), radius: r));
      c.clipPath(_clip);
      _cardFace(c, g, s, theme);
      // A soft light band just inside the moving edge, gone as the reveal completes.
      final rim = 1 - _M.seg(tau, _M.revealDur * .6, _M.revealDur);
      if (rim > 0 && r > 6) {
        _stroke
          ..color = rgb(0xFFFFFF, .22 * rim)
          ..strokeWidth = 8
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
        c.drawCircle(Offset(ox, oy), r - 6, _stroke);
        _stroke.maskFilter = null;
      }
      c.restore();
    }
    c.restore();
  }

  /// One theme's card: background, display and wordmark.
  void _cardFace(
    Canvas c,
    KeypadThemeWaveGeo g,
    KeypadThemeWaveScene s,
    KeypadThemeWaveTheme t,
  ) {
    _fill.color = rgb(t.bg);
    c.drawRect(_card.outerRect, _fill);
    final size = s.display.length > 7 ? 34.0 : 40.0;
    _text(
      c,
      s.display,
      size,
      FontWeight.w500,
      t.display,
      1,
      g.displayRight,
      g.displayY,
      anchor: 1,
      tracking: -.5,
    );
    // The delete tag: a label shape pointing left with a small cross.
    c.save();
    c.translate(g.cx + 134, g.displayY);
    _stroke
      ..color = rgb(t.display, .45)
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.butt;
    c.drawPath(_tag, _stroke);
    _stroke.strokeCap = StrokeCap.round;
    c.drawPath(_cross, _stroke);
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    c.restore();
    // The wordmark in the keypad's empty cell.
    final px = g.keyX(0), py = g.keyY(3);
    _text(
      c,
      'tallo',
      13,
      FontWeight.w800,
      t.display,
      .45,
      px,
      py - 4,
      anchor: .5,
      tracking: -.3,
    );
    _text(
      c,
      'CALC',
      7.5,
      FontWeight.w600,
      t.display,
      .4,
      px + .8,
      py + 8,
      anchor: .5,
      tracking: 1.6,
    );
  }

  static (double, FontWeight) _labelFont(String s, int role) {
    if (s == 'AC') return (16, FontWeight.w600);
    if (role == 2) return (23, FontWeight.w500);
    if (role == 1) return (18, FontWeight.w500);
    return (21, FontWeight.w500);
  }

  void _keys(Canvas c, KeypadThemeWaveGeo g, KeypadThemeWaveScene s) {
    const big = _M.keyRadius;
    final l = _look;
    for (var r = 0; r < 4; r++) {
      for (var col = 0; col < 5; col++) {
        if (!_M.isKey(r, col)) continue;
        final role = _M.role(r, col);
        final st = _M.keyState(s, r, col);
        final from = _M.themes[st.$1], to = _M.themes[st.$2];
        _M.look(st.$3, s.reduced, l);
        final pr = _M.press(s.now - s.presses[r * 5 + col]);
        final label = _M.labels[r][col];
        final font = _labelFont(label, role);
        c.save();
        c.translate(g.keyX(col), g.keyY(r));
        final sc = l.scale * (1 - .09 * pr);
        c.scale(sc, sc);
        void put(int hex, double a) =>
            _text(c, label, font.$1, font.$2, hex, a, 0, 0, anchor: .5);
        if (s.reduced) {
          _fill.color = rgb(_M.mixHex(from.fill(role), to.fill(role), l.mix));
          c.drawCircle(Offset.zero, big, _fill);
          put(from.ink(role), 1 - l.mix);
          put(to.ink(role), l.mix);
        } else {
          if (l.oldR > .2) {
            _fill.color = rgb(from.fill(role));
            c.drawCircle(Offset.zero, l.oldR, _fill);
          }
          put(from.ink(role), l.oldLabel);
          if (l.ring > .004) {
            _stroke
              ..color = rgb(to.ring, l.ring)
              ..strokeWidth = 1.4;
            c.drawCircle(Offset.zero, big - .7, _stroke);
          }
          put(to.ring, l.ringLabel);
          if (l.newR > .2) {
            _fill.color = rgb(to.fill(role));
            c.drawCircle(Offset.zero, l.newR, _fill);
          }
          put(to.ink(role), l.newLabel);
        }
        if (pr > .004) {
          _fill.color = rgb(to.ink(role), .16 * pr);
          c.drawCircle(Offset.zero, big, _fill);
        }
        c.restore();
      }
    }
  }

  /// The swatch strip: an endless row of striped thumbnails, the centred one larger and framed.
  void _strip(Canvas c, KeypadThemeWaveGeo g, KeypadThemeWaveScene s) {
    final band = Rect.fromLTWH(g.cardX, g.stripY - 40, g.cardW, 80);
    c.save();
    c.clipRect(band);
    var n = 0;
    final count = _M.count.toDouble();
    for (var i = 0; i < _M.count; i++) {
      final d0 = _M.wrap(i - s.scroll);
      for (var k = -1; k <= 1; k++) {
        final d = d0 + k * count;
        if (_M.swatchX(d).abs() < g.cardW / 2 + 24) {
          _itemI[n] = i;
          _itemD[n] = d;
          n++;
        }
      }
    }
    // Farthest first (insertion sort: no allocation).
    for (var a = 1; a < n; a++) {
      final ii = _itemI[a], dd = _itemD[a];
      var b = a - 1;
      while (b >= 0 && _itemD[b].abs() < dd.abs()) {
        _itemI[b + 1] = _itemI[b];
        _itemD[b + 1] = _itemD[b];
        b--;
      }
      _itemI[b + 1] = ii;
      _itemD[b + 1] = dd;
    }
    for (var j = 0; j < n; j++) {
      final d = _itemD[j];
      final big = 1.0 - math.min(d.abs(), 1.0);
      final w = 32 + 12 * big, h = 30 + 12 * big, rad = 5 + 7 * big;
      final x = g.cx + _M.swatchX(d);
      final rect = Rect.fromLTWH(x - w / 2, g.stripY - h / 2, w, h);
      final shape = RSuperellipse.fromRectAndRadius(rect, Radius.circular(rad));
      if (big > .01) {
        _shadow
          ..color = rgb(0, .2 * big)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
        c.drawRSuperellipse(shape.shift(const Offset(0, 3)), _shadow);
      }
      final t = _M.themes[_itemI[j]];
      c.save();
      c.clipRSuperellipse(shape);
      var y = rect.top;
      for (var b = 0; b < 4; b++) {
        final f = b == 0 ? .34 : .22;
        _fill.color = rgb(switch (b) {
          0 => t.bg,
          1 => t.op,
          2 => t.fn,
          _ => t.digit,
        });
        c.drawRect(Rect.fromLTWH(rect.left, y, w, h * f + .5), _fill);
        y += h * f;
      }
      c.restore();
      if (big > .01) {
        _stroke
          ..color = rgb(0xFFFFFF, big)
          ..strokeWidth = 3;
        c.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            rect.deflate(1.5),
            Radius.circular(rad - 1.5),
          ),
          _stroke,
        );
      }
    }
    // The ends fade into the page.
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _fadeL;
    c.drawRect(Rect.fromLTWH(g.cardX, band.top, 30, 80), _fill);
    _fill.shader = _fadeR;
    c.drawRect(Rect.fromLTWH(g.cardX + g.cardW - 30, band.top, 30, 80), _fill);
    _fill.shader = null;
    c.restore();
  }

  void _copy(Canvas c, KeypadThemeWaveGeo g) {
    _text(
      c,
      title[0],
      32,
      FontWeight.w700,
      ink,
      1,
      g.cardX + 2,
      g.titleY,
      tracking: -.6,
    );
    _text(
      c,
      title[1],
      32,
      FontWeight.w700,
      ink,
      1,
      g.cardX + 2,
      g.titleY + 41,
      tracking: -.6,
    );
    _text(
      c,
      subtitle,
      15,
      FontWeight.w400,
      muted,
      1,
      g.cardX + 2,
      g.titleY + 84,
    );
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(g.cardX, g.buttonY - 27, g.cardW, 54),
      const Radius.circular(27),
    );
    _shadow
      ..color = rgb(0, .14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    c.drawRRect(pill.shift(const Offset(0, 6)), _shadow);
    _fill.color = rgb(ink);
    c.drawRRect(pill, _fill);
    _text(c, cta, 17, FontWeight.w600, page, 1, g.cx, g.buttonY, anchor: .5);
  }

  @override
  bool shouldRepaint(covariant _KeypadThemeWavePainter oldDelegate) => false;
}
