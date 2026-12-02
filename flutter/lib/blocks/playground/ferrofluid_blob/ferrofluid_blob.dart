import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FfMetrics;
typedef _T = FfTuning;

/// The block's shader, loaded once.
abstract final class FerrofluidBlobResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/ferrofluid_blob/ferrofluid_blob.frag',
    );
  }();
}

/// A shallow porcelain dish of black ferrofluid under studio light, drawn by one shader. A finger
/// is a magnet: the fluid heaps up under it and a crown of hexagonal spikes rises, leaning toward
/// it and trailing a drag; a second finger raises a second crown, a tap makes the spikes flinch
/// up, and lifting lets them melt back with a wobble.
///
/// [autoPlay] sweeps a magnet over the dish, pulses it, brings in a second one and lets the fluid
/// settle, on a 12 s loop; after a touch the script waits 3.5 s and starts over from rest.
/// Reduce Motion: no script, the fluid flat; a finger still raises a (calm) crown.
class FerrofluidBlob extends StatefulWidget {
  const FerrofluidBlob({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _T.loop;

  @override
  State<FerrofluidBlob> createState() => FerrofluidBlobState();
}

class FerrofluidBlobState extends State<FerrofluidBlob>
    with SingleTickerProviderStateMixin, EngineClock {
  late FfEngine engine = FfEngine(reduced: reducedMotion);
  final _repaint = ValueNotifier(0);
  FfLayout? layout;
  double? _previewBuilt;
  final _ids = <int, int>{};
  int _nextId = 1;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _loadResources();
    _preview();
  }

  /// The block loads its own shader: without this only tests (which preload it) ever draw the art.
  void _loadResources() {
    if (FerrofluidBlobResources.program != null) return;
    FerrofluidBlobResources.load().then(
      (_) {
        if (mounted) _repaint.value++;
      },
      onError: (Object e, StackTrace s) => FlutterError.reportError(
        FlutterErrorDetails(exception: e, stack: s, library: 'ferrofluid_blob'),
      ),
    );
  }

  @override
  void didUpdateWidget(FerrofluidBlob oldWidget) {
    super.didUpdateWidget(oldWidget);
    _preview();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.sim.reduced = reduced;
    _repaint.value++;
  }

  /// A preview is a fresh dish played to the moment in 60 Hz frames.
  void _preview() {
    final t = widget.previewTime;
    if (t == null || t == _previewBuilt) return;
    _previewBuilt = t;
    engine = FfEngine(reduced: false);
    final radius = FfLayout(portWidth, 0).dishR;
    final frames = ((t % _T.loop) * 60).round();
    for (var i = 0; i < frames; i++) {
      engine.step(1 / 60, auto: true, radius: radius);
    }
  }

  /// The width a preview is played at before the first layout (only the dish radius depends on it).
  double get portWidth => layout?.width ?? 393;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || engine.hold > 0 || _ids.isNotEmpty || !engine.sim.settled);

  @override
  void onTick(double now, double dt) {
    final l = layout;
    if (l == null) return;
    engine.sim.reduced = reducedMotion;
    final felt = engine.step(dt, auto: _auto, radius: l.dishR);
    if (felt & _T.eventPulse != 0) {
      HapticFeedback.mediumImpact();
    } else if (felt & _T.eventRise != 0) {
      HapticFeedback.lightImpact();
    }
    _repaint.value++;
  }

  // MARK: touch: every finger is a magnet from the moment it lands.

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    final id = _nextId++;
    _ids[e.pointer] = id;
    engine.touched();
    final (gx, gy) = l.toGround(e.localPosition.dx, e.localPosition.dy);
    engine.sim.touchDown(id, gx, gy, scripted: false);
    wake();
  }

  void _move(PointerMoveEvent e) {
    final l = layout, id = _ids[e.pointer];
    if (l == null || id == null) return;
    engine.hold = _M.userHold;
    final (gx, gy) = l.toGround(e.localPosition.dx, e.localPosition.dy);
    engine.sim.touchMove(id, gx, gy);
  }

  void _up(PointerEvent e) {
    final id = _ids.remove(e.pointer);
    if (id == null) return;
    engine.sim.touchUp(id);
    wake();
  }

  /// The accessibility action: a tap in the middle of the dish.
  void pulseCentre() {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    engine.touched();
    engine.sim
      ..touchDown(0, 0, 0, scripted: false)
      ..touchUp(0);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Semantics(
      label: _M.label,
      hint: 'Double tap to pulse the fluid.',
      onTap: pulseCentre,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: SizedBox.expand(
          child: CustomPaint(
            painter: _Painter(this, padding.top, padding.bottom, _repaint),
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.top, this.bottom, Listenable repaint)
    : super(repaint: repaint);
  final FerrofluidBlobState state;
  final double top, bottom;
  ui.FragmentShader? _shader;
  static final _fill = Paint();
  static final _background = Paint()..color = _M.background;
  static final _title = typeStyle(
    11,
    _M.ink,
    weight: FontWeight.w700,
    kerning: 3,
  );
  static final _subtitle = typeStyle(13, _M.inkSoft, weight: FontWeight.w500);
  static final _hint = typeStyle(
    12,
    _M.inkSoft,
    weight: FontWeight.w500,
    kerning: .3,
  );

  @override
  void paint(Canvas canvas, Size size) {
    var l = state.layout;
    if (l == null || l.width != size.width || l.height != size.height) {
      l = state.layout = FfLayout(size.width, size.height);
      if (state.widget.previewTime != null) {
        state._previewBuilt = null;
        state._preview();
      }
    }
    final rect = Offset.zero & size;
    canvas.drawRect(rect, _background);
    final program = FerrofluidBlobResources.program;
    if (program != null) {
      final a = state.engine.sim.m[0], b = state.engine.sim.m[1];
      final shader = _shader ??= program.fragmentShader();
      shader
        ..setFloat(0, l.cx)
        ..setFloat(1, l.cy)
        ..setFloat(2, size.width < 1 ? 1 : size.width)
        ..setFloat(3, size.height < 1 ? 1 : size.height)
        ..setFloat(4, l.dishR)
        ..setFloat(5, _M.sinE)
        ..setFloat(6, _M.cosE)
        ..setFloat(7, a.x)
        ..setFloat(8, a.y)
        ..setFloat(9, a.field)
        ..setFloat(10, a.spike)
        ..setFloat(11, b.x)
        ..setFloat(12, b.y)
        ..setFloat(13, b.field)
        ..setFloat(14, b.spike)
        ..setFloat(15, a.leanX)
        ..setFloat(16, a.leanY)
        ..setFloat(17, b.leanX)
        ..setFloat(18, b.leanY);
      canvas.drawRect(rect, _fill..shader = shader);
    }

    // The caption over the dish, kept clear of the status bar, and the hint above the home bar.
    final title = textPainter(_M.title, _title);
    final subtitle = textPainter(_M.subtitle, _subtitle);
    title.paint(canvas, Offset(24, top + 22));
    subtitle.paint(canvas, Offset(24, top + 22 + title.height + 5));
    final width = size.width - 48;
    final hint = textPainter(
      _M.hint,
      _hint,
      width: width,
      align: TextAlign.center,
    );
    hint.paint(canvas, Offset(24, size.height - bottom - 26 - hint.height));
  }

  @override
  bool shouldRepaint(_Painter old) => old.top != top || old.bottom != bottom;
}
