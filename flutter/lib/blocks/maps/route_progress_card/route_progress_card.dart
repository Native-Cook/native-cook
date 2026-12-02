import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart'
    show rgb, textPainter, typeStyle, paintGroup;
import 'motion.dart';

export 'motion.dart';

typedef _M = RouteProgressCardMotion;

/// A route planner that unfolds from two pills. "From" and "To" sit side by side with a Go button
/// between them; tapping it merges them into a dark card for the first leg, whose marker travels while
/// its distance and time count up. The other ways to travel wait as pills above and below the card:
/// tapping one (or "Next Step") shrinks the card into a pill and opens that one, each with its own
/// glow colour and drawing. After the last leg the card folds back into the two pills.
class RouteProgressCard extends StatefulWidget {
  const RouteProgressCard({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.from = 'Alder Park',
    this.to = 'Coral Bay',
    this.modes = routeProgressCardModes,
    this.distanceUnit = 'miles',
    this.labels = const RouteProgressCardLabels(),
    this.onStart,
    this.onSelect,
    this.onFinish,
  });

  /// Taps Go, steps through the legs and folds the card away by itself, in a loop (10 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [RouteProgressCardMotion.loop]).
  final double? previewTime;
  final String from, to;

  /// The ways to travel, top to bottom. The route is followed from the last to the first.
  final List<RouteProgressCardMode> modes;
  final String distanceUnit;
  final RouteProgressCardLabels labels;
  final VoidCallback? onStart, onFinish;

  /// Called with the index of the leg that was opened.
  final ValueChanged<int>? onSelect;

  @override
  State<RouteProgressCard> createState() => RouteProgressCardState();
}

class RouteProgressCardState extends State<RouteProgressCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late RouteProgressCardModel live = RouteProgressCardModel(widget.modes.length)
    ..reset(0);
  late RouteProgressCardModel _film = RouteProgressCardModel(
    widget.modes.length,
  );
  bool _touched = false;
  double _filmStart = 0;
  double? _resumeAt;
  late List<RoutePanel> panels = List.generate(
    widget.modes.length,
    (_) => RoutePanel(),
  );
  RoutePhase _phase = RoutePhase.idle;
  int _shown = 0;

  int? _pointer;
  Offset _down = Offset.zero;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.modes.length > 1;

  @override
  void initState() {
    super.initState();
    RouteProgressCardPhotos.load().then((_) {
      if (mounted) _repaint.value++;
    });
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RouteProgressCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modes.length != widget.modes.length) {
      live = RouteProgressCardModel(widget.modes.length)..reset(now);
      _film = RouteProgressCardModel(widget.modes.length);
      panels = List.generate(widget.modes.length, (_) => RoutePanel());
    }
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touched = false;
    _resumeAt = null;
    _filmStart = now;
    live
      ..reduced = reduced
      // Under Reduce Motion Go is simply there.
      ..reset(reduced ? now - _M.goIn : now)
      ..runDue(now);
    _repaint.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (_auto) return true;
    // The open drive card's road keeps running, as Swift's TimelineView does.
    return _resumeAt != null ||
        !live.still(now) ||
        (live.phase == RoutePhase.open && !reducedMotion);
  }

  @override
  void onTick(double now, double dt) {
    live.runDue(now);
    final resume = _resumeAt;
    if (resume != null && now >= resume && _pointer == null) {
      _resumeAt = null;
      if (_auto) {
        // A touch took over: fold the card away if it is open, and start over from the pills.
        if (live.phase == RoutePhase.open) {
          live.finish(resume);
          widget.onFinish?.call();
        }
        final waits = live.phase != RoutePhase.idle || !live.armed;
        _filmStart = resume + (waits ? _M.closeTime - _M.goIn : 0);
      }
    }
    if (_touched && _resumeAt == null && _auto && now >= _filmStart)
      _touched = false;
    _repaint.value++;
    final (m, _) = shown;
    if (m.phase != _phase || m.shown != _shown) {
      setState(() {
        _phase = m.phase;
        _shown = m.shown;
      });
    }
  }

  double? get filmTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (_auto && !_touched) {
      final t = (now - _filmStart) % _M.loop;
      return t < 0 ? t + _M.loop : t;
    }
    return null;
  }

  /// The model on screen and the clock it is read at.
  (RouteProgressCardModel, double) get shown {
    final t = filmTime;
    if (t != null) {
      _film.replay(t);
      return (_film, t);
    }
    return (live, now);
  }

  void _touch() {
    if (!_touched) {
      final (model, t) = shown;
      live.copyFrom(model, now - t);
      live.reduced = reducedMotion;
      _touched = true;
    }
    HapticFeedback.lightImpact();
    _resumeAt = _auto ? now + _M.resumeAfter : null;
    wake();
    _repaint.value++;
  }

  /// Go (or nothing while it is away).
  void tapGo() {
    if (widget.previewTime != null) return;
    _touch();
    if (live.tapGo(now)) widget.onStart?.call();
  }

  /// Opens leg [i], as a tap on its pill does.
  void selectLeg(int i) {
    if (widget.previewTime != null) return;
    _touch();
    live.press[i].retarget(1, RouteTrackKind.pulse, now);
    if (live.select(i, now)) widget.onSelect?.call(i);
  }

  void nextStep() {
    if (widget.previewTime != null) return;
    _touch();
    live.nextPress.retarget(1, RouteTrackKind.pulse, now);
    final r = live.next(now);
    if (r == 'select') widget.onSelect?.call(live.shown);
    if (r == 'finish') widget.onFinish?.call();
  }

  double _scaleFor(Size size) =>
      math.min(1.0, math.min(size.width / _M.width, size.height / _M.height));

  void _pointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if ((e.localPosition - _down).distance > 12) return;
    final size = (context.findRenderObject() as RenderBox).size;
    final s = _scaleFor(size);
    final p = Offset(
      (e.localPosition.dx - (size.width - _M.width * s) / 2) / s,
      (e.localPosition.dy - (size.height - _M.height * s) / 2) / s,
    );
    final (model, at) = shown;
    final go = model.go.value(at);
    if (go > .25 &&
        Rect.fromCenter(
          center: const Offset(_M.width / 2, _M.centerY),
          width: _M.goW,
          height: _M.capsuleH,
        ).contains(p)) {
      tapGo();
      return;
    }
    if (model.merge.value(at) < .5) return;
    routeProgressCardLayout(
      panels,
      model.open.value(at),
      model.active.value(at),
    );
    final open = panels[model.shown];
    if (open.expand > .9 && open.frame.contains(p)) {
      final face =
          p - open.frame.topLeft - Offset((open.frame.width - _M.cardW) / 2, 0);
      if (const Rect.fromLTWH(236, 8, 82, 40).contains(face)) nextStep();
      return;
    }
    for (var i = 0; i < panels.length; i++) {
      if (panels[i].expand < .5 && panels[i].frame.contains(p)) {
        selectLeg(i);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.labels;
    final open = _phase == RoutePhase.open;
    return Semantics(
      label: 'Route from ${widget.from} to ${widget.to}',
      hint: open
          ? 'Pick a way to travel, or Next Step'
          : 'Tap Go to plan the route',
      child: Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (_pointer != null || widget.previewTime != null) return;
                _pointer = e.pointer;
                _down = e.localPosition;
              },
              onPointerUp: _pointerUp,
              onPointerCancel: (_) => _pointer = null,
              child: CustomPaint(
                painter: _RouteProgressPainter(this, _repaint),
              ),
            ),
          ),
          if (!open)
            Positioned.fill(
              child: Semantics(
                button: true,
                label: l.go,
                onTap: tapGo,
                child: const SizedBox.expand(),
              ),
            )
          else ...[
            for (var i = 0; i < widget.modes.length; i++)
              if (i != _shown)
                Semantics(
                  button: true,
                  label: widget.modes[i].name,
                  onTap: () => selectLeg(i),
                  child: const SizedBox.shrink(),
                ),
            Semantics(
              button: true,
              label: l.next,
              onTap: nextStep,
              child: const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

final _paths = <String, Path>{};

/// A path from the absolute `M`, `L`, `Q`, `C` and `Z` commands of an SVG path, separated by spaces.
Path _outline(String d) => _paths[d] ??= () {
  final t = d.split(' ').where((s) => s.isNotEmpty).toList();
  final path = Path();
  var i = 0;
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    switch (t[i++]) {
      case 'M':
        path.moveTo(n(), n());
      case 'L':
        path.lineTo(n(), n());
      case 'Q':
        path.quadraticBezierTo(n(), n(), n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      default:
        path.close();
    }
  }
  return path;
}();

const _steps =
    'M 3.7 8.2 C 3.7 5.77 5 3.8 6.6 3.8 C 8.2 3.8 9.5 5.77 9.5 8.2 C 9.5 10.63 8.2 12.6 6.6 12.6 C 5 12.6 3.7 10.63 3.7 8.2 Z '
    'M 5 15.7 C 5 14.54 5.9 13.6 7 13.6 C 8.1 13.6 9 14.54 9 15.7 C 9 16.86 8.1 17.8 7 17.8 C 5.9 17.8 5 16.86 5 15.7 Z '
    'M 10.7 6 C 10.7 3.57 12 1.6 13.6 1.6 C 15.2 1.6 16.5 3.57 16.5 6 C 16.5 8.43 15.2 10.4 13.6 10.4 C 12 10.4 10.7 8.43 10.7 6 Z '
    'M 11.2 13.5 C 11.2 12.34 12.1 11.4 13.2 11.4 C 14.3 11.4 15.2 12.34 15.2 13.5 C 15.2 14.66 14.3 15.6 13.2 15.6 C 12.1 15.6 11.2 14.66 11.2 13.5 Z';
const _car =
    'M 3 15 L 3 10 Q 3 8.5 4.2 8 L 5.5 4.5 Q 6 3 7.6 3 L 12.4 3 Q 14 3 14.5 4.5 L 15.8 8 Q 17 8.5 17 10 L 17 15 Z '
    'M 5.2 8 L 14.8 8 M 5.2 15 L 5.2 17 M 14.8 15 L 14.8 17';
const _carLights =
    'M 5.3 11.4 C 5.3 10.79 5.79 10.3 6.4 10.3 C 7.01 10.3 7.5 10.79 7.5 11.4 C 7.5 12.01 7.01 12.5 6.4 12.5 C 5.79 12.5 5.3 12.01 5.3 11.4 Z '
    'M 12.5 11.4 C 12.5 10.79 12.99 10.3 13.6 10.3 C 14.21 10.3 14.7 10.79 14.7 11.4 C 14.7 12.01 14.21 12.5 13.6 12.5 C 12.99 12.5 12.5 12.01 12.5 11.4 Z';
const _plane =
    'M 10 1.5 Q 11.4 1.5 11.4 4 L 11.4 7.6 L 18 11.6 L 18 13.4 L 11.4 11.4 L 11.4 15.4 L 13.6 17 L 13.6 18.4 L 10 17.4 '
    'L 6.4 18.4 L 6.4 17 L 8.6 15.4 L 8.6 11.4 L 2 13.4 L 2 11.6 L 8.6 7.6 L 8.6 4 Q 8.6 1.5 10 1.5 Z';

class _RouteProgressPainter extends CustomPainter {
  _RouteProgressPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final RouteProgressCardState state;

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _shadow = Paint()
    ..color = rgb(0, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  final _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _dash = Path();
  static final _dashedRoute = () {
    final whole = Path()
      ..moveTo(40, 132)
      ..quadraticBezierTo(165, 56, 290, 132);
    final out = Path();
    for (final metric in whole.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        out.addPath(
          metric.extractPath(d, math.min(d + 3, metric.length)),
          Offset.zero,
        );
      }
    }
    return out;
  }();
  static const _dim = Color(0x73FFFFFF);

  RouteProgressCard get widget => state.widget;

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

    final (model, at) = state.shown;
    final go = model.go.value(at);
    final merge = model.merge.value(at);
    final open = model.open.value(at);
    final active = model.active.value(at);
    final panels = state.panels;
    routeProgressCardLayout(panels, open, active);
    final seen = clamp01((open - .45) / .4);
    final gap = mix(_M.pillGap, _M.goW + 12, go);
    final seconds = state.reducedMotion ? 0.0 : at;

    if (merge > 0) {
      for (var i = 0; i < panels.length; i++) {
        if (i != model.shown)
          _panel(canvas, model, at, i, active, seen, merge, seconds);
      }
      if (model.shown < panels.length)
        _panel(canvas, model, at, model.shown, active, seen, merge, seconds);
    }

    if (merge < 1) {
      final l = widget.labels;
      final x1 = mix(
        _M.width / 2 - gap / 2 - _M.endW,
        _M.width / 2 - _M.capsuleW / 2,
        merge,
      );
      final x2 = mix(
        _M.width / 2 + gap / 2,
        _M.width / 2 + _M.capsuleW / 2 - _M.endW,
        merge,
      );
      _endPill(canvas, x1, l.from, widget.from, 1 - merge);
      _endPill(canvas, x2, l.to, widget.to, 1 - merge);
    }

    if (go > 0) {
      final scale = math.max(0.0, go) * (1 - .08 * model.goPress.value(at));
      const c = Offset(_M.width / 2, _M.centerY);
      paintGroup(
        canvas,
        Rect.fromCircle(center: c, radius: 60),
        clamp01(go * 4),
        () {
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.scale(scale);
          final shape = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: _M.goW,
              height: _M.capsuleH,
            ),
            const Radius.circular(_M.capsuleH / 2),
          );
          canvas.drawRRect(
            shape.shift(const Offset(0, 5)),
            Paint()
              ..color = rgb(0x6d28d9, .45)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
          );
          canvas.drawRRect(
            shape,
            Paint()
              ..shader = ui.Gradient.linear(
                const Offset(0, -22),
                const Offset(0, 22),
                [rgb(0x8b5cf6), rgb(0x6d28d9)],
              ),
          );
          canvas.drawRRect(
            shape.deflate(.5),
            _stroke
              ..color = rgb(0xffffff, .22)
              ..strokeWidth = 1,
          );
          final label = textPainter(
            model.done ? widget.labels.done : widget.labels.go,
            typeStyle(14, rgb(0xffffff), weight: FontWeight.w600),
          );
          label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
          canvas.restore();
        },
      );
    }
    canvas.restore();
  }

  void _endPill(
    Canvas canvas,
    double x,
    String label,
    String place,
    double opacity,
  ) {
    final rect = Rect.fromLTWH(
      x,
      _M.centerY - _M.capsuleH / 2,
      _M.endW,
      _M.capsuleH,
    );
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_M.capsuleH / 2),
    );
    paintGroup(canvas, rect.inflate(30), opacity, () {
      canvas.drawRRect(shape.shift(const Offset(0, 8)), _shadow);
      canvas.drawRRect(shape, _fill..color = rgb(0x0b0b0f));
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(
            rect.topLeft,
            Offset(rect.left, rect.top + rect.height * .6),
            [rgb(0x6d28d9, .55), rgb(0x6d28d9, 0)],
          ),
      );
      canvas.drawRRect(
        shape.deflate(.5),
        _stroke
          ..color = rgb(0xffffff, .16)
          ..strokeWidth = 1,
      );
      final a = textPainter(label, typeStyle(7.5, rgb(0xffffff, .5)));
      final b = textPainter(
        place,
        typeStyle(12, rgb(0xffffff), weight: FontWeight.w500),
      );
      final top = rect.center.dy - (a.height + 1 + b.height) / 2;
      a.paint(canvas, Offset(rect.left + 18, top));
      b.paint(canvas, Offset(rect.left + 18, top + a.height + 1));
    });
  }

  void _panel(
    Canvas canvas,
    RouteProgressCardModel model,
    double at,
    int i,
    double active,
    double seen,
    double merge,
    double seconds,
  ) {
    final layout = state.panels[i];
    final mode = widget.modes[i];
    final f = layout.frame, expand = layout.expand;
    final shape = RRect.fromRectAndRadius(f, Radius.circular(layout.radius));
    final above = clamp01(active - i), below = clamp01(i - active);
    final press = model.press[i].value(at);
    paintGroup(canvas, f.inflate(30), merge, () {
      canvas.save();
      canvas.translate(f.center.dx, f.center.dy);
      canvas.scale(1 - .04 * press);
      canvas.translate(-f.center.dx, -f.center.dy);
      canvas.drawRRect(shape.shift(const Offset(0, 8)), _shadow);
      canvas.save();
      canvas.clipRRect(shape);
      canvas.drawRect(f, _fill..color = rgb(0x0b0b0f));
      final glow = rgb(mode.glow);
      if ((1 - expand) * above > 0) {
        paintGroup(canvas, f, (1 - expand) * above, () {
          canvas.drawRect(
            f,
            Paint()
              ..shader = ui.Gradient.linear(
                Offset(0, f.top + f.height * .35),
                Offset(0, f.bottom),
                [glow.withValues(alpha: 0), glow.withValues(alpha: .5)],
              ),
          );
        });
      }
      if ((1 - expand) * below > 0) {
        paintGroup(canvas, f, (1 - expand) * below, () {
          canvas.drawRect(
            f,
            Paint()
              ..shader = ui.Gradient.linear(
                Offset(0, f.top),
                Offset(0, f.top + f.height * .65),
                [glow.withValues(alpha: .5), glow.withValues(alpha: 0)],
              ),
          );
        });
      }

      final faceOpacity = smooth(clamp01((expand - .45) / .55)) * seen;
      if (faceOpacity > 0) {
        final origin = Offset(f.left + (f.width - _M.cardW) / 2, f.top);
        paintGroup(
          canvas,
          origin & const Size(_M.cardW, _M.cardH),
          faceOpacity,
          () {
            canvas.save();
            canvas.translate(origin.dx, origin.dy);
            _face(
              canvas,
              mode,
              inOut(model.progress[i].value(at)),
              seconds,
              model.nextPress.value(at),
            );
            canvas.restore();
          },
        );
      }

      if (seen > 0) {
        // Icon and name, scaled about their leading edge.
        final name = textPainter(mode.name, typeStyle(13, rgb(0xffffff, .9)));
        final k = mix(.9, 1, expand);
        final cy = f.top + _M.pillH / 2 + mix(0, 12, expand);
        final x0 = f.left + mix(12, 18, expand);
        paintGroup(
          canvas,
          Rect.fromLTWH(x0 - 2, cy - 14, 40 + name.width, 28),
          seen,
          () {
            canvas.save();
            canvas.translate(x0, cy);
            canvas.scale(k);
            canvas.save();
            canvas.translate(0, -10);
            _icon(canvas, mode.travel);
            canvas.restore();
            name.paint(canvas, Offset(28, -name.height / 2));
            canvas.restore();
          },
        );
        final timeOpacity = (1 - clamp01(expand * 3)) * seen;
        if (timeOpacity > 0) {
          final time = textPainter(
            '~${mode.time} ${mode.timeUnit}',
            typeStyle(11.5, rgb(0xffffff, .85), tabular: true),
          );
          final o = Offset(
            f.right - 12 - time.width,
            f.top + _M.pillH / 2 - time.height / 2,
          );
          paintGroup(
            canvas,
            o & time.size,
            timeOpacity,
            () => time.paint(canvas, o),
          );
        }
      }
      canvas.restore();
      canvas.drawRRect(
        shape.deflate(.5),
        _stroke
          ..color = rgb(0xffffff, .16)
          ..strokeWidth = 1,
      );
      canvas.restore();
    });
  }

  void _icon(Canvas canvas, RouteProgressCardTravel travel) {
    final ink = rgb(0xffffff, .9);
    switch (travel) {
      case RouteProgressCardTravel.walk:
        canvas.drawPath(_outline(_steps), _fill..color = ink);
      case RouteProgressCardTravel.drive:
        canvas.drawPath(
          _outline(_car),
          _stroke
            ..color = ink
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(_outline(_carLights), _fill..color = ink);
      case RouteProgressCardTravel.fly:
        canvas.drawPath(_outline(_plane), _fill..color = ink);
    }
  }

  /// Text in a box whose top-left is (x, y), aligned like SwiftUI's `place` (0 leading, .5 centre, 1 trailing).
  void _place(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double y,
    double w,
    double h,
    double align,
  ) {
    final p = textPainter(text, style);
    p.paint(canvas, Offset(x + (w - p.width) * align, y + (h - p.height) / 2));
  }

  void _face(
    Canvas canvas,
    RouteProgressCardMode mode,
    double eased,
    double seconds,
    double nextPress,
  ) {
    final accent = rgb(mode.accent), glow = rgb(mode.glow);
    final along = mode.share * eased;

    // The glow: a radial gradient in an ellipse of radii 240 x 138 around (165, -14).
    canvas.save();
    canvas.translate(165, -14);
    canvas.scale(240, 138);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [glow, glow.withValues(alpha: .55), glow.withValues(alpha: 0)],
          [0, .5, 1],
        ),
    );
    canvas.restore();

    // The ring fills clockwise from the top.
    _stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.butt;
    canvas.drawCircle(
      const Offset(165, 28),
      13,
      _stroke..color = rgb(0xffffff, .16),
    );
    if (along > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(165, 28), radius: 13),
        -math.pi / 2,
        2 * math.pi * along,
        false,
        _stroke
          ..color = accent
          ..strokeCap = StrokeCap.round,
      );
    }

    final next = RRect.fromRectAndRadius(
      const Rect.fromLTWH(242, 16, 70, 24),
      const Radius.circular(12),
    );
    if (nextPress > 0)
      canvas.drawRRect(next, _fill..color = rgb(0xffffff, .14 * nextPress));
    canvas.drawRRect(
      next,
      _stroke
        ..color = rgb(0xffffff, .35)
        ..strokeWidth = 1,
    );
    canvas.drawPath(
      _outline('M 298.5 24.5 L 304 28 L 298.5 31.5 Z'),
      _fill..color = rgb(0xffffff, .9),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(18, 155, 2.5, 31),
        const Radius.circular(1.25),
      ),
      _fill..color = accent,
    );

    switch (mode.travel) {
      case RouteProgressCardTravel.walk:
        _track(canvas, mode, along);
      case RouteProgressCardTravel.drive:
        _road(canvas, mode, seconds);
      case RouteProgressCardTravel.fly:
        _arc(canvas, mode, along);
    }

    // The words and figures (monospaced digits throughout).
    final l = widget.labels;
    final walking = mode.travel == RouteProgressCardTravel.walk;
    final labelY = walking ? 116.0 : 90.0;
    _place(
      canvas,
      '${(mode.share * eased * 100).round()}%',
      typeStyle(8.5, rgb(0xffffff, .9), weight: FontWeight.w500, tabular: true),
      145,
      20,
      40,
      16,
      .5,
    );
    _place(
      canvas,
      l.next,
      typeStyle(9.5, rgb(0xffffff, .9), tabular: true),
      248,
      16,
      48,
      24,
      .5,
    );
    final small = typeStyle(7.5, _dim, tabular: true);
    final big = typeStyle(
      21,
      rgb(0xffffff),
      weight: FontWeight.w300,
      kerning: -.3,
      tabular: true,
    );
    _place(canvas, l.distance, small, 18, 48, 120, 10, 0);
    _place(
      canvas,
      '${routeProgressAmount(mode.distance, eased)} ${widget.distanceUnit}',
      big,
      18,
      58,
      180,
      26,
      0,
    );
    _place(canvas, l.time, small, 192, 48, 120, 10, 1);
    _place(
      canvas,
      '~${routeProgressAmount(mode.time, eased)} ${mode.timeUnit}',
      big,
      132,
      58,
      180,
      26,
      1,
    );
    final value = typeStyle(9.5, rgb(0xffffff, .8), tabular: true);
    _place(canvas, l.start, small, 18, labelY, 80, 10, 0);
    _place(canvas, mode.start, value, 18, labelY + 10, 80, 13, 0);
    if (walking) {
      _place(canvas, l.travelTime, small, 106, labelY, 80, 10, 0);
      _place(canvas, '${mode.time} min', value, 106, labelY + 10, 80, 13, 0);
    }
    _place(canvas, l.arrive, small, 232, labelY, 80, 10, 1);
    _place(canvas, mode.arrive, value, 232, labelY + 10, 80, 13, 1);

    for (var row = 0; row < 2; row++) {
      if (row < mode.stops.length) {
        _place(
          canvas,
          row == 0 ? l.nextStop : l.then,
          small,
          28,
          156 + row * 16.0,
          44,
          12,
          0,
        );
        _place(
          canvas,
          mode.stops[row],
          typeStyle(10.5, rgb(0xffffff, .9), tabular: true),
          74,
          155 + row * 16.0,
          150,
          14,
          0,
        );
      }
      if (row < mode.photos.length) {
        final (id, tint) = mode.photos[row];
        final r = Rect.fromLTWH(238 + row * 40.0, 153, 34, 34);
        canvas.save();
        canvas.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)));
        canvas.drawRect(r, _fill..color = rgb(tint));
        final image = RouteProgressCardPhotos.images[id];
        if (image != null) {
          canvas.drawImageRect(
            image,
            Rect.fromLTWH(
              0,
              0,
              image.width.toDouble(),
              image.height.toDouble(),
            ),
            r,
            _image,
          );
        }
        canvas.restore();
      }
    }
  }

  /// Walking: a thick track filled up to a glowing knob.
  void _track(Canvas canvas, RouteProgressCardMode mode, double along) {
    final knob = 27 + 276 * along;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(18, 96, 294, 12),
        const Radius.circular(6),
      ),
      _fill..color = rgb(0xffffff, .1),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(18, 96, knob - 12, 12),
        const Radius.circular(6),
      ),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(18, 0), Offset(knob, 0), [
          rgb(mode.glow),
          rgb(mode.accent),
        ]),
    );
    canvas.drawCircle(
      Offset(knob, 102),
      12,
      _glow..color = rgb(mode.accent, .9),
    );
    canvas.drawCircle(Offset(knob, 102), 9, _fill..color = rgb(0xece8ff));
    canvas.drawCircle(
      Offset(knob, 102),
      9,
      _stroke
        ..color = rgb(0xffffff, .7)
        ..strokeWidth = 1,
    );
    canvas.drawCircle(Offset(knob, 102), 4, _fill..color = rgb(0xffffff, .6));
  }

  /// Driving: a road in perspective whose centre dashes run towards the viewer, with a pointer swaying in its lane.
  void _road(Canvas canvas, RouteProgressCardMode mode, double seconds) {
    const top = 92.0, bottom = 140.0;
    double half(double y) => 5 + 71 * (y - top) / (bottom - top);
    canvas.drawPath(
      _outline('M 160 92 L 170 92 L 241 140 L 89 140 Z'),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, top),
          const Offset(0, bottom),
          [rgb(0xffffff, 0), rgb(0xffffff, .1)],
        ),
    );
    canvas.drawPath(
      _outline('M 160 92 L 89 140 M 170 92 L 241 140'),
      _stroke
        ..color = rgb(0xffffff, .3)
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.butt,
    );
    final phase = (seconds * 1.3) % 1;
    for (var k = 0; k < 5; k++) {
      // Depth is squared, so the dashes spread and speed up as they come closer.
      final near = (k + phase) / 5;
      final far = math.min(1.0, near + .09);
      final y0 = top + (bottom - top) * near * near;
      final y1 = top + (bottom - top) * far * far;
      _dash
        ..reset()
        ..moveTo(165 - half(y0) * .06, y0)
        ..lineTo(165 + half(y0) * .06, y0)
        ..lineTo(165 + half(y1) * .06, y1)
        ..lineTo(165 - half(y1) * .06, y1)
        ..close();
      canvas.drawPath(_dash, _fill..color = rgb(0xffffff, .25 + .6 * near));
    }
    canvas.save();
    canvas.translate(3 * math.sin(seconds * 1.7), 0);
    final arrow = _outline('M 165 111 L 175.5 131 L 165 126.5 L 154.5 131 Z');
    canvas.drawPath(
      arrow,
      Paint()
        ..color = rgb(mode.accent, .9)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(arrow, _fill..color = rgb(mode.accent));
    canvas.restore();
  }

  /// Flying: an arc between two dots, drawn solid behind a glowing marker that travels along it.
  void _arc(Canvas canvas, RouteProgressCardMode mode, double along) {
    const from = Offset(40, 132),
        to = Offset(290, 132),
        control = Offset(165, 56);
    final bend = Offset.lerp(from, control, along)!;
    final rest = Offset.lerp(control, to, along)!;
    final marker = Offset.lerp(bend, rest, along)!;

    // The whole route, dashed 3 on 4.
    _stroke
      ..color = rgb(0xffffff, .25)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.butt;
    canvas.drawPath(_dashedRoute, _stroke);
    if (along > 0) {
      _dash
        ..reset()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, marker.dx, marker.dy);
      canvas.drawPath(
        _dash,
        _stroke
          ..color = rgb(mode.accent)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(from, 3, _fill..color = rgb(0xffffff, .9));
    canvas.drawCircle(
      to,
      3,
      _stroke
        ..color = rgb(0xffffff, .6)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(marker, 9, _glow..color = rgb(mode.accent, .9));
    canvas.drawCircle(marker, 4.5, _fill..color = rgb(0xffffff));
  }

  @override
  bool shouldRepaint(_RouteProgressPainter old) => old.state != state;
}
