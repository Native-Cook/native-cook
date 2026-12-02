import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = DotMatrixWidgetsMotion;

/// Tiles, an invented launcher: a map strip, a weather tile, four icons and a dot-matrix calendar
/// over a blue drafting grid. The loop folds the widgets away and pops them back one by one in 3D
/// while the calendar's streak lights day by day. A drag tilts the whole board (and pauses the
/// film); 2 s after the finger lifts the tilt has died away and the film carries on.
class DotMatrixWidgets extends StatefulWidget {
  const DotMatrixWidgets({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [DotMatrixWidgetsMotion.loop]).
  final double? previewTime;

  @override
  State<DotMatrixWidgets> createState() => DotMatrixWidgetsState();
}

class DotMatrixWidgetsState extends State<DotMatrixWidgets>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = DotMatrixWidgetsPainter(this, _repaint);

  bool touching = false;
  double _phaseAnchor = 0, _clockAnchor = 0;
  double? _released;
  double _heldX = 0, _heldY = 0;
  Offset _start = Offset.zero;
  int? _pointer;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.art.drop();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.art.drop();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DotMatrixWidgets oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) _endTouch();
    _repaint.value++;
  }

  bool get _plays => widget.autoPlay && !reducedMotion;

  /// The film's time, 0 <= clock < loop. It stands still under the finger and for 2 s after.
  double get clock {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (!_plays) return 0;
    final released = _released;
    final t =
        _phaseAnchor +
        (touching
            ? 0
            : math.max(0.0, now - _clockAnchor - (released == null ? 0 : 2)));
    return t % _M.loop;
  }

  /// The board's tilt in degrees (x rotation, y rotation).
  (double, double) get tilt {
    if (reducedMotion || widget.previewTime != null) return (0, 0);
    final released = _released;
    final k = touching
        ? 1.0
        : (released == null ? 0.0 : _M.tiltLeft(now - released));
    return (_heldX * k, _heldY * k);
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    final released = _released;
    return _plays || touching || (released != null && now - released < 2);
  }

  @override
  void onTick(double now, double dt) => _repaint.value++;

  void _down(PointerDownEvent event) {
    if (reducedMotion || widget.previewTime != null || _pointer != null) return;
    _pointer = event.pointer;
    _start = event.localPosition;
    _phaseAnchor = clock;
    touching = true;
    _released = null;
    _heldX = 0;
    _heldY = 0;
    HapticFeedback.selectionClick();
    wake();
    _repaint.value++;
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer || !touching) return;
    final d = event.localPosition - _start;
    final held = _M.heldTilt(d.dx, d.dy);
    _heldX = held.$1;
    _heldY = held.$2;
    _repaint.value++;
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _endTouch();
  }

  void _endTouch() {
    _pointer = null;
    if (!touching) return;
    touching = false;
    _clockAnchor = now;
    _released = now;
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    _painter.insets = MediaQuery.paddingOf(context);
    return Semantics(
      label:
          'Tiles home screen: a map, weather, four app icons and an October calendar',
      hint: 'Drag to tilt the widgets',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: ExcludeSemantics(
          child: CustomPaint(painter: _painter, size: Size.infinite),
        ),
      ),
    );
  }
}

/// Paints the screen: the static backdrop and type, then the board under its tilt, each tile under
/// its own fold.
class DotMatrixWidgetsPainter extends CustomPainter {
  DotMatrixWidgetsPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final DotMatrixWidgetsState state;
  final art = DotMatrixWidgetsArt();
  EdgeInsets insets = EdgeInsets.zero;

  final _board = Matrix4.identity();
  final _tile = Matrix4.identity();
  final _temp = Matrix4.identity();
  final _layer = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    art.prepare(size, insets);
    final layout = art.layout!;
    canvas.drawPicture(art.backdrop!);

    final clock = state.clock;
    final (tx, ty) = state.tilt;
    final tilted = tx != 0 || ty != 0;
    canvas.save();
    if (tilted) {
      project(
        _board,
        _temp,
        size.width,
        size.height,
        rx: tx,
        ry: ty,
        distance: 900,
      );
      canvas.transform(_board.storage);
    }
    for (var n = 0; n < _M.tiles; n++) {
      final s = _M.shown(n, clock);
      final opacity = (s * 2.5).clamp(0.0, 1.0);
      if (opacity <= 0) continue;
      final rect = layout.tile(n);
      canvas.save();
      canvas.translate(rect.left, rect.top);
      if (s != 1) {
        project(
          _tile,
          _temp,
          rect.width,
          rect.height,
          rx: 40 * (1 - s),
          ry: -22 * (1 - s),
          scale: .2 + .8 * s,
          rise: 40 * (1 - s.clamp(0.0, 1.0)),
          distance: 700,
        );
        canvas.transform(_tile.storage);
      }
      final layered = opacity < 1;
      if (layered) {
        _layer.color = Color.fromRGBO(255, 255, 255, opacity);
        canvas.saveLayer(Offset.zero & rect.size, _layer);
      }
      if (n == 0) {
        art.paintCalendar(canvas, rect.size, clock);
      } else {
        canvas.drawPicture(art.tile(n));
      }
      if (layered) canvas.restore();
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DotMatrixWidgetsPainter oldDelegate) => false;
}

/// SwiftUI's projection geometry effect, flattened to a 2D projective map as `ProjectionTransform`
/// does: perspective, then rise, x rotation, y rotation and scale, all about the view's centre.
void project(
  Matrix4 out,
  Matrix4 temp,
  double w,
  double h, {
  double rx = 0,
  double ry = 0,
  double scale = 1,
  double rise = 0,
  required double distance,
}) {
  out
    ..setIdentity()
    ..setTranslationRaw(w / 2, h / 2, 0);
  temp
    ..setIdentity()
    ..setEntry(3, 2, -1 / distance);
  out.multiply(temp);
  temp
    ..setIdentity()
    ..setTranslationRaw(0, rise, 0);
  out.multiply(temp);
  temp
    ..setIdentity()
    ..setRotationX(rx * math.pi / 180);
  out.multiply(temp);
  temp
    ..setIdentity()
    ..setRotationY(ry * math.pi / 180);
  out.multiply(temp);
  temp
    ..setIdentity()
    ..setEntry(0, 0, scale)
    ..setEntry(1, 1, scale);
  out.multiply(temp);
  temp
    ..setIdentity()
    ..setTranslationRaw(-w / 2, -h / 2, 0);
  out.multiply(temp);
  final m = out.storage;
  m[2] = 0;
  m[6] = 0;
  m[14] = 0;
  m[8] = 0;
  m[9] = 0;
  m[11] = 0;
  m[10] = 1;
}
