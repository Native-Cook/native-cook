import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = GlowSearchSplashMotion;

/// Glow Search Splash: the launch of an invented visual-search app, Trove. A white tag mark squeezes
/// into a blinking caret that blooms into a search line with a pink-to-violet streak and a prismatic
/// glow; code-drawn art cards bloom out of it and drift up in two columns while the placeholder cycles
/// through anything, illustration, typography and 3D shapes; then everything folds back into the mark.
/// A 12 s loop in a 393-wide design space. A drag scrubs the loop (8 s across the width), a tap jumps
/// to the next category; 2 s after the last touch the held frame cross-fades to rest over 0.6 s and
/// the loop starts again. Reduced motion: the field with "Search anything" and its cards, still.
///
/// The Swift build holds its first frame until its card images are uploaded (a warm-up); here the
/// cards are recorded pictures, so the loop starts on the first frame.
class GlowSearchSplash extends StatefulWidget {
  const GlowSearchSplash({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the loop by itself.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<GlowSearchSplash> createState() => GlowSearchSplashState();
}

class GlowSearchSplashState extends State<GlowSearchSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  double _epoch = 0, _heldTime = 0, _dragStart = 0, _width = 393;
  double? _releasedAt;
  bool _touching = false;
  Offset _downAt = Offset.zero;
  int? _pointer;

  /// The loop time to draw, and how far the frame has cross-faded back to rest.
  (double, double) get frame {
    final preview = widget.previewTime;
    if (preview != null) return (preview % _M.loop, 0);
    if (reducedMotion) return (_M.restTime, 0);
    if (_touching) return (_heldTime, 0);
    final released = _releasedAt;
    if (released != null) {
      final elapsed = now - released;
      if (elapsed < 2) return (_heldTime, 0);
      if (elapsed < 2.6) return (_heldTime, _M.ease((elapsed - 2) / .6));
      return (widget.autoPlay ? (elapsed - 2.6) % _M.loop : 0, 0);
    }
    if (!widget.autoPlay) return (0, 0);
    return (math.max(0.0, now - _epoch) % _M.loop, 0);
  }

  /// The loop time shown now.
  double get loopTime => frame.$1;

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay ||
          _touching ||
          (_releasedAt != null && now - _releasedAt! < 2.7));

  @override
  void onTick(double now, double dt) {
    final released = _releasedAt;
    if (released != null &&
        !_touching &&
        widget.autoPlay &&
        now - released >= 2.6) {
      _epoch = released + 2.6;
      _releasedAt = null;
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void didUpdateWidget(GlowSearchSplash oldWidget) {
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

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  void _down(PointerDownEvent event) {
    if (!_interactive || _pointer != null) return;
    _pointer = event.pointer;
    _downAt = event.localPosition;
    _dragStart = loopTime;
    _heldTime = _dragStart;
    _touching = true;
    HapticFeedback.lightImpact();
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final dx = event.localPosition.dx - _downAt.dx;
    _heldTime = (_dragStart + dx / _width * _M.scrubSpan).clamp(
      0.0,
      _M.loop - .01,
    );
    _repaint.value++;
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final d = event.localPosition - _downAt;
    if (event is PointerUpEvent && d.dx.abs() < 8 && d.dy.abs() < 8) {
      _heldTime = _M.nextBeat(_dragStart);
      HapticFeedback.lightImpact();
    }
    _touching = false;
    _releasedAt = now;
    _repaint.value++;
    wake();
  }

  void replay() {
    _epoch = now;
    _releasedAt = null;
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: ColoredBox(
      color: const Color(0xFF000000),
      child: LayoutBuilder(
        builder: (context, box) {
          _width = box.maxWidth;
          return Semantics(
            container: true,
            label:
                'Trove. Search anything: illustration, typography, 3D shapes.',
            hint: 'Tap to skip ahead, drag to scrub.',
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Replay splash'): replay,
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(
                size: box.biggest,
                painter: _ScenePainter(this, _repaint),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.state, Listenable repaint) : super(repaint: repaint);
  final GlowSearchSplashState state;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 393;
    final height = size.height / math.max(scale, .01);
    final (t, blend) = state.frame;
    final scene = _Scene(canvas, height, GlowSearchSplashArt.shared);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF000000),
    );
    canvas
      ..save()
      ..scale(scale);
    final bounds = Rect.fromLTWH(-20, -20, 433, height + 40);
    if (blend <= 0) {
      scene.draw(t);
    } else {
      paintGroup(canvas, bounds, 1 - blend, () => scene.draw(t));
      paintGroup(canvas, bounds, blend, () => scene.draw(0));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.state != state;
}

/// Draws one frame from the loop time alone (Swift `GlowSearchSplashScene.draw`).
class _Scene {
  _Scene(this.c, this.height, this.art);
  final Canvas c;
  final double height;
  final GlowSearchSplashArt art;

  double get fieldY => (height * .44).roundToDouble();

  static final _text = typeStyle(17, rgb(0xFFFFFF, .92));
  static double textWidth(String text) =>
      text.isEmpty ? 0 : textPainter(text, _text).width;

  /// The text starts where "Search anything" is centred; longer words run on to the right.
  static double get textX => _M.centerX - textWidth('Search anything') / 2;

  static final _fill = Paint();

  void radial(double x, double y, double r, int hex, double alpha) {
    if (alpha <= .002) return;
    c.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..shader = ui.Gradient.radial(Offset(x, y), r, [
          rgb(hex, alpha),
          rgb(hex, 0),
        ]),
    );
  }

  static Color _black(double a) => Color.fromRGBO(0, 0, 0, a.clamp(0.0, 1.0));

  void draw(double t) {
    final fy = fieldY;
    _drawCards(t);
    // A black band keeps the field clear of the cards; a scrim keeps the status bar legible.
    final band = _M.ease((t - 3.7) / .7);
    if (band > 0) {
      c.drawRect(
        Rect.fromLTWH(-20, fy - 170, 433, 340),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, fy - 170),
            Offset(0, fy + 170),
            [_black(0), _black(band), _black(band), _black(0)],
            const [0, .18, .82, 1],
          ),
      );
    }
    c.drawRect(
      const Rect.fromLTWH(-20, -20, 433, 110),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 90), [
          _black(.75),
          _black(0),
        ]),
    );

    final (text, active, hold) = _M.typed(t);
    final open = _M.pillOpen(t), streak = _M.streak(t), prism = _M.prism(t);
    final typedWidth = textWidth(text);
    final caretX = _M.lerp(_M.centerX, textX + typedWidth + 2.5, open);

    // Haze and pill glow.
    radial(caretX + 60, fy - 70, 240, 0xFFFFFF, .10 * prism);
    radial(caretX + 30, fy, 120, _M.pink, .12 * prism);
    radial(_M.centerX - 70, fy, 150, _M.pink, .22 * streak);
    radial(_M.centerX + 70, fy, 150, _M.violet, .22 * streak);

    // The field: the caret spreads into a pill that is only a faint glass hint while the glow is on.
    if (open > 0) {
      final w = _M.lerp(2.6, _M.pillWidth, open),
          h = _M.lerp(22, _M.pillHeight, open);
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(_M.centerX - w / 2, fy - h / 2, w, h),
        Radius.circular(h / 2),
      );
      final glow = math.min(1.0, streak + prism);
      c.drawRRect(
        pill,
        _fill
          ..color = rgb(
            0xFFFFFF,
            _M.lerp(1, .01 + .035 * glow, _M.ease(open / .6)),
          ),
      );
      final rim = math.min(1.0, .7 * streak + .3 * prism) * open;
      if (rim > .001) {
        c.drawRRect(
          pill,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..shader = ui.Gradient.linear(
              Offset(_M.centerX - w / 2, fy),
              Offset(_M.centerX + w / 2, fy),
              [rgb(_M.pink, rim), rgb(_M.violet, rim), rgb(_M.cyan, rim)],
              const [0, .5, 1],
            ),
        );
      }
    }

    // The streak flaring across the field.
    if (streak > .002) {
      c
        ..save()
        ..translate(_M.centerX, fy)
        ..scale(1, .09);
      c.drawCircle(
        Offset.zero,
        170,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            170,
            [
              rgb(_M.pink, .9 * streak),
              rgb(_M.violet, .5 * streak),
              rgb(_M.violet, 0),
            ],
            const [0, .5, 1],
          ),
      );
      c.restore();
      final half = _M.pillWidth / 2 * math.max(open, .25);
      c.drawRect(
        Rect.fromLTWH(_M.centerX - half, fy - .75, 2 * half, 1.5),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(_M.centerX - half, fy),
            Offset(_M.centerX + half, fy),
            [
              rgb(_M.pink, 0),
              rgb(_M.pink, streak),
              rgb(0xFFFFFF, streak),
              rgb(_M.violet, streak),
              rgb(_M.violet, 0),
            ],
            const [0, .25, .5, .75, 1],
          ),
      );
    }

    // The placeholder, its leading edge at the text start, centred on the field.
    if (text.isNotEmpty) {
      final painter = textPainter(text, _text);
      painter.paint(c, Offset(textX, fy - painter.height / 2));
    }

    // The prismatic fan to the right of the caret.
    if (prism > .002) {
      final box = Rect.fromLTWH(caretX, fy - 30, 40, 60);
      c.saveLayer(
        box,
        Paint()..color = rgb(0xFFFFFF, math.min(1.0, prism) * .95),
      );
      final quad = Path()
        ..moveTo(caretX + 2, fy - 12)
        ..lineTo(caretX + 34, fy - 24)
        ..lineTo(caretX + 34, fy + 20)
        ..lineTo(caretX + 2, fy + 12)
        ..close();
      c.drawPath(
        quad,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, fy - 24),
            Offset(0, fy + 20),
            [rgb(_M.pink), rgb(_M.violet), rgb(_M.cyan)],
            const [0, .5, 1],
          ),
      );
      c.drawRect(
        box,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(caretX + 2, 0),
            Offset(caretX + 34, 0),
            [rgb(0xFFFFFF), rgb(0xFFFFFF, 0)],
          ),
      );
      c.restore();
      radial(caretX + 12, fy - 8, 26, _M.pink, .5 * prism);
      radial(caretX + 12, fy + 10, 18, _M.cyan, .35 * prism);
      radial(caretX, fy, 14, 0xFFFFFF, .35 * prism);
    }

    // The caret, or the mark it comes from.
    final (morph, s) = _M.mark(t);
    if (t < 1.1 || t >= 11.1) {
      final w = _M.lerp(38, 2.6, morph) * s,
          h = _M.lerp(50, 22, morph) * s,
          r = _M.lerp(8, 1.3, morph) * s;
      final cut = math.min(13.0, math.max(0.0, 12 * (1 - morph * 1.7))) * s;
      final hole = 4.2 * _M.clamp(1 - morph * 2) * s;
      c.drawPath(
        _markPath(_M.centerX, fy, w, h, r, cut, hole),
        _fill..color = rgb(0xFFFFFF),
      );
    } else {
      final alpha = _M.caretAlpha(t, active, hold);
      if (alpha > 0) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(caretX - 1.3, fy - 11, 2.6, 22),
            const Radius.circular(1.3),
          ),
          _fill..color = rgb(0xFFFFFF, alpha),
        );
      }
    }
  }

  /// The Trove tag: a rounded rectangle whose top corners are cut at 45° by [cut], with a punched hole.
  /// Once [cut] is no larger than [r] it is a plain rounded rectangle (the caret).
  static Path _markPath(
    double cx,
    double cy,
    double w,
    double h,
    double r,
    double cut,
    double hole,
  ) {
    final x = cx - w / 2, y = cy - h / 2;
    final p = Path()..fillType = PathFillType.evenOdd;
    if (cut > r) {
      p
        ..moveTo(x + cut, y)
        ..lineTo(x + w - cut, y)
        ..lineTo(x + w, y + cut);
    } else {
      p
        ..moveTo(x + r, y)
        ..lineTo(x + w - r, y)
        ..quadraticBezierTo(x + w, y, x + w, y + r);
    }
    p
      ..lineTo(x + w, y + h - r)
      ..quadraticBezierTo(x + w, y + h, x + w - r, y + h)
      ..lineTo(x + r, y + h)
      ..quadraticBezierTo(x, y + h, x, y + h - r);
    if (cut > r) {
      p.lineTo(x, y + cut);
    } else {
      p
        ..lineTo(x, y + r)
        ..quadraticBezierTo(x, y, x + r, y);
    }
    p.close();
    if (hole > .2)
      p.addOval(
        Rect.fromCircle(center: Offset(cx, y + 12 - hole), radius: hole),
      );
    return p;
  }

  static final _image = Paint()..filterQuality = FilterQuality.low;

  void _drawCards(double t) {
    if (t < 3.45 || t >= 10.95) return;
    final fy = fieldY, flow = t - 3.45;
    const cards = GlowSearchSplashCard.all;
    for (var index = 0; index < cards.length; index++) {
      final card = cards[index];
      final y = card.baseY - GlowSearchSplashCard.speeds[card.column] * flow;
      final cx = card.x + card.width / 2, cy = y + card.height / 2;
      // Bloom out of the field.
      final delay =
          math.min(1.0, (cy - fy).abs() / 500) * .45 + card.column * .04;
      final p = _M.clamp((t - 3.45 - delay) / .8);
      if (p <= 0) continue;
      final grow = _M.easeOut(p);
      final reach = _M.lerp(.3, 1, grow);
      var x = _M.centerX + (cx - _M.centerX) * reach;
      var yy = fy + (cy - fy) * reach;
      final size = _M.lerp(.4, 1, grow);
      var alpha = _M.ease(p * 1.4);
      final sharp = _M.ease((p - .3) / .6);
      // Fly away at the end.
      final exitDelay = card.column * .05 + _M.clamp(cy / height) * .1;
      final away = _M.clamp((t - 10.2 - exitDelay) / .5);
      yy -= 1100 * away * away * away;
      alpha *= 1 - _M.ease((t - 10.55 - exitDelay) / .2);
      // Category swaps, top to bottom.
      final swapDelay = _M.clamp(cy / height) * .4 + card.column * .05;
      var from = 0;
      var swap = 0.0;
      for (var k = 1; k <= 3; k++) {
        final u = _M.clamp((t - _M.erases[k - 1] - .25 - swapDelay) / .4);
        if (u >= 1) {
          from = k;
        } else {
          swap = _M.ease(u);
          break;
        }
      }
      // The card turns edge-on and back, and shows the next category's artwork once past edge-on.
      final flip = math.cos(math.pi * swap).abs();
      final shown = swap < .5 ? from : from + 1;
      alpha *= .55 + .45 * flip;
      final w = card.width * size * flip, h = card.height * size;
      x -= w / 2;
      yy -= h / 2;
      if (yy > height + 20 || yy + h < -20 || alpha <= .002 || w < .5) continue;
      final rect = Rect.fromLTWH(x, yy, w, h);
      var sharpAlpha = alpha;
      if (sharp < 1 && shown == 0) {
        final radius = Radius.elliptical(
          math.min(w / 2, GlowSearchSplashCard.radius * size * flip),
          GlowSearchSplashCard.radius * size,
        );
        final image = art.soft[index];
        c
          ..save()
          ..clipRRect(RRect.fromRectAndRadius(rect, radius));
        c.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          rect,
          _image..color = rgb(0xFFFFFF, alpha),
        );
        c.restore();
        sharpAlpha = alpha * sharp;
      }
      paintGroup(c, rect, sharpAlpha, () {
        c
          ..save()
          ..translate(rect.left, rect.top)
          ..scale(w / card.width, h / card.height)
          ..drawPicture(art.sharp[shown][index])
          ..restore();
      });
    }
  }
}
