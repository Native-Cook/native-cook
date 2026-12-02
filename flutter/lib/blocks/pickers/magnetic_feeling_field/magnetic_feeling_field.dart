import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = MagneticFeelingFieldMotion;
typedef _L = MagneticFeelingFieldLabelTransition;

/// A dream journal's feeling picker: a finger gathers a field of dots, which swell and take the colour of the
/// hue wheel round the field's centre, while the mood word (Serene, Wonder, Tender) morphs letter by letter.
///
/// [autoPlay]: an 8 s route of the "finger" through the field. A drag moves the focus; 2 s after the finger
/// lifts it eases back to the centre over 0.6 s and the route restarts at 2.6 s. "Keep this feeling" toggles
/// its label. Reduce Motion: no route, no lens; the field follows the finger without swelling motion.
class MagneticFeelingField extends StatefulWidget {
  const MagneticFeelingField({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the route at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<MagneticFeelingField> createState() => _MagneticFeelingFieldState();
}

class _MagneticFeelingFieldState extends State<MagneticFeelingField>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _MagneticFeelingFieldPainter(this, _repaint);

  double epoch = 0;
  double? touched;
  double fingerX = .5, fingerY = .5;
  bool held = false;
  double _vx = 0, _vy = 0;
  bool saved = false;
  int _lastMood = 0;
  double _lastHaptic = -1e9;
  _L _transition = _L.rest;
  int _mood = 0;

  int? _pointer;
  VelocityTracker? _velocity;
  double _scale = 1, _ox = 0, _oy = 0;

  /// The pose of the mood word this frame.
  final glyphs = [
    for (var i = 0; i < 6; i++) MagneticFeelingFieldGlyph('', 0, 0),
  ];

  /// The focus this frame (0…1 in the field), its drift and the field's activity.
  double focusX = .5, focusY = .5, wakeW = 0, wakeH = 0, activity = 0;

  bool get _reduced => reducedMotion;

  @override
  bool get moving =>
      widget.previewTime == null &&
      ((!_reduced && widget.autoPlay) || touched != null);

  @override
  void initState() {
    super.initState();
    _measure();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _frame();
  }

  void _fontsChanged() {
    _measure();
    _frame();
  }

  /// The words' glyph layout from real metrics (the Swift version measures with CoreText).
  static void _measure() {
    final style = _MagneticFeelingFieldPainter.labelStyle(
      const Color(0xFF000000),
    );
    _L.measure((word) {
      final whole = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      final out = <(double, double)>[];
      for (var i = 0; i < word.length; i++) {
        final one = TextPainter(
          text: TextSpan(text: word[i], style: style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final left = whole
            .getOffsetForCaret(TextPosition(offset: i), Rect.zero)
            .dx;
        out.add((left + one.width / 2, one.width));
        one.dispose();
      }
      whole.dispose();
      return out;
    });
  }

  @override
  void didUpdateWidget(MagneticFeelingField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _frame();

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    final t = touched;
    if (t != null && !held && now - t >= 2.6) touched = null;
    _frame();
  }

  void _frame() {
    final n = now;
    _focus(n);
    _drift(n);
    activity = _activity(n);
    _labelPose(n, glyphs);
    final mood = _M.mood(focusX);
    if (mood != _mood && mounted) setState(() => _mood = mood);
    _repaint.value++;
  }

  // MARK: the Swift view's functions of time

  void _focus(double n) {
    final p = widget.previewTime;
    if (p != null) {
      final t = p % _M.loop;
      focusX = _M.scriptX(t);
      focusY = _M.scriptY(t);
      return;
    }
    if (_reduced) {
      focusX = touched == null ? .5 : fingerX;
      focusY = touched == null ? .5 : fingerY;
      return;
    }
    final touch = touched;
    if (touch != null) {
      final elapsed = n - touch;
      if (held || elapsed < 2) {
        focusX = fingerX;
        focusY = fingerY;
        return;
      }
      if (elapsed < 2.6) {
        final k = _M.smooth((elapsed - 2) / .6);
        focusX = fingerX + (.5 - fingerX) * k;
        focusY = fingerY + (.5 - fingerY) * k;
        return;
      }
    }
    if (!widget.autoPlay) {
      focusX = focusY = .5;
      return;
    }
    final t = math.max(0.0, n - epoch) % _M.loop;
    focusX = _M.scriptX(t);
    focusY = _M.scriptY(t);
  }

  void _drift(double n) {
    wakeW = wakeH = 0;
    if (_reduced) return;
    final p = widget.previewTime;
    final touch = touched;
    if (p == null && touch != null) {
      final fade = math.exp(-math.max(0.0, n - touch) * 8);
      wakeW = _vx * fade;
      wakeH = _vy * fade;
      return;
    }
    if (p == null && !widget.autoPlay) return;
    final t = (p ?? math.max(0.0, n - epoch)) % _M.loop;
    final b = math.max(0.0, t - .08);
    wakeW = (_M.scriptX(t) - _M.scriptX(b)) * 296 * .35;
    wakeH = (_M.scriptY(t) - _M.scriptY(b)) * 208 * .35;
  }

  double _activity(double n) {
    final distance = math.sqrt(
      (focusX - .5) * (focusX - .5) + (focusY - .5) * (focusY - .5),
    );
    var a = _M.smooth(distance / .22);
    final touch = touched;
    if (touch != null && widget.previewTime == null) {
      final age = n - touch;
      a = math.max(a, held ? 1 : 1 - _M.smooth((age - 2) / .6));
    }
    return .18 + .82 * a;
  }

  void _labelPose(double n, List<MagneticFeelingFieldGlyph> out) {
    if (_reduced) return _copy(_L.word(_M.mood(focusX)), out);
    final p = widget.previewTime;
    if (p != null) return _L.loopPose(p, out);
    final touch = touched;
    if (touch != null) {
      if (!held) {
        final crossing = _L.returnCrossing(fingerX);
        if (crossing != null) {
          final start = touch + 2 + .6 * crossing;
          if (n >= start) {
            // Built once per return (the start pose is frozen when the return crosses into Serene).
            final back = _back;
            if (back == null || back.started != start) {
              _back = _L(_transition.snapshot(start), 0, start);
            }
            return _back!.pose(n, out);
          }
        }
      }
      return _transition.pose(n, out);
    }
    if (!widget.autoPlay) return _copy(_L.word(0), out);
    _L.loopPose(math.max(0.0, n - epoch), out);
  }

  _L? _back;

  static void _copy(
    List<MagneticFeelingFieldGlyph> from,
    List<MagneticFeelingFieldGlyph> out,
  ) {
    for (var i = 0; i < out.length; i++) {
      out[i].copy(from[i]);
    }
  }

  /// Only a touch or a discrete mood change writes state; the timeline never does.
  void _retarget(double x, double n, {required bool capturing}) {
    final target = _M.mood(x);
    if (!capturing && target == _transition.target) return;
    _focus(n);
    final shown = [
      for (var i = 0; i < 6; i++) MagneticFeelingFieldGlyph('', 0, 0),
    ];
    _labelPose(n, shown);
    _transition = _L(shown, target, n);
    _back = null;
  }

  // MARK: touch

  Offset _design(Offset p) =>
      Offset((p.dx - _ox) / _scale, (p.dy - _oy) / _scale);

  static const _field = Rect.fromLTWH(24.5, 467, 344, 255);
  static const _button = Rect.fromLTWH(24, 775, 345, 42);

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = _design(e.localPosition);
    if (_button.contains(p)) {
      _pointer = e.pointer;
      _velocity = null;
      return;
    }
    if (!RRect.fromRectAndRadius(_field, const Radius.circular(30)).contains(p))
      return;
    _pointer = e.pointer;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _dragTo(p);
  }

  void _dragTo(Offset p) {
    final n = now;
    final x = ((p.dx - _field.left - 24) / 296).clamp(0.0, 1.0);
    final y = ((p.dy - _field.top - 23.5) / 208).clamp(0.0, 1.0);
    _retarget(x, n, capturing: !held);
    held = true;
    touched = n;
    final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
    // SwiftUI's predicted end translation runs about half a second of the velocity ahead.
    _vx = (v.dx / _scale * .5 * .06).clamp(-12.0, 12.0);
    _vy = (v.dy / _scale * .5 * .06).clamp(-12.0, 12.0);
    fingerX = x;
    fingerY = y;
    final mood = _M.mood(x);
    if (mood != _lastMood && n - _lastHaptic > .18) {
      HapticFeedback.selectionClick();
      _lastMood = mood;
      _lastHaptic = n;
    }
    _frame();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _velocity == null) return;
    _velocity!.addPosition(e.timeStamp, e.localPosition);
    _dragTo(_design(e.localPosition));
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_velocity == null) {
      if (e is! PointerCancelEvent &&
          _button.contains(_design(e.localPosition)))
        _keep();
      return;
    }
    _velocity = null;
    held = false;
    touched = now;
    epoch = now + 2.6;
    _frame();
    wake();
  }

  void _keep() {
    if (widget.previewTime != null) return;
    final n = now;
    _focus(n);
    final sx = focusX, sy = focusY;
    _retarget(sx, n, capturing: true);
    fingerX = sx;
    fingerY = sy;
    _vx = _vy = 0;
    touched = n;
    epoch = n + 2.6;
    setState(() => saved = !saved);
    HapticFeedback.lightImpact();
    _frame();
    wake();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      _scale = math.min(size.width / 393, size.height / 852);
      _ox = (size.width - 393 * _scale) / 2;
      _oy = (size.height - 852 * _scale) / 2;
      Rect r(Rect d) => Rect.fromLTWH(
        _ox + d.left * _scale,
        _oy + d.top * _scale,
        d.width * _scale,
        d.height * _scale,
      );
      const names = _L.names;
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
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
            Positioned.fromRect(
              rect: r(const Rect.fromLTWH(35, 396, 323, 54)),
              child: Semantics(
                label: 'This dream left me feeling ${names[_mood]}',
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fromRect(
              rect: r(_field),
              child: Semantics(
                label: 'Feeling field',
                value: names[_mood],
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fromRect(
              rect: r(_button),
              child: Semantics(
                button: true,
                label: saved ? 'Feeling saved' : 'Keep this feeling',
                onTap: _keep,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _MagneticFeelingFieldPainter extends CustomPainter {
  _MagneticFeelingFieldPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final _MagneticFeelingFieldState state;

  static const _ink = Color.from(alpha: 1, red: .15, green: .18, blue: .17);
  static const _page = Color.from(alpha: 1, red: .933, green: .941, blue: .918);
  static const _mono = '.AppleSystemUIFontMonospaced';
  static const _serif = '.AppleSystemUIFontSerif';
  static const _monoFallback = ['SF Mono', 'Menlo', 'Courier'];
  static const _serifFallback = ['New York', 'Georgia', 'serif'];

  static TextStyle labelStyle(Color color) => TextStyle(
    fontFamily: 'CupertinoSystemDisplay',
    fontSize: 20.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -.4,
    color: color,
  );

  static TextStyle _monoStyle(
    double size,
    FontWeight w,
    double tracking,
    Color c,
  ) => TextStyle(
    fontFamily: _mono,
    fontFamilyFallback: _monoFallback,
    fontSize: size,
    fontWeight: w,
    letterSpacing: tracking,
    color: c,
  );

  static final _monoHeader = _monoStyle(10, FontWeight.w600, 2, _ink);
  static final _monoDate = _monoStyle(
    10,
    FontWeight.w500,
    1.5,
    _ink.withValues(alpha: .48),
  );
  static final _monoTime = _monoStyle(
    10,
    FontWeight.w400,
    0,
    _ink.withValues(alpha: .65),
  );
  static final _monoHint = _monoStyle(
    9,
    FontWeight.w500,
    1.6,
    _ink.withValues(alpha: .4),
  );
  static final _title = TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 38,
    letterSpacing: -1.4,
    height: 45.85 / 38,
    leadingDistribution: TextLeadingDistribution.even,
    color: _ink,
  );
  static final _cardTitle = typeStyle(
    10,
    _ink.withValues(alpha: .65),
    weight: FontWeight.w600,
    kerning: 1.5,
  );
  static final _body = typeStyle(
    15,
    _ink.withValues(alpha: .65),
    lineHeight: 15 * 1.193 + 5,
  );
  static final _feeling = labelStyle(_ink);
  static final _cta = typeStyle(
    14,
    const Color.from(alpha: 1, red: .95, green: .96, blue: .93),
    weight: FontWeight.w500,
  );
  static const _lineHeight = 20.5 * 1.193;

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _tone = Float64List(3);
  final _dot = Float64List(3);
  // A crescent opening to the top right: the outer arc the long way round, the inner arc back.
  final _moon = Path()
    ..addArc(Rect.fromCircle(center: Offset.zero, radius: 8), -1.31, -4.71)
    ..arcToPoint(const Offset(2.07, -7.73), radius: const Radius.circular(6.4));
  final _check = Path()
    ..moveTo(-5, 0)
    ..lineTo(-1.6, 3.6)
    ..lineTo(5, -4);
  final _shaders = <int, Shader>{};
  final _filters = <int, ColorFilter>{};

  static final _glassRim = ui.Gradient.linear(
    const Offset(24.5, 467),
    const Offset(368.5, 722),
    [rgb(0xFFFFFF, .72), rgb(0xFFFFFF, .11), rgb(0xFFFFFF, .58)],
    const [0, .5, 1],
  );

  /// A white radial wash (12…315 pt) tinted per frame by a colour filter.
  static final _wash = ui.Gradient.radial(
    Offset.zero,
    315,
    [rgb(0xFFFFFF, .43), rgb(0xFFFFFF, .19), rgb(0xFFFFFF, 0)],
    const [12 / 315, (12 + 151.5) / 315, 1],
  );

  /// Colours on a 1/32 grid a channel, so caches of styles and shaders stay small.
  static int _q(double v) =>
      ((v * 32).round() * 255 / 32).round().clamp(0, 255);
  static int _key(Float64List c) => _q(c[0]) << 16 | _q(c[1]) << 8 | _q(c[2]);

  static void _paintAt(Canvas c, TextPainter p, double x, double y) =>
      p.paint(c, Offset(x, y));

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    canvas.drawRect(Offset.zero & size, _fill..color = _page);
    canvas.save();
    canvas.translate(s._ox, s._oy);
    canvas.scale(s._scale, s._scale);
    final reduced = s._reduced;
    final a = s.activity;
    _M.tone(s.focusX, s.focusY, _tone);
    final toneKey = _key(_tone);
    final tone = Color(0xFF000000 | toneKey);

    // The tinted glow behind the glass.
    _fill
      ..color = tone.withValues(alpha: .10 * a)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 75);
    canvas.drawCircle(const Offset(215, 590), 210, _fill);
    _fill.maskFilter = null;

    _header(canvas);
    _card(canvas);
    _glass(canvas, tone, toneKey, a, s);
    _feelingHeader(canvas, tone);
    canvas.save();
    canvas.translate(24.5, 467);
    _fieldDots(canvas, s, reduced, a, tone, toneKey);
    canvas.restore();
    final hint = textPainter('SLIDE TO FIND THE FEELING', _monoHint);
    _paintAt(canvas, hint, 196.5 - (hint.width - 1.6) / 2, 748);
    _buttonLayer(canvas, s.saved);
    canvas.restore();
  }

  void _header(Canvas canvas) {
    final head = textPainter('REVERIE / JOURNAL', _monoHeader);
    _paintAt(canvas, head, 24, 92 - head.height / 2);
    // moon.stars (SF Symbol, light): a crescent and two sparkles.
    canvas.save();
    canvas.translate(357, 93);
    _stroke
      ..color = _ink
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_moon, _stroke);
    _sparkle(canvas, 4.6, -8.4, 3.2);
    _sparkle(canvas, 8.6, -3.6, 2.2);
    canvas.restore();
    _paintAt(canvas, textPainter('A trace of\nlast night.', _title), 24, 113);
    _paintAt(canvas, textPainter('FRIDAY, OCTOBER 16', _monoDate), 24, 218);
  }

  void _sparkle(Canvas canvas, double x, double y, double r) {
    _fill.color = _ink;
    final k = r * .28;
    final p = Path()
      ..moveTo(x, y - r)
      ..quadraticBezierTo(x + k, y - k, x + r, y)
      ..quadraticBezierTo(x + k, y + k, x, y + r)
      ..quadraticBezierTo(x - k, y + k, x - r, y)
      ..quadraticBezierTo(x - k, y - k, x, y - r)
      ..close();
    canvas.drawPath(p, _fill);
  }

  void _card(Canvas canvas) {
    _fill.color = rgb(0xFFFFFF, .42);
    canvas.drawRRect(
      RRect.fromLTRBR(24, 245, 369, 357, const Radius.circular(22)),
      _fill,
    );
    final title = textPainter('THE FLOATING GARDEN', _cardTitle);
    final time = textPainter('06:42', _monoTime);
    final row = math.max(title.height, time.height);
    _paintAt(canvas, title, 44, 265 + (row - title.height) / 2);
    _paintAt(canvas, time, 349 - time.width, 265 + (row - time.height) / 2);
    final body = textPainter(
      'I followed a paper boat through a garden\nwhere the flowers floated in the air.',
      _body,
    );
    _paintAt(canvas, body, 44, 265 + row + 12 - 2.5);
  }

  void _glass(
    Canvas canvas,
    Color tone,
    int toneKey,
    double a,
    _MagneticFeelingFieldState s,
  ) {
    final outer = RRect.fromLTRBR(7, 370, 386, 741, const Radius.circular(38));
    _fill
      ..color = _ink.withValues(alpha: .025 * .64)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1);
    canvas.drawRRect(outer.shift(const Offset(0, 2)), _fill);
    _fill
      ..color = _ink.withValues(alpha: .045 * .64)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10.5);
    canvas.drawRRect(outer.shift(const Offset(0, 12)), _fill);
    _fill
      ..maskFilter = null
      ..color = rgb(0xFFFFFF, .64);
    canvas.drawRRect(outer, _fill);
    // The tone's radial wash round the focus.
    canvas.save();
    canvas.clipRRect(outer);
    canvas.translate(7 + s.focusX * 379, 370 + s.focusY * 371);
    _fill
      ..color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0))
      ..shader = _wash
      ..colorFilter = _filters[toneKey] ??= ColorFilter.mode(
        Color(0xFF000000 | toneKey),
        BlendMode.srcIn,
      );
    canvas.drawCircle(Offset.zero, 315, _fill);
    _fill
      ..shader = null
      ..colorFilter = null;
    canvas.restore();
    _stroke
      ..color = rgb(0xFFFFFF, .62)
      ..strokeWidth = .8;
    canvas.drawRRect(outer.deflate(.4), _stroke);
    final inner = RRect.fromLTRBR(
      24.5,
      467,
      368.5,
      722,
      const Radius.circular(30),
    );
    _fill.color = rgb(0xFFFFFF, .29);
    canvas.drawRRect(inner, _fill);
    _stroke
      ..color = const Color(0xFFFFFFFF)
      ..shader = _glassRim;
    canvas.drawRRect(inner.deflate(.4), _stroke);
    _stroke.shader = null;
  }

  void _feelingHeader(Canvas canvas, Color tone) {
    _paintAt(
      canvas,
      textPainter('This dream left me feeling', _feeling),
      35,
      396,
    );
    final y = 396 + _lineHeight + 1;
    final style = labelStyle(tone.withValues(alpha: .83));
    for (final g in state.glyphs) {
      if (g.opacity <= .004) continue;
      final p = textPainter(g.character, style);
      final cx = 35 + g.center, cy = y + _lineHeight / 2;
      final bounds = Rect.fromCenter(
        center: Offset(cx, cy),
        width: g.width + 24,
        height: _lineHeight + 24,
      );
      paintGroup(canvas, bounds, g.opacity, () {
        canvas.save();
        canvas.translate(cx, cy);
        canvas.scale(g.scaleX, 1);
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
        canvas.restore();
      }, blur: g.blur);
    }
  }

  void _fieldDots(
    Canvas canvas,
    _MagneticFeelingFieldState s,
    bool reduced,
    double a,
    Color tone,
    int toneKey,
  ) {
    final cx = 24 + s.focusX * 296, cy = 23.5 + s.focusY * 208;
    for (var row = 0; row < 11; row++) {
      for (var col = 0; col < 11; col++) {
        final x = col * 29.6 + 24, y = row * 20.8 + 23.5;
        final dx = cx - x, dy = cy - y;
        final influence = math.exp(-(dx * dx + dy * dy) / 2550);
        final radius = 1.35 + 7.65 * influence * a;
        final px =
            x +
            dx * influence * (reduced ? 0 : .04) -
            s.wakeH * influence * .18;
        final py =
            y +
            dy * influence * (reduced ? 0 : .04) +
            s.wakeW * influence * .18;
        _M.tone(col / 10, row / 10, _dot);
        final amount = _M.smooth(influence * a * 2);
        const neutral = [.64, .66, .67];
        final alpha = .20 + (reduced ? .23 : .63) * influence * a;
        _fill.color = Color.from(
          alpha: alpha.clamp(0.0, 1.0),
          red: neutral[0] + (_dot[0] - neutral[0]) * amount,
          green: neutral[1] + (_dot[1] - neutral[1]) * amount,
          blue: neutral[2] + (_dot[2] - neutral[2]) * amount,
        );
        canvas.drawCircle(Offset(px, py), radius, _fill);
      }
    }
    if (reduced) return;
    final d = 24 + 12 * a;
    // The lens: a glassy disc with a white glow round it.
    _fill
      ..color = rgb(0xFFFFFF, .72 * a * .4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
    canvas.drawCircle(Offset(cx, cy), d / 2, _fill);
    _fill.maskFilter = null;
    canvas.save();
    canvas.translate(cx, cy);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _shaders[toneKey] ??= ui.Gradient.linear(
        const Offset(-10, -14),
        const Offset(12, 16),
        [
          rgb(0xFFFFFF, .46),
          Color(0xFF000000 | toneKey).withValues(alpha: .23),
          rgb(0xFFFFFF, .30),
        ],
        const [0, .5, 1],
      );
    canvas.drawCircle(Offset.zero, d / 2, _fill);
    _fill.shader = null;
    _stroke
      ..color = rgb(0xFFFFFF, .79 * a)
      ..strokeWidth = 1.3;
    canvas.drawCircle(Offset.zero, d / 2, _stroke);
    canvas.restore();
  }

  void _buttonLayer(Canvas canvas, bool saved) {
    _fill.color = _ink;
    canvas.drawRRect(
      RRect.fromLTRBR(24, 775, 369, 817, const Radius.circular(21)),
      _fill,
    );
    final label = textPainter(
      saved ? 'Feeling saved' : 'Keep this feeling',
      _cta,
    );
    const icon = 13.0, gap = 8.0;
    final w = label.width + gap + icon;
    final x0 = 196.5 - w / 2;
    _paintAt(canvas, label, x0, 796 - label.height / 2);
    canvas.save();
    canvas.translate(x0 + label.width + gap + icon / 2, 796);
    _stroke
      ..color = const Color.from(alpha: 1, red: .95, green: .96, blue: .93)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (saved) {
      canvas.drawPath(_check, _stroke);
    } else {
      canvas.drawLine(
        const Offset(-4.5, 4.5),
        const Offset(4.5, -4.5),
        _stroke,
      );
      canvas.drawLine(
        const Offset(-2.5, -4.5),
        const Offset(4.5, -4.5),
        _stroke,
      );
      canvas.drawLine(const Offset(4.5, -4.5), const Offset(4.5, 2.5), _stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MagneticFeelingFieldPainter oldDelegate) =>
      false;
}
