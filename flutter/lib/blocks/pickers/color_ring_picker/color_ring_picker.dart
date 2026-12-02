import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = ColorRingPickerMetrics;

/// A colour picker laid out as a ring. Every colour is a small outlined circle on the ring, except the
/// chosen one: its place is empty and it sits in the middle as a large, thick ring. Tapping a circle (or
/// sliding a finger over it) swaps the two: the large ring shrinks back to its place while the tapped one
/// travels to the middle and grows.
///
/// [autoPlay] makes six picks on alternating sides of the ring in an 8 s loop, the last one back on
/// [selection]. A touch stops it; 2 s after the last touch it goes back to [selection] and starts over.
/// Reduce Motion: no loop, the two circles change places at once.
class ColorRingPicker extends StatefulWidget {
  const ColorRingPicker({
    super.key,
    this.colors = ColorRingPickerMetrics.samples,
    this.selection = 1,
    this.title = 'Pick a color',
    this.message =
        'Color coding a space makes it easier\nto spot when you need it.',
    this.action = 'FINISH & SAVE',
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
    this.onFinish,
  });

  /// The colours (0xRRGGBB), clockwise from 12 o'clock.
  final List<int> colors;

  /// The colour chosen at first; [autoPlay] comes back to it at the end of every loop.
  final int selection;
  final String title, message, action;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the colour that was picked.
  final ValueChanged<int>? onChange;

  /// Called with the index of the chosen colour when the button is tapped.
  final ValueChanged<int>? onFinish;

  static const double loop = ColorRingPickerMetrics.loop;

  @override
  State<ColorRingPicker> createState() => ColorRingPickerState();
}

class ColorRingPickerState extends State<ColorRingPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  late ColorRingPickerModel _film, _live;
  final _repaint = ValueNotifier(0);

  /// Loop time while the film plays.
  double _t = 0;

  /// The finger owns the ring (from the first touch until the loop starts over).
  bool _owned = false, _resumed = false;
  double _lastTouch = -100;
  int? _pointer;
  int _shownSelected = -1;

  int get _rest => widget.selection.clamp(0, widget.colors.length - 1);
  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.colors.length > 1;
  bool get _filmShown =>
      widget.previewTime != null || _auto && !_owned && !_resumed;

  /// The model on screen and its clock, for the painters and tests.
  ColorRingPickerModel get shown => _filmShown ? _film : _live;
  double get clock => _filmShown ? (widget.previewTime ?? _t) % _K.loop : now;
  bool get owned => _owned;

  @override
  void initState() {
    super.initState();
    _build();
  }

  void _build() {
    _film = ColorRingPickerModel(widget.colors.length, _rest);
    _live = ColorRingPickerModel(widget.colors.length, _rest);
    _present();
  }

  @override
  void didUpdateWidget(ColorRingPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.colors.length != widget.colors.length ||
        oldWidget.selection != widget.selection) {
      _owned = _resumed = false;
      _t = 0;
      _build();
    }
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || _pointer != null || _live.moving(now));

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _owned = _resumed = false;
      _live.reset();
    }
    _t = 0;
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (_auto) {
      if (!_owned) {
        _t = (_t + dt) % _K.loop;
        if (_K.loop - _t < 1e-9) _t = 0;
        // Back from a touch: the live ring settles on the first colour, then the film takes over.
        if (_resumed && _t >= _K.firstAt) _resumed = false;
      } else if (_pointer == null && now - _lastTouch >= _K.resumeAfter) {
        _owned = false;
        _resumed = true;
        _t = 0;
        _live.select(_rest, now);
      }
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _film.film(preview % _K.loop);
    } else if (_filmShown) {
      _film.film(_t);
    }
    final selected = shown.selected;
    if (selected != _shownSelected) {
      _shownSelected = selected;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  /// A touch: the film hands its state over at this moment, and the wait before it resumes starts again.
  void _touch() {
    if (widget.previewTime != null) return;
    if (_filmShown) _copyFilm();
    _owned = true;
    _resumed = false;
    _lastTouch = now;
  }

  void _copyFilm() {
    final shift = now - _t;
    void copy(ColorRingPickerTrack to, ColorRingPickerTrack from) {
      to
        ..from = from.from
        ..to = from.to
        ..speed = from.speed
        ..kind = from.kind
        ..start = from.start + shift;
    }

    for (var i = 0; i < _live.count; i++) {
      copy(_live.lift[i], _film.lift[i]);
      copy(_live.swell[i], _film.swell[i]);
    }
    _live.selected = _film.selected;
  }

  void _pick(int i, {bool byHand = true}) {
    if (_live.select(i, now, reduced: reducedMotion)) {
      if (byHand) HapticFeedback.selectionClick();
      widget.onChange?.call(i);
    }
  }

  // MARK: touch

  Offset _place(int i) {
    final angle =
        i / math.max(widget.colors.length, 1) * 2 * math.pi - math.pi / 2;
    return Offset(
      _K.box / 2 + math.cos(angle) * _K.radius,
      _K.box / 2 + math.sin(angle) * _K.radius,
    );
  }

  /// The slot under a finger, if any. The chosen colour's slot is empty.
  int? _slot(Offset point) {
    int? best;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.colors.length; i++) {
      final d = (point - _place(i)).distance;
      if (d < _K.reach && d < bestDistance) {
        best = i;
        bestDistance = d;
      }
    }
    return best;
  }

  void _ringDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _touch();
    _ringAt(e.localPosition);
    wake();
  }

  void _ringMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _ringAt(e.localPosition);
  }

  void _ringAt(Offset p) {
    final hit = _slot(p);
    if (hit != null && hit != _live.selected) _pick(hit);
    _lastTouch = now;
    _present();
    wake();
  }

  void _ringUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _lastTouch = now;
    wake();
  }

  void _finish() {
    if (widget.previewTime != null) return;
    _touch();
    HapticFeedback.selectionClick();
    if (!reducedMotion) {
      _live.press.retarget(1, ColorRingPickerKind.pulse, now);
    }
    widget.onFinish?.call(_live.selected);
    _present();
    wake();
  }

  void _step(int by) {
    _touch();
    final n = widget.colors.length;
    _pick((_live.selected + by + n) % n, byHand: false);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.colors.length;
    final selected = shown.selected;
    return Center(
      child: SizedBox(
        width: _K.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 38,
              child: Center(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontFamily: '.AppleSystemUIFontSerif',
                    fontFamilyFallback: ['New York', 'Georgia', 'serif'],
                    fontSize: 30,
                    fontWeight: FontWeight.w300,
                    color: Color(0xFFFFFFFF),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 42,
              child: Center(
                child: Text(
                  widget.message,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: typeStyle(
                    15,
                    rgb(0x8a8f98),
                    lineHeight: 21,
                    kerning: -.23,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Semantics(
              label: widget.title,
              value: '${selected + 1} of $n',
              increasedValue: '${(selected + 1) % n + 1} of $n',
              decreasedValue: '${(selected + n - 1) % n + 1} of $n',
              onIncrease: () => _step(1),
              onDecrease: () => _step(-1),
              child: Listener(
                onPointerDown: _ringDown,
                onPointerMove: _ringMove,
                onPointerUp: _ringUp,
                onPointerCancel: _ringUp,
                behavior: HitTestBehavior.opaque,
                child: SizedBox.square(
                  dimension: _K.box,
                  child: CustomPaint(painter: _RingPainter(this, _repaint)),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Semantics(
              button: true,
              label: widget.action,
              onTap: _finish,
              child: GestureDetector(
                onTap: _finish,
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: _K.buttonW,
                  height: _K.buttonH,
                  child: CustomPaint(painter: _ButtonPainter(this, _repaint)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final ColorRingPickerState state;
  final _stroke = Paint()..style = PaintingStyle.stroke;
  var _order = Int32List(0);
  var _keys = Float64List(0);

  @override
  void paint(Canvas canvas, Size size) {
    final model = state.shown, now = state.clock;
    final colors = state.widget.colors;
    if (model.count != colors.length) return;
    final middle = size.center(Offset.zero);
    final chosen = model.selected;
    // The chosen circle is drawn last, over the one it crosses on its way in.
    final n = colors.length;
    if (_order.length != n) {
      _order = Int32List(n);
      _keys = Float64List(n);
    }
    for (var i = 0; i < n; i++) {
      final k = i == chosen ? 2.0 : model.lift[i].value(now);
      // Insertion sort by lift, stable.
      var j = i;
      while (j > 0 && _keys[j - 1] > k) {
        _keys[j] = _keys[j - 1];
        _order[j] = _order[j - 1];
        j--;
      }
      _keys[j] = k;
      _order[j] = i;
    }
    for (final i in _order) {
      final t = model.lift[i].value(now);
      final from = state._place(i);
      final center = Offset.lerp(from, middle, t)!;
      final line = math.max(1.5, _mix(_K.smallLine, _K.largeLine, t));
      // A tapped circle swells in place before it sets off.
      final across =
          math.max(8.0, _mix(_K.small, _K.large, t)) *
          (1 + .25 * model.swell[i].value(now) * (1 - clamp01(t * 3)));
      final r = (across - line) / 2;
      _stroke
        ..color = rgb(colors[i])
        ..strokeWidth = line;
      canvas.drawCircle(center, r, _stroke);
    }
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => false;
}

class _ButtonPainter extends CustomPainter {
  _ButtonPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final ColorRingPickerState state;
  final _fill = Paint()..color = rgb(0xf2431e);

  @override
  void paint(Canvas canvas, Size size) {
    final press = state._live.press.value(state.now);
    final rect = Offset.zero & size;
    paintAbout(canvas, rect.center, () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
        _fill,
      );
      final label = textPainter(
        state.widget.action,
        typeStyle(
          11,
          const Color(0xFFFFFFFF),
          weight: FontWeight.w700,
          kerning: 1.4,
        ),
      );
      // SwiftUI's tracking adds space after every glyph, the last included: centre without it.
      label.paint(
        canvas,
        rect.center - Offset((label.width - 1.4) / 2, label.height / 2),
      );
    }, scale: 1 - .06 * press);
  }

  @override
  bool shouldRepaint(_ButtonPainter oldDelegate) => false;
}
