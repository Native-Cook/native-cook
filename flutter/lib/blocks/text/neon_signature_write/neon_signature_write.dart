import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'geometry.dart';

/// Timings of the sign (Swift `NeonSignatureWrite.M`).
abstract final class NeonSignatureWriteMotion {
  static const segment = 3.2;
  static const loop = segment * 3;
  static const hold = .8;
  static const off = .4;
  static const dark = .1;
  static const write = 1.5;
  static const ignite = .4;

  /// τ when the sign is fully lit.
  static const lit = write + ignite;

  /// The three tubes: when each starts on τ, and how long it runs.
  static const lags = [0.0, .18, .36];
  static const run = 1.1;
  static const stagger = .5;
  static const span = .5;

  /// τ when the last tube closes: the right edge of a drag.
  static const closed = .36 + run;
  static const idle = 2.0;
  static const fade = .25;
  static const switchOver = off + dark + lit;

  /// Fill brightness while igniting: two flickers, then on.
  static const igniteX = [0.0, .08, .16, .26, .34, .5, 1.0];
  static const igniteY = [0.0, .85, .15, .95, .4, 1.0, 1.0];

  /// Brightness while switching off: dips and catches twice, then cools.
  static const offX = [0.0, .1, .18, .28, .36, .55, 1.0];
  static const offY = [1.0, .25, .9, .15, .7, .35, 0.0];
}

typedef _M = NeonSignatureWriteMotion;

/// What the sign shows at one moment (Swift `Look`), filled in place.
class NeonLook {
  int word = 0;

  /// The write clock: 0…1.5 writing, 1.5…1.9 igniting, 1.9 lit.
  double tau = _M.lit;

  /// 0 on, 1 switched off.
  double off = 0;

  /// Extra glow while lit.
  double breath = 0;

  /// The whole sign's opacity (the reduced-motion cross-fade).
  double alpha = 1;

  void set(
    int word,
    double tau, {
    double off = 0,
    double breath = 0,
    double alpha = 1,
  }) {
    this.word = word;
    this.tau = tau;
    this.off = off;
    this.breath = breath;
    this.alpha = alpha;
  }

  /// `from` switches off, a beat of dark, then `to` is written and lit; [e] counts from the switch-off.
  void switchOver(int from, int to, double e) {
    if (e < _M.off) {
      set(from, _M.lit, off: e / _M.off);
    } else if (e < _M.off + _M.dark) {
      set(to, 0);
    } else {
      set(to, math.min(e - _M.off - _M.dark, _M.lit));
    }
  }

  /// The self-playing loop at [e] seconds.
  void loop(double e, int n) {
    final k = (e / _M.segment).floor() % n;
    final l = e - k * _M.segment;
    if (l < _M.hold) {
      set(k, _M.lit, breath: math.sin(math.pi * l / _M.hold));
    } else {
      switchOver(k, (k + 1) % n, l - _M.hold);
    }
  }
}

/// What a touch is playing (Swift `Manual`).
enum _Manual { none, scrub, play, next, fade }

/// Neon Signature Write — a script word on a dark wall that writes itself in neon: three tubes
/// (mint, rose, then the word's colour) trace every letter's outline left to right, the pen heads
/// burning white and throwing sparks, then the letters flicker on with a gradient fill and a halo
/// that lights the wall. Autoplay switches the word off and writes the next one every 3.2 s (loop
/// 9.6 s). Dragging across the sign scrubs the pen; a tap writes the next word; 2 s after the last
/// touch the sign returns to the first word and the loop starts over. Reduced motion: the first
/// word is shown lit and still, and a tap cross-fades to the next.
class NeonSignatureWrite extends StatefulWidget {
  const NeonSignatureWrite({
    super.key,
    this.words = NeonSignatureWriteWord.samples,
    this.autoPlay = false,
    this.caption = 'Open late',
    this.hint = 'Drag across the sign to write it',
    this.previewTime,
  });

  /// Each word's outline is baked in `outlines.dart` (Hurricane, OFL), keyed by its text.
  final List<NeonSignatureWriteWord> words;
  final bool autoPlay;
  final String caption, hint;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<NeonSignatureWrite> createState() => NeonSignatureWriteState();
}

class NeonSignatureWriteState extends State<NeonSignatureWrite>
    with SingleTickerProviderStateMixin, EngineClock {
  final repaint = ValueNotifier(0);
  final look = NeonLook();
  late final _painter = _Painter(this, repaint);

  /// The loop's time.
  double clock = 0;
  _Manual _manual = _Manual.none;
  int _mWord = 0, _mTo = 0;
  double _mTau = 0, _mStart = 0;

  bool _down = false, scrubbing = false;
  int _grabbed = 0;
  Offset _downAt = Offset.zero;
  double _lastUp = -1, _igniteAt = -1;

  /// When the idle return's switch-over to the first word started.
  double _returnAt = -1;
  EdgeInsets insets = EdgeInsets.zero;
  int _shownWord = -1;

  bool get manual => _manual != _Manual.none;
  bool get _plays =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  void dispose() {
    repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(NeonSignatureWrite oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.words != widget.words) _painter.drop();
    repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => repaint.value++;

  @override
  bool get moving => widget.previewTime == null && (_plays || manual || _down);

  @override
  void onTick(double now, double dt) {
    if (!manual) {
      if (_plays) clock = (clock + dt) % _M.loop;
    } else {
      if (_igniteAt >= 0 && now >= _igniteAt) {
        _igniteAt = -1;
        HapticFeedback.selectionClick();
      }
      _settle(now);
    }
    repaint.value++;
    _syncSemantics();
  }

  /// The look at this frame.
  NeonLook lookNow() {
    final preview = widget.previewTime;
    final n = widget.words.length;
    if (preview != null) {
      look.loop(preview % _M.loop, n);
    } else if (manual) {
      final e = now - _mStart;
      switch (_manual) {
        case _Manual.scrub:
          look.set(_mWord, _mTau);
        case _Manual.play:
          look.set(_mWord, math.min(_mTau + e, _M.lit));
        case _Manual.next:
          look.switchOver(_mWord, _mTo, e);
        case _Manual.fade:
          if (e < _M.fade) {
            look.set(_mWord, _M.lit, alpha: 1 - e / _M.fade);
          } else {
            look.set(_mTo, _M.lit, alpha: math.min((e - _M.fade) / _M.fade, 1));
          }
        case _Manual.none:
      }
    } else if (_plays) {
      look.loop(clock, n);
    } else {
      look.set(0, _M.lit);
    }
    return look;
  }

  bool _finished(double t) => switch (_manual) {
    _Manual.scrub => false,
    _Manual.play => _mTau + t - _mStart >= _M.lit,
    _Manual.next => t - _mStart >= _M.switchOver,
    _Manual.fade => t - _mStart >= _M.fade * 2,
    _Manual.none => true,
  };

  /// 2 s after the last touch, once what it started has finished, the sign returns to the first
  /// word and the loop starts over from its resting frame.
  void _settle(double t) {
    if (_down || _lastUp < 0 || t - _lastUp < _M.idle) return;
    if (_returnAt >= 0) {
      if (t - _returnAt >= (reducedMotion ? _M.fade * 2 : _M.switchOver))
        _restart();
      return;
    }
    if (!_finished(t)) return;
    final current = lookNow().word;
    if (current == 0) {
      _restart();
      return;
    }
    _start(reducedMotion ? _Manual.fade : _Manual.next, current, 0, t);
    _returnAt = t;
  }

  void _restart() {
    _manual = _Manual.none;
    _returnAt = -1;
    _lastUp = -1;
    clock = 0;
  }

  void _start(_Manual kind, int word, int to, double t, [double tau = 0]) {
    _manual = kind;
    _mWord = word;
    _mTo = to;
    _mStart = t;
    _mTau = tau;
  }

  void _syncSemantics() {
    final w = look.word;
    if (w != _shownWord && mounted) setState(() => _shownWord = w);
  }

  // MARK: touch

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _down) return;
    _down = true;
    scrubbing = false;
    _downAt = e.localPosition;
    _grabbed = lookNow().word;
    _returnAt = -1;
    _igniteAt = -1;
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_down || reducedMotion) return;
    if (!scrubbing && (e.localPosition - _downAt).distance <= 8) return;
    if (!scrubbing) {
      scrubbing = true;
      HapticFeedback.lightImpact();
    }
    final box = _painter
        .shapes(Size(context.size!.width, context.size!.height))[_grabbed]
        .box;
    final fraction = clamp01((e.localPosition.dx - box.left) / box.width);
    _start(_Manual.scrub, _grabbed, 0, now, fraction * _M.closed);
    repaint.value++;
  }

  void _pointerUp(PointerEvent e) {
    if (!_down) return;
    _down = false;
    final t = now;
    _lastUp = t;
    final n = widget.words.length;
    if (reducedMotion) {
      final from = lookNow().word;
      _start(_Manual.fade, from, (from + 1) % n, t);
      HapticFeedback.lightImpact();
    } else if (scrubbing && _manual == _Manual.scrub) {
      _start(_Manual.play, _mWord, 0, t, _mTau);
      _igniteAt = t + math.max(0, _M.write - _mTau);
    } else {
      final from = lookNow().word;
      _start(_Manual.next, from, (from + 1) % n, t);
      HapticFeedback.lightImpact();
      _igniteAt = t + _M.off + _M.dark + _M.write;
    }
    scrubbing = false;
    wake();
    repaint.value++;
  }

  /// A tap from assistive technology: write the next word.
  void next() {
    _pointerDown(const PointerDownEvent());
    _pointerUp(const PointerUpEvent());
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final word = widget.words[lookNow().word].text;
    return ColoredBox(
      color: _Painter.wall,
      child: Semantics(
        container: true,
        image: true,
        label: word,
        hint: widget.hint,
        onTap: widget.previewTime == null ? next : null,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: CustomPaint(painter: _painter, size: Size.infinite),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final NeonSignatureWriteState s;

  static final wall = rgb(0x060509);
  static final _tubes = [rgb(0x3DFFC4), rgb(0xFF6FAE)];
  static const _white = Color(0xFFFFFFFF);

  List<NeonWordShape>? _shapes;
  Size _size = Size.zero;

  /// Per word: the wall light, the tube gradient and the whitened core gradient.
  final _light = <Shader>[], _tubeShader = <Shader>[], _coreShader = <Shader>[];

  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _blurred = Paint()..style = PaintingStyle.stroke;
  final _tube = Path(), _hot = Path(), _heads = Path();

  void drop() {
    _shapes = null;
    for (final list in [_light, _tubeShader, _coreShader]) {
      for (final sh in list) {
        sh.dispose();
      }
      list.clear();
    }
  }

  List<NeonWordShape> shapes(Size size) {
    final cached = _shapes;
    if (cached != null && size == _size) return cached;
    drop();
    _size = size;
    final words = s.widget.words;
    final out = _shapes = NeonSignatureWriteGeometry.layout(words, size);
    for (var i = 0; i < words.length; i++) {
      final w = words[i], shape = out[i];
      _light.add(
        ui.Gradient.radial(
          shape.centre,
          size.width * .95,
          [rgb(w.glow, .2), rgb(w.glow, .06), rgb(w.glow, 0)],
          const [0, .5, 1],
        ),
      );
      Offset turn(Offset p) {
        final d = p - shape.centre;
        final c = math.cos(NeonSignatureWriteGeometry.tilt),
            sn = math.sin(NeonSignatureWriteGeometry.tilt);
        return shape.centre +
            Offset(d.dx * c - d.dy * sn, d.dx * sn + d.dy * c);
      }

      final left = turn(Offset(shape.box.left, shape.box.center.dy));
      final right = turn(Offset(shape.box.right, shape.box.center.dy));
      _tubeShader.add(
        ui.Gradient.linear(left, right, [rgb(w.start), rgb(w.end)]),
      );
      _coreShader.add(
        ui.Gradient.linear(left, right, [
          _whiten(w.start, .5),
          _whiten(w.end, .45),
        ]),
      );
    }
    return out;
  }

  static Color _whiten(int hex, double amount) {
    int ch(int shift) {
      final v = (hex >> shift) & 0xFF;
      return (v + (255 - v) * amount).round();
    }

    return Color.fromARGB(255, ch(16), ch(8), ch(0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final all = shapes(size);
    final look = s.lookNow();
    if (look.word >= all.length) return;
    final shape = all[look.word];
    final w = s.widget.words[look.word];
    final ignite = clamp01((look.tau - _M.write) / _M.ignite);
    final fill =
        (look.tau >= _M.write
            ? interpolate(ignite, _M.igniteX, _M.igniteY)
            : 0) *
        interpolate(look.off, _M.offX, _M.offY) *
        look.alpha;
    final gain =
        1 +
        .45 *
            (ignite > .4 && ignite < 1
                ? math.sin(math.pi * (ignite - .4) / .6)
                : 0) +
        .1 * look.breath;
    final tubes = (1 - ignite) * look.alpha;
    final writing = math.min(look.tau / _M.write, 1) * tubes;

    // Light thrown on the wall.
    final light = math.max(fill * gain, writing * .55);
    if (light > .002) {
      canvas.drawRect(
        Offset.zero & size,
        _fill
          ..shader = _light[look.word]
          ..color = Color.fromRGBO(0, 0, 0, math.min(light, 1)),
      );
      _fill.shader = null;
    }
    if (tubes > .002 && look.tau > 0)
      _tubes2(canvas, shape, w, math.min(look.tau, _M.write), tubes);
    if (fill > .002) _fillWord(canvas, shape, w, look.word, fill, gain);
    _chrome(canvas, size, look);
  }

  void _tubes2(
    Canvas canvas,
    NeonWordShape shape,
    NeonSignatureWriteWord w,
    double tau,
    double alpha,
  ) {
    _hot.reset();
    _heads.reset();
    for (var layer = 0; layer < 3; layer++) {
      final run = clamp01((tau - _M.lags[layer]) / _M.run);
      if (run <= 0) continue;
      final colour = layer < 2 ? _tubes[layer] : rgb(w.glow);
      _tube.reset();
      for (final contour in shape.contours) {
        final p = clamp01((run - _M.stagger * contour.delay) / _M.span);
        if (p <= 0) continue;
        final m = contour.metric;
        if (p >= 1) {
          _tube.addPath(contour.path, Offset.zero);
        } else {
          _tube.addPath(m.extractPath(0, m.length * p), Offset.zero);
        }
        if (layer >= 2) continue;
        if (p < 1) {
          final head = m.getTangentForOffset(m.length * p)!.position;
          _heads.addOval(Rect.fromCircle(center: head, radius: 1.6));
          _hot.addPath(
            m.extractPath(m.length * math.max(p - .07, 0), m.length * p),
            Offset.zero,
          );
        }
        for (final spark in contour.sparks) {
          if (spark.layer != layer || p < spark.at) continue;
          final age = (p - spark.at) * _M.span * _M.run;
          if (age >= spark.life) continue;
          final x = spark.origin.dx + spark.vx * age;
          final y = spark.origin.dy + spark.vy * age + .5 * 260 * age * age;
          final vx = spark.vx, vy = spark.vy + 260 * age;
          final speed = math.max(math.sqrt(vx * vx + vy * vy), 1);
          canvas.drawLine(
            Offset(
              x - vx / speed * spark.length,
              y - vy / speed * spark.length,
            ),
            Offset(x, y),
            _line
              ..color = (spark.white ? _white : rgb(0x9FFCFF)).withValues(
                alpha: alpha * (1 - age / spark.life),
              )
              ..strokeWidth = spark.width,
          );
        }
      }
      canvas.drawPath(
        _tube,
        _blurred
          ..color = colour.withValues(alpha: .6 * alpha)
          ..strokeWidth = 3.5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawPath(
        _tube,
        _line
          ..color = colour.withValues(alpha: alpha)
          ..strokeWidth = 1.7,
      );
      canvas.drawPath(
        _tube,
        _line
          ..color = _white.withValues(alpha: .4 * alpha)
          ..strokeWidth = .6,
      );
    }
    // The pen heads: white-hot ends with a halo.
    canvas
      ..drawPath(
        _hot,
        _blurred
          ..color = _white.withValues(alpha: .9 * alpha)
          ..strokeWidth = 4,
      )
      ..drawPath(
        _heads,
        _fill
          ..color = rgb(0xD8FFF4, alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    _fill.maskFilter = null;
    canvas
      ..drawPath(
        _hot,
        _line
          ..color = _white.withValues(alpha: alpha)
          ..strokeWidth = 1.8,
      )
      ..drawPath(_heads, _fill..color = _white.withValues(alpha: alpha));
  }

  void _fillWord(
    Canvas canvas,
    NeonWordShape shape,
    NeonSignatureWriteWord w,
    int i,
    double level,
    double gain,
  ) {
    final bounds = shape.fill.getBounds().inflate(60);
    final glow = rgb(w.glow);
    // The halo: the filled word and a thick outline, blurred together.
    paintGroup(canvas, bounds, math.min(level * .55 * gain, 1), blur: 18, () {
      canvas
        ..drawPath(shape.fill, _fill..color = glow)
        ..drawPath(
          shape.fill,
          _blurred
            ..maskFilter = null
            ..color = glow
            ..strokeWidth = 6,
        );
    });
    // The tube's lit edge.
    paintGroup(canvas, bounds, math.min(level * gain, 1), blur: 3, () {
      canvas.drawPath(
        shape.fill,
        _blurred
          ..shader = _tubeShader[i]
          ..color = _white
          ..strokeWidth = 3.2,
      );
    });
    final a = Color.fromRGBO(0, 0, 0, math.min(level, 1));
    canvas
      ..drawPath(
        shape.fill,
        _blurred
          ..shader = _tubeShader[i]
          ..color = a
          ..strokeWidth = 1.2,
      )
      ..drawPath(
        shape.fill,
        _fill
          ..shader = _coreShader[i]
          ..color = a,
      );
    _blurred.shader = null;
    _fill.shader = null;
  }

  // MARK: chrome

  static TextStyle _mono(
    Color color,
    FontWeight weight, {
    double kerning = 0,
  }) => typeStyle(
    12,
    color,
    weight: weight,
    kerning: kerning,
    family: 'Menlo',
    tabular: true,
  );

  void _chrome(Canvas canvas, Size size, NeonLook look) {
    final words = s.widget.words;
    final current = words[look.word];
    final on = look.tau >= _M.write && look.off < .5;
    final top = s.insets.top + 16;
    final caption = textPainter(
      s.widget.caption.toUpperCase(),
      _mono(_white.withValues(alpha: .72), FontWeight.w600, kerning: 2.4),
    );
    final counter = textPainter(
      '${(look.word + 1).toString().padLeft(2, '0')} / ${words.length.toString().padLeft(2, '0')}',
      _mono(_white.withValues(alpha: .42), FontWeight.w500),
    );
    final rowH = math.max(caption.height, 7.0);
    final cy = top + rowH / 2;
    final dot = Offset(24 + 3.5, cy);
    if (on) {
      canvas.drawCircle(
        dot,
        3.5,
        _fill
          ..color = rgb(current.glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
      _fill.maskFilter = null;
    }
    canvas.drawCircle(
      dot,
      3.5,
      _fill..color = on ? rgb(current.glow) : _white.withValues(alpha: .25),
    );
    caption.paint(canvas, Offset(24 + 7 + 10, cy - caption.height / 2));
    counter.paint(
      canvas,
      Offset(size.width - 24 - counter.width, cy - counter.height / 2),
    );

    // The word chips and the hint above them.
    final bottom = size.height - s.insets.bottom - 24;
    var total = 0.0;
    for (var i = 0; i < words.length; i++) {
      total +=
          _chipLabel(words[i].text, i == look.word).width +
          28 +
          (i > 0 ? 8 : 0);
    }
    var x = (size.width - total) / 2;
    final chipTop = bottom - 32;
    for (var i = 0; i < words.length; i++) {
      final selected = i == look.word;
      final label = _chipLabel(words[i].text, selected);
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, chipTop, label.width + 28, 32),
        const Radius.circular(16),
      );
      if (selected) canvas.drawRRect(r, _fill..color = rgb(words[i].glow, .12));
      canvas.drawRRect(
        r.deflate(.5),
        _blurred
          ..maskFilter = null
          ..color = selected
              ? rgb(words[i].glow, .7)
              : _white.withValues(alpha: .1)
          ..strokeWidth = 1,
      );
      label.paint(canvas, Offset(x + 14, chipTop + 16 - label.height / 2));
      x += label.width + 28 + 8;
    }
    final hint = textPainter(
      s.widget.hint,
      typeStyle(13, _white.withValues(alpha: .42), kerning: -.08),
    );
    hint.paint(
      canvas,
      Offset((size.width - hint.width) / 2, chipTop - 20 - hint.height),
    );
  }

  TextPainter _chipLabel(String text, bool selected) => textPainter(
    text,
    typeStyle(
      14,
      _white.withValues(alpha: selected ? .95 : .36),
      weight: selected ? FontWeight.w600 : FontWeight.w400,
      kerning: -.15,
    ),
  );

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
