import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ScrambleDecodeHeadlineMotion;
typedef _F = ScrambleDecodeHeadlineFont;

const _background = 0x101114;
const _ink = 0xF2F2F2;
const _violet = 0x7C5CFF;

/// A release-notes hero whose headline keeps decoding itself: windows of letters turn into flickering violet
/// glyphs and settle back into white letters left to right, the violet glow behind following how much is
/// scrambled. A tap scrambles and decodes the whole headline; a drag scrambles the letters under the finger.
/// 2 s after the last touch the loop starts again from its clean first frame.
class ScrambleDecodeHeadline extends StatefulWidget {
  const ScrambleDecodeHeadline({
    super.key,
    this.lines = const ['Always', 'shipping', 'something', 'new.'],
    this.badge = 'Release notes · v2.4',
    this.subtitle =
        'Small, careful improvements every Friday, to the tools your team opens every morning.',
    this.action = "Read what's new",
    this.onAction,
    this.autoPlay = true,
    this.previewTime,
  });

  final List<String> lines;
  final String badge, subtitle, action;
  final VoidCallback? onAction;

  /// Plays the 8 s film of decoding windows.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<ScrambleDecodeHeadline> createState() => ScrambleDecodeHeadlineState();
}

/// Where every letter sits: the size that fits the longest line, and each letter's slot (spaces take
/// room but have no slot). Swift's `ScrambleDecodeHeadlineLayout`.
class _Layout {
  _Layout(List<String> lines, this.size, this.insets) {
    const tracking = -.03;
    var widest = 1.0;
    for (final line in lines) {
      var w = 0.0;
      for (var i = 0; i < line.length; i++) {
        w += _F.advance(line[i]);
      }
      widest = math.max(widest, w + tracking * math.max(0, line.length - 1));
    }
    fontSize = math.min(76, (size.width - 48) / widest);
    final lineHeight = fontSize;
    centerY = size.height * .43;
    top = centerY - lineHeight * lines.length / 2;
    bottom = top + lineHeight * lines.length;
    final chars = <String>[], xs = <double>[], ys = <double>[], ws = <double>[];
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      var x = 24.0;
      final y = top + lineHeight * (li + .5);
      for (var i = 0; i < line.length; i++) {
        final w = _F.advance(line[i]) * fontSize;
        if (line[i] != ' ') {
          chars.add(line[i]);
          xs.add(x + w / 2);
          ys.add(y);
          ws.add(w);
        }
        x += w + tracking * fontSize;
      }
    }
    this.chars = chars;
    cx = Float64List.fromList(xs);
    cy = Float64List.fromList(ys);
    widths = Float64List.fromList(ws);
    action = Rect.fromLTWH(
      24,
      size.height - math.max(insets.bottom, 20) - 16 - 56,
      size.width - 48,
      56,
    );
  }

  final Size size;
  final EdgeInsets insets;
  late final double fontSize, top, bottom, centerY;
  late final List<String> chars;
  late final Float64List cx, cy, widths;
  late final Rect action;
}

class ScrambleDecodeHeadlineState extends State<ScrambleDecodeHeadline>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  _Layout? _layout;

  /// Loop time while the film runs (Swift's `autoStart`).
  double loopTime = 0;
  bool autoRunning = false;
  double? _tapAt;
  final _touched = <int, double>{};
  Offset? _finger;
  Offset _downAt = Offset.zero;
  bool dragging = false, _moved = false;
  double? _resumeAt;

  /// Each letter's state this frame, and the share that is scrambled.
  final states = <ScrambleDecodeHeadlineLetter>[];
  double activity = 0;

  @override
  bool get moving => widget.previewTime == null && !reducedMotion;

  @override
  void didChangeDependencies() {
    // Swift's onAppear: the film starts with the block.
    if (!dragging && _tapAt == null && _touched.isEmpty)
      autoRunning = widget.autoPlay;
    super.didChangeDependencies();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ScrambleDecodeHeadline oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void onTick(double now, double dt) {
    if (autoRunning) {
      loopTime = (loopTime + dt) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      _tapAt = null;
      _touched.clear();
      autoRunning = true;
      loopTime = 0;
    }
    _repaint.value++;
  }

  /// Fills [states] and [activity] for this frame (Swift's `letter(_:slot:at:)`).
  void _frame(_Layout layout) {
    final n = layout.chars.length;
    while (states.length < n) {
      states.add(ScrambleDecodeHeadlineLetter());
    }
    var scrambled = 0;
    for (var k = 0; k < n; k++) {
      _state(k, layout, states[k]);
      if (states[k].scrambled) scrambled++;
    }
    activity = scrambled / math.max(1, n);
  }

  void _state(int k, _Layout layout, ScrambleDecodeHeadlineLetter out) {
    final preview = widget.previewTime;
    if (preview != null) {
      if (!widget.autoPlay) {
        out
          ..scrambled = false
          ..settledAgo = double.infinity;
        return;
      }
      final e = preview % _M.loop;
      return _M.state(k, _M.windows, e, (e / _M.flicker).floor(), out);
    }
    if (reducedMotion) {
      out
        ..scrambled = false
        ..settledAgo = double.infinity;
      return;
    }
    if (autoRunning)
      return _M.state(
        k,
        _M.windows,
        loopTime,
        (loopTime / _M.flicker).floor(),
        out,
      );
    final step = (now / _M.flicker).floor();
    out
      ..step = step
      ..scrambled = false
      ..settledAgo = double.infinity;
    final tap = _tapAt;
    if (tap != null) {
      _M.state(k, const [_M.tapWindow], now - tap, step, out);
      if (out.scrambled) return;
    }
    final finger = _finger;
    if (finger != null &&
        dragging &&
        _moved &&
        (Offset(layout.cx[k], layout.cy[k]) - finger).distance <
            _M.scrubRadius) {
      out
        ..scrambled = true
        ..settledAgo = 0;
      return;
    }
    final t = _touched[k];
    if (t != null) {
      final ago = now - t - _M.scrubLinger;
      if (ago < 0) {
        out
          ..scrambled = true
          ..settledAgo = 0;
        return;
      }
      out.settledAgo = math.min(out.settledAgo, ago);
    }
  }

  void _down(PointerDownEvent e) {
    final layout = _layout;
    if (layout == null || widget.previewTime != null || reducedMotion) return;
    if (layout.action.contains(e.localPosition)) return;
    dragging = true;
    _moved = false;
    _downAt = e.localPosition;
    _resumeAt = null;
    autoRunning = false;
    _finger = e.localPosition;
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    final layout = _layout;
    if (!dragging || layout == null) return;
    if (!_moved && (e.localPosition - _downAt).distance > 6) {
      _moved = true;
      HapticFeedback.lightImpact();
    }
    _finger = e.localPosition;
    if (_moved) {
      for (var k = 0; k < layout.chars.length; k++) {
        if ((Offset(layout.cx[k], layout.cy[k]) - e.localPosition).distance <
            _M.scrubRadius)
          _touched[k] = now;
      }
    }
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (!dragging) return;
    dragging = false;
    if (!_moved && e is PointerUpEvent) {
      _tapAt = now;
      HapticFeedback.mediumImpact();
    }
    _finger = null;
    if (widget.autoPlay && !reducedMotion) _resumeAt = now + _M.userHold;
    _repaint.value++;
  }

  /// Letters scrambled this frame (for tests).
  int get scrambledCount => states.where((s) => s.scrambled).length;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(_background),
      child: LayoutBuilder(
        builder: (context, box) {
          final layout = _layout = _Layout(widget.lines, box.biggest, insets);
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: CustomPaint(
                    painter: _HeadlinePainter(this, layout, _repaint),
                    size: Size.infinite,
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _ChromePainter(widget, layout)),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: Rect.fromLTRB(
                  24,
                  layout.top,
                  layout.size.width - 24,
                  layout.bottom,
                ),
                child: IgnorePointer(
                  child: Semantics(
                    header: true,
                    label: widget.lines.join(' '),
                    hint: 'Tap to decode it again, or drag over the letters',
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: layout.action,
                child: Semantics(
                  button: true,
                  label: widget.action,
                  onTap: widget.onAction,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onAction?.call();
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

TextStyle _face(double size, Color color) => TextStyle(
  fontFamily: _F.family,
  fontSize: size,
  color: color,
  fontFeatures: const [ui.FontFeature.disable('kern')],
);

class _HeadlinePainter extends CustomPainter {
  _HeadlinePainter(this.state, this.layout, Listenable repaint)
    : super(repaint: repaint);
  final ScrambleDecodeHeadlineState state;
  final _Layout layout;

  static final _glow = Paint();
  static final _glows = <int, ui.Gradient>{};
  static Size _glowSize = Size.zero;
  static double _glowY = 0;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    state._frame(l);
    // The glow behind the headline breathes with how much of it is scrambled.
    final a = .10 + .22 * state.activity;
    if (size != _glowSize || l.centerY != _glowY) {
      _glows.clear();
      _glowSize = size;
      _glowY = l.centerY;
    }
    final level = (a * 100).round();
    _glow.shader = _glows[level] ??= ui.Gradient.radial(
      Offset(size.width * .3, l.centerY),
      size.width * .95,
      [rgb(_violet, level / 100), rgb(_violet, 0)],
    );
    canvas.drawRect(Offset.zero & size, _glow);

    final fs = l.fontSize;
    for (var k = 0; k < l.chars.length; k++) {
      final s = state.states[k];
      final c = Offset(l.cx[k], l.cy[k]);
      if (s.scrambled) {
        final g = _M.glyph(k, s.step);
        // A glyph much wider than its slot shrinks towards 1.5 slot widths (to 72 % at most).
        final advance = _F.advance(g) * fs;
        final fit = math.max(
          .72,
          math.min(1.0, l.widths[k] * 1.5 / math.max(1, advance)),
        );
        final p = textPainter(g, _face(fs, rgb(_violet)));
        canvas
          ..save()
          ..translate(c.dx, c.dy)
          ..scale(fit, fit);
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
        canvas.restore();
      } else {
        final cool = math.min(1.0, s.settledAgo / _M.cool);
        final color = cool >= 1
            ? rgb(_ink)
            : Color.lerp(rgb(_violet), rgb(_ink), (cool * 20).round() / 20)!;
        final p = textPainter(l.chars[k], _face(fs, color));
        p.paint(canvas, c - Offset(p.width / 2, p.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(_HeadlinePainter old) =>
      old.layout != layout || old.state != state;
}

/// Badge, subtitle and the action button: they never move.
class _ChromePainter extends CustomPainter {
  _ChromePainter(this.widget, this.layout);
  final ScrambleDecodeHeadline widget;
  final _Layout layout;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final fill = Paint();

    // The badge above the headline.
    final badge = textPainter(widget.badge, _face(13, rgb(_ink, .75)));
    final badgeRect = Rect.fromLTWH(
      24,
      l.top - 28 - 24,
      12 + 6 + 8 + badge.width + 12,
      28,
    );
    final pill = RRect.fromRectAndRadius(badgeRect, const Radius.circular(14));
    canvas
      ..drawRRect(pill, fill..color = rgb(_ink, .06))
      ..drawRRect(
        pill.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rgb(_ink, .10),
      )
      ..drawCircle(
        Offset(badgeRect.left + 15, badgeRect.center.dy),
        3,
        fill..color = rgb(_violet),
      );
    badge.paint(
      canvas,
      Offset(badgeRect.left + 26, badgeRect.center.dy - badge.height / 2),
    );

    // The subtitle, lines 4 pt apart.
    final natural = textPainter('A', _face(17, rgb(_ink))).height;
    final sub = textPainter(
      widget.subtitle,
      _face(17, rgb(_ink, .55)).copyWith(
        height: (natural + 4) / 17,
        leadingDistribution: TextLeadingDistribution.even,
      ),
      width: math.min(size.width - 48, 320),
    );
    sub.paint(canvas, Offset(24, l.bottom + 24 - 2));

    // The action: a white capsule with the label and an arrow.
    final r = l.action;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(28)),
      fill..color = rgb(_ink),
    );
    final label = textPainter(widget.action, _face(17, rgb(_background)));
    const arrowW = 14.0;
    final x = r.center.dx - (label.width + 10 + arrowW) / 2;
    label.paint(canvas, Offset(x, r.center.dy - label.height / 2));
    // SF Symbol arrow.right at 15 pt semibold, drawn as strokes.
    final ax = x + label.width + 10, ay = r.center.dy;
    final arrow = Path()
      ..moveTo(ax + 1, ay)
      ..lineTo(ax + arrowW - 1, ay)
      ..moveTo(ax + arrowW - 6.5, ay - 5.5)
      ..lineTo(ax + arrowW - 1, ay)
      ..lineTo(ax + arrowW - 6.5, ay + 5.5);
    canvas.drawPath(
      arrow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(_background),
    );
  }

  @override
  bool shouldRepaint(_ChromePainter old) =>
      old.layout.size != layout.size ||
      old.layout.insets != layout.insets ||
      old.widget != widget;
}
