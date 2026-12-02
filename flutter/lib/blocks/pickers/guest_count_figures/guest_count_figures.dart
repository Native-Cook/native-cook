import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = GuestCountFiguresMotion;
typedef _A = GuestCountFiguresArt;
typedef _C = GuestCountFiguresControl;

/// The guests step of a stay-booking flow: "Guests — Add up to 4 people, including yourself.", a row of little
/// painted people standing on the floor, a big rolling numeral between − and +, an "Add children" pill, a
/// four-step progress bar and Back / Next. Each guest added hops in with a squash on landing while the group
/// re-centres on a spring; a guest removed crouches, rises and fades. "Add children" folds the big counter into
/// two compact rows (Adults, Children); "Adults only" folds it back.
///
/// [autoPlay] runs a 10 s add-and-remove loop. Touch: tap − / +, tap the pill, or drag sideways on the big
/// numeral (or on a row) to scrub the count, one step every 32 pt; at most 4 people, at least 1 adult, a light
/// haptic on each change. 2 s after the last touch the screen eases back to one adult and the loop restarts.
/// Reduce Motion: a still of 2 adults and 2 children in rows; touches still change the counts, without motion.
class GuestCountFigures extends StatefulWidget {
  const GuestCountFigures({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = GuestCountFiguresMotion.loop;

  @override
  State<GuestCountFigures> createState() => GuestCountFiguresViewState();
}

enum _Grab { none, button, scrubAdults, scrubChildren, pill }

class GuestCountFiguresViewState extends State<GuestCountFigures>
    with SingleTickerProviderStateMixin, EngineClock {
  final sim = GuestCountFiguresSim();
  final frame = GuestCountFiguresFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _GuestPainter(this, _repaint);
  GuestCountFiguresGeo geo = const GuestCountFiguresGeo();

  double _liveUntil = -1;
  int? _pointer;
  _Grab _grab = _Grab.none;
  int _button = _C.none;
  GuestCountFiguresState _start = _M.rest;
  Offset _down = Offset.zero;
  GuestCountFiguresState _semantics = _M.rest;

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The state the screen is heading to.
  GuestCountFiguresState get state => sim.state(now, _auto, reducedMotion);

  @override
  bool get moving =>
      widget.previewTime == null && (_auto || sim.touching || now < _liveUntil);

  @override
  void onReducedMotion(bool reduced) {
    sim.reset();
    _present();
  }

  @override
  void onTick(double now, double dt) => _present();

  @override
  void initState() {
    super.initState();
    _compute();
  }

  void _compute() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.scriptFrame(preview % _M.loop, geo.cx, frame);
    } else {
      sim.frame(now, geo.cx, _auto, reducedMotion, frame);
    }
  }

  void _present() {
    _compute();
    final preview = widget.previewTime;
    var s = state;
    if (preview != null) {
      for (final e in _M.script) {
        if (e.t <= preview % _M.loop) s = e.s;
      }
    }
    if (s != _semantics) {
      _semantics = s;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(GuestCountFigures oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) sim.reset();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _bump() {
    _liveUntil = now + 3.2;
    wake();
  }

  static bool _near(Offset p, double x, double y, double r) =>
      (p - Offset(x, y)).distance <= r;

  _Grab _hit(Offset p, GuestCountFiguresState s) {
    final g = geo;
    _button = _C.none;
    if ((p.dx - g.cx).abs() < 90 && (p.dy - g.pillY).abs() < 26)
      return _Grab.pill;
    if (s.rows) {
      for (final (b, x, y) in [
        (_C.adultMinus, g.rowMinusX, g.rowA),
        (_C.adultPlus, g.rowPlusX, g.rowA),
        (_C.childMinus, g.rowMinusX, g.rowC),
        (_C.childPlus, g.rowPlusX, g.rowC),
      ]) {
        if (_near(p, x, y, 26)) {
          _button = b;
          return _Grab.button;
        }
      }
      if ((p.dy - g.rowA).abs() < 36) return _Grab.scrubAdults;
      if ((p.dy - g.rowC).abs() < 36) return _Grab.scrubChildren;
    } else {
      if (_near(p, g.cx - 120, g.numY, 30)) {
        _button = _C.adultMinus;
        return _Grab.button;
      }
      if (_near(p, g.cx + 120, g.numY, 30)) {
        _button = _C.adultPlus;
        return _Grab.button;
      }
      if ((p.dx - g.cx).abs() < 96 && (p.dy - g.numY).abs() < 70)
        return _Grab.scrubAdults;
    }
    return _Grab.none;
  }

  static int _clampAdults(int n, GuestCountFiguresState s) =>
      n.clamp(1, math.max(1, _M.maxPeople - s.children));
  static int _clampChildren(int n, GuestCountFiguresState s) =>
      n.clamp(0, math.max(0, _M.maxPeople - s.adults));

  void _feel() => HapticFeedback.lightImpact();

  void _apply(GuestCountFiguresState s, int press) {
    if (sim.apply(s, press, now, _auto, reducedMotion)) _feel();
  }

  /// A control pressed (taps and semantic actions).
  void press(int control) {
    if (widget.previewTime != null) return;
    sim.touch(now, _auto, reducedMotion);
    var s = state;
    switch (control) {
      case _C.adultMinus:
        s = s.copyWith(adults: _clampAdults(s.adults - 1, s));
      case _C.adultPlus:
        s = s.copyWith(adults: _clampAdults(s.adults + 1, s));
      case _C.childMinus:
        s = s.copyWith(children: _clampChildren(s.children - 1, s));
      case _C.childPlus:
        s = s.copyWith(children: _clampChildren(s.children + 1, s));
      case _C.pill:
        s = s.rows
            ? s.copyWith(rows: false, children: 0)
            : s.copyWith(rows: true);
    }
    _apply(s, control);
    _bump();
    _present();
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    final s = state;
    _grab = _hit(e.localPosition, s);
    _start = s;
    sim.touching = true;
    sim.touch(now, _auto, reducedMotion);
    _bump();
    _present();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final steps = ((e.localPosition.dx - _down.dx) / 32).truncate();
    var s = state;
    switch (_grab) {
      case _Grab.scrubAdults:
        s = s.copyWith(adults: _clampAdults(_start.adults + steps, s));
        if (sim.apply(s, _C.none, now, _auto, reducedMotion)) {
          _feel();
          _bump();
        }
      case _Grab.scrubChildren:
        s = s.copyWith(children: _clampChildren(_start.children + steps, s));
        if (sim.apply(s, _C.none, now, _auto, reducedMotion)) {
          _feel();
          _bump();
        }
      default:
        sim.touch(now, _auto, reducedMotion);
    }
    _present();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final grab = _grab;
    _grab = _Grab.none;
    if ((e.localPosition - _down).distance < 14 && e is PointerUpEvent) {
      if (grab == _Grab.button) press(_button);
      if (grab == _Grab.pill) press(_C.pill);
    }
    sim.touching = false;
    sim.touch(now, _auto, reducedMotion);
    _bump();
    _present();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final s = _semantics;
    final live = widget.previewTime == null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final g = GuestCountFiguresGeo(
          w: size.width,
          h: size.height,
          top: pad.top,
          bottom: pad.bottom,
        );
        if (g.w != geo.w ||
            g.h != geo.h ||
            g.top != geo.top ||
            g.bottom != geo.bottom) {
          geo = g;
          _compute();
        }
        Widget button(
          double x,
          double y,
          double d,
          String label,
          int control,
          bool enabled,
        ) => Positioned(
          left: x - d / 2,
          top: y - d / 2,
          width: d,
          height: d,
          child: Semantics(
            container: true,
            button: true,
            enabled: enabled,
            label: label,
            onTap: live && enabled ? () => press(control) : null,
            child: const SizedBox.expand(),
          ),
        );
        final total = s.adults + s.children;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Guests. Add up to 4 people, including yourself.',
                  value: '${s.adults} adults, ${s.children} children',
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              if (s.rows) ...[
                button(
                  g.rowMinusX,
                  g.rowA,
                  52,
                  'Remove adult',
                  _C.adultMinus,
                  s.adults > 1,
                ),
                button(
                  g.rowPlusX,
                  g.rowA,
                  52,
                  'Add adult',
                  _C.adultPlus,
                  total < _M.maxPeople,
                ),
                button(
                  g.rowMinusX,
                  g.rowC,
                  52,
                  'Remove child',
                  _C.childMinus,
                  s.children > 0,
                ),
                button(
                  g.rowPlusX,
                  g.rowC,
                  52,
                  'Add child',
                  _C.childPlus,
                  total < _M.maxPeople,
                ),
              ] else ...[
                button(
                  g.cx - 120,
                  g.numY,
                  60,
                  'Remove adult',
                  _C.adultMinus,
                  s.adults > 1,
                ),
                button(
                  g.cx + 120,
                  g.numY,
                  60,
                  'Add adult',
                  _C.adultPlus,
                  total < _M.maxPeople,
                ),
              ],
              Positioned(
                left: g.cx - 90,
                top: g.pillY - 20,
                width: 180,
                height: 40,
                child: Semantics(
                  container: true,
                  button: true,
                  label: s.rows ? 'Adults only' : 'Add children',
                  onTap: live ? () => press(_C.pill) : null,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GuestPainter extends CustomPainter {
  _GuestPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final GuestCountFiguresViewState state;
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _glyph = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _layer = Paint();
  final _shadow = Paint()..shader = _A.shadowShader;

  static final _ink = rgb(0x222222),
      _muted = rgb(0x717171),
      _lineColor = rgb(0xDDDDDD);
  static final _exit = typeStyle(14, _ink, weight: FontWeight.w500);
  static final _title = typeStyle(
    32,
    _ink,
    weight: FontWeight.w600,
    kerning: -.4,
  );
  static final _sub = typeStyle(16, rgb(0x6A6A6A));
  static final _digit = typeStyle(100, _ink, weight: FontWeight.w700);
  static final _row = typeStyle(17, _ink, weight: FontWeight.w500);
  static final _note = typeStyle(14, _muted);
  static final _pillText = typeStyle(15, _ink, weight: FontWeight.w500);
  static final _back = typeStyle(
    16,
    _ink,
    weight: FontWeight.w600,
  ).copyWith(decoration: TextDecoration.underline);
  static final _next = typeStyle(
    16,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w600,
  );

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
  static Color _mix(Color a, Color b, double t) =>
      Color.lerp(a, b, t.clamp(0.0, 1.0))!;

  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double y, {
    bool leading = false,
  }) {
    final p = textPainter(text, style);
    p.paint(canvas, Offset(leading ? x : x - p.width / 2, y - p.height / 2));
  }

  void _fadeIn(Canvas canvas, Rect bounds, double alpha) {
    canvas.saveLayer(
      bounds,
      _layer..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = state.geo, f = state.frame;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0xFCFBF9));
    _header(canvas, g);
    _figures(canvas, g, f);
    _counter(canvas, g, f);
    _footer(canvas, g);
  }

  void _header(Canvas canvas, GuestCountFiguresGeo g) {
    final exit = textPainter('Exit', _exit);
    final ew = exit.width + 28;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(20, g.top + 6, ew, 32),
        const Radius.circular(16),
      ),
      _stroke
        ..color = _lineColor
        ..strokeWidth = 1,
    );
    exit.paint(
      canvas,
      Offset(20 + ew / 2 - exit.width / 2, g.top + 22 - exit.height / 2),
    );
    _text(canvas, 'Guests', _title, g.cx, g.top + 78);
    _text(
      canvas,
      'Add up to 4 people, including yourself.',
      _sub,
      g.cx,
      g.top + 114,
    );
  }

  void _figures(
    Canvas canvas,
    GuestCountFiguresGeo g,
    GuestCountFiguresFrame f,
  ) {
    for (var n = 0; n < f.count; n++) {
      final i = f.index[n], lift = f.lift[n];
      final slot = _M.slot(i);
      final k = f.sx[n] * (1 - math.min(lift / 80, .5));
      final alpha = f.alpha[n] * (1 - math.min(lift / 40, .8));
      _blob(
        canvas,
        f.x[n] + slot * .55,
        g.ground,
        slot * 1.7 * k,
        10,
        .07 * alpha,
      );
      _blob(canvas, f.x[n], g.ground, slot * .9 * k, 7, .22 * alpha);
    }
    for (var n = 0; n < f.count; n++) {
      final i = f.index[n], look = _A.scaleOf(i) * _M.figureScale;
      canvas.save();
      canvas.translate(f.x[n], g.ground - f.lift[n]);
      canvas.scale(f.sx[n] * look, f.sy[n] * look);
      final a = f.alpha[n];
      if (a < .999) {
        _fadeIn(canvas, const Rect.fromLTRB(-30, -130, 30, 4), a);
        canvas.drawPicture(_A.figure(i));
        canvas.restore();
      } else {
        canvas.drawPicture(_A.figure(i));
      }
      canvas.restore();
    }
  }

  void _blob(Canvas canvas, double x, double y, double w, double h, double a) {
    if (w <= 0 || a <= 0) return;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(w / 2, h / 2);
    canvas.drawCircle(
      Offset.zero,
      1,
      _shadow..color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0)),
    );
    canvas.restore();
  }

  /// A digit wheel: the value's neighbours roll past the centre with their alpha and size falling off.
  void _wheel(Canvas canvas, double v, double px, double py, double scale) {
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(px - 80 * scale, py - 64 * scale, 160 * scale, 128 * scale),
    );
    final base = v.floor();
    for (var k = base - 1; k <= base + 2; k++) {
      if (k < 0 || k > 9) continue;
      final o = k - v;
      final a = math.max(0.0, 1 - 1.5 * o.abs());
      if (a <= .001) continue;
      final p = textPainter('$k', _digit);
      canvas.save();
      canvas.translate(px, py + o * 72 * scale);
      final s = scale * (1 - .25 * math.min(1.0, o.abs()));
      canvas.scale(s, s);
      final at = Offset(-p.width / 2, -p.height / 2);
      if (a < .999) {
        _fadeIn(canvas, at & p.size, a);
        p.paint(canvas, at);
        canvas.restore();
      } else {
        p.paint(canvas, at);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _button(
    Canvas canvas,
    double x,
    double y,
    double d,
    bool plus,
    double disabled,
    double press,
  ) {
    canvas.save();
    canvas.translate(x, y);
    final s = 1 - .12 * press;
    canvas.scale(s, s);
    if (press > .001)
      canvas.drawCircle(
        Offset.zero,
        d / 2,
        _fill..color = rgb(0xF2F2F2, press),
      );
    canvas.drawCircle(
      Offset.zero,
      d / 2,
      _stroke
        ..color = _mix(_lineColor, rgb(0xEEEEEE), disabled)
        ..strokeWidth = 1,
    );
    final l = d * .18;
    _glyph
      ..color = _mix(_ink, rgb(0xD2D2D2), disabled)
      ..strokeWidth = d > 40 ? 2 : 1.6;
    canvas.drawLine(Offset(-l, 0), Offset(l, 0), _glyph);
    if (plus) canvas.drawLine(Offset(0, -l), Offset(0, l), _glyph);
    canvas.restore();
  }

  void _counter(
    Canvas canvas,
    GuestCountFiguresGeo g,
    GuestCountFiguresFrame f,
  ) {
    final m = f.m, mc = m.clamp(0.0, 1.0);

    // Adults: the big counter folding into its row.
    _wheel(
      canvas,
      f.adultsV,
      _lerp(g.cx, g.rowNumX, m),
      _lerp(g.numY, g.rowA, m),
      _lerp(1, .17, m),
    );
    final bd = _lerp(44, 36, mc);
    final by = _lerp(g.numY, g.rowA, m);
    _button(
      canvas,
      _lerp(g.cx - 120, g.rowMinusX, m),
      by,
      bd,
      false,
      f.disabled[0],
      f.press[0],
    );
    _button(
      canvas,
      _lerp(g.cx + 120, g.rowPlusX, m),
      by,
      bd,
      true,
      f.disabled[1],
      f.press[1],
    );

    final adults = textPainter('Adults', _row),
        aged = textPainter('Aged 13 or above', _note);
    _text(
      canvas,
      'Adults',
      _row,
      _lerp(g.cx - adults.width / 2, 24, m),
      _lerp(g.top + 468, g.top + 374, m),
      leading: true,
    );
    _text(
      canvas,
      'Aged 13 or above',
      _note,
      _lerp(g.cx - aged.width / 2, 24, m),
      _lerp(g.top + 490, g.top + 396, m),
      leading: true,
    );

    // Divider and the children row.
    final dp = _M.smooth((m - .3) / .5);
    if (dp > .001) {
      canvas.drawLine(
        Offset(24, g.divider),
        Offset(24 + (g.w - 48) * dp, g.divider),
        _stroke
          ..color = rgb(0xEBEBEB)
          ..strokeWidth = 1,
      );
    }
    final ca = _M.smooth((m - .35) / .65);
    if (ca > .001) {
      final faded = ca < .999;
      if (faded) _fadeIn(canvas, Rect.fromLTWH(0, g.rowC - 60, g.w, 120), ca);
      canvas.save();
      canvas.translate(0, 16 * (1 - ca));
      _text(canvas, 'Children', _row, 24, g.top + 452, leading: true);
      _text(canvas, 'Ages 2–12', _note, 24, g.top + 474, leading: true);
      _wheel(canvas, f.childrenV, g.rowNumX, g.rowC, .17);
      _button(
        canvas,
        g.rowMinusX,
        g.rowC,
        36,
        false,
        f.disabled[2],
        f.press[2],
      );
      _button(canvas, g.rowPlusX, g.rowC, 36, true, f.disabled[3], f.press[3]);
      canvas.restore();
      if (faded) canvas.restore();
    }

    // The pill: "Add children" ↔ "Adults only".
    final add = textPainter('Add children', _pillText),
        only = textPainter('Adults only', _pillText);
    final pw = _lerp(add.width, only.width, mc) + 36;
    canvas.save();
    canvas.translate(g.cx, g.pillY);
    final ps = 1 - .08 * f.press[4];
    canvas.scale(ps, ps);
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(-pw / 2, -20, pw, 40),
      const Radius.circular(20),
    );
    if (f.press[4] > .001)
      canvas.drawRRect(pill, _fill..color = rgb(0xF2F2F2, f.press[4]));
    canvas.drawRRect(
      pill,
      _stroke
        ..color = _lineColor
        ..strokeWidth = 1,
    );
    // The labels swap with a short roll: the old one leaves 8 pt up, the new one comes from below.
    final xf = _M.smooth((m - .3) / .4);
    _label(canvas, add, -8 * xf, 1 - xf);
    _label(canvas, only, 8 * (1 - xf), xf);
    canvas.restore();
  }

  void _label(Canvas canvas, TextPainter p, double dy, double alpha) {
    if (alpha <= .001) return;
    final at = Offset(-p.width / 2, dy - p.height / 2);
    if (alpha < .999) {
      _fadeIn(canvas, at & p.size, alpha);
      p.paint(canvas, at);
      canvas.restore();
    } else {
      p.paint(canvas, at);
    }
  }

  void _footer(Canvas canvas, GuestCountFiguresGeo g) {
    final segW = (g.w - 12) / 4;
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * (segW + 4), g.progressY - 2, segW, 4),
        _fill..color = i < 2 ? _ink : rgb(0xE3E3E3),
      );
    }
    _text(canvas, 'Back', _back, 24, g.footY, leading: true);
    final next = Rect.fromLTWH(g.w - 24 - 112, g.footY - 24, 112, 48);
    canvas.drawRRect(
      RRect.fromRectAndRadius(next, const Radius.circular(10)),
      _fill..color = _ink,
    );
    _text(canvas, 'Next', _next, next.center.dx, next.center.dy);
  }

  @override
  bool shouldRepaint(_GuestPainter oldDelegate) => false;
}
