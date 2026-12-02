import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'motion.dart';
import 'sim.dart';

typedef _S = SpringLettersStyle;
typedef _P = SpringLettersPhysics;

/// A big bold word standing on a pastel floor, each letter a rigid body on springs: one pulls it
/// back over its slot, one stands it upright, and links to its neighbours chain the word together.
/// Drag a letter and it follows with a lag, swinging, the ones beside it tugged along; let go and
/// it flies, lands, bounces and springs home. Flick up from the floor and every letter jumps.
/// Double tap for the next word: the letters shrink and turn away, and new ones drop in.
///
/// The physics is the Swift block's per-frame simulation (6 substeps, dt capped at 1/30 s); a
/// `previewTime` frame is a fresh simulation stepped at 60 Hz up to that loop time.
class SpringLetters extends StatefulWidget {
  const SpringLetters({
    super.key,
    this.autoPlay = true,
    this.hint = 'Drag a letter · flick the floor · double tap',
    this.previewTime,
  });

  /// Drags and throws letters, flicks the floor and changes the word, on a loop.
  final bool autoPlay;
  final String hint;

  /// Freezes the loop at this time (seconds, taken modulo [SpringLettersPhysics.loop]).
  final double? previewTime;

  @override
  State<SpringLetters> createState() => SpringLettersState();
}

/// What the screen gives the physics: its walls, floor and ceiling, and whether it plays itself.
typedef _Setup = ({
  double width,
  double floor,
  double ceiling,
  bool looping,
  bool still,
});

class SpringLettersState extends State<SpringLetters>
    with SingleTickerProviderStateMixin, EngineClock {
  /// The live simulation (the one the ticker steps and fingers move).
  final sim = SpringLettersSim(looping: false, still: false);
  final _frame = ValueNotifier(0);
  late final _live = SpringLettersLivePainter();
  _Setup? _setup;
  SpringLettersGlyphs? glyphs;

  // The preview: a fresh simulation for one frozen time.
  SpringLettersSim? _preview;
  (double, _Setup)? _previewKey;

  int _answeredGrabs = 0, _answeredFlicks = 0, _answeredSwaps = 0;
  int? _pointer;
  VelocityTracker? _tracker;
  double _downAt = 0;
  Offset _downPos = Offset.zero;
  double? _lastTapEnd;
  double _activeUntil = -1;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _live.art.clear();
    _frame.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _live.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SpringLetters old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      _setup = null; // rebuilt (and the simulation reset) in the next layout
      wake();
      _frame.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    _setup = null;
    _frame.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_setup == null || !reducedMotion || now < _activeUntil);

  void _apply(SpringLettersSim s, _Setup next, SpringLettersGlyphs g) {
    s
      ..looping = next.looping
      ..still = next.still
      ..clock = 0
      ..floor = next.floor
      ..left = 0
      ..right = next.width
      ..ceiling = next.ceiling
      ..placeWord(0, g.boxes, g.gap, drop: false);
  }

  void _configure(Size size, EdgeInsets insets) {
    final g = glyphs = SpringLettersGlyphs.shared(size.width);
    final next = (
      width: size.width,
      floor: (size.height * _S.floorAt + .5).floorToDouble(),
      ceiling: insets.top,
      looping: widget.autoPlay && !reducedMotion || widget.previewTime != null,
      still: reducedMotion,
    );
    final preview = widget.previewTime;
    if (preview != null) {
      final t = math.max(0.0, preview) % _P.loop;
      if (_previewKey != (t, next)) {
        _previewKey = (t, next);
        final s = _preview = SpringLettersSim(looping: true, still: next.still);
        _apply(s, next, g);
        final steps = (t * 60).round();
        for (var i = 0; i < steps; i++) {
          s.step(1 / 60, g.boxes, g.gap);
        }
      }
      return;
    }
    _preview = null;
    if (_setup != next) {
      final first = _setup == null;
      _setup = next;
      _apply(sim, next, g);
      if (first) WidgetsBinding.instance.addPostFrameCallback((_) => wake());
    }
  }

  @override
  void onTick(double now, double dt) {
    final g = glyphs;
    if (widget.previewTime != null || g == null || _setup == null) return;
    sim.step(dt, g.boxes, g.gap);
    if (sim.userGrabs > _answeredGrabs) HapticFeedback.selectionClick();
    if (sim.userFlicks > _answeredFlicks) HapticFeedback.mediumImpact();
    if (sim.userSwaps > _answeredSwaps) HapticFeedback.lightImpact();
    _answeredGrabs = sim.userGrabs;
    _answeredFlicks = sim.userFlicks;
    _answeredSwaps = sim.userSwaps;
    _frame.value++;
  }

  // Touches: a tap lifts within 0.5 s having moved under 20 pt; two make a double tap when the
  // second comes down within 0.28 s of the first lifting.
  double _seconds(Duration stamp) =>
      stamp == Duration.zero ? now : stamp.inMicroseconds / 1e6;

  void _keepAwake() {
    _activeUntil = now + 4;
    wake();
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _setup == null || _pointer != null)
      return;
    _pointer = e.pointer;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _downAt = _seconds(e.timeStamp);
    _downPos = e.localPosition;
    sim.fingerDown(e.localPosition.dx, e.localPosition.dy);
    _keepAwake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final tracker = _tracker!..addPosition(e.timeStamp, e.localPosition);
    final v = tracker.getVelocity().pixelsPerSecond;
    sim.fingerMove(e.localPosition.dx, e.localPosition.dy, v.dx, v.dy);
    _keepAwake();
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final v = _tracker!.getVelocity().pixelsPerSecond;
    sim.fingerUp(v.dx, v.dy);
    final end = _seconds(e.timeStamp);
    final tap =
        end - _downAt <= .5 && (e.localPosition - _downPos).distance < 20;
    if (!tap) {
      _lastTapEnd = null;
    } else if (_lastTapEnd != null && _downAt - _lastTapEnd! <= .28) {
      _lastTapEnd = null;
      final g = glyphs!;
      sim.doubleTap(e.localPosition.dx, e.localPosition.dy, g.boxes, g.gap);
    } else {
      _lastTapEnd = end;
    }
    _keepAwake();
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    sim.fingerUp(0, 0);
    _lastTapEnd = null;
    _keepAwake();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        _configure(size, media.padding);
        final g = glyphs!;
        return Semantics(
          container: true,
          label:
              'A word of letters on springs. Drag a letter, flick the floor, or double tap for the next word.',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _cancel,
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: SpringLettersStagePainter(
                        floor: (size.height * _S.floorAt + .5).floorToDouble(),
                        letterHeight: g.size * .72,
                        bottom: media.padding.bottom,
                        hint: widget.hint,
                      ),
                    ),
                  ),
                  CustomPaint(
                    painter: _LivePainter(this, _frame, media.devicePixelRatio),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.state, Listenable frame, this.dpr) : super(repaint: frame);
  final SpringLettersState state;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final g = state.glyphs;
    if (g == null) return;
    final s = state._preview ?? state.sim;
    state._live.paint(canvas, s, g, dpr, still: state.reducedMotion);
  }

  @override
  bool shouldRepaint(_LivePainter old) => old.dpr != dpr || old.state != state;
}
