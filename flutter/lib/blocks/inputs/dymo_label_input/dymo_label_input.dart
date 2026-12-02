import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'engine.dart';
import 'motion.dart';

export 'art.dart' show DymoLabelInputResources;

typedef _M = DymoLabelInputMotion;

abstract final class _S {
  static final ink = rgb(0x2B2722);
  static final muted = rgb(0x857867);
  static final card = rgb(0xFFFCF7);
  static final paper = rgb(0xF7F1E8);
  static final machine = rgb(0x3B5752);
  static const shade = 0x3C2814;
  static final background = rgb(0xEDE4D7);
  static const chip = 36.0;
  static const chipGap = 12.0;
}

/// Dymo Label Input, "Shelfwise · Label the jar": a handheld embossing label maker on the counter
/// under a pantry shelf. Typing turns its character wheel to each letter (a spin with a detent
/// click), the trigger is squeezed and the letter is pressed into glossy red tape; Return (or Cut)
/// snaps the cutter and the strip flies onto the jar of oats, where it sticks with a squash.
///
/// Touch: type in the field; or turn the wheel with a finger (detents, a tick each) and tap the
/// handle to press the letter under the head; tape colour chips re-colour the tape (0.25 s). With
/// [autoPlay], 2 s after the last touch (field closed, no strip in flight) the scene cross-fades to
/// the loop's first frame (0.8 s). Reduced motion: the rest frame, still; typed letters appear
/// pressed at once, the strip lands without flying.
class DymoLabelInput extends StatefulWidget {
  const DymoLabelInput({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [DymoLabelInputMotion.loop]).
  final double? previewTime;

  @override
  State<DymoLabelInput> createState() => DymoLabelInputState();
}

class DymoLabelInputState extends State<DymoLabelInput>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = DymoLabelInputEngine();
  final _repaint = ValueNotifier(0);
  final text = TextEditingController();
  final focus = FocusNode();
  final _previewPose = DymoLabelInputPose();
  bool _syncing = false;
  String _shown = '';
  int tape = 0;

  // The chip ring's spring (response 0.4, damping 0.75), in chip slots.
  int ring = 0;
  double _ringFrom = 0, _ringAt = -100;
  static final _ringK = springStiffness(.4);
  static final _ringSettle = springSettleTime(stiffness: _ringK, damping: .75);

  DymoLabelInputArt? _art;
  Object? _artKey;
  EdgeInsets insets = EdgeInsets.zero;

  // The machine gesture.
  bool _down = false, _turning = false;
  Offset _start = Offset.zero, _last = Offset.zero;
  VelocityTracker? _velocity;

  bool get _previewing => widget.previewTime != null;

  @override
  void initState() {
    super.initState();
    engine.setMode(auto: widget.autoPlay, reduced: false);
    text.addListener(_typed);
    focus.addListener(_focusChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (!DymoLabelInputResources.ready) {
      DymoLabelInputResources.load().then((_) {
        if (!mounted) return;
        _dropArt();
      });
    }
    _syncPreview();
  }

  @override
  void didUpdateWidget(DymoLabelInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      engine.setMode(
        auto: widget.autoPlay && !reducedMotion,
        reduced: reducedMotion,
      );
    }
    _syncPreview();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    text.dispose();
    focus.dispose();
    _art?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _fontsChanged() => _dropArt();

  void _dropArt() {
    _art?.dispose();
    _art = null;
    _artKey = null;
    _repaint.value++;
  }

  void _syncPreview() {
    final t = widget.previewTime;
    if (t == null) return;
    _setText(_M.word.substring(0, _M.loopText(t % _M.loop)));
  }

  void _setText(String value) {
    _shown = value;
    if (text.text == value) return;
    _syncing = true;
    text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _syncing = false;
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.setMode(auto: widget.autoPlay && !reduced, reduced: reduced);
    _repaint.value++;
  }

  @override
  bool get moving =>
      !_previewing && (engine.wantsFrames || now - _ringAt < _ringSettle);

  @override
  void onTick(double now, double dt) {
    final due = engine.step(EngineClock.liveStep(dt));
    if (due > 0) HapticFeedback.lightImpact();
    _applyPending();
    if ((engine.mode == DymoLabelInputMode.auto ||
            engine.mode == DymoLabelInputMode.still) &&
        ring != 0) {
      _moveRing(0);
    }
    _repaint.value++;
  }

  void _applyPending() {
    final t = engine.pendingText;
    if (t != null) {
      engine.pendingText = null;
      _setText(t);
    }
    final i = engine.pendingTape;
    if (i != null) {
      engine.pendingTape = null;
      if (tape != i) setState(() => tape = i);
    }
  }

  double get ringX {
    if (reducedMotion) return ring.toDouble();
    return spring(
      _ringFrom,
      ring.toDouble(),
      now - _ringAt,
      stiffness: _ringK,
      damping: .75,
    );
  }

  void _moveRing(int i) {
    _ringFrom = ringX;
    _ringAt = now;
    ring = i;
  }

  // MARK: actions

  void _typed() {
    if (_syncing || _previewing) return;
    final value = text.text;
    if (value == _shown) return;
    final clean = engine.type(value);
    _setText(clean);
    wake();
  }

  void _focusChanged() {
    engine.focused = focus.hasFocus;
    if (focus.hasFocus) engine.takeOver();
    wake();
  }

  void cut() {
    if (_previewing) return;
    if (engine.cut()) {
      HapticFeedback.mediumImpact();
      _setText('');
    }
    _repaint.value++;
    wake();
  }

  void pickTape(int i) {
    if (_previewing) return;
    engine.pickTape(i);
    _applyPending();
    setState(() => tape = i);
    _moveRing(i);
    HapticFeedback.selectionClick();
    wake();
  }

  /// The handle and trigger: right of the wheel, below the tape.
  void pressTrigger() {
    engine.takeOver();
    _applyPending();
    final t = engine.pressTrigger();
    if (t != null) _setText(t);
    wake();
  }

  // MARK: layout

  static Rect heroRect(Size size, EdgeInsets insets) => Rect.fromLTRB(
    20,
    insets.top + 120,
    size.width - 20,
    size.height - insets.bottom - 212,
  );

  DymoLabelInputGeo geo(Size size) =>
      DymoLabelInputGeo(size.width, size.height, heroRect(size, insets));

  DymoLabelInputArt art(Size size, double dpr) {
    final key = (size, insets, dpr, DymoLabelInputResources.ready);
    if (_art == null || _artKey != key) {
      _art?.dispose();
      _art = DymoLabelInputArt(geo(size), dpr);
      _artKey = key;
    }
    return _art!;
  }

  DymoLabelInputPose get pose {
    final t = widget.previewTime;
    if (t != null) return _M.loopPose(t % _M.loop, _previewPose);
    return engine.pose();
  }

  // MARK: machine gesture

  void _pointerDown(PointerDownEvent e, Offset origin) {
    if (_previewing || _down) return;
    _down = true;
    _turning = false;
    _start = _last = e.localPosition + origin;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    engine.touchDown();
    wake();
  }

  void _pointerMove(PointerMoveEvent e, Offset origin, DymoLabelInputGeo g) {
    if (!_down) return;
    final p = e.localPosition + origin;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    if (!_turning && (p - _start).distance >= 3) _turning = true;
    if (_turning && engine.turn(p, p - _last, g.wheel)) {
      HapticFeedback.selectionClick();
    }
    _last = p;
    _repaint.value++;
  }

  void _pointerUp(PointerEvent e, Offset origin, DymoLabelInputGeo g) {
    if (!_down) return;
    _down = false;
    final p = e.localPosition + origin;
    final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
    engine.release(p, v, g.wheel, turned: _turning);
    if (!_turning && (p - _start).distance < 8) {
      if (p.dx > g.wheelX + g.wheelR * .4 &&
          p.dy > g.wheelY - g.wheelR * .5 &&
          p.dy < g.wheelY + g.wheelR * 1.1) {
        pressTrigger();
      }
    }
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return ColoredBox(
      color: _S.background,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final hero = heroRect(size, insets);
          final g = geo(size);
          final fieldBottom = size.height - insets.bottom - 148;
          final lift = math.max(
            0.0,
            keyboard - (size.height - fieldBottom - 12),
          );
          return ClipRect(
            child: Transform.translate(
              offset: Offset(0, -lift),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _ScenePainter(this, dpr, _repaint),
                      size: Size.infinite,
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        insets.top + 6,
                        20,
                        insets.bottom + 12,
                      ),
                      child: _column(hero, g),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _column(Rect hero, DymoLabelInputGeo g) {
    final tapeName = text.text.isEmpty ? 'nothing yet' : text.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44,
          child: Row(
            children: [
              const SizedBox(
                width: 40,
                height: 40,
                child: CustomPaint(painter: _BackPainter()),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    'Shelfwise',
                    style: typeStyle(15, _S.ink, weight: FontWeight.w600),
                  ),
                ),
              ),
              Text(
                'Pantry · Shelf 2',
                style: typeStyle(13, _S.muted, weight: FontWeight.w500),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 36,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Label the jar',
              style: typeStyle(
                30,
                _S.ink,
                weight: FontWeight.w700,
                kerning: -.4,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 18,
          child: Text(
            'Pressed into 9 mm glossy tape',
            style: typeStyle(15, _S.muted),
          ),
        ),
        Expanded(
          child: Semantics(
            label:
                'Label maker. Tape reads $tapeName. Turn the wheel and tap the handle to press a letter.',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _pointerDown(e, hero.topLeft),
              onPointerMove: (e) => _pointerMove(e, hero.topLeft, g),
              onPointerUp: (e) => _pointerUp(e, hero.topLeft, g),
              onPointerCancel: (e) => _pointerUp(e, hero.topLeft, g),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        SizedBox(
          height: 64,
          child: Row(
            children: [
              Expanded(child: _field()),
              const SizedBox(width: 12),
              Semantics(
                button: true,
                label: 'Cut the label',
                child: _Press(
                  scale: .95,
                  onTap: cut,
                  child: const SizedBox(
                    width: 64,
                    height: 64,
                    child: CustomPaint(painter: _CutPainter()),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Text(
                'TAPE',
                style: typeStyle(
                  12,
                  _S.muted,
                  weight: FontWeight.w600,
                  kerning: .4,
                ),
              ),
              const Spacer(),
              _chips(),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          button: true,
          child: _Press(
            scale: .97,
            onTap: () {},
            child: SizedBox(
              height: 56,
              child: CustomPaint(
                painter: const _SavePainter(),
                child: Center(
                  child: Text(
                    'Save to pantry',
                    style: typeStyle(17, _S.paper, weight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _field() {
    final style = typeStyle(20, _S.ink, weight: FontWeight.w700, kerning: 2);
    return CustomPaint(
      painter: const _FieldPainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Label text',
              style: typeStyle(12, _S.muted, weight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Semantics(
              label: 'Label text',
              textField: true,
              child: Stack(
                children: [
                  ListenableBuilder(
                    listenable: text,
                    builder: (context, _) => text.text.isEmpty
                        ? Text(
                            'TYPE A LABEL',
                            style: style.copyWith(color: rgb(0xBDAF9E)),
                            maxLines: 1,
                          )
                        : const SizedBox.shrink(),
                  ),
                  EditableText(
                    controller: text,
                    focusNode: focus,
                    maxLines: 1,
                    style: style,
                    cursorColor: dymoColor(_M.tapes[tape]),
                    backgroundCursorColor: _S.muted,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      cut();
                      // Return cuts and keeps the keyboard up for the next label.
                      focus.requestFocus();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chips() {
    const n = 5;
    return SizedBox(
      width: n * _S.chip + (n - 1) * _S.chipGap,
      height: _S.chip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < n; i++)
            Positioned(
              left: i * (_S.chip + _S.chipGap) - 6,
              top: -6,
              width: _S.chip + 12,
              height: _S.chip + 12,
              child: Semantics(
                button: true,
                selected: tape == i,
                label: '${_M.tapeNames[i]} tape',
                child: _Press(
                  scale: .94,
                  onTap: () => pickTape(i),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: CustomPaint(painter: _ChipPainter(i)),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _RingPainter(this, _repaint)),
            ),
          ),
        ],
      ),
    );
  }
}

/// SwiftUI's `.shadow(color:radius:y:)` under a shape: the shape blurred by about half the radius.
void _shadow(Canvas c, RRect r, int hex, double a, double radius, double y) {
  c.drawRRect(
    r.shift(Offset(0, y)),
    Paint()
      ..color = rgb(hex, a)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2),
  );
}

/// A 1 pt white rim faded out from the top (`strokeBorder` masked by a top-down gradient).
void _topRim(Canvas c, RRect r, double alpha, double width, double fadeTo) {
  c.drawRRect(
    r.deflate(width / 2),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = ui.Gradient.linear(
        Offset(0, r.top),
        Offset(0, r.top + r.height * fadeTo),
        [rgb(0xFFFFFF, alpha), rgb(0xFFFFFF, 0)],
      ),
  );
}

class _BackPainter extends CustomPainter {
  const _BackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.width / 2),
    );
    _shadow(canvas, r, _S.shade, .16, 1, 1);
    _shadow(canvas, r, _S.shade, .08, 8, 6);
    canvas.drawCircle(c, size.width / 2, Paint()..color = rgb(0xFFFCF7, .85));
    // SF "chevron.left", 17 pt semibold.
    canvas.drawPath(
      Path()
        ..moveTo(c.dx + 3, c.dy - 7.5)
        ..lineTo(c.dx - 4, c.dy)
        ..lineTo(c.dx + 3, c.dy + 7.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _S.ink,
    );
  }

  @override
  bool shouldRepaint(_BackPainter oldDelegate) => false;
}

class _FieldPainter extends CustomPainter {
  const _FieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(16),
    );
    _shadow(canvas, r, _S.shade, .14, 1, 1);
    _shadow(canvas, r, _S.shade, .07, 12, 10);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(16),
      ),
      Paint()..color = _S.card,
    );
    _topRim(canvas, r, .9, 1, .12);
  }

  @override
  bool shouldRepaint(_FieldPainter oldDelegate) => false;
}

class _CutPainter extends CustomPainter {
  const _CutPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(16),
    );
    _shadow(canvas, r, 0x141E1C, .3, 1, 1);
    _shadow(canvas, r, 0x141E1C, .16, 10, 10);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(16),
      ),
      Paint()..color = _S.machine,
    );
    _topRim(canvas, r, .18, 1, .1);
    // SF "scissors", 20 pt medium: two finger loops on the left, the blades crossing to the right.
    final c = size.center(Offset.zero);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = _S.paper;
    canvas
      ..drawCircle(c + const Offset(-6.5, -5), 3.4, ink)
      ..drawCircle(c + const Offset(-6.5, 5), 3.4, ink)
      ..drawLine(c + const Offset(-3.6, -3.2), c + const Offset(10, 5.5), ink)
      ..drawLine(c + const Offset(-3.6, 3.2), c + const Offset(10, -5.5), ink);
  }

  @override
  bool shouldRepaint(_CutPainter oldDelegate) => false;
}

class _SavePainter extends CustomPainter {
  const _SavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    _shadow(canvas, r, 0x2B2722, .25, 2, 2);
    _shadow(canvas, r, 0x2B2722, .18, 12, 12);
    canvas.drawRRect(r, Paint()..color = _S.ink);
    _topRim(canvas, r, .12, .5, .5);
  }

  @override
  bool shouldRepaint(_SavePainter oldDelegate) => false;
}

class _ChipPainter extends CustomPainter {
  const _ChipPainter(this.i);
  final int i;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = RRect.fromRectAndRadius(rect, const Radius.circular(10));
    _shadow(canvas, r, 0x1E140A, .3, 1, 1);
    _shadow(canvas, r, 0x1E140A, .14, 5, 4);
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(10),
    );
    canvas.drawRSuperellipse(shape, Paint()..color = dymoColor(_M.tapes[i]));
    // Inner shadows: dark from below, light from above.
    canvas
      ..save()
      ..clipRSuperellipse(shape);
    for (final (hex, a, radius, dy) in const [
      (0x000000, .22, 2.5, -3.0),
      (0xFFFFFF, .3, 1.5, 2.0),
    ]) {
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect.inflate(20))
          ..addRRect(r.shift(Offset(0, dy))),
        Paint()
          ..color = rgb(hex, a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2),
      );
    }
    canvas.restore();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(5, 5, size.width - 10, 4),
        const Radius.circular(2),
      ),
      Paint()..color = rgb(0xFFFFFF, .32),
    );
  }

  @override
  bool shouldRepaint(_ChipPainter oldDelegate) => oldDelegate.i != i;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final DymoLabelInputState s;
  final _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final x = -5 + s.ringX * (_S.chip + _S.chipGap);
    final rect = Rect.fromLTWH(x, -5, _S.chip + 10, _S.chip + 10);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        rect.deflate(1),
        const Radius.circular(13),
      ),
      _paint..color = _S.ink,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => false;
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.s, this.dpr, Listenable repaint) : super(repaint: repaint);
  final DymoLabelInputState s;
  final double dpr;
  final _layer = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final art = s.art(size, dpr);
    art.drawScene(canvas, s.pose);
    final k = s._previewing ? 0.0 : s.engine.returnK;
    if (k > 0) {
      canvas.saveLayer(
        Offset.zero & size,
        _layer..color = Color.fromRGBO(255, 255, 255, k),
      );
      art.drawScene(canvas, s.engine.restPose);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) => oldDelegate.dpr != dpr;
}

/// A button that shrinks to [scale] while pressed (the source's `ButtonStyle`).
class _Press extends StatefulWidget {
  const _Press({required this.scale, required this.onTap, required this.child});
  final double scale;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    onTap: widget.onTap,
    child: Transform.scale(
      scale: _pressed ? widget.scale : 1,
      child: widget.child,
    ),
  );
}
