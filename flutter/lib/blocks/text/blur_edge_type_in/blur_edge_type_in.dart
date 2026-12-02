import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = BlurEdgeMotion;

/// Blur Edge Type-In: a writing app's welcome screen on near-black. A four-line headline in tall
/// condensed capitals (Bebas Neue) is typed in letter by letter: the last four characters behind
/// the moving front are blurred, faint and spread out to the right, and sharpen and close up as
/// the front moves on. An orange caret rides the front (and pulses while the headline holds) and a
/// thin bar under the headline fills with it. After a hold the headline is taken back from its
/// end. Dragging sideways scrubs the front (1 character per 8 pt); 2 s after the finger lifts the
/// headline is taken back over 0.9 s and the loop starts over. Reduce Motion: the whole headline,
/// no caret, no scrubbing.
class BlurEdgeTypeIn extends StatefulWidget {
  const BlurEdgeTypeIn({
    super.key,
    this.lines = const ['ONE WORD', 'AT A TIME.', 'THEN THE', 'NEXT ONE.'],
    this.label = 'Daily pages',
    this.day = 'Day 12',
    this.message =
        'A quiet editor that shows only the line you are on. Everything else can wait.',
    this.action = 'Start writing',
    this.hint = 'Drag sideways to scrub',
    this.autoPlay = true,
    this.previewTime,
  });

  final List<String> lines;
  final String label;
  final String day;
  final String message;
  final String action;
  final String hint;

  /// Types the headline in and takes it back by itself, every [BlurEdgeMotion.loop] seconds.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken `% loop`).
  final double? previewTime;

  @override
  State<BlurEdgeTypeIn> createState() => BlurEdgeTypeInState();
}

class BlurEdgeTypeInState extends State<BlurEdgeTypeIn>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _BlurEdgePainter(this, _frame);

  BlurEdgeLayout? _layout;
  double _layoutWidth = -1;
  EdgeInsets insets = EdgeInsets.zero;

  double _origin = 0;

  /// True from a touch until the headline is back at rest and the loop has started over.
  bool manual = false;
  final _front = BlurEdgeTween(0);
  final _caretShown = BlurEdgeTween(0);
  double? _dragFrom;
  double _dragStartX = 0;
  int _lastWord = 0;
  double? _returnAt, _restartAt;

  /// The headline for a screen [width], made again when fonts change.
  BlurEdgeLayout layoutFor(double width) {
    if (_layout == null || width != _layoutWidth) {
      _layoutWidth = width;
      _layout = BlurEdgeLayout(widget.lines, width - 48, 104);
    }
    return _layout!;
  }

  void _fontsChanged() {
    _layout = null;
    _frame.value++;
  }

  double get _loopTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    return (now - _origin) % _M.loop;
  }

  bool get _plays => widget.autoPlay && !reducedMotion;

  /// The front, in characters, for [layout].
  double frontFor(BlurEdgeLayout layout) {
    if (widget.previewTime != null) {
      return _M.front(_loopTime, layout.full);
    }
    if (manual) return _front.value(now);
    if (!_plays) return layout.full;
    return _M.front(_loopTime, layout.full);
  }

  double get caretOpacity {
    if (widget.previewTime != null) return _M.caret(_loopTime);
    if (manual) return _caretShown.value(now);
    if (!_plays) return 0;
    return _M.caret(_loopTime);
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (manual) return true;
    return _plays;
  }

  @override
  void onTick(double now, double dt) {
    final back = _returnAt;
    if (back != null && now >= back) {
      _returnAt = null;
      _front.retarget(0, back, _M.settle, _M.easeInOut);
      _restartAt = back + _M.settle;
    }
    final restart = _restartAt;
    if (restart != null && now >= restart) {
      _restartAt = null;
      _origin = now;
      manual = false;
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      manual = false;
      _dragFrom = null;
      _returnAt = _restartAt = null;
    }
    _frame.value++;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void didUpdateWidget(BlurEdgeTypeIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines.join('\n') != widget.lines.join('\n')) _layout = null;
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (reducedMotion || widget.previewTime != null) return;
    final layout = layoutFor(context.size!.width);
    final current = frontFor(layout);
    _caretShown
      ..set(caretOpacity)
      ..retarget(1, now, _M.caretFade, Curves.linear);
    _dragFrom = current;
    _dragStartX = event.localPosition.dx;
    manual = true;
    _front.set(current);
    _lastWord = layout.words(current);
    _returnAt = _restartAt = null;
    HapticFeedback.selectionClick();
    wake();
  }

  void _move(PointerMoveEvent event) {
    final from = _dragFrom;
    if (from == null) return;
    final layout = layoutFor(context.size!.width);
    final dx = event.localPosition.dx - _dragStartX;
    final target = (from + dx / _M.dragStep).clamp(0.0, layout.full);
    _front.retarget(target, now, .12, _M.easeOut);
    final w = layout.words(target);
    if (w != _lastWord) HapticFeedback.selectionClick();
    _lastWord = w;
    _frame.value++;
  }

  void _up(PointerEvent event) {
    if (_dragFrom == null) return;
    _dragFrom = null;
    _returnAt = now + _M.userHold;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    return Semantics(
      container: true,
      label:
          '${widget.lines.join(' ')}. ${widget.message} ${widget.action}. ${widget.hint}',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: CustomPaint(painter: _painter, size: Size.infinite),
      ),
    );
  }
}

/// Where everything sits on a screen: SwiftUI's VStack with its spacers (the room is shared
/// one part above the headline, two below the message).
class _Screen {
  _Screen(Size size, EdgeInsets insets, this.layout, String message)
    : width = size.width,
      height = size.height {
    final messageHeight = _messagePainter(message, width).height - 3;
    topRow = insets.top + 12;
    final hintHeight = _line(13);
    hintTop = height - insets.bottom - 12 - hintHeight;
    button = Rect.fromLTWH(24, hintTop - 16 - 56, width - 48, 56);
    final fixed =
        topRow +
        _line(13) +
        layout.height +
        28 +
        2 +
        24 +
        messageHeight +
        (height - button.top);
    final room = height - fixed;
    final share = room >= 72 ? room / 3 : math.max(0.0, room / 2);
    headlineTop = topRow + _line(13) + share;
    progress = Rect.fromLTWH(
      24,
      headlineTop + layout.height + 28,
      width - 48,
      2,
    );
    messageTop = progress.bottom + 24;
  }

  static double _line(double size) => size * 1.1934;

  static TextPainter _messagePainter(String text, double width) => textPainter(
    text,
    typeStyle(17, rgb(0xFFFFFF, .62), lineHeight: _line(17) + 3, kerning: -.43),
    width: width - 48,
  );

  final double width, height;
  final BlurEdgeLayout layout;
  late final double topRow, headlineTop, messageTop, hintTop;
  late final Rect progress, button;
}

class _BlurEdgePainter extends CustomPainter {
  _BlurEdgePainter(this.state, Listenable frame) : super(repaint: frame);

  final BlurEdgeTypeInState state;

  static const _background = Color(0xFF070707);
  static const _caret = Color(0xFFFF5B2E);
  static const _white = Color(0xFFFFFFFF);

  _Screen? _screen;
  final _paint = Paint();
  final _layerPaint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final widget = state.widget;
    final layout = state.layoutFor(size.width);
    var screen = _screen;
    if (screen == null ||
        screen.layout != layout ||
        screen.width != size.width ||
        screen.height != size.height) {
      screen = _screen = _Screen(size, state.insets, layout, widget.message);
    }
    canvas.drawRect(Offset.zero & size, _paint..color = _background);

    // The top row: label and day.
    final small = typeStyle(
      13,
      rgb(0xFFFFFF, .55),
      weight: FontWeight.w600,
      kerning: .6,
    );
    final label = textPainter(widget.label, small);
    final day = textPainter(widget.day, small);
    final rowBaseline = screen.topRow + .952 * 13;
    paintBaseline(canvas, label, 24, rowBaseline);
    paintBaseline(canvas, day, size.width - 24 - day.width, rowBaseline);

    final f = state.frontFor(layout);
    _headline(canvas, layout, screen.headlineTop, f, state.caretOpacity);

    // The progress bar under the headline.
    final p = math.min(1.0, f / layout.full);
    final track = screen.progress;
    canvas.drawRRect(
      RRect.fromRectAndRadius(track, const Radius.circular(1)),
      _paint..color = rgb(0xFFFFFF, .14),
    );
    if (p > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(track.left, track.top, track.width * p, track.height),
          const Radius.circular(1),
        ),
        _paint..color = rgb(0xFFFFFF, .8),
      );
    }

    _Screen._messagePainter(
      widget.message,
      size.width,
    ).paint(canvas, Offset(24, screen.messageTop - 1.5));

    // The button and the hint.
    final button = screen.button;
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(28)),
      _paint..color = _white,
    );
    final action = textPainter(
      widget.action,
      typeStyle(17, _background, weight: FontWeight.w600, kerning: -.43),
    );
    action.paint(
      canvas,
      Offset(
        button.center.dx - action.width / 2,
        button.center.dy - action.height / 2,
      ),
    );
    final hint = textPainter(
      widget.hint,
      typeStyle(13, rgb(0xFFFFFF, .4), weight: FontWeight.w500, kerning: -.08),
    );
    hint.paint(
      canvas,
      Offset(
        (size.width - hint.width) / 2,
        screen.hintTop + (_Screen._line(13) - hint.height) / 2,
      ),
    );
  }

  void _headline(
    Canvas canvas,
    BlurEdgeLayout layout,
    double top,
    double f,
    double caret,
  ) {
    final size = layout.size;
    final style = BlurEdgeLayout.style(size, _white);
    for (final g in layout.glyphs) {
      if (g.character.isEmpty || g.character == ' ') continue;
      final d = f - g.index;
      if (d <= 0) continue;
      final u = clamp01(d / _M.edge);
      final k = (1 - u) * (1 - u);
      final blur = _M.maxBlur * size * k;
      final x = 24 + g.x + _M.maxShift * size * k;
      final baseline = top + layout.cap + g.line * layout.step;
      final painter = textPainter(g.character, style);
      if (u >= 1) {
        paintBaseline(canvas, painter, x, baseline);
        continue;
      }
      final bounds = Rect.fromLTWH(
        x,
        baseline - size,
        painter.width,
        size * 1.2,
      ).inflate(3 * blur + 2);
      _layerPaint
        ..color = _white.withValues(alpha: u)
        ..imageFilter = blur > .05
            ? ui.ImageFilter.blur(
                sigmaX: blur,
                sigmaY: blur,
                tileMode: TileMode.decal,
              )
            : null;
      canvas.saveLayer(bounds, _layerPaint);
      paintBaseline(canvas, painter, x, baseline);
      canvas.restore();
    }
    // The caret, just ahead of the newest letter.
    if (caret > .001) {
      final (line, atX) = layout.caret(f);
      final lead = clamp01(f) * clamp01((layout.full - f) / _M.edge);
      final x = 24 + atX + _M.maxShift * size * lead + 4 * clamp01(f);
      final y = top + line * layout.step;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y - .04 * size, 4, layout.cap + .08 * size),
          const Radius.circular(2),
        ),
        _paint..color = _caret.withValues(alpha: caret),
      );
    }
  }

  @override
  bool shouldRepaint(_BlurEdgePainter old) => false;
}
