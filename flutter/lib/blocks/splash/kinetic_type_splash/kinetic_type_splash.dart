import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';
import 'scene.dart';

typedef _M = KineticTypeSplashMetrics;

/// Kinetic type for a splash. Huge condensed capitals rise line by line out of their own baselines,
/// letter after letter; the last line rolls through its words like a slot machine; the last word
/// fills with a photo, which then grows out of the letters into the whole screen, with a welcome and
/// a button over it. Tap to skip ahead, drag the last line to roll it yourself; 4 s after a touch
/// the script picks up again. A 9.6 s loop.
///
/// The capitals are traced from AvenirNextCondensed-Heavy outlines dumped once from CoreText
/// (`glyphs.dart`), so every platform sets the same letters; the welcome's title and name ask for
/// that face by name (Avenir Next Condensed elsewhere falls back). The neon-sign photo, which Swift
/// fetches from Unsplash, is bundled. Reduce Motion: letters fade in place, the reel crossfades, and
/// without a touch the first word holds.
class KineticTypeSplash extends StatefulWidget {
  const KineticTypeSplash({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.lines = const ['FIND', 'YOUR'],
    this.words = const ['CROWD', 'SCENE', 'GLOW'],
    this.name = 'NIGHTJAR',
    this.title = 'The city after dark,\none tap away.',
    this.caption =
        'Shows, late kitchens and rooftops near you, picked fresh every night.',
    this.cta = 'Get started',
    this.onGetStarted,
  });

  /// Types the lines, rolls the last word, reveals the photo through it and starts over.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  /// The two lines that stay, and the words the last line rolls through (the last one opens).
  final List<String> lines, words;
  final String name, title, caption, cta;
  final VoidCallback? onGetStarted;

  static const loop = _M.loop;

  @override
  State<KineticTypeSplash> createState() => KineticTypeSplashState();
}

class KineticTypeSplashState extends State<KineticTypeSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final engine = KineticTypeSplashEngine();
  KineticTypeSplashType? _type;
  KineticTypeSplashEngine? _preview;
  double? _previewAt;
  Offset _downAt = Offset.zero;
  Duration _downStamp = Duration.zero;
  int? _pointer;
  VelocityTracker? _velocity;

  /// The engine whose state is drawn: the live one, or a silent replay for [previewTime].
  KineticTypeSplashEngine get shown {
    final preview = widget.previewTime;
    if (preview == null) return engine;
    final t = preview % _M.loop;
    final cached = _preview;
    if (cached != null && _previewAt == t) {
      _sync(cached);
      return cached;
    }
    final replay = KineticTypeSplashEngine(haptics: false);
    _sync(replay);
    final n = (t * 60).round();
    for (var i = 0; i < n; i++) {
      replay.advance(1 / 60);
    }
    _previewAt = t;
    return _preview = replay;
  }

  void _sync(KineticTypeSplashEngine e) {
    final type = _type;
    final cap = type?.cap ?? 100, size = type?.size ?? 100;
    e.configure(
      autoPlay: widget.previewTime != null || widget.autoPlay,
      reducedMotion: reducedMotion,
      words: widget.words.length,
      windowHeight: cap + size * _M.pad * 2,
      ctaTop: _ctaTop,
    );
    e.onGetStarted = widget.onGetStarted;
  }

  double _ctaTop = 0;

  /// The live loop clock (seconds into the script).
  double get loopTime => engine.clock;

  @override
  bool get moving => widget.previewTime == null && engine.busy;

  @override
  void onTick(double now, double dt) {
    var left = dt > .25 ? 1 / 60 : dt;
    while (left > 1e-9) {
      final step = left > 1 / 60 ? 1 / 60 : left;
      engine.advance(step);
      left -= step;
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _preview = null;
    _repaint.value++;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (KineticTypeSplashResources.photo == null) {
      KineticTypeSplashResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void didChangeDependencies() {
    // The engine's autoplay latch reads Reduce Motion: configure before the clock wakes.
    reducedMotion = MediaQuery.disableAnimationsOf(context);
    _sync(engine);
    super.didChangeDependencies();
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void didUpdateWidget(KineticTypeSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines != widget.lines || oldWidget.words != widget.words) {
      _type = null;
    }
    _preview = null;
    _sync(engine);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  KineticTypeSplashType _typeFor(double width) {
    final type = _type;
    if (type != null && type.width == width) return type;
    _preview = null;
    return _type = KineticTypeSplashType(width, widget.lines, widget.words);
  }

  bool get _interactive => widget.previewTime == null;

  void _down(PointerDownEvent event) {
    if (!_interactive || _pointer != null) return;
    _pointer = event.pointer;
    _downAt = event.localPosition;
    _downStamp = event.timeStamp;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
    engine.touchDown();
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    engine.touchChanged(event.localPosition.dy - _downAt.dy);
    _repaint.value++;
    wake();
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    final vy = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
    final held = (event.timeStamp - _downStamp).inMicroseconds / 1e6;
    engine.touchEnded(event.localPosition.dy, vy, held);
    _repaint.value++;
    wake();
  }

  void _cancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    engine.touchLost();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: rgb(_M.background),
        child: LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            final type = _typeFor(size.width);
            _ctaTop =
                size.height -
                (padding.bottom > 16 ? padding.bottom : 16) -
                8 -
                56;
            _sync(engine);
            return Semantics(
              container: true,
              button: true,
              label:
                  '${widget.lines.join(' ')} ${widget.words.last}. '
                  '${widget.title.replaceAll('\n', ' ')} ${widget.cta}',
              hint: 'Tap to skip ahead, drag the last line to roll it.',
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _cancel,
                child: CustomPaint(
                  size: size,
                  painter: _Painter(this, type, padding.top, _repaint),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.type, this.top, Listenable repaint)
    : super(repaint: repaint);
  final KineticTypeSplashState state;
  final KineticTypeSplashType type;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final w = state.widget;
    KineticTypeSplashScene(
      canvas,
      state.shown,
      type,
      KineticTypeSplashCopy(
        name: w.name,
        title: w.title,
        caption: w.caption,
        cta: w.cta,
      ),
      size,
      top,
    ).draw();
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.type != type || old.top != top || old.state != state;
}
