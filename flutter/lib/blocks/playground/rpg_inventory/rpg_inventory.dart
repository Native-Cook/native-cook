import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'engine.dart';
import 'model.dart';
import 'painter.dart';
import 'resources.dart';

/// The original chapter, inventory and live-liquid equip carousel.
class RpgInventory extends StatefulWidget {
  const RpgInventory({super.key, this.autoPlay = false, this.previewTime});
  static const loop = rpgInventoryLoop;
  final bool autoPlay;

  /// Deterministic source time, in seconds. A whole period is the resting frame.
  final double? previewTime;
  static Future<void> loadResources() async {
    await RpgResources.load();
  }

  @override
  State<RpgInventory> createState() => _RpgInventoryState();
}

class _RpgInventoryState extends State<RpgInventory>
    with SingleTickerProviderStateMixin, EngineClock<RpgInventory> {
  late RpgEngine _engine;
  RpgRenderer? _renderer;
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;
  double _clockOrigin = 0, _scale = 1;
  Object? _previewFrame;
  int? _pointer;
  Offset _down = Offset.zero;
  bool _dragging = false, _mayPan = false;
  double _lastX = 0, _lastAt = 0, _velocity = 0;

  RpgEngine _newEngine() => RpgEngine(
    onLand: () {
      HapticFeedback.lightImpact();
    },
  );
  @override
  void initState() {
    super.initState();
    _engine = _newEngine();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        if (_foreground) wake();
      },
    );
    final ready = RpgResources.current;
    if (ready != null) {
      _renderer = RpgRenderer(ready);
      _clockOrigin = now;
    } else {
      RpgResources.load().then(
        (r) {
          if (!mounted) return;
          setState(() {
            _renderer = RpgRenderer(r);
            _clockOrigin = now;
          });
          wake();
        },
        onError: (Object error, StackTrace stack) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stack,
              library: 'rpg_inventory',
            ),
          );
        },
      );
    }
  }

  @override
  bool get moving =>
      _renderer != null &&
      _foreground &&
      !reducedMotion &&
      widget.previewTime == null;
  @override
  void onTick(double now, double dt) {
    if (widget.previewTime == null)
      _engine.tick(now - _clockOrigin, widget.autoPlay);
  }

  @override
  void onReducedMotion(bool reduced) {
    _engine.setReduced(reduced);
  }

  @override
  void didUpdateWidget(RpgInventory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime) _previewFrame = null;
    if (oldWidget.previewTime != null && widget.previewTime == null) {
      _engine.dispose();
      _engine = _newEngine()..reduced = reducedMotion;
      _clockOrigin = now;
    }
    wake();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _engine.dispose();
    _renderer?.dispose();
    super.dispose();
  }

  Offset _logical(Offset point) => point / _scale;
  bool get _touchable => widget.previewTime == null && _renderer != null;
  void _onDown(PointerDownEvent event) {
    if (!_touchable || _pointer != null) return;
    _pointer = event.pointer;
    _down = _logical(event.localPosition);
    _dragging = false;
    _mayPan =
        _engine.modal &&
        !_engine.closing &&
        _engine.layout.carousel.contains(_down);
    _lastX = _down.dx;
    _lastAt = event.timeStamp.inMicroseconds / 1e6;
    _velocity = 0;
    _engine
      ..held = true
      ..touch();
    wake();
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _pointer || !_mayPan) return;
    final point = _logical(event.localPosition), d = point - _down;
    if (!_dragging && d.dx.abs() > 8 && d.dx.abs() > d.dy.abs() * 1.2)
      _dragging = true;
    if (!_dragging) return;
    final time = event.timeStamp.inMicroseconds / 1e6,
        dt = math.max(.001, time - _lastAt);
    _velocity = (point.dx - _lastX) / dt;
    _lastX = point.dx;
    _lastAt = time;
    var distance = d.dx;
    if (_engine.index == 0 && distance > 0 ||
        _engine.index == 4 && distance < 0)
      distance *= .3;
    _engine.setLiquidVelocity(_velocity);
    _engine
      ..drag = distance
      ..slosh = (_velocity / 800).clamp(-4, 4)
      ..sloshAt = _engine.now
      ..touch()
      ..changed(semantics: false);
    wake();
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    final point = _logical(event.localPosition);
    _engine
      ..held = false
      ..touch();
    if (_dragging) {
      _engine.setLiquidVelocity(0);
      final projected =
          point.dx - _down.dx + (_velocity * .14).clamp(-160, 160);
      if (projected.abs() > _engine.layout.modalStride * .26)
        _engine.goTo((_engine.index + (projected < 0 ? 1 : -1)).clamp(0, 4));
      _engine
        ..drag = 0
        ..slosh = (_velocity / 600).clamp(-4, 4)
        ..sloshAt = _engine.now
        ..changed();
    } else if ((point - _down).distance < 12) {
      final targets = _engine.targets;
      for (final target in targets.reversed) {
        if (target.rect.contains(point) && target.rect.contains(_down)) {
          target.action?.call();
          break;
        }
      }
    }
    _pointer = null;
    _dragging = _mayPan = false;
    wake();
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _engine.setLiquidVelocity(0);
    _engine
      ..held = false
      ..drag = 0
      ..touch()
      ..changed();
    _pointer = null;
    _dragging = _mayPan = false;
    wake();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest,
          insets = MediaQuery.viewPaddingOf(context);
      _scale = size.width / 402;
      final layout = RpgLayout(
        402,
        size.height / _scale,
        insets.top / _scale,
        math.max(34, insets.bottom / _scale),
      );
      final preview = widget.previewTime;
      if (preview != null) {
        final key = (
          preview,
          layout.h,
          layout.top,
          layout.bottom,
          reducedMotion,
        );
        if (_previewFrame != key) {
          _engine.dispose();
          _engine = RpgEngine.atTime(
            reducedMotion ? 0 : preview,
            layout: layout,
          )..reduced = reducedMotion;
          _previewFrame = key;
        }
      }
      _engine.layout = layout;
      final renderer = _renderer;
      if (renderer == null) return const ColoredBox(color: Color(0xFF050D16));
      return ValueListenableBuilder<int>(
        valueListenable: _engine.controls,
        builder: (context, revision, _) {
          return PopScope(
            canPop: !_engine.modal,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop && _engine.modal) {
                _engine.act(() => _engine.close(false));
                wake();
              }
            },
            child: Listener(
              key: const ValueKey('rpg-inventory-canvas'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onCancel,
              child: CustomPaint(
                size: size,
                painter: RpgInventoryPainter(
                  engine: _engine,
                  renderer: renderer,
                  scale: _scale,
                  revision: revision,
                  interactive: widget.previewTime == null,
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
