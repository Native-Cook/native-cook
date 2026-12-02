import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'shells.dart';

part 'studio_painter.dart';

const _shaderAsset = 'lib/blocks/pickers/choose_your_ball/studio_shell.frag';
const _equipTarget = -1;
const _labelDuration = .62;

/// The native picker's circular gestures and sprung camera with 26 original studio finishes.
class ChooseYourBall extends StatefulWidget {
  const ChooseYourBall({super.key, this.initialSlot = 0, this.onEquip});

  final int initialSlot;
  final ValueChanged<int>? onEquip;

  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram>? _loading;

  /// Loads the renderer once when a host needs the first frame to contain its material.
  static Future<void> preload() async {
    _program ??= await (_loading ??= ui.FragmentProgram.fromAsset(
      _shaderAsset,
    ));
  }

  @override
  State<ChooseYourBall> createState() => _ChooseYourBallState();
}

class _ChooseYourBallState extends State<ChooseYourBall>
    with SingleTickerProviderStateMixin, EngineClock<ChooseYourBall> {
  late final motion = ChooseYourBallMotion(
    slotCount: ballShells.length,
    initialSlot: widget.initialSlot,
  );
  final frames = ValueNotifier(0);
  final _fingers = <int>{};
  List<ui.FragmentShader> _shaders = const [];

  late int selected = motion.selectedSlot;
  late int previous = selected;
  double labelAt = -10;
  double _pressAt = -10;
  bool _pressed = false;
  double _pressOrigin = 0;
  int? _target;
  int? _pointer;
  VelocityTracker? _velocity;

  double get press {
    final target = _pressed ? 1.0 : 0.0;
    if (reducedMotion) return target;
    final t = segment(now, _pressAt, _pressAt + (_pressed ? .1 : .16));
    final rest = 1 - t;
    return target + (_pressOrigin - target) * rest * rest * rest;
  }

  @override
  bool get moving =>
      motion.moving ||
      (!reducedMotion &&
          (now - labelAt < _labelDuration || now - _pressAt < .16));

  @override
  void initState() {
    super.initState();
    if (ChooseYourBall._program case final program?) {
      _shaders = _makeShaders(program);
    } else {
      _loadShaders();
    }
  }

  List<ui.FragmentShader> _makeShaders(ui.FragmentProgram program) =>
      List.generate(8, (_) => program.fragmentShader());

  Future<void> _loadShaders() async {
    try {
      await ChooseYourBall.preload();
      if (!mounted) return;
      _shaders = _makeShaders(ChooseYourBall._program!);
      frames.value++;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'Choose Your Ball',
          context: ErrorDescription('while loading the studio shell shader'),
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final shader in _shaders) {
      shader.dispose();
    }
    frames.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    motion.reduceMotion = reduced;
    _refresh();
  }

  @override
  void onTick(double now, double dt) {
    motion.advance(dt);
    _refresh();
  }

  void _refresh() {
    final next = motion.selectedSlot;
    if (next != selected) {
      setState(() {
        previous = selected;
        selected = next;
        labelAt = now;
      });
    }
    frames.value++;
    wake();
  }

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    _pressOrigin = press;
    _pressAt = now;
    _pressed = pressed;
  }

  void _down(PointerDownEvent e, _PickerLayout layout) {
    _fingers.add(e.pointer);
    if (_fingers.length != 1) {
      _finishPointer();
      return;
    }
    _pointer = e.pointer;
    final point = e.localPosition;
    _target = layout.target(point, motion.offset);
    motion.begin(point);
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, point);
    _setPressed(_target == _equipTarget);
    _refresh();
  }

  void _move(PointerEvent e, _PickerLayout layout) {
    final point = e.localPosition;
    _velocity?.addPosition(e.timeStamp, point);
    motion.move(point);
    if (motion.axis != BallDragAxis.undecided ||
        layout.target(point, motion.offset) != _target) {
      _target = null;
      _setPressed(false);
    }
    _refresh();
  }

  void _up(PointerEvent e, _PickerLayout layout) {
    _fingers.remove(e.pointer);
    if (e.pointer != _pointer) return;
    if (e is PointerCancelEvent) {
      _finishPointer();
      return;
    }
    _move(e, layout);
    final velocity = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
    final tookTap = motion.release(velocityX: velocity);
    final target = _target;
    _resetPointer();
    if (tookTap && target != null) {
      if (target == _equipTarget) {
        _equip();
      } else {
        _select(target);
      }
    }
    _refresh();
  }

  void _finishPointer() {
    if (_pointer == null) return;
    motion.release(cancelled: true);
    _resetPointer();
    _refresh();
  }

  void _resetPointer() {
    _pointer = null;
    _velocity = null;
    _target = null;
    _setPressed(false);
  }

  void _select(int slot) {
    motion.selectSlot(slot);
    _refresh();
  }

  void _equip() {
    HapticFeedback.lightImpact();
    widget.onEquip?.call(selected);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final size = Size(limits.maxWidth, limits.maxHeight);
      if (size.isEmpty || !size.isFinite) return const SizedBox.shrink();
      final layout = _PickerLayout(size, MediaQuery.paddingOf(context));
      final shell = ballShells[selected];

      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _down(event, layout),
        onPointerMove: (event) {
          if (_pointer == event.pointer) _move(event, layout);
        },
        onPointerUp: (event) => _up(event, layout),
        onPointerCancel: (event) => _up(event, layout),
        child: RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _StudioPainter(this, layout)),
              Positioned.fromRect(
                rect: layout.button,
                child: Semantics(
                  button: true,
                  label: 'Equip ${shell.name}',
                  onTap: _equip,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fill(
                child: ValueListenableBuilder<int>(
                  valueListenable: frames,
                  builder: (context, _, _) => Stack(
                    children: [
                      for (var slot = 0; slot < ballShells.length; slot++)
                        if (_thumbnailRect(layout, slot) case final rect?)
                          _thumbnailSemantics(rect, slot),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                top: layout.headerY - 16,
                height: 32,
                child: Semantics(
                  label:
                      '${shell.name}, ${shell.finish}, ${selected + 1} of ${ballShells.length}',
                  onIncrease: () => _select(selected + 1),
                  onDecrease: () => _select(selected - 1),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Rect? _thumbnailRect(_PickerLayout layout, int slot) {
    final distance = layout.slotDistance(slot, motion.offset);
    if (layout.thumbAlpha(distance.abs()) < .01) return null;
    final rect = Rect.fromCenter(
      center: layout.thumbCenter(distance),
      width: _PickerLayout.stride,
      height: 42,
    ).intersect(Offset.zero & layout.size);
    return rect.isEmpty ? null : rect;
  }

  Widget _thumbnailSemantics(Rect rect, int slot) => Positioned.fromRect(
    key: ValueKey(slot),
    rect: rect,
    child: Semantics(
      button: true,
      selected: slot == selected,
      label: ballShells[slot].name,
      onTap: () => _select(slot),
      child: const SizedBox.expand(),
    ),
  );
}
