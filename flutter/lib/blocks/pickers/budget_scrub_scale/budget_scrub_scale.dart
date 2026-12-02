import 'dart:math' as math;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

typedef _K = BudgetScrubScaleMetrics;

class BudgetScrubScaleCategory {
  const BudgetScrubScaleCategory(this.name, this.icon, this.color, this.amount);

  final String name;

  /// Which drawn symbol the chip shows: 0 fork and knife, 1 cart, 2 car, 3 dumbbell, 4 document.
  final int icon;
  final int color;

  /// The category's budget at first.
  final int amount;

  static const samples = [
    BudgetScrubScaleCategory('Cafe', 0, 0x3d35e0, 400),
    BudgetScrubScaleCategory('Grocery', 1, 0x2eddc0, 650),
    BudgetScrubScaleCategory('Taxi', 2, 0xf5b83d, 170),
    BudgetScrubScaleCategory('Gym', 3, 0xf58a6b, 320),
    BudgetScrubScaleCategory('Bills', 4, 0xf06fa5, 540),
  ];
}

/// What the scale says about an amount of `from` or more.
class BudgetScrubScaleVerdict {
  const BudgetScrubScaleVerdict(this.from, this.title, this.lines);

  final int from;
  final String title;
  final List<String> lines;

  static const samples = [
    BudgetScrubScaleVerdict(0, 'Normal', [
      "It's ok to eat at your place",
      'Up to 5% of economy',
    ]),
    BudgetScrubScaleVerdict(600, "That's a lot", [
      'Sometimes, you can eat in cafe',
      'Up to 3% of economy',
    ]),
    BudgetScrubScaleVerdict(1200, 'Are you crazy?', [
      'Eat in restaurants every day',
      'Blow off 30% of money',
    ]),
  ];
}

/// A budget panel built around a ruler. The ruler is dragged sideways under a fixed indicator and flung with
/// momentum; the amount above it counts along on rolling digits, and a verdict under it rolls over when the amount
/// crosses a threshold. The row of chips on top picks the category: the chosen one opens into a coloured pill that
/// carries its amount, and the ruler slides to it.
///
/// [autoPlay] flings the ruler 400 → 900 → 1,600, opens Grocery and returns to Cafe at 400 in a 7 s loop; 2 s after
/// a touch it puts every amount back and starts over. Reduce Motion: everything jumps, nothing streaks.
class BudgetScrubScale extends StatefulWidget {
  const BudgetScrubScale({
    super.key,
    this.categories = BudgetScrubScaleCategory.samples,
    this.verdicts = BudgetScrubScaleVerdict.samples,
    this.initial = 0,
    this.maximum = 2000,
    this.step = 10,
    this.currency = r'$',
    this.saveLabel = 'Save',
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
    this.onSave,
  });

  final List<BudgetScrubScaleCategory> categories;

  /// In rising order of `from`; the first one should start at 0.
  final List<BudgetScrubScaleVerdict> verdicts;

  /// Index of the category that is open at first.
  final int initial;

  /// The scale runs from 0 to [maximum], one mark every [step].
  final int maximum, step;
  final String currency, saveLabel;
  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the category's index and its amount when the ruler settles or another category opens.
  final void Function(int category, int amount)? onChange;

  /// Called with every category's amount when Save is tapped.
  final ValueChanged<List<int>>? onSave;

  static const double loop = _K.loop;

  @override
  State<BudgetScrubScale> createState() => _BudgetScrubScaleState();
}

class _BudgetScrubScaleState extends State<BudgetScrubScale>
    with SingleTickerProviderStateMixin, EngineClock {
  late BudgetScrubScaleSetup _setup = _makeSetup();
  late BudgetScrubScaleModel _model = BudgetScrubScaleModel(
    _setup,
    auto: widget.autoPlay,
    reduced: false,
  );
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  int? _pointer;
  Offset _start = Offset.zero;
  int _target = -1; // -1 nothing, 0... chips, 100 Save, 200 the ruler's panel
  bool _dragging = false;
  VelocityTracker? _tracker;
  (int, int) _announced = (-1, -1);

  /// The model, for tests.
  BudgetScrubScaleModel get model => _model;

  bool get _preview => widget.previewTime != null;

  BudgetScrubScaleSetup _makeSetup() => BudgetScrubScaleSetup(
    amounts: [for (final c in widget.categories) c.amount],
    thresholds: [for (final v in widget.verdicts) v.from],
    initial: widget.initial,
    maximum: widget.maximum,
    step: widget.step,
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
    final m = _model;
    if (preview != null) {
      _model = BudgetScrubScaleModel.filmAt(preview, _setup);
    } else {
      for (var i = 0; i < m.felt; i++) {
        HapticFeedback.selectionClick();
      }
      m.felt = 0;
      final onChange = widget.onChange;
      if (onChange != null) {
        for (final (c, a) in m.changes) {
          onChange(c, a);
        }
      }
      final onSave = widget.onSave;
      if (onSave != null) {
        for (final s in m.saves) {
          onSave(s);
        }
      }
      m.changes.clear();
      m.saves.clear();
    }
    final now = (
      _model.selected,
      _model.amounts.isEmpty ? 0 : _model.amounts[_model.selected],
    );
    if (now != _announced) {
      _announced = now;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks)
        setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(BudgetScrubScale old) {
    super.didUpdateWidget(old);
    if (old.categories != widget.categories ||
        old.verdicts != widget.verdicts ||
        old.initial != widget.initial ||
        old.maximum != widget.maximum ||
        old.step != widget.step) {
      _setup = _makeSetup();
      _model = BudgetScrubScaleModel(
        _setup,
        auto: widget.autoPlay,
        reduced: reducedMotion,
      );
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

  /// Chip [i]'s box on the panel now.
  Rect chipFrame(int i) {
    final m = _model;
    var left = _K.inset - m.scroll.value(m.now);
    for (var k = 0; k < m.expand.length; k++) {
      final e = m.expand[k].value(m.now);
      final w = _K.chip + (_K.pillW - _K.chip) * e,
          h = _K.chip + (_K.pillH - _K.chip) * e;
      if (k == i) return Rect.fromLTWH(left, _K.rowY - h / 2, w, h);
      left += w + _K.chipGap;
    }
    return Rect.zero;
  }

  static final _saveRect = Rect.fromLTWH(
    _K.width - _K.inset - _K.save,
    _K.height - _K.inset - _K.save,
    _K.save,
    _K.save,
  );

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null) return;
    final p = e.localPosition;
    _pointer = e.pointer;
    _start = p;
    _dragging = false;
    _tracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    _target = -1;
    if (_saveRect.contains(p)) {
      _target = 100;
    } else if (p.dy >= _K.scaleY) {
      _target = 200;
    } else {
      for (var i = 0; i < _model.expand.length; i++) {
        if (chipFrame(i).contains(p)) _target = i;
      }
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _start;
    if (_target != 200) return;
    if (!_dragging) {
      if (d.distance < 4) return;
      _dragging = true;
      _model.dragStart();
    }
    _model.dragTo(d.dx);
    _present();
    wake();
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final moved = (e.localPosition - _start).distance;
    if (_dragging) {
      _model.dragEnd(_tracker?.getVelocity().pixelsPerSecond.dx ?? 0);
    } else if (!cancelled && moved < 10) {
      if (_target == 100) {
        _model.tapSave();
      } else if (_target >= 0 && _target < 100) {
        _model.tapChip(_target);
      }
    }
    _dragging = false;
    _tracker = null;
    _present();
    wake();
  }

  void _adjust(int by) {
    final m = _model;
    m.touch();
    m.settleSpring((m.snapped(m.value) + by * widget.step).toDouble());
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final m = _model, c = widget.currency;
    final selected = m.selected,
        amount = m.amounts.isEmpty ? 0 : m.amounts[selected];
    final cats = widget.categories;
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
            for (var i = 0; i < cats.length; i++)
              Positioned.fromRect(
                rect: _restFrame(i),
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  label:
                      '${cats[i].name}, $c ${m.amounts.length > i ? m.amounts[i] : cats[i].amount}',
                  onTap: () {
                    m.tapChip(i);
                    _present();
                    wake();
                  },
                  child: const SizedBox.expand(),
                ),
              ),
            Positioned(
              left: 0,
              top: _K.scaleY,
              width: _K.width,
              height: 70,
              child: Semantics(
                label: cats.isEmpty ? '' : cats[selected].name,
                value: '$c $amount',
                increasedValue:
                    '$c ${math.min(widget.maximum, amount + widget.step)}',
                decreasedValue: '$c ${math.max(0, amount - widget.step)}',
                onIncrease: () => _adjust(1),
                onDecrease: () => _adjust(-1),
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fromRect(
              rect: _saveRect,
              child: Semantics(
                button: true,
                label: widget.saveLabel,
                onTap: () {
                  m.tapSave();
                  _present();
                  wake();
                },
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Chip [i]'s box once the row has come to rest, for its accessibility frame.
  Rect _restFrame(int i) {
    final m = _model;
    var left = _K.inset - m.selected * (_K.chip + _K.chipGap);
    for (var k = 0; k <= i; k++) {
      final open = k == m.selected;
      final w = open ? _K.pillW : _K.chip, h = open ? _K.pillH : _K.chip;
      if (k == i)
        return Rect.fromLTWH(
          left,
          _K.rowY - h / 2,
          w,
          h,
        ).intersect(Offset.zero & const Size(_K.width, 120));
      left += w + _K.chipGap;
    }
    return Rect.zero;
  }
}

const _ink = 0x2e2e3a, _violet = 0x3d35e0, _mint = 0x2eddc0;
const _rounded = '.AppleSystemUIFontRounded';

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _BudgetScrubScaleState state;
  final _fill = Paint(), _layer = Paint(), _blur = Paint();
  final _marks = Path();
  static final _panel = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _K.width, _K.height),
    const Radius.circular(_K.corner),
  );
  static final _card = RSuperellipse.fromRectAndCorners(
    const Rect.fromLTRB(0, _K.cardY, _K.width, _K.height),
    topLeft: const Radius.circular(_K.cardRadius),
    topRight: const Radius.circular(_K.cardRadius),
  );
  static final _scale = RSuperellipse.fromRectAndCorners(
    const Rect.fromLTRB(0, _K.scaleY, _K.width, _K.height),
    topLeft: const Radius.circular(_K.corner),
  );
  static final _icons = [
    BudgetScrubScaleIcon.forkKnife,
    BudgetScrubScaleIcon.cart,
    BudgetScrubScaleIcon.car,
    BudgetScrubScaleIcon.dumbbell,
    BudgetScrubScaleIcon.doc,
  ];
  final _digit = typeStyle(
    44,
    rgb(_ink),
    weight: FontWeight.w800,
    family: _rounded,
  ).copyWith(fontFamilyFallback: const ['CupertinoSystemDisplay']);
  final _currency = typeStyle(
    40,
    rgb(0xc9c9d1),
    weight: FontWeight.w300,
    family: _rounded,
  ).copyWith(fontFamilyFallback: const ['CupertinoSystemDisplay']);
  final _name = typeStyle(14, const Color(0xFFFFFFFF), weight: FontWeight.w300);
  final _amount = typeStyle(
    13,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w700,
    tabular: true,
  );
  final _title = typeStyle(
    15,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w700,
  );
  final _line = typeStyle(11, const Color(0xB3FFFFFF));
  final _save = typeStyle(14, rgb(_ink), weight: FontWeight.w700);

  void _faded(
    Canvas canvas,
    Rect bounds,
    double alpha,
    TextPainter p,
    Offset at,
  ) {
    if (alpha <= .004) return;
    if (alpha >= .996) {
      p.paint(canvas, at);
      return;
    }
    _layer.color = Color.fromRGBO(0, 0, 0, alpha);
    canvas.saveLayer(bounds, _layer);
    p.paint(canvas, at);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = state._model, w = state.widget, value = m.value;
    if (w.categories.isEmpty) return;
    canvas
      ..save()
      ..clipRSuperellipse(_panel);
    _fill.color = rgb(0xf7f7f8);
    canvas.drawRect(Offset.zero & size, _fill);

    _chips(canvas, m, value);
    _amountCard(canvas, m);
    _scalePanel(canvas, m, value);
    canvas.restore();
  }

  void _chips(Canvas canvas, BudgetScrubScaleModel m, double value) {
    final cats = state.widget.categories, now = m.now;
    for (var i = 0; i < cats.length; i++) {
      final c = cats[i], frame = state.chipFrame(i);
      if (frame.left > _K.width || frame.right < 0) continue;
      final e = clamp01(m.expand[i].value(now)),
          press = m.chipPress[i].value(now);
      final shape = RSuperellipse.fromRectAndRadius(
        frame,
        const Radius.circular(_K.chipRadius),
      );
      canvas
        ..save()
        ..translate(frame.center.dx, frame.center.dy)
        ..scale(1 - .05 * press)
        ..translate(-frame.center.dx, -frame.center.dy);
      if (e > .004) {
        _blur
          ..color = rgb(c.color, .4 * e)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
        canvas.drawRSuperellipse(shape.shift(const Offset(0, 8)), _blur);
      }
      canvas.clipRSuperellipse(shape);
      _fill.color = const Color(0xFFFFFFFF);
      canvas.drawRect(frame, _fill);
      if (e > .004) {
        _fill.color = rgb(c.color, e);
        canvas.drawRect(frame, _fill);
        _fill.color = Color.fromRGBO(0, 0, 0, .2 * e);
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            Rect.fromLTWH(
              frame.left + 10,
              frame.top + (frame.height - 44) / 2,
              44,
              44,
            ),
            const Radius.circular(12),
          ),
          _fill,
        );
      }
      final base = Color(0xFF000000 | c.color);
      _icons[c.icon % _icons.length].paint(
        canvas,
        Offset(frame.left + 6 * e + 26, frame.top + frame.height / 2),
        Color.lerp(base, const Color(0xFFFFFFFF), e)!,
      );
      final text = clamp01(e * 2 - 1);
      if (text > .004) {
        final amount = i == m.selected ? m.snapped(value) : m.amounts[i];
        final name = textPainter(c.name, _name);
        final sum = textPainter(
          '${state.widget.currency} ${budgetScrubGrouped(amount)}',
          _amount,
        );
        final top =
            frame.top + (frame.height - name.height - 2 - sum.height) / 2;
        final x = frame.left + 66;
        final bounds = Rect.fromLTWH(x, top, 84, name.height + 2 + sum.height);
        if (text < .996) {
          _layer.color = Color.fromRGBO(0, 0, 0, text);
          canvas.saveLayer(bounds, _layer);
        }
        name.paint(canvas, Offset(x, top));
        sum.paint(canvas, Offset(x, top + name.height + 2));
        if (text < .996) canvas.restore();
      }
      canvas.restore();
    }
  }

  void _amountCard(Canvas canvas, BudgetScrubScaleModel m) {
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawRSuperellipse(_card, _fill);
    final cur = textPainter(state.widget.currency, _currency);
    cur.paint(canvas, Offset(_K.inset + 2, _K.amountY - cur.height / 2));

    // Four wheels of digits, left-aligned: a wheel the amount does not reach takes no room.
    var x = _K.digitsX;
    const top = _K.amountY - _K.digitH / 2;
    for (var k = 3; k >= 0; k--) {
      final presence = m.presence[k];
      if (presence <= .01) continue;
      final rolled = m.wheels[k], digit = rolled.floor(), part = rolled - digit;
      // A wheel that is spinning smears: taller and fainter.
      final blur = math.min(1.0, m.wheelSpeed[k].abs() / _K.smearAt);
      final alpha = presence * (1 - .45 * blur), width = _K.digitW * presence;
      final clip = Rect.fromLTWH(x, top, width, _K.digitH);
      canvas
        ..save()
        ..clipRect(clip);
      if (alpha < .996) {
        _layer.color = Color.fromRGBO(0, 0, 0, alpha);
        canvas.saveLayer(clip, _layer);
      }
      canvas
        ..translate(x + width / 2, top + _K.digitH / 2)
        ..scale(1, 1 + .25 * blur);
      for (var j = 0; j < 2; j++) {
        final offset = j == 0 ? -part : 1 - part;
        if (offset.abs() >= 1) continue;
        final p = textPainter('${((digit + j) % 10 + 10) % 10}', _digit);
        p.paint(
          canvas,
          Offset(-p.width / 2, offset * _K.digitH - p.height / 2),
        );
      }
      if (alpha < .996) canvas.restore();
      canvas.restore();
      x += width;
    }

    // A small calculator on a lavender tile.
    const tx = _K.width - _K.inset - 34, ty = _K.amountY - 17;
    _fill.color = rgb(0xecebfb);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        const Rect.fromLTWH(tx, ty, 34, 34),
        const Radius.circular(10),
      ),
      _fill,
    );
    _fill.color = rgb(_violet);
    canvas.drawRRect(
      RRect.fromLTRBR(
        tx + 11,
        ty + 9.5,
        tx + 23,
        ty + 24.5,
        const Radius.circular(2.5),
      ),
      _fill,
    );
    _fill.color = rgb(0xecebfb);
    canvas.drawRect(const Rect.fromLTWH(tx + 13, ty + 11.5, 8, 3), _fill);
    for (var row = 0; row < 2; row++) {
      for (var column = 0; column < 2; column++) {
        canvas.drawRect(
          Rect.fromLTWH(
            tx + 13 + column * 5.2,
            ty + 16.3 + row * 3.6,
            2.8,
            2.2,
          ),
          _fill,
        );
      }
    }
  }

  void _scalePanel(Canvas canvas, BudgetScrubScaleModel m, double value) {
    final w = state.widget, now = m.now;
    _fill.color = rgb(_violet);
    canvas.drawRSuperellipse(_scale, _fill);

    // The marks in sight: dot, dot, short tick, dot, dot, tall tick. A fast ruler streaks.
    final unit = math.max(1, w.step).toDouble(), ppu = m.pointsPerUnit;
    final stretch = m.reduced
        ? 0.0
        : math.min(m.speed.abs() * _K.streak, _K.streakMax);
    final flat = stretch / _K.streakMax;
    final first = math.max(
      0,
      ((value - _K.indicatorX / ppu) / unit).floor() - 1,
    );
    final last = math.min(
      w.maximum ~/ unit,
      ((value + (_K.width - _K.indicatorX) / ppu) / unit).ceil() + 1,
    );
    _marks.reset();
    for (var j = first; j <= last; j++) {
      final x = _K.indicatorX + (j * unit - value) * ppu;
      final tall = j % 6 == 0 ? 12.0 : (j % 6 == 3 ? 6.0 : 2.6);
      final h = tall + (2.6 - tall) * flat,
          mw = (tall > 3 ? 2.0 : 2.6) + stretch;
      _marks.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - mw / 2, _K.rulerY - h / 2, mw, h),
          const Radius.circular(1.3),
        ),
      );
    }
    _fill.color = Color.fromRGBO(255, 255, 255, .6 * (1 - .35 * flat));
    canvas.drawPath(_marks, _fill);

    // The indicator, twitching as a mark passes.
    final tick = m.tick.value(now), ih = 34 * (1 + .1 * tick);
    final indicator = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: const Offset(_K.indicatorX, _K.rulerY),
        width: 6,
        height: ih,
      ),
      const Radius.circular(3),
    );
    _blur
      ..color = rgb(_mint, .55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawRRect(indicator, _blur);
    _fill.color = rgb(_mint);
    canvas.drawRRect(indicator, _fill);

    // The verdicts: the title rolls, the lines cross-fade.
    for (var i = 0; i < w.verdicts.length && i < m.verdictShown.length; i++) {
      final shown = m.verdictShown[i].value(now);
      if (shown <= .004) continue;
      final v = w.verdicts[i];
      final title = textPainter(v.title, _title);
      final ty =
          _K.verdictY +
          m.verdictSide[i] * _K.verdictShift * (1 - shown) +
          (20 - title.height) / 2;
      const x = _K.inset + 4;
      _faded(
        canvas,
        Rect.fromLTWH(x, ty - 2, 200, title.height + 4),
        shown,
        title,
        Offset(x, ty),
      );
      var ly = _K.verdictY + 28;
      for (final line in v.lines) {
        final p = textPainter(line, _line, maxLines: 1, width: 200);
        _faded(
          canvas,
          Rect.fromLTWH(x, ly, 200, p.height),
          shown,
          p,
          Offset(x, ly),
        );
        ly += p.height + 3;
      }
    }

    // Save.
    final press = m.savePress.value(now), r = state.widget.saveLabel;
    final box = _BudgetScrubScaleState._saveRect;
    canvas
      ..save()
      ..translate(box.center.dx, box.center.dy)
      ..scale(1 - .06 * press)
      ..translate(-box.center.dx, -box.center.dy);
    final shape = RSuperellipse.fromRectAndRadius(
      box,
      const Radius.circular(20),
    );
    _blur
      ..color = const Color.fromRGBO(0, 0, 0, .14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawRSuperellipse(shape.shift(const Offset(0, 6)), _blur);
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawRSuperellipse(shape, _fill);
    final label = textPainter(r, _save);
    label.paint(canvas, box.center - Offset(label.width / 2, label.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Painter old) => false;
}
