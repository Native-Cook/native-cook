import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';
import 'scene.dart';

export 'scene.dart' show RgrResources;

/// A card screen seen through reeded glass (22 flutes over a portrait). Pressing the swap button,
/// or dragging across the portrait, combs the glass flat and the masked account number types out
/// in full ("**** 2644" -> "4829 1730 2644"). Autoplay is an 8 s loop: the glass combs to the middle,
/// parks, clears, then returns and the number masks again. A touch takes over; 2 s after the last
/// one the glass returns to rest and the loop restarts. Reduce Motion: the glass fades flat instead.
class ReededGlassReveal extends StatefulWidget {
  const ReededGlassReveal({
    super.key,
    this.autoPlay = true,
    this.autoMaskMs = 8000,
    this.onReveal,
    this.onMask,
    this.onAddPlatform,
    this.glints = 1,
    this.haptics = true,
    this.previewTime,
  });

  static const loop = RgrMotion.loop;

  final bool autoPlay;

  /// Without autoplay, the revealed number masks itself again after this long (0: never).
  final double autoMaskMs;
  final VoidCallback? onReveal, onMask, onAddPlatform;
  final double glints;
  final bool haptics;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<ReededGlassReveal> createState() => ReededGlassRevealState();
}

class ReededGlassRevealState extends State<ReededGlassReveal>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = RgrEngine();
  final _frame = ValueNotifier(0);
  RgrLayout? _layout;
  bool _showPlatforms = false;
  bool _revealedShown = false, _targetShown = false;
  double _opacityShown = 0;

  // The pointer: the drag area (above the capsule) or one of the two buttons.
  int? _pointer;
  int _target = 0; // 1 drag, 2 swap, 3 plus
  Offset _down = Offset.zero;
  VelocityTracker? _velocity;

  /// Whether the State has started loading the shaders and the portrait.
  bool get started => RgrResources.ready || _loadStarted;
  bool _loadStarted = false;

  @override
  void initState() {
    super.initState();
    engine
      ..onCue = _cue
      ..onAnnounce = _announce
      ..onReveal = _revealed
      ..onMask = _masked;
    if (!RgrResources.ready) {
      _loadStarted = true;
      RgrResources.load().then(
        (_) {
          if (mounted) _frame.value++;
        },
        onError: (Object e, StackTrace s) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: e,
              stack: s,
              library: 'reeded_glass_reveal',
            ),
          );
        },
      );
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _frame.value++;
  void _revealed() => widget.onReveal?.call();
  void _masked() => widget.onMask?.call();

  void _configure() {
    final l = _layout;
    if (l == null) return;
    engine.configure(
      width: l.width,
      auto: widget.autoPlay,
      reduce: reducedMotion,
      pin: widget.previewTime,
      haptics: widget.haptics,
      autoMask: widget.autoMaskMs / 1000,
    );
  }

  @override
  void didChangeDependencies() {
    reducedMotion = MediaQuery.disableAnimationsOf(context);
    _configure();
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(ReededGlassReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _configure();

  @override
  bool get moving => _layout == null || engine.moving;

  @override
  void onTick(double now, double dt) {
    if (_layout == null) return;
    engine.tick(dt);
    _frame.value++;
    // Semantics and hit testing follow the few values that change rarely.
    if (engine.revealed != _revealedShown ||
        engine.targetRevealed != _targetShown ||
        (engine.contentOpacity > 0) != (_opacityShown > 0)) {
      setState(() {
        _revealedShown = engine.revealed;
        _targetShown = engine.targetRevealed;
        _opacityShown = engine.contentOpacity;
      });
    }
  }

  void _cue(int kind) {
    switch (kind) {
      case 1:
        HapticFeedback.selectionClick();
      case 2:
        HapticFeedback.mediumImpact();
      case 3:
        HapticFeedback.heavyImpact();
      default:
        HapticFeedback.lightImpact();
    }
  }

  void _announce(String message) {
    final view = View.maybeOf(context);
    if (view == null) return;
    SemanticsService.sendAnnouncement(view, message, TextDirection.ltr);
  }

  Offset _swapCentre(RgrLayout l) => Offset(l.x(334.5), l.y(520.9));
  Offset _plusCentre(RgrLayout l) => Offset(l.x(334.5), l.y(633.9));

  void _pointerDown(PointerDownEvent e) {
    final l = _layout;
    if (l == null || widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition;
    final buttons = engine.contentOpacity > 0 && !_adaptive;
    if (buttons && (p - _swapCentre(l)).distance <= l.x(30)) {
      _target = 2;
      engine.holdButton(false);
    } else if (buttons && (p - _plusCentre(l)).distance <= l.x(30)) {
      _target = 3;
      engine.holdButton(true);
    } else if (p.dy < l.capY) {
      _target = 1;
      engine.begin(p.dx);
      _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    } else {
      return;
    }
    _pointer = e.pointer;
    _down = p;
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || _target != 1) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final v = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
    engine.move(e.localPosition.dx, e.localPosition.dx - _down.dx, v);
    wake();
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final l = _layout!;
    final cancelled = e is PointerCancelEvent;
    switch (_target) {
      case 1:
        final v = cancelled
            ? 0.0
            : _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
        engine.end(v, success: !cancelled);
        _velocity = null;
      case 2:
        engine.releaseButton(false);
        if (!cancelled &&
            (e.localPosition - _swapCentre(l)).distance <= l.x(30) + 40) {
          engine.toggle();
        }
      case 3:
        engine.releaseButton(true);
        if (!cancelled &&
            (e.localPosition - _plusCentre(l)).distance <= l.x(30) + 40) {
          _addPlatform();
        }
    }
    _target = 0;
    wake();
  }

  void _addPlatform() {
    final callback = widget.onAddPlatform;
    if (callback != null) {
      callback();
    } else {
      setState(() => _showPlatforms = true);
    }
  }

  void _toggle() {
    engine.toggle();
    wake();
  }

  bool _adaptive = false;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final fontScale = MediaQuery.textScalerOf(context).scale(17) / 17;
    _adaptive = fontScale > 1.25;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final old = _layout;
        if (old == null ||
            old.width != size.width ||
            old.height != size.height ||
            old.bottom != insets.bottom) {
          _layout = RgrLayout(size.width, size.height, insets.bottom);
          _configure();
          if (old == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
        }
        final l = _layout!;
        final reduced = reducedMotion;
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerUp,
                onPointerCancel: _pointerUp,
                child: CustomPaint(
                  size: size,
                  painter: RgrPainter(
                    engine: engine,
                    layout: l,
                    reduced: reduced,
                    adaptive: _adaptive,
                    fontScale: fontScale,
                    dpr: dpr,
                    glints: widget.glints,
                    repaint: _frame,
                  ),
                ),
              ),
            ),
            ..._semantics(l),
            if (_adaptive)
              Positioned(
                left: 16,
                top: math.min(l.y(472), l.height * .4),
                width: l.width - 32,
                height: l.height - math.min(l.y(472), l.height * .4),
                child: Opacity(
                  opacity: _opacityShown > 0 ? 1 : 0,
                  child: _AdaptiveDetails(
                    revealed: _revealedShown,
                    targetRevealed: _targetShown,
                    bottom: l.bottom,
                    onSwap: _toggle,
                    onPlus: _addPlatform,
                  ),
                ),
              ),
            if (_showPlatforms)
              Positioned.fill(
                child: _Alert(
                  onDismiss: () => setState(() => _showPlatforms = false),
                ),
              ),
          ],
        );
      },
    );
  }

  List<Widget> _semantics(RgrLayout l) => [
    Positioned(
      left: 0,
      top: 0,
      width: l.width,
      height: math.max(0, l.capY),
      child: Semantics(
        container: true,
        image: true,
        label:
            'Portrait behind reeded glass. Drag across it to clear the glass and show the account number.',
        onTap: _toggle,
        child: const SizedBox.expand(),
      ),
    ),
    if (!_adaptive) ...[
      Positioned(
        left: l.x(16),
        top: l.y(472),
        width: l.x(280),
        height: l.x(99),
        child: Semantics(
          container: true,
          label: _revealedShown
              ? 'Bank Account, number 4829 1730 2644'
              : 'Bank Account, number hidden, ending 2644',
          child: const SizedBox.expand(),
        ),
      ),
      for (final plus in [false, true])
        Positioned(
          left: l.x(304.5),
          top: l.y(plus ? 633.9 : 520.9) - l.x(30),
          width: l.x(60),
          height: l.x(60),
          child: Semantics(
            container: true,
            button: true,
            enabled: _opacityShown > 0,
            label: plus
                ? 'Add a platform'
                : _targetShown
                ? 'Hide account number'
                : 'Show account number',
            onTap: plus ? _addPlatform : _toggle,
            child: const SizedBox.expand(),
          ),
        ),
      Positioned(
        left: l.x(37.6),
        top: l.y(639.7) - l.x(20),
        width: l.x(250),
        height: l.x(28),
        child: Semantics(
          container: true,
          header: true,
          label: 'Authenticated platform',
          child: const SizedBox.expand(),
        ),
      ),
      for (var i = 0; i < 2; i++)
        Positioned(
          left: 0,
          top: l.y(i == 0 ? 718.2 : 787.2) - l.x(30),
          width: l.width,
          height: l.x(60),
          child: Semantics(
            container: true,
            label: i == 0
                ? 'Vidly, 122k followers, + 120'
                : 'Loop, 834k followers, + 220',
            child: const SizedBox.expand(),
          ),
        ),
    ],
  ];

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }
}

/// RN's scrollable 22 pt padded panel once the system text size passes 125 % (Swift's adaptiveDetails).
class _AdaptiveDetails extends StatelessWidget {
  const _AdaptiveDetails({
    required this.revealed,
    required this.targetRevealed,
    required this.bottom,
    required this.onSwap,
    required this.onPlus,
  });

  final bool revealed, targetRevealed;
  final double bottom;
  final VoidCallback onSwap, onPlus;

  static TextStyle _style(
    double size, {
    bool light = false,
    bool muted = false,
  }) => TextStyle(
    fontFamily: light ? rgrLight : rgrRegular,
    fontSize: size,
    color: rgb(muted ? 0x959598 : 0xF7F7F9),
  );

  Widget _control(bool plus) => Semantics(
    button: true,
    label: plus
        ? 'Add a platform'
        : targetRevealed
        ? 'Hide account number'
        : 'Show account number',
    child: GestureDetector(
      onTap: plus ? onPlus : onSwap,
      child: SizedBox(
        width: 52,
        height: 52,
        child: CustomPaint(painter: _ControlPainter(plus)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      for (var i = 0; i < 2; i++)
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(width: 0),
              ExcludeSemantics(
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: CustomPaint(painter: _MarkPainter(i)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i == 0 ? 'Vidly' : 'Loop',
                      style: _style(16, light: true),
                    ),
                    Text(
                      i == 0 ? '122k followers' : '834k followers',
                      style: _style(16, light: true, muted: true),
                    ),
                    Text(i == 0 ? '+ 120' : '+ 220', style: _style(16)),
                  ],
                ),
              ),
            ],
          ),
        ),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: rgb(0x161619),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22, 22, 22, math.max(bottom, 24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Bank Account', style: _style(17)),
                  ),
                ),
                const SizedBox(width: 12),
                _control(false),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                revealed ? '4829 1730 2644' : '**** 2644',
                style: _style(17, light: true, muted: true),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 28),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Authenticated platform', style: _style(17)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _control(true),
                ],
              ),
            ),
            ...rows,
          ],
        ),
      ),
    );
  }
}

class _ControlPainter extends CustomPainter {
  _ControlPainter(this.plus);
  final bool plus;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(
      c,
      size.width / 2,
      Paint()..color = rgb(plus ? 0x242328 : 0xFFFFFD),
    );
    canvas.save();
    canvas.translate(c.dx - (plus ? 6.15 : 9), c.dy - (plus ? 6.15 : 6));
    canvas.drawPath(
      plus ? RgrMarks.plus : RgrMarks.swap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(plus ? 0xF7F7F9 : 0x202124),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ControlPainter old) => old.plus != plus;
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.index);
  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(const Offset(26, 26), 26, Paint()..color = rgb(0x222224));
    RgrMarks.mark(canvas, index, 26, 26);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.index != index;
}

/// The system alert the plus button shows when no callback is given ("Linked platforms").
class _Alert extends StatelessWidget {
  const _Alert({required this.onDismiss});
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    const family = 'CupertinoSystemText';
    return ColoredBox(
      color: rgb(0x000000, .2),
      child: Center(
        child: Container(
          width: 270,
          decoration: BoxDecoration(
            color: rgb(0xF2F2F2, .96),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 19, 16, 19),
                child: Column(
                  children: [
                    Text(
                      'Linked platforms',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: family,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: rgb(0x000000),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Vidly and Loop are linked in this preview.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: family,
                        fontSize: 13,
                        color: rgb(0x000000),
                      ),
                    ),
                  ],
                ),
              ),
              Container(height: .5, color: rgb(0x3C3C43, .36)),
              Semantics(
                button: true,
                label: 'OK',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onDismiss,
                  child: SizedBox(
                    height: 44,
                    width: double.infinity,
                    child: Center(
                      child: ExcludeSemantics(
                        child: Text(
                          'OK',
                          style: TextStyle(
                            fontFamily: family,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: rgb(0x007AFF),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
