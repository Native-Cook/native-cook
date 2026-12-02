import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = KineticStatsStoryMotion;
typedef _Look = KineticStatsStoryLook;

/// Kinetic Stats Story: a year-in-review story for a running app. Three cards on a drifting mesh
/// gradient; the stats are set far bigger than the screen and travel through it.
///
/// Story bars at top + 8, a header row at top + 32, round buttons in the bottom corners; all type is
/// Inter Tight Bold. Loop 10 s: the cover ("Rewind ’26") leaves at 1.55 s, "1,284" rolls like an
/// odometer and slides through the screen, "And 212 / sunrise / runs." drift through from 5.35 s, and
/// from 9.84 s the frame is the one at 0.
///
/// Touch: a tap on the left third goes to the previous card, elsewhere to the next card (light
/// haptic); holding a finger down pauses the story. Without [autoPlay] the story waits on the cover
/// and plays through once from a tap. Reduce Motion: each card held still (the stats scaled to fit),
/// taps cross-fade between cards in 0.3 s, nothing plays by itself.
class KineticStatsStory extends StatefulWidget {
  const KineticStatsStory({
    super.key,
    this.label = 'Rewind ’26',
    this.kicker = 'Your year on the road',
    this.title = const ['Rewind', '’26'],
    this.caption = const ['This year you ran', '1,284 kilometres.'],
    this.number = 1284,
    this.lines = const ['And 212', 'sunrise', 'runs.'],
    this.autoPlay = false,
    this.previewTime,
  });

  final String label, kicker;
  final List<String> title, caption, lines;

  /// The number of the first card; it rolls up to this value.
  final int number;

  /// Plays the story by itself, over and over; one pass lasts [KineticStatsStoryMotion.loop] seconds.
  final bool autoPlay;

  /// Freezes the story at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<KineticStatsStory> createState() => KineticStatsStoryState();
}

class KineticStatsStoryState extends State<KineticStatsStory>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  EdgeInsets insets = EdgeInsets.zero;
  Size _size = Size.zero;

  /// The engine time story time 0 fell on.
  double _start = 0;

  /// Story time, frozen while a finger is down.
  double? _held;
  bool _playing = false;
  bool _started = false;
  double _downAt = 0;
  int? _pointer;
  Offset _downPos = Offset.zero;

  /// Reduce Motion: the card shown, the one before it and when it changed.
  int still = 0, _stillBefore = 0;
  double _stillChange = -1000;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _start = now;
      _playing = widget.autoPlay;
      wake();
    }
  }

  @override
  void didUpdateWidget(KineticStatsStory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      _start = now;
      _playing = widget.autoPlay;
      _held = null;
    }
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  bool get _fading => now - _stillChange < _M.fade;

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (reducedMotion) return _fading;
    // The clock keeps running under a finger (without repainting), so a long press is not a tap.
    return _pointer != null || (_held == null && _playing);
  }

  @override
  void onTick(double now, double dt) {
    // Without autoPlay the story stops on the cover when a pass ends.
    if (!widget.autoPlay &&
        _playing &&
        _held == null &&
        now - _start >= _M.loop) {
      _playing = false;
    }
    if (_held == null) _repaint.value++;
  }

  /// Story time now (Swift's `storyTime(at:)`).
  double get storyTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    final held = _held;
    if (held != null) return held;
    if (!_playing) return 0;
    final raw = now - _start;
    return widget.autoPlay ? raw % _M.loop : math.min(raw, _M.loop) % _M.loop;
  }

  /// Reduce Motion's cross-fade, 0…1.
  double get stillFade => clamp01((now - _stillChange) / _M.fade);
  int get stillBefore => _stillBefore;

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _downPos = e.localPosition;
    _downAt = now;
    if (_held == null && !reducedMotion) {
      _held = storyTime;
      _repaint.value++;
    }
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final tap =
        now - _downAt < _M.tapTime &&
        (e.localPosition - _downPos).distance < _M.tapSlop;
    final forward = e.localPosition.dx >= _size.width / 3;
    if (reducedMotion) {
      step(forward);
      return;
    }
    final at = _held ?? 0;
    _held = null;
    if (tap && e is PointerUpEvent) {
      final current = _M.cardAt(at);
      final target = forward
          ? (current == 2 ? 8.8 : _M.cards[current + 1])
          : _M.cards[math.max(current - 1, 0)];
      _start = now - target;
      HapticFeedback.lightImpact();
    } else {
      _start = now - at;
    }
    _playing = true;
    _repaint.value++;
    wake();
  }

  /// A tap without a gesture (Reduce Motion, or assistive technology): next or previous card.
  void step(bool forward) {
    if (reducedMotion) {
      _stillBefore = still;
      still = forward ? (still + 1) % 3 : math.max(still - 1, 0);
      _stillChange = now;
      HapticFeedback.lightImpact();
    } else {
      final current = _M.cardAt(storyTime);
      final target = forward
          ? (current == 2 ? 8.8 : _M.cards[current + 1])
          : _M.cards[math.max(current - 1, 0)];
      _held = null;
      _start = now - target;
      _playing = true;
    }
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final w = widget;
    return ColoredBox(
      color: const Color(0xFF0D2433),
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Semantics(
            container: true,
            label:
                '${w.kicker}. ${w.title.join(' ')}. ${w.caption.join(' ')} ${w.lines.join(' ')}',
            hint:
                'Tap the right side for the next card, the left side for the previous one.',
            onTap: () => step(true),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final KineticStatsStoryState s;

  static const _white = Color(0xFFFFFFFF);
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _white;
  final _cross = Path();
  final _share = Path();
  final _colors = List.filled(6, _white);

  late Size _size;
  late double _top, _bottom;
  double get _w => _size.width;
  double get _h => _size.height;

  static TextStyle _style(double size, [double opacity = 1]) => TextStyle(
    fontFamily: _M.family,
    fontSize: size,
    color: rgb(0xFFFFFF, opacity),
  );

  static double _width(String string, double size) =>
      textPainter(string, _style(size)).width;

  /// The largest size up to [cap] at which [string] fits [width].
  static double _fit(String string, double width, double cap) {
    final unit = _width(string, 100);
    return unit > 0 ? math.min(cap, 100 * width / unit) : cap;
  }

  /// Draws [string] with its baseline at [baseline] and its left edge at [x] (plus the look's offset).
  static void _text(
    Canvas c,
    String string,
    double size,
    double x,
    double baseline, {
    _Look look = const _Look(),
    double opacity = 1,
  }) {
    if (look.alpha <= .002 || string.isEmpty) return;
    final p = textPainter(string, _style(size, opacity));
    final ascent = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final at = Offset(x + look.dx, baseline - ascent);
    paintGroup(
      c,
      at & p.size,
      look.alpha,
      () => p.paint(c, at),
      blur: look.blur > .05 ? look.blur : 0,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _size = size;
    _top = s.insets.top;
    _bottom = s.insets.bottom;
    if (s.reducedMotion && s.widget.previewTime == null) {
      final k = s.stillFade;
      if (k < 1) {
        _still(canvas, s.stillBefore);
        paintGroup(
          canvas,
          Offset.zero & size,
          k,
          () => _still(canvas, s.still),
        );
      } else {
        _still(canvas, s.still);
      }
      return;
    }
    final t = s.storyTime;
    _mesh(canvas, t, _M.meshWeights(t));
    _cover(canvas, t);
    _first(canvas, t);
    _second(canvas, t);
    _chrome(canvas, t);
  }

  void _still(Canvas canvas, int card) {
    const weights = [(1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)];
    _mesh(canvas, const [0.0, 3.5, 7.0][card], weights[card]);
    switch (card) {
      case 0:
        _cover(canvas, 0);
      case 1:
        _first(canvas, 3, fit: true);
      default:
        _second(canvas, 7, fit: true);
    }
    _chrome(canvas, const [0.0, 4.95, 8.85][card]);
  }

  // MARK: mesh

  void _mesh(Canvas canvas, double t, (double, double, double) weights) {
    final (a, b, c) = weights;
    for (var i = 0; i < 6; i++) {
      double ch(int shift) =>
          a * ((_M.palettes[0][i] >> shift) & 0xff) +
          b * ((_M.palettes[1][i] >> shift) & 0xff) +
          c * ((_M.palettes[2][i] >> shift) & 0xff);
      _colors[i] = Color.from(
        alpha: 1,
        red: ch(16) / 255,
        green: ch(8) / 255,
        blue: ch(0) / 255,
      );
    }
    canvas.drawRect(Offset.zero & _size, _fill..color = _colors[0]);
    final reach = math.max(_w, _h);
    final phase = 2 * math.pi * t / _M.loop;
    for (var i = 0; i < _M.blobs.length; i++) {
      final bl = _M.blobs[i];
      final center = Offset(
        _w * (bl[0] + bl[2] * math.sin(bl[4] * phase + bl[6])),
        _h * (bl[1] + bl[3] * math.sin(bl[5] * phase + bl[7])),
      );
      final r = reach * bl[8];
      final color = _colors[i + 1];
      canvas.drawCircle(
        center,
        r,
        _fill
          ..color = _white
          ..shader = ui.Gradient.radial(
            center,
            r,
            [color, color.withValues(alpha: .6), color.withValues(alpha: 0)],
            const [0, .45, 1],
          ),
      );
    }
    // A light scrim under the story bars and the header.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, _w, _top + 90),
      _fill
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, _top + 90), [
          rgb(0, .22),
          rgb(0, 0),
        ]),
    );
    _fill.shader = null;
  }

  // MARK: cards

  void _cover(Canvas canvas, double t) {
    final title = s.widget.title;
    var longest = '';
    for (final line in title) {
      if (line.length > longest.length) longest = line;
    }
    final size = _fit(longest, _w - 2 * _M.margin, 120);
    final cap = _M.capHeight(size);
    final baseline2 = _h - _bottom - 92;
    final baseline1 = baseline2 - .92 * size;
    final kickerBaseline = baseline1 - cap - 22;
    for (var i = 0; i < 3; i++) {
      final look = t >= 9
          ? _Look.enter(t, 9.2 + .07 * i, .5)
          : _Look.leave(t, 1.55 + .05 * i, .35);
      final (text, sz, base) = switch (i) {
        0 => (s.widget.kicker, 22.0, kickerBaseline),
        1 => (title[0], size, baseline1),
        _ => (title.length > 1 ? title[1] : '', size, baseline2),
      };
      _text(
        canvas,
        text,
        sz,
        _M.margin,
        base,
        look: look,
        opacity: i == 0 ? .85 : 1,
      );
    }
  }

  void _first(Canvas canvas, double t, {bool fit = false}) {
    if (!(t > 1.8 && t < 5.5)) return;
    final caption = s.widget.caption;
    for (var i = 0; i < caption.length; i++) {
      final look = fit
          ? const _Look()
          : _Look.enter(
              t,
              1.85 + .06 * i,
              .5,
            ).then(_Look.leave(t, 4.95 + .05 * i, .4));
      _text(canvas, caption[i], 30, _M.margin, _top + 86 + 36 * i, look: look);
    }

    // The number: one slot per digit, as wide as the widest digit, and the group separators.
    final text = _M.grouped(s.widget.number);
    var size = .7 * _w;
    var width = _slotsWidth(text, size);
    if (fit) {
      size *= math.min(1, (_w - 2 * _M.margin) / width);
      width = _slotsWidth(text, size);
    }
    final cap = _M.capHeight(size);
    final baseline = .6 * _h + cap / 2;
    var x0 = _M.margin;
    if (!fit) {
      if (!(t > 2.15 && t < 5.2)) return;
      x0 =
          _M.margin +
          (_w - 8) * (1 - _M.easeOutCubic(_M.clamp((t - 2.15) / .75))) -
          (width + .3 * _w + _M.margin) *
              _M.easeInCubic(_M.clamp((t - 2.75) / 2.45));
    }
    final roll = fit ? 1.0 : _M.easeOutCubic(_M.clamp((t - 2.2) / 1.2));
    final step = cap * 1.25;
    final digitWidth = _digitWidth(size);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, baseline - cap * 1.08, _w, cap * 1.16));
    var digit = 0;
    var x = x0;
    for (var k = 0; k < text.length; k++) {
      final ch = text[k];
      final value = ch.codeUnitAt(0) - 48;
      if (value >= 0 && value <= 9) {
        final position = (value + 10 * digit) * roll;
        final base = position.floorToDouble();
        final frac = position - base;
        final a = base.toInt() % 10, b = (base.toInt() + 1) % 10;
        // The outgoing digit rises and fades, the next one comes up from below.
        final da = _digits[a];
        _text(
          canvas,
          da,
          size,
          x + (digitWidth - _width(da, size)) / 2,
          baseline - frac * step,
          look: _Look(alpha: 1 - frac),
        );
        if (frac > .001) {
          final db = _digits[b];
          _text(
            canvas,
            db,
            size,
            x + (digitWidth - _width(db, size)) / 2,
            baseline + (1 - frac) * step,
            look: _Look(alpha: frac),
          );
        }
        digit++;
        x += digitWidth;
      } else {
        _text(canvas, ch, size, x, baseline);
        x += _width(ch, size);
      }
    }
    canvas.restore();
  }

  static const _digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

  static double _digitWidth(double size) {
    var m = 0.0;
    for (final d in _digits) {
      m = math.max(m, _width(d, size));
    }
    return m;
  }

  /// Digits get equal slots (the widest digit's advance), so the number does not jitter as it rolls.
  static double _slotsWidth(String text, double size) {
    final digit = _digitWidth(size);
    var x = 0.0;
    for (var k = 0; k < text.length; k++) {
      final v = text.codeUnitAt(k) - 48;
      x += v >= 0 && v <= 9 ? digit : _width(text[k], size);
    }
    return x;
  }

  void _second(Canvas canvas, double t, {bool fit = false}) {
    if (!(fit || (t > 5.3 && t < 9.4))) return;
    final lines = s.widget.lines;
    var size = .4 * _w;
    var widest = 1.0;
    for (final l in lines) {
      widest = math.max(widest, _width(l, size));
    }
    if (fit) size *= math.min(1, (_w - 2 * _M.margin) / widest);
    final pitch = .94 * size;
    final cap = _M.capHeight(size);
    // The block of lines is centred a little below the middle.
    final firstBaseline = .53 * _h - pitch * (lines.length - 1) / 2 + cap / 2;
    for (var i = 0; i < lines.length; i++) {
      final baseline = firstBaseline + pitch * i;
      if (fit) {
        _text(canvas, lines[i], size, _M.margin, baseline);
        continue;
      }
      final width = _width(lines[i], size);
      final speed = math.max(0, _M.margin + width - .62 * _w) / 3.5;
      final arrive = 5.35 + .1 * i;
      final x =
          _M.margin +
          .95 * _w * (1 - _M.easeOutCubic(_M.clamp((t - arrive) / .85))) -
          speed * math.max(0, t - 5.35);
      final out = _M.clamp((t - 8.8 - .05 * i) / .4);
      final look = _Look(
        dx: -.7 * _w * _M.easeInCubic(out),
        alpha: 1 - _M.smoothstep(.3, 1, out),
        blur: _M.blur * _M.easeInCubic(out),
      );
      _text(canvas, lines[i], size, x, baseline, look: look);
    }
  }

  // MARK: chrome

  static RRect _capsule(Rect r) =>
      RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide / 2));

  void _chrome(Canvas canvas, double t) {
    // Story bars.
    const gap = 4.0, inset = 12.0;
    final barWidth = (_w - 2 * inset - gap * 2) / 3;
    final drain = 1 - _M.easeInOut(_M.clamp((t - _M.drain.$1) / _M.drain.$2));
    for (var i = 0; i < 3; i++) {
      final (from, to) = _M.bars[i];
      final rect = Rect.fromLTWH(
        inset + i * (barWidth + gap),
        _top + 8,
        barWidth,
        3,
      );
      canvas.drawRRect(_capsule(rect), _fill..color = rgb(0xFFFFFF, .32));
      final fill = _M.clamp((t - from) / (to - from)) * drain;
      if (fill > 0) {
        canvas.drawRRect(
          _capsule(
            Rect.fromLTWH(
              rect.left,
              rect.top,
              math.max(3, rect.width * fill),
              3,
            ),
          ),
          _fill..color = _white,
        );
      }
    }
    // Header: label and close button.
    final row = _top + 32;
    _text(canvas, s.widget.label, 15, 16, row + _M.capHeight(15) / 2);
    final close = Offset(_w - 16 - 15, row);
    canvas.drawCircle(close, 15, _fill..color = rgb(0xFFFFFF, .22));
    _cross
      ..reset()
      ..moveTo(close.dx - 4.5, close.dy - 4.5)
      ..lineTo(close.dx + 4.5, close.dy + 4.5)
      ..moveTo(close.dx + 4.5, close.dy - 4.5)
      ..lineTo(close.dx - 4.5, close.dy + 4.5);
    canvas.drawPath(_cross, _stroke..strokeWidth = 2);

    // Bottom corners: pause and share.
    final cy = _h - _bottom - 12 - 18;
    const left = 16 + 18.0;
    final right = _w - 16 - 18;
    _fill.color = rgb(0xFFFFFF, .22);
    canvas
      ..drawCircle(Offset(left, cy), 18, _fill)
      ..drawCircle(Offset(right, cy), 18, _fill);
    _fill.color = _white;
    for (final dx in const [-3.5, 3.5]) {
      canvas.drawRRect(
        _capsule(Rect.fromLTWH(left + dx - 1.5, cy - 6.5, 3, 13)),
        _fill,
      );
    }
    _share
      ..reset()
      ..moveTo(right, cy + 2)
      ..lineTo(right, cy - 8)
      ..moveTo(right - 3.5, cy - 4.5)
      ..lineTo(right, cy - 8)
      ..lineTo(right + 3.5, cy - 4.5)
      ..moveTo(right - 3, cy - 2)
      ..lineTo(right - 6, cy - 2)
      ..lineTo(right - 6, cy + 7)
      ..lineTo(right + 6, cy + 7)
      ..lineTo(right + 6, cy - 2)
      ..lineTo(right + 3, cy - 2);
    canvas.drawPath(_share, _stroke..strokeWidth = 1.8);
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
