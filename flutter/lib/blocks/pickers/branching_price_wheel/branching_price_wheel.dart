import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = BranchingPriceWheelMetrics;

/// A price picker made of two wheels at right angles that share one cell. The tens run down a column; the amount
/// in the middle is large and green, and from it the units branch out to the right in a hairline weight. Dragging
/// up or down turns the column (the branch folds away while it moves and shoots out again from the new ten);
/// dragging sideways slides the units through the shared cell, each one thickening and turning green as it
/// arrives. Tapping an amount goes to it; Save keeps it.
///
/// [autoPlay] is an 8.5 s loop from 60$: 61$, 62$, back to 60$, the column to 80$, 81$, back to 80$ and up to
/// 60$; 2 s after a touch it returns to 60$ and starts over. Reduce Motion: every change is a jump.
class BranchingPriceWheel extends StatefulWidget {
  const BranchingPriceWheel({
    super.key,
    this.low = 30,
    this.high = 100,
    this.initial = 60,
    this.currency = r'$',
    this.saveLabel = 'Save',
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
    this.onSave,
    this.onClose,
  });

  /// The lowest and the highest amount. The column lists every ten between them.
  final int low, high;

  /// The amount selected at first.
  final int initial;

  /// Written after each amount.
  final String currency;
  final String saveLabel;
  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the amount after every step.
  final ValueChanged<int>? onChange;

  /// Called with the amount when Save is tapped.
  final ValueChanged<int>? onSave;
  final VoidCallback? onClose;

  static const double loop = _K.loop;

  @override
  State<BranchingPriceWheel> createState() => _BranchingPriceWheelState();
}

class _BranchingPriceWheelState extends State<BranchingPriceWheel>
    with SingleTickerProviderStateMixin, EngineClock {
  late BranchingPriceWheelModel _model = _make();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  int? _pointer;
  Offset _start = Offset.zero;
  VelocityTracker? _tracker;
  int _announced = -1;

  /// The model, for tests.
  BranchingPriceWheelModel get model => _model;

  bool get _preview => widget.previewTime != null;

  BranchingPriceWheelModel _make() => BranchingPriceWheelModel(
    low: widget.low,
    high: widget.high,
    initial: widget.initial,
    auto: widget.autoPlay,
    reduced: reducedMotion,
  );

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  bool get moving => !_preview && _model.moving;

  @override
  void onReducedMotion(bool reduced) {
    _model.configure(auto: widget.autoPlay, reduced: reduced);
    _present();
  }

  @override
  void onTick(double now, double dt) {
    _model.advance(dt);
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _model = BranchingPriceWheelModel.filmAt(
        preview,
        low: widget.low,
        high: widget.high,
        initial: widget.initial,
      );
    } else {
      final m = _model;
      for (var i = 0; i < m.tenTicks; i++) {
        HapticFeedback.selectionClick();
      }
      for (var i = 0; i < m.unitTicks; i++) {
        HapticFeedback.lightImpact();
      }
      m
        ..tenTicks = 0
        ..unitTicks = 0;
      for (final v in m.changes) {
        widget.onChange?.call(v);
      }
      for (final v in m.saves) {
        widget.onSave?.call(v);
      }
      m.changes.clear();
      m.saves.clear();
    }
    if (_model.amount != _announced) {
      _announced = _model.amount;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks)
        setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(BranchingPriceWheel old) {
    super.didUpdateWidget(old);
    if (old.low != widget.low ||
        old.high != widget.high ||
        old.initial != widget.initial) {
      _model = _make();
    } else if (old.autoPlay != widget.autoPlay) {
      _model.configure(auto: widget.autoPlay, reduced: reducedMotion);
    }
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  static bool _inSave(Offset p) =>
      (p.dx - _K.saveX).abs() <= _K.saveWidth / 2 &&
      (p.dy - _K.saveY).abs() <= _K.saveHeight / 2;
  static bool _inClose(Offset p) =>
      (p.dx - _K.closeX).abs() <= 22 && (p.dy - _K.closeY).abs() <= 22;

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _start;
    if (_model.drag(d.dx, d.dy)) {
      _present();
      wake();
    }
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final m = _model;
    if (m.axis == BranchingPriceWheelAxis.none &&
        !cancelled &&
        _inSave(_start)) {
      _saveTap();
    } else if (m.axis == BranchingPriceWheelAxis.none &&
        !cancelled &&
        _inClose(_start)) {
      _closeTap();
    } else if (m.axis != BranchingPriceWheelAxis.none || !cancelled) {
      final v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
      m.end(v.dx, v.dy, _start.dx, _start.dy);
    }
    _tracker = null;
    _present();
    wake();
  }

  void _saveTap() {
    _model
      ..touch()
      ..save();
    _present();
    wake();
  }

  void _closeTap() {
    _model.touch();
    widget.onClose?.call();
    _present();
    wake();
  }

  void _step(int by) {
    final m = _model;
    m.touch();
    final unit = m.unit + by;
    if (unit >= 0 && unit <= m.maxUnit(m.ten)) {
      m.slide(unit, tick: true);
    } else if (by > 0 && m.ten < m.tens.length - 1) {
      m.turn(m.ten + 1, tick: true);
    } else if (by < 0 && m.ten > 0) {
      m.turn(m.ten - 1, tick: true);
      m.slide(m.maxUnit(m.ten));
    }
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final m = _model, c = widget.currency;
    final up = m.unit < m.maxUnit(m.ten) || m.ten < m.tens.length - 1;
    final down = m.unit > 0 || m.ten > 0;
    String amount(int v) => '$v$c';
    final next = m.unit < m.maxUnit(m.ten)
        ? m.amount + 1
        : (m.ten < m.tens.length - 1 ? m.tens[m.ten + 1] : m.amount);
    final previous = m.unit > 0
        ? m.amount - 1
        : (m.ten > 0 ? m.tens[m.ten - 1] + m.maxUnit(m.ten - 1) : m.amount);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (e) => _up(e, cancelled: true),
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _painter)),
            Positioned(
              left: 0,
              right: 0,
              top: _K.centerY - _K.rowPitch / 2,
              height: _K.rowPitch,
              child: Semantics(
                label: 'Price',
                value: amount(m.amount),
                increasedValue: up ? amount(next) : null,
                decreasedValue: down ? amount(previous) : null,
                onIncrease: up ? () => _step(1) : null,
                onDecrease: down ? () => _step(-1) : null,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: _K.closeX - 22,
              top: _K.closeY - 22,
              width: 44,
              height: 44,
              child: Semantics(
                button: true,
                label: 'Close',
                onTap: _closeTap,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: _K.saveX - _K.saveWidth / 2,
              top: _K.saveY - _K.saveHeight / 2,
              width: _K.saveWidth,
              height: _K.saveHeight,
              child: Semantics(
                button: true,
                label: widget.saveLabel,
                onTap: _saveTap,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _BranchingPriceWheelState state;
  final _shadow = Paint()
    ..color = rgb(0x8fa3b8, .28)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28);
  final _fill = Paint(), _layer = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _cross = Path();
  static final _card = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _K.width, _K.height),
    const Radius.circular(_K.corner),
  );

  /// Text in [color] with its alpha as the opacity: the cached painter of an opaque base colour directly, any
  /// other colour through a layer tinting a white painter (so the frame loop lays out nothing new).
  void _text(
    Canvas canvas,
    String text,
    TextStyle white,
    Color color,
    Offset at, {
    TextPainter? base,
  }) {
    final a = color.a;
    if (a <= .004) return;
    if (base != null) {
      base.paint(canvas, at);
      return;
    }
    final p = textPainter(text, white);
    _layer.colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    canvas.saveLayer((at & p.size).inflate(2), _layer);
    p.paint(canvas, at);
    canvas.restore();
  }

  /// One amount at its left edge [x], centred on [y]: heavy in [color] over hairline pale, by [heavy].
  void _cell(
    Canvas canvas,
    int value,
    double heavy,
    int color,
    double scale,
    double opacity,
    double x,
    double y,
  ) {
    if (opacity <= .004) return;
    final text = '$value${state.widget.currency}';
    canvas
      ..save()
      ..translate(x, y)
      ..scale(scale);
    final thin = typeStyle(
      _K.largeSize,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w100,
      tabular: true,
    );
    final bold = typeStyle(
      _K.largeSize,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w800,
      tabular: true,
    );
    final ta = (1 - heavy) * opacity, ha = heavy * opacity;
    if (ta > .004) {
      final h = textPainter(text, thin).height;
      final base = ta >= .996
          ? textPainter(
              text,
              typeStyle(
                _K.largeSize,
                rgb(_K.pale),
                weight: FontWeight.w100,
                tabular: true,
              ),
            )
          : null;
      _text(
        canvas,
        text,
        thin,
        rgb(_K.pale, ta),
        Offset(0, -h / 2),
        base: base,
      );
    }
    if (ha > .004) {
      final h = textPainter(text, bold).height;
      final c = rgb(color, ha);
      final base = ha >= .996 && (color == _K.navy || color == _K.green)
          ? textPainter(
              text,
              typeStyle(
                _K.largeSize,
                rgb(color),
                weight: FontWeight.w800,
                tabular: true,
              ),
            )
          : null;
      _text(canvas, text, bold, c, Offset(0, -h / 2), base: base);
    }
    canvas.restore();
  }

  static int _mix(int a, int b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    int ch(int s) =>
        ((a >> s & 255) + ((b >> s & 255) - (a >> s & 255)) * t).round();
    return ch(16) << 16 | ch(8) << 8 | ch(0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = state._model, now = m.now;
    final column = m.column.value(now),
        units = m.units.value(now),
        branch = m.branch.value(now);
    final dim = m.dim.value(now),
        saved = m.saved.value(now),
        pop = m.pop.value(now);
    final rowY = _K.centerY + (m.ten - column) * _K.rowPitch;

    canvas.drawRSuperellipse(_card.shift(const Offset(0, 18)), _shadow);
    _fill.color = const Color(0xFFFFFFFF);
    canvas
      ..drawRSuperellipse(_card, _fill)
      ..save()
      ..clipRSuperellipse(_card);

    for (var i = 0; i < m.tens.length; i++) {
      final away = i - column, near = clamp01(1 - away.abs());
      final pushed = i == m.ten ? units : 0.0;
      final opacity =
          clamp01(1 - pushed) *
          clamp01((4.7 - away.abs()) / .7) *
          (i == m.ten ? 1 : dim);
      final x =
          _K.columnX + (_K.cellX - _K.columnX) * near - pushed * _K.unitPitch;
      _cell(
        canvas,
        m.tens[i],
        clamp01(1 - pushed),
        _mix(_K.navy, _K.green, near),
        _K.smallSize / _K.largeSize + (1 - _K.smallSize / _K.largeSize) * near,
        opacity,
        x,
        _K.centerY + away * _K.rowPitch,
      );
    }

    for (var u = 1; u < 10; u++) {
      if (u > m.maxUnit(m.ten)) break;
      final away = u - units, place = u - m.unit;
      final out = place >= 1 ? branchingPriceWheelOut(branch, place) : 1.0;
      final x = _K.cellX + away * _K.unitPitch - _K.branchSlide * (1 - out);
      final opacity =
          out *
          (away < 0 ? clamp01(1 + away) : 1) *
          clamp01((_K.width - 20 - x) / 60);
      if (opacity > .01)
        _cell(
          canvas,
          m.tens[m.ten] + u,
          clamp01(1 - away.abs()),
          _K.green,
          1,
          opacity,
          x,
          rowY,
        );
    }

    // Close.
    if (_cross.getBounds().isEmpty) {
      _cross
        ..moveTo(_K.closeX - 5, _K.closeY - 5)
        ..lineTo(_K.closeX + 5, _K.closeY + 5)
        ..moveTo(_K.closeX + 5, _K.closeY - 5)
        ..lineTo(_K.closeX - 5, _K.closeY + 5);
    }
    _stroke
      ..color = rgb(_K.navy)
      ..strokeWidth = 1.4;
    canvas.drawPath(_cross, _stroke);

    // Save: its label and a small check, or a large check for a second after a tap.
    canvas
      ..save()
      ..translate(_K.saveX, _K.saveY)
      ..scale(pop);
    _fill.color = rgb(_K.green);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: _K.saveWidth,
          height: _K.saveHeight,
        ),
        const Radius.circular(_K.saveHeight / 2),
      ),
      _fill,
    );
    final labelAlpha = 1 - clamp01(saved);
    if (labelAlpha > .004) {
      final white = typeStyle(
        12,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w700,
      );
      final p = textPainter(state.widget.saveLabel, white);
      final left = -(p.width + 7 + 9) / 2;
      _text(
        canvas,
        state.widget.saveLabel,
        white,
        rgb(0xFFFFFF, labelAlpha),
        Offset(left, -p.height / 2),
        base: labelAlpha >= .996 ? p : null,
      );
      _drawCheck(canvas, left + p.width + 7, -3.5, 9, 7, 1.8, labelAlpha);
    }
    final big = clamp01(saved);
    if (big > .004) {
      final s = .5 + .5 * saved;
      _drawCheck(canvas, -7.5 * s, -5.5 * s, 15 * s, 11 * s, 2.4 * s, big);
    }
    canvas
      ..restore()
      ..restore();
  }

  /// BranchingPriceWheelCheck in the box [x], [y], [w], [h].
  void _drawCheck(
    Canvas canvas,
    double x,
    double y,
    double w,
    double h,
    double width,
    double alpha,
  ) {
    final a = Offset(x, y + h * .55),
        b = Offset(x + w * .36, y + h),
        c = Offset(x + w, y);
    _stroke
      ..color = rgb(0xFFFFFF, alpha)
      ..strokeWidth = width;
    canvas
      ..drawLine(a, b, _stroke)
      ..drawLine(b, c, _stroke);
  }

  @override
  bool shouldRepaint(covariant _Painter old) => false;
}
