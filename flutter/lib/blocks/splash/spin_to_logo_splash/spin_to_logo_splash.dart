import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/mesh3d.dart';
import '../../../shared/paint_kit.dart';
import 'controller.dart';
import 'motion.dart';
import 'scene.dart';

typedef _M = SpinToLogoSplashMotion;

/// The model, loaded once for every instance; tests await [load] in `runAsync`.
abstract final class SpinToLogoResources {
  static Mesh3D? mesh;
  static Future<void>? _loading;
  static bool get ready => mesh != null;

  static Future<void> load() {
    if (mesh != null) return Future.value();
    return _loading ??= Mesh3D.load(spinToLogoModel).then((m) {
      mesh = m;
    });
  }
}

/// An onboarding splash for an invented money app, Arca, told as a 14-second film around its 3D mark: three nested
/// arches and a terracotta pearl stand on warm paper and are given a full turn; a track on the floor fills, the circle
/// closes, the arches fold flat into the brand mark, the flat logo takes over with a gleam and rises, "arca" sets letter
/// by letter and the welcome screen fades up.
///
/// The sculpture is arca.glb drawn with the shared software renderer (`mesh3d.dart`); the floor, the mark and the words
/// are painted and projected with the same camera. Touch: drag sideways to turn the sculpture (0.45 deg per pt,
/// momentum, a light haptic every 45 deg); a full turn completes it; Skip completes it at once. 2 s after the last touch
/// the film resumes. Reduce Motion: the welcome screen with the flat mark, still.
class SpinToLogoSplash extends StatefulWidget {
  const SpinToLogoSplash({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, taken modulo the loop).
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<SpinToLogoSplash> createState() => SpinToLogoSplashState();
}

class SpinToLogoSplashState extends State<SpinToLogoSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late SpinToLogoSplashController controller = _makeController();
  late SpinFrame _frame = controller.frame(now);
  SpinToLogoLayout? _layout;
  SpinToLogoStage? _stage;

  // pointer
  int? _pointer;
  int _button = -1;
  Offset _down = Offset.zero;
  double _dragOrigin = 0;
  final _samples = <(Duration, double)>[];
  // button presses: 0 Skip, 1 Get started, 2 I already have an account
  final _pressAt = [-10.0, -10.0, -10.0];
  final _pressFrom = [0.0, 0.0, 0.0];
  final _pressed = [false, false, false];
  int? _lastDetent;
  double _lastUnlock = -1;

  SpinToLogoSplashController _makeController() => SpinToLogoSplashController(
    autoPlay: widget.autoPlay,
    reduced: reducedMotion,
  );

  /// Whether the model load has been started (for the test that checks the State loads it itself).
  bool get started =>
      SpinToLogoResources._loading != null || SpinToLogoResources.ready;

  /// The frame drawn now.
  SpinFrame get frame {
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      return SpinFrame(t, _M.filmYaw(t), 1, SpinMode.auto);
    }
    return _frame;
  }

  double _pressValue(int i) {
    final k = ease(const Cubic(.23, 1, .32, 1), (now - _pressAt[i]) / .15);
    final to = _pressed[i] ? 1.0 : 0.0;
    return _pressFrom[i] + (to - _pressFrom[i]) * k;
  }

  bool get _pressMoving => _pressAt.any((a) => now - a < .16);

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (controller.needsFrames(now) || _pressMoving);

  @override
  void onTick(double now, double dt) {
    _frame = controller.frame(now);
    _haptics();
    _repaint.value++;
  }

  /// A light detent every 45 deg while a finger turns the sculpture (never during the film); a stronger one once a
  /// finger (or Skip) completes the turn.
  void _haptics() {
    if (reducedMotion) return;
    final detent = (_frame.yaw / 45).floor();
    if (_lastDetent != null &&
        _lastDetent != detent &&
        controller.isTurning(now)) {
      HapticFeedback.lightImpact();
    }
    _lastDetent = detent;
    final u = controller.unlockedAt;
    if (u != _lastUnlock) {
      if (u > 0) HapticFeedback.mediumImpact();
      _lastUnlock = u;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    controller = _makeController();
    _frame = controller.frame(now);
    _repaint.value++;
  }

  @override
  void initState() {
    super.initState();
    if (SpinToLogoResources.ready) {
      _stage = SpinToLogoStage(SpinToLogoResources.mesh!);
    } else {
      SpinToLogoResources.load().then(
        (_) {
          if (!mounted) return;
          _stage = SpinToLogoStage(SpinToLogoResources.mesh!);
          _repaint.value++;
        },
        onError: (Object e, StackTrace s) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: e,
            stack: s,
            library: 'spin_to_logo_splash',
          ),
        ),
      );
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _layout?.dispose();
    _layout = null;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SpinToLogoSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      controller = _makeController();
      _frame = controller.frame(now);
    }
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _layout?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  SpinToLogoLayout _layoutFor(Size size, EdgeInsets safe) {
    final l = _layout;
    if (l != null && l.size == size && l.safe == safe) return l;
    l?.dispose();
    return _layout = SpinToLogoLayout(size, safe);
  }

  bool get _interactive => widget.previewTime == null;

  int _hitButton(Offset p) {
    final lay = _layout;
    if (lay == null) return -1;
    final t = frame.t;
    if (_M.posterUi(t) > .5 && lay.skip.contains(p)) return 0;
    if (_M.welcomeItem(t, 2) > .5) {
      if (lay.primary.contains(p)) return 1;
      if (lay.secondary.contains(p)) return 2;
    }
    return -1;
  }

  void _press(int i, bool down) {
    _pressFrom[i] = _pressValue(i);
    _pressed[i] = down;
    _pressAt[i] = now;
    _repaint.value++;
    wake();
  }

  void _activate(int i) {
    switch (i) {
      case 0:
        skip();
      case 1:
        HapticFeedback.mediumImpact();
      case 2:
        HapticFeedback.lightImpact();
    }
  }

  /// Completes the turn at once (the Skip button).
  void skip() {
    if (!_interactive) return;
    controller.skip(now);
    _tickNow();
  }

  void _tickNow() {
    _frame = controller.frame(now);
    _repaint.value++;
    wake();
  }

  void _onDown(PointerDownEvent e) {
    if (!_interactive || _pointer != null) return;
    _pointer = e.pointer;
    _button = _hitButton(e.localPosition);
    if (_button >= 0) {
      _press(_button, true);
      return;
    }
    _down = e.localPosition;
    _samples
      ..clear()
      ..add((e.timeStamp, 0));
    controller.touch(now);
    _tickNow();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || _button >= 0) return;
    final d = e.localPosition - _down;
    if (!controller.dragging && (d.dx.abs() >= 4 || d.dy.abs() >= 4)) {
      controller
        ..dragBegan(now)
        ..dragChanged(now, 0);
      _dragOrigin = d.dx;
    }
    if (controller.dragging) controller.dragChanged(now, d.dx - _dragOrigin);
    _samples.add((e.timeStamp, d.dx));
    if (_samples.length > 24) _samples.removeAt(0);
    _tickNow();
  }

  void _onUp(PointerEvent e, {required bool cancel}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_button >= 0) {
      final b = _button;
      _button = -1;
      _press(b, false);
      if (!cancel && _hitButton(e.localPosition) == b) _activate(b);
      return;
    }
    var vx = 0.0;
    if (!cancel && _samples.length >= 2) {
      final last = _samples.last;
      var first = last;
      for (final s in _samples) {
        if (last.$1 - s.$1 <= const Duration(milliseconds: 100)) {
          first = s;
          break;
        }
      }
      final dt = (last.$1 - first.$1).inMicroseconds / 1e6;
      if (dt > 0) vx = (last.$2 - first.$2) / dt;
    }
    controller.dragEnded(now, vx);
    _tickNow();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: rgb(_M.paperBottom),
        child: Semantics(
          container: true,
          label: 'Arca sculpture',
          hint: 'Drag sideways to turn it',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: (e) => _onUp(e, cancel: false),
            onPointerCancel: (e) => _onUp(e, cancel: true),
            child: CustomPaint(
              size: Size.infinite,
              painter: _Painter(this, _repaint, safe),
            ),
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint, this.safe) : super(repaint: repaint);
  final SpinToLogoSplashState state;
  final EdgeInsets safe;

  @override
  void paint(Canvas canvas, Size size) {
    final lay = state._layoutFor(size, safe);
    SpinToLogoArt.paint(
      canvas,
      lay,
      state._stage,
      state.frame,
      state._pressValue,
      state.reducedMotion,
    );
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final lay = state._layoutFor(size, safe);
    return [
      CustomPainterSemantics(
        rect: lay.skip,
        properties: SemanticsProperties(
          label: 'Skip',
          button: true,
          onTap: state.skip,
          textDirection: TextDirection.ltr,
        ),
      ),
      CustomPainterSemantics(
        rect: lay.primary,
        properties: const SemanticsProperties(
          label: 'Get started',
          button: true,
          textDirection: TextDirection.ltr,
        ),
      ),
      CustomPainterSemantics(
        rect: lay.secondary,
        properties: const SemanticsProperties(
          label: 'I already have an account',
          button: true,
          textDirection: TextDirection.ltr,
        ),
      ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_Painter old) => false;

  @override
  bool shouldRepaint(_Painter old) => old.safe != safe;
}
