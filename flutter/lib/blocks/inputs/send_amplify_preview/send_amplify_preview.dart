import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = SendAmplifyPreviewMotion;
typedef _Pose = SendAmplifyPreviewPose;

/// Four independent message previews on one effect rail: concealed ink (Drift), gentle inflation
/// (Whisper), a loud pulse (Lift) and a sharp slam (Amplify). The 8 s film plays them in turn;
/// dragging over the preview (or straight on the rail) picks one and plays it, the send button
/// plays Amplify, the close button resets. The film returns 2.6 s after the last touch. Drawn on
/// Swift's 393 x 852 canvas, scaled to fit.
class SendAmplifyPreview extends StatefulWidget {
  const SendAmplifyPreview({
    super.key,
    this.autoPlay = false,
    this.previewTime,
  });

  static const loop = SendAmplifyPreviewMotion.loop;
  final bool autoPlay;

  /// Freezes the demonstration at an exact loop time.
  final double? previewTime;

  @override
  State<SendAmplifyPreview> createState() => SendAmplifyPreviewState();
}

class SendAmplifyPreviewState extends State<SendAmplifyPreview>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  double epoch = 0;
  double? lastTouch; // null = never
  final _captured = _Pose();
  double _eventStarted = -1e9;
  double releaseFocus = 3, _dragStartFocus = 3;
  int manualRow = 3;
  bool isDragging = false, manualActivated = false, manualLive = false;
  bool hasSelection = false;
  double _lastHaptic = -1e9;
  int _hapticIndex = 3;

  /// The pose drawn this frame.
  final pose = _Pose();
  final _target = _Pose();

  bool get _paused =>
      reducedMotion ||
      widget.previewTime != null ||
      (!widget.autoPlay && !manualLive);

  @override
  bool get moving => !_paused;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(SendAmplifyPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refresh();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _refresh();

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    // the idle task: 2.65 s after the last touch the manual preview lets go
    final touched = lastTouch;
    if (manualLive && !isDragging && touched != null && now - touched >= 2.65) {
      manualLive = false;
      manualActivated = false;
    }
    _refresh();
  }

  void _refresh() {
    _currentPose(pose, now);
    _frame.value++;
  }

  void _currentPose(_Pose out, double now) {
    if (reducedMotion) {
      out
        ..setRest()
        ..focus = manualRow.toDouble()
        ..railFocus = manualRow.toDouble()
        ..selection = hasSelection ? 1 : 0;
      return;
    }
    final preview = widget.previewTime;
    if (preview != null) {
      _M.loopPose(out, preview);
      return;
    }
    final touched = lastTouch;
    if (manualLive) {
      if (isDragging && !manualActivated) {
        out.copy(_captured);
        return;
      }
      final age = math.max(0.0, now - _eventStarted);
      _M.eventPose(_target, manualRow, age);
      out.mix(_captured, _target, _M.ease(age / .1));
      if (isDragging) return;
      final elapsed = touched == null ? 1e9 : now - touched;
      if (elapsed < 2.6) {
        _target.setRest();
        out.mix(out, _target, _M.ease((elapsed - 2) / .6));
        return;
      }
    }
    if (!widget.autoPlay) {
      out.setRest();
      return;
    }
    final time = touched == null ? now - epoch : now - touched - 2.6;
    _M.loopPose(out, time);
  }

  void _beginEvent(int row) {
    _currentPose(_target, now);
    _captured.copy(_target);
    manualRow = row;
    hasSelection = true;
    releaseFocus = row.toDouble();
    _eventStarted = now;
    manualActivated = true;
    manualLive = true;
    if (row != _hapticIndex && now - _lastHaptic > .12) {
      _hapticIndex = row;
      _lastHaptic = now;
      HapticFeedback.lightImpact();
    }
  }

  /// Picks an effect (0 Amplify ... 3 Drift) and plays it.
  void selectEffect(double focus) {
    _beginEvent(focus.roundToDouble().toInt());
    lastTouch = now;
    setState(() {});
    wake();
    _refresh();
  }

  void amplify() => selectEffect(0);

  void resetEffect() {
    _captured.setRest();
    releaseFocus = 3;
    manualRow = 3;
    hasSelection = false;
    manualActivated = false;
    lastTouch = null;
    epoch = now;
    manualLive = false;
    HapticFeedback.lightImpact();
    setState(() {});
    wake();
    _refresh();
  }

  // ------------------------------------------------------------ pointers

  static const _surface = Rect.fromLTWH(12, 184, 369, 330);
  static const _sendButton = Rect.fromLTWH(321, 717, 44, 44);
  static const _closeButton = Rect.fromLTWH(337, 441, 44, 44);

  double _scale = 1;
  Offset _origin = Offset.zero;
  int? _pointer;
  int _kind = 0; // 1 surface drag, 2 send, 3 close
  Offset _start = Offset.zero;

  Offset _stage(Offset p) => (p - _origin) / _scale;

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = _stage(e.localPosition);
    if (_sendButton.contains(p)) {
      _kind = 2;
    } else if (_closeButton.contains(p)) {
      _kind = 3;
    } else if (_surface.contains(p)) {
      _kind = 1;
    } else {
      return;
    }
    _pointer = e.pointer;
    _start = p;
    if (_kind == 1) _dragChanged(p);
  }

  void _dragChanged(Offset p) {
    if (!isDragging) {
      _currentPose(_captured, now);
      _dragStartFocus = _captured.focus;
      releaseFocus = _captured.focus.roundToDouble();
      manualActivated = false;
      isDragging = true;
      manualLive = true;
    }
    final translation = p - _start;
    final direct = _start.dx > 330;
    final target = direct
        ? (p.dy - 251) / 52
        : _dragStartFocus + translation.dy / 52;
    releaseFocus = math.min(3.0, math.max(0.0, target)).roundToDouble();
    final distance = math.max(translation.dy.abs(), translation.dx.abs());
    if (distance > 6 &&
        (!manualActivated || manualRow != releaseFocus.toInt())) {
      _beginEvent(releaseFocus.toInt());
    }
    lastTouch = now;
    wake();
    _refresh();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _kind != 1) return;
    _dragChanged(_stage(e.localPosition));
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = _stage(e.localPosition);
    switch (_kind) {
      case 1:
        if (!manualActivated) _beginEvent(releaseFocus.toInt());
        isDragging = false;
        lastTouch = now;
        setState(() {});
        wake();
        _refresh();
      case 2:
        if (_sendButton.contains(p)) amplify();
      case 3:
        if (_closeButton.contains(p)) resetEffect();
    }
    _kind = 0;
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_kind == 1) {
      isDragging = false;
      lastTouch = now;
      wake();
    }
    _kind = 0;
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        _scale = math.min(size.width / 393, size.height / 852);
        _origin = Offset(
          (size.width - 393 * _scale) / 2,
          (size.height - 852 * _scale) / 2,
        );
        Rect onScreen(Rect r) => Rect.fromLTWH(
          _origin.dx + r.left * _scale,
          _origin.dy + r.top * _scale,
          r.width * _scale,
          r.height * _scale,
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _cancel,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _StaticPainter()),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(painter: _Painter(this, _frame)),
              ),
              Positioned.fromRect(
                rect: onScreen(_surface),
                child: Semantics(
                  label: 'Message effect',
                  value: _M.names[manualRow],
                  increasedValue: manualRow < 3
                      ? _M.names[manualRow + 1]
                      : null,
                  decreasedValue: manualRow > 0
                      ? _M.names[manualRow - 1]
                      : null,
                  onIncrease: manualRow < 3
                      ? () => selectEffect(manualRow + 1.0)
                      : null,
                  onDecrease: manualRow > 0
                      ? () => selectEffect(manualRow - 1.0)
                      : null,
                ),
              ),
              Positioned.fromRect(
                rect: onScreen(_sendButton),
                child: Semantics(
                  button: true,
                  label: 'Preview amplify effect',
                  onTap: amplify,
                ),
              ),
              Positioned.fromRect(
                rect: onScreen(_closeButton),
                child: Semantics(
                  button: true,
                  label: 'Reset effect preview',
                  onTap: resetEffect,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- painting

void _toStage(Canvas canvas, Size size) {
  final s = math.min(size.width / 393, size.height / 852);
  canvas
    ..translate((size.width - 393 * s) / 2, (size.height - 852 * s) / 2)
    ..scale(s)
    ..clipRect(const Rect.fromLTWH(0, 0, 393, 852));
}

void _centred(Canvas canvas, TextPainter p, double cx, double cy) =>
    p.paint(canvas, Offset(cx - p.width / 2, cy - p.height / 2));

/// Background, the frosted conversation, the header controls, the composer and the rail's glass:
/// nothing here moves, so it is one picture per size.
class _StaticPainter extends CustomPainter {
  _StaticPainter() : super(repaint: PaintingBinding.instance.systemFonts);

  static ui.Picture? _picture;
  static Size? _size;
  static int _fonts = -1;
  static int _fontGeneration = 0;
  static bool _listening = false;

  @override
  void paint(Canvas canvas, Size size) {
    if (!_listening) {
      _listening = true;
      PaintingBinding.instance.systemFonts.addListener(() => _fontGeneration++);
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = rgb(0xD6D6E2));
    if (_picture == null || _size != size || _fonts != _fontGeneration) {
      _picture?.dispose();
      final recorder = ui.PictureRecorder();
      _draw(Canvas(recorder));
      _picture = recorder.endRecording();
      _size = size;
      _fonts = _fontGeneration;
    }
    canvas.save();
    _toStage(canvas, size);
    canvas.drawPicture(_picture!);
    canvas.restore();
  }

  static void _draw(Canvas c) {
    const stage = Rect.fromLTWH(0, 0, 393, 852);
    c.drawRect(
      stage,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 852),
          [
            rgb(0xC3BFC5),
            rgb(0xE9ECF4),
            rgb(0xDED9D7),
            rgb(0xD0C1BA),
            rgb(0xD6D6E2),
          ],
          const [0, .35, .54, .76, 1],
        ),
    );
    void blob(
      int hex,
      double a,
      double w,
      double h,
      double blur,
      double x,
      double y,
    ) {
      c.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        Paint()
          ..color = rgb(hex, a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }

    blob(0x8B8580, .23, 300, 170, 40, 150, 164);
    blob(0xCBDCF2, .33, 160, 180, 48, 322, 210);
    blob(0xF7F6FA, .45, 310, 185, 42, 151, 350);
    blob(0xBFAE9B, .23, 310, 150, 40, 225, 640);

    // the conversation, frosted far behind the preview
    c.saveLayer(
      stage,
      Paint()
        ..color = const Color.fromRGBO(255, 255, 255, .13)
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
    );
    final f = Paint();
    _SapIcons.chevronLeft(c, const Offset(26, 97), rgb(0x66737C));
    c.drawCircle(const Offset(196.5, 88), 17, f..color = rgb(0xBBC3C9));
    _centred(
      c,
      textPainter('NV', typeStyle(10, rgb(0x636E76), weight: FontWeight.w600)),
      196.5,
      88,
    );
    _centred(
      c,
      textPainter(
        'Nori Vale',
        typeStyle(12, rgb(0x555C61), weight: FontWeight.w500),
      ),
      196.5,
      117,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(26, 246, 194, 61),
        const Radius.circular(18),
      ),
      f..color = rgb(0xF9FAFA),
    );
    final bubble = textPainter(
      'A number for the\ngood days.',
      typeStyle(14, rgb(0x637078)),
    );
    bubble.paint(c, Offset(40, 254 + (42 - bubble.height) / 2));
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(239, 568, 128, 48),
        const Radius.circular(20),
      ),
      f..color = rgb(0xAABFCB),
    );
    _centred(
      c,
      textPainter('Saved that one.', typeStyle(13, rgb(0x637887))),
      303,
      592,
    );
    c
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(41, 329, 57, 5),
          const Radius.circular(2.5),
        ),
        f..color = rgb(0xA8B6BD, .65),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(40, 343, 105, 4),
          const Radius.circular(2),
        ),
        f..color = rgb(0xB7C1C4, .65),
      )
      ..restore();

    // the header
    _centred(
      c,
      textPainter('Send with feeling', typeStyle(17, rgb(0x777478))),
      196.5,
      93,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(87, 118, 220, 29),
        const Radius.circular(7),
      ),
      f..color = rgb(0x9EA0A9, .28),
    );
    final thumb = RRect.fromRectAndRadius(
      const Rect.fromLTWH(89, 120, 106, 25),
      const Radius.circular(6),
    );
    c
      ..drawRRect(
        thumb.shift(const Offset(0, 1)),
        Paint()
          ..color = rgb(0x000000, .06)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .75),
      )
      ..drawRRect(thumb, f..color = rgb(0xFFFFFF, .96));
    _centred(
      c,
      textPainter(
        'Bubble',
        typeStyle(11, rgb(0x343339), weight: FontWeight.w600),
      ),
      142,
      132.5,
    );
    _centred(
      c,
      textPainter(
        'Scene',
        typeStyle(11, rgb(0x343339), weight: FontWeight.w500),
      ),
      252,
      132.5,
    );

    // the composer: thin glass over the soft page
    final bar = RRect.fromRectAndRadius(
      const Rect.fromLTWH(24, 714, 345, 50),
      const Radius.circular(25),
    );
    c
      ..drawRRect(
        bar.shift(const Offset(0, 5)),
        Paint()
          ..color = rgb(0x5A6570, .06)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawRRect(bar, f..color = rgb(0xFFFFFF, .38))
      ..drawRRect(
        bar.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rgb(0xFFFFFF, .52),
      )
      ..drawCircle(const Offset(47, 739), 12, f..color = rgb(0x7C8A94, .09));
    _SapIcons.plus(c, const Offset(47, 739), rgb(0x78848C));
    _centred(
      c,
      textPainter('60', typeStyle(16, rgb(0x4F5A62), weight: FontWeight.w500)),
      84,
      739,
    );
    _centred(c, textPainter('Message', typeStyle(12, rgb(0x9AA4AB))), 142, 739);
    c
      ..drawCircle(
        const Offset(343, 741),
        16,
        Paint()
          ..color = rgb(0x3983D8, .18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      )
      ..drawCircle(const Offset(343, 739), 16, f..color = rgb(0x287AE0));
    _SapIcons.arrowUp(c, const Offset(343, 739), 16, const Color(0xFFFFFFFF));
    _centred(
      c,
      textPainter(
        'Preview only · no message is sent',
        typeStyle(10, rgb(0x8A9095)),
      ),
      196.5,
      789,
    );

    // the rail's glass, its dots and the close button
    final rail = RRect.fromRectAndRadius(
      const Rect.fromLTWH(338, 230, 42, 198),
      const Radius.circular(21),
    );
    c
      ..drawRRect(
        rail.shift(const Offset(0, 2)),
        Paint()
          ..color = rgb(0x000000, .035)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawRRect(rail, f..color = rgb(0xFFFFFF, .74))
      ..drawRRect(
        rail.deflate(.35),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = rgb(0xFFFFFF, .72),
      );
    for (var i = 0; i < 4; i++) {
      c.drawCircle(Offset(359, 251 + i * 52.0), 4.2, f..color = rgb(0xABA8B4));
    }
    c.drawCircle(const Offset(359, 463), 11, f..color = rgb(0x64626A));
    _SapIcons.xmark(c, const Offset(359, 463), const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(_StaticPainter old) => false;
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final SendAmplifyPreviewState state;
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final shown = state.pose;
    canvas.save();
    _toStage(canvas, size);
    _rail(canvas, shown);
    _preview(canvas, shown);
    canvas.restore();
  }

  void _rail(Canvas canvas, _Pose pose) {
    final label = typeStyle(8.2, rgb(0x89838F, .78), weight: FontWeight.w600);
    for (var i = 0; i < 4; i++) {
      if (i == pose.selected && pose.selection >= .5) continue;
      final p = textPainter(_M.names[i].toUpperCase(), label);
      p.paint(canvas, Offset(322 - p.width, 251 + i * 52 - p.height / 2));
    }
    if (pose.selection > 0) {
      final c = Offset(359, 251 + pose.railFocus * 52);
      final a = math.min(1.0, pose.selection);
      canvas.drawCircle(c, 12, _fill..color = rgb(0x087CFA, a));
      _SapIcons.arrowUp(canvas, c, 13, rgb(0xFFFFFF, a));
    }
  }

  void _preview(Canvas canvas, _Pose shown) {
    final pose = state.reducedMotion ? (_rest..setRest()) : shown;
    final scale = pose.scale;
    final angle = pose.rotation * math.pi / 180;
    final sy = scale * pose.stretch;
    final ca = math.cos(angle), sa = math.sin(angle);
    final width = 270 * scale * ca + 200 * sy * sa.abs();
    final cx = pose.right - width / 2 + 9 * scale * ca + 33 * sy * sa;
    final cy = pose.bodyY + 9 * scale * sa - 33 * sy * ca;

    // the impact: a soft trailing shadow, not a second sharp copy
    if (pose.impact > 0) {
      final ip = pose.impactProgress;
      final w = 63 + 47 * ip, h = 76 + 74 * ip;
      canvas
        ..save()
        ..translate(302 - 21 * ip, 259 + 5 * ip)
        ..scale(w / 132, h / 132)
        ..drawCircle(
          Offset.zero,
          66,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset.zero,
              62,
              [
                rgb(0x28212C, .34 * pose.impact),
                rgb(0x302837, .24 * pose.impact),
                rgb(0x302837, 0),
              ],
              const [0, .35, 1],
            ),
        )
        ..restore();
    }
    final numeralAlpha = 1 - pose.ink;
    if (numeralAlpha > 0) {
      final img = SendAmplifyPreviewArtwork.numeral;
      canvas
        ..save()
        ..translate(cx, cy)
        ..rotate(angle)
        ..scale(1, pose.stretch);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(
          center: Offset.zero,
          width: 296 * scale,
          height: 300 * scale,
        ),
        _image..color = Color.fromRGBO(0, 0, 0, numeralAlpha),
      );
      canvas.restore();
    }
    if (pose.ink > 0) {
      final img = SendAmplifyPreviewArtwork.ink;
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(
          center: Offset(pose.right - 23, pose.bodyY),
          width: 52,
          height: 54,
        ),
        _image..color = Color.fromRGBO(0, 0, 0, pose.ink),
      );
    }
    final a = shown.selection * .65;
    if (a > 0) {
      final p = textPainter(
        'SEND WITH ${_M.names[shown.selected].toUpperCase()}',
        typeStyle(
          8.2,
          rgb(0x68646E, (a * 50).round() / 50),
          weight: FontWeight.w600,
          kerning: .25,
        ),
      );
      p.paint(
        canvas,
        Offset(319 - p.width, 223 + shown.focus * 52 - p.height / 2),
      );
    }
  }

  static final _rest = _Pose();

  @override
  bool shouldRepaint(_Painter old) => false;
}

/// SF Symbols of the screen (chevron.left, plus, arrow.up, xmark) as strokes.
abstract final class _SapIcons {
  static final _p = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static void chevronLeft(Canvas c, Offset o, Color color) {
    _p
      ..color = color
      ..strokeWidth = 1.8;
    c
      ..drawLine(o.translate(3.2, -7), o.translate(-3.2, 0), _p)
      ..drawLine(o.translate(-3.2, 0), o.translate(3.2, 7), _p);
  }

  static void plus(Canvas c, Offset o, Color color) {
    _p
      ..color = color
      ..strokeWidth = 1.1;
    c
      ..drawLine(o.translate(-6, 0), o.translate(6, 0), _p)
      ..drawLine(o.translate(0, -6), o.translate(0, 6), _p);
  }

  static void arrowUp(Canvas c, Offset o, double size, Color color) {
    final k = size / 16;
    _p
      ..color = color
      ..strokeWidth = 2.1 * k;
    c
      ..drawLine(o.translate(0, 6.6 * k), o.translate(0, -6.6 * k), _p)
      ..drawLine(o.translate(-5.6 * k, -1 * k), o.translate(0, -6.6 * k), _p)
      ..drawLine(o.translate(5.6 * k, -1 * k), o.translate(0, -6.6 * k), _p);
  }

  static void xmark(Canvas c, Offset o, Color color) {
    _p
      ..color = color
      ..strokeWidth = 1.5;
    c
      ..drawLine(o.translate(-3.1, -3.1), o.translate(3.1, 3.1), _p)
      ..drawLine(o.translate(3.1, -3.1), o.translate(-3.1, 3.1), _p);
  }
}
