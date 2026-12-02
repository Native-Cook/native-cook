import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = GlassIconRevealMotion;

/// Glass Icon Reveal: the launch card of an invented running coach, Stride. A clear glass app
/// icon floods with blue from its corner, a runner mark draws on and its head pops in, a glow
/// blooms behind it, a sheen crosses the glass and it all drains back to clear. A 7 s loop. A tap
/// on the icon restarts the loop at the flood (1.2 s). Reduced motion (and no autoPlay) holds the
/// lit 4 s pose.
class GlassIconReveal extends StatefulWidget {
  const GlassIconReveal({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<GlassIconReveal> createState() => GlassIconRevealState();
}

class GlassIconRevealState extends State<GlassIconReveal>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = GlassIconRevealPainter(
    time: () => loopTime,
    insets: () => _insets,
    repaint: _repaint,
  );
  EdgeInsets _insets = EdgeInsets.zero;
  double _origin = 0;

  bool get _plays => widget.autoPlay && !reducedMotion;

  /// The loop time drawn now.
  double get loopTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (!_plays) return _M.restTime;
    return (now - _origin) % _M.loop;
  }

  @override
  bool get moving => widget.previewTime == null && _plays;

  @override
  void onTick(double now, double dt) => _repaint.value++;

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _repaint.value++;

  @override
  void didUpdateWidget(GlassIconReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  void _light() {
    if (!_plays || widget.previewTime != null) return;
    _origin = now - _M.tapTime;
    HapticFeedback.lightImpact();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    _insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = GlassIconRevealLayout(constraints.biggest, _insets);
        return Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                label:
                    'Now available. Stride · Running coach. Five stars. 4.9 · 12k ratings. '
                    'Couch to 5K in eight weeks, at your own pace.',
                child: CustomPaint(painter: _painter),
              ),
            ),
            Positioned.fromRect(
              rect: layout.icon,
              child: Semantics(
                button: true,
                container: true,
                label: 'Stride app icon. Tap to light it.',
                onTap: _light,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _light,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: layout.button,
              child: Semantics(
                button: true,
                container: true,
                label: 'Get it free',
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}
