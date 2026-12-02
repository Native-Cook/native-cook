import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = SwipeFlipWordMotion;

const _violet = Color(0xFF430090);
const _pink = Color(0xFFFF2E6E);
const _lilac = Color(0xFFC7A6FF);
const _family = 'SwipeFlipWordArchivoExpandedBlack';

/// "swipe" at 100 pt in Archivo Expanded Black, measured once with CoreText (advances without kerning,
/// glyph outline bounds with the baseline at y = 0, y down).
const _advance100 = 386.4;
const _inkMinY100 = -72.5;
const _inkHeight100 = 92.2;

/// A gesture lesson whose big word "swipe" rolls over like a twisted ribbon.
///
/// The word (Archivo Expanded Black, 80 % of the screen's width, hot pink on violet) is printed on all four
/// faces of a square prism lying along it, its half side R = half the word's glyph height + 0.04 em, its axis
/// R behind the screen, seen through a camera F = 320 pt in front. Every column of the word turns about that
/// axis by its own angle (a fragment shader): faces that roll up go back and shrink, the next face comes up
/// from below, and faces turned from the viewer are shaded down to 55 %.
///
/// Touch: a horizontal drag scrubs a roll in its direction (right = up, left = down); each whole roll passed
/// gives a light haptic. On release the roll finishes (past half, or a fling over 500 pt/s in its direction)
/// or falls back over 0.4 s. A tap plays one roll to the right. 2 s after the last touch the loop starts
/// again from rest. Reduced motion: the word stays still; a tap dims and restores it (0.5 s).
class SwipeFlipWord extends StatefulWidget {
  const SwipeFlipWord({
    super.key,
    this.word = 'swipe',
    this.lesson = 'LESSON 01',
    this.topic = 'GESTURES',
    this.caption =
        'One motion to clear a card.\nRight keeps it, left lets it go.',
    this.action = 'Continue',
    this.autoPlay = true,
    this.onAction,
    this.previewTime,
  });

  final String word, lesson, topic, caption, action;
  final bool autoPlay;
  final VoidCallback? onAction;

  /// Freezes the loop at this time (seconds, taken modulo [SwipeFlipWordMotion.loop]).
  final double? previewTime;

  @override
  State<SwipeFlipWord> createState() => SwipeFlipWordState();
}

/// The shader, loaded once.
abstract final class SwipeFlipWordResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;

  static Future<void> load() => _loading ??= () async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/text/swipe_flip_word/swipe_flip_word.frag',
    );
  }();
}

/// The word's size, the prism around it and where everything sits on the screen.
class _Layout {
  _Layout(this.size, this.insets, this.word) {
    // The advance is measured for "swipe"; another word is scaled by its painter's width at 100 pt.
    final unit = word == 'swipe'
        ? _advance100 / 100
        : math.max(_painter(word, 100).width / 100, 0.1);
    fontSize = size.width * 0.8 / unit;
    final k = fontSize / 100;
    width = unit * fontSize;
    glyphMid = -(_inkMinY100 + _inkHeight100 / 2) * k;
    radius = _inkHeight100 * k / 2 + 0.04 * fontSize;
    centerY = size.height * 0.42;
    layerHeight = radius * 4 + 40;
    layerTop = centerY - layerHeight / 2;
    left = (size.width - width) / 2;
    below = centerY + radius * 1.6 + 24;
    final bottom = math.max(insets.bottom, 20.0);
    button = Rect.fromLTWH(
      24,
      size.height - bottom - 16 - 56,
      size.width - 48,
      56,
    );
    dotsY = size.height - bottom - 16 - 56 - 30;
  }

  final Size size;
  final EdgeInsets insets;
  final String word;
  late final double fontSize,
      width,
      glyphMid,
      radius,
      centerY,
      layerHeight,
      layerTop,
      left,
      below,
      dotsY;
  late final Rect button;

  bool same(Size s, EdgeInsets i, String w) =>
      s == size && i == insets && w == word;
}

TextPainter _painter(String word, double size) => TextPainter(
  text: TextSpan(
    text: word,
    style: TextStyle(
      fontFamily: _family,
      fontSize: size,
      color: _pink,
      fontFeatures: const [
        ui.FontFeature.disable('kern'),
        ui.FontFeature.disable('liga'),
      ],
    ),
  ),
  textDirection: TextDirection.ltr,
  textScaler: TextScaler.noScaling,
)..layout();

class SwipeFlipWordState extends State<SwipeFlipWord>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  _Layout? layout;
  int _fonts = 0;
  ui.Image? _layer;
  Object? _layerKey;
  ui.FragmentShader? _shader;

  /// When the loop started (null: it does not play).
  double? _autoStart;

  /// A drag: its direction and progress in rolls.
  (double, double)? scrub;

  /// A release: from and to (in rolls), its sign and when.
  (double, double, double, double)? _settle;
  double? _tapRoll;
  double? _dim;
  double? _resumeAt;
  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _onButton = false;
  VelocityTracker? _tracker;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (widget.autoPlay) _autoStart = 0;
    if (!SwipeFlipWordResources.ready) {
      SwipeFlipWordResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  void _fontsChanged() {
    _fonts++;
    layout = null;
    setState(() {});
    _frame.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _layer?.dispose();
    _shader?.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SwipeFlipWord old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      _autoStart = widget.autoPlay ? now : null;
      wake();
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _autoStart = widget.autoPlay && !reduced ? now : null;
    _frame.value++;
  }

  bool get _plays => widget.autoPlay && !reducedMotion && _autoStart != null;

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    final settle = _settle;
    return _plays ||
        scrub != null ||
        _resumeAt != null ||
        (settle != null && now - settle.$4 < _M.settle) ||
        (_tapRoll != null && now - _tapRoll! < _M.turn + _M.stagger) ||
        (_dim != null && now - _dim! < .55);
  }

  @override
  void onTick(double now, double dt) {
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      _settle = null;
      _tapRoll = null;
      _autoStart = now;
    }
    if (_dim != null && now - _dim! >= .55) _dim = null;
    _frame.value++;
  }

  /// The roll drawn at the current time.
  SwipeFlipRoll get roll {
    final preview = widget.previewTime;
    if (preview != null) return _M.loopRoll(math.max(0.0, preview) % _M.loop);
    if (reducedMotion) return SwipeFlipRoll.rest;
    final s = scrub;
    if (s != null) return _M.scrubRoll(s.$1, s.$2);
    final settle = _settle;
    if (settle != null) {
      final t = ((now - settle.$4) / _M.settle).clamp(0.0, 1.0);
      final e = _M.easeOutCubic(t);
      return _M.scrubRoll(settle.$3, settle.$1 + (settle.$2 - settle.$1) * e);
    }
    final tap = _tapRoll;
    if (tap != null) return _M.autoRoll(now - tap, 1);
    final start = _autoStart;
    if (_plays && start != null && now >= start)
      return _M.loopRoll((now - start) % _M.loop);
    return SwipeFlipRoll.rest;
  }

  double get dimming {
    final since = _dim;
    if (since == null) return 1;
    final t = (now - since) / 0.5;
    return t >= 1 ? 1 : 1 - 0.6 * math.sin(math.pi * math.max(0.0, t));
  }

  /// The flat word, centred in its layer, at the device's pixel ratio.
  ui.Image layer(_Layout l, double dpr) {
    final key = (l.size, l.insets, l.word, dpr, _fonts);
    final cached = _layer;
    if (cached != null && _layerKey == key) return cached;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(dpr);
    final p = _painter(l.word, l.fontSize);
    final baseline = l.layerHeight / 2 + l.glyphMid;
    p.paint(
      c,
      Offset(
        l.left,
        baseline - p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
    p.dispose();
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (l.size.width * dpr).ceil(),
      (l.layerHeight * dpr).ceil(),
    );
    picture.dispose();
    _layer?.dispose();
    _layerKey = key;
    return _layer = image;
  }

  ui.FragmentShader? get shader {
    final program = SwipeFlipWordResources.program;
    if (program == null) return null;
    return _shader ??= program.fragmentShader();
  }

  // Touch.
  void _down(PointerDownEvent e) {
    final l = layout;
    if (widget.previewTime != null || _pointer != null || l == null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _onButton = l.button.contains(e.localPosition);
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    if (_onButton) return;
    _resumeAt = null;
    _autoStart = null;
    _frame.value++;
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (e.pointer != _pointer || l == null || _onButton || reducedMotion)
      return;
    _tracker!.addPosition(e.timeStamp, e.localPosition);
    final dx = e.localPosition.dx - _downAt.dx;
    if (dx.abs() <= 4 && scrub == null) return;
    if (scrub == null) {
      // A drag takes over from whatever plays; a roll in progress is simply replaced.
      _tapRoll = null;
      _settle = null;
    }
    final sign = dx >= 0 ? 1.0 : -1.0;
    final progress = dx.abs() / (l.size.width * 0.55);
    final old = scrub;
    if (old != null && old.$1 == sign && progress.floor() > old.$2.floor())
      HapticFeedback.lightImpact();
    scrub = (sign, progress);
    wake();
    _frame.value++;
  }

  void _up(PointerEvent e) {
    final l = layout;
    if (e.pointer != _pointer || l == null) return;
    _pointer = null;
    final dx = e.localPosition.dx - _downAt.dx;
    if (_onButton) {
      if (e is PointerUpEvent && l.button.contains(e.localPosition))
        widget.onAction?.call();
      return;
    }
    final moved = dx.abs() > 4;
    final s = scrub;
    if (s != null) {
      final whole = s.$2.floorToDouble();
      final p = s.$2 - whole;
      final vx = e is PointerUpEvent
          ? _tracker!.getVelocity().pixelsPerSecond.dx
          : 0.0;
      final fling = vx * s.$1 > 500;
      final target = (p > 0.5 || fling) ? whole + 1 : whole;
      if (target > whole) HapticFeedback.lightImpact();
      _settle = (s.$2, target, s.$1, now);
      scrub = null;
    } else if (!moved && e is PointerUpEvent) {
      HapticFeedback.lightImpact();
      if (reducedMotion) {
        _dim = now;
      } else {
        _settle = null;
        _tapRoll = now;
      }
    }
    if (widget.autoPlay && !reducedMotion) _resumeAt = now + _M.resume;
    wake();
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final old = layout;
        final l = layout =
            old != null && old.same(size, media.padding, widget.word)
            ? old
            : _Layout(size, media.padding, widget.word);
        if (old == null)
          WidgetsBinding.instance.addPostFrameCallback((_) => wake());
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(painter: _ChromePainter(widget, l, _fonts)),
              ),
              Semantics(
                label: widget.word,
                hint: 'Swipe sideways to roll the word, or tap it.',
                child: CustomPaint(
                  painter: _WordPainter(this, _frame, media.devicePixelRatio),
                ),
              ),
              Positioned.fromRect(
                rect: l.button,
                child: Semantics(
                  button: true,
                  label: widget.action,
                  onTap: widget.onAction,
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

class _WordPainter extends CustomPainter {
  _WordPainter(this.state, Listenable frame, this.dpr) : super(repaint: frame);
  final SwipeFlipWordState state;
  final double dpr;
  final _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    final shader = state.shader;
    if (l == null || shader == null) return;
    final r = state.roll;
    final image = state.layer(l, dpr);
    shader
      ..setFloat(0, l.size.width)
      ..setFloat(1, l.layerHeight)
      ..setFloat(2, l.size.width / 2)
      ..setFloat(3, l.layerHeight / 2)
      ..setFloat(4, l.radius)
      ..setFloat(5, _M.focal)
      ..setFloat(6, l.left)
      ..setFloat(7, l.width)
      ..setFloat(8, r.direction)
      ..setFloat(9, 0)
      ..setFloat(10, r.a)
      ..setFloat(11, r.b)
      ..setFloat(12, r.sign)
      ..setFloat(13, r.overshoot)
      ..setImageSampler(0, image, filterQuality: FilterQuality.low);
    _paint
      ..shader = shader
      ..color = Color.fromRGBO(255, 255, 255, state.dimming);
    canvas.save();
    canvas.translate(0, l.layerTop);
    canvas.drawRect(Rect.fromLTWH(0, 0, l.size.width, l.layerHeight), _paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WordPainter old) => old.dpr != dpr || old.state != state;
}

/// The violet page, the lesson labels, the caption, the page dots and the button: they never move.
class _ChromePainter extends CustomPainter {
  _ChromePainter(this.w, this.l, this.fonts);
  final SwipeFlipWord w;
  final _Layout l;
  final int fonts;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    canvas.drawRect(Offset.zero & size, Paint()..color = _violet);
    final label = typeStyle(
      11,
      _lilac.withValues(alpha: .75),
      kerning: 1.6,
      family: _family,
    );
    final lesson = textPainter(w.lesson, label);
    final topic = textPainter(w.topic, label);
    final top = l.insets.top + 16;
    lesson.paint(canvas, Offset(24, top));
    topic.paint(canvas, Offset(width - 24 - topic.width + 1.6, top));

    // The caption: 17 pt medium with 4 pt between lines, centred.
    final caption = textPainter(
      w.caption,
      typeStyle(
        17,
        _lilac,
        weight: FontWeight.w500,
        lineHeight: 17 * 1.1934 + 4,
      ),
      width: width - 48,
      align: TextAlign.center,
    );
    caption.paint(canvas, Offset(24, l.below - 2));

    // Page dots: a pink capsule and two lilac dots, centred.
    final dots = Paint()..color = _pink;
    var x = (width - 44) / 2;
    final cy = l.dotsY + 3;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, l.dotsY, 20, 6),
        const Radius.circular(3),
      ),
      dots,
    );
    dots.color = _lilac.withValues(alpha: .4);
    x += 26;
    canvas.drawCircle(Offset(x + 3, cy), 3, dots);
    x += 12;
    canvas.drawCircle(Offset(x + 3, cy), 3, dots);

    final b = l.button;
    canvas.drawRRect(
      RRect.fromRectAndRadius(b, const Radius.circular(28)),
      Paint()..color = _pink,
    );
    final action = textPainter(
      w.action,
      typeStyle(15, _violet, kerning: .6, family: _family),
    );
    action.paint(
      canvas,
      b.center - Offset((action.width - .6) / 2, action.height / 2),
    );
  }

  @override
  bool shouldRepaint(_ChromePainter old) =>
      old.w != w || old.l != l || old.fonts != fonts;
}
