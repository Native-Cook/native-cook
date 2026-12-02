import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// A jelly blob with googly eyes on a flavoured room: 48 quadratic points with a glossy radial fill,
/// delayed googly pupils and three flavours (Lemon, Blueberry, Grape).
///
/// [autoPlay] runs an 8 s loop: a ghost finger traces a figure the eyes follow, and pokes at 1.6, 4.3
/// and 7.0 s squash the jelly, blink and change the flavour. A drag takes over the target (the pupils
/// follow it through a low-pass filter); a tap pokes. 2 s after the last touch control blends back to
/// the loop over 0.6 s. Reduce Motion: the rest frame, touches ignored, as in Swift.
class JellyGooglyMascot extends StatefulWidget {
  const JellyGooglyMascot({
    super.key,
    this.title = 'Poke the\njelly',
    this.autoPlay = true,
    this.previewTime,
  });

  final String title;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = JgmMotion.loop;

  @override
  State<JellyGooglyMascot> createState() => JellyGooglyMascotState();
}

class JellyGooglyMascotState extends State<JellyGooglyMascot>
    with SingleTickerProviderStateMixin, EngineClock {
  final motion = JgmMotion();
  final _preview = JgmFrame();
  final palette = JgmPalette();
  final _repaint = ValueNotifier(0);
  late JgmFrame frame = motion.current;

  bool _touching = false, _tapCandidate = false;
  double _touchBegan = 0, _manualUntil = -1;
  int? _pointer;
  Offset _downAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    motion.reset(0);
    _present();
  }

  @override
  void didUpdateWidget(JellyGooglyMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) motion.reset(now);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _touching = false;
      _pointer = null;
      _manualUntil = -1;
      motion.reset(now);
    }
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || _touching || now < _manualUntil);

  @override
  void onTick(double now, double dt) => _present();

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      JgmMotion.autoFrame(preview, _preview);
      frame = _preview;
    } else {
      frame = motion.frame(
        now,
        autoPlay: widget.autoPlay,
        reduced: reducedMotion,
      );
    }
    palette.update(frame.poke.flavour);
    _repaint.value++;
  }

  Offset _local(Offset p) {
    final size = context.size!;
    return Offset(p.dx - size.width / 2, p.dy - size.height / 2);
  }

  void _down(PointerDownEvent e) {
    if (reducedMotion || widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    motion.takeOver(now, autoPlay: widget.autoPlay);
    _touching = true;
    _touchBegan = now;
    _tapCandidate = true;
    _downAt = e.localPosition;
    motion.move(_local(e.localPosition), now);
    _manualUntil = now + 2.65;
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if ((e.localPosition - _downAt).distance > 10) _tapCandidate = false;
    motion.move(_local(e.localPosition), now);
    _manualUntil = now + 2.65;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    motion
      ..move(_local(e.localPosition), now)
      ..release(now);
    _touching = false;
    if (e is PointerUpEvent &&
        _tapCandidate &&
        now - _touchBegan <= .5 &&
        (e.localPosition - _downAt).distance <= 10) {
      motion.tap(now);
      HapticFeedback.lightImpact();
    }
    _manualUntil = now + 2.65;
    _present();
    wake();
  }

  /// The accessibility action: a poke in the middle of the jelly.
  void poke() {
    if (reducedMotion || widget.previewTime != null) return;
    motion
      ..takeOver(now, autoPlay: widget.autoPlay)
      ..move(Offset(frame.targetX, frame.targetY), now)
      ..release(now)
      ..tap(now);
    HapticFeedback.lightImpact();
    _manualUntil = now + 2.65;
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Semantics(
      label: 'A jelly blob with googly eyes. Drag to be watched, tap to poke.',
      onTap: poke,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: SizedBox.expand(
          child: CustomPaint(
            painter: _Painter(this, padding.top, padding.bottom, _repaint),
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.safeTop, this.safeBottom, Listenable repaint)
    : super(repaint: repaint);
  final JellyGooglyMascotState state;
  final double safeTop, safeBottom;

  static const _radius = 128.0;
  static const _black = Color(0xFF0B0B0F);
  static final _fill = Paint();
  static final _shadow = Paint()
    ..color = rgb(0x28143C, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
  static final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 26
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  static final _belly = Paint()
    ..color = rgb(0xFFFFFF, .35)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
  static final _gloss = Paint()
    ..color = rgb(0xFFFFFF, .8)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
  static final _ghostFill = Paint()..color = rgb(0xFFFFFF, .55);
  static final _ghostRing = Paint()
    ..color = rgb(0xFFFFFF, .9)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  static final _xs = List<double>.filled(48, 0),
      _ys = List<double>.filled(48, 0);
  static final _body = Path(), _eye = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final frame = state.frame;
    final palette = state.palette;
    canvas.drawRect(Offset.zero & size, _fill..color = palette.room);
    _header(canvas, size, palette.ink);
    _jelly(canvas, size, frame, palette);
    if (state.widget.autoPlay && !frame.manual) {
      final c = Offset(
        size.width / 2 + frame.targetX,
        size.height / 2 + frame.targetY,
      );
      canvas
        ..drawCircle(c, 16, _ghostFill)
        ..drawCircle(c, 16, _ghostRing);
    }
    _footer(canvas, size, frame.poke.flavour, palette.ink);
  }

  /// SwiftUI centres a Text's natural line box in its frame.
  static void _centred(
    Canvas canvas,
    TextPainter p,
    double x,
    double top,
    double height, {
    double anchor = 0,
  }) => p.paint(
    canvas,
    Offset(x - anchor * p.width, top + (height - p.height) / 2),
  );

  void _header(Canvas canvas, Size size, Color ink) {
    final top = safeTop + 8;
    _centred(
      canvas,
      textPainter(
        'blobby',
        typeStyle(20, ink, weight: FontWeight.w900, kerning: -.5),
      ),
      24,
      top,
      34,
    );
    _centred(
      canvas,
      textPainter(
        'Playground',
        typeStyle(14, ink.withValues(alpha: .6), weight: FontWeight.w600),
      ),
      size.width - 24,
      top,
      34,
      anchor: 1,
    );
    final style = typeStyle(46, ink, weight: FontWeight.w900, kerning: -1.8);
    var y = top + 34 + 14;
    for (final line in state.widget.title.split('\n')) {
      _centred(canvas, textPainter(line, style), 24, y - 3, 48);
      y += 48;
    }
  }

  void _footer(Canvas canvas, Size size, double flavour, Color ink) {
    final top = size.height - safeBottom - 24 - 32 - 32;
    for (var i = 0; i < 3; i++) {
      final distance = (flavour - i).abs();
      final wrapped = math.min(distance, 3 - distance);
      final opacity = 1 - JgmMotion.clamp(wrapped / .5);
      if (opacity <= .001) continue;
      final alpha = (opacity * 50).round() / 50;
      final p = textPainter(
        JgmPalette.names[i],
        typeStyle(
          30,
          ink.withValues(alpha: alpha),
          weight: FontWeight.w900,
          kerning: -.8,
        ),
      );
      p.paint(canvas, Offset(size.width / 2 - p.width / 2, top));
    }
    _centred(
      canvas,
      textPainter(
        'Drag to be watched · tap to poke',
        typeStyle(15, ink.withValues(alpha: .6), weight: FontWeight.w600),
      ),
      size.width / 2,
      top + 46,
      18,
      anchor: .5,
    );
  }

  static Rect _ellipse(double x, double y, double w, double h) =>
      Rect.fromLTWH(x, y, w, h);

  void _jelly(Canvas canvas, Size size, JgmFrame frame, JgmPalette palette) {
    const r = _radius;
    final cx = size.width / 2, cy = size.height / 2;
    final tx = frame.targetX, ty = frame.targetY;
    final squash = frame.poke.squash, blink = frame.poke.blink;
    final distance = math.sqrt(tx * tx + ty * ty);
    final lean = math.min(18.0, distance * .09);
    final ux = distance > .001 ? tx / distance : 0.0;
    final uy = distance > .001 ? ty / distance : 0.0;
    final ox = cx + ux * lean, oy = cy + uy * lean;
    final stretch = math.min(.08, distance / 2400);
    const w = math.pi * 2 / JgmMotion.loop;
    final time = frame.time;

    canvas.drawOval(
      _ellipse(
        cx - r * (.85 + squash),
        cy + r * .92,
        r * 2 * (.85 + squash),
        34,
      ),
      _shadow,
    );

    for (var i = 0; i < 48; i++) {
      final theta = i / 48 * math.pi * 2;
      final wave =
          1 +
          .045 * math.sin(3 * theta + 2 * w * time) +
          .03 * math.sin(5 * theta - 3 * w * time) +
          .02 * math.sin(2 * theta + w * time);
      var x = math.cos(theta) * r * wave;
      var y = math.sin(theta) * r * wave;
      final along = x * ux + y * uy;
      x += ux * along * stretch;
      y += uy * along * stretch;
      x *= 1 + squash;
      y = y * (1 - squash) + r * squash;
      _xs[i] = ox + x;
      _ys[i] = oy + y;
    }
    _body
      ..reset()
      ..moveTo((_xs[0] + _xs[1]) / 2, (_ys[0] + _ys[1]) / 2);
    for (var i = 1; i <= 48; i++) {
      final a = i % 48, b = (i + 1) % 48;
      _body.quadraticBezierTo(
        _xs[a],
        _ys[a],
        (_xs[a] + _xs[b]) / 2,
        (_ys[a] + _ys[b]) / 2,
      );
    }
    _body.close();
    _fill.shader = ui.Gradient.radial(
      Offset(ox - r * .35, oy - r * .4),
      r * 1.7,
      [palette.light, palette.deep],
      [.1, 1],
    );
    canvas.drawPath(_body, _fill);
    _fill.shader = null;

    canvas
      ..save()
      ..clipPath(_body)
      ..drawPath(_body, _rim..color = palette.deep.withValues(alpha: .35))
      ..drawOval(_ellipse(ox - r * .5, oy + r * .62, r, r * .3), _belly)
      ..restore();

    paintAbout(
      canvas,
      Offset(ox - r * .42, oy - r * .5),
      () => canvas.drawOval(
        _ellipse(ox - r * .62, oy - r * .64, r * .42, r * .22),
        _gloss,
      ),
      rotation: -28 * math.pi / 180,
    );

    final ex = ox + ux * lean * .6;
    final ey = oy - r * .12 + uy * lean * .6 + r * squash * .8;
    for (final side in const [-1.0, 1.0]) {
      final eyeX = ex + side * r * .4;
      final rx = r * .27 * (1 + squash);
      final ry = r * .31 * (1 - squash) * (1 - .92 * blink);
      final eye = _ellipse(eyeX - rx, ey - ry, rx * 2, ry * 2);
      canvas.drawOval(eye, _fill..color = const Color(0xFFFFFFFF));
      final dx = frame.pupilsX - (eyeX - cx);
      final dy = frame.pupilsY - (ey - cy);
      final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
      final reach = math.min(1.0, d / 120);
      final qx = eyeX + dx / d * rx * .42 * reach;
      final qy = ey + dy / d * ry * .42 * reach;
      const pr = r * .155;
      _eye
        ..reset()
        ..addOval(eye);
      canvas
        ..save()
        ..clipPath(_eye)
        ..drawOval(
          _ellipse(qx - pr, qy - pr * 1.1, pr * 2, pr * 2.2),
          _fill..color = _black,
        )
        ..drawOval(
          _ellipse(
            qx - pr * .35 - pr * .22,
            qy - pr * .45 - pr * .22,
            pr * .44,
            pr * .44,
          ),
          _fill..color = const Color(0xFFFFFFFF),
        )
        ..restore();
    }
    canvas.drawOval(
      _ellipse(
        ex - 6,
        ey + r * .3 - 4 * (1 - squash),
        12,
        9 * (1 - squash) + 2,
      ),
      _fill..color = _black,
    );
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.safeTop != safeTop || old.safeBottom != safeBottom;
}
