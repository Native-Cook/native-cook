import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'data.dart';
import 'motion.dart';

typedef _M = DccMotion;

/// Harbor, a stay-booking form: a date chip grows into an inline month grid in place, pushing the form
/// below down. Day cells rise in a diagonal stagger, the stay is one continuous rounded range through the
/// weeks, the chip's text rolls to the dates and the grid folds back into the chip. Tap a day, then
/// another (or drag from one to the other) for a stay; blocked nights stop a drag; swipe sideways or use
/// the arrows for other months; Done folds the grid and the clear button empties the chip. The total in
/// the bar rolls in with the nights.
///
/// [autoPlay] opens the chip, picks Dec 9 – Dec 21, folds and clears it in a 10 s loop, with a ghost
/// finger showing the touches. A finger takes over at once; 2 s after the last touch the calendar folds
/// and the loop starts again. Reduce Motion: no loop, changes land in short fades.
class DateChipCalendar extends StatefulWidget {
  const DateChipCalendar({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onReserve,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the stay's first and last day (days since 1970-01-01 UTC).
  final void Function(int start, int end)? onReserve;

  static const double loop = DccMotion.loop;

  @override
  State<DateChipCalendar> createState() => DateChipCalendarState();
}

class DateChipCalendarState extends State<DateChipCalendar>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = DccModel();
  final frame = DccFrame();
  final _art = _DccArt();
  final _repaint = ValueNotifier(0);
  final knob = DccAnim(0);

  double _time = 0;
  final _pointers = <int>{};
  int? _pointer;
  int _target = 0;
  Offset _start = Offset.zero, _lastPos = Offset.zero;
  double _lastStamp = 0, _vx = 0;
  bool _panning = false;

  bool get _playing => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  void didUpdateWidget(DateChipCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) model.reset(_time);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    model
      ..reducedMotion = reduced
      ..reset(_time);
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_playing ||
          model.held > 0 ||
          !model.resting(_time) ||
          !knob.done(_time));

  @override
  void onTick(double now, double dt) {
    _time = now;
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      model.pose(preview % _M.loop, frame);
    } else {
      model.frame(_time, _playing, frame);
    }
    _repaint.value++;
  }

  // MARK: touch (every touch takes over, as the Swift touch spy on the window does)

  static const _chip = 1,
      _done = 2,
      _clear = 3,
      _prev = 4,
      _next = 5,
      _grid = 6;
  static const _minus = 7, _plus = 8, _toggle = 9, _reserve = 10;

  int _hit(Offset p) {
    final g = model.geometry, f = frame;
    final x = p.dx - _M.side, y = p.dy - g.chipTop, w = g.cardWidth;
    if (x >= 0 && x <= w) {
      if (y >= 0 && y <= _M.chipHeight) {
        if (model.isOpen && x > w - 12 - _art.doneWidth - 8) return _done;
        if (model.hasRange && !model.isOpen && (x - (w - 27)).abs() < 25)
          return _clear;
        return _chip;
      }
      if (model.isOpen && y > _M.chipHeight && y < _M.openHeight) {
        final gy = y - _M.chipHeight;
        for (var i = 0; i < 2; i++) {
          final cx = w - _M.gridPad - 68 + 16 + i * 36;
          if ((Offset(x, gy) - Offset(cx, 20)).distance < 22)
            return i == 0 ? _prev : _next;
        }
        return _grid;
      }
    }
    final below =
        g.chipTop +
        _M.chipHeight +
        _M.gap +
        f.open * (_M.openHeight - _M.chipHeight);
    final right = _M.side + w - 16;
    if ((p.dy - (below + _M.option / 2)).abs() < 22) {
      if ((p.dx - (right - 84)).abs() < 22) return _minus;
      if ((p.dx - (right - 16)).abs() < 22) return _plus;
    }
    if ((p.dy - (below + _M.option + _M.gap + _M.option / 2)).abs() < 22 &&
        (p.dx - (right - 25.5)).abs() < 34) {
      return _toggle;
    }
    final barCenter = g.height - g.barHeight + _M.bar / 2;
    if ((p.dy - barCenter).abs() < 28 &&
        p.dx > g.width - 20 - _art.reserveWidth - 4 &&
        p.dx < g.width - 16) {
      return _reserve;
    }
    return 0;
  }

  Offset _gridLocal(Offset p) =>
      Offset(p.dx - _M.side, p.dy - model.geometry.chipTop - _M.chipHeight);

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _pointers.add(e.pointer);
    model.touch(_pointers.length, _time);
    if (_pointer == null) {
      _pointer = e.pointer;
      _start = _lastPos = e.localPosition;
      _lastStamp = e.timeStamp.inMicroseconds / 1e6;
      _vx = 0;
      _panning = false;
      _target = _hit(e.localPosition);
    }
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final stamp = e.timeStamp.inMicroseconds / 1e6;
    final dt = stamp - _lastStamp;
    if (dt > 0) _vx = (e.localPosition.dx - _lastPos.dx) / dt;
    _lastStamp = stamp;
    _lastPos = e.localPosition;
    if (_target != _grid) return;
    final d = e.localPosition - _start;
    if (!_panning) {
      if (d.distance < 8) return;
      _panning = true;
      final s = _gridLocal(_start);
      model.panBegan(s.dx, s.dy, d.dx, d.dy, _time);
    }
    final l = _gridLocal(e.localPosition);
    model.panMoved(l.dx, l.dy, d.dx, _time);
    _present();
    wake();
  }

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (e.pointer == _pointer) {
      _pointer = null;
      if (e is PointerUpEvent) _release(e.localPosition);
    }
    model.touch(_pointers.length, _time);
    _present();
    wake();
  }

  void _release(Offset p) {
    final target = _target;
    _target = 0;
    if (target == _grid) {
      if (_panning) {
        model.panEnded(_vx, _time);
      } else {
        final l = _gridLocal(p);
        model.tap(l.dx, l.dy, _time);
      }
      _panning = false;
      return;
    }
    if (target == 0 || (p - _start).distance > 30 || _hit(p) != target) return;
    switch (target) {
      case _chip:
        model.isOpen ? model.fold(_time) : model.openCalendar(_time);
      case _done:
        model.fold(_time);
      case _clear:
        model.clear(_time);
      case _prev:
        if (model.page > 0) model.changePage(model.page - 1, _time);
      case _next:
        if (model.page < model.months.length - 1)
          model.changePage(model.page + 1, _time);
      case _minus:
        model.stepGuests(-1, _time);
      case _plus:
        model.stepGuests(1, _time);
      case _toggle:
        model.toggleBreakfast(_time);
        HapticFeedback.lightImpact();
        reducedMotion
            ? knob.set(model.breakfast ? 1 : 0)
            : knob.timing(model.breakfast ? 1 : 0, .25, _time);
      case _reserve:
        if (model.rangeStart >= 0)
          widget.onReserve?.call(model.rangeStart, model.rangeEnd);
    }
  }

  /// The accessibility action: opens or folds the calendar.
  void toggleCalendar() {
    if (widget.previewTime != null) return;
    model.isOpen ? model.fold(_time) : model.openCalendar(_time);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        model.geometry
          ..width = box.maxWidth
          ..height = box.maxHeight
          ..top = padding.top
          ..bottomInset = padding.bottom;
        return Semantics(
          button: true,
          label: model.hasRange ? 'Dates, ${model.label}' : 'Dates, Add dates',
          value: model.isOpen ? 'expanded' : 'collapsed',
          hint: 'Book your stay at Saltline Cottage, Port Ellis.',
          onTap: toggleCalendar,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: SizedBox.expand(
              child: CustomPaint(painter: _Painter(this, _repaint)),
            ),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);
  final DateChipCalendarState state;

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    if (s.widget.previewTime != null)
      s.model.pose(s.widget.previewTime! % _M.loop, s.frame);
    s._art.drawScene(
      canvas,
      s.model,
      s.frame,
      s.knob.value(s._time),
      s._playing || s.widget.previewTime != null,
    );
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}

TextStyle _st(
  double size,
  int hex,
  FontWeight weight, {
  double alpha = 1,
  bool tabular = false,
}) => typeStyle(size, rgb(hex, alpha), weight: weight, tabular: tabular);

const _w4 = FontWeight.w400,
    _w5 = FontWeight.w500,
    _w6 = FontWeight.w600,
    _w7 = FontWeight.w700;

/// The screen, drawn as the Swift view lays it out.
class _DccArt {
  static final harbor = _st(15, _M.tide, _w7), title = _st(28, _M.ink, _w7);
  static final artName = _st(17, 0xFFF9EE, _w7),
      artMeta = _st(13, 0xFFF9EE, _w5, alpha: .86);
  static final caption = _st(13, _M.mute, _w5),
      placeholder = _st(17, _M.mute, _w6);
  static final label = _st(17, _M.ink, _w6, tabular: true),
      done = _st(15, _M.card, _w6);
  static final month = _st(17, _M.ink, _w7), weekday = _st(12, _M.mute, _w6);
  static final day = _st(16, _M.ink, _w5, tabular: true);
  static final dayFaint = _st(
    16,
    _M.ink,
    _w5,
    alpha: _M.faintAlpha,
    tabular: true,
  );
  static final capNumber = _st(16, _M.card, _w7, tabular: true);
  static final optionTitle = _st(16, _M.ink, _w6), meta = _st(13, _M.mute, _w4);
  static final guests = _st(16, _M.ink, _w6, tabular: true);
  static final factValue = _st(18, _M.ink, _w7, tabular: true),
      factLabel = _st(12, _M.mute, _w4);
  static final total = _st(13, _M.mute, _w5), select = _st(17, _M.mute, _w6);
  static final totalValue = _st(17, _M.ink, _w7, tabular: true),
      reserve = _st(17, 0xF7FBFA, _w6);

  static final _numbers = List.generate(32, (i) => i == 0 ? '' : '$i');
  static final _picture = _harbour();

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _shadow = Paint();
  final _path = Path();
  final _range = DccRange();
  static final _blur = <double, MaskFilter>{};
  ui.Shader? _rim;
  double _rimTop = double.nan;

  double get doneWidth => textPainter('Done', done).width + 28;
  double get reserveWidth => textPainter('Reserve', reserve).width + 56;

  Paint _ink(int hex, [double alpha = 1]) => _fill
    ..shader = null
    ..color = rgb(hex, alpha);

  /// A soft drop shadow under [shape] (SwiftUI `shadow(radius:y:)`).
  void _shade(Canvas c, RRect shape, double r, double y, Color color) {
    _shadow
      ..color = color
      ..maskFilter = _blur[r] ??= MaskFilter.blur(BlurStyle.normal, r * .5);
    c.drawRRect(shape.shift(Offset(0, y)), _shadow);
  }

  /// Text centred vertically in the box from [top] of height [h], its [anchor] at [x].
  static void _text(
    Canvas c,
    String s,
    TextStyle style,
    double x,
    double top,
    double h, {
    double anchor = 0,
  }) {
    final p = textPainter(s, style);
    p.paint(c, Offset(x - p.width * anchor, top + (h - p.height) / 2));
  }

  static double _h(TextStyle style) => textPainter('Ag', style).height;

  void drawScene(Canvas c, DccModel m, DccFrame f, double knob, bool playing) {
    final g = m.geometry;
    final size = Size(g.width, g.height);
    c
      ..drawRect(Offset.zero & size, _ink(_M.paper))
      ..save()
      ..clipRect(Offset.zero & size);
    final hh = _h(harbor);
    _text(c, 'Harbor', harbor, _M.side + 4, g.top + 8, hh);
    _text(c, 'Book your stay', title, _M.side + 4, g.top + 8 + hh + 1, 34);
    _drawArt(c, g);
    _drawBelow(c, m, f, knob);
    _drawChip(c, m, f);
    _drawBar(c, m, f);
    if (f.auto && playing && f.ghostOpacity > 0) {
      final a = f.ghostOpacity * .9;
      final r = _M.ghost / 2 * (1 - .16 * f.ghostPress);
      final center = Offset(f.ghostX, f.ghostY);
      c.drawCircle(
        center,
        r,
        _fill..color = Color.fromRGBO(90, 110, 116, .34 * a),
      );
      _stroke
        ..color = Color.fromRGBO(255, 255, 255, .72 * a)
        ..strokeWidth = 1 * (1 - .16 * f.ghostPress);
      c.drawCircle(center, r - .5, _stroke);
    }
    c.restore();
  }

  static ui.Picture _harbour() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final p = Paint();
    p.shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(0, 132),
      [rgb(0x23566A), rgb(0xE0A77E), rgb(0xF4D7A8)],
      const [0, .55, 1],
    );
    c.drawRect(const Rect.fromLTWH(0, 0, 360, 132), p);
    p.shader = null;
    c.drawCircle(const Offset(176, 70), 20, p..color = rgb(0xFBE9C6, .92));
    final hills = Path()
      ..moveTo(0, 82)
      ..cubicTo(40, 66, 86, 70, 130, 80)
      ..cubicTo(170, 88, 196, 76, 232, 78)
      ..lineTo(232, 92)
      ..lineTo(0, 92)
      ..close();
    c.drawPath(hills, p..color = rgb(0x2C5A63, .75));
    p.shader = ui.Gradient.linear(
      const Offset(0, 86),
      const Offset(0, 132),
      [rgb(0x3E7E86), rgb(0x1F5766), rgb(0x143F4C)],
      const [0, .5, 1],
    );
    c.drawRect(const Rect.fromLTWH(0, 86, 360, 46), p);
    p.shader = null;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = rgb(0xF8DDB1, .5);
    c
      ..drawLine(const Offset(136, 96), const Offset(216, 96), line)
      ..drawLine(const Offset(150, 106), const Offset(202, 106), line)
      ..drawLine(const Offset(164, 116), const Offset(192, 116), line);
    final house = Path()
      ..moveTo(58, 92)
      ..lineTo(58, 70)
      ..lineTo(76, 58)
      ..lineTo(94, 70)
      ..lineTo(94, 92)
      ..close();
    c.drawPath(house, p..color = rgb(0xF2EADB));
    final roof = Path()
      ..moveTo(54, 72)
      ..lineTo(76, 55)
      ..lineTo(98, 72);
    c.drawPath(
      roof,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(0x7C4A38),
    );
    c.drawRRect(
      RRect.fromLTRBR(71, 78, 81, 92, const Radius.circular(1.5)),
      p..color = rgb(0x34565F),
    );
    final hull = Path()
      ..moveTo(108, 98)
      ..lineTo(144, 98)
      ..lineTo(138, 106)
      ..lineTo(114, 106)
      ..close();
    c.drawPath(hull, p..color = rgb(0xF2EADB));
    final sail = Path()
      ..moveTo(126, 98)
      ..lineTo(126, 76)
      ..lineTo(140, 94)
      ..close();
    c.drawPath(sail, p..color = rgb(0xFBF3E4));
    return recorder.endRecording();
  }

  void _drawArt(Canvas c, DccGeometry g) {
    final w = g.cardWidth, h = g.artHeight;
    final box = RRect.fromLTRBR(
      _M.side,
      g.top + _M.header,
      _M.side + w,
      g.top + _M.header + h,
      const Radius.circular(20),
    );
    c
      ..save()
      ..clipRRect(box)
      ..drawRRect(box, _ink(0x23566A))
      ..translate(_M.side, g.top + _M.header);
    final s = math.max(w / 360, h / 132);
    c
      ..save()
      ..translate(0, (h - 132 * s) / 2)
      ..scale(s)
      ..drawPicture(_picture)
      ..restore();
    final hm = _h(artMeta), hn = _h(artName);
    _text(
      c,
      'Port Ellis · \$${DccStay.rate} a night',
      artMeta,
      14,
      h - 10 - hm,
      hm,
    );
    _text(c, 'Saltline Cottage', artName, 14, h - 10 - hm - hn, hn);
    c.restore();
  }

  void _card(Canvas c, RRect shape) {
    _shade(c, shape, 7, 6, const Color.fromRGBO(16, 40, 48, .05));
    _shade(c, shape, 1, 1, const Color.fromRGBO(16, 40, 48, .07));
    c.drawRRect(shape, _ink(_M.card));
  }

  void _drawBelow(Canvas c, DccModel m, DccFrame f, double knob) {
    final g = m.geometry, w = g.cardWidth;
    var y =
        g.chipTop +
        _M.chipHeight +
        _M.gap +
        f.open * (_M.openHeight - _M.chipHeight);
    if (y > g.height) return;
    final right = _M.side + w - 16;
    final ht = _h(optionTitle), hm = _h(meta);
    for (var i = 0; i < 2; i++) {
      _card(
        c,
        RRect.fromLTRBR(
          _M.side,
          y,
          _M.side + w,
          y + _M.option,
          const Radius.circular(18),
        ),
      );
      final top = y + (_M.option - ht - hm) / 2;
      _text(
        c,
        i == 0 ? 'Guests' : 'Breakfast',
        optionTitle,
        _M.side + 16,
        top,
        ht,
      );
      _text(
        c,
        i == 0 ? 'Sleeps up to 4' : '\$${DccStay.breakfast} a night',
        meta,
        _M.side + 16,
        top + ht,
        hm,
      );
      final cy = y + _M.option / 2;
      if (i == 0) {
        for (var k = 0; k < 2; k++) {
          final cx = k == 0 ? right - 84 : right - 16, plus = k == 1;
          c.drawCircle(Offset(cx, cy), 16, _ink(_M.pageFill));
          final ink = _ink(_M.ink);
          c.drawRRect(
            RRect.fromLTRBR(
              cx - 6,
              cy - 1,
              cx + 6,
              cy + 1,
              const Radius.circular(1),
            ),
            ink,
          );
          if (plus)
            c.drawRRect(
              RRect.fromLTRBR(
                cx - 1,
                cy - 6,
                cx + 1,
                cy + 6,
                const Radius.circular(1),
              ),
              ink,
            );
        }
        _text(
          c,
          _numbers[m.guests],
          guests,
          right - 50,
          y,
          _M.option,
          anchor: .5,
        );
      } else {
        final x0 = right - 51;
        final track = RRect.fromLTRBR(
          x0,
          cy - 15.5,
          right,
          cy + 15.5,
          const Radius.circular(15.5),
        );
        c.drawRRect(
          track,
          _fill
            ..color = Color.lerp(
              const Color(0x29787880),
              const Color(0xFF34C759),
              knob,
            )!,
        );
        final kx = x0 + 15.5 + 20 * knob;
        _shadow
          ..color = const Color.fromRGBO(0, 0, 0, .15)
          ..maskFilter = _blur[4.0] ??= MaskFilter.blur(BlurStyle.normal, 2);
        c
          ..drawCircle(Offset(kx, cy + 3), 13.5, _shadow)
          ..drawCircle(Offset(kx, cy), 13.5, _ink(0xFFFFFF));
      }
      y += _M.option + _M.gap;
    }
    final fw = (w - 16) / 3;
    final hv = _h(factValue), hl = _h(factLabel);
    for (var i = 0; i < 3; i++) {
      final x = _M.side + i * (fw + 8);
      c.drawRRect(
        RRect.fromLTRBR(x, y, x + fw, y + _M.facts, const Radius.circular(16)),
        _ink(_M.pageFill),
      );
      final top = y + (_M.facts - hv - 1 - hl) / 2;
      _text(
        c,
        DccStay.factValue[i],
        factValue,
        x + fw / 2,
        top,
        hv,
        anchor: .5,
      );
      _text(
        c,
        DccStay.factLabel[i],
        factLabel,
        x + fw / 2,
        top + hv + 1,
        hl,
        anchor: .5,
      );
    }
    y += _M.facts + _M.gap;
    _text(
      c,
      'Free cancellation until 7 days before check-in.',
      meta,
      _M.side + 4,
      y,
      _M.note,
    );
  }

  /// Two lines in a clipped box of one line's height, rolled up by [roll].
  void _roll(
    Canvas c,
    double x,
    double top,
    String a,
    TextStyle sa,
    String b,
    TextStyle sb,
    double roll,
  ) {
    final r = _M.clamp01(roll) * _M.line;
    c
      ..save()
      ..clipRect(Rect.fromLTWH(x - 2, top, 400, _M.line));
    if (r < _M.line) _text(c, a, sa, x, top - r, _M.line);
    if (r > 0) _text(c, b, sb, x, top + _M.line - r, _M.line);
    c.restore();
  }

  void _drawChip(Canvas c, DccModel m, DccFrame f) {
    final g = m.geometry, w = g.cardWidth;
    final o = f.open;
    final height = math.max(0.0, _M.mix(o, _M.chipHeight, _M.openHeight));
    final radius = _M.mix(_M.clamp01(o), _M.radiusClosed, _M.radiusOpen);
    final top = g.chipTop;
    final shape = RRect.fromLTRBR(0, 0, w, height, Radius.circular(radius));
    final scale = 1 - .015 * f.press;
    c
      ..save()
      ..translate(_M.side + w / 2, top + height / 2)
      ..scale(scale)
      ..translate(-w / 2, -height / 2);
    _shade(c, shape, 13, 10, const Color.fromRGBO(16, 40, 48, .10));
    _shade(c, shape, 1, 1, const Color.fromRGBO(16, 40, 48, .10));
    c.drawRRect(shape, _ink(_M.card));
    if (_rimTop != 0) {
      _rimTop = 0;
      _rim = ui.Gradient.linear(Offset.zero, const Offset(0, 3), [
        const Color(0xE6FFFFFF),
        const Color(0x00FFFFFF),
      ]);
    }
    _stroke
      ..shader = _rim
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    c.drawRRect(shape.deflate(.5), _stroke);
    _stroke.shader = null;
    c
      ..save()
      ..clipRRect(shape);

    // The chip row: icon, caption and the rolling value.
    c.drawRRect(
      RRect.fromLTRBR(16, 16, 52, 52, const Radius.circular(11)),
      _ink(_M.tideSoft),
    );
    c
      ..save()
      ..clipRRect(RRect.fromLTRBR(16, 16, 52, 52, const Radius.circular(11)))
      ..drawRect(const Rect.fromLTWH(16, 16, 36, 10), _ink(_M.tide))
      ..restore()
      ..drawRRect(
        RRect.fromLTRBR(30, 32, 38, 40, const Radius.circular(2.5)),
        _ink(_M.tide),
      );
    final hc = _h(caption);
    final textTop = (_M.chipHeight - hc - _M.line) / 2;
    _text(c, 'Dates', caption, 64, textTop, hc);
    c
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, w - 88, _M.chipHeight));
    _roll(
      c,
      64,
      textTop + hc,
      'Add dates',
      placeholder,
      m.label,
      label,
      f.roll,
    );
    c.restore();

    // The trailing control: chevron while empty, clear once there are dates, Done while open.
    final closed = 1 - _M.clamp01(o * 2.5);
    final chevron = closed * (1 - f.hasValue);
    if (chevron > .01) {
      _path
        ..reset()
        ..moveTo(-4.5 + 8, -4.5)
        ..lineTo(-4.5 + 8, -4.5 + 8)
        ..lineTo(-4.5, -4.5 + 8);
      _stroke
        ..color = rgb(_M.mute, chevron)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter;
      c
        ..save()
        ..translate(w - 12 - 8 - 4.5, _M.chipHeight / 2 - 2)
        ..rotate(math.pi / 4)
        ..drawPath(_path, _stroke)
        ..restore();
    }
    final clear = closed * f.hasValue;
    if (clear > .01) {
      final cx = w - 27, cy = _M.chipHeight / 2;
      c.drawCircle(Offset(cx, cy), 15, _ink(_M.chipFill, clear));
      final ink = _ink(_M.ink, clear);
      for (final a in const [math.pi / 4, -math.pi / 4]) {
        c
          ..save()
          ..translate(cx, cy)
          ..rotate(a)
          ..drawRRect(
            RRect.fromLTRBR(-6, -.9, 6, .9, const Radius.circular(.9)),
            ink,
          )
          ..restore();
      }
    }
    final doneA = _M.clamp01((o - .4) * 2.5);
    if (doneA > .01) {
      final dw = doneWidth, ds = .92 + .08 * _M.clamp01(o);
      final right = w - 12, cy = _M.chipHeight / 2;
      paintGroup(
        c,
        Rect.fromLTRB(right - dw - 2, cy - 18, right + 2, cy + 18),
        doneA,
        () {
          c
            ..save()
            ..translate(right, cy)
            ..scale(ds)
            ..drawRRect(
              RRect.fromLTRBR(-dw, -16, 0, 16, const Radius.circular(16)),
              _ink(_M.tide),
            );
          _text(c, 'Done', done, -dw / 2, -16, 32, anchor: .5);
          c.restore();
        },
      );
    }

    // The grid under the chip.
    final ga = _M.clamp01(f.reveal * 5);
    if (ga > 0 && height > _M.chipHeight) {
      c
        ..save()
        ..translate(0, _M.chipHeight);
      paintGroup(
        c,
        Rect.fromLTWH(0, 0, w, _M.openHeight - _M.chipHeight),
        ga,
        () => _drawGrid(c, m, f, w),
      );
      c.restore();
    }
    c
      ..restore()
      ..restore();
  }

  void _drawGrid(Canvas c, DccModel m, DccFrame f, double w) {
    final pageWidth = w - _M.gridPad * 2, cell = pageWidth / 7;
    c
      ..save()
      ..clipRect(
        Rect.fromLTWH(_M.gridPad, 0, pageWidth, _M.openHeight - _M.chipHeight),
      );
    for (var index = m.page - 1; index <= m.page + 1; index++) {
      if (index < 0 || index >= m.months.length) continue;
      final x = _M.gridPad + (index - f.page) * pageWidth;
      if (x <= _M.gridPad - pageWidth || x >= _M.gridPad + pageWidth) continue;
      c
        ..save()
        ..translate(x, 0);
      _drawPage(c, m.months[index], f, cell);
      c.restore();
    }
    c.restore();
    for (var i = 0; i < 2; i++) {
      final enabled = i == 0 ? m.page > 0 : m.page < m.months.length - 1;
      final a = enabled ? 1.0 : .4;
      final cx = w - _M.gridPad - 68 + 16 + i * 36;
      c.drawCircle(Offset(cx, 20), 16, _ink(_M.chipFill, a));
      _path
        ..reset()
        ..moveTo(-4, -4)
        ..lineTo(3, -4)
        ..lineTo(3, 3);
      _stroke
        ..color = rgb(_M.ink, a)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter;
      c
        ..save()
        ..translate(cx + (i == 0 ? 1.5 : -1.5), 20)
        ..rotate((i == 0 ? 225 : 45) * math.pi / 180)
        ..drawPath(_path, _stroke)
        ..restore();
    }
  }

  void _drawPage(Canvas c, DccMonth month, DccFrame f, double cell) {
    _text(c, month.title, _DccArt.month, 4, 0, _M.titleRow);
    for (var i = 0; i < 7; i++) {
      _text(
        c,
        DccMonth.weekdays[i],
        weekday,
        (i + .5) * cell,
        _M.titleRow,
        _M.weekRow,
        anchor: .5,
      );
    }
    c
      ..save()
      ..translate(0, _M.gridTop);
    _range.build(_path, f.start, f.head, month, cell, _M.dayRow, _M.bandInset);
    c.drawPath(_path, _ink(_M.tideSoft));
    for (var d = 0; d < month.days; d++) {
      final place = d + month.offset;
      final col = place % 7, row = place ~/ 7;
      final u = _M.seg(f.reveal, (col + row) / 11 * _M.cellSpread, _M.cellSpan);
      if (u <= .004) continue;
      final value = month.first + d;
      final blocked = DccStay.blocked.contains(value);
      final faint = blocked || value < DccStay.today;
      final x = col * cell, y = row * _M.dayRow + (1 - u) * _M.cellRise;
      void draw() {
        final p = textPainter(_numbers[d + 1], faint ? dayFaint : day);
        final tx = x + (cell - p.width) / 2,
            ty = y + (_M.dayRow - p.height) / 2;
        p.paint(c, Offset(tx, ty));
        if (blocked) {
          _stroke
            ..color = rgb(_M.ink, _M.faintAlpha)
            ..strokeWidth = 1
            ..strokeCap = StrokeCap.butt;
          c.drawLine(
            Offset(tx, y + _M.dayRow / 2),
            Offset(tx + p.width, y + _M.dayRow / 2),
            _stroke,
          );
        }
      }

      if (u >= 1) {
        draw();
      } else {
        paintGroup(c, Rect.fromLTWH(x, y, cell, _M.dayRow), u, draw);
      }
    }
    final first = month.first.toDouble();
    if (f.start >= first && f.start <= month.last)
      _cap(c, f.start, month, f.capStart, cell);
    if (f.start >= 0 &&
        f.head >= first &&
        f.head < month.last + 1 &&
        (f.head - f.start).abs() > .5) {
      _cap(c, f.head, month, f.capEnd, cell);
    }
    c.restore();
  }

  /// A cap's place in the grid; a head between two weeks stays on the last column, then jumps to the next row.
  void _cap(
    Canvas c,
    double dayValue,
    DccMonth month,
    double amount,
    double cell,
  ) {
    final a = _M.clamp01(amount * 2);
    if (a <= 0) return;
    final index = dayValue - month.first + month.offset;
    var row = (index / 7).floorToDouble();
    var col = index - row * 7;
    if (col > 6.5) {
      row += 1;
      col = 0;
    } else if (col > 6) {
      col = 6;
    }
    final number = dayValue.round() - month.first + 1;
    final cx = col * cell + cell / 2, cy = row * _M.dayRow + _M.dayRow / 2;
    final s = .7 + .3 * amount;
    paintGroup(c, Rect.fromCircle(center: Offset(cx, cy), radius: 30), a, () {
      c
        ..save()
        ..translate(cx, cy)
        ..scale(s);
      const r = RRect.fromLTRBXY(-18, -18, 18, 18, 18, 18);
      _shade(c, r, 5, 4, const Color.fromRGBO(16, 60, 70, .22));
      _shade(c, r, 1, 1, const Color.fromRGBO(16, 60, 70, .30));
      c.drawCircle(Offset.zero, 18, _ink(_M.tide));
      if (number > 0 && number < 32)
        _text(c, _numbers[number], capNumber, 0, -18, 36, anchor: .5);
      c.restore();
    });
  }

  void _drawBar(Canvas c, DccModel m, DccFrame f) {
    final g = m.geometry;
    final top = g.height - g.barHeight;
    final rect = Rect.fromLTWH(0, top, g.width, g.barHeight);
    _shadow
      ..color = const Color.fromRGBO(16, 40, 48, .06)
      ..maskFilter = _blur[9.0] ??= MaskFilter.blur(BlurStyle.normal, 4.5);
    c
      ..drawRect(rect.shift(const Offset(0, -6)), _shadow)
      ..drawRect(rect, _ink(_M.card))
      ..drawRect(
        Rect.fromLTWH(0, top, g.width, 1 / 3),
        _ink(_M.ink, _M.hairlineAlpha),
      );
    final ht = _h(total);
    final textTop = top + (_M.bar - ht - _M.line) / 2;
    const x = _M.side + 4;
    _text(c, 'Total', total, x, textTop, ht);
    final rw = reserveWidth;
    c
      ..save()
      ..clipRect(Rect.fromLTRB(0, top, g.width - 20 - rw - 12, top + _M.bar));
    _roll(
      c,
      x,
      textTop + ht,
      'Select dates',
      select,
      DccStay.totalLabel(m.shownNights, m.breakfast),
      totalValue,
      f.roll,
    );
    c.restore();
    final cy = top + _M.bar / 2;
    final right = g.width - 20;
    paintGroup(
      c,
      Rect.fromLTRB(right - rw, cy - 24, right, cy + 24),
      .42 + .58 * f.hasValue,
      () {
        c.drawRRect(
          RRect.fromLTRBR(
            right - rw,
            cy - 24,
            right,
            cy + 24,
            const Radius.circular(24),
          ),
          _ink(_M.tide),
        );
        _text(c, 'Reserve', reserve, right - rw / 2, cy - 24, 48, anchor: .5);
      },
    );
  }
}
