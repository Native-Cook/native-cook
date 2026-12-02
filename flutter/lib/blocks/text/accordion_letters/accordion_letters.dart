import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'glyphs.dart';
import 'motion.dart';

typedef _M = AccordionMotion;

/// Accordion Letters: four rows of one repeated capital (Anybody Black), each row a fixed width
/// shared by its five letters, which squeeze to slivers and stretch to slabs like the bellows of an
/// accordion.
///
/// Autoplay: six beats of 1.2 s; each beat shows A, B or C in its palette and flips every row's
/// widths from one side to the other, rippling down the rows. Dragging across the screen pulls the
/// bulge to the finger (lower rows follow 0.07 s later); a tap plays the next beat now. 2 s after
/// the last touch the loop starts over. Reduce Motion: equal widths, a tap cuts to the next letter.
/// The letters are the font's outlines (read from its glyf table), stretched like Swift's paths.
class AccordionLetters extends StatefulWidget {
  const AccordionLetters({
    super.key,
    this.kicker = 'Width axis',
    this.range = '12 – 300 %',
    this.title = 'Every letter,\nevery width.',
    this.hint = 'Drag across the rows · tap for the next letter',
    this.autoPlay = true,
    this.previewTime,
  });

  final String kicker;
  final String range;
  final String title;
  final String hint;

  /// Plays the accordion by itself, every [AccordionMotion.loop] seconds round.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken `% loop`).
  final double? previewTime;

  /// The letters the beats cycle through (the outlines bundled with the block).
  static const letters = ['A', 'B', 'C'];

  @override
  State<AccordionLetters> createState() => AccordionLettersState();
}

class AccordionLettersState extends State<AccordionLetters>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _AccordionPainter(this, _frame);

  double _loopStart = 0;

  /// A beat played by a tap (it holds at its end), or null for the loop.
  int? _beat;
  double _beatStart = 0;
  final _blend = AccordionTween(0);
  final _trail = AccordionTrail();
  bool _dragging = false, _dragged = false, _swiping = false;
  int _frozenBeat = 0;
  double _frozenTau = 0;
  int _stillBeat = 0;
  int? _tick;
  double? _settleAt;
  Offset _downAt = Offset.zero;
  int _shownLetter = 0;

  /// The safe area, read in build for the painter.
  EdgeInsets insets = EdgeInsets.zero;

  /// The beat on screen and how far into it (0 ... 1.2 s).
  (int, double) beatAt(double at) {
    final preview = widget.previewTime;
    if (preview != null) return _loopBeat(preview % _M.loop);
    if (reducedMotion) return (_stillBeat, _M.beat);
    if (_dragged) return (_frozenBeat, _frozenTau);
    final beat = _beat;
    if (beat != null) return (beat, math.min(at - _beatStart, _M.beat));
    if (!widget.autoPlay) return (0, 0);
    return _loopBeat((at - _loopStart) % _M.loop);
  }

  (int, double) _loopBeat(double e) {
    final b = math.min(5, e ~/ _M.beat);
    return (b, e - b * _M.beat);
  }

  /// 0 ... 1: how much the finger's shape replaces the loop's.
  double get blend =>
      reducedMotion || widget.previewTime != null ? 0 : _blend.value(now);

  /// The finger's place `lag` seconds ago, in letters.
  double trailAt(double lag) => _trail.value(now - lag);

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (_settleAt != null) return true;
    if (reducedMotion) return false;
    return widget.autoPlay ||
        _dragging ||
        _beat != null ||
        _blend.active(now) ||
        _blend.value(now) != 0;
  }

  @override
  void onTick(double now, double dt) {
    final settle = _settleAt;
    if (settle != null && now >= settle && !_dragging) {
      _settleAt = null;
      _loopStart = now;
      _beat = null;
      _stillBeat = 0;
      if (_dragged) {
        _dragged = false;
        _blend.retarget(0, now, _M.blendOut, _M.easeInOut);
      }
    }
    _syncLabel();
    _frame.value++;
  }

  void _syncLabel() {
    final letter = beatAt(now).$1 % AccordionLetters.letters.length;
    if (letter != _shownLetter) setState(() => _shownLetter = letter);
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  void didUpdateWidget(AccordionLetters oldWidget) {
    super.didUpdateWidget(oldWidget);
    _shownLetter = beatAt(now).$1 % AccordionLetters.letters.length;
    _frame.value++;
    wake();
  }

  @override
  void initState() {
    super.initState();
    _shownLetter = beatAt(0).$1 % AccordionLetters.letters.length;
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (widget.previewTime != null) return;
    _dragging = true;
    _settleAt = null;
    _tick = null;
    _swiping = false;
    _downAt = event.position;
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (!_dragging || reducedMotion) return;
    if ((event.position - _downAt).distance > 8) _swiping = true;
    if (!_swiping) return;
    if (!_dragged) {
      final (b, tau) = beatAt(now);
      _frozenBeat = b;
      _frozenTau = tau;
      _dragged = true;
      _blend.retarget(1, now, _M.blendIn, easeOutStrong);
      HapticFeedback.lightImpact();
    }
    final f = _M.fingerIndex(event.localPosition.dx, context.size!.width);
    _trail.add(f, now);
    final notch = f.round();
    if (notch != _tick) {
      if (_tick != null) HapticFeedback.selectionClick();
      _tick = notch;
    }
    _frame.value++;
  }

  void _up(PointerEvent event) {
    if (!_dragging) return;
    _dragging = false;
    _settleAt = now + _M.idle;
    if (reducedMotion) {
      nextLetter();
      return;
    }
    if (!_swiping) _playNextBeat();
    _frame.value++;
    wake();
  }

  /// A tap: the next beat, now; a drag's shape gives way to it.
  void _playNextBeat() {
    final (b, _) = beatAt(now);
    if (_dragged) {
      _dragged = false;
      _blend.retarget(0, now, _M.blendIn, easeOutStrong);
    }
    _beat = b + 1;
    _beatStart = now;
    HapticFeedback.heavyImpact();
    _syncLabel();
  }

  /// The next letter (the semantic tap, and a tap under Reduce Motion).
  void nextLetter() {
    if (widget.previewTime != null) return;
    if (reducedMotion) {
      _stillBeat++;
      HapticFeedback.heavyImpact();
      _syncLabel();
    } else {
      _playNextBeat();
    }
    _settleAt = now + _M.idle;
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final letter = AccordionLetters.letters[_shownLetter];
    return Semantics(
      label: letter * _M.count,
      hint: widget.hint,
      onTap: nextLetter,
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

class _Glyph {
  _Glyph(List<double> ops, this.minX, this.width) : path = _build(ops);

  final Path path;
  final double minX, width;

  static Path _build(List<double> ops) {
    final path = Path();
    var i = 0;
    while (i < ops.length) {
      switch (ops[i].toInt()) {
        case 0:
          path.moveTo(ops[i + 1], ops[i + 2]);
          i += 3;
        case 1:
          path.lineTo(ops[i + 1], ops[i + 2]);
          i += 3;
        case 2:
          path.quadraticBezierTo(
            ops[i + 1],
            ops[i + 2],
            ops[i + 3],
            ops[i + 4],
          );
          i += 5;
        default:
          path.close();
          i += 1;
      }
    }
    return path;
  }
}

class _AccordionPainter extends CustomPainter {
  _AccordionPainter(this.state, Listenable frame) : super(repaint: frame);

  final AccordionLettersState state;

  /// Ink boxes at 100 pt from the font's glyf table (x min, width); cap height 1350 / 2000 em.
  static final _glyphs = {
    'A': _Glyph(accordionGlyphs['A']!, 2.7, 73.4),
    'B': _Glyph(accordionGlyphs['B']!, 3.8, 65.25),
    'C': _Glyph(accordionGlyphs['C']!, 1.6, 68.05),
  };
  static const _capHeight = 67.5;
  static const _mono = '.AppleSystemUIFontMonospaced';
  static const _monoFallback = ['SF Mono', 'Menlo', 'monospace'];

  final _logs = Float64List(_M.count);
  final _raw = Float64List(_M.count);
  final _back = Paint();
  final _ink = Paint();

  static TextStyle _monoStyle(
    double size,
    Color color,
    FontWeight weight,
    double tracking,
  ) => TextStyle(
    fontFamily: _mono,
    fontFamilyFallback: _monoFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: tracking,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final now = state.now;
    final widget = state.widget;
    final (beat, tau) = state.beatAt(now);
    final palette = accordionPalettes[beat % accordionPalettes.length];
    canvas.drawRect(Offset.zero & size, _back..color = palette.back);
    _ink.color = palette.ink;

    final top = size.height * .47 - _M.blockHeight / 2;
    final letterIndex = beat % AccordionLetters.letters.length;
    final glyph = _glyphs[AccordionLetters.letters[letterIndex]]!;
    final reduced = state.reducedMotion;
    final k = state.blend;
    final rowWidth = size.width - 2 * _M.margin - _M.gap * (_M.count - 1);
    for (var row = 0; row < _M.rows; row++) {
      if (reduced) {
        _logs.fillRange(0, _M.count, 0);
      } else {
        AccordionMotion.loopShape(beat, tau, row, _logs);
      }
      if (k > 0) {
        final f = state.trailAt(_M.rowLag * row);
        for (var j = 0; j < _M.count; j++) {
          final d = (j - f) / _M.bulgeWidth;
          _logs[j] += (_M.bulge * math.exp(-d * d) - _logs[j]) * k;
        }
      }
      var total = 0.0;
      for (var j = 0; j < _M.count; j++) {
        total += _raw[j] = math.exp(_logs[j]);
      }
      final baseline = top + row * (_M.rowHeight + _M.rowGap) + _M.rowHeight;
      var x = _M.margin;
      for (var j = 0; j < _M.count; j++) {
        final w = _raw[j] / total * rowWidth;
        final sx = w / glyph.width;
        const sy = _M.rowHeight / _capHeight;
        canvas
          ..save()
          ..translate(x - glyph.minX * sx, baseline)
          ..scale(sx, sy)
          ..drawPath(glyph.path, _ink)
          ..restore();
        x += w + _M.gap;
      }
    }

    _chrome(canvas, size, widget, letterIndex, palette.ink);
  }

  void _chrome(
    Canvas canvas,
    Size size,
    AccordionLetters widget,
    int letterIndex,
    Color ink,
  ) {
    final insets = state.insets;

    // The kicker row, 20 pt tall, 16 pt under the safe area.
    final mono = _monoStyle(12, ink.withValues(alpha: .75), FontWeight.w600, 2);
    final kicker = textPainter(widget.kicker.toUpperCase(), mono);
    final range = textPainter(widget.range, mono);
    final rowY = insets.top + 16;
    kicker.paint(canvas, Offset(20, rowY + (20 - kicker.height) / 2));
    range.paint(
      canvas,
      Offset(size.width - 20 - range.width, rowY + (20 - range.height) / 2),
    );

    // The bottom stack: title with the letter strip on its last baseline, then the hint.
    final bottom = size.height - math.max(insets.bottom, 16) - 12;
    final hint = textPainter(
      widget.hint.toUpperCase(),
      _monoStyle(10, ink.withValues(alpha: .6), FontWeight.w500, 1.4),
    );
    final avail = size.width - 40;
    final hintScale = hint.width > avail
        ? math.max(.8, avail / hint.width)
        : 1.0;
    final hintTop = bottom - hint.height * hintScale;
    canvas
      ..save()
      ..translate(20, hintTop)
      ..scale(hintScale)
      ..clipRect(Rect.fromLTWH(0, 0, avail / hintScale, hint.height));
    hint.paint(canvas, Offset.zero);
    canvas.restore();

    // SF 30 heavy: line box 35.8 pt, lineSpacing -2 puts the lines 33.8 pt apart.
    const titleSize = 30.0,
        ascent = .952 * titleSize,
        descent = .241 * titleSize;
    final titleBottom = hintTop - 14;
    final lines = widget.title.split('\n');
    final lastBaseline = titleBottom - descent;
    final titleStyle = typeStyle(
      titleSize,
      ink,
      weight: FontWeight.w800,
      kerning: -.6,
    );
    for (var i = 0; i < lines.length; i++) {
      final painter = textPainter(lines[i], titleStyle);
      final baseline =
          lastBaseline - (lines.length - 1 - i) * (ascent + descent - 2);
      paintBaseline(canvas, painter, 20, baseline);
    }

    var x = size.width - 20;
    for (var i = AccordionLetters.letters.length - 1; i >= 0; i--) {
      final painter = textPainter(
        AccordionLetters.letters[i],
        _monoStyle(
          15,
          ink.withValues(alpha: i == letterIndex ? 1 : .35),
          FontWeight.w700,
          0,
        ),
      );
      x -= painter.width;
      paintBaseline(canvas, painter, x, lastBaseline);
      x -= 10;
    }
  }

  @override
  bool shouldRepaint(_AccordionPainter old) => false;
}
