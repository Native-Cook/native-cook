import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ThinkingWordShimmerMotion;

const _interFamily = 'ThinkingWordShimmerInterSemiBold';
const _background = 0x04080A,
    _teal = 0x12505F,
    _deepTeal = 0x0B3A47,
    _warm = 0x8C7A4E;
const _text = 0xE6ECEE, _label = 0x7D8A90, _step = 0x263034;

/// An assistant at work: the request on top and, in a black card, one status word at a time
/// ("Thinking...", "Processing...", "Analyzing...", "Computing...", "Almost..."). Each word rises in
/// sharpening from a blur, a bright band sweeps through its letters while its three dots pulse, then it
/// lifts away blurring as the next word rises in under it (2 s a word, a 10 s loop). A tap skips to the
/// next word; 2 s later the loop starts again from the first. Reduced motion holds the word still.
class ThinkingWordShimmer extends StatefulWidget {
  const ThinkingWordShimmer({
    super.key,
    this.words = const [
      'Thinking',
      'Processing',
      'Analyzing',
      'Computing',
      'Almost',
    ],
    this.label = 'Assistant',
    this.request =
        "Summarise this week's customer calls and flag anything urgent.",
    this.hint = 'Tap to skip ahead',
    this.autoPlay = true,
    this.previewTime,
  });

  final List<String> words;
  final String label, request, hint;

  /// Goes through the words by itself, one every 2 s.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  double get loop => _M.slot * words.length;

  @override
  State<ThinkingWordShimmer> createState() => ThinkingWordShimmerState();
}

class ThinkingWordShimmerState extends State<ThinkingWordShimmer>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);

  /// The autoplay loop owns the words; false after a tap until the loop resumes.
  bool auto = true;
  double _loopStart = 0, _glowOrigin = 0, _lastTouch = 0;
  double? _resumeAt;
  int _current = 0;
  int? _previous;
  double _changedAt = -_M.landed;

  bool get _plays => widget.autoPlay && !reducedMotion;

  /// Loop time while [auto].
  double get loopTime {
    final p = widget.previewTime;
    if (p != null) return p % widget.loop;
    return (now - _loopStart) % widget.loop;
  }

  /// (current, previous, seconds since the change to current began).
  (int, int?, double) get words {
    if (widget.previewTime != null || (auto && _plays)) {
      final (c, p, since) = _M.atLoop(loopTime, widget.words.length);
      return (c, p, since);
    }
    return (_current, _previous, now - _changedAt);
  }

  /// The glows' phase, 0...2π.
  double get glowPhase {
    if (widget.previewTime != null) return 2 * math.pi * loopTime / widget.loop;
    if (reducedMotion) return 0;
    return 2 * math.pi * ((now - _glowOrigin) % widget.loop) / widget.loop;
  }

  @override
  void initState() {
    super.initState();
    auto = widget.autoPlay;
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ThinkingWordShimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  bool get moving => widget.previewTime == null && !reducedMotion;

  @override
  void onTick(double now, double dt) {
    if (!auto && _plays) {
      if (_resumeAt == null && now - _lastTouch >= _M.userHold) {
        final s = now - _changedAt - _M.landed;
        if (_current == 0 && s >= 0 && s < _M.switchAt) {
          _loopStart = _glowOrigin = now - s;
          auto = true;
        } else {
          _change(0, now);
          _resumeAt = _glowOrigin = now + _M.landed;
        }
      }
      final resume = _resumeAt;
      if (resume != null && now >= resume) {
        _loopStart = resume;
        _resumeAt = null;
        auto = true;
      }
    }
    final shown = words.$1;
    if (shown != _labelled)
      setState(() => _labelled = shown); // the card's semantics label
    _repaint.value++;
  }

  int _labelled = 0;

  void _change(int to, double at) {
    _previous = _current;
    _current = to;
    _changedAt = at;
  }

  /// Skips to the next word (a tap anywhere).
  void skip() {
    if (widget.previewTime != null) return;
    final (c, p, since) = words;
    _current = c;
    _previous = p;
    _changedAt = now - since;
    auto = false;
    _resumeAt = null;
    _lastTouch = now;
    _change(
      (_current + 1) % widget.words.length,
      reducedMotion ? now - 1 : now,
    );
    HapticFeedback.lightImpact();
    setState(() {}); // the card's semantics label
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final (current, _, _) = words;
    return ColoredBox(
      color: rgb(_background),
      child: LayoutBuilder(
        builder: (context, box) {
          final layout = _Layout(box.biggest, safe, widget);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: skip,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _Painter(this, layout, _repaint)),
                ),
                Positioned.fromRect(
                  rect: layout.card,
                  child: Semantics(
                    container: true,
                    label: '${widget.words[current]}…',
                    hint: widget.hint,
                    onTap: skip,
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

TextStyle _inter(double size, Color color, {double? lineHeight}) =>
    typeStyle(size, color, family: _interFamily, lineHeight: lineHeight);

class _Layout {
  _Layout(this.size, EdgeInsets safe, ThinkingWordShimmer w) {
    final inner = size.width - 40;
    label = textPainter(
      w.label.toUpperCase(),
      typeStyle(13, rgb(_label), weight: FontWeight.w600, kerning: 1.6),
    );
    // SwiftUI's `.lineSpacing(4)`: the font's own line height plus 4 between lines.
    final natural = textPainter('A', _inter(22, rgb(_text))).height;
    request = textPainter(
      w.request,
      _inter(22, rgb(_text, .92), lineHeight: natural + 4),
      width: inner,
    );
    hint = textPainter(
      w.hint,
      typeStyle(13, rgb(_label, .8), weight: FontWeight.w500),
    );
    labelTop = safe.top + 20;
    requestTop = labelTop + label.height + 10 - 2;
    final top = requestTop + 2 + request.height - 4;
    final hintTop = size.height - safe.bottom - 28 - hint.height;
    hintPos = Offset((size.width - hint.width) / 2, hintTop);
    final cardH = (inner * .62).roundToDouble();
    final group = cardH + 24 + 3;
    final y = top + math.max(0, hintTop - top - group) / 2;
    card = Rect.fromLTWH(20, y, inner, cardH);
    stepsY = card.bottom + 24;
  }

  final Size size;
  late final TextPainter label, request, hint;
  late final double labelTop, requestTop, stepsY;
  late final Offset hintPos;
  late final Rect card;
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.layout, Listenable repaint)
    : super(repaint: repaint);
  final ThinkingWordShimmerState state;
  final _Layout layout;
  static final _fill = Paint();
  static final _shadow = Paint()
    ..color = const Color.fromRGBO(0, 0, 0, .6)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15);
  static final _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = const Color.fromRGBO(255, 255, 255, .07);
  static final _layer = Paint();
  static final _band = Paint()..blendMode = BlendMode.srcIn;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final phase = state.glowPhase;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_background));
    void glow(int hex, double alpha, double x, double y, double r) {
      final c = Offset(w * x, h * y);
      _fill.shader = ui.Gradient.radial(c, r, [rgb(hex, alpha), rgb(hex, 0)]);
      canvas.drawRect(Offset.zero & size, _fill);
      _fill.shader = null;
    }

    glow(
      _teal,
      .75,
      .7 + .05 * math.sin(phase),
      .3 + .03 * math.cos(phase),
      w * .75,
    );
    glow(_deepTeal, .85, .2 + .04 * math.cos(phase), .7, w * .65);
    glow(
      _warm,
      .6,
      .56 + .06 * math.sin(phase + 1.3),
      .68 + .02 * math.sin(phase),
      w * .6,
    );

    final l = layout;
    l.label.paint(canvas, Offset(20, l.labelTop));
    l.request.paint(canvas, Offset(20, l.requestTop));
    l.hint.paint(canvas, l.hintPos);

    // The card.
    final shape = RSuperellipse.fromRectAndRadius(
      l.card,
      const Radius.circular(28),
    );
    canvas.drawRSuperellipse(shape.shift(const Offset(0, 18)), _shadow);
    canvas.drawRSuperellipse(shape, _fill..color = const Color(0xFF000000));
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        l.card.deflate(.5),
        const Radius.circular(27.5),
      ),
      _border,
    );

    final (current, previous, since) = state.words;
    final reduced = state.reducedMotion && state.widget.previewTime == null;
    final centre = l.card.center;
    if (reduced) {
      final p = _M.clamp(since / .25);
      if (previous != null && p < 1)
        _status(canvas, centre, previous, 0, 1 - p, 0, 0, true);
      _status(canvas, centre, current, 0, p, 0, 0, true);
    } else {
      if (previous != null && since < _M.exitFor) {
        final q = _M.easeIn(_M.clamp(since / _M.exitFor));
        _status(
          canvas,
          centre,
          previous,
          _M.switchAt + since,
          1 - q,
          _M.blur * q,
          -_M.travel * q,
          false,
        );
      }
      final q = _M.easeOut(_M.clamp((since - _M.enterDelay) / _M.enterFor));
      _status(
        canvas,
        centre,
        current,
        math.max(0, since - _M.landed),
        q,
        _M.blur * (1 - q),
        _M.travel * (1 - q),
        false,
      );
    }

    // The step bars, current one wide (a spring, response 0.4, damping 0.85).
    final p = reduced
        ? 1.0
        : spring(0, 1, since, stiffness: springStiffness(.4), damping: .85);
    final n = state.widget.words.length;
    double width(int i) =>
        14 +
        14 *
            ((i == current ? 1.0 : 0.0) * p +
                (i == previous ? 1.0 : 0.0) * (1 - p));
    var total = 6.0 * (n - 1);
    for (var i = 0; i < n; i++) {
      total += width(i);
    }
    var x = centre.dx - total / 2;
    for (var i = 0; i < n; i++) {
      final bw = width(i);
      final k = clamp01((bw - 14) / 14);
      canvas.drawRRect(
        RRect.fromLTRBR(
          x,
          l.stepsY,
          x + bw,
          l.stepsY + 3,
          const Radius.circular(1.5),
        ),
        _fill..color = Color.lerp(rgb(_step), rgb(_text), k)!,
      );
      x += bw + 6;
    }
  }

  /// A status word and its three dots, centred at [centre] + (0, [dy]): the word lit by the band,
  /// the dots pulsing; the whole at [opacity], out of focus by [blur].
  void _status(
    Canvas canvas,
    Offset centre,
    int i,
    double s,
    double opacity,
    double blur,
    double dy,
    bool still,
  ) {
    if (opacity <= .001) return;
    final word = textPainter(
      state.widget.words[i],
      _inter(24, const Color(0xFFFFFFFF)),
    );
    final dot = textPainter('.', _inter(24, const Color(0xFFFFFFFF)));
    final total = word.width + 3 * dot.width;
    final left = centre.dx - total / 2, top = centre.dy + dy - word.height / 2;
    final bounds = Rect.fromLTWH(left, top, total, word.height);
    paintGroup(canvas, bounds, opacity, () {
      final wordRect = Rect.fromLTWH(left, top, word.width, word.height);
      final base = still ? .9 : _M.base;
      canvas.saveLayer(wordRect.inflate(2), _layer);
      word.paint(canvas, wordRect.topLeft);
      final c = still ? 2.0 : _M.band(s);
      final b = Color.fromRGBO(255, 255, 255, base);
      _band.shader = ui.Gradient.linear(
        Offset(left + (c - .5) * word.width, 0),
        Offset(left + (c + .5) * word.width, 0),
        [b, b, const Color(0xFFFFFFFF), b, b],
        const [0, .2, .5, .8, 1],
      );
      canvas.drawRect(wordRect.inflate(2), _band);
      _band.shader = null;
      canvas.restore();
      for (var k = 0; k < 3; k++) {
        final x = left + word.width + k * dot.width;
        paintGroup(
          canvas,
          Rect.fromLTWH(x, top, dot.width, word.height),
          still ? .9 : _M.dot(k, s),
          () {
            dot.paint(canvas, Offset(x, top));
          },
        );
      }
    }, blur: blur / 2); // SwiftUI blur radius ≈ 2 sigma (checked on the video)
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.layout.size != layout.size || old.state != state;
}
