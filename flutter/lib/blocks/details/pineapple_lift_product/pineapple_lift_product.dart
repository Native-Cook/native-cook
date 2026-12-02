import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = PineappleLiftProductMotion;
typedef _C = PineappleColors;

/// The product page of an invented body oil (Isla Bloom, Golden Pineapple) on a sunny yellow
/// backdrop. A whole pineapple stands closed; its crowned top half lifts away on a spring, the amber
/// bottle rises out of the fruit and hovers while a ring of juice drops bursts off the cut rim and
/// the hibiscus flowers drift; then everything settles back. Drag up to lift it yourself, release to
/// let it spring shut; tap for a hop and a splash. Reduced motion: the open product shot, still.
class PineappleLiftProduct extends StatefulWidget {
  const PineappleLiftProduct({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [PineappleLiftProductMotion.loop]).
  final double? previewTime;

  @override
  State<PineappleLiftProduct> createState() => _PineappleLiftProductState();
}

class _PineappleLiftProductState extends State<PineappleLiftProduct>
    with SingleTickerProviderStateMixin, EngineClock {
  final touch = PineappleLiftTouch();
  final frame = PineappleLiftFrame();
  final _art = PineappleArt();
  final _repaint = ValueNotifier(0);
  PineappleLayout? layout;
  double k = 1;

  int? _pointer;
  int _target = -1; // 0 the hero, 1 Add to bag
  Offset _start = Offset.zero;
  double _startClock = 0;
  bool _buttonDown = false;

  @override
  void initState() {
    super.initState();
    if (!PineappleLiftResources.ready) {
      PineappleLiftResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _art.drop();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(PineappleLiftProduct old) {
    super.didUpdateWidget(old);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  bool get _still => reducedMotion && widget.previewTime == null;

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || touch.touching || now < touch.restsAfter + .1);

  @override
  void onTick(double now, double dt) {
    if (touch.takeHaptic(now)) HapticFeedback.lightImpact();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _art.dispose();
    _repaint.dispose();
    super.dispose();
  }

  /// The frame shown, and the ambient time the flowers and the hover bob read.
  (PineappleLiftFrame, double) shown() {
    final t = widget.previewTime;
    if (t != null) {
      final m = _M.mod(t, _M.loop);
      return (_M.loopFrame(m, frame), m);
    }
    if (_still) {
      frame
        ..clear()
        ..open = 1
        ..rise = 1
        ..glow = 1;
      return (frame, 0);
    }
    return (touch.frame(now, widget.autoPlay, frame), _M.mod(now, _M.loop));
  }

  Rect _heroRect(PineappleLayout l) => Rect.fromLTWH(0, 0, 393, l.ctaTop - 8);
  Rect _buttonRect(PineappleLayout l) => Rect.fromCenter(
    center: Offset(269, l.ctaTop + 28),
    width: 200,
    height: 56,
  );

  void _tap() {
    if (reducedMotion || widget.previewTime != null) return;
    touch.begin(now, widget.autoPlay);
    touch.end(now, true);
    wake();
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition / k;
    if (_buttonRect(l).contains(p)) {
      _target = 1;
      _buttonDown = true;
    } else if (_heroRect(l).contains(p) && !reducedMotion) {
      _target = 0;
      _startClock = now;
      touch.begin(now, widget.autoPlay);
      wake();
    } else {
      return;
    }
    _pointer = e.pointer;
    _start = e.localPosition;
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (_target == 1) {
      final down = _buttonRect(
        layout!,
      ).inflate(16).contains(e.localPosition / k);
      if (down != _buttonDown) {
        _buttonDown = down;
        _repaint.value++;
      }
      return;
    }
    touch.drag(now, (e.localPosition.dy - _start.dy) / k);
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_target == 1) {
      if (_buttonDown && e is PointerUpEvent) HapticFeedback.lightImpact();
      _buttonDown = false;
    } else {
      final moved = (e.localPosition - _start).distance / k;
      touch.end(
        now,
        e is PointerUpEvent && now - _startClock < .25 && moved < 10,
      );
      wake();
    }
    _target = -1;
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return ColoredBox(
      color: rgb(_C.skyMid),
      child: LayoutBuilder(
        builder: (context, box) {
          k = box.maxWidth / 393;
          final next = PineappleLayout(
            box.maxHeight / k,
            media.padding.top / k,
            media.padding.bottom / k,
          );
          final l = layout != null && layout!.same(next)
              ? layout!
              : (layout = next);
          Widget target(
            Rect r,
            String label, {
            bool button = false,
            bool header = false,
            String? hint,
            VoidCallback? onTap,
          }) => Positioned.fromRect(
            rect: Rect.fromLTRB(
              r.left * k,
              r.top * k,
              r.right * k,
              r.bottom * k,
            ),
            child: Semantics(
              container: true,
              button: button,
              header: header,
              label: label,
              hint: hint,
              onTap: onTap,
              child: const SizedBox.expand(),
            ),
          );
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PineapplePainter(this, _repaint),
                  ),
                ),
                target(
                  _heroRect(l),
                  'Open the pineapple. A pineapple cut in half, the top lifting away as an amber bottle of body oil rises out of it',
                  button: true,
                  hint: 'Drag up to lift the bottle out, tap for a splash',
                  onTap: _tap,
                ),
                target(
                  Rect.fromLTWH(24, l.barY - 10, 120, 20),
                  'ISLA BLOOM',
                  header: true,
                ),
                target(
                  Rect.fromCenter(
                    center: Offset(349, l.barY),
                    width: 44,
                    height: 44,
                  ),
                  '1 item in bag',
                ),
                target(
                  Rect.fromLTWH(24, l.captionY - 8, 345, 16),
                  'Body oil, number 07',
                ),
                target(
                  Rect.fromLTWH(24, l.titleY - 22, 345, 44),
                  'Golden Pineapple',
                  header: true,
                ),
                target(
                  Rect.fromLTWH(24, l.descY - 10, 345, 20),
                  'Cold-pressed pineapple & coconut for a sunlit glow.',
                ),
                target(Rect.fromLTWH(24, l.ctaTop, 120, 56), '\$28, 100 ml'),
                target(
                  _buttonRect(l),
                  'Add to bag',
                  button: true,
                  onTap: HapticFeedback.lightImpact,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PineapplePainter extends CustomPainter {
  _PineapplePainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _PineappleLiftProductState s;

  static void _left(
    Canvas c,
    String text,
    TextStyle style,
    double x,
    double cy,
  ) {
    final p = textPainter(text, style);
    p.paint(c, Offset(x, cy - p.height / 2));
  }

  static void _centre(Canvas c, String text, TextStyle style, Offset centre) {
    final p = textPainter(text, style);
    p.paint(c, centre - Offset(p.width / 2, p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final (fr, ambient) = s.shown();
    canvas.save();
    canvas.scale(s.k);
    final art = s._art;
    art.drawBackground(canvas, l);
    if (PineappleLiftResources.ready) {
      art.drawFlowers(canvas, l, fr.drift, ambient);
      art.drawHero(canvas, l, fr, ambient);
      art.drawDrops(canvas, l, fr);
    }
    art.drawBag(canvas, Offset(349, l.barY));

    _left(
      canvas,
      'ISLA BLOOM',
      typeStyle(13, rgb(_C.ink2), weight: FontWeight.w600, kerning: 3),
      24,
      l.barY,
    );
    _centre(
      canvas,
      '1',
      typeStyle(10, rgb(_C.cream), weight: FontWeight.w700),
      Offset(363, l.barY - 8),
    );
    _left(
      canvas,
      'BODY OIL  ·  NO. 07',
      typeStyle(11, rgb(_C.ink2, .65), weight: FontWeight.w600, kerning: 2.2),
      24,
      l.captionY,
    );
    _left(
      canvas,
      'Golden Pineapple',
      const TextStyle(
        fontFamily: 'Georgia',
        fontFamilyFallback: ['Times New Roman', 'serif'],
        fontSize: 34,
      ).copyWith(color: rgb(_C.ink)),
      24,
      l.titleY,
    );
    _left(
      canvas,
      'Cold-pressed pineapple & coconut for a sunlit glow.',
      typeStyle(14, rgb(_C.ink2, .72)),
      24,
      l.descY,
    );
    _left(
      canvas,
      '\$28',
      typeStyle(26, rgb(_C.ink), weight: FontWeight.w700),
      24,
      l.ctaTop + 19,
    );
    _left(
      canvas,
      '100 ml',
      typeStyle(12, rgb(_C.ink2, .6), weight: FontWeight.w500),
      24,
      l.ctaTop + 43,
    );
    final button = Rect.fromCenter(
      center: Offset(269, l.ctaTop + 28),
      width: 200,
      height: 56,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(28)),
      Paint()..color = rgb(_C.ink),
    );
    _centre(
      canvas,
      'Add to bag',
      typeStyle(16, rgb(_C.cream), weight: FontWeight.w600),
      button.center,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PineapplePainter old) => false;
}
