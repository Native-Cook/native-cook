import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = InlinePillRevealMotion;

/// Inline Pill Reveal: the welcome screen of an invented slow-travel stays brand ("slowfield").
///
/// A flat terracotta screen with "Slow mornings," in Outfit. A caret blinks between the two words,
/// then a pill opens in that gap and pushes the words apart until they slide off both edges; the pill
/// drifts to the centre and grows into a full-bleed window. Inside it a sunrise over layered hills is
/// drawn in code (art.dart). "made yours" rises over the scene, then a Find your stay button; the
/// page dots move on. It holds, then plays back to the text line. Loop 8 s; frame 8 s equals frame 0.
///
/// Touch: drag sideways on the line (or anywhere once open) to scrub the reveal; release snaps open or
/// closed with the finger's speed; tap toggles. 2 s after the last touch it eases closed and the loop
/// starts again. Reduce Motion: the revealed screen still; a tap crossfades to the text line.
class InlinePillReveal extends StatefulWidget {
  const InlinePillReveal({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [InlinePillRevealMotion.loop]).
  final double? previewTime;

  @override
  State<InlinePillReveal> createState() => InlinePillRevealState();
}

class InlinePillRevealState extends State<InlinePillReveal>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final driver = InlinePillRevealDriver();
  final frame = InlinePillRevealFrame();
  late final _painter = _Painter(this, _repaint);
  EdgeInsets insets = EdgeInsets.zero;
  Size _size = Size.zero;

  // Pointer state.
  int? _pointer;
  bool _grabbing = false;
  Offset _start = Offset.zero, _last = Offset.zero;
  double _lastStamp = 0, _vx = 0;

  bool get auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  void initState() {
    super.initState();
    _computeFrame();
    if (!InlinePillRevealResources.ready) {
      InlinePillRevealResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(InlinePillReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) driver.reset();
    _computeFrame();
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reset();
    _computeFrame();
    _repaint.value++;
  }

  void _computeFrame() {
    final preview = widget.previewTime;
    if (preview != null) return _M.timeline(preview % _M.loop, frame);
    driver.frame(now, frame, auto: auto, reduced: reducedMotion);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (reducedMotion
          ? driver.fading(now)
          : (auto || driver.animating || driver.dragging));

  @override
  void onTick(double now, double dt) {
    if (!reducedMotion) {
      driver.clock = (driver.clock + dt) % _M.loop;
      if (_M.loop - driver.clock < 1e-9) driver.clock = 0;
    }
    _computeFrame();
    _repaint.value++;
  }

  /// Reduced motion: how much of the revealed scene shows.
  double get shown => reducedMotion ? driver.shownAmount(now) : 1;

  // MARK: touch

  double _stamp(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _start = _last = e.localPosition;
    _lastStamp = _stamp(e);
    _vx = 0;
    if (reducedMotion) return;
    if (!driver.accepts(_start.dy, _size.height / 2, frame)) return;
    _grabbing = true;
    driver.begin(now, frame);
    _changed();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final stamp = _stamp(e);
    final dt = stamp - _lastStamp;
    if (dt > 1e-4) {
      _vx = (e.localPosition.dx - _last.dx) / dt;
      _lastStamp = stamp;
    }
    _last = e.localPosition;
    if (reducedMotion || !_grabbing) return;
    final dx = e.localPosition.dx - _start.dx;
    if (dx.abs() > 6) driver.drag(dx, _size.width, now);
    _changed();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final moved = (e.localPosition - _start).distance;
    if (reducedMotion) {
      if (moved < 10) toggle();
      return;
    }
    if (!_grabbing) return;
    _grabbing = false;
    final dx = e.localPosition.dx - _start.dx;
    if (driver.end(dx, _vx, tap: moved < 8, width: _size.width, now: now))
      HapticFeedback.lightImpact();
    _changed();
  }

  /// A tap anywhere (also the semantics action): opens or closes the morning view.
  void toggle() {
    if (widget.previewTime != null) return;
    if (reducedMotion) {
      driver.toggleReduced(now);
      HapticFeedback.lightImpact();
      _changed();
      return;
    }
    driver.begin(now, frame);
    if (driver.end(0, 0, tap: true, width: math.max(_size.width, 1), now: now))
      HapticFeedback.lightImpact();
    _changed();
  }

  void _changed() {
    _computeFrame();
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(_M.page),
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Semantics(
            container: true,
            button: true,
            label: 'Slow mornings, made yours. Find your stay.',
            hint: 'Opens or closes the morning view.',
            onTap: toggle,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final InlinePillRevealState s;
  final _art = InlinePillRevealArt();
  final _rest = InlinePillRevealFrame();
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _arrow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _path = Path();

  static TextStyle _type(
    String family,
    double size,
    int hex, {
    double tracking = 0,
    double alpha = 1,
  }) => typeStyle(size, rgb(hex, alpha), family: family, kerning: tracking);

  static final _line = _type(
    _M.regular,
    _M.fontSize,
    _M.cream,
    tracking: _M.tracking,
  );
  static final _shadowLine = _type(
    _M.regular,
    _M.fontSize,
    0x2A1410,
    tracking: _M.tracking,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final w = math.max(1.0, size.width), h = math.max(1.0, size.height);
    final top = s.insets.top, bottom = s.insets.bottom;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_M.page));
    if (s.reducedMotion) {
      final shown = s.shown;
      _M.reveal(0, 0, _rest);
      paintGroup(
        canvas,
        Offset.zero & size,
        1 - shown,
        () => _draw(canvas, w, h, top, bottom, _rest),
      );
      paintGroup(
        canvas,
        Offset.zero & size,
        shown,
        () => _draw(canvas, w, h, top, bottom, s.frame),
      );
    } else {
      _draw(canvas, w, h, top, bottom, s.frame);
    }
    final grain = InlinePillRevealResources.grain;
    if (grain != null) {
      canvas.drawRect(
        Offset.zero & size,
        _fill
          ..color = const Color.fromRGBO(255, 255, 255, .045)
          ..shader = ImageShader(
            grain,
            TileMode.repeated,
            TileMode.repeated,
            Matrix4.diagonal3Values(.5, .5, 1).storage,
          ),
      );
      _fill.shader = null;
    }
  }

  /// Text with its baseline at [baseline], starting at [x].
  static void _put(Canvas c, TextPainter p, double x, double baseline) =>
      paintBaseline(c, p, x, baseline);

  void _draw(
    Canvas c,
    double w,
    double h,
    double top,
    double bottom,
    InlinePillRevealFrame f,
  ) {
    final cy = h / 2;
    final baseline = cy + _M.baselineDrop;
    final left = textPainter(_M.line1[0], _line);
    final right = textPainter(_M.line1[1], _line);
    final whole = textPainter(_M.line1.join(' '), _line);
    final wl = left.width, wr = right.width;
    final space = math.max(6.0, whole.width - wl - wr);
    final startX = (w - whole.width) / 2;
    final gapX = startX + wl + space / 2;

    // The pill: inline (width from the gap, drifting to the centre), then full bleed.
    final o = f.open;
    final inlineW = _M.lerp(0, w - 2 * _M.pillMargin, o);
    final inlineX = _M.lerp(gapX, w / 2, o);
    final inlineH = _M.lerp(_M.caretH, _M.pillH, _M.easeOut(_M.seg(o, 0, .2)));
    final inline = Rect.fromLTWH(
      inlineX - inlineW / 2,
      cy - inlineH / 2,
      inlineW,
      inlineH,
    );
    final full = f.full;
    final rect = Rect.fromLTWH(
      _M.lerp(inline.left, 0, full),
      _M.lerp(inline.top, 0, full),
      _M.lerp(inline.width, w, full),
      _M.lerp(inline.height, h, full),
    );

    // Words ride the pill's edges.
    final restHalf = space / 2 + _M.caretPart * f.part;
    final half = _M.lerp(restHalf, _M.wordGap, _M.easeOut(_M.seg(o, 0, .15)));
    final leftEnd = (o > 0 ? rect.left : gapX) - half;
    final rightStart = (o > 0 ? rect.right : gapX) + half;

    if (o > 0) {
      final dw = math.max(rect.width, _M.caretW);
      final drawn = Rect.fromLTWH(
        rect.center.dx - dw / 2,
        rect.top,
        dw,
        rect.height,
      );
      final radius = math.min(drawn.width, drawn.height) / 2 * (1 - full);
      final shape = RSuperellipse.fromRectAndRadius(
        drawn,
        Radius.circular(radius),
      );
      final lift = 1 - full;
      if (lift > .01) {
        c
          ..drawRSuperellipse(
            shape.shift(const Offset(0, 12)),
            _fill
              ..color = rgb(0x3A1A10, .20 * lift)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
          )
          ..drawRSuperellipse(
            shape.shift(const Offset(0, 2)),
            _fill
              ..color = rgb(0x3A1A10, .18 * lift)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
          );
        _fill.maskFilter = null;
      }
      c.save();
      if (full < 1) c.clipRSuperellipse(shape);
      _art.scene(c, w, h, cy, o, full, f.t);
      if (lift > .01) {
        // The window is recessed: a soft inner shadow along its rim.
        c.drawRSuperellipse(
          shape,
          _stroke
            ..shader = null
            ..strokeWidth = 6
            ..color = rgb(0x2A1208, .22 * lift)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
        _stroke.maskFilter = null;
      }
      c.restore();
      if (lift > .01) {
        c.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            drawn.deflate(.5),
            Radius.circular(math.max(0, radius - .5)),
          ),
          _stroke
            ..strokeWidth = 1
            ..color = const Color(0xFFFFFFFF)
            ..shader = ui.Gradient.linear(
              Offset(0, drawn.top),
              Offset(0, drawn.top + 20),
              [rgb(0xFFFFFF, .24 * lift), rgb(0xFFFFFF, 0)],
            ),
        );
        _stroke.shader = null;
      }
    }

    _put(c, left, leftEnd - wl, baseline);
    _put(c, right, rightStart, baseline);

    if (f.caret > .001) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            gapX - _M.caretW / 2,
            cy - _M.caretH / 2,
            _M.caretW,
            _M.caretH,
          ),
          const Radius.circular(_M.caretW / 2),
        ),
        _fill..color = rgb(_M.cream, f.caret),
      );
    }

    // Second line over the scene.
    final made = textPainter(_M.line2[0], _line);
    final yours = textPainter(_M.line2[1], _line);
    final line2 = textPainter(_M.line2.join(' '), _line);
    final l2Start = (w - line2.width) / 2;
    final l2Space = math.max(6.0, line2.width - made.width - yours.width);
    for (var i = 0; i < 2; i++) {
      final x = i == 0 ? l2Start : l2Start + made.width + l2Space;
      final a = f.wordIn[i] * (1 - f.wordOut[i]);
      if (a < .001) continue;
      final dy = 18 * (1 - f.wordIn[i]) + 10 * f.wordOut[i];
      final word = i == 0 ? made : yours;
      final shadow = textPainter(_M.line2[i], _shadowLine);
      final box = Rect.fromLTWH(x, baseline + dy - 50, word.width, 70);
      paintGroup(
        c,
        box,
        a * .55,
        () => _put(c, shadow, x, baseline + dy + 2),
        blur: 10,
      );
      paintGroup(c, box, a, () => _put(c, word, x, baseline + dy));
    }

    _chrome(c, w, h, top, bottom, f);
  }

  /// Brand mark, Skip, page dots and the call to action.
  void _chrome(
    Canvas c,
    double w,
    double h,
    double top,
    double bottom,
    InlinePillRevealFrame f,
  ) {
    final markY = top + 24;
    // Sun mark: a half sun on a horizon line.
    _fill.color = rgb(_M.cream);
    final sun = _path
      ..reset()
      ..addArc(
        Rect.fromCircle(center: Offset(32, markY + 3), radius: 7),
        math.pi,
        math.pi,
      )
      ..close();
    c
      ..drawPath(sun, _fill)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(22, markY + 5, 20, 1.8),
          const Radius.circular(.9),
        ),
        _fill,
      );
    _put(
      c,
      textPainter(_M.brand, _type(_M.medium, 18, _M.cream, tracking: .2)),
      48,
      markY + 6,
    );
    final skip = textPainter(
      _M.skip,
      _type(_M.regular, 15, _M.cream, alpha: .8),
    );
    _put(c, skip, w - 24 - skip.width, markY + 5);

    // Page dots.
    final dotY = h - bottom - 26;
    final w0 = 6 + 14 * (1 - f.dots), w1 = 6 + 14 * f.dots, w2 = 6.0;
    var x = (w - (w0 + w1 + w2 + 16)) / 2;
    for (var i = 0; i < 3; i++) {
      final act = i == 0 ? 1 - f.dots : (i == 1 ? f.dots : 0.0);
      final dw = i == 0 ? w0 : (i == 1 ? w1 : w2);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, dotY - 3, dw, 6),
          const Radius.circular(3),
        ),
        _fill..color = rgb(_M.cream, .45 + .55 * act),
      );
      x += dw + 8;
    }

    // Call to action.
    final a = f.ctaIn * (1 - f.ctaOut);
    if (a <= .001) return;
    final dy = 16 * (1 - f.ctaIn) + 10 * f.ctaOut;
    final rect = Rect.fromLTWH(24, h - bottom - 84 - 27 + dy, w - 48, 54);
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(27),
    );
    paintGroup(c, rect.inflate(40), a, () {
      c
        ..drawRSuperellipse(
          shape.shift(const Offset(0, 6)),
          _fill
            ..color = rgb(0x140805, .25)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
        )
        ..drawRSuperellipse(
          shape,
          _fill
            ..color = rgb(_M.cream)
            ..maskFilter = null,
        );
      final label = textPainter(_M.cta, _type(_M.medium, 17, _M.ink));
      final lw = label.width;
      final gx = rect.center.dx - (lw + 10 + 14) / 2;
      _put(c, label, gx, rect.center.dy + 6);
      final ax = gx + lw + 10, ay = rect.center.dy;
      final arrow = _path
        ..reset()
        ..moveTo(ax, ay)
        ..lineTo(ax + 14, ay)
        ..moveTo(ax + 9, ay - 5)
        ..lineTo(ax + 14, ay)
        ..lineTo(ax + 9, ay + 5);
      c.drawPath(arrow, _arrow..color = rgb(_M.ink));
    });
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
