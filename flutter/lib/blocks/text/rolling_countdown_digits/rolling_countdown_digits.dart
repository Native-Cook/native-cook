import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = RollingCountdownDigitsMotion;
typedef _F = RollingCountdownDigitsFont;

const _background = 0x0B0B0C;
const _ink = 0xF5F5F2;
const _lime = 0xD4FF3F;

/// A workout interval timer on near-black: a huge "01:02" in Anton counts down, each changed digit
/// rolling in its own window (the old one out of the top, the new one up from below, stretched up
/// to 10 % mid-roll), the colon dipping on every tick and a lime bar draining with it. Dragging
/// up or down adds or takes a second per 24 pt; 2 s after the finger lifts the time rolls back to
/// 01:02 and the loop starts over.
class RollingCountdownDigits extends StatefulWidget {
  const RollingCountdownDigits({
    super.key,
    this.round = 'Round 3 of 5',
    this.session = 'Core · 20 min',
    this.title = 'PLANK HOLD',
    this.next = 'Next: Side plank',
    this.nextTime = '0:45',
    this.pause = 'Pause',
    this.skip = 'Skip',
    this.hint = 'Drag the time up or down to change it',
    this.autoPlay = true,
    this.previewTime,
  });

  final String round, session, title, next, nextTime, pause, skip, hint;

  /// Counts down and restarts by itself every [RollingCountdownDigitsMotion.loop] seconds.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<RollingCountdownDigits> createState() => RollingCountdownDigitsState();
}

/// One frame's values.
class _Frame {
  List<RollingCountdownCell> cells = [
    for (final d in _M.digits(_M.rest)) RollingCountdownCell.still(d),
  ];
  double colon = 1, value = _M.rest.toDouble(), live = 1;
}

class RollingCountdownDigitsState extends State<RollingCountdownDigits>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final _frame = _Frame();

  /// Loop time; runs whenever the loop plays (also under the finger, for the live dot).
  double loopTime = 0;

  /// True from a touch until the time is back at rest and the loop has started over.
  bool manual = false;
  int shown = _M.rest;
  final _changes = List<(RollingCountdownChange, double)?>.filled(4, null);
  int? _dragFrom;
  double _dragY = 0;
  double? _releasedAt;
  bool _rolledBack = false;

  bool get _plays =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  bool get moving => widget.previewTime == null && (_plays || manual);

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RollingCountdownDigits oldWidget) {
    super.didUpdateWidget(oldWidget);
    _compute();
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _compute();
    _repaint.value++;
  }

  @override
  void onTick(double now, double dt) {
    if (_plays) {
      loopTime = (loopTime + dt) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
    }
    final released = _releasedAt;
    if (manual && _dragFrom == null && released != null) {
      if (!_rolledBack && now - released >= _M.userHold) {
        _rolledBack = true;
        _roll(
          _M.rest,
          released + _M.userHold,
          _M.restartDuration,
          RollingCountdownCurve.easeInOut,
        );
      }
      if (now - released >= _M.userHold + _M.restartDuration + 3 * _M.stagger) {
        manual = false;
        _releasedAt = null;
        loopTime = 0;
      }
    }
    _compute();
    _repaint.value++;
  }

  void _compute() {
    final f = _frame;
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      f
        ..cells = _M.cells(t)
        ..colon = _M.colon(t)
        ..value = _M.value(t)
        ..live = widget.autoPlay ? _M.live(t) : 1;
      return;
    }
    final plays = widget.autoPlay && !reducedMotion;
    f.live = plays ? _M.live(loopTime) : 1;
    if (manual) {
      final start = _M.digits(shown);
      f.cells = [
        for (var i = 0; i < 4; i++)
          switch (_changes[i]) {
            null => RollingCountdownCell.still(start[i]),
            (final c, final at) =>
              _M.cell(i, c, now - at) ?? RollingCountdownCell.still(start[i]),
          },
      ];
      f.colon = 1;
      final last = _changes[3];
      if (last == null) {
        f.value = shown.toDouble();
      } else {
        final (c, at) = last;
        final p = _M.ease(_M.clamp((now - at) / c.duration), c.curve);
        f.value = c.from + (c.to - c.from) * p;
      }
      return;
    }
    if (!plays) {
      f
        ..cells = [
          for (final d in _M.digits(_M.rest)) RollingCountdownCell.still(d),
        ]
        ..colon = 1
        ..value = _M.rest.toDouble();
      return;
    }
    f
      ..cells = _M.cells(loopTime)
      ..colon = _M.colon(loopTime)
      ..value = _M.value(loopTime);
  }

  /// Rolls every digit window that changes from the shown value to [value].
  void _roll(
    int value,
    double at,
    double duration,
    RollingCountdownCurve curve,
  ) {
    if (value == shown) return;
    final change = RollingCountdownChange(0, shown, value, duration, curve);
    final a = _M.digits(shown), b = _M.digits(value);
    for (var i = 0; i < 4; i++) {
      if (a[i] != b[i]) _changes[i] = (change, at);
    }
    // The ones digit always carries the bar.
    _changes[3] = (change, at);
    shown = value;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || reducedMotion || _dragFrom != null)
      return;
    // Take over from the loop at the value it shows (a roll in flight lands at once).
    _compute();
    final d = [for (final c in _frame.cells) c.to];
    final start = d[0] * 600 + d[1] * 60 + d[2] * 10 + d[3];
    manual = true;
    shown = start;
    _changes.fillRange(0, 4, null);
    _dragFrom = start;
    _dragY = e.position.dy;
    _releasedAt = null;
    _rolledBack = false;
    HapticFeedback.selectionClick();
    _compute();
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    final from = _dragFrom;
    if (from == null) return;
    final steps = (-(e.position.dy - _dragY) / _M.dragStep).truncate();
    final target = math.min(599, math.max(0, from + steps));
    if (target != shown) {
      _roll(target, now, _M.stepDuration, RollingCountdownCurve.easeOut);
      HapticFeedback.selectionClick();
      _compute();
      _repaint.value++;
      wake();
    }
  }

  void _up(PointerEvent e) {
    if (_dragFrom == null) return;
    _dragFrom = null;
    _releasedAt = now;
    wake();
  }

  /// The digits shown (each window's landing digit), for tests and semantics.
  List<int> get digits => [for (final c in _frame.cells) c.to];

  String get _label {
    final d = [for (final c in _frame.cells) c.to];
    return '${d[0]}${d[1]} minutes ${d[2]}${d[3]} seconds';
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(_background),
      child: LayoutBuilder(
        builder: (context, box) {
          final layout = _Layout(box.biggest, insets);
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: Semantics(
                    label: 'Interval timer, ${widget.title}',
                    hint: widget.hint,
                    child: CustomPaint(
                      painter: _Painter(this, layout, _repaint),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: layout.digits,
                child: ValueListenableBuilder(
                  valueListenable: _repaint,
                  builder: (context, _, _) =>
                      Semantics(label: _label, child: const SizedBox.expand()),
                ),
              ),
              for (final (rect, label) in [
                (layout.pause, widget.pause),
                (layout.skip, widget.skip),
              ])
                Positioned.fromRect(
                  rect: rect,
                  child: Semantics(
                    button: true,
                    label: label,
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The screen's rects, from the size and the safe area, as Swift's VStack lays them out.
class _Layout {
  _Layout(this.size, EdgeInsets safe) {
    final w = size.width;
    final cellUnit = _F.digitAdvance / _F.unitsPerEm,
        colonUnit = _F.colonAdvance / _F.unitsPerEm;
    // The size at which "00:00" spans the width less 48, at most 180.
    typeSize = math.min(
      180.0,
      (100 * (w - 48) / (100 * (4 * cellUnit + colonUnit))).floorToDouble(),
    );
    cell = cellUnit * typeSize;
    colon = colonUnit * typeSize;
    final pad = .04 * typeSize;
    top = -_F.zeroInkTop / _F.unitsPerEm * typeSize - pad;
    height =
        (_F.zeroInkTop - _F.zeroInkBottom) / _F.unitsPerEm * typeSize + 2 * pad;
    typeWidth = 4 * cell + colon;

    header = textPainter(
      'Ag',
      typeStyle(15, rgb(_ink), weight: FontWeight.w600),
    ).height;
    final titleH = textPainter(
      'A',
      typeStyle(13, rgb(_lime), weight: FontWeight.w700),
    ).height;
    final nextH = textPainter(
      'A',
      typeStyle(15, rgb(_ink), weight: FontWeight.w500),
    ).height;
    final hintH = textPainter(
      'A',
      typeStyle(13, rgb(_ink), weight: FontWeight.w500),
    ).height;

    headerTop = safe.top + 14;
    final fixed =
        titleH +
        20 +
        height +
        28 +
        4 +
        12 +
        nextH +
        56 +
        16 +
        hintH +
        12 +
        safe.bottom;
    final spacer = math.max(
      24.0,
      (size.height - headerTop - header - fixed) / 2,
    );
    titleTop = headerTop + header + spacer;
    digits = Rect.fromLTWH(0, titleTop + titleH + 20, w, height);
    final left = (w - typeWidth) / 2;
    bar = Rect.fromLTWH(left, digits.bottom + 28, typeWidth, 4);
    nextTop = bar.bottom + 12;
    final buttonsTop = nextTop + nextH + spacer;
    final half = (w - 48 - 12) / 2;
    pause = Rect.fromLTWH(24, buttonsTop, half, 56);
    skip = Rect.fromLTWH(24 + half + 12, buttonsTop, half, 56);
    hintTop = buttonsTop + 56 + 16;
  }

  final Size size;
  late final double typeSize, cell, colon, top, height, typeWidth, header;
  late final double headerTop, titleTop, nextTop, hintTop;
  late final Rect digits, bar, pause, skip;
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.layout, Listenable repaint)
    : super(repaint: repaint);
  final RollingCountdownDigitsState state;
  final _Layout layout;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  static double _q(double a) => (a.clamp(0.0, 1.0) * 50).round() / 50;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout, w = state.widget, f = state._frame;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_background));

    // Header: the breathing dot and the round, the session on the right.
    final round = textPainter(
      w.round,
      typeStyle(15, rgb(_ink), weight: FontWeight.w600),
    );
    final midY = l.headerTop + l.header / 2;
    canvas.drawCircle(Offset(28, midY), 4, _fill..color = rgb(_lime, f.live));
    round.paint(canvas, Offset(40, midY - round.height / 2));
    final session = textPainter(
      w.session,
      typeStyle(15, rgb(_ink, .5), weight: FontWeight.w600),
    );
    session.paint(
      canvas,
      Offset(size.width - 24 - session.width, midY - session.height / 2),
    );

    final title = textPainter(
      w.title,
      typeStyle(13, rgb(_lime), weight: FontWeight.w700, kerning: 2.4),
    );
    title.paint(canvas, Offset((size.width - title.width) / 2, l.titleTop));

    _digits(canvas, f);

    // The bar drains with the ones digit's roll.
    final bar = l.bar;
    _fill.color = rgb(_ink, .14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(2)),
      _fill,
    );
    final fillW = bar.width * _M.clamp(f.value / _M.total);
    _fill.color = rgb(_lime);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(bar.left, bar.top, fillW, 4),
        Radius.circular(math.min(2, fillW / 2)),
      ),
      _fill,
    );
    final next = textPainter(
      w.next,
      typeStyle(15, rgb(_ink, .55), weight: FontWeight.w500),
    );
    next.paint(canvas, Offset(bar.left, l.nextTop));
    final nextTime = textPainter(
      w.nextTime,
      typeStyle(15, rgb(_ink, .55), weight: FontWeight.w500, tabular: true),
    );
    nextTime.paint(canvas, Offset(bar.right - nextTime.width, l.nextTop));

    // Pause (filled) and Skip (outlined) capsules.
    canvas.drawRRect(
      RRect.fromRectAndRadius(l.pause, const Radius.circular(28)),
      _fill..color = rgb(_ink),
    );
    final pause = textPainter(
      w.pause,
      typeStyle(17, rgb(_background), weight: FontWeight.w600),
    );
    pause.paint(
      canvas,
      l.pause.center - Offset(pause.width / 2, pause.height / 2),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        l.skip.deflate(.75),
        const Radius.circular(27.25),
      ),
      _stroke..color = rgb(_ink, .25),
    );
    final skip = textPainter(
      w.skip,
      typeStyle(17, rgb(_ink), weight: FontWeight.w600),
    );
    skip.paint(canvas, l.skip.center - Offset(skip.width / 2, skip.height / 2));

    final hint = textPainter(
      w.hint,
      typeStyle(13, rgb(_ink, .4), weight: FontWeight.w500),
    );
    hint.paint(canvas, Offset((size.width - hint.width) / 2, l.hintTop));
  }

  void _digits(Canvas canvas, _Frame f) {
    final l = layout;
    final left = (l.digits.width - l.typeWidth) / 2;
    final baseline = -l.top;
    canvas
      ..save()
      ..translate(0, l.digits.top);
    for (var i = 0; i < 4; i++) {
      final cell = f.cells[i];
      final x = left + i * l.cell + (i >= 2 ? l.colon : 0);
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(x, 0, l.cell, l.height));
      final p = cell.progress;
      // The old digit leaves upwards (downwards when the value grows); the new one follows a little
      // more than a window behind, so the stretched digits never overlap.
      final travel = _M.travel * l.height;
      final dir = cell.up ? 1.0 : -1.0;
      if (p < 1)
        _digit(
          canvas,
          cell.from,
          x,
          baseline + dir * p * travel,
          p,
          1 - .5 * p,
        );
      _digit(
        canvas,
        cell.to,
        x,
        baseline - dir * (1 - p) * travel,
        p,
        .5 + .5 * p,
      );
      canvas.restore();
    }
    final colon = textPainter(
      ':',
      typeStyle(l.typeSize, rgb(_ink, _q(f.colon)), family: _F.family),
    );
    paintBaseline(canvas, colon, left + 2 * l.cell, baseline);
    canvas.restore();
  }

  /// A digit centred in its window, stretched vertically by up to 10 % mid-roll.
  void _digit(
    Canvas canvas,
    int digit,
    double x,
    double baseline,
    double p,
    double opacity,
  ) {
    final l = layout;
    final s = 1 + _M.stretch * math.sin(math.pi * p);
    final middle = baseline + l.top + l.height / 2;
    final painter = textPainter(
      '$digit',
      typeStyle(l.typeSize, rgb(_ink, _q(opacity)), family: _F.family),
    );
    canvas
      ..save()
      ..translate(x + (l.cell - _F.advance(digit) * l.typeSize) / 2, middle)
      ..scale(1, s)
      ..translate(0, baseline - middle);
    paintBaseline(canvas, painter, 0, 0);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.layout != layout || old.state != state;
}
