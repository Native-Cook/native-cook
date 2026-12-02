import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = PatternLockInputMetrics;

/// A 3x3 pattern lock on a dark screen lit by its own glow. Drawing connects the dots with an
/// elastic, glowing line whose open end lags the finger like a rubber band; each dot pops with a
/// ripple as it is picked up, and dots passed over are picked up too. A wrong pattern turns red
/// and shakes the grid; the right one pulses, collapses into the centre and becomes an open
/// padlock with a check, then the grid comes back. autoPlay draws an "L" (wrong), then the "Z"
/// (right) on a 10 s loop; a touch pauses it for 4 s, as in the Swift build. Reduced motion: the
/// empty grid, still; drawing still works, without the springs and the shake.
class PatternLockInput extends StatefulWidget {
  const PatternLockInput({
    super.key,
    this.pattern = PatternLockInputMetrics.patternZ,
    this.autoPlay = true,
    this.onUnlock,
    this.previewTime,
  });

  /// The pattern that unlocks, as dot numbers 0-8 read like a page. Defaults to a "Z".
  final List<int> pattern;
  final bool autoPlay;
  final VoidCallback? onUnlock;

  /// Freezes the loop at this time (seconds, taken modulo [PatternLockInputMetrics.loop]).
  final double? previewTime;

  static const background = 0x05060A;
  static const neutral = 0x6FE3FF;
  static const wrongTone = 0xFF4D63;
  static const rightTone = 0x59F5A6;

  @override
  State<PatternLockInput> createState() => PatternLockInputState();
}

class PatternLockInputState extends State<PatternLockInput>
    with SingleTickerProviderStateMixin, EngineClock {
  late final PatternLockInputEngine engine =
      PatternLockInputEngine(pattern: widget.pattern)
        ..onHaptic = _haptic
        ..onUnlock = _unlocked;
  final _repaint = ValueNotifier(0);
  Size _size = Size.zero;

  // previewTime: a fresh engine stepped at 60 Hz up to t, cached by time and size.
  PatternLockInputEngine? _preview;
  double? _previewAt;
  Size _previewSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _configure();
  }

  void _configure() {
    engine
      ..pattern = widget.pattern
      ..autoPlay = widget.autoPlay && !reducedMotion
      ..reducedMotion = reducedMotion;
  }

  @override
  void didUpdateWidget(PatternLockInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
    if (oldWidget.previewTime != widget.previewTime) _preview = null;
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _configure();
    _repaint.value++;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null && (engine.grid == null || engine.busy);

  @override
  void onTick(double now, double dt) {
    final grid = engine.grid;
    if (grid == null || widget.previewTime != null) return;
    var left = dt > .25 ? 1 / 60 : dt;
    if (left <= 0) return;
    while (left > 1e-9) {
      final step = math.min(left, 1 / 60);
      engine.step(step, grid);
      left -= step;
    }
    _repaint.value++;
  }

  void _haptic(int kind) {
    switch (kind) {
      case 0:
        HapticFeedback.selectionClick();
      case 1:
        HapticFeedback.heavyImpact();
      default:
        HapticFeedback.mediumImpact();
    }
  }

  void _unlocked() {
    final callback = widget.onUnlock;
    if (callback != null) scheduleMicrotask(callback);
  }

  /// The engine to draw: the live one, or the frozen replay for [PatternLockInput.previewTime].
  PatternLockInputEngine _engineFor(PatternLockInputGrid grid) {
    final t = widget.previewTime;
    if (t == null) return engine;
    final cached = _preview;
    if (cached != null && _previewAt == t && _previewSize == _size)
      return cached;
    final replay = PatternLockInputEngine(pattern: widget.pattern)
      ..autoPlay = !reducedMotion
      ..reducedMotion = reducedMotion
      ..grid = grid;
    final frames = ((t % _M.loop) * 60).round();
    for (var i = 0; i < frames; i++) {
      replay.step(1 / 60, grid);
    }
    _preview = replay;
    _previewAt = t;
    _previewSize = _size;
    return replay;
  }

  PatternLockInputGrid _gridFor(Size size) {
    final grid = engine.grid;
    if (grid != null && grid.same(size.width, size.height)) return grid;
    final next = PatternLockInputGrid(size.width, size.height);
    engine.grid = next;
    return next;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    engine.touchDown(e.localPosition);
    wake();
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    if (widget.previewTime != null) return;
    engine.touchMoved(e.localPosition);
    wake();
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (widget.previewTime != null) return;
    engine.touchEnded();
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(PatternLockInput.background),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _size = constraints.biggest;
          final first = engine.grid == null;
          final grid = _gridFor(_size);
          if (first)
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          return Semantics(
            container: true,
            label: 'Pattern lock',
            hint: 'Draw a pattern through at least four dots to unlock',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(
                size: _size,
                painter: _LockPainter(this, grid, insets, _repaint),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LockPainter extends CustomPainter {
  _LockPainter(this.state, this.grid, this.insets, Listenable repaint)
    : super(repaint: repaint);

  final PatternLockInputState state;
  final PatternLockInputGrid grid;
  final EdgeInsets insets;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _blurFill = Paint();
  static final _path = Path();

  static final ui.PathMetric _shackle =
      (Path()
            ..moveTo(-18, 0)
            ..lineTo(-18, -12)
            ..arcTo(
              Rect.fromCircle(center: const Offset(0, -12), radius: 18),
              math.pi,
              math.pi,
              false,
            )
            ..lineTo(18, 0))
          .computeMetrics()
          .first;
  static final ui.PathMetric _tick =
      (Path()
            ..moveTo(-12, 1)
            ..lineTo(-3.5, 9.5)
            ..lineTo(13, -8))
          .computeMetrics()
          .first;

  static const _text = 0xEEF3FF;
  static final _muted = const Color.fromRGBO(214, 224, 245, .5);

  static TextStyle _avenir(
    double size,
    Color color,
    FontWeight weight,
    double kerning,
  ) => TextStyle(
    fontFamily: 'Avenir Next',
    fontFamilyFallback: [systemFamily(size)],
    fontSize: size,
    fontWeight: weight,
    letterSpacing: kerning,
    color: color,
  );

  static Color _c((double, double, double) c, double a) =>
      Color.from(alpha: a.clamp(0.0, 1.0), red: c.$1, green: c.$2, blue: c.$3);

  @override
  void paint(Canvas canvas, Size size) {
    final e = state._engineFor(grid);
    final reduced = state.reducedMotion;
    final now = e.now;
    canvas.drawRect(
      Offset.zero & size,
      _fill..color = rgb(PatternLockInput.background),
    );

    // The lock's light: neutral, red as `wrong` -> 1, green as `right` -> 1.
    final base = PatternLockInputColor.mix(
      PatternLockInputColor.rgb3(PatternLockInput.neutral),
      PatternLockInputColor.rgb3(PatternLockInput.wrongTone),
      e.wrong.value,
    );
    final tone = PatternLockInputColor.mix(
      base,
      PatternLockInputColor.rgb3(PatternLockInput.rightTone),
      e.right.value,
    );

    // A soft aura behind the grid in the lock's colour, brighter as the pattern grows.
    final auraAlpha =
        .13 + e.glow.value * .1 + e.pulse.value * .12 + e.lock.value * .08;
    final dark = PatternLockInputColor.rgb3(PatternLockInput.background);
    final colors = <Color>[];
    final stops = <double>[];
    for (var k = 0; k <= 8; k++) {
      final u = k / 8;
      colors.add(
        _c((
          tone.$1 + (dark.$1 - tone.$1) * u,
          tone.$2 + (dark.$2 - tone.$2) * u,
          tone.$3 + (dark.$3 - tone.$3) * u,
        ), (1 - u) * auraAlpha),
      );
      stops.add(u);
    }
    canvas.drawRect(
      Offset.zero & size,
      _fill
        ..shader = ui.Gradient.radial(
          grid.centre,
          grid.spacing * 2.6,
          colors,
          stops,
        ),
    );
    _fill.shader = null;

    canvas.save();
    canvas.translate(e.shake, 0);
    _drawLine(canvas, e, tone, reduced);
    for (var k = 0; k < 9; k++) {
      _drawDot(canvas, e, k, tone, reduced, now);
    }
    _drawPadlock(canvas, e, reduced);
    canvas.restore();

    // The virtual finger of autoPlay, so a recording shows what is drawing.
    final ghost = e.ghostAlpha.value;
    if (ghost > .001) {
      final f = e.finger;
      canvas.drawCircle(
        f,
        24,
        _fill..color = Color.fromRGBO(255, 255, 255, .12 * ghost),
      );
      canvas.drawCircle(
        f,
        24,
        _stroke
          ..strokeWidth = 1.4
          ..color = Color.fromRGBO(255, 255, 255, .45 * ghost),
      );
    }

    _drawText(canvas, e, size, reduced, now);
  }

  void _drawText(
    Canvas canvas,
    PatternLockInputEngine e,
    Size size,
    bool reduced,
    double now,
  ) {
    final kicker = textPainter(
      'PRIVATE NOTES',
      _avenir(11, _muted, FontWeight.w600, 2.4),
    );
    final title = textPainter(
      'Draw to unlock',
      _avenir(28, rgb(_text), FontWeight.w600, -.4),
    );
    final top = math.max(
      insets.top + 40,
      grid.centre.dy - grid.spacing * 1.5 - 150,
    );
    kicker.paint(canvas, Offset((size.width - kicker.width) / 2, top));
    title.paint(
      canvas,
      Offset((size.width - title.width) / 2, top + kicker.height + 8),
    );

    // The status under the grid: each new message rises in over 260 ms as the old one fades.
    final statusTop = grid.centre.dy + grid.spacing * 1.5 + 54;
    final old = e.oldStatus;
    if (old != null) {
      final t = _M.clamp((now - e.oldStatusAt) / .14, 0, 1);
      if (t < 1) _drawStatus(canvas, old, statusTop, 1 - _M.inOutQuad(t), size);
    }
    final t = _M.clamp((now - e.statusAt) / (reduced ? .2 : .26), 0, 1);
    final k = reduced ? _M.inOutQuad(t) : _M.out(t);
    _drawStatus(
      canvas,
      e.status,
      statusTop + (reduced ? 0 : 25 * (1 - k)),
      k,
      size,
    );

    final forgot = textPainter(
      'Forgot pattern?',
      _avenir(14, _muted, FontWeight.w500, 0),
    );
    final bottom = math.max(0.0, grid.height - insets.bottom - 26);
    forgot.paint(
      canvas,
      Offset((size.width - forgot.width) / 2, bottom - forgot.height),
    );
  }

  void _drawStatus(
    Canvas canvas,
    PatternLockInputStatus status,
    double y,
    double opacity,
    Size size,
  ) {
    if (opacity <= .001) return;
    final colour = switch (status) {
      PatternLockInputStatus.idle => _muted,
      PatternLockInputStatus.wrong => rgb(PatternLockInput.wrongTone),
      PatternLockInputStatus.right => rgb(PatternLockInput.rightTone),
    };
    final painter = textPainter(
      status.copy,
      _avenir(15, colour, FontWeight.w500, .1),
    );
    final at = Offset((size.width - painter.width) / 2, y);
    paintGroup(
      canvas,
      at & painter.size,
      opacity,
      () => painter.paint(canvas, at),
    );
  }

  /// The pattern's line: through the picked dots, the last one springing in, then the open end.
  bool _linePath(PatternLockInputEngine e, bool reduced) {
    _path.reset();
    final list = e.selected;
    if (list.isEmpty) return false;
    final c = reduced ? 0.0 : e.collapse.value;
    var ax = 0.0, ay = 0.0;
    for (var k = 0; k < list.length; k++) {
      final dot = grid.dots[list[k]];
      var x = dot.dx + (grid.centre.dx - dot.dx) * c;
      var y = dot.dy + (grid.centre.dy - dot.dy) * c;
      if (k == list.length - 1) {
        x += e.snap.x;
        y += e.snap.y;
      }
      if (k == 0) {
        _path.moveTo(x, y);
      } else {
        _path.lineTo(x, y);
      }
      ax = x;
      ay = y;
    }
    final tail = e.tail;
    final dx = tail.x - ax, dy = tail.y - ay;
    if (e.stage == 0 && (e.drawing || math.sqrt(dx * dx + dy * dy) > .8)) {
      // A rubber band: the open end bows back against the way it is moving.
      var bx = -tail.vx * _M.bow;
      var by = -tail.vy * _M.bow;
      final bend = math.sqrt(bx * bx + by * by);
      if (bend > _M.bowMax) {
        bx *= _M.bowMax / bend;
        by *= _M.bowMax / bend;
      }
      _path.quadraticBezierTo(
        (ax + tail.x) / 2 + bx,
        (ay + tail.y) / 2 + by,
        tail.x,
        tail.y,
      );
    }
    return true;
  }

  void _drawLine(
    Canvas canvas,
    PatternLockInputEngine e,
    (double, double, double) tone,
    bool reduced,
  ) {
    if (!_linePath(e, reduced)) return;
    final pulse = e.pulse.value;
    final opacity =
        e.lineAlpha.value * (1 - _M.clamp(e.collapse.value * 1.4, 0, 1));
    if (opacity <= .001) return;
    canvas.drawPath(
      _path,
      _line
        ..color = _c(tone, opacity * .32)
        ..strokeWidth = _M.glowWidth + pulse * 14
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
    );
    canvas.drawPath(
      _path,
      _line
        ..color = _c(tone, opacity * .55)
        ..strokeWidth = 7
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      _path,
      _line
        ..color = Color.fromRGBO(240, 250, 255, .92 * opacity)
        ..strokeWidth = _M.coreWidth + pulse * 2.5
        ..maskFilter = null,
    );
  }

  /// One dot: an idle ring and core, and once hit a springy core, a halo and a ripple.
  void _drawDot(
    Canvas canvas,
    PatternLockInputEngine e,
    int index,
    (double, double, double) tone,
    bool reduced,
    double now,
  ) {
    final hitAt = e.hits[index];
    final age = hitAt == null ? null : now - hitAt;
    final double p;
    if (age == null) {
      p = 0;
    } else if (reduced) {
      p = math.min(1, age * 8);
    } else {
      p = age < 0 ? 0 : 1 - math.exp(-age * 13) * math.cos(age * 21);
    }
    final collapse = e.collapse.value;
    final c = reduced ? 0.0 : collapse;
    final rest = grid.dots[index];
    final x = rest.dx + (grid.centre.dx - rest.dx) * c;
    final y = rest.dy + (grid.centre.dy - rest.dy) * c;
    // The dots fade as the padlock forms out of them.
    final fade = reduced ? collapse : math.min(1.0, e.lock.value * 3);
    final opacity = math.max(0.0, 1 - fade);
    if (opacity <= .001) return;
    final at = Offset(x, y);
    final pulse = e.pulse.value;
    final hit = age != null;

    if (hit) {
      final a = opacity * _M.clamp(p, 0, 1) * (.55 + pulse * .45);
      canvas.drawCircle(
        at,
        15 + pulse * 10,
        _blurFill
          ..color = _c(tone, a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
      );
    }
    final ringAlpha = opacity * (hit ? .45 : 1);
    canvas.drawCircle(
      at,
      22 * (1 - .25 * c),
      _stroke
        ..strokeWidth = 1.2
        ..color = hit
            ? _c(tone, ringAlpha)
            : Color.fromRGBO(232, 240, 255, .13 * ringAlpha),
    );
    if (age != null && age <= .65) {
      final k = math.max(0.0, age) / .65;
      final r = reduced ? 22.0 : 4.5 + (46 - 4.5) * (1 - math.pow(1 - k, 3));
      canvas.drawCircle(
        at,
        r,
        _stroke
          ..strokeWidth = 2
          ..color = _c(tone, opacity * (1 - k) * (1 - k) * .8),
      );
    }
    final coreR = 4.5 + 4.5 * p + pulse * 2.5 * (hit ? 1 : 0);
    const ir = 232.0 / 255, ig = 240.0 / 255, ib = 1.0, ia = .55;
    Color core;
    if (hit) {
      final m = _M.clamp(p, 0, 1);
      core = Color.from(
        alpha: ((ia + (1 - ia) * m) * opacity).clamp(0.0, 1.0),
        red: PatternLockInputColor.channel(ir, tone.$1, m),
        green: PatternLockInputColor.channel(ig, tone.$2, m),
        blue: PatternLockInputColor.channel(ib, tone.$3, m),
      );
    } else {
      core = Color.from(alpha: ia * opacity, red: ir, green: ig, blue: ib);
    }
    canvas.drawCircle(at, coreR, _fill..color = core);
  }

  /// The padlock the dots collapse into: its body grows out of a dot-sized blob and sinks a
  /// little to make room for the shackle, which draws on, then lifts and swings open.
  void _drawPadlock(Canvas canvas, PatternLockInputEngine e, bool reduced) {
    final lock = e.lock.value;
    final opacity = _M.clamp(reduced ? lock : lock * 3, 0, 1);
    if (opacity <= .001) return;
    final k = reduced ? math.min(1.0, lock) : lock;
    const blob = 20.0;
    final w = blob + (66 - blob) * k;
    final h = blob + (54 - blob) * k;
    final body = Rect.fromLTWH(-w / 2, -h / 2 + 14 * k, w, h);
    final radius = math.max(0.0, blob / 2 + (15 - blob / 2) * math.min(1.0, k));
    final shape = RSuperellipse.fromRectAndRadius(
      body,
      Radius.circular(radius),
    );
    final green = rgb(PatternLockInput.rightTone);

    canvas.save();
    canvas.translate(grid.centre.dx, grid.centre.dy);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(radius)),
      _blurFill
        ..color = green.withValues(alpha: .5 * opacity * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 44),
    );

    final shackleEnd = _M.clamp(reduced ? lock : lock * 1.6 - .6, 0, 1);
    if (shackleEnd > 0) {
      final o = reduced ? 0.0 : e.open.value;
      canvas.save();
      canvas.translate(18, -54.0 / 2 + 14 + 3 - 13 * o);
      canvas.rotate(-.32 * o);
      canvas.translate(-18, 0);
      canvas.drawPath(
        _shackle.extractPath(0, _shackle.length * shackleEnd),
        _line
          ..color = green.withValues(alpha: opacity)
          ..strokeWidth = 7.5
          ..maskFilter = null,
      );
      canvas.restore();
    }
    canvas.drawRSuperellipse(
      shape,
      _fill..color = green.withValues(alpha: opacity),
    );
    final checkEnd = _M.clamp(e.check.value, 0, 1);
    if (checkEnd > 0) {
      canvas.translate(0, 14);
      canvas.drawPath(
        _tick.extractPath(0, _tick.length * checkEnd),
        _line
          ..color = rgb(PatternLockInput.background, opacity)
          ..strokeWidth = 5
          ..maskFilter = null,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LockPainter old) =>
      old.grid != grid || old.insets != insets;
}
