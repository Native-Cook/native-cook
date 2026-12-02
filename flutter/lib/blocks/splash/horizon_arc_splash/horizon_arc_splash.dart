import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'scene.dart';

typedef _M = HorizonArcSplashMotion;

/// Horizon Arc Splash: the launch of an invented trip planner, Farside. A glowing blue rim sweeps
/// down the screen, "Every trip starts with a horizon" fades in word by word, the rim rises again
/// from below as a horizon, breathes, swells into a planet with a light beam, meteors streak across
/// and the welcome page (headline, Start exploring, I already have an account) settles in; then it
/// dims and the opening rim returns. An 8.5 s loop drawn at the screen's own size.
///
/// A tap sends a 1.8 s meteor shower without interrupting the loop's clock (as in Swift). Without
/// autoplay, or under Reduce Motion, the welcome page with its planet and meteors is held (t = 6).
class HorizonArcSplash extends StatefulWidget {
  const HorizonArcSplash({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the loop by itself.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<HorizonArcSplash> createState() => HorizonArcSplashState();
}

class HorizonArcSplashState extends State<HorizonArcSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  double _showerAt = -10;
  HorizonArcSplashCopy? _copy;

  /// The loop time drawn now.
  double get loopTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (!widget.autoPlay || reducedMotion) return _M.restTime;
    return now % _M.loop;
  }

  /// The tap shower's envelope now (0 when none).
  double get shower => reducedMotion || widget.previewTime != null
      ? 0
      : _M.showerAt(now - _showerAt);

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || now - _showerAt < _M.shower);

  @override
  void onTick(double now, double dt) => _repaint.value++;

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _copy = null;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(HorizonArcSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  /// A meteor shower over whatever the loop is showing.
  void sendShower() {
    if (reducedMotion || widget.previewTime != null) return;
    _showerAt = now;
    HapticFeedback.lightImpact();
    _repaint.value++;
    wake();
  }

  HorizonArcSplashCopy _layout(Size size, EdgeInsets safe, double dpr) {
    final copy = _copy;
    if (copy != null &&
        copy.size == size &&
        copy.safe == safe &&
        copy.dpr == dpr)
      return copy;
    return _copy = HorizonArcSplashCopy(size, safe, dpr);
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: rgb(_M.background),
        child: Semantics(
          container: true,
          button: true,
          label:
              'Farside. Plan the trips beyond the map. Routes, stays and the long way round, '
              'in one quiet place. Start exploring. I already have an account.',
          hint: 'Tap for a meteor shower.',
          onTap: sendShower,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: sendShower,
            child: CustomPaint(
              size: Size.infinite,
              painter: _Painter(this, _repaint, safe, dpr),
            ),
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint, this.safe, this.dpr)
    : super(repaint: repaint);
  final HorizonArcSplashState state;
  final EdgeInsets safe;
  final double dpr;

  static final _background = Paint()..color = rgb(_M.background);

  @override
  void paint(Canvas canvas, Size size) {
    final t = state.loopTime;
    canvas.drawRect(Offset.zero & size, _background);
    HorizonArcSplashArt.draw(canvas, t, state.shower, size);
    state._layout(size, safe, dpr).draw(canvas, t);
  }

  @override
  bool shouldRepaint(_Painter old) => old.safe != safe || old.dpr != dpr;
}
