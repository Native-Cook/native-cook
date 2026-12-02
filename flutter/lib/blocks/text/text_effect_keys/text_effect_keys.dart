import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'engine.dart';

/// A chat with Odile: "Whaaaaat" leaves the field as a lime bubble, its letters burst out and bounce
/// off a keyboard of eight text effects (Big, Small, Shake, Nod, Explode, Ripple, Bloom, Jitter), play
/// Ripple and Bloom on a big stage, and go home, in an 8 s loop. Drag the word to fling its letters,
/// hold a key to stage its effect, tap send to send or burst the message. Reduced motion shows each
/// key's effect as a still pose.
class TextEffectKeys extends StatefulWidget {
  const TextEffectKeys({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const double loop = 8;

  @override
  State<TextEffectKeys> createState() => TextEffectKeysState();
}

/// Where the 402 × 874 design sits on this screen (Swift's GeometryReader maths).
class TekLayout {
  TekLayout(Size size, double safeTop) {
    scale = size.width / 402;
    height = size.height / scale;
    oy = height - 874;
    navY = math.max(safeTop / scale + 4, 62 + math.min(oy, 0));
    final fit = math.min(
      1.0,
      math.max(.35, (505 + oy - navY - 56) / (505 - 85)),
    );
    conversation =
        1 - (1 - fit) * math.min(1.0, math.max(0.0, (-oy - 16) / 140));
  }

  late final double scale, height, oy, navY, conversation;

  /// A screen point in the model's design space (the thread above the field is squashed by
  /// [conversation] on short screens).
  Offset toDesign(Offset p) {
    final y = p.dy / scale - oy;
    return Offset(p.dx / scale, y < 505 ? 505 + (y - 505) / conversation : y);
  }
}

class TextEffectKeysState extends State<TextEffectKeys>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  TekArtwork? _art;
  late TextEffectKeysEngine engine;
  TekLayout? layout;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);
  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _panning = false;

  TekArtwork get art => _art ??= TekArtwork();

  @override
  void initState() {
    super.initState();
    engine = TextEffectKeysEngine(art.geo())..onHaptic = _haptic;
    _pin();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _art?.dispose();
    _art = null;
    engine.geo = art.geo();
    _pin();
    _repaint.value++;
  }

  void _pin() {
    final p = widget.previewTime;
    engine.pin = p == null ? null : p % TextEffectKeys.loop;
    engine.configure(autoPlay: widget.autoPlay, reduced: reducedMotion);
  }

  static void _haptic(int kind) {
    switch (kind) {
      case 0:
        HapticFeedback.selectionClick();
      case 1:
        HapticFeedback.lightImpact();
      case 2:
        HapticFeedback.heavyImpact();
      default:
        HapticFeedback.mediumImpact();
    }
  }

  @override
  void didUpdateWidget(TextEffectKeys oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pin();
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _pin();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _art?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving => engine.moving;

  @override
  void onTick(double now, double dt) {
    engine.advance(engine.auto ? dt : math.min(dt, .05));
    _repaint.value++;
  }

  void _act(void Function() action) {
    action();
    _repaint.value++;
    wake();
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || _pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _panning = false;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final p = l.toDesign(e.localPosition);
    _act(() => engine.begin(p.dx, p.dy));
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    if (!_panning && (e.localPosition - _downAt).distance < 10) return;
    _panning = true;
    final p = l.toDesign(e.localPosition);
    final v = _velocity.getVelocity().pixelsPerSecond / l.scale;
    final raw = e.localPosition.dy / l.scale - l.oy;
    _act(
      () => engine.move(
        p.dx,
        p.dy,
        v.dx,
        v.dy / (raw < 505 ? l.conversation : 1),
      ),
    );
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _pointer = null;
    final p = l.toDesign(e.localPosition);
    _act(
      () => cancelled
          ? engine.end(0, 0, cancelled: true)
          : engine.end(p.dx, p.dy),
    );
  }

  @override
  Widget build(BuildContext context) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: const Color(0xFF0F0D0B),
      child: LayoutBuilder(
        builder: (context, box) {
          layout = TekLayout(box.biggest, safeTop);
          return Semantics(
            container: true,
            label: 'Message to Odile. Text effects',
            value: 'Whaaaaat',
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Send message'): () =>
                  _act(engine.send),
              for (var k = 0; k < 8; k++)
                CustomSemanticsAction(label: tekLabels[k]): () =>
                    _act(() => engine.choose(k)),
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: (e) => _up(e, cancelled: true),
              child: CustomPaint(
                painter: _Painter(this, _repaint),
                size: Size.infinite,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);
  final TextEffectKeysState state;

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(l.scale);
    state.art.draw(
      canvas,
      state.engine.frame,
      state.engine.geo,
      oy: l.oy,
      navY: l.navY,
      conversation: l.conversation,
      height: l.height,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
