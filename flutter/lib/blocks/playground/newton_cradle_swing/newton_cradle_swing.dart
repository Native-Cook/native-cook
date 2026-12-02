import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = NewtonCradleSwingMotion;

/// Newton Cradle Swing — "Desk Toys · Momentum": a chrome Newton's cradle on a walnut desk under a
/// lamp. Pull a ball (or two, three…) out and let go: the swing passes through the still balls,
/// one collision every half period, a light click each time, 3 % of the swing lost per hit.
///
/// The room, the frame and one ball are rendered once; each frame draws five balls, ten strings
/// and five contact shadows. The motion is a folded pendulum: analytic in autoPlay (loop = 8 s),
/// integrated under the finger.
///
/// Modes: 0 loop · 1 finger on a ball · 2 free swing · 3 easing back to rest before the loop
/// restarts (2 s after the last touch, 0.9 s ease-in-out) · 4 reduced motion's gentle return.
class NewtonCradleSwing extends StatefulWidget {
  const NewtonCradleSwing({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the 8 s demo: pull ball 1, release, five seconds of swinging, settle.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [NewtonCradleSwingMotion.loop]).
  final double? previewTime;

  static const loop = NewtonCradleSwingMotion.loop;

  @override
  State<NewtonCradleSwing> createState() => NewtonCradleSwingState();
}

/// What one frame shows.
class NewtonCradleSwingFrame {
  final angles = List<double>.filled(NewtonCradleSwingMotion.balls, 0);
  double finger = 0;
  double energy = 0;

  /// kind × 1000 + collisions (kind: 0 ready, 1 pulling back, 2 swinging).
  int status = 0;

  /// Nothing moves and no ball is held.
  bool idle = true;

  /// The loop's frame at loop time [t].
  void loopAt(double t) {
    final kind = t < 1.2 || t > 7.05
        ? 0
        : t < 2
        ? 1
        : 2;
    _M.ballAngles(_M.loopPsi(t), 1, angles);
    finger = _M.loopFinger(t);
    energy = _M.loopEnergy(t);
    status = kind * 1000 + _M.loopHits(t);
    idle = false;
  }
}

class NewtonCradleSwingState extends State<NewtonCradleSwing>
    with SingleTickerProviderStateMixin, EngineClock {
  static const _returnAfter = 2.0;
  static const _returnFor = .9;

  final _repaint = ValueNotifier(0);
  final frame = NewtonCradleSwingFrame();
  final _preview = NewtonCradleSwingFrame();
  NewtonCradleSwingGeo? geo;

  double? _loopStart;
  int? mode;
  NewtonCradleSwingSim sim = NewtonCradleSwingSim();

  /// The finger: ball, last ψ, ψ', last time.
  int _grabBall = -1;
  double _grabPsi = 0, _grabVel = 0, _grabTime = 0;
  bool _touching = false;
  double _lastTouch = 0;
  double _backAt = 0, _backPsi = 0;

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The frame on screen.
  NewtonCradleSwingFrame get shown {
    final preview = widget.previewTime;
    if (preview == null) return frame;
    var t = preview % _M.loop;
    if (t < 0) t += _M.loop;
    _preview.loopAt(t);
    return _preview;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  void _reset() {
    mode = null;
    _loopStart = null;
    sim = NewtonCradleSwingSim();
    _grabBall = -1;
    _touching = false;
    _M.ballAngles(0, 1, frame.angles);
    frame
      ..finger = 0
      ..energy = 0
      ..status = 0
      ..idle = true;
  }

  @override
  void didUpdateWidget(NewtonCradleSwing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _reset();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || _touching || mode == 1 || !frame.idle || mode == null);

  @override
  void onTick(double now, double dt) {
    _step(now, math.min(dt, 1 / 30));
    _repaint.value++;
  }

  void _step(double t0, double dt) {
    final auto = _auto, reduced = reducedMotion;
    _loopStart ??= t0;
    mode ??= auto ? 0 : 2;
    switch (mode) {
      case 0:
        frame.loopAt((t0 - _loopStart!) % _M.loop);
      case 1:
        _M.ballAngles(sim.psi, sim.n, frame.angles);
        frame
          ..finger = 0
          ..energy = math.min(1, sim.psi.abs() / _M.pull)
          ..status = 1000
          ..idle = false;
      default:
        if (mode == 4) {
          sim.psi = _backPsi * (1 - _M.easeInOut(_M.seg(t0 - _backAt, 0, .5)));
          sim.vel = 0;
        } else if (_M.step(sim, dt) && !reduced) {
          HapticFeedback.lightImpact();
        }
        var shownPsi = sim.psi;
        var amp = sim.amplitude;
        if (mode == 3) {
          final k = _M.easeInOut(_M.seg(t0 - _backAt, 0, _returnFor));
          shownPsi *= 1 - k;
          amp *= 1 - k;
          if (k >= 1) {
            mode = 0;
            _loopStart = t0;
            shownPsi = 0;
          }
        } else if (mode == 2 && auto && t0 - _lastTouch > _returnAfter) {
          mode = 3;
          _backAt = t0;
          _backPsi = sim.psi;
        }
        final still = amp < .004 && shownPsi == 0 && !_touching;
        _M.ballAngles(shownPsi, sim.n, frame.angles);
        frame
          ..finger = 0
          ..energy = math.min(1, amp / _M.pull)
          ..status = amp < .004 ? 0 : 2000 + math.min(999, sim.hits)
          ..idle = !auto && still;
        if (mode == 0) frame.loopAt(0);
    }
  }

  /// The finger's angle around ball i's pivot, folded onto the side it pulls toward.
  (double, int) _pull(NewtonCradleSwingGeo g, int i, Offset p) {
    final theta = math.atan2(p.dx - g.xs[i], p.dy - g.pivotY);
    final left = p.dx < g.xs[i];
    return left
        ? (math.min(0.0, _M.rubberBand(theta)), i + 1)
        : (math.max(0.0, _M.rubberBand(theta)), _M.balls - i);
  }

  double _seconds(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _touching) return;
    final g = geo;
    if (g == null) return;
    _touching = true;
    final p = e.localPosition, a = frame.angles;
    var best = -1;
    var bestD = g.r * 2.4;
    for (var i = 0; i < _M.balls; i++) {
      final d =
          (p -
                  Offset(
                    g.xs[i] + g.l * math.sin(a[i]),
                    g.pivotY + g.l * math.cos(a[i]),
                  ))
              .distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    wake();
    if (best < 0) return;
    final q = _pull(g, best, p);
    _grabBall = best;
    _grabPsi = q.$1;
    _grabVel = 0;
    _grabTime = _seconds(e);
    sim = NewtonCradleSwingSim(psi: q.$1, n: q.$2);
    mode = 1;
    HapticFeedback.selectionClick();
    wake();
  }

  void _move(PointerMoveEvent e) {
    final g = geo;
    if (!_touching || _grabBall < 0 || g == null) return;
    final q = _pull(g, _grabBall, e.localPosition);
    final t = _seconds(e);
    final dt = math.max(1 / 120, t - _grabTime);
    final v = .65 * _grabVel + .35 * (q.$1 - _grabPsi) / dt;
    _grabPsi = q.$1;
    _grabVel = v;
    _grabTime = t;
    sim = NewtonCradleSwingSim(psi: q.$1, vel: v, n: q.$2);
    wake();
  }

  void _up(PointerEvent e) {
    if (!_touching) return;
    _touching = false;
    if (_grabBall < 0) return;
    _grabBall = -1;
    _lastTouch = now;
    if (reducedMotion) {
      _backAt = now;
      _backPsi = sim.psi;
      mode = 4;
    } else {
      sim = NewtonCradleSwingSim(
        psi: sim.psi,
        vel: _grabVel.clamp(-6.0, 6.0),
        n: sim.n,
      );
      mode = 2;
    }
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth, h = constraints.maxHeight;
        if (geo == null || !geo!.same(w, h)) geo = NewtonCradleSwingGeo(w, h);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Semantics(
            label: "Newton's cradle. Pull a sphere sideways and let go.",
            child: CustomPaint(
              size: Size(w, h),
              painter: _Painter(this, geo!, padding, dpr, _repaint),
            ),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.geo, this.insets, this.dpr, Listenable repaint)
    : super(repaint: repaint);

  final NewtonCradleSwingState state;
  final NewtonCradleSwingGeo geo;
  final EdgeInsets insets;
  final double dpr;

  static NewtonCradleSwingArt? _art;

  static const _background = 0x120E0B;
  static const _ink = 0xF3EBE1;
  static const _inkSoft = 0xAB9B8B;
  static const _cardH = 104.0;
  static const _statusWords = ['Ready', 'Pulling back', 'Swinging'];

  static String _statusText(int code) {
    final kind = code ~/ 1000, hits = code % 1000;
    if (kind == 2 && hits > 0) {
      return '$hits ${hits == 1 ? 'collision' : 'collisions'}';
    }
    return _statusWords[kind];
  }

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    var art = _art;
    if (art == null || art.geo != geo || art.dpr != dpr) {
      art?.dispose();
      art = _art = NewtonCradleSwingArt(geo, dpr);
    }
    final f = state.shown;
    final w = size.width, h = size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_background));
    art.draw(canvas, f.angles, f.finger);

    // Header.
    var y = insets.top + 18;
    final eyebrow = textPainter(
      'DESK TOYS',
      typeStyle(11, rgb(0xD2B48F), weight: FontWeight.w700, kerning: 2.4),
    );
    eyebrow.paint(canvas, Offset(24, y));
    y += eyebrow.height + 4;
    final title = textPainter(
      'Momentum',
      typeStyle(34, rgb(_ink), weight: FontWeight.w700, kerning: -.6),
    );
    title.paint(canvas, Offset(24, y));
    y += title.height + 4;
    textPainter(
      'Five chrome spheres on a steel frame',
      typeStyle(15, rgb(_inkSoft), weight: FontWeight.w500),
    ).paint(canvas, Offset(24, y));

    // Card.
    final bottom = math.max(insets.bottom, 12.0);
    final cardTop = math.min(geo.baseBottom + 28, h - bottom - 40 - _cardH);
    _card(canvas, Rect.fromLTWH(20, cardTop, w - 40, 0), f);

    // Hint.
    final hint = textPainter(
      'Pull a sphere and let go · grab two for a double',
      typeStyle(12, rgb(_ink, .5), weight: FontWeight.w500),
      width: w - 48,
      align: TextAlign.center,
    );
    hint.paint(canvas, Offset(24, h - bottom - 14 - hint.height));
    canvas.restore();
  }

  void _card(Canvas canvas, Rect top, NewtonCradleSwingFrame f) {
    final label = typeStyle(
      11,
      rgb(_inkSoft),
      weight: FontWeight.w600,
      kerning: 1.4,
    );
    final session = textPainter('SESSION', label);
    final status = textPainter(
      _statusText(f.status),
      typeStyle(17, rgb(_ink), weight: FontWeight.w600, tabular: true),
      maxLines: 1,
    );
    final energyLabel = textPainter('ENERGY', label);
    final footer = textPainter(
      'Period 1.02 s · 3 % lost at each collision',
      typeStyle(13, rgb(_inkSoft), weight: FontWeight.w500, tabular: true),
      maxLines: 1,
    );
    final leftH = session.height + 6 + status.height;
    final rightH = energyLabel.height + 6 + 8 + 6;
    final height = 16 + math.max(leftH, rightH) + 12 + footer.height + 16;
    final rect = Rect.fromLTWH(top.left, top.top, top.width, height);
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(20),
    );

    // Shadows under an opaque backing.
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 14)),
      _fill
        ..color = rgb(0, .32)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 1)),
      _fill
        ..color = rgb(0, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .75),
    );
    _fill.maskFilter = null;
    canvas.drawRSuperellipse(shape, _fill..color = rgb(_background));
    canvas.drawRSuperellipse(
      shape,
      _fill..color = const Color.fromRGBO(22, 15, 11, .78),
    );
    // Top sheen and hairline.
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        rect.deflate(.5),
        const Radius.circular(19.5),
      ),
      _stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          Offset(rect.center.dx, rect.top + rect.height * .06),
          [rgb(0xFFF0DE, .08), rgb(0xFFF0DE, 0)],
        ),
    );
    _stroke.shader = null;
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        rect.deflate(.25),
        const Radius.circular(19.75),
      ),
      _stroke
        ..strokeWidth = .5
        ..color = rgb(0xFFE8CE, .14),
    );

    final colW = (rect.width - 40 - 16) / 2;
    final x0 = rect.left + 20, x1 = x0 + colW + 16;
    var y = rect.top + 16;
    session.paint(canvas, Offset(x0, y));
    status.paint(canvas, Offset(x0, y + session.height + 6));
    energyLabel.paint(canvas, Offset(x1, y));
    final bar = Rect.fromLTWH(x1, y + energyLabel.height + 6 + 8, colW, 6);
    final capsule = RRect.fromRectAndRadius(bar, const Radius.circular(3));
    canvas.drawRRect(capsule, _fill..color = rgb(0xFFF0DE, .1));
    final e = math.max(.001, f.energy);
    canvas.save();
    canvas.clipRRect(capsule);
    canvas.drawRRect(
      RRect.fromRectXY(
        Rect.fromLTWH(bar.left, bar.top, bar.width * e, bar.height),
        3 * e,
        3,
      ),
      _fill..color = rgb(0xE7C49B),
    );
    canvas.restore();
    y += math.max(leftH, rightH) + 12;
    footer.paint(canvas, Offset(x0, y));
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.geo != geo || old.insets != insets || old.dpr != dpr;
}
