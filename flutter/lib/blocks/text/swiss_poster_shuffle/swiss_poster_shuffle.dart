import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = SwissPosterShuffleMotion;

/// A Swiss seminar poster: two columns of panels with huge turned words slide past each other in
/// four 2 s steps (8 s loop), the right column 80 ms behind, over a ticket for the event. Dragging
/// the poster moves both strips one step per panel height; on release they snap for 0.35 s, hold
/// for 2 s and the loop resumes from that step. Reduced motion holds the initial grid.
class SwissPosterShuffle extends StatefulWidget {
  const SwissPosterShuffle({
    super.key,
    this.title = 'Typo Week 2026 · Seminar',
    this.when = 'Monday, 13:30–16:30 · Room H4.07',
    this.action = 'Save ticket',
    this.autoPlay = true,
    this.previewTime,
  });

  final String title, when, action;
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [SwissPosterShuffleMotion.loop]).
  final double? previewTime;

  @override
  State<SwissPosterShuffle> createState() => SwissPosterShuffleState();
}

class SwissPosterShuffleLayout {
  SwissPosterShuffleLayout(Size size, EdgeInsets safe)
    : posterTop = safe.top + 8,
      width = size.width,
      height = size.height,
      bottom = safe.bottom {
    posterHeight = (size.height * .68 - posterTop).roundToDouble();
    panelHeight = posterHeight / 2;
    columnWidth = size.width / 2;
  }

  final double posterTop, width, height, bottom;
  late final double posterHeight, panelHeight, columnWidth;
  late final Rect poster = Rect.fromLTWH(0, posterTop, width, posterHeight);
  late final Rect ticket = Rect.fromLTWH(
    24,
    height - bottom - 16 - 128,
    width - 48,
    128,
  );
  late final Rect button = Rect.fromLTWH(
    ticket.left,
    ticket.top + 74,
    ticket.width,
    54,
  );
}

class SwissPosterShuffleState extends State<SwissPosterShuffle>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  SwissPosterShuffleLayout? layout;
  SwissPosterStrips? _strips;

  bool dragging = false;
  bool _activated = false;
  double _grabbed = 0, _dragged = 0, _lastStep = 0;
  Offset _downAt = Offset.zero;
  double? _releasedAt;
  double _releasedFrom = 0, snapTo = 0;

  bool get _previewing => widget.previewTime != null;

  /// The two strips' steps (left, right) now.
  (double, double) get steps {
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      return (_M.step(t), _M.step(t - _M.lag));
    }
    if (reducedMotion) return (0, 0);
    if (dragging) return (_dragged, _dragged);
    final release = _releasedAt;
    if (release != null) {
      final since = (now - release).clamp(0.0, double.infinity);
      if (since < _M.snap) {
        final s =
            _releasedFrom + (snapTo - _releasedFrom) * _M.ease(since / _M.snap);
        return (s, s);
      }
      if (since <= _M.snap + _M.hold || !widget.autoPlay)
        return (snapTo, snapTo);
      final t = _M.wrap(snapTo) * 2 + since - _M.snap - _M.hold;
      return (_M.step(t), _M.step(t - _M.lag));
    }
    if (!widget.autoPlay) return (0, 0);
    return (_M.step(now), _M.step(now - _M.lag));
  }

  @override
  bool get moving {
    if (_previewing || reducedMotion) return false;
    if (widget.autoPlay || dragging) return true;
    final release = _releasedAt;
    return release != null && now - release < _M.snap;
  }

  @override
  void onTick(double now, double dt) => _repaint.value++;

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) _finishDrag();
    _repaint.value++;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _strips?.dispose();
    _strips = null;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SwissPosterShuffle oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _strips?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  SwissPosterStrips strips(SwissPosterShuffleLayout l) {
    final s = _strips;
    if (s != null && s.width == l.columnWidth && s.height == l.panelHeight)
      return s;
    s?.dispose();
    return _strips = SwissPosterStrips.make(l.columnWidth, l.panelHeight);
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null ||
        reducedMotion ||
        _previewing ||
        dragging ||
        !l.poster.contains(e.localPosition))
      return;
    _grabbed = steps.$1;
    _dragged = _grabbed;
    _lastStep = (_grabbed + .5).floorToDouble();
    _downAt = e.localPosition;
    dragging = true;
    _activated = false;
    _releasedAt = null;
    wake();
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (!dragging || l == null) return;
    final d = e.localPosition - _downAt;
    if (!_activated) {
      if (d.distance < _M.activation) return;
      _activated = true;
    }
    _dragged = _grabbed - d.dy / l.panelHeight;
    final nearest = (_dragged + .5).floorToDouble();
    if (nearest != _lastStep) {
      _lastStep = nearest;
      HapticFeedback.selectionClick();
    }
  }

  void _finishDrag() {
    if (!dragging) return;
    _releasedFrom = _dragged;
    snapTo = (_dragged + .5).floorToDouble();
    _releasedAt = now;
    dragging = false;
    _activated = false;
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0xEFEDE6),
      child: LayoutBuilder(
        builder: (context, box) {
          final l = layout = SwissPosterShuffleLayout(box.biggest, safe);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: (_) => _finishDrag(),
            onPointerCancel: (_) => _finishDrag(),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _Painter(this, _repaint)),
                ),
                Positioned.fromRect(
                  rect: l.poster,
                  child: Semantics(
                    container: true,
                    label: 'Typo Week poster. Drag to rearrange.',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: Rect.fromLTWH(
                    l.ticket.left,
                    l.ticket.top,
                    l.ticket.width,
                    30,
                  ),
                  child: Semantics(
                    container: true,
                    label: widget.title,
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: Rect.fromLTWH(
                    l.ticket.left,
                    l.ticket.top + 36,
                    l.ticket.width,
                    20,
                  ),
                  child: Semantics(
                    container: true,
                    label: widget.when,
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: l.button,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: widget.action,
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
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);
  final SwissPosterShuffleState state;

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    final strips = state.strips(l);
    final (left, right) = state.steps;
    final ph = l.panelHeight;

    canvas
      ..save()
      ..clipRect(l.poster)
      ..drawRect(l.poster, Paint()..color = rgb(0x0B0B0B))
      ..translate(0, l.posterTop);
    void column(List<ui.Picture> pictures, double x, double offset) {
      for (var i = 0; i < pictures.length; i++) {
        final y = i * ph + offset;
        if (y >= l.posterHeight || y + ph <= 0) continue;
        canvas
          ..save()
          ..translate(x, y)
          ..drawPicture(pictures[i])
          ..restore();
      }
    }

    column(strips.left, 0, -_M.wrap(left) * ph);
    column(strips.right, l.columnWidth, -(4 - _M.wrap(right)) * ph);
    canvas.restore();

    final w = state.widget;
    final t = l.ticket;
    final title = textPainter(
      w.title,
      swissStyle(
        24,
        rgb(0x0B0B0B),
        medium: true,
        lineHeight: 30,
        tracking: -.4,
      ),
      maxLines: 1,
    );
    title.paint(canvas, t.topLeft);
    final when = textPainter(
      w.when,
      swissStyle(15, rgb(0x6B6A66), medium: false, lineHeight: 20),
      maxLines: 1,
    );
    when.paint(canvas, t.topLeft.translate(0, 36));
    canvas.drawRRect(
      RRect.fromRectAndRadius(l.button, const Radius.circular(4)),
      Paint()..color = rgb(0x0B0B0B),
    );
    final action = textPainter(
      w.action,
      swissStyle(17, rgb(0xFFFFFF), medium: true),
      width: l.button.width,
      align: TextAlign.center,
      maxLines: 1,
    );
    action.paint(
      canvas,
      Offset(
        l.button.left,
        l.button.top + (l.button.height - action.height) / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
