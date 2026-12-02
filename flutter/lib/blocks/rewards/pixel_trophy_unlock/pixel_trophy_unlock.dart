import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = PixelTrophyUnlockMotion;
typedef _T = PixelTrophyUnlockTheme;

/// A step counter's achievements sheet: a progress bar, a row of pennant trophy cards with pixel
/// scenes, a COMMON divider and a grid of small pennants, earned ones in colour and locked ones grey.
/// The loop unlocks Tenfold Triumph: it pulses, bursts into colour under a light band, and a copy
/// flies up into Recently earned. Tap it to unlock or relock it; a locked one shakes.
/// The Swift build's sounds are left out.
class PixelTrophyUnlock extends StatefulWidget {
  const PixelTrophyUnlock({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [PixelTrophyUnlockMotion.loop]).
  final double? previewTime;

  @override
  State<PixelTrophyUnlock> createState() => _PixelTrophyUnlockState();
}

void _buzz(int kind) => switch (kind) {
  0 => HapticFeedback.lightImpact(),
  1 => HapticFeedback.mediumImpact(),
  2 => HapticFeedback.mediumImpact(),
  _ => HapticFeedback.heavyImpact(),
};

class _PixelTrophyUnlockState extends State<PixelTrophyUnlock>
    with SingleTickerProviderStateMixin, EngineClock {
  final clock = PixelTrophyClock(_buzz);
  final _art = PixelTrophyArt();
  final _preview = PixelTrophyChannels();
  final _repaint = ValueNotifier(0);
  EdgeInsets insets = EdgeInsets.zero;
  Size size = Size.zero;
  bool _earnedShown = false;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _art.drop();
    _repaint.value++;
  }

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving => widget.previewTime == null && clock.moving(_auto);

  @override
  void onTick(double now, double dt) {
    clock.step(dt, _auto, reducedMotion);
    _repaint.value++;
    // The copy reads `earned` (the count and the grid's names).
    if (clock.channels.earned != _earnedShown)
      setState(() => _earnedShown = clock.channels.earned);
  }

  @override
  void didUpdateWidget(PixelTrophyUnlock old) {
    super.didUpdateWidget(old);
    wake();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _art.dispose();
    _repaint.dispose();
    super.dispose();
  }

  PixelTrophyChannels get shown {
    final t = widget.previewTime;
    return t == null ? clock.channels : _M.at(t % _M.loop, _preview);
  }

  void tap(int? index) {
    if (widget.previewTime != null) return;
    clock.tap(index);
    wake();
  }

  void _up(PointerUpEvent e) {
    final gridY = insets.top + 186 + 258;
    final p = e.localPosition;
    int? index;
    for (var i = 0; i < 8; i++) {
      final q = PixelTrophyArt.position(i, size.width, gridY);
      if (p.dx > q.dx && p.dx < q.dx + 80 && p.dy > q.dy && p.dy < q.dy + 98) {
        index = i;
        break;
      }
    }
    tap(index);
  }

  int? _pointer;
  Offset _start = Offset.zero;

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final earned = shown.earned;
    return ColoredBox(
      color: rgb(0x0e0e10),
      child: LayoutBuilder(
        builder: (context, box) {
          size = box.biggest;
          final top = insets.top, gridY = top + 444;
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              _pointer ??= e.pointer;
              _start = e.localPosition;
            },
            onPointerUp: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              if ((e.localPosition - _start).distance < 18) _up(e);
            },
            onPointerCancel: (e) {
              if (e.pointer == _pointer) _pointer = null;
            },
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _Painter(this, _repaint)),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: top + 26,
                  height: 40,
                  child: Semantics(
                    header: true,
                    label: 'Achievements',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  top: top + 84,
                  height: 50,
                  child: Semantics(
                    label: earned ? '5 of 67 earned, 7%' : '4 of 67 earned, 5%',
                    child: const SizedBox.expand(),
                  ),
                ),
                for (var i = 0; i < 8; i++)
                  Positioned.fromRect(
                    rect:
                        PixelTrophyArt.position(i, size.width, gridY) &
                        const Size(80, 140),
                    child: Semantics(
                      container: true,
                      button: true,
                      label:
                          '${_T.names[i]}, ${i == 0 || i == 1 && earned ? 'earned' : 'locked'}',
                      onTap: () => tap(i),
                      child: const SizedBox.expand(),
                    ),
                  ),
                Positioned(
                  left: size.width / 2 - 50,
                  width: 100,
                  top: size.height - insets.bottom - 54,
                  height: 40,
                  child: Semantics(
                    button: true,
                    label: 'Close',
                    onTap: () {},
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final _PixelTrophyUnlockState s;

  @override
  void paint(Canvas canvas, Size size) {
    final k = s.shown;
    final top = s.insets.top, bottom = s.insets.bottom;
    final preview = s.widget.previewTime != null;
    s._art.draw(
      canvas,
      size,
      top,
      k,
      preview ? -1 : s.clock.shake,
      s.clock.now - s.clock.shakeAt,
    );
    _copy(canvas, size, top, bottom, k.earned);
  }

  static TextStyle _style(
    String family,
    double size,
    Color color, {
    double kerning = 0,
    bool tabular = false,
  }) => typeStyle(
    size,
    color,
    family: family,
    kerning: kerning,
    tabular: tabular,
  );

  void _copy(Canvas c, Size size, double top, double bottom, bool earned) {
    final w = size.width;
    final title = textPainter(
      'Achievements',
      _style(lilita, 32, const Color(0xFFFFFFFF), kerning: .3),
    );
    title.paint(c, Offset((w - title.width) / 2, top + 26));

    final count = _style(
      interMedium,
      17,
      const Color.fromRGBO(255, 255, 255, .82),
      tabular: true,
    );
    final left = textPainter(earned ? '5 / 67 earned' : '4 / 67 earned', count);
    final right = textPainter(earned ? '7%' : '5%', count);
    final rowTop = top + 84;
    left.paint(c, Offset(24, rowTop + 1 / 3));
    right.paint(c, Offset(w - 24 - right.width, rowTop + 1 / 3));
    final barTop = rowTop + left.height + 12;
    final fill = Paint()..color = rgb(0x24331c);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(24, barTop, w - 48, 16),
        const Radius.circular(8),
      ),
      fill,
    );
    fill.color = rgb(0x6ee03a);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(24, barTop, (w - 48) * (earned ? 5 : 4) / 67, 16),
        const Radius.circular(8),
      ),
      fill,
    );

    final rowY = top + 186;
    final recent = textPainter(
      'Recently earned',
      _style(interSemiBold, 16, const Color.fromRGBO(255, 255, 255, .85)),
    );
    final pill = Rect.fromCenter(
      center: Offset(w / 2, rowY - 44 + 18),
      width: recent.width + 36,
      height: 36,
    );
    fill.color = const Color.fromRGBO(255, 255, 255, .12);
    c.drawRRect(RRect.fromRectAndRadius(pill, const Radius.circular(18)), fill);
    recent.paint(
      c,
      pill.center - Offset(recent.width / 2, recent.height / 2 + 1 / 3),
    );

    final gridY = top + 444;
    final common = textPainter(
      'COMMON',
      _style(lilita, 16, const Color(0xFFFFFFFF), kerning: 1),
    );
    final dividerTop = gridY - 46, mid = dividerTop + common.height / 2;
    final textLeft = (w - common.width) / 2;
    fill.color = rgb(0xff6a3a);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(24, mid - 1.5, textLeft - 14, mid + 1.5),
        const Radius.circular(1.5),
      ),
      fill,
    );
    fill.color = rgb(0xffc23a);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          textLeft + common.width + 14,
          mid - 1.5,
          w - 24,
          mid + 1.5,
        ),
        const Radius.circular(1.5),
      ),
      fill,
    );
    common.paint(c, Offset(textLeft, dividerTop + 1 / 3));

    for (var i = 0; i < 8; i++) {
      final p = PixelTrophyArt.position(i, w, gridY);
      final lit = i == 0 || i == 1 && earned;
      final name = textPainter(
        _T.names[i],
        typeStyle(
          13,
          Color.fromRGBO(255, 255, 255, lit ? 1 : .4),
          family: interSemiBold,
          lineHeight: 16,
        ),
        width: 100,
        align: TextAlign.center,
      );
      name.paint(c, Offset(p.dx - 10, p.dy + 106 + 1 / 3));
    }

    final close = textPainter(
      'Close',
      _style(interSemiBold, 15, const Color(0xFFFFFFFF)),
    );
    final button = Rect.fromCenter(
      center: Offset(w / 2, size.height - bottom - 54 + 20),
      width: close.width + 48,
      height: 40,
    );
    fill.color = const Color.fromRGBO(60, 60, 66, .92);
    c.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(20)),
      fill,
    );
    close.paint(
      c,
      button.center - Offset(close.width / 2, close.height / 2 + 1 / 3),
    );
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
