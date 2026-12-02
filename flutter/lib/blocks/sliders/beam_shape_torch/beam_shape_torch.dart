import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'driver.dart';
import 'motion.dart';

/// A torch control that grows out of the Dynamic Island: a glass capsule whose beam is its own readout.
/// Drag up or down for brightness, toward or away from the centre to focus the beam, pinch to focus,
/// drag the sun at the end of the reach arc, tap to switch the light on or off, tap outside to close it
/// into the island and tap the island to open it.
///
/// [autoPlay] is a 9 s film: the beam focuses down to a spot and back, the light dims off and comes back,
/// the capsule closes into the island and opens again. 2 s after the last touch everything glides back to
/// rest and the film restarts. Reduce Motion: no film, changes are short fades.
class BeamShapeTorch extends StatefulWidget {
  const BeamShapeTorch({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = BeamShapeTorchMotion.loop;

  @override
  State<BeamShapeTorch> createState() => _BeamShapeTorchState();
}

class _BeamShapeTorchState extends State<BeamShapeTorch>
    with SingleTickerProviderStateMixin, EngineClock {
  final _driver = BeamShapeTorchDriver();
  final _scene = BeamShapeTorchScene();
  final _repaint = ValueNotifier(0);
  late final _painter = BeamShapeTorchPainter(_scene, _repaint);

  int? _pointer, _second;
  Offset _start = Offset.zero, _last = Offset.zero, _secondAt = Offset.zero;
  double _pinchFrom = 0, _pinchScale = 1, _pinchAt = 0, _pinchSpeed = 0;
  VelocityTracker? _tracker;
  String _semantics = '';
  bool _expanded = true;

  /// The driver, for tests.
  BeamShapeTorchDriver get driver => _driver;

  bool get _preview => widget.previewTime != null;

  @override
  void initState() {
    super.initState();
    _driver.configure(widget.autoPlay, false);
    if (!BeamShapeTorchResources.ready) {
      BeamShapeTorchResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _semantics = _driver.accessibilityValue;
    _present();
  }

  @override
  bool get moving =>
      !_preview &&
      ((widget.autoPlay && !reducedMotion) ||
          _driver.fingerDown ||
          now - _driver.touchedAt < 3 ||
          !_driver.resting);

  @override
  void onReducedMotion(bool reduced) {
    _driver.configure(widget.autoPlay, reduced);
    _present();
  }

  @override
  void onTick(double now, double dt) {
    _driver.frame(now, dt, _scene.layout);
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    final k = _scene.look;
    if (preview != null) {
      BeamShapeTorchMotion.lookAt(preview, k);
      _scene
        ..sunGrab = 0
        ..fade = 1;
    } else {
      final d = _driver.look;
      k.set(d.b, d.w, d.m, d.mw, d.press, d.hot, d.phase, d.after);
      _scene
        ..sunGrab = _driver.sunGrab
        ..fade = _driver.fade;
      for (final b in _driver.buzz) {
        switch (b) {
          case BeamShapeTorchBuzz.soft:
            HapticFeedback.lightImpact();
          case BeamShapeTorchBuzz.medium:
            HapticFeedback.mediumImpact();
          case BeamShapeTorchBuzz.rigid:
            HapticFeedback.heavyImpact();
          case BeamShapeTorchBuzz.selection:
            HapticFeedback.selectionClick();
        }
      }
      _driver.buzz.clear();
    }
    _scene.reduced = reducedMotion;
    final value = _driver.accessibilityValue;
    if (value != _semantics || _driver.accessibilityExpanded != _expanded) {
      _semantics = value;
      _expanded = _driver.accessibilityExpanded;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks)
        setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(BeamShapeTorch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay)
      _driver.configure(widget.autoPlay, reducedMotion);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (_preview) return;
    if (_pointer == null) {
      _pointer = e.pointer;
      _start = _last = e.localPosition;
      _tracker = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.localPosition);
      _driver.begin(e.localPosition, now, _scene.layout);
      _driver.move(e.localPosition, Offset.zero, now, _scene.layout);
    } else if (_second == null) {
      _second = e.pointer;
      _secondAt = e.localPosition;
      _pinchFrom = (_secondAt - _last).distance;
      _pinchScale = 1;
      _pinchAt = now;
      _pinchSpeed = 0;
    }
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _pointer) {
      _last = e.localPosition;
      _tracker?.addPosition(e.timeStamp, e.localPosition);
      _driver.move(
        e.localPosition,
        e.localPosition - _start,
        now,
        _scene.layout,
      );
    } else if (e.pointer == _second) {
      _secondAt = e.localPosition;
    } else {
      return;
    }
    if (_second != null && _pinchFrom > 1) {
      final scale = (_secondAt - _last).distance / _pinchFrom,
          dt = now - _pinchAt;
      if (dt > 0)
        _pinchSpeed = _pinchSpeed * .5 + .5 * (scale - _pinchScale) / dt;
      _pinchScale = scale;
      _pinchAt = now;
      _driver.pinch(scale, now);
    }
    _present();
    wake();
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer == _second) {
      _second = null;
      _driver.pinch(_pinchScale, now, ended: true, velocity: _pinchSpeed);
    } else if (e.pointer == _pointer) {
      if (_second != null)
        _driver.pinch(_pinchScale, now, ended: true, velocity: _pinchSpeed);
      final v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
      _driver.end(e.localPosition, v, now, _scene.layout, cancelled: cancelled);
      _pointer = _second = null;
      _tracker = null;
    } else {
      return;
    }
    _present();
    wake();
  }

  void _action(String name) {
    _driver.accessibility(name, now);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    _scene.dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final l = _scene.layout;
        if (l.width != size.width ||
            l.height != size.height ||
            l.top != (inset >= 47 ? 11 : inset + 6)) {
          _scene.layout = BeamShapeTorchLayout(size.width, size.height, inset);
        }
        final layout = _scene.layout;
        final hit = _expanded
            ? layout.cap.inflate(6 * layout.scale)
            : layout.island.inflate(14);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: (e) => _up(e, cancelled: true),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _painter,
                  isComplex: true,
                  willChange: true,
                ),
              ),
              Positioned.fromRect(
                rect: hit,
                child: Semantics(
                  label: 'Beam control',
                  value: _semantics,
                  increasedValue: _driver.stepped(1),
                  decreasedValue: _driver.stepped(-1),
                  hint: _expanded
                      ? 'Drag up or down to set the brightness, toward or away from the beam to focus it, or drag the '
                            'sun. Tap to switch it on or off.'
                      : 'Opens the beam control',
                  onIncrease: () => _action('increment'),
                  onDecrease: () => _action('decrement'),
                  onTap: () => _action('activate'),
                  onDismiss: () => _action('escape'),
                  customSemanticsActions: {
                    const CustomSemanticsAction(label: 'Focus the beam'): () =>
                        _action('narrow'),
                    const CustomSemanticsAction(label: 'Widen the beam'): () =>
                        _action('widen'),
                    const CustomSemanticsAction(
                      label: 'Close the beam control',
                    ): () =>
                        _action('escape'),
                  },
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
