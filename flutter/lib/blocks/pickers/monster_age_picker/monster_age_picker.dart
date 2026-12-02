import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = MonsterAgePickerMotion;

/// The "How old is Mia?" step of an invented kids' learning app: a purple monster whose open mouth holds a
/// row of numbered teeth (3 to 14). The teeth are the picker; Continue makes the monster chomp.
///
/// Drag along the mouth (60 pt a tooth, rubber-banded past the ends; a selection haptic per tooth), release
/// to snap on a spring (220, damping 0.9) after a 0.18 s velocity projection, or tap a tooth. The middle
/// tooth grows and brightens, the pupils follow the row and the mouth widens with speed. Continue chomps
/// (success haptic) and the line under the question says "Yum! 8 years old". The monster blinks every 4.2 s.
/// [autoPlay]: a 9 s loop (5 → 8, chomp, back to 5), resumed 3.5 s after a touch once the row rests on 5.
/// Reduce Motion: no film, no stretch, no eye follow and no blink; the chomp is a short blink of the jaw.
class MonsterAgePicker extends StatefulWidget {
  const MonsterAgePicker({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<MonsterAgePicker> createState() => _MonsterAgePickerState();
}

class _MonsterAgePickerState extends State<MonsterAgePicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = MonsterAgePickerModel();
  final _repaint = ValueNotifier(0);
  late final _painter = _MonsterAgePickerPainter(this, _repaint);
  Timer? _blinkTimer;

  bool pressed = false;
  int _shownAge = 5, _shownChosen = -1;

  Size _size = Size.zero;
  double _top = 0, _bottom = 0;

  // Touch: one pointer, either the row (pan after 6 pt across, else a tap) or the button.
  int? _pointer;
  bool _onButton = false, _panning = false;
  Offset _origin = Offset.zero;
  Duration _downAt = Duration.zero;
  VelocityTracker? _velocity;

  bool get _pinned => widget.previewTime != null;

  @override
  bool get moving =>
      !_pinned && ((widget.autoPlay && !reducedMotion) || model.settling);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(MonsterAgePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    _wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _sync();
    _repaint.value++;
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _repaint.dispose();
    super.dispose();
  }

  void _wake() {
    _blinkTimer?.cancel();
    _blinkTimer = null;
    wake();
    _park();
  }

  @override
  void onTick(double now, double dt) {
    model.step(dt, auto: widget.autoPlay, reduced: reducedMotion);
    if (model.ticked) HapticFeedback.selectionClick();
    _sync();
    _repaint.value++;
    if (!moving) _park();
  }

  /// At rest, sleeps until the next blink (none under Reduce Motion).
  void _park() {
    if (moving || _pinned || reducedMotion || _blinkTimer != null || !mounted)
      return;
    final delay = math.max(.001, 4.2 - model.blinkPhase);
    _blinkTimer = Timer(Duration(microseconds: (delay * 1e6).round()), () {
      _blinkTimer = null;
      model.blinkBase += delay;
      wake();
    });
  }

  void _sync() {
    final p = widget.previewTime;
    if (p != null) {
      model
        ..off = _M.scriptOff(p)
        ..jaw = _M.scriptJaw(p)
        ..v = 0
        ..look = 0
        ..blink = 0
        ..age = _M.scriptOff(p).round() + 3;
      _repaint.value++;
    }
    final age = model.age;
    final chosen = p != null ? _M.pinnedChosen(p) : model.chosen;
    if ((age != _shownAge || chosen != _shownChosen) && mounted) {
      setState(() {
        _shownAge = age;
        _shownChosen = chosen;
      });
    }
  }

  // MARK: touch

  Rect get _row {
    final w = _size.width;
    return Rect.fromLTWH(
      24,
      (_size.height * .5).roundToDouble() - w * .12,
      w - 48,
      w * .5,
    );
  }

  Rect get _button =>
      Rect.fromLTWH(24, _size.height - _bottom - 78, _size.width - 48, 58);

  void _down(PointerDownEvent e) {
    if (_pinned || _pointer != null) return;
    final p = e.localPosition;
    if (_button.contains(p)) {
      _pointer = e.pointer;
      _onButton = true;
      setState(() => pressed = true);
      return;
    }
    if (!_row.contains(p)) return;
    _pointer = e.pointer;
    _onButton = false;
    _panning = false;
    _origin = p;
    _downAt = e.timeStamp;
    _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _onButton) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final dx = e.localPosition.dx - _origin.dx;
    if (!_panning) {
      if (dx.abs() <= 6) return;
      _panning = true;
      model.panStart();
    }
    model.panUpdate(dx, _velocity?.getVelocity().pixelsPerSecond.dx ?? 0);
    _wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final cancelled = e is PointerCancelEvent;
    if (_onButton) {
      setState(() => pressed = false);
      if (!cancelled && _button.contains(e.localPosition)) _chomp();
      return;
    }
    if (_panning) {
      _panning = false;
      model.panEnd(
        cancelled ? 0 : _velocity?.getVelocity().pixelsPerSecond.dx ?? 0,
      );
    } else if (!cancelled &&
        (e.localPosition - _origin).distance <= 10 &&
        e.timeStamp - _downAt <= const Duration(milliseconds: 500)) {
      model.tap(e.localPosition.dx - _size.width / 2);
    }
    _velocity = null;
    _wake();
  }

  void _chomp() {
    if (_pinned) return;
    HapticFeedback.heavyImpact();
    model.chomp();
    _wake();
  }

  void _stepAge(int delta) {
    if (_pinned) return;
    model.stepAge(delta);
    _wake();
  }

  static const _titleStyle = TextStyle(
    fontFamily: 'MonsterAgePickerTitanOneRegular',
    fontSize: 32,
    color: Color(0xFFFFFFFF),
  );
  static final _lineStyle = TextStyle(
    fontFamily: 'MonsterAgePickerNunitoBlack',
    fontSize: 16,
    color: rgb(0xFFFFFF, .75),
  );
  static const _continueStyle = TextStyle(
    fontFamily: 'MonsterAgePickerNunitoBlack',
    fontSize: 18,
    color: Color(0xFF3B1460),
  );

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    _top = padding.top;
    _bottom = padding.bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final size = _size;
        final line = _shownChosen >= 0
            ? 'Yum! ${_shownChosen + 3} years old'
            : 'Slide along the teeth';
        final button = _button;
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
              Positioned(
                top: _top + 10,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      label: 'Step 2 of 4',
                      child: const SizedBox(width: 178, height: 6),
                    ),
                    const SizedBox(height: 24),
                    Semantics(
                      header: true,
                      child: Transform.translate(
                        offset: const Offset(-1 / 3, 1 / 3),
                        child: const Text(
                          'How old is Mia?',
                          style: _titleStyle,
                          textScaler: TextScaler.noScaling,
                          maxLines: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      line,
                      style: _lineStyle,
                      textScaler: TextScaler.noScaling,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
              Positioned.fromRect(
                rect: _row,
                child: Semantics(
                  label: 'Age',
                  value: '$_shownAge years old',
                  increasedValue: '${math.min(14, _shownAge + 1)} years old',
                  decreasedValue: '${math.max(3, _shownAge - 1)} years old',
                  onIncrease: () => _stepAge(1),
                  onDecrease: () => _stepAge(-1),
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 24,
                top: button.top,
                width: size.width - 48,
                height: 54,
                child: Semantics(
                  button: true,
                  label: 'Continue with $_shownAge years old',
                  onTap: _chomp,
                  child: ExcludeSemantics(
                    child: Transform.scale(
                      scale: pressed ? .96 : 1,
                      alignment: const Alignment(0, 29 / 27 - 1),
                      child: Center(
                        child: Transform.translate(
                          offset: const Offset(-1 / 3, 0),
                          child: const Text(
                            'Continue',
                            style: _continueStyle,
                            textScaler: TextScaler.noScaling,
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MonsterAgePickerPainter extends CustomPainter {
  _MonsterAgePickerPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final _MonsterAgePickerState state;

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5
    ..strokeCap = StrokeCap.round;
  final _upper = Path();
  Size _cached = Size.zero;
  Shader? _body;

  static TextStyle _digit(double size, int color) => TextStyle(
    fontFamily: 'MonsterAgePickerNunitoBlack',
    fontSize: size,
    color: Color(0xFF000000 | color),
  );
  static final _digits = {
    for (final s in [22.0, 28.0])
      for (final c in [0x3B1460, 0x8B74B8]) (s, c): _digit(s, c),
  };
  static final _labels = [for (var n = 3; n <= 14; n++) '$n'];

  void _rect(
    Canvas c,
    double x,
    double y,
    double w,
    double h,
    double r,
    int color, [
    double alpha = 1,
  ]) {
    _fill.color = rgb(color, alpha);
    c.drawRRect(RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r)), _fill);
  }

  void _circle(Canvas c, double x, double y, double r, int color) {
    _fill.color = rgb(color);
    c.drawCircle(Offset(x, y), r, _fill);
  }

  @override
  void paint(Canvas c, Size size) {
    final s = state, o = s.model;
    final w = size.width,
        cx = w / 2,
        cy = (size.height * .5).roundToDouble(),
        r = w * .5;
    final top = s._top, bottom = s._bottom;
    if (_cached != size) {
      _cached = size;
      _body = ui.Gradient.radial(
        Offset(cx - r * .3, cy - r * .5),
        r * 1.6,
        const [Color(0xFFB996FF), Color(0xFF8C5CF6)],
      );
    }

    // The page, the shadow, the ears, the body and the step bar.
    _fill.color = const Color(0xFF6E3DE8);
    c.drawRect(Offset.zero & size, _fill);
    _fill.color = rgb(0x3A1680, .25);
    c.drawOval(
      Rect.fromLTWH(cx - r * .8, cy + r * .95, r * 1.6, r * .22),
      _fill,
    );
    _circle(c, cx - r * .72, cy - r * .62, r * .2, 0x8E62F5);
    _circle(c, cx + r * .72, cy - r * .62, r * .2, 0x8E62F5);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _body;
    c.drawRRect(
      RRect.fromLTRBR(
        cx - r * .92,
        cy - r * .85,
        cx + r * .92,
        cy + r,
        Radius.circular(r * .8),
      ),
      _fill,
    );
    _fill.shader = null;
    for (var i = 0; i < 4; i++) {
      _rect(
        c,
        cx - 89 + i * 46,
        top + 10,
        40,
        6,
        3,
        i < 2 ? 0xFFD84D : 0xFFFFFF,
        i < 2 ? 1 : .25,
      );
    }

    // The eyes: pupils follow the row, the lids blink, a happy squint while the jaw is shut.
    final happy = _M.clamp((o.jaw - .4) / .4);
    for (final k in const [-1.0, 1.0]) {
      final ex = cx + k * r * .34,
          ey = cy - r * .5,
          lx = o.look.clamp(-1.0, 1.0) * r * .07;
      _circle(c, ex, ey, r * .2, 0xFFFFFF);
      _circle(c, ex + lx, ey + r * .03, r * .095, 0x24123F);
      _circle(c, ex + lx + r * .03, ey - r * .01, r * .03, 0xFFFFFF);
      final lid = math.max(o.blink, happy);
      if (lid > 0) {
        c.save();
        c.clipRect(
          Rect.fromLTWH(ex - r * .22, ey - r * .22, r * .44, r * .44 * lid),
        );
        _circle(c, ex, ey, r * .205, 0x9D72FA);
        c.restore();
        if (happy > 0) {
          _stroke.color = rgb(0x24123F, happy);
          final arc = Rect.fromCenter(
            center: Offset(ex, ey + r * .08),
            width: r * .26,
            height: r * .2,
          );
          c.drawArc(
            arc,
            200 * math.pi / 180,
            140 * math.pi / 180,
            false,
            _stroke,
          );
        }
      }
    }

    // The mouth, its tongue, the upper fangs and the row of teeth.
    final stretch = math.min(1.0, o.v.abs() / 12) * .06,
        mw = w - 76 + w * stretch;
    final mBot = cy + r * .72,
        openTop = cy - r * .14,
        closedTop = mBot - 68 - 22;
    final mTop = openTop + (closedTop - openTop) * o.jaw;
    final radius = math.min(46.0, (mBot - mTop) / 2);
    final mouth = RRect.fromLTRBR(
      cx - mw / 2,
      mTop,
      cx + mw / 2,
      mBot,
      Radius.circular(radius),
    );
    _fill.color = const Color(0xFF3B1460);
    c.drawRRect(mouth, _fill);
    c.save();
    c.clipRRect(mouth);
    _fill.color = const Color(0xFFFF7BA6);
    c.drawOval(Rect.fromLTWH(cx - mw * .34, mBot - 46, mw * .68, 90), _fill);
    _upper.reset();
    for (var i = -3; i <= 3; i++) {
      final tx = cx + i * 48;
      _upper
        ..moveTo(tx - 18, mTop - 2)
        ..lineTo(tx + 18, mTop - 2)
        ..lineTo(tx, mTop + 26)
        ..close();
    }
    _fill.color = const Color(0xFFF4EEFF);
    c.drawPath(_upper, _fill);
    for (var i = 0; i < 12; i++) {
      final dx = (i - o.off) * 60;
      if (dx.abs() > mw / 2 + 60) continue;
      final near = _M.clamp(1 - (i - o.off).abs()), h = 54 + 14 * near;
      final ty = mBot - 16 - h + dx * dx / 2600 * .2;
      _rect(
        c,
        cx + dx - 25,
        ty,
        50,
        h + 30,
        16,
        near > .5 ? 0xFFFFFF : 0xE9DEFF,
      );
      if (near > .01)
        _rect(c, cx + dx - 25, ty, 50, h + 30, 16, 0xFFF7C2, .35 * near);
      final big = near > .5;
      final label = textPainter(
        _labels[i],
        _digits[(big ? 28.0 : 22.0, big ? 0x3B1460 : 0x8B74B8)]!,
      );
      paintBaseline(c, label, cx + dx - 1, ty + 34 + 4 * near, anchor: .5);
    }
    c.restore();

    // Continue: a yellow pill with a darker bottom edge, pressed to 96 %.
    final buttonY = size.height - bottom - 78;
    c.save();
    if (s.pressed) {
      c.translate(cx, buttonY + 29);
      c.scale(.96);
      c.translate(-cx, -buttonY - 29);
    }
    _rect(c, 24, buttonY, w - 48, 58, 29, 0xE0AE1F);
    c.save();
    c.clipRect(Rect.fromLTWH(24, buttonY, w - 48, 54));
    _rect(c, 24, buttonY, w - 48, 58, 29, 0xFFD84D);
    c.restore();
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _MonsterAgePickerPainter oldDelegate) => false;
}
