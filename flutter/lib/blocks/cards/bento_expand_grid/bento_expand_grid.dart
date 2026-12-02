import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'engine.dart';
import 'motion.dart';
import 'notes.dart';
import 'scene.dart';

/// A bento of seven field notes on warm paper. Tapping a tile grows it in place into its page
/// while the other tiles are pushed away; the photo becomes the page's header and slides under
/// the text as it scrolls. Dragging the page down shrinks it under the finger; letting go puts it
/// back in its tile. Draws under the system bars and keeps its text clear of them itself.
class BentoExpandGrid extends StatefulWidget {
  const BentoExpandGrid({super.key, this.autoPlay = true, this.previewTime});

  static const loop = BentoMetrics.loop;

  /// Opens a tile, scrolls its page, drags it closed, opens the stat, and starts over.
  final bool autoPlay;

  /// Freezes the autoplay at this many seconds (replayed from t = 0 at 60 Hz).
  final double? previewTime;

  @override
  State<BentoExpandGrid> createState() => BentoExpandGridState();
}

class BentoExpandGridState extends State<BentoExpandGrid>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = BentoEngine();
  late final _scene = BentoScene(engine);
  final _frame = ValueNotifier(0);
  bool _ready = false;

  // The frozen frame for previewTime.
  BentoScene? _previewScene;
  (double, Size, double, double)? _previewKey;

  // Touch.
  int? _pointer;
  Offset _down = Offset.zero;
  int _pressedTile = -1;
  bool _onClose = false, _onPage = false, _paging = false, _moved = false;
  double _closePress = 0;
  VelocityTracker? _tracker;
  int _haptics = 0;

  bool get _previewing => widget.previewTime != null;

  @override
  bool get moving => !_previewing && _ready && engine.moving;

  @override
  void initState() {
    super.initState();
    _ready = BentoPhotos.loaded;
    // The engine learns autoPlay in the first layout.
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
    if (!_ready) {
      BentoPhotos.load().then((_) {
        if (!mounted) return;
        _ready = true;
        _frame.value++;
        wake();
      });
    }
  }

  @override
  void onTick(double now, double dt) {
    var left = dt;
    while (left > 1e-9) {
      final step = math.min(left, 1 / 60);
      engine.step(step);
      _measure(engine, _scene);
      left -= step;
    }
    if (engine.haptics != _haptics) {
      _haptics = engine.haptics;
      HapticFeedback.lightImpact();
    }
    _frame.value++;
  }

  static void _measure(BentoEngine engine, BentoScene scene) {
    final active = engine.active;
    if (active != null) engine.sheetMeasured(scene.sheet(active).height);
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  void didUpdateWidget(BentoExpandGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  void _layout(BentoEngine e, Size size, EdgeInsets padding) {
    e.configure(BentoNote.samples, widget.autoPlay, reducedMotion);
    e.layout(size.width, size.height, padding.top, padding.bottom);
  }

  BentoScene _sceneFor(Size size, EdgeInsets padding) {
    final t = widget.previewTime;
    if (t == null || reducedMotion) {
      return _scene;
    }
    final key = (t, size, padding.top, padding.bottom);
    if (_previewKey != key || _previewScene == null) {
      final e = BentoEngine();
      final s = BentoScene(e);
      _layout(e, size, padding);
      final steps = ((t % BentoMetrics.loop) * 60).round();
      for (var i = 0; i < steps; i++) {
        e.step(1 / 60);
        _measure(e, s);
      }
      _previewScene = s;
      _previewKey = key;
    }
    return _previewScene!;
  }

  // MARK: touch

  void _pointerDown(PointerDownEvent event) {
    if (_previewing || _pointer != null || !_ready) return;
    _pointer = event.pointer;
    _down = event.localPosition;
    _moved = false;
    _paging = false;
    _onClose = false;
    _onPage = false;
    _pressedTile = -1;
    _tracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
    final active = engine.active;
    if (active != null) {
      final f = engine.frame(active);
      final c = _scene.closeCenter(f);
      if ((event.localPosition - c).distance <= 27 && !engine.closing) {
        _onClose = true;
        _closePress = 1;
      } else if (f.rect.contains(event.localPosition)) {
        _onPage = true;
      }
    } else {
      for (var i = 0; i < engine.rects.length; i++) {
        if (engine.rects[i].contains(event.localPosition)) {
          _pressedTile = i;
          engine.press(i, true);
        }
      }
    }
    _frame.value++;
    wake();
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _tracker?.addPosition(event.timeStamp, event.localPosition);
    final d = event.localPosition - _down;
    if (d.distance > 10 && !_moved) {
      _moved = true;
      if (_pressedTile >= 0) engine.press(_pressedTile, false);
      if (_onClose) _closePress = 0;
    }
    if (_onPage && (_paging || d.distance >= 5)) {
      _paging = true;
      engine.pageDragChanged(d.dx, d.dy);
    }
    _frame.value++;
    wake();
  }

  void _pointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final d = event.localPosition - _down;
    if (_paging) {
      final v = _tracker!.getVelocity().pixelsPerSecond;
      engine.pageDragEnded(d.dy, v.dx, v.dy);
    } else if (_onClose && !_moved) {
      engine.close();
    } else if (_pressedTile >= 0) {
      engine.press(_pressedTile, false);
      if (!_moved) engine.tapTile(_pressedTile);
    }
    _closePress = 0;
    _pressedTile = -1;
    _paging = false;
    _frame.value++;
    wake();
  }

  void _pointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_paging) engine.pageDragCancelled();
    if (_pressedTile >= 0) engine.press(_pressedTile, false);
    _closePress = 0;
    _pressedTile = -1;
    _paging = false;
    _frame.value++;
    wake();
  }

  // MARK: build

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _layout(engine, size, padding);
        final active = engine.active;
        return Semantics(
          container: true,
          label: 'Slow crafts, seven field notes',
          hint: 'Tap a note to open it; drag its page down to close it',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerCancel,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Painter(this, size, padding),
                    isComplex: true,
                  ),
                ),
                if (!_previewing && active == null)
                  for (var i = 0; i < engine.rects.length; i++)
                    Positioned.fromRect(
                      rect: engine.rects[i],
                      child: Semantics(
                        button: true,
                        label: engine.notes[i].face.kind == BentoFaceKind.photo
                            ? '${engine.notes[i].kicker}: ${engine.notes[i].title}'
                            : engine.notes[i].title,
                        onTap: () {
                          engine.tapTile(i);
                          wake();
                        },
                        child: const SizedBox.expand(),
                      ),
                    ),
                if (!_previewing && active != null)
                  Positioned.fromRect(
                    rect: Rect.fromCircle(
                      center: _scene.closeCenter(engine.frame(active)),
                      radius: 19,
                    ),
                    child: Semantics(
                      button: true,
                      label: 'Close',
                      onTap: () {
                        engine.close();
                        wake();
                      },
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.size, this.padding) : super(repaint: state._frame);

  final BentoExpandGridState state;
  final Size size;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size _) {
    final scene = state._sceneFor(size, padding);
    scene.paint(canvas, closePress: state._closePress);
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.size != size || old.padding != padding || old.state != state;
}
