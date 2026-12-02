import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = RopeTextTrailMotion;

const _paper = 0xF2EFE8;
const _ink = 0x1A1814;
const _accent = 0xFF4D1F;
const _monoFamily = '.AppleSystemUIFontMonospaced';
const _monoFallback = ['SF Mono', 'Menlo', 'Courier'];

/// A sentence that behaves like a rope of letters on grained paper. Its head (an orange dot just
/// ahead of the closing dash) draws a path and every letter sits on it, turned to the tangent, the
/// path threading the middle of the lowercase letters. The loop rests, sways once, draws two loops
/// across the page and comes back to the resting S-curve. A drag grabs the head (it glides onto the
/// finger); on release every letter springs back to its place, head first, and 2 s later the loop
/// starts again.
class RopeTextTrail extends StatefulWidget {
  const RopeTextTrail({
    super.key,
    this.text = 'words follow you wherever you go —',
    this.accent = 'you',
    this.label = 'A LINE OF THOUGHT',
    this.issue = 'No. 07',
    this.hint = 'Drag to write in the air',
    this.autoPlay = true,
    this.previewTime,
  });

  final String text, accent, label, issue, hint;

  /// Plays the 10 s film; off, the resting rope sways once every 3.8 s.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<RopeTextTrail> createState() => RopeTextTrailState();
}

/// What a drag needs between frames: the line the head has drawn and the release snapshot.
class _Touch {
  _Touch(int n) : relaxFrom = RopeTextTrailRope(n);

  bool touching = false;
  final trail = RopePolyline(256);
  double fingerX = 0, fingerY = 0, grabX = 0, grabY = 0;
  double grabTime = 0, lastTime = 0, speed = 0;
  double? relaxStart;
  final RopeTextTrailRope relaxFrom;
  double restSince = 0, fadeStart = -1e9;

  void grab(RopeTextTrailRope rope, double fx, double fy, double now) {
    touching = true;
    relaxStart = null;
    // The line so far: behind the tail along its direction, through the letters, to the head.
    trail.clear();
    final back = rope.angle[0] + math.pi;
    for (var k = 300.0; k > 0; k -= 20) {
      trail.add(rope.x[0] + math.cos(back) * k, rope.y[0] + math.sin(back) * k);
    }
    for (var i = 0; i < rope.x.length; i++) {
      trail.add(rope.x[i], rope.y[i]);
    }
    trail.add(rope.headX, rope.headY);
    fingerX = fx;
    fingerY = fy;
    grabX = fx - rope.headX;
    grabY = fy - rope.headY;
    grabTime = lastTime = now;
    speed = 0;
  }

  /// The rope while a finger holds it; the head glides onto the finger and the line grows behind it.
  void touchRope(
    RopeTextTrailLayout layout,
    double now,
    RopeTextTrailRope out,
  ) {
    if (trail.n == 0) return layout.restRope(0, out);
    final k = math.exp(-math.max(0, now - grabTime) / _M.follow);
    final hx = fingerX - grabX * k, hy = fingerY - grabY * k;
    final lx = trail.xs[trail.n - 1], ly = trail.ys[trail.n - 1];
    final dist = math.sqrt((hx - lx) * (hx - lx) + (hy - ly) * (hy - ly));
    final dt = now - lastTime;
    if (dt > 0) {
      speed += (dist / dt - speed) * math.min(1, dt / .12);
      lastTime = now;
    }
    if (dist > .75) trail.add(hx, hy);
    // Keep only what the rope can reach.
    final keep = layout.textLength * 1.3 + 400;
    if (trail.length > keep * 1.5) {
      var drop = 0;
      while (drop < trail.n - 2 && trail.length - trail.ls[drop] > keep) {
        drop++;
      }
      trail.dropFirst(drop);
    }
    layout.ropeOn(trail, trail.length, math.min(1, speed / 700), out);
  }

  void release(RopeTextTrailRope rope, double now) {
    touching = false;
    relaxFrom.copyFrom(rope);
    relaxStart = now;
    restSince = now + _M.relaxSpan;
    fadeStart = now;
  }

  /// The rope springing back from the release snapshot to [rest], the head first.
  void relaxRope(
    RopeTextTrailRope rest,
    double elapsed,
    RopeTextTrailRope out,
  ) {
    final f = relaxFrom;
    final count = rest.x.length;
    final n = math.max(count - 1, 1);
    for (var i = 0; i < count; i++) {
      final p = _M.spring((elapsed - .3 * (1 - i / n)) / .9);
      var da = rest.angle[i] - f.angle[i];
      da = math.atan2(math.sin(da), math.cos(da));
      final q = math.min(1.0, p);
      out.x[i] = f.x[i] + (rest.x[i] - f.x[i]) * p;
      out.y[i] = f.y[i] + (rest.y[i] - f.y[i]) * p;
      out.angle[i] = f.angle[i] + da * p;
      out.scale[i] = f.scale[i] + (1 - f.scale[i]) * q;
      out.opacity[i] = f.opacity[i] + (1 - f.opacity[i]) * q;
    }
    final ph = _M.spring(elapsed / .9);
    out.headX = f.headX + (rest.headX - f.headX) * ph;
    out.headY = f.headY + (rest.headY - f.headY) * ph;
  }

  /// Under reduced motion the rope fades back onto the curve after a release.
  double fadeIn(double now, bool reduced) {
    if (!reduced || touching) return 1;
    final t = now - fadeStart;
    return t < .35 ? math.max(0, t / .35) : 1;
  }
}

class RopeTextTrailState extends State<RopeTextTrail>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  RopeTextTrailLayout? _layout;
  Size _layoutSize = Size.zero;
  late List<String> _chars;
  late List<bool> _mask;
  late RopeTextTrailRope rope, _rest;
  late _Touch _touch;

  /// Loop time while the film runs ([autoRunning]); Swift's `autoStart`.
  double loopTime = 0;
  bool autoRunning = false;
  bool dragging = false;
  double? _resumeAt;
  double _fadeUntil = -1;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_layout == null || !reducedMotion || dragging || now < _fadeUntil);

  @override
  void initState() {
    super.initState();
    _setText();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _setText() {
    _chars = widget.text.characters.toList();
    _mask = List.filled(_chars.length, false);
    final at = widget.text.indexOf(widget.accent);
    if (at >= 0) {
      final from = widget.text.substring(0, at).characters.length;
      for (var i = from; i < from + widget.accent.characters.length; i++) {
        _mask[i] = true;
      }
    }
    rope = RopeTextTrailRope(_chars.length);
    _rest = RopeTextTrailRope(_chars.length);
    _touch = _Touch(_chars.length);
    _layout = null;
  }

  void _fontsChanged() {
    _layout = null;
    _repaint.value++;
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    // Swift's onAppear: the film starts with the block.
    if (!dragging && _touch.relaxStart == null) autoRunning = widget.autoPlay;
    super.didChangeDependencies();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RopeTextTrail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.accent != widget.accent)
      _setText();
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void onTick(double now, double dt) {
    if (autoRunning && !reducedMotion) {
      loopTime = (loopTime + dt) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      _touch.relaxStart = null;
      autoRunning = true;
      loopTime = 0;
    }
    _repaint.value++;
  }

  /// The sentence measured in its two faces (glyph advances, no kerning) for [size].
  RopeTextTrailLayout _layoutFor(Size size) {
    final current = _layout;
    if (current != null && size == _layoutSize) return current;
    final advances = Float64List(_chars.length);
    for (var i = 0; i < _chars.length; i++) {
      final painter = TextPainter(
        text: TextSpan(text: _chars[i], style: _glyphStyle(_mask[i], 1)),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      advances[i] = painter.width;
      painter.dispose();
    }
    _layoutSize = size;
    final layout = RopeTextTrailLayout(
      chars: _chars,
      accentMask: _mask,
      advances: advances,
      width: size.width,
      height: size.height,
    );
    _layout = layout;
    SchedulerBinding.instance.addPostFrameCallback((_) => wake());
    return layout;
  }

  static TextStyle _glyphStyle(bool accent, double opacity) => TextStyle(
    fontFamily: accent ? _M.italicFamily : _M.regularFamily,
    fontSize: _M.fontSize,
    color: rgb(accent ? _accent : _ink, opacity),
    fontFeatures: const [
      ui.FontFeature.disable('kern'),
      ui.FontFeature.disable('liga'),
    ],
  );

  /// Fills [rope] for this frame (Swift's `placements`).
  void _place(RopeTextTrailLayout layout) {
    final preview = widget.previewTime;
    if (preview != null) {
      if (widget.autoPlay) {
        layout.autoRope(preview % _M.loop, rope);
      } else {
        layout.restRope(_M.sway((preview / _M.idleSway).remainder(1)), rope);
      }
      return;
    }
    if (dragging || _touch.touching) return _touch.touchRope(layout, now, rope);
    final relax = _touch.relaxStart;
    if (relax != null) {
      layout.restRope(0, _rest);
      if (reducedMotion) return rope.copyFrom(_rest);
      final elapsed = now - relax;
      if (elapsed < _M.relaxSpan) return _touch.relaxRope(_rest, elapsed, rope);
    }
    if (autoRunning && !reducedMotion) return layout.autoRope(loopTime, rope);
    if (!widget.autoPlay && !reducedMotion) {
      // Without the loop the resting rope keeps swaying, one sway every 3.8 s.
      return layout.restRope(
        _M.sway(((now - _touch.restSince) / _M.idleSway).remainder(1)),
        rope,
      );
    }
    layout.restRope(0, rope);
  }

  void _down(PointerDownEvent e) {
    final layout = _layout;
    if (layout == null || widget.previewTime != null || dragging) return;
    _resumeAt = null;
    _place(layout);
    autoRunning = false;
    _touch.grab(rope, e.localPosition.dx, e.localPosition.dy, now);
    dragging = true;
    HapticFeedback.lightImpact();
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!dragging) return;
    _touch
      ..fingerX = e.localPosition.dx
      ..fingerY = e.localPosition.dy;
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    final layout = _layout;
    if (!dragging || layout == null) return;
    _touch.touchRope(layout, now, rope);
    _touch.release(rope, now);
    dragging = false;
    HapticFeedback.lightImpact();
    if (reducedMotion) _fadeUntil = now + .4;
    if (widget.autoPlay && !reducedMotion) _resumeAt = now + 2;
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(_paper),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          _layoutFor(size);
          return Stack(
            children: [
              const Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _GrainPainter()),
                ),
              ),
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: Semantics(
                    label: widget.text,
                    hint: widget.hint,
                    child: CustomPaint(
                      painter: _RopePainter(this, _repaint),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: CustomPaint(painter: _ChromePainter(widget, insets)),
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

class _RopePainter extends CustomPainter {
  _RopePainter(this.state, Listenable repaint) : super(repaint: repaint);
  final RopeTextTrailState state;

  static final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final layout = state._layoutFor(size);
    state._place(layout);
    final fade = state._touch.fadeIn(state.now, state.reducedMotion);
    paintGroup(canvas, Offset.zero & size, fade, () => _draw(canvas, layout));
  }

  void _draw(Canvas canvas, RopeTextTrailLayout layout) {
    final rope = state.rope;
    for (var i = 0; i < layout.chars.length; i++) {
      final ch = layout.chars[i];
      if (ch == ' ') continue;
      final opacity = (rope.opacity[i].clamp(0.0, 1.0) * 50).round() / 50;
      final painter = textPainter(
        ch,
        RopeTextTrailState._glyphStyle(layout.accentMask[i], opacity),
      );
      canvas
        ..save()
        ..translate(rope.x[i], rope.y[i])
        ..rotate(rope.angle[i]);
      final s = rope.scale[i];
      if (s != 1) canvas.scale(s, s);
      canvas.translate(-layout.advances[i] / 2, layout.xHeight / 2);
      paintBaseline(canvas, painter, 0, 0);
      canvas.restore();
    }
    // The head: an orange dot with a soft halo.
    final head = Offset(rope.headX, rope.headY);
    canvas
      ..drawCircle(head, 9, _fill..color = rgb(_accent, .16))
      ..drawCircle(head, 3.5, _fill..color = rgb(_accent));
  }

  @override
  bool shouldRepaint(_RopePainter old) => old.state != state;
}

/// The header (label, issue, hairline) and the hint, which never move.
class _ChromePainter extends CustomPainter {
  _ChromePainter(this.widget, this.insets);
  final RopeTextTrail widget;
  final EdgeInsets insets;

  static TextStyle _mono(double size, double tracking) => TextStyle(
    fontFamily: _monoFamily,
    fontFamilyFallback: _monoFallback,
    fontSize: size,
    fontWeight: FontWeight.w500,
    letterSpacing: tracking,
    color: rgb(_ink, .6),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final label = textPainter(widget.label, _mono(11, 1.6));
    final issue = textPainter(widget.issue, _mono(11, 1.6));
    final top = insets.top + 16;
    label.paint(canvas, Offset(24, top));
    issue.paint(canvas, Offset(size.width - 24 - issue.width, top));
    canvas.drawRect(
      Rect.fromLTWH(24, top + label.height + 12, size.width - 48, .5),
      Paint()..color = rgb(_ink, .18),
    );

    final hint = textPainter(widget.hint, _mono(12, .4));
    final y = size.height - math.max(insets.bottom, 20) - 32;
    final x = (size.width - (6 + 10 + hint.width)) / 2;
    canvas.drawCircle(
      Offset(x + 3, y + hint.height / 2),
      3,
      Paint()..color = rgb(_accent),
    );
    hint.paint(canvas, Offset(x + 16, y));
  }

  @override
  bool shouldRepaint(_ChromePainter old) =>
      old.insets != insets ||
      old.widget.label != widget.label ||
      old.widget.issue != widget.issue ||
      old.widget.hint != widget.hint;
}

/// Fine paper grain: a fixed scatter of tiny ink dots, recorded once per size.
class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  static ui.Picture? _picture;
  static Size _size = Size.zero;

  @override
  void paint(Canvas canvas, Size size) {
    if (_picture == null || _size != size) {
      _picture?.dispose();
      _size = size;
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder);
      // Swift's 64-bit LCG; Dart's ints wrap the same way.
      var seed = 0x9E3779B9;
      double next() {
        seed = seed * 6364136223846793005 + 1442695040888963407;
        return (seed >>> 33) / (1 << 31);
      }

      final paint = Paint();
      final count = (size.width * size.height / 110).floor();
      for (var i = 0; i < count; i++) {
        final x = next() * size.width, y = next() * size.height;
        final r = .35 + next() * .55;
        final a = .04 + next() * .07;
        c.drawCircle(Offset(x, y), r, paint..color = rgb(_ink, a));
      }
      _picture = recorder.endRecording();
    }
    canvas.drawPicture(_picture!);
  }

  @override
  bool shouldRepaint(_GrainPainter old) => false;
}
