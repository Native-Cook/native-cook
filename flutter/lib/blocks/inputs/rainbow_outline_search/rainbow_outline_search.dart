import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = RainbowOutlineSearchMotion;

/// A search pill drawn as a partial rainbow outline, with colours that slide along it. A tap snaps
/// it open into an input card (a real text field) whose border carries a coloured streak round and
/// round. On send the card folds flat into a line of light that bows and fades, and the outline is
/// drawn again from the right. Autoplay (7.6 s) opens the pill, types "Best hikes near Lisbon in
/// May" into the field without focusing it, presses send and starts over; a touch takes over, and
/// 3 s after the field is left empty the card closes and the script resumes. Reduce Motion: no
/// script; the pill rests, a tap fades the card in, closing fades it out.
class RainbowOutlineSearch extends StatefulWidget {
  const RainbowOutlineSearch({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSend,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [RainbowOutlineSearchMotion.loop]).
  final double? previewTime;

  /// Called with the question when the arrow or the return key is pressed.
  final ValueChanged<String>? onSend;

  @override
  State<RainbowOutlineSearch> createState() => RainbowOutlineSearchState();
}

class RainbowOutlineSearchState extends State<RainbowOutlineSearch>
    with SingleTickerProviderStateMixin, EngineClock {
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  late RainbowOutlineSearchModel model = _fresh();
  double? _previewOf;

  RainbowOutlineSearchModel _fresh() {
    final m = RainbowOutlineSearchModel(
      autoPlay: widget.autoPlay,
      reduced: reducedMotion,
    )..onText = _mirror;
    return m;
  }

  void _mirror(String text) {
    if (field.text != text) field.text = text;
  }

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    _restart();
  }

  void _restart() {
    model = _fresh()..start();
    _mirror(model.value);
    _previewOf = null;
    _applyPreview();
  }

  void _applyPreview() {
    final p = widget.previewTime;
    if (p == null) return;
    final t = p % _K.loop;
    if (_previewOf == t) return;
    _previewOf = t;
    model = RainbowOutlineSearchModel(autoPlay: true, reduced: reducedMotion)
      ..onText = _mirror
      ..start()
      ..advance(t);
    _mirror(model.value);
  }

  @override
  void onReducedMotion(bool reduced) => _restart();

  @override
  void didUpdateWidget(RainbowOutlineSearch old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        (old.previewTime == null) != (widget.previewTime == null)) {
      _restart();
    }
    _applyPreview();
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    focus
      ..removeListener(_focusChanged)
      ..dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || model.busyAnimating);

  @override
  void onTick(double now, double dt) {
    final wasOpen = model.opened || model.busy;
    model.advance(model.clock + dt);
    if (wasOpen != (model.opened || model.busy)) setState(() {});
    _frame.value++;
  }

  void _focusChanged() {
    model.setFocused(focus.hasFocus);
    _changed();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _frame.value++;
    wake();
  }

  void _tapPill() {
    if (widget.previewTime != null) return;
    model.stopScript();
    if (model.opened || model.busy) return;
    model.openUp(byHand: true);
    HapticFeedback.lightImpact();
    focus.requestFocus();
    _changed();
  }

  void _close({required bool sending}) {
    if (widget.previewTime != null) return;
    final text = model.value.trim();
    if (model.close(sending: sending, byHand: true)) {
      if (sending) widget.onSend?.call(text);
      HapticFeedback.lightImpact();
      focus.unfocus();
    }
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.previewTime == null;
    return Semantics(
      container: true,
      label: 'Rainbow outline search',
      hint: 'Tap to open the search card, type a question and send it.',
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _OutlinePainter(this, _frame)),
              ),
            ),
            Positioned(
              left: (_K.width - _K.pillWidth) / 2,
              top: (_K.height - _K.pillHeight) / 2,
              width: _K.pillWidth,
              height: _K.pillHeight,
              child: IgnorePointer(
                ignoring: !interactive || model.opened || model.busy,
                child: Semantics(
                  button: true,
                  label: 'Search',
                  onTap: _tapPill,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _tapPill,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            Positioned(
              left: (_K.width - _K.cardWidth) / 2,
              top: (_K.height - _K.cardHeight) / 2,
              width: _K.cardWidth,
              height: _K.cardHeight,
              child: ExcludeSemantics(
                excluding: !model.opened,
                child: IgnorePointer(
                  ignoring: !interactive || !model.opened || model.busy,
                  child: ListenableBuilder(
                    listenable: _frame,
                    builder: (context, child) {
                      final v = _values();
                      return Opacity(
                        opacity: v.content,
                        child: Transform.scale(
                          scale: .94 + .06 * clamp01(v.shape),
                          child: child,
                        ),
                      );
                    },
                    child: _card(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  _Values _values() {
    final m = model, now = m.clock, reduced = m.reduced;
    final o = m.open.value(now), f = m.fold.value(now);
    final shape = reduced ? (o < .5 ? 0.0 : 1.0) : o;
    final veil = reduced ? (2 * o - 1).abs() : 1.0;
    final drawn = m.draw.value(now);
    return _Values(
      o: o,
      f: f,
      shape: shape,
      veil: veil,
      drawn: drawn,
      gone: m.gone.value(now),
      content: clamp01((shape - .55) / .45) * clamp01(1 - f * 4) * veil,
      icon: clamp01(1 - shape * 3) * clamp01((drawn - .6) / .4) * veil,
    );
  }

  static final _textStyle = TextStyle(
    fontFamily: systemFamily(16),
    fontSize: 16,
    color: rgb(0x1F1F1F),
  );

  Widget _card() => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        left: _K.textX,
        top: 16,
        width: _K.cardWidth - _K.textX - 56,
        height: 24,
        child: _field(),
      ),
      _tool(
        const Offset(_K.cardWidth - 28, 28),
        _Icons.close,
        rgb(0x5F6368),
        'Close',
        () => _close(sending: false),
      ),
      _tool(
        const Offset(32, _K.cardHeight - _K.toolY),
        _Icons.image,
        rgb(0x1F1F1F),
        'Add an image',
        () {},
      ),
      _tool(
        const Offset(70, _K.cardHeight - _K.toolY),
        _Icons.lens,
        rgb(0x1F1F1F),
        'Search with the camera',
        () {},
      ),
      _tool(
        const Offset(_K.cardWidth - 88, _K.cardHeight - _K.toolY),
        _Icons.mic,
        rgb(0x1F1F1F),
        'Dictate',
        () {},
      ),
      Positioned(
        left: _K.cardWidth - 36 - 20,
        top: _K.cardHeight - _K.toolY - 20,
        width: 40,
        height: 40,
        child: _Press(
          label: 'Send',
          onTap: () => _close(sending: true),
          child: ListenableBuilder(
            listenable: _frame,
            builder: (context, _) => Transform.scale(
              scale: model.pressScale,
              child: const CustomPaint(
                size: Size(40, 40),
                painter: _SendPainter(),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _field() => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: ListenableBuilder(
          listenable: _frame,
          builder: (context, _) => CustomPaint(
            painter: _FieldOverlayPainter(
              model.value,
              model.caretOpacity,
              _textStyle,
            ),
          ),
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          label: 'Ask anything',
          textField: true,
          child: EditableText(
            controller: field,
            focusNode: focus,
            maxLines: 1,
            style: _textStyle,
            cursorColor: rgb(0x4285F4),
            backgroundCursorColor: rgb(0x9AA0A6),
            textInputAction: TextInputAction.search,
            onChanged: (v) {
              model.edit(v, fromField: true);
              _changed();
            },
            onSubmitted: (_) => _close(sending: true),
          ),
        ),
      ),
    ],
  );

  Widget _tool(
    Offset centre,
    Path icon,
    Color tint,
    String label,
    VoidCallback onTap,
  ) => Positioned(
    left: centre.dx - 18,
    top: centre.dy - 18,
    width: 36,
    height: 36,
    child: _Press(
      label: label,
      onTap: onTap,
      child: Center(
        child: CustomPaint(
          size: const Size(20, 20),
          painter: _IconPainter(icon, tint),
        ),
      ),
    ),
  );
}

class _Values {
  const _Values({
    required this.o,
    required this.f,
    required this.shape,
    required this.veil,
    required this.drawn,
    required this.gone,
    required this.content,
    required this.icon,
  });
  final double o, f, shape, veil, drawn, gone, content, icon;
}

/// SwiftUI's `RainbowOutlineSearchPress`: 0.92 while held, eased over 0.13 s.
class _Press extends StatefulWidget {
  const _Press({required this.label, required this.onTap, required this.child});

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    onTap: widget.onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? .92 : 1,
        duration: const Duration(milliseconds: 130),
        curve: easeOutStrong,
        child: widget.child,
      ),
    ),
  );
}

/// The placeholder and autoplay's caret, which hangs off the measured text.
class _FieldOverlayPainter extends CustomPainter {
  _FieldOverlayPainter(this.value, this.caret, this.style);

  final String value;
  final double caret;
  final TextStyle style;

  static final _placeholder = TextStyle(
    fontFamily: systemFamily(16),
    fontSize: 16,
    color: rgb(0x9AA0A6),
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (value.isEmpty) {
      final p = textPainter('Ask anything', _placeholder, maxLines: 1);
      p.paint(canvas, Offset(0, (size.height - p.height) / 2));
    }
    if (caret <= 0) return;
    final w = value.isEmpty
        ? 0.0
        : textPainter(value.replaceAll(' ', ' '), style).width;
    final x = w + (value.isEmpty ? -2 : 1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, (size.height - 20) / 2, 2, 20),
        const Radius.circular(1),
      ),
      Paint()..color = rgb(0x4285F4, caret),
    );
  }

  @override
  bool shouldRepaint(_FieldOverlayPainter old) =>
      old.value != value || old.caret != caret;
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.tint);

  final Path icon;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    icon,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = tint,
  );

  @override
  bool shouldRepaint(_IconPainter old) => old.icon != icon || old.tint != tint;
}

class _SendPainter extends CustomPainter {
  const _SendPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(const Offset(20, 20), 20, Paint()..color = rgb(0x2F5FD0))
      ..translate(10, 10)
      ..drawPath(
        _Icons.arrow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = rgb(0xFFFFFF),
      );
  }

  @override
  bool shouldRepaint(_SendPainter old) => false;
}

typedef _Tone = (double, double, double);

const _Tone _green = (52, 168, 83),
    _yellow = (251, 188, 4),
    _red = (234, 67, 53),
    _violet = (161, 66, 244),
    _blue = (66, 133, 244),
    _white = (255, 255, 255),
    _pale = (201, 215, 245);
const _wheel = [_green, _yellow, _red, _violet, _blue];

_Tone _mix(_Tone a, _Tone b, double t) =>
    (lerpD(a.$1, b.$1, t), lerpD(a.$2, b.$2, t), lerpD(a.$3, b.$3, t));

Color _color(_Tone t, double alpha) => Color.fromRGBO(
  t.$1.round().clamp(0, 255),
  t.$2.round().clamp(0, 255),
  t.$3.round().clamp(0, 255),
  clamp01(alpha),
);

/// The colour wheel at [x] turns: green, yellow, red, violet, blue and round to green again.
_Tone _ramp(double x) {
  final at = (x - x.floorToDouble()) * _wheel.length;
  final index = math.min(_wheel.length - 1, at.floor());
  return _mix(_wheel[index], _wheel[(index + 1) % _wheel.length], at - index);
}

/// The outline `o` of the way from pill to card and `f` of the way from there to the flat line.
(double, double, double) _outlineBox(double o, double f) {
  final w = lerpD(lerpD(_K.pillWidth, _K.cardWidth, o), _K.lineWidth, f);
  final h = lerpD(lerpD(_K.pillHeight, _K.cardHeight, o), _K.lineHeight, f);
  final r = lerpD(
    lerpD(_K.pillHeight / 2, _K.cardRadius, o),
    _K.lineHeight / 2,
    f,
  );
  return (w, h, math.max(.01, math.min(r, math.min(h / 2, w / 2))));
}

class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.state, Listenable repaint) : super(repaint: repaint);

  final RainbowOutlineSearchState state;

  final _piece = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _K.stroke;
  final _line = Path();

  // The box of this frame, read by `_point`.
  double _w = 0, _h = 0, _r = 0;
  static const _cx = _K.width / 2, _cy = _K.height / 2;

  /// The point [u] (in turns) of the way round the rounded rectangle.
  Offset _point(double u) {
    final r = _r;
    final across = math.max(0.0, _w - 2 * r);
    final down = math.max(0.0, _h - 2 * r);
    final corner = math.pi / 2 * r;
    final left = _cx - _w / 2, right = _cx + _w / 2;
    final top = _cy - _h / 2, bottom = _cy + _h / 2;
    var s = (u - u.floorToDouble()) * (2 * across + 2 * down + 4 * corner);
    if (s < across) return Offset(right - r - s, top);
    s -= across;
    if (s < corner) {
      return Offset(
        left + r - r * math.sin(s / r),
        top + r - r * math.cos(s / r),
      );
    }
    s -= corner;
    if (s < down) return Offset(left, top + r + s);
    s -= down;
    if (s < corner) {
      return Offset(
        left + r - r * math.cos(s / r),
        bottom - r + r * math.sin(s / r),
      );
    }
    s -= corner;
    if (s < across) return Offset(left + r + s, bottom);
    s -= across;
    if (s < corner) {
      return Offset(
        right - r + r * math.sin(s / r),
        bottom - r + r * math.cos(s / r),
      );
    }
    s -= corner;
    if (s < down) return Offset(right, bottom - r - s);
    s -= down;
    return Offset(
      right - r + r * math.cos(s / r),
      top + r - r * math.sin(s / r),
    );
  }

  /// Strokes the outline between two positions in short pieces, each in the colour and opacity
  /// [tone] gives for its place (0…1) along the stretch.
  void _ribbon(
    Canvas canvas,
    double from,
    double to,
    int pieces,
    (_Tone, double) Function(double q) tone,
  ) {
    final step = (to - from) / pieces;
    for (var i = 0; i < pieces; i++) {
      final (tint, alpha) = tone((i + .5) / pieces);
      if (alpha <= .004) continue;
      canvas.drawLine(
        _point(from + step * i),
        // A hair longer than its share, so no seam shows between two pieces.
        _point(from + step * (i + 1.08)),
        _piece..color = _color(tint, alpha),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = state._values();
    final time = state.model.time;
    final o = v.shape, f = v.f, gone = v.gone, drawn = v.drawn, veil = v.veil;
    final (bw, bh, br) = _outlineBox(o, f);
    _w = bw;
    _h = bh;
    _r = br;
    final rect = Rect.fromCenter(
      center: const Offset(_cx, _cy),
      width: bw,
      height: bh,
    );
    final outline = RRect.fromRectAndRadius(rect, Radius.circular(br));
    final card = clamp01(o) * veil;
    final folded = clamp01(f);

    if (card > 0 && gone <= 0) {
      canvas
        ..drawRRect(
          outline.shift(const Offset(0, _K.shadowDrop)),
          Paint()
            ..color = Color.fromRGBO(0, 0, 0, .1 * card * (1 - folded))
            ..maskFilter = const MaskFilter.blur(
              BlurStyle.normal,
              _K.shadowBlur,
            ),
        )
        // The white card takes the colour of the line it folds into.
        ..drawRRect(
          outline,
          Paint()..color = _color(_mix(_white, _blue, folded), card),
        )
        ..drawRRect(
          outline,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = _color(_pale, card * (1 - folded)),
        );
    }

    // The folded card is a line of light: it glows, bows upwards and fades.
    if (folded > 0) {
      _line
        ..reset()
        ..moveTo(rect.left, _cy)
        ..quadraticBezierTo(_cx, _cy - _K.lineBow * 2 * gone, rect.right, _cy);
      canvas.drawPath(
        _line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _K.glowWidth
          ..strokeCap = StrokeCap.round
          ..color = _color(_blue, .6 * folded * (1 - gone) * veil)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _K.glowBlur),
      );
      if (gone > 0) {
        canvas.drawPath(
          _line,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = _K.lineHeight
            ..strokeCap = StrokeCap.round
            ..color = _color(_blue, (1 - gone) * veil),
        );
      }
    }

    // The pill: a ribbon over the top left, round the left cap and along the bottom, fading right.
    final closed = (1 - clamp01(v.o * 2.5)) * veil;
    if (closed > 0 && drawn > 0) {
      // It is drawn from its right end; `front` is how far the drawing has come.
      final front = 1 - drawn * 1.1;
      final lead = math.min(1.0, (1 - drawn) * 4);
      _ribbon(canvas, _K.ribbonFrom, _K.ribbonTo, _K.ribbonPieces, (q) {
        final rest = smooth(0, .14, q) * (1 - smooth(.45, 1, q));
        // While it is drawn, a bright head runs ahead of the faded ribbon it leaves behind.
        final head = lead * (1 - smooth(0, .3, q - front));
        return (
          _ramp(q * _K.rampSpan - time / _K.loop),
          math.max(rest, head) * clamp01((q - front) / .1) * closed,
        );
      });
    }

    // The card: a green, yellow and red streak travelling round the pale border.
    final streak = card * (1 - folded);
    if (streak > 0) {
      final from = _K.streakFrom - _K.streakLaps * time / _K.loop;
      _ribbon(canvas, from, from + _K.streakLength, _K.streakPieces, (q) {
        final tone = q < .5
            ? _mix(_green, _yellow, q * 2)
            : _mix(_yellow, _red, q * 2 - 1);
        return (tone, smooth(0, .3, q) * (1 - smooth(.7, 1, q)) * streak);
      });
    }

    // The magnifying glass with its sparkle, on the pill's left end.
    final icon = v.icon;
    if (icon > 0) {
      final c = Offset((_K.width - _K.pillWidth) / 2 + _K.iconX, _cy);
      final ink = rgb(0x1F1F1F, icon);
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..scale(.8 + .2 * icon)
        ..translate(-14, -14)
        ..drawPath(
          _Icons.glass,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round
            ..color = ink,
        )
        ..drawPath(_Icons.sparkle, Paint()..color = ink)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => old.state != state;
}

/// The icons, as outlines in a 20 pt box (the magnifying glass and its sparkle in 28 pt).
abstract final class _Icons {
  static final glass = _svg(
    'M19.47 13.65 C19.2 16.73 17.07 19.33 14.1 20.2 C11.13 21.06 7.93 20.02 6.05 17.56 '
    'C4.17 15.11 3.98 11.75 5.59 9.11 C7.19 6.46 10.25 5.07 13.3 5.61 M17.6 18.6 L23.4 24.4',
  );
  static final sparkle = _svg(
    'M21 1.5 C21.6 4.57 23.43 6.4 26.5 7 C23.43 7.6 21.6 9.43 21 12.5 C20.4 9.43 18.57 7.6 '
    '15.5 7 C18.57 6.4 20.4 4.57 21 1.5 Z',
  );
  static final close = _svg('M5.5 5.5 L14.5 14.5 M14.5 5.5 L5.5 14.5');
  static final image = _svg(
    'M5 3.5 L15 3.5 C15.83 3.5 16.5 4.17 16.5 5 L16.5 15 C16.5 15.83 15.83 16.5 15 16.5 '
    'L5 16.5 C4.17 16.5 3.5 15.83 3.5 15 L3.5 5 C3.5 4.17 4.17 3.5 5 3.5 Z '
    'M3.5 13.5 L7 10 L10 13 L12.5 10.5 L16.5 14.5',
  );
  static final lens = _svg(
    'M3.5 7 L3.5 5.5 C3.5 4.4 4.4 3.5 5.5 3.5 L7 3.5 M13 3.5 L14.5 3.5 C15.6 3.5 16.5 4.4 '
    '16.5 5.5 L16.5 7 M16.5 13 L16.5 14.5 C16.5 15.6 15.6 16.5 14.5 16.5 L13 16.5 '
    'M7 16.5 L5.5 16.5 C4.4 16.5 3.5 15.6 3.5 14.5 L3.5 13 M12.6 10 C12.6 11.44 11.44 12.6 '
    '10 12.6 C8.56 12.6 7.4 11.44 7.4 10 C7.4 8.56 8.56 7.4 10 7.4 C11.44 7.4 12.6 8.56 12.6 10 Z',
  );
  static final mic = _svg(
    'M10 2.5 C11.38 2.5 12.5 3.62 12.5 5 L12.5 9.5 C12.5 10.88 11.38 12 10 12 C8.62 12 7.5 '
    '10.88 7.5 9.5 L7.5 5 C7.5 3.62 8.62 2.5 10 2.5 Z M5 9.5 C5 12.26 7.24 14.5 10 14.5 '
    'C12.76 14.5 15 12.26 15 9.5 M10 14.5 L10 17.5',
  );
  static final arrow = _svg('M10 15.5 L10 4.5 M5.5 9 L10 4.5 L14.5 9');

  /// The part of SVG path data the icons use: absolute M, L, C and Z.
  static Path _svg(String data) {
    final tokens = RegExp(
      r'[MLCZ]|-?[0-9.]+',
    ).allMatches(data).map((m) => m.group(0)!).toList();
    final path = Path();
    var i = 0, command = 'M';
    double next() => double.parse(tokens[i++]);
    while (i < tokens.length) {
      if (RegExp(r'^[MLCZ]$').hasMatch(tokens[i])) command = tokens[i++];
      switch (command) {
        case 'M':
          path.moveTo(next(), next());
          command = 'L';
        case 'L':
          path.lineTo(next(), next());
        case 'C':
          path.cubicTo(next(), next(), next(), next(), next(), next());
        default:
          path.close();
      }
    }
    return path;
  }
}
