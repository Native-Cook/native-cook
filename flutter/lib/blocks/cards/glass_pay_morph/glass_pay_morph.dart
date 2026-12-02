import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'driver.dart';
import 'face.dart';
import 'motion.dart';

typedef _M = GlassPayMorphMotion;

const _dir = 'lib/blocks/cards/glass_pay_morph';

/// The page and glass shader, loaded once.
abstract final class GlassPayMorphResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset('$_dir/glass_pay_morph.frag');
  }
}

/// A frosted pay card over a navy page lit by an amber and a red disc: the card condenses into a
/// glass pill while the lights dock as the wallet's mark, pays with a pulse, and turns back over.
/// Tap the card to pay, drag it up or down to scrub the morph, sideways to tilt it, or drag a
/// light. Page, glass and lights are one fragment shader drawn twice (behind and over the print).
class GlassPayMorph extends StatefulWidget {
  const GlassPayMorph({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [GlassPayMorphMotion.loop]).
  final double? previewTime;

  @override
  State<GlassPayMorph> createState() => _GlassPayMorphState();
}

class _GlassPayMorphState extends State<GlassPayMorph>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = GlassPayMorphDriver();
  final _frame = ValueNotifier(0);
  late final _painter = _GlassPayMorphPainter(this, _frame);
  final restScene = GlassPayMorphScene(), paidScene = GlassPayMorphScene();
  GlassPayMorphScene scene = GlassPayMorphScene();
  double scale = 1, dy = 0, top = 0, dpr = 1;
  Size size = Size.zero;
  double _paidFrom = 0, _paidTo = 0, _paidAt = -1;
  VelocityTracker? _tracker;
  int? _pointer;
  Offset _start = Offset.zero;

  @override
  void initState() {
    super.initState();
    _M.sceneAt(0, restScene);
    _M.sceneAt(_M.paidHold, paidScene);
    driver.onEvent = _buzz;
    _sync();
    if (!GlassPayMorphResources.ready) {
      GlassPayMorphResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _frame.value++;

  void _buzz(int event) {
    switch (event) {
      case 1:
        HapticFeedback.mediumImpact();
      case 2:
        HapticFeedback.heavyImpact();
      case 3:
        HapticFeedback.selectionClick();
      default:
        HapticFeedback.lightImpact();
    }
  }

  /// Works out the scene shown without a tick (preview, reduced motion, first frame).
  void _sync() {
    final t = widget.previewTime;
    if (t != null) {
      scene = _M.sceneAt(t, driver.scene);
    } else if (reducedMotion) {
      scene = restScene;
    } else {
      scene = _M.sceneAt(driver.time, driver.scene, driver.mods);
    }
  }

  double get paid {
    if (_paidAt < 0) return _paidTo;
    final t = _M.clamp01((now - _paidAt) / .22);
    final k = t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
    return _paidFrom + (_paidTo - _paidFrom) * k;
  }

  @override
  void didUpdateWidget(GlassPayMorph old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      driver.reset();
      _sync();
      wake();
      _frame.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reset();
    _paidFrom = _paidTo = 0;
    _paidAt = -1;
    _sync();
    _frame.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (reducedMotion) return _paidAt >= 0;
    return widget.autoPlay || driver.busy || driver.fingerDown;
  }

  @override
  void onTick(double now, double dt) {
    if (reducedMotion) {
      if (_paidAt >= 0 && now - _paidAt >= .22) {
        _paidFrom = _paidTo;
        _paidAt = -1;
      }
    } else if (widget.previewTime == null) {
      scene = driver.frame(now, dt, widget.autoPlay);
    }
    _frame.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _painter.drop();
    _frame.dispose();
    super.dispose();
  }

  void _togglePaid() {
    final current = paid;
    _paidFrom = current;
    _paidTo = current > .5 ? 0 : 1;
    _paidAt = now;
    wake();
  }

  Offset _design(Offset p) => Offset(p.dx / scale, (p.dy - dy) / scale);

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    if (reducedMotion) return;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    final p = _design(e.localPosition);
    driver.begin(p.dx, p.dy, now);
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || reducedMotion) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
    final d = (e.localPosition - _start) / scale;
    driver.move(d.dx, d.dy, v.dx / scale, v.dy / scale, now);
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (reducedMotion) {
      _togglePaid();
      return;
    }
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
    _tracker = null;
    driver.end(v.dx / scale, v.dy / scale, now);
    wake();
  }

  void _action() {
    if (widget.previewTime != null) return;
    if (reducedMotion) {
      _togglePaid();
    } else {
      driver.toggle(now);
      wake();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    dpr = media.devicePixelRatio;
    return ColoredBox(
      color: const Color(0xFF1B2135),
      child: LayoutBuilder(
        builder: (context, box) {
          size = box.biggest;
          scale = size.width / 402;
          dy = (size.height - 874 * scale) / 2;
          top = (media.padding.top - dy) / scale;
          return Semantics(
            container: true,
            button: true,
            label:
                'Solune card ending 4417. Hold near reader, or tap the card to pay.',
            hint: 'Pays with the card, or shows the card again after paying.',
            onTap: _action,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: ClipRect(
                child: CustomPaint(painter: _painter, size: size),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GlassPayMorphPainter extends CustomPainter {
  _GlassPayMorphPainter(this.state, Listenable frame) : super(repaint: frame);
  final _GlassPayMorphState state;
  ui.FragmentShader? _back, _front;
  final _paint = Paint();
  final _layer = Paint();
  final _inverse = Float64List(9);
  final face = GlassPayMorphFace();

  void drop() {
    _back?.dispose();
    _front?.dispose();
    _back = _front = null;
  }

  void _uniforms(ui.FragmentShader sh, GlassPayMorphScene s, double layer) {
    var i = 0;
    void set(double v) => sh.setFloat(i++, v);
    set(1 / (state.dpr * state.scale));
    set(1);
    for (var j = 0; j < 2; j++) {
      final trail = j == 0 ? s.a : s.rd;
      for (var k = 0; k < _M.trail; k++) {
        set(trail[k * 3]);
        set(trail[k * 3 + 1]);
        set(trail[k * 3 + 2]);
        set(0);
      }
    }
    final bothFront = (1 - s.frostA) * (1 - s.frostR);
    set(s.frostA);
    set(s.frostR);
    set(s.dock);
    set(18 * bothFront);
    _M.cardInverse(s, _inverse);
    for (var k = 0; k < 9; k++) {
      set(_inverse[k]);
    }
    set(s.w / 2);
    set(s.h / 2);
    set(s.r);
    set(s.tint);
    set(s.flash);
    set(s.bright);
    set(s.sheen);
    set(s.glint);
    final tn = s.turn.abs();
    set(s.crawl);
    set(tn > 35 && tn < 145 ? math.sin((tn - 35) / 110 * math.pi) : 0);
    set(.35);
    set(1);
    set(layer);
    set(0);
  }

  void _scene(Canvas canvas, Size size, GlassPayMorphScene s) {
    final program = GlassPayMorphResources.program;
    final sc = state.scale;
    if (program != null) {
      final back = _back ??= program.fragmentShader();
      _uniforms(back, s, 0);
      _paint
        ..color = const Color(0xFFFFFFFF)
        ..shader = back;
      canvas.drawRect(
        Rect.fromLTWH(0, -state.dy / sc, 402, size.height / sc),
        _paint,
      );
    }
    if (s.face > .003 && s.turn.abs() < 90) face.paint(canvas, s);
    if (program != null) {
      var x0 = double.infinity, y0 = double.infinity;
      var x1 = -double.infinity, y1 = -double.infinity;
      for (var j = 0; j < 2; j++) {
        final trail = j == 0 ? s.a : s.rd;
        if ((j == 0 ? s.frostA : s.frostR) >= .999) continue;
        for (var k = 0; k < _M.trail; k++) {
          final r = trail[k * 3 + 2] + 3;
          x0 = math.min(x0, trail[k * 3] - r);
          y0 = math.min(y0, trail[k * 3 + 1] - r);
          x1 = math.max(x1, trail[k * 3] + r);
          y1 = math.max(y1, trail[k * 3 + 1] + r);
        }
      }
      if (x1 > x0) {
        final front = _front ??= program.fragmentShader();
        _uniforms(front, s, 1);
        _paint
          ..color = const Color(0xFFFFFFFF)
          ..shader = front;
        canvas.drawRect(Rect.fromLTRB(x0, y0, x1, y1), _paint);
      }
    }
    face.paintPulse(canvas, s);
    face.paintChrome(canvas, s, state.top);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(0, state.dy);
    canvas.scale(state.scale);
    _scene(canvas, size, state.scene);
    if (state.reducedMotion && state.widget.previewTime == null) {
      final k = state.paid;
      if (k > .001) {
        canvas.saveLayer(
          null,
          _layer..color = Color.fromRGBO(255, 255, 255, math.min(1, k)),
        );
        _scene(canvas, size, state.paidScene);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassPayMorphPainter old) => false;
}
