import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';

/// Falling Word Stickers: a studio's landing screen whose call to action, "your next big project
/// starts here", is six pastel word stickers that drop from above the screen, bounce and settle into
/// a pile at the bottom, tilted and overlapping.
///
/// The loop (6 s, gravity 2600 pt/s²): the pile rests to 1.2 s; from the top sticker down the floor
/// gives way and they fall out of the screen; from 2.0 s the words drop in reading order, 0.14 s
/// apart, bounce twice (restitution 0.3) with a wobble, and have settled by 5.1 s.
///
/// Touch: a sticker can be picked up (light haptic, it lifts and grows 5%) and dragged; it leans with
/// the finger's speed and is thrown on release. Thrown stickers fall, bounce off the sides and land on
/// their own floor height; a hard landing gives a firmer haptic. A tap makes the sticker hop. 2 s
/// after the last touch the stickers glide back to the pile (0.6 s) and the loop starts over.
/// Reduced motion: the pile stays at rest and does not move.
class FallingWordStickers extends StatefulWidget {
  const FallingWordStickers({
    super.key,
    this.badge = 'Open for new briefs',
    this.headline = const [
      'Product sites that',
      'say it straight —',
      'clear, direct,',
      'no fluff.',
    ],
    this.subtitle = 'A two-person studio for sites and apps.',
    this.action = 'Start a project →',
    this.words = const ['your', 'next', 'big', 'project', 'starts', 'here'],
    this.autoPlay = true,
    this.onAction,
    this.previewTime,
  });

  final String badge;
  final List<String> headline;
  final String subtitle;
  final String action;

  /// The six words of the pile, in reading order.
  final List<String> words;
  final bool autoPlay;
  final VoidCallback? onAction;

  /// Freezes the loop at this time (seconds, taken `% loop`).
  final double? previewTime;

  static const loop = FallingWordStickersModel.loop;

  @override
  State<FallingWordStickers> createState() => FallingWordStickersState();
}

const _ink = Color(0xFF141414);
const _font = 'FallingWordStickersInterTightMedium';

TextStyle _inter(double size, Color color, {double tracking = 0}) => TextStyle(
  fontFamily: _font,
  fontFamilyFallback: [systemFamily(size)],
  fontSize: size,
  letterSpacing: tracking,
  color: color,
);

/// The copy column: badge, headline, subtitle and the button (Swift's VStack, measured).
class FallingWordStickersCopy {
  FallingWordStickersCopy(
    FallingWordStickers w,
    Size screen,
    EdgeInsets insets,
  ) {
    left = 24;
    width = screen.width - 48;
    var widest = 0.0;
    for (final line in w.headline) {
      widest = math.max(widest, textPainter(line, _inter(100, _ink)).width);
    }
    headlineSize = widest > 0 ? math.min(36, 100 * width / widest) : 36;
    badgeText = w.badge.toUpperCase();
    final badgeLabel = textPainter(badgeText, badgeStyle);
    badge = Rect.fromLTWH(
      left,
      insets.top + 16,
      12 + 6 + 8 + badgeLabel.width + 12,
      26,
    );
    headlineTop = badge.bottom + 20;
    final subtitleTop =
        headlineTop + w.headline.length * 1.08 * headlineSize + 14;
    subtitle = Offset(left, subtitleTop);
    final sub = textPainter(
      w.subtitle,
      subtitleStyle,
      width: width,
      maxLines: 2,
    );
    final label = textPainter(w.action, buttonStyle);
    button = Rect.fromLTWH(
      left,
      subtitleTop + sub.height + 24,
      label.width + 48,
      52,
    );
  }

  static final badgeStyle = TextStyle(
    fontFamily: '.AppleSystemUIFontMonospaced',
    fontFamilyFallback: const ['Menlo', 'CupertinoSystemText'],
    fontSize: 11,
    letterSpacing: 1,
    color: const Color(0xFFFFFFFF),
  );
  static final subtitleStyle = _inter(15, _ink.withValues(alpha: .55));
  static final buttonStyle = _inter(17, const Color(0xFFFFFFFF));

  late final double left, width, headlineSize, headlineTop;
  late final String badgeText;
  late final Rect badge, button;
  late final Offset subtitle;
}

class FallingWordStickersState extends State<FallingWordStickers>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = FallingWordStickersModel();
  final _frame = ValueNotifier(0);
  FallingWordStickersCopy? copy;
  int? _pointer;
  bool _onButton = false;
  Offset _downAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    model
      ..onLift = HapticFeedback.lightImpact
      ..onLand = (_) => HapticFeedback.mediumImpact();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  bool get _plays => widget.autoPlay && !reducedMotion;

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (_plays || !model.playing);

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) model.freeze(0);
  }

  @override
  void didUpdateWidget(FallingWordStickers oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    model.update(now, dt, autoPlay: _plays);
    _frame.value++;
  }

  double _fingerTime(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _onButton = copy?.button.contains(e.localPosition) ?? false;
    if (reducedMotion || widget.previewTime != null) return;
    if (model.begin(e.localPosition, _fingerTime(e))) {
      _onButton = false;
      wake();
      _frame.value++;
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (model.isDragging) {
      model.move(e.localPosition, _fingerTime(e));
      _frame.value++;
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (model.isDragging) {
      model.end(_fingerTime(e), now);
      wake();
    } else if (_onButton &&
        e is PointerUpEvent &&
        (e.localPosition - _downAt).distance < 20) {
      widget.onAction?.call();
    }
    _onButton = false;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: rgb(0xf3f2ee),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final c = copy = FallingWordStickersCopy(widget, size, mq.padding);
          final wasEmpty = model.stickers.isEmpty;
          model.prepare(
            widget.words,
            size,
            mq.padding.bottom,
            (word, s) => textPainter(word, _inter(s, _ink)).width,
          );
          final t = widget.previewTime;
          if (t != null) {
            model.freeze(t);
          } else if (reducedMotion) {
            model.freeze(0);
          } else if (wasEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Semantics(
                    label: widget.words.join(' '),
                    child: CustomPaint(painter: _Painter(this, _frame)),
                  ),
                ),
                Positioned.fromRect(
                  rect: c.button,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: widget.action,
                    onTap: widget.onAction ?? () {},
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
  _Painter(this.s, Listenable frame) : super(repaint: frame);
  final FallingWordStickersState s;

  static final _fill = Paint();
  static final _shadow = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final c = s.copy;
    if (c == null) return;
    _copy(canvas, c);
    final model = s.model;
    for (final i in model.order) {
      final st = model.stickers[i];
      final p = model.poses[i];
      if (p.y - math.max(st.width, st.height) >= model.screen.height) continue;
      final up = model.dragged == i ? 1.0 : 0.0;
      final rect = Rect.fromLTWH(
        -st.width / 2,
        -st.height / 2,
        st.width,
        st.height,
      );
      final shape = RRect.fromRectAndRadius(
        rect,
        Radius.circular(.1 * st.size),
      );
      _shadow
        ..color = Color.fromRGBO(0, 0, 0, .14 + .06 * up)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + 4 * up);
      canvas
        ..save()
        ..translate(p.x, p.y + 4 + 8 * up)
        ..rotate(p.a)
        ..scale(1 + .05 * up)
        ..drawRRect(shape, _shadow)
        ..restore()
        ..save()
        ..translate(p.x, p.y)
        ..rotate(p.a)
        ..scale(1 + .05 * up);
      _fill.color = st.color;
      canvas.drawRRect(shape, _fill);
      final word = textPainter(st.word, _inter(st.size, _ink));
      paintBaseline(
        canvas,
        word,
        -st.width / 2 + .24 * st.size,
        FallingWordStickersModel.baseline * st.size,
      );
      canvas.restore();
    }
  }

  void _copy(Canvas canvas, FallingWordStickersCopy c) {
    final w = s.widget;
    _fill.color = _ink;
    canvas.drawRRect(
      RRect.fromRectAndRadius(c.badge, const Radius.circular(13)),
      _fill,
    );
    _fill.color = rgb(0x3ddc84);
    canvas.drawCircle(
      Offset(c.badge.left + 12 + 3, c.badge.center.dy),
      3,
      _fill,
    );
    final badge = textPainter(c.badgeText, FallingWordStickersCopy.badgeStyle);
    badge.paint(
      canvas,
      Offset(c.badge.left + 26, c.badge.center.dy - badge.height / 2),
    );

    final hs = c.headlineSize;
    final style = _inter(hs, _ink, tracking: -.02 * hs);
    for (var i = 0; i < w.headline.length; i++) {
      final line = textPainter(w.headline[i], style);
      line.paint(
        canvas,
        Offset(c.left, c.headlineTop + (i + .5) * 1.08 * hs - line.height / 2),
      );
    }
    textPainter(
      w.subtitle,
      FallingWordStickersCopy.subtitleStyle,
      width: c.width,
      maxLines: 2,
    ).paint(canvas, c.subtitle);

    _fill.color = _ink;
    canvas.drawRRect(
      RRect.fromRectAndRadius(c.button, const Radius.circular(26)),
      _fill,
    );
    final label = textPainter(w.action, FallingWordStickersCopy.buttonStyle);
    label.paint(
      canvas,
      c.button.center - Offset(label.width / 2, label.height / 2),
    );
  }

  @override
  bool shouldRepaint(_Painter old) => true;
}
