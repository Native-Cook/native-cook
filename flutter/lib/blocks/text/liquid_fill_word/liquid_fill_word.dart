import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = LiquidFillWordMotion;

/// The fill shader, loaded once.
abstract final class LiquidFillWordResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/text/liquid_fill_word/fill.frag',
    );
  }
}

/// Paytone One, bundled with the block (OFL, `assets/PaytoneOne-OFL.txt`).
const _paytone = 'LiquidFillWordPaytoneOneRegular';

/// A number easing towards a target on the block's clock (Swift's shared `Tween`).
class _Tween {
  _Tween(double value) : _from = value, _to = value;
  double _from, _to, _start = 0, _duration = 0;
  Curve _curve = Curves.linear;

  double value(double t) {
    if (_duration <= 0) return _to;
    final k = ((t - _start) / _duration).clamp(0.0, 1.0);
    return _from + (_to - _from) * _curve.transform(k);
  }

  void set(double v) {
    _from = _to = v;
    _duration = 0;
  }

  void retarget(double target, double at, double duration, Curve curve) {
    _from = value(at);
    _to = target;
    _start = at;
    _duration = duration;
    _curve = curve;
  }
}

/// Liquid Fill Word — a big word filled with three flat liquids. The letters are a mask over a
/// field coloured by level: lime at the bottom, green above it and salmon on top, each with its own
/// wavy surface, plus green blobs (salmon at their cores) swirling in the lime near its surface; the
/// letter edges wobble a little, like a meniscus. Dragging up or down pours or drains it; 2 s after
/// the last touch the word fills back up (1.2 s) and the loop starts over. Autoplay drains and
/// pours it every 8 s. Reduced motion: full and still (a finger still pours).
class LiquidFillWord extends StatefulWidget {
  const LiquidFillWord({
    super.key,
    this.word = 'Liquid',
    this.label = 'Fluid type',
    this.issue = 'No. 07',
    this.caption = 'Three liquids, one level.',
    this.levelLabel = 'Level',
    this.hint = 'Drag up or down to pour',
    this.autoPlay = true,
    this.previewTime,
  });

  final String word, label, issue, caption, levelLabel, hint;

  /// Drains and pours the word by itself, every [LiquidFillWordMotion.loop] seconds.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<LiquidFillWord> createState() => LiquidFillWordState();
}

class LiquidFillWordState extends State<LiquidFillWord>
    with SingleTickerProviderStateMixin, EngineClock {
  final repaint = ValueNotifier(0);
  final liquid = LiquidFillWordLiquid();
  late final _painter = _Painter(this, repaint);
  ui.FragmentShader? shader;

  /// Loop time and the swirl's own time (which keeps running under a finger).
  double clock = 0, _swirl = 0;
  bool manual = false;
  final _level = _Tween(_M.full), _blobs = _Tween(1), _slosh = _Tween(.35);
  double? _dragFrom;
  double _dragStartY = 0;
  int? _pointer;
  bool _atLimit = false;
  double? _settleAt, _resumeAt;
  EdgeInsets insets = EdgeInsets.zero;
  double dpr = 3;

  // The word's mask, made once per (width, size, pixel ratio, fonts).
  ui.Image? wordImage;
  Object? _wordKey;

  bool get _plays =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  void initState() {
    super.initState();
    if (LiquidFillWordResources.ready) {
      shader = LiquidFillWordResources.program!.fragmentShader();
    } else {
      LiquidFillWordResources.load().then((_) {
        if (!mounted) return;
        shader = LiquidFillWordResources.program!.fragmentShader();
        repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _wordKey = null;
    repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    shader?.dispose();
    wordImage?.dispose();
    repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(LiquidFillWord oldWidget) {
    super.didUpdateWidget(oldWidget);
    repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => repaint.value++;

  @override
  bool get moving => widget.previewTime == null && (!reducedMotion || manual);

  @override
  void onTick(double now, double dt) {
    if (!reducedMotion) _swirl = (_swirl + dt) % _M.loop;
    if (manual) {
      final settleAt = _settleAt;
      if (settleAt != null && now >= settleAt) {
        _settleAt = null;
        _level.retarget(_M.full, settleAt, _M.settle, Curves.easeInOut);
        _blobs.retarget(1, settleAt, _M.settle, Curves.easeInOut);
        _slosh.retarget(.35, settleAt, _M.settle, Curves.easeInOut);
        _resumeAt = settleAt + _M.settle;
      }
      final resumeAt = _resumeAt;
      if (resumeAt != null && now >= resumeAt) {
        _resumeAt = null;
        manual = false;
        clock = 0;
      }
    } else if (_plays) {
      clock = (clock + dt) % _M.loop;
      if (_M.loop - clock < 1e-9) clock = 0;
    }
    repaint.value++;
  }

  /// The swirl's phase, 0 … 2π once per loop.
  double get phase {
    final preview = widget.previewTime;
    if (preview != null) return 2 * math.pi * (preview % _M.loop) / _M.loop;
    if (reducedMotion) return 0;
    return 2 * math.pi * _swirl / _M.loop;
  }

  /// Writes this frame's liquid into [liquid].
  void frameLiquid() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.liquid(preview % _M.loop, liquid);
    } else if (manual) {
      final l = _level.value(now);
      liquid
        ..lime = l
        ..green = l + _M.greenBand
        ..salmon = l + _M.salmonBand
        ..blobs = _blobs.value(now)
        ..slosh = _slosh.value(now);
    } else if (_plays) {
      _M.liquid(clock, liquid);
    } else {
      liquid.rest();
    }
    if (reducedMotion && widget.previewTime == null) liquid.slosh = 0;
  }

  // MARK: touch

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    frameLiquid();
    final current = liquid.lime;
    _dragFrom = current;
    _dragStartY = e.localPosition.dy;
    manual = true;
    _settleAt = _resumeAt = null;
    _level.set(current);
    _blobs.retarget(.5, now, .4, Curves.easeOut);
    _slosh.retarget(1, now, .4, Curves.easeOut);
    HapticFeedback.lightImpact();
    wake();
    repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    pourTo(
      (_dragFrom ?? _M.full) -
          (e.localPosition.dy - _dragStartY) / _M.dragRange,
    );
  }

  /// Sets the level under the finger (eased over 0.18 s), with a tap at either end of the range.
  void pourTo(double level) {
    final target = math.min(_M.full, math.max(_M.empty, level));
    _level.retarget(target, now, .18, Curves.easeOut);
    final limit = target >= _M.full || target <= _M.empty;
    if (limit && !_atLimit) HapticFeedback.lightImpact();
    _atLimit = limit;
    repaint.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _dragFrom = null;
    _settleAt = now + _M.userHold;
    wake();
  }

  /// A semantic increase/decrease: pours or drains by a tenth, then settles like a drag.
  void _nudge(double by) {
    frameLiquid();
    final from = liquid.lime;
    if (!manual) {
      manual = true;
      _level.set(from);
      _blobs.retarget(.5, now, .4, Curves.easeOut);
      _slosh.retarget(1, now, .4, Curves.easeOut);
    }
    _resumeAt = null;
    pourTo(from + by);
    _settleAt = now + _M.userHold;
    wake();
  }

  /// The word's mask for the layout: the word in white over a 20 % veil spanning its canvas, so
  /// the shader's wobbled samples never leave the image (as Swift's veil keeps SwiftUI's layer).
  ui.Image wordMask(Size canvas, double fontSize, double dpr) {
    final key = (canvas, fontSize, dpr, widget.word);
    final cached = wordImage;
    if (cached != null && key == _wordKey) return cached;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(dpr);
    c.drawRect(Offset.zero & canvas, Paint()..color = rgb(0xFFFFFF, .2));
    final p = TextPainter(
      text: TextSpan(
        text: widget.word,
        style: TextStyle(
          fontFamily: _paytone,
          fontSize: fontSize,
          color: const Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final inkW = _M.inkWidth * fontSize;
    paintBaseline(
      c,
      p,
      (canvas.width - inkW) / 2 - _M.inkLeft * fontSize,
      24 + _M.inkTop * fontSize,
    );
    p.dispose();
    final pic = rec.endRecording();
    final image = pic.toImageSync(
      (canvas.width * dpr).ceil(),
      (canvas.height * dpr).ceil(),
    );
    pic.dispose();
    wordImage?.dispose();
    wordImage = image;
    _wordKey = key;
    return image;
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    dpr = MediaQuery.devicePixelRatioOf(context);
    frameLiquid();
    final percent = (_M.clamp(liquid.lime) * 100).round();
    return ColoredBox(
      color: rgb(0x93B0A1),
      child: Semantics(
        label: '${widget.word}. ${widget.levelLabel} $percent percent',
        hint: widget.hint,
        value: '$percent percent',
        increasedValue: '${math.min(100, percent + 10)} percent',
        decreasedValue: '${math.max(0, percent - 10)} percent',
        onIncrease: () => _nudge(.1),
        onDecrease: () => _nudge(-.1),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: CustomPaint(painter: _painter, size: Size.infinite),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final LiquidFillWordState s;
  final _fill = Paint();
  final _shaderPaint = Paint();

  static final _ink = rgb(0x1F3329);

  // iOS tracks its system font by size; Flutter does not.
  static TextStyle _sys(
    double size,
    Color color,
    FontWeight weight, {
    double tracking = 0,
    bool tabular = false,
  }) {
    final track = switch (size) {
      13 => -.08,
      15 => -.23,
      17 => -.43,
      _ => 0.0,
    };
    return typeStyle(
      size,
      color,
      weight: weight,
      kerning: tracking + track,
      tabular: tabular,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = s.widget;
    final top = s.insets.top, bottom = s.insets.bottom;
    s.frameLiquid();
    final liquid = s.liquid;

    // Header.
    final label = textPainter(w.label, _sys(15, _ink, FontWeight.w600));
    final issue = textPainter(
      w.issue,
      _sys(15, _ink.withValues(alpha: .55), FontWeight.w500, tabular: true),
    );
    final headH = math.max(label.height, issue.height);
    final headTop = top + 14;
    label.paint(canvas, Offset(28, headTop + (headH - label.height) / 2));
    issue.paint(
      canvas,
      Offset(
        size.width - 28 - issue.width,
        headTop + (headH - issue.height) / 2,
      ),
    );

    // The meter's parts, measured to stack it on the bottom edge.
    final fraction = _M.clamp(liquid.lime);
    final percent = (fraction * 100).round();
    final level = textPainter(
      w.levelLabel.toUpperCase(),
      _sys(13, _ink.withValues(alpha: .6), FontWeight.w600, tracking: 1.2),
    );
    final number = textPainter(
      '$percent',
      TextStyle(fontFamily: _paytone, fontSize: 64, color: _ink),
    );
    final sign = textPainter(
      '%',
      TextStyle(fontFamily: _paytone, fontSize: 26, color: _ink),
    );
    final hint = textPainter(
      w.hint,
      _sys(13, _ink.withValues(alpha: .5), FontWeight.w500),
    );
    final numberBase = number.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final signBase = sign.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final rowAscent = math.max(numberBase, signBase);
    final rowH =
        rowAscent +
        math.max(number.height - numberBase, sign.height - signBase);
    final meterH = level.height + 2 + rowH + 10 + 4 + 14 + hint.height;
    final meterTop = size.height - bottom - 28 - meterH;

    // The word and the caption, centred between the header and the meter.
    final fontSize = math.min(
      110.0,
      (100 * (size.width - 48) / (_M.inkWidth * 100)).floorToDouble(),
    );
    final wordH = _M.inkHeight * fontSize + 48;
    final caption = textPainter(
      w.caption,
      _sys(17, _ink.withValues(alpha: .7), FontWeight.w500),
      width: size.width - 56,
      align: TextAlign.center,
    );
    final free = meterTop - (headTop + headH) - (wordH + 6 + caption.height);
    final wordTop = headTop + headH + math.max(0, free / 2);
    _word(
      canvas,
      Rect.fromLTWH(0, wordTop, size.width, wordH),
      fontSize,
      liquid,
    );
    caption.paint(canvas, Offset(28, wordTop + wordH + 6));

    // The meter.
    var y = meterTop;
    level.paint(canvas, Offset(28, y));
    y += level.height + 2;
    final baseline = y + rowAscent;
    paintBaseline(canvas, number, 28, baseline);
    paintBaseline(canvas, sign, 28 + number.width + 2, baseline);
    y += rowH + 10;
    final track = Rect.fromLTWH(28, y, size.width - 56, 4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(track, const Radius.circular(2)),
      _fill..color = _ink.withValues(alpha: .12),
    );
    if (fraction > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(28, y, track.width * fraction, 4),
          const Radius.circular(2),
        ),
        _fill..color = _ink,
      );
    }
    y += 4 + 14;
    hint.paint(canvas, Offset(28, y));
  }

  void _word(
    Canvas canvas,
    Rect rect,
    double fontSize,
    LiquidFillWordLiquid liquid,
  ) {
    final shader = s.shader;
    if (shader == null) return;
    final image = s.wordMask(rect.size, fontSize, s.dpr);
    shader
      ..setFloat(0, rect.width)
      ..setFloat(1, rect.height)
      ..setFloat(2, s.phase)
      ..setFloat(3, liquid.lime)
      ..setFloat(4, liquid.green)
      ..setFloat(5, liquid.salmon)
      ..setFloat(6, liquid.blobs)
      ..setFloat(7, liquid.slosh)
      ..setFloat(8, 24 + _M.inkHeight * fontSize)
      ..setFloat(9, 24)
      ..setImageSampler(0, image, filterQuality: FilterQuality.low);
    canvas
      ..save()
      ..translate(rect.left, rect.top)
      ..drawRect(Offset.zero & rect.size, _shaderPaint..shader = shader)
      ..restore();
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
