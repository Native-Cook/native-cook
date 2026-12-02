import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'controller.dart';
import 'motion.dart';
import 'scene.dart';

/// An event hero over a full-bleed city photo that is a spatial scene: depth layers that part as the
/// camera moves, a sundial evening, night falling floor by floor, and View event turning the tower into an
/// LED screen (SEE YOU THERE, 17 JAN, the viewer's portrait up the spire) until it ignites into fireworks
/// that relight the city and the UI. Drag the sky to scrub the hour, tap it to run the evening, tap View
/// event for the show, tap the guests and the like. Ported from the Kotlin build (Pictures + two fragment
/// shaders); the tilt-to-look-around of the phone builds is left out (no motion sensors here).
class CityEventHero extends StatefulWidget {
  const CityEventHero({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [cehLoop]).
  final double? previewTime;

  @override
  State<CityEventHero> createState() => _CityEventHeroState();
}

class _CityEventHeroState extends State<CityEventHero>
    with SingleTickerProviderStateMixin, EngineClock {
  late CehController controller;
  final _frame = ValueNotifier(0);
  final _preview = CehFrame();
  CehRenderer? _renderer;
  bool _screenReader = false;
  bool _looping = false;

  // The gesture in progress (CityEventHero's pointerInput of the Kotlin build).
  int? _pointer;
  int _target = 0;
  Offset _down = Offset.zero;
  Duration _downAt = Duration.zero;
  double _maxDistance = 0;
  bool _pan = false, _skyDrag = false, _viewPressed = false;
  VelocityTracker? _velocity;

  @override
  void initState() {
    super.initState();
    controller = CehController(_wantsLoop());
    _looping = _wantsLoop();
    if (!CityEventHeroResources.ready) {
      CityEventHeroResources.load().then((_) {
        if (!mounted) return;
        _frame.value++;
        WidgetsBinding.instance.addPostFrameCallback((_) => wake());
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  bool _wantsLoop() => widget.autoPlay && !reducedMotion && !_screenReader;

  void _fontsChanged() {
    _renderer?.dispose();
    _renderer = null;
    _frame.value++;
  }

  void _configure() {
    final looping = _wantsLoop();
    if (looping == _looping) return;
    _looping = looping;
    controller = CehController(looping);
    _frame.value++;
  }

  @override
  void didChangeDependencies() {
    _screenReader = MediaQuery.accessibleNavigationOf(context);
    _configure();
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(CityEventHero old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) _configure();
    if (old.previewTime != widget.previewTime) _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _configure();

  @override
  bool get moving =>
      widget.previewTime == null &&
      CityEventHeroResources.ready &&
      controller.animating;

  @override
  void onTick(double now, double dt) {
    if (controller.tick(now, _looping, reducedMotion)) _frame.value++;
    if (controller.consumeShowHaptic(now)) HapticFeedback.mediumImpact();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _renderer?.dispose();
    _frame.dispose();
    super.dispose();
  }

  CehFrame get frame {
    final t = widget.previewTime;
    if (t == null) return controller.frame;
    cehFrameAt(t, _preview);
    return _preview;
  }

  CehRenderer? renderer(CehGeometry g) {
    if (!CityEventHeroResources.ready) return null;
    final r = _renderer;
    if (r != null && r.g.same(g)) return r;
    r?.dispose();
    return _renderer = CehRenderer(g);
  }

  CehGeometry? _geometry;

  // MARK: touch

  void _onDown(PointerDownEvent e) {
    final g = _geometry;
    if (g == null || widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _downAt = e.timeStamp;
    _maxDistance = 0;
    _pan = _skyDrag = false;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    controller.beginGesture(now);
    _target = cehTarget(e.localPosition, g);
    _viewPressed = _target == 4;
    if (_viewPressed)
      controller.setViewPressed(now, true, reduced: reducedMotion);
    _changed();
  }

  void _onMove(PointerMoveEvent e) {
    final g = _geometry;
    if (e.pointer != _pointer || g == null) return;
    final d = e.localPosition - _down;
    if (d.distance > _maxDistance) _maxDistance = d.distance;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    if (!_pan && _maxDistance > 10) _pan = true;
    if (_target == 1 && _pan) {
      if (!_skyDrag) {
        controller.startSkyDrag(now, reducedMotion);
        _skyDrag = true;
      }
      final card = g.card;
      controller.scrubSky(
        now,
        d.dx,
        d.dy,
        card.width * CehNight.scrubX,
        card.height * CehNight.scrubY,
        reducedMotion,
      );
      _changed();
    }
  }

  void _onUp(PointerUpEvent e) {
    final g = _geometry;
    if (e.pointer != _pointer || g == null) return;
    final card = g.card;
    if (_skyDrag) {
      final v = _velocity!.getVelocity().pixelsPerSecond;
      controller.finishSkyDrag(
        now,
        v.dx,
        v.dy,
        card.width * CehNight.scrubX,
        card.height * CehNight.scrubY,
        reducedMotion,
      );
      _skyDrag = false;
    }
    final tap =
        !_pan &&
        _maxDistance <= 12 &&
        e.timeStamp - _downAt <= const Duration(milliseconds: 800);
    if (tap) {
      switch (_target) {
        case 1:
          controller.toggleEvening(now, reducedMotion);
        case 2:
          final guest = cehGuestAt(e.localPosition, g, controller.fanned, 6);
          final selecting =
              controller.fanned && guest >= 0 && guest != controller.spotlight;
          controller.tapGuests(now, guest);
          selecting
              ? HapticFeedback.selectionClick()
              : HapticFeedback.lightImpact();
        case 3:
          controller.tapLike(now);
          if (controller.liked) HapticFeedback.lightImpact();
        case 4:
          controller.setViewPressed(
            now,
            false,
            commit: true,
            reduced: reducedMotion,
          );
          _viewPressed = false;
          HapticFeedback.lightImpact();
      }
    }
    _finish();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    if (_skyDrag) controller.cancelSkyDrag(now);
    _skyDrag = false;
    _finish();
  }

  void _finish() {
    if (_viewPressed)
      controller.setViewPressed(now, false, reduced: reducedMotion);
    _viewPressed = false;
    controller.endGesture(now);
    _pointer = null;
    _velocity = null;
    _changed();
  }

  void _changed() {
    controller.animating = true;
    wake();
    _frame.value++;
  }

  void _action(void Function() run) {
    if (widget.previewTime != null) return;
    controller.takeOver(now);
    run();
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (context, box) {
        final g = CehGeometry(box.maxWidth, box.maxHeight, top);
        if (_geometry == null || !_geometry!.same(g)) _geometry = g;
        return Semantics(
          container: true,
          button: true,
          label: 'Dubai Jan 2026 event',
          hint:
              'Drag the sky to scrub the hour, tap it to run the evening, tap View event for the show.',
          customSemanticsActions: {
            const CustomSemanticsAction(
              label: 'City sky. Run the day into the night.',
            ): () =>
                _action(() => controller.toggleEvening(now, reducedMotion)),
            const CustomSemanticsAction(
              label: 'Guests: Amira and 17 more. Show guests.',
            ): () =>
                _action(() => controller.tapGuests(now, -1)),
            const CustomSemanticsAction(label: 'Like'): () =>
                _action(() => controller.tapLike(now)),
            const CustomSemanticsAction(
              label: 'View event. Lights up the tower.',
            ): () => _action(
              () => controller.setViewPressed(
                now,
                false,
                commit: true,
                reduced: reducedMotion,
              ),
            ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onCancel,
            child: CustomPaint(
              size: Size(box.maxWidth, box.maxHeight),
              painter: _CityEventHeroPainter(this, _frame),
            ),
          ),
        );
      },
    );
  }
}

class _CityEventHeroPainter extends CustomPainter {
  _CityEventHeroPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final _CityEventHeroState state;
  static final _page = Paint()..color = const Color(0xFF000000);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _page);
    final g = state._geometry;
    if (g == null) return;
    final r = state.renderer(g);
    if (r == null) return;
    r.paint(canvas, state.frame, state.reducedMotion);
  }

  @override
  bool shouldRepaint(_CityEventHeroPainter old) => old.state != state;
}
