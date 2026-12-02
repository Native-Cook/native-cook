import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

/// The welcome screen of Arcwell, an invented bank. A slow star field drifts out of a vanishing
/// point behind a large brushed-silver coin; the warp spins up, the coin dives into it, comes back
/// out of the warp toward the viewer, swoops close and lands with a settle while the streaks slow
/// back down to stars (loop 7 s). 340 seeded particles in a tunnel are drawn as lines from their
/// previous to their current projected position, so speed is length; the coin is a thick disc with
/// a reeded rim, a concentric brushed face whose highlight follows the light and an embossed mark.
///
/// Drag up to warp faster (down drifts back); the coin tilts with the drag. Tap the coin to spin it
/// once. 2 s after the last touch the loop starts again from rest. Reduced motion: the rest pose,
/// still. The Log in and Sign up buttons do nothing, as in the source.
class WarpCoinWelcome extends StatefulWidget {
  const WarpCoinWelcome({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (taken `% loop`); for tests and stills.
  final double? previewTime;

  static const loop = warpLoop;

  @override
  State<WarpCoinWelcome> createState() => WarpCoinWelcomeState();
}

class WarpCoinWelcomeState extends State<WarpCoinWelcome>
    with SingleTickerProviderStateMixin, EngineClock {
  final repaint = ValueNotifier(0);
  final touch = WarpTouch();
  final frame = WarpFrame();
  final renderer = WarpRenderer();
  bool awake = false;

  /// The design height (the screen in 393-wide points), set by the layout.
  double designHeight = 852;
  double _k = 1;

  bool get _previewing => widget.previewTime != null;

  @override
  bool get moving =>
      !_previewing && !reducedMotion && (widget.autoPlay || awake);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void onReducedMotion(bool reduced) => _sync();

  @override
  void onTick(double now, double dt) {
    if (!widget.autoPlay && awake && !touch.touching) {
      final r = touch.release;
      if (r != null && now > r + warpIdle + 1.2) awake = false;
    }
    _compute();
    repaint.value++;
  }

  void _compute() {
    final preview = widget.previewTime;
    if (preview != null) {
      WarpMotion.frame(preview % warpLoop, WarpTouch(), true, frame);
    } else if (reducedMotion) {
      frame.setRest();
    } else {
      WarpMotion.frame(now, touch, widget.autoPlay, frame);
    }
  }

  void _sync() {
    _compute();
    repaint.value++;
  }

  @override
  void didUpdateWidget(WarpCoinWelcome oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    wake();
  }

  @override
  void dispose() {
    repaint.dispose();
    renderer.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (_previewing || reducedMotion) return;
    final p = e.localPosition / _k;
    if (!touch.touching) {
      touch.begin(p.dx, p.dy, now);
      awake = true;
      wake();
    }
    _moveTo(p);
  }

  void _moveTo(Offset p) {
    if (touch.move(p.dx, p.dy)) HapticFeedback.lightImpact();
  }

  void _move(PointerMoveEvent e) {
    if (_previewing || reducedMotion || !touch.touching) return;
    _moveTo(e.localPosition / _k);
  }

  void _up(PointerEvent e) {
    if (_previewing || reducedMotion || !touch.touching) return;
    if (touch.end(now, WarpMotion.vanishY(designHeight) + 162)) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: warpBackground,
      child: Semantics(
        container: true,
        label: 'Arcwell. Banking at the speed of light.',
        hint: 'Drag up to warp faster. Tap the coin to spin it.',
        child: Stack(
          fit: StackFit.expand,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                _k = box.maxWidth / 393;
                designHeight = box.maxHeight / _k;
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: CustomPaint(
                    painter: _ScenePainter(this),
                    size: box.biggest,
                  ),
                );
              },
            ),
            Padding(padding: insets, child: const WarpCoinChrome()),
          ],
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.s) : super(repaint: s.repaint);

  final WarpCoinWelcomeState s;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 393;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(k);
    s.renderer.paint(canvas, size.height / k, s.frame);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.s != s;
}

/// The static product screen over the scene: page indicator, header, headline and the two buttons.
class WarpCoinChrome extends StatelessWidget {
  const WarpCoinChrome({super.key});

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withNoTextScaling(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IgnorePointer(
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Row(
                      children: [
                        for (var i = 0; i < 5; i++) ...[
                          if (i > 0) const SizedBox(width: 5),
                          Expanded(
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                color: Color.fromRGBO(
                                  255,
                                  255,
                                  255,
                                  i == 0 ? .9 : .22,
                                ),
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 16, top: 10),
                    child: SizedBox(
                      height: 20,
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CustomPaint(painter: _LogoPainter()),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Welcome to Arcwell',
                            style: typeStyle(15, const Color(0xFFFFFFFF)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 24, top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final line in const [
                          'BANKING AT',
                          'THE SPEED',
                          'OF LIGHT',
                        ])
                          SizedBox(
                            height: 36,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                line,
                                softWrap: false,
                                overflow: TextOverflow.visible,
                                style: typeStyle(
                                  34,
                                  const Color(0xFFFFFFFF),
                                  weight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: _button(
                    'Log in',
                    rgb(0x1E2127),
                    const Color(0xFFFFFFFF),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _button('Sign up', rgb(0xF4F5F7), rgb(0x0A0B0E)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(String title, Color fill, Color ink) => Semantics(
    button: true,
    label: title,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
        child: ExcludeSemantics(
          child: Text(
            title,
            style: typeStyle(17, ink, weight: FontWeight.w600),
          ),
        ),
      ),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) =>
      WarpArt.drawLogo(canvas, size.center(Offset.zero), 18);

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
