import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = MoodMaskVoiceMotion;
typedef _Levels = MoodMaskVoiceLevels;

/// The mask image, decoded once. Tests await [load] inside `runAsync`.
abstract final class MoodMaskVoiceResources {
  static ui.Image? mask;
  static Future<void>? _loading;
  static bool get ready => mask != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final data = await rootBundle.load(
      'lib/blocks/inputs/mood_mask_voice/assets/mask.png',
    );
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    mask = frame.image;
  }
}

/// A sculpted mask that listens and answers: hold anywhere and it listens (violet, a ring
/// pulsing round the microphone, the wave rising); let go and it warms to coral and speaks its
/// reply, mouth moving, then cools back to rest. autoPlay runs that exchange in an 8 s loop.
/// A release resumes the loop at the reply (3.4 s), as the Swift and React Native versions do.
class MoodMaskVoice extends StatefulWidget {
  const MoodMaskVoice({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.name = 'Mira',
    this.idle = 'Hold to talk',
    this.listening = 'Listening…',
    this.reply = 'That’s wonderful news. Tell me everything!',
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [MoodMaskVoiceMotion.loop]).
  final double? previewTime;
  final String name, idle, listening, reply;

  @override
  State<MoodMaskVoice> createState() => MoodMaskVoiceState();
}

class MoodMaskVoiceState extends State<MoodMaskVoice>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  double _loopOrigin = 0;

  /// The finger: when it went down and the levels it found.
  double? _holdStart;
  _Levels _holdFrom = const _Levels();
  _Levels _frozen = const _Levels();
  final _pointers = <int>{};

  bool get holding => _holdStart != null;

  /// The levels drawn now.
  _Levels get levels {
    final preview = widget.previewTime;
    if (preview != null) return _M.at(preview % _M.loop);
    if (reducedMotion) return const _Levels();
    final start = _holdStart;
    if (start != null) {
      // Analytic equivalents of RN's per-frame +/- dt ramps.
      final dt = math.max(0.0, now - start);
      return _Levels(
        mood: math.max(0, _holdFrom.mood - dt * 2),
        listen: math.min(1, _holdFrom.listen + dt * 4),
        speak: math.max(0, _holdFrom.speak - dt * 4),
        osc: now,
      );
    }
    if (!widget.autoPlay) return _frozen;
    return _M.at((now - _loopOrigin) % _M.loop);
  }

  @override
  void initState() {
    super.initState();
    if (!MoodMaskVoiceResources.ready) {
      MoodMaskVoiceResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MoodMaskVoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _holdStart = null;
      _frozen = const _Levels();
    }
    _frame.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || holding);

  @override
  void onTick(double now, double dt) => _frame.value++;

  void _down(PointerDownEvent e) {
    _pointers.add(e.pointer);
    if (reducedMotion || holding || widget.previewTime != null) return;
    _holdFrom = levels;
    _holdStart = now;
    HapticFeedback.lightImpact();
    _frame.value++;
    wake();
  }

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isNotEmpty || !holding) return;
    _frozen = levels;
    _holdStart = null;
    _loopOrigin = now - _M.replyAt;
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '${widget.name}, voice assistant. Hold to talk.',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: SizedBox.expand(
        child: CustomPaint(
          painter: _MaskPainter(this, MediaQuery.paddingOf(context), _frame),
        ),
      ),
    ),
  );
}

const _family = 'MoodMaskVoiceInstrumentSerifItalic';
final _paint = Paint();
final _layer = Paint();
final _atop = Paint()..blendMode = BlendMode.srcATop;
final _eyeHalo = Paint()
  ..color = rgb(0xE9E4FF)
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
final _glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 70);
final _mouth = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
final _ring = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1.5;

class _MaskPainter extends CustomPainter {
  _MaskPainter(this.state, this.safe, Listenable frame) : super(repaint: frame);
  final MoodMaskVoiceState state;
  final EdgeInsets safe;

  static final _text = rgb(0xF4F2FF);
  static final _dim = rgb(0x7D7A8F);

  @override
  void paint(Canvas canvas, Size size) {
    final v = state.levels;
    final w = state.widget;
    final faceY = safe.top + 64;
    final waveY = faceY + _M.faceHeight + 40;
    final micY = size.height - safe.bottom - 70;
    final cx = size.width / 2;
    final faceX = cx - _M.faceWidth / 2;
    final centre = Offset(cx, faceY + _M.faceHeight / 2);
    final rect = Rect.fromLTWH(faceX, faceY, _M.faceWidth, _M.faceHeight);
    final level = math.max(v.listen, v.speak);

    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
        _M.mix(0x0B0920, 0x1E0A0C, v.mood),
        rgb(0x050508),
      ]);
    canvas.drawRect(Offset.zero & size, _paint);
    _paint.shader = null;

    _glow.color = _M
        .mix(0xB07BFF, 0xFF3B2E, v.mood)
        .withValues(alpha: clamp01(.32 + .18 * v.mood + .1 * v.speak));
    canvas.drawCircle(centre, 150, _glow);

    // The face breathes about its centre; eyes and mouth go with it.
    final scale = 1 + .02 * v.listen + .015 * v.speak * math.sin(v.osc * 5);
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(scale)
      ..translate(-centre.dx, -centre.dy);
    final mask = MoodMaskVoiceResources.mask;
    if (mask != null) {
      final src = Rect.fromLTWH(
        0,
        0,
        mask.width.toDouble(),
        mask.height.toDouble(),
      );
      _layer.color = const Color(0xFFFFFFFF);
      // The mask, tinted by the gradient's hue (`.color`), kept to the mask's alpha. The tint is
      // laid over the mask with `srcATop`: a `dstIn` pass leaves the layer rect's antialiased
      // edge as a faint outline.
      canvas.saveLayer(rect, _layer);
      _paint
        ..color = const Color(0xFFFFFFFF)
        ..filterQuality = FilterQuality.medium;
      canvas
        ..drawImageRect(mask, src, rect, _paint)
        ..saveLayer(rect, _atop)
        ..drawImageRect(mask, src, rect, _paint);
      _paint
        ..blendMode = BlendMode.color
        ..shader = ui.Gradient.linear(
          Offset(cx, faceY),
          Offset(cx, faceY + _M.faceHeight),
          [
            _M.mix(0x4F5BFF, 0xFF3B2E, v.mood),
            _M.mix(0xB07BFF, 0xFFB25C, v.mood),
          ],
        );
      canvas
        ..drawRect(rect, _paint)
        ..restore();
      _paint.shader = null;
      _paint.blendMode = BlendMode.srcOver;
      canvas.restore();
    }

    // Skia BlurMask "solid": the halo and the core are combined before the opacity.
    final eyes = Rect.fromLTWH(
      faceX,
      faceY + _M.faceHeight * .488 - 20,
      _M.faceWidth,
      40,
    );
    paintGroup(canvas, eyes, .75 + .25 * level, () {
      _paint.color = rgb(0xE9E4FF);
      for (final x in const [.31, .69]) {
        final eye = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            faceX + _M.faceWidth * x - 17,
            faceY + _M.faceHeight * .488 - 2.5,
            34,
            5,
          ),
          const Radius.circular(2.5),
        );
        canvas
          ..drawRRect(eye, _eyeHalo)
          ..drawRRect(eye, _paint);
      }
    });

    final mouthOpen =
        v.speak *
        (.25 +
            .75 *
                math.sin(v.osc * 9).abs() *
                (.6 + .4 * math.sin(v.osc * 3.1)));
    final mouthAlpha = _M.smooth(mouthOpen * 6);
    if (mouthAlpha > 0) {
      final mouthH = 1 + 16 * mouthOpen, mouthW = 30 + 8 * mouthOpen;
      _mouth.color = rgb(0x14060F, mouthAlpha);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            faceX + _M.faceWidth * .49 - mouthW / 2,
            faceY + _M.faceHeight * .712 - mouthH / 2,
            mouthW,
            mouthH,
          ),
          const Radius.circular(8),
        ),
        _mouth,
      );
    }
    canvas.restore();

    // The wave: bars do not overlap, so the group's opacity is each bar's alpha.
    _paint.color = _M
        .mix(0xC9C3FF, 0xFFB25C, v.mood)
        .withValues(alpha: clamp01(.35 + .55 * level));
    final left = cx - (_M.bars - 1) * 8 / 2;
    for (var k = 0; k < _M.bars; k++) {
      final edge = math.sin(math.pi * (k + .5) / _M.bars);
      final amplitude =
          math.sin(v.osc * 6.2 + k * .7).abs() *
          (.5 + .5 * math.sin(k * 1.3 + v.osc * 3.1));
      final h = 3 + 34 * level * edge * amplitude;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left + k * 8 - 1.5, waveY - h / 2, 3, h),
          const Radius.circular(1.5),
        ),
        _paint,
      );
    }

    final ring = 40 + 16 * v.listen * (.5 + .5 * math.sin(v.osc * 7));
    _ring.color = Color.fromRGBO(255, 255, 255, clamp01(.12 + .3 * v.listen));
    canvas.drawCircle(Offset(cx, micY), ring, _ring);
    _paint.color = rgb(0x16141F);
    canvas.drawCircle(Offset(cx, micY), 34, _paint);
    _paint.color = _text;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - 6, micY - 14, 12, 20),
          const Radius.circular(6),
        ),
        _paint,
      )
      ..drawRect(Rect.fromLTWH(cx - 1, micY + 9, 2, 6), _paint);

    // The name, with its green dot, centred near the top.
    final name = textPainter(
      w.name,
      typeStyle(28, _text, family: _family, lineHeight: 32),
      maxLines: 1,
    );
    final nameW = name.width.ceilToDouble();
    final rowX = cx - (8 + 8 + nameW) / 2;
    final rowY = safe.top + 12;
    _paint.color = rgb(0x7CF0B0);
    canvas.drawCircle(Offset(rowX + 4, rowY + 17), 4, _paint);
    _line(canvas, name, rowX + 16, rowY + 1, 28, 32);

    // Captions cross-fade under the wave.
    final width = size.width - 56;
    final box = Rect.fromLTWH(28, waveY + 36, width, 76);
    final reply = _M.smooth((v.mood - .3) / .4);
    canvas
      ..save()
      ..clipRect(box);
    _caption(
      canvas,
      w.idle,
      _dim,
      box,
      _M.clamp(1 - math.max(v.listen, reply)),
    );
    _caption(canvas, w.listening, _text, box, v.listen);
    _caption(canvas, w.reply, _text, box, reply);
    canvas.restore();
  }

  /// TextKit with a fixed line height: the descent sits on the bottom of each line.
  void _line(
    Canvas canvas,
    TextPainter painter,
    double x,
    double top,
    double size,
    double lineHeight,
  ) {
    final baseline = lineHeight - .31 * size;
    final actual = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    painter.paint(canvas, Offset(x, top + baseline - actual));
  }

  void _caption(
    Canvas canvas,
    String text,
    Color color,
    Rect box,
    double opacity,
  ) {
    if (opacity <= .002) return;
    // One opaque style per colour keeps the painter cached; the fade is a small layer.
    final painter = textPainter(
      text,
      typeStyle(30, color, family: _family, lineHeight: 36),
      width: box.width,
      align: TextAlign.center,
    );
    paintGroup(
      canvas,
      box,
      opacity,
      () => _line(canvas, painter, box.left, box.top, 30, 36),
    );
  }

  @override
  bool shouldRepaint(_MaskPainter old) =>
      old.state != state || old.safe != safe;
}
