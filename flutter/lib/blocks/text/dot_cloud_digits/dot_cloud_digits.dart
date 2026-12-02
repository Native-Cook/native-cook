import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DotCloudMotion;

/// What is shown at a moment: number [a] turning into [b], [tau] seconds into the transition
/// (null: resting on [b]); under Reduce Motion [fade] is the cross-fade from a to b, 0...1.
typedef DotCloudShown = ({int a, int b, double? tau, double? fade});

/// Dot Cloud Digits: a month's numbers, each drawn by the letters of its own name. A big number is
/// outlined by 150 small capitals that spell it along the glyph's contours (Poppins SemiBold), on a
/// black field of faint letters that twinkle. Changing the number scatters the letters into a slow,
/// swirling cloud below the figure and gathers them into the next outline.
///
/// Autoplay (9 s): three numbers of 3 s, each resting 1.2 s, then a 1.8 s transition. A drag
/// pushes the outline's letters away from the finger and they spring back on release; a tap moves
/// to the next number; 2 s after the last touch the screen returns to the first number and the loop
/// starts again. Reduce Motion: no loop, cloud or twinkle; a tap cross-fades (0.4 s).
class DotCloudDigits extends StatefulWidget {
  const DotCloudDigits({
    super.key,
    this.stats = dotCloudSamples,
    this.title = 'OCTOBER IN NUMBERS',
    this.autoPlay = true,
    this.previewTime,
  });

  final List<DotCloudStat> stats;
  final String title;
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken `% loop`).
  final double? previewTime;

  @override
  State<DotCloudDigits> createState() => DotCloudDigitsState();
}

class DotCloudDigitsState extends State<DotCloudDigits>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _DotCloudPainter(this, _frame);
  EdgeInsets insets = EdgeInsets.zero;

  /// The autoplay loop's t = 0 (it may lie ahead while a return plays), or null.
  double? _autoStart;

  /// The manual state: number [to], reached from [_from] by a transition that began at [_since].
  int _from = 0, to = 0;
  double? _since;
  Offset? finger;
  double? _pressedAt, _releasedAt;
  bool _dragging = false;
  Offset _downAt = Offset.zero;
  double? _resumeAt, _clearFadeAt, _fadeSince;
  int _labelled = 0;

  @override
  void initState() {
    super.initState();
    if (widget.autoPlay) _autoStart = 0;
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced && widget.previewTime == null) {
      final s = shown(now);
      _from = to = s.b;
      _since = _resumeAt = null;
      _autoStart = null;
    } else if (!reduced && widget.autoPlay && _since == null) {
      _autoStart = now;
    }
    _frame.value++;
  }

  /// The loop clock for twinkles and glints.
  double get loopT {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    final start = _autoStart;
    return start == null ? now : now - start;
  }

  DotCloudShown shown(double at) {
    final n = widget.stats.length;
    final preview = widget.previewTime;
    final start = preview != null ? 0.0 : _autoStart;
    final time = preview != null ? preview % _M.loop : at;
    if (start != null && time >= start && (preview != null || !reducedMotion)) {
      final e = (time - start) % _M.loop;
      final k = math.min(n - 1, e ~/ _M.slot);
      final within = e - k * _M.slot;
      if (within < _M.hold) return (a: k, b: k, tau: null, fade: null);
      return (a: k, b: (k + 1) % n, tau: within - _M.hold, fade: null);
    }
    final since = _since;
    if (since != null) {
      final tau = at - since;
      if (reducedMotion) {
        final f = clamp01(tau / .4);
        return (a: _from, b: to, tau: null, fade: f < 1 ? f : null);
      }
      if (tau < _M.transition) {
        return (a: _from, b: to, tau: math.max(0.0, tau), fade: null);
      }
    }
    return (a: to, b: to, tau: null, fade: null);
  }

  /// How hard the finger pushes, 0...1, springing back after release.
  double get push {
    final pressed = _pressedAt;
    if (pressed == null || reducedMotion) return 0;
    final held = 1 - math.exp(-12 * math.max(0, now - pressed));
    final released = _releasedAt;
    if (released == null) return held;
    final t = now - released;
    if (t > 1.2) return 0;
    return held * math.exp(-6 * t) * math.cos(11 * t);
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    return !reducedMotion || _since != null || _clearFadeAt != null;
  }

  @override
  void onTick(double now, double dt) {
    final clear = _clearFadeAt;
    if (clear != null && now >= clear) {
      _clearFadeAt = null;
      if (_since == _fadeSince) _since = null;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) _resume(now);
    final b = shown(now).b;
    if (b != _labelled) setState(() => _labelled = b);
    _frame.value++;
  }

  /// 2 s after the last touch: back to the first number, then the loop.
  void _resume(double at) {
    final since = _since;
    if (since != null && at - since < _M.transition) {
      _resumeAt = since + _M.transition;
      return;
    }
    _resumeAt = null;
    if (to != 0) {
      _from = to;
      to = 0;
      _since = at;
      _autoStart = at + _M.transition;
    } else {
      _autoStart = at;
    }
  }

  /// Takes the loop's current state over as the manual one.
  void _takeOver(double at) {
    _resumeAt = null;
    if (_autoStart == null) return;
    final s = shown(at);
    _from = s.a;
    to = s.b;
    final tau = s.tau;
    _since = tau == null ? null : at - tau;
    _autoStart = null;
  }

  void _scheduleResume() {
    _resumeAt = null;
    if (!widget.autoPlay || reducedMotion) return;
    _resumeAt = now + 2;
  }

  /// The next number (a tap, and the semantic action).
  void advance() {
    if (widget.previewTime != null) return;
    final at = now;
    _takeOver(at);
    final since = _since;
    if (since != null && at - since < (reducedMotion ? .4 : _M.transition)) {
      _scheduleResume();
      return;
    }
    _from = to;
    to = (to + 1) % widget.stats.length;
    _since = at;
    HapticFeedback.lightImpact();
    if (reducedMotion) {
      _fadeSince = at;
      _clearFadeAt = at + .45;
    }
    _scheduleResume();
    _frame.value++;
    wake();
  }

  void _down(PointerDownEvent event) {
    if (widget.previewTime != null) return;
    _dragging = true;
    _takeOver(now);
    finger = _downAt = event.localPosition;
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (!_dragging || reducedMotion) return;
    if ((event.localPosition - _downAt).distance > 6) {
      if (_pressedAt == null || _releasedAt != null) {
        _pressedAt = now;
        _releasedAt = null;
        HapticFeedback.lightImpact();
      }
      finger = event.localPosition;
    }
  }

  void _up(PointerEvent event) {
    if (!_dragging) return;
    _dragging = false;
    final moved = (event.localPosition - _downAt).distance > 6;
    if (moved && _pressedAt != null && !reducedMotion) {
      _releasedAt = now;
      _scheduleResume();
    } else {
      advance();
    }
    wake();
  }

  @override
  void didUpdateWidget(DotCloudDigits oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stats != widget.stats) _painter.drop();
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    _painter.dispose();
    _frame.dispose();
    super.dispose();
  }

  String _title(String t) => t
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final s = widget.stats[_labelled];
    return Semantics(
      container: true,
      button: true,
      label: '${_title(widget.title)}: ${s.value} ${s.caption}',
      onTap: advance,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: CustomPaint(painter: _painter, size: Size.infinite),
      ),
    );
  }
}

class _DotCloudPainter extends CustomPainter {
  _DotCloudPainter(this.state, Listenable frame) : super(repaint: frame) {
    PaintingBinding.instance.systemFonts.addListener(drop);
  }

  final DotCloudDigitsState state;

  static const family = 'DotCloudDigitsPoppinsSemiBold';
  static const _ink = Color(0xFFF5F2ED);
  static const _back = Color(0xFF040405);
  static const _atlasScale = 3.0;
  static const _capacity = _M.stars + 2 * _M.particles;

  DotCloudShapes? _shapes;
  ui.Image? _atlas;

  /// Per letter: the sprite rect in atlas pixels (l, t, r, b) and its centre inside it (x, y).
  final _sprites = <String, Float32List>{};

  final _transforms = Float32List(_capacity * 4);
  final _rects = Float32List(_capacity * 4);
  final _colors = Int32List(_capacity);
  int _count = 0;
  final _paint = Paint();
  final _atlasPaint = Paint()..filterQuality = FilterQuality.medium;

  static TextStyle style(double size, Color color, {double tracking = 0}) =>
      TextStyle(
        fontFamily: family,
        fontSize: size,
        color: color,
        letterSpacing: tracking,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
      );

  void drop() {
    _shapes = null;
    _atlas?.dispose();
    _atlas = null;
    _sprites.clear();
  }

  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(drop);
    drop();
  }

  void _bake(DotCloudShapes shapes) {
    final painters = [
      for (final l in shapes.letters)
        TextPainter(
          text: TextSpan(text: l, style: style(_M.letterSize, _ink)),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout(),
    ];
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_atlasScale);
    var x = 0.0, height = 0.0;
    for (var i = 0; i < painters.length; i++) {
      final p = painters[i];
      final w = p.width + 4, h = p.height + 4;
      p.paint(canvas, Offset(x + 2, 2));
      _sprites[shapes.letters[i]] = Float32List.fromList([
        x * _atlasScale,
        0,
        (x + w) * _atlasScale,
        h * _atlasScale,
        (2 + p.width / 2) * _atlasScale,
        (2 + p.height / 2) * _atlasScale,
      ]);
      x += w;
      height = math.max(height, h);
      p.dispose();
    }
    final picture = recorder.endRecording();
    _atlas = picture.toImageSync(
      (x * _atlasScale).ceil() + 1,
      (height * _atlasScale).ceil() + 1,
    );
    picture.dispose();
  }

  /// Queues letter [ch] centred at (x, y), [scale] times its size, at [alpha].
  void _add(String ch, double x, double y, double scale, double alpha) {
    final sprite = _sprites[ch];
    if (sprite == null || alpha <= .002 || _count >= _capacity) return;
    final k = scale / _atlasScale;
    final j = _count * 4;
    _transforms[j] = k;
    _transforms[j + 1] = 0;
    _transforms[j + 2] = x - k * sprite[4];
    _transforms[j + 3] = y - k * sprite[5];
    _rects[j] = sprite[0];
    _rects[j + 1] = sprite[1];
    _rects[j + 2] = sprite[2];
    _rects[j + 3] = sprite[3];
    _colors[_count] = ((clamp01(alpha) * 255).round() << 24) | 0xFFFFFF;
    _count++;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final widget = state.widget;
    canvas.drawRect(Offset.zero & size, _paint..color = _back);
    var shapes = _shapes;
    if (shapes == null || shapes.size != size) {
      drop();
      shapes = _shapes = DotCloudShapes(widget.stats, size);
    }
    if (_atlas == null) _bake(shapes);
    final atlas = _atlas!;

    final reduce = state.reducedMotion;
    final s = state.shown(state.now);
    final tau = s.tau;
    final loopT = state.loopT;
    final words = shapes.words;
    _count = 0;

    // Background letters.
    final starFlip = tau == null ? 0.0 : _M.ease(math.min(1, tau / .9));
    final swap = tau == null ? 0.0 : math.sin(math.pi * starFlip);
    final starWord = starFlip < .5 ? words[s.a] : words[s.b];
    for (var i = 0; i < shapes.stars.length; i++) {
      final star = shapes.stars[i];
      final twinkle = reduce
          ? .6
          : .5 +
                .5 *
                    math.sin(
                      2 * math.pi * (star.cycles * loopT / _M.loop) +
                          star.phase,
                    );
      _add(
        starWord[i % starWord.length],
        star.point.dx,
        star.point.dy,
        star.scale,
        (star.base + .32 * twinkle) * (1 - .8 * swap),
      );
    }

    // The figure.
    final a = shapes.targets[s.a], b = shapes.targets[s.b];
    final strength = reduce ? 0.0 : state.push;
    final f = state.finger;
    final fade = s.fade;
    for (var i = 0; i < _M.particles; i++) {
      if (fade != null) {
        final wa = words[s.a], wb = words[s.b];
        _add(wa[i % wa.length], a[i].dx, a[i].dy, 1, 1 - fade);
        _add(wb[i % wb.length], b[i].dx, b[i].dy, 1, fade);
        continue;
      }
      double x, y, p = 0;
      if (tau != null) {
        p = _M.easeInOut(
          clamp01((tau - shapes.delay[i]) / (_M.transition - _M.maxDelay)),
        );
        shapes.travel(i, a[i], b[i], p);
        x = shapes.x;
        y = shapes.y;
      } else {
        x = b[i].dx;
        y = b[i].dy;
      }
      if (strength != 0 && f != null) {
        final dx = x - f.dx, dy = y - f.dy;
        final dist = math.max(1.0, math.sqrt(dx * dx + dy * dy));
        if (dist < 90) {
          final q = 1 - dist / 90;
          final k = q * q * 46 * strength;
          x += dx / dist * k;
          y += dy / dist * k;
        }
      }
      final bump = math.sin(math.pi * p);
      final glintBase = math.max(
        0.0,
        math.cos(2 * math.pi * (i / _M.particles - loopT / _M.slot)),
      );
      final glint = reduce ? 1.0 : .8 + .2 * math.pow(glintBase, 6);
      final word = p < .5 ? words[s.a] : words[s.b];
      _add(word[i % word.length], x, y, 1 - .3 * bump, (1 - .5 * bump) * glint);
    }
    canvas.drawRawAtlas(
      atlas,
      Float32List.sublistView(_transforms, 0, _count * 4),
      Float32List.sublistView(_rects, 0, _count * 4),
      Int32List.sublistView(_colors, 0, _count),
      BlendMode.modulate,
      null,
      _atlasPaint,
    );

    _chrome(canvas, size, shapes, s);
  }

  void _chrome(
    Canvas canvas,
    Size size,
    DotCloudShapes shapes,
    DotCloudShown s,
  ) {
    final widget = state.widget;
    final insets = state.insets;
    final tau = s.tau;
    final p = tau != null
        ? math.min(1.0, tau / _M.transition)
        : (s.fade ?? 1.0);
    final outT = tau != null ? _M.ease(math.min(1, p / .35)) : (s.fade ?? 1.0);
    final inT = tau != null
        ? _M.ease(math.max(0, (p - .6) / .4))
        : (s.fade ?? 1.0);
    final resting = tau == null && s.fade == null;
    final bar = _M.easeInOut(p);

    // Header: title and page counter.
    final head = style(12, _ink.withValues(alpha: .55), tracking: 2);
    final title = textPainter(widget.title, head);
    final top = insets.top + 20;
    title.paint(canvas, Offset(24, top));
    String counter(int k) =>
        '${(k + 1).toString().padLeft(2, '0')} / ${widget.stats.length.toString().padLeft(2, '0')}';
    void paintCounter(int k, double opacity) {
      if (opacity <= .002) return;
      final c = textPainter(counter(k), head);
      final at = Offset(size.width - 24 - c.width, top);
      paintGroup(canvas, at & c.size, opacity, () => c.paint(canvas, at));
    }

    if (!resting) paintCounter(s.a, 1 - outT);
    paintCounter(s.b, resting ? 1 : inT);

    // Caption: the old one leaves upwards, the new one rises in.
    final width = size.width - 48;
    if (!resting) {
      _caption(
        canvas,
        widget.stats[s.a],
        shapes.captionTop - 6 * outT,
        width,
        1 - outT,
      );
    }
    _caption(
      canvas,
      widget.stats[s.b],
      shapes.captionTop + (resting ? 0 : 8 * (1 - inT)),
      width,
      resting ? 1 : inT,
    );

    // Page bar.
    const gap = 6.0;
    final ons = [
      for (var i = 0; i < widget.stats.length; i++)
        resting
            ? (i == s.b ? 1.0 : 0.0)
            : (i == s.a ? 1 - bar : (i == s.b ? bar : 0.0)),
    ];
    var total = gap * (ons.length - 1);
    for (final on in ons) {
      total += 8 + 20 * on;
    }
    var x = (size.width - total) / 2;
    final y = size.height - math.max(insets.bottom, 20) - 28;
    for (final on in ons) {
      final w = 8 + 20 * on;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, 3),
          const Radius.circular(1.5),
        ),
        _paint..color = _ink.withValues(alpha: .25 + .65 * on),
      );
      x += w + gap;
    }
  }

  void _caption(
    Canvas canvas,
    DotCloudStat stat,
    double top,
    double width,
    double opacity,
  ) {
    if (opacity <= .002) return;
    final caption = textPainter(stat.caption, style(22, _ink));
    final word = textPainter(
      stat.word,
      style(11, _ink.withValues(alpha: .45), tracking: 3),
    );
    final height = caption.height + 10 + word.height;
    paintGroup(
      canvas,
      Rect.fromLTWH(24, top - 4, width, height + 8),
      opacity,
      () {
        _centred(canvas, caption, top, width);
        _centred(canvas, word, top + caption.height + 10, width);
      },
    );
  }

  /// Centred in the column, shrunk to fit as SwiftUI's `minimumScaleFactor(0.7)` does.
  void _centred(Canvas canvas, TextPainter painter, double top, double width) {
    final scale = painter.width > width
        ? math.max(.7, width / painter.width)
        : 1.0;
    canvas
      ..save()
      ..translate(24 + width / 2, top + painter.height / 2)
      ..scale(scale)
      ..clipRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: width / scale,
          height: painter.height,
        ),
      );
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DotCloudPainter old) => false;
}
