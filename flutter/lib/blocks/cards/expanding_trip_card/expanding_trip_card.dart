import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'face.dart';
import 'motion.dart';
import 'trips.dart';

export 'trips.dart';

typedef _M = ExpandingTripCardMotion;

/// A white panel with a row of tall photo cards that snaps card by card; a notch in the line under
/// the row and the arrival details follow the current card. Tapping that card grows it until the
/// photo fills the panel: its title moves to the top left, the rest fades out and a row of white
/// day cards springs up from the bottom. The close button brings everything back.
class ExpandingTripCard extends StatefulWidget {
  const ExpandingTripCard({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.trips = expandingTripCardTrips,
    this.heading = 'TRIPS',
    this.activitiesLabel = 'ACTIVITIES',
    this.tabLabel = 'Trips',
    this.onSelect,
    this.onOpen,
    this.onClose,
    this.onSearch,
  });

  /// Plays the interaction by itself: next trip, back, open, close (8 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [ExpandingTripCardMotion.loop]).
  final double? previewTime;
  final List<ExpandingTripCardTrip> trips;
  final String heading, activitiesLabel, tabLabel;
  final ValueChanged<int>? onSelect, onOpen, onClose;
  final VoidCallback? onSearch;

  @override
  State<ExpandingTripCard> createState() => ExpandingTripCardState();
}

class ExpandingTripCardState extends State<ExpandingTripCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _ExpandingTripCardPainter(this, _repaint);

  /// The live values; the untouched loop replays its film into [_film] instead.
  final live = EtcState();
  final _film = EtcState();
  bool _touched = false;
  double _filmStart = 0;
  double? _resumeAt;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _inRow = false;
  double? _dragFrom;
  VelocityTracker? _velocity;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.trips.length > 1;

  @override
  void initState() {
    super.initState();
    if (!ExpandingTripCardPhotos.ready) {
      ExpandingTripCardPhotos.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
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
  void didUpdateWidget(ExpandingTripCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touched = false;
    _resumeAt = null;
    live.reset();
    _filmStart = now;
    _repaint.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (_auto && !_touched) return true;
    return _resumeAt != null || !live.settled(now);
  }

  @override
  void onTick(double now, double dt) {
    final resume = _resumeAt;
    if (resume != null && now >= resume && _dragFrom == null) {
      // After a touch the loop waits, returns to the first card and starts over.
      _resumeAt = null;
      if (live.isOpen) live.close(resume);
      live.slide(0, resume);
      _filmStart = resume + _M.settle;
    }
    if (_touched && _resumeAt == null && _auto && now >= _filmStart)
      _touched = false;
    _repaint.value++;
  }

  /// The values on screen now.
  EtcState get shown {
    final preview = widget.previewTime;
    if (preview != null) {
      var t = preview % _M.loop;
      if (t < 0) t += _M.loop;
      _film.replay(t);
      return _film;
    }
    if (_auto && !_touched) {
      var t = (now - _filmStart) % _M.loop;
      if (t < 0) t += _M.loop;
      _film.replay(t);
      return _film;
    }
    return live;
  }

  /// The current time on the clock the shown values are read at.
  double get shownTime {
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      return t < 0 ? t + _M.loop : t;
    }
    if (_auto && !_touched) {
      final t = (now - _filmStart) % _M.loop;
      return t < 0 ? t + _M.loop : t;
    }
    return now;
  }

  /// A touch: takes over from the film where it is, and restarts the loop 2.5 s later.
  void _touch() {
    if (!_touched) {
      final from = shown, t = shownTime;
      live.copyFrom(from, now - t);
      _touched = true;
    }
    if (_auto) _resumeAt = now + _M.idle;
    wake();
  }

  double get _scale {
    final size = (context.findRenderObject() as RenderBox).size;
    return math.min(
      1.0,
      math.min(size.width / _M.width, size.height / _M.height),
    );
  }

  Offset _toPanel(Offset p) {
    final size = (context.findRenderObject() as RenderBox).size;
    final s = _scale;
    return Offset(
      (p.dx - (size.width - _M.width * s) / 2) / s,
      (p.dy - (size.height - _M.height * s) / 2) / s,
    );
  }

  static bool _rowContains(Offset p) =>
      p.dx >= 0 &&
      p.dx <= _M.width &&
      p.dy >= _M.cardTop &&
      p.dy <= _M.cardTop + _M.cardHeight;

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = event.pointer;
    _down = event.localPosition;
    final p = _toPanel(_down);
    _inRow = _rowContains(p) && !shown.isOpen;
    _dragFrom = null;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    final dx = (event.localPosition.dx - _down.dx) / _scale;
    if (!_inRow) return;
    if (_dragFrom == null) {
      if ((event.localPosition - _down).distance / _scale < 8) return;
      _touch();
      _dragFrom = live.pos.at(now);
    }
    live.pos.set(_rubber(_dragFrom! - dx / _M.step));
    wake();
    _repaint.value++;
  }

  void _pointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final from = _dragFrom;
    if (from != null) {
      _dragFrom = null;
      _touch();
      final vx = (_velocity?.getVelocity().pixelsPerSecond.dx ?? 0) / _scale;
      final dx = (event.localPosition.dx - _down.dx) / _scale;
      // A swipe moves one card at most, however far it is thrown (SwiftUI's predicted end).
      final thrown = from - (dx + vx * .25) / _M.step;
      final last = (widget.trips.length - 1).toDouble();
      final r = from.roundToDouble();
      final target = math.min(
        last,
        math.max(0.0, math.min(r + 1, math.max(r - 1, thrown.roundToDouble()))),
      );
      _slide(target, velocity: -vx / _M.step, report: target != r);
      return;
    }
    if ((event.localPosition - _down).distance / _scale >= 8) return;
    _tap(_toPanel(event.localPosition));
  }

  void _pointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final from = _dragFrom;
    if (from == null) return;
    _dragFrom = null;
    _touch();
    _slide(
      from.roundToDouble().clamp(0.0, (widget.trips.length - 1).toDouble()),
    );
  }

  void _tap(Offset p) {
    final state = shown;
    if (state.isOpen) {
      if ((p - const Offset(38, 40)).distance <= 22) close();
      return;
    }
    if ((p - const Offset(_M.width - 40, 40)).distance <= 22) {
      widget.onSearch?.call();
      return;
    }
    if (!_rowContains(p) || widget.trips.isEmpty) return;
    _touch();
    final pos = live.pos.at(now);
    final index = ((p.dx - _M.cardLeft) / _M.step + pos).floor();
    if (index < 0 || index >= widget.trips.length) return;
    if (index == pos.round()) {
      openTrip(index);
    } else {
      _slide(index.toDouble(), report: true);
    }
  }

  /// Past either end the row follows the finger at a third of its speed.
  double _rubber(double value) {
    final last = (widget.trips.length - 1).toDouble();
    if (value < 0) return value * _M.resistance;
    if (value > last) return last + (value - last) * _M.resistance;
    return value;
  }

  void _slide(double target, {double velocity = 0, bool report = false}) {
    live.slide(target, now, velocity: velocity, reduced: reducedMotion);
    if (report) {
      HapticFeedback.selectionClick();
      widget.onSelect?.call(target.toInt());
    }
    wake();
    _repaint.value++;
  }

  /// Opens trip [index] (it slides there first if it is not the current card).
  void openTrip(int index) {
    _touch();
    HapticFeedback.lightImpact();
    live.openCard(index, now, reduced: reducedMotion);
    widget.onOpen?.call(index);
    wake();
    _repaint.value++;
    setState(() {});
  }

  void close() {
    if (!live.isOpen && !shown.isOpen) return;
    _touch();
    HapticFeedback.lightImpact();
    live.close(now, reduced: reducedMotion);
    widget.onClose?.call(live.openIndex);
    wake();
    _repaint.value++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = shown;
    final open = state.isOpen;
    final trip = widget.trips.isEmpty
        ? null
        : widget.trips[state.openIndex.clamp(0, widget.trips.length - 1)];
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _pointerDown,
      onPointerMove: _pointerMove,
      onPointerUp: _pointerUp,
      onPointerCancel: _pointerCancel,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(child: CustomPaint(painter: _painter)),
          if (!open) ...[
            Semantics(
              button: true,
              label: 'Search',
              onTap: widget.onSearch,
              child: const SizedBox.shrink(),
            ),
            for (var i = 0; i < widget.trips.length; i++)
              Semantics(
                button: true,
                label:
                    '${widget.trips[i].title.replaceAll('\n', ' ')}, ${widget.trips[i].dates}',
                onTap: () => openTrip(i),
                child: const SizedBox.shrink(),
              ),
          ] else if (trip != null) ...[
            Semantics(
              button: true,
              label: 'Close',
              onTap: close,
              child: const SizedBox.shrink(),
            ),
            Semantics(
              label:
                  '${trip.title.replaceAll('\n', ' ')}, ${trip.dates}. ${widget.activitiesLabel}: '
                  '${trip.days.map((d) => '${d.label} ${d.date} ${d.activity}, ${d.duration}, ${d.distance}').join('; ')}',
              child: const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpandingTripCardPainter extends CustomPainter {
  _ExpandingTripCardPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final ExpandingTripCardState state;
  final _face = ExpandingTripCardFace();
  final _shadow = Paint()
    ..color = const Color.fromRGBO(0, 0, 0, .16)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(
      1.0,
      math.min(size.width / _M.width, size.height / _M.height),
    );
    canvas.save();
    canvas.translate(
      (size.width - _M.width * s) / 2,
      (size.height - _M.height * s) / 2,
    );
    canvas.scale(s);
    const panel = RRect.fromLTRBXY(
      0,
      0,
      _M.width,
      _M.height,
      _M.radius,
      _M.radius,
    );
    canvas.drawRRect(panel.shift(const Offset(0, 16)), _shadow);
    canvas.clipRRect(panel);
    final shown = state.shown, t = state.shownTime;
    final w = state.widget;
    _face.paint(
      canvas,
      trips: w.trips,
      heading: w.heading,
      activitiesLabel: w.activitiesLabel,
      tabLabel: w.tabLabel,
      pos: shown.pos.at(t),
      open: shown.open.at(t),
      stage: shown.stage.at(t),
      openIndex: shown.openIndex,
      reduced: state.reducedMotion,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ExpandingTripCardPainter oldDelegate) => false;
}
