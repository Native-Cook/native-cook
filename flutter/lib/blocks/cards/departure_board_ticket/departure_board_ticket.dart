import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DepartureBoardTicketMotion;

class DepartureBoardTicketField {
  const DepartureBoardTicketField(this.label, this.value);
  final String label, value;
}

class DepartureBoardTicketAirport {
  const DepartureBoardTicketAirport(this.code, this.name, this.city);

  /// Drawn in board dots; letters A to Z.
  final String code;
  final String name, city;
}

/// A tall boarding pass: a black top that runs into a drifting aurora, two airport codes drawn in
/// square dots like a departure board, and a pale stub under a perforated line. The codes and the
/// five fields flap through other glyphs before they land, on appear and on a tap; dragging the
/// stub down tears it off along the perforation, and letting go snaps it back. With [autoPlay] the
/// board flaps, the stub is torn off and let go on a 7 s loop.
class DepartureBoardTicket extends StatefulWidget {
  const DepartureBoardTicket({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onPress,
    this.onTear,
    this.fields = const [
      DepartureBoardTicketField('GATE', '42'),
      DepartureBoardTicketField('SEAT', '11A'),
      DepartureBoardTicketField('BOARDING', '22:10'),
      DepartureBoardTicketField('DEPARTURE', '22:55'),
      DepartureBoardTicketField('DATE', '4 Sep 26'),
    ],
    this.origin = const DepartureBoardTicketAirport(
      'HKG',
      'Hong Kong International Airport',
      'HONG KONG',
    ),
    this.destination = const DepartureBoardTicketAirport(
      'LHR',
      'London Heathrow Airport',
      'LONDON, UNITED KINGDOM',
    ),
    this.airline = 'NORTHWIND AIR',
    this.flight = 'NW 29',
    this.cabin = 'ECONOMY',
    this.date = '4 Sep 2026',
  });

  static const loop = _M.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  /// Called when the ticket is tapped, and when a drag tears the stub off.
  final VoidCallback? onPress, onTear;
  final List<DepartureBoardTicketField> fields;
  final DepartureBoardTicketAirport origin, destination;
  final String airline, flight, cabin, date;

  @override
  State<DepartureBoardTicket> createState() => _DepartureBoardTicketState();
}

/// What one frame shows.
class _View {
  double sinceFlap = 100, turn = 0, drop = 0, angle = 0;
  bool reduced = false;

  int get step => reduced ? _M.flapSteps : (sinceFlap / _M.flapStep).floor();
  double get grid => reduced ? 0 : _M.gridGlow(sinceFlap);
}

class _DepartureBoardTicketState extends State<DepartureBoardTicket>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _view = _View();

  /// The aurora's clock (once round per loop) and the loop's.
  double _aurora = 0, _clock = 0;

  /// The finger owns the stub (or the loop is off): the native simulation runs per frame.
  bool _live = false;
  double _hold = 0, _sinceFlap = 100;
  double _pull = 0, _drop = 0, _dropSpeed = 0, _angle = 0, _spin = 0;
  bool _detached = false;

  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _onStub = false, _dragging = false;
  Offset _origin = Offset.zero;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || _pointer != null);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  void _sync() {
    _clock = 0;
    _hold = 0;
    _live = !widget.autoPlay;
    // Without the loop the board flaps once as the ticket appears.
    if (!widget.autoPlay) _sinceFlap = -_M.appearFlapAt;
    _present();
  }

  @override
  void onReducedMotion(bool reduced) => _sync();

  @override
  void didUpdateWidget(DepartureBoardTicket oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _sync();
    _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final step = math.min(dt, _M.maxStep);
    _aurora = (_aurora + dt) % _M.loop;
    if (_pointer != null && _dragging) {
      _hold = _M.userHold;
    } else if (_hold > 0) {
      _hold -= step;
      // Time is up: the loop starts again from rest.
      if (_hold <= 0 && _auto) {
        _clock = 0;
        _live = false;
      }
    } else if (_auto && !_live) {
      _clock += dt;
      if (_clock >= _M.loop) _clock -= _M.loop;
    }
    if (_live) {
      _sinceFlap += dt;
      final (dropTarget, angleTarget) = _M.targets(_pull, _detached);
      if (reducedMotion) {
        _drop = dropTarget;
        _angle = angleTarget;
      } else {
        _dropSpeed +=
            (_M.stiffness * (dropTarget - _drop) - _M.damping * _dropSpeed) *
            step;
        _drop += _dropSpeed * step;
        _spin +=
            (_M.stiffness * (angleTarget - _angle) - _M.damping * _spin) * step;
        _angle += _spin * step;
      }
    }
    _present();
  }

  void _present() {
    final v = _view, preview = widget.previewTime;
    v.reduced = reducedMotion;
    if (preview != null) {
      final t = preview % _M.loop;
      v
        ..sinceFlap = _M.sinceFlap(t)
        ..turn = t / _M.loop * 2 * math.pi
        ..drop = _M.stubAt(0, t)
        ..angle = _M.stubAt(2, t);
    } else if (!_live && _auto) {
      v
        ..sinceFlap = _M.sinceFlap(_clock)
        ..turn = _aurora / _M.loop * 2 * math.pi
        ..drop = _M.stubAt(0, _clock)
        ..angle = _M.stubAt(2, _clock);
    } else {
      if (reducedMotion) {
        final (d, a) = _M.targets(_pull, _detached);
        _drop = d;
        _angle = a;
      }
      v
        ..sinceFlap = _sinceFlap
        ..turn = reducedMotion ? 0 : _aurora / _M.loop * 2 * math.pi
        ..drop = _drop
        ..angle = _angle;
    }
    _frame.value++;
  }

  /// A touch takes the stub out of the loop's hands, from where the loop had it.
  void _takeOver() {
    if (!_live) {
      _live = true;
      _sinceFlap = _M.sinceFlap(_clock);
      _drop = _M.stubAt(0, _clock);
      _dropSpeed = _M.stubAt(1, _clock);
      _angle = _M.stubAt(2, _clock);
      _spin = _M.stubAt(3, _clock);
    }
    _hold = _M.userHold;
    if (!_dragging) {
      _pull = 0;
      _detached = false;
    }
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition - _origin;
    if (p.dx < 0 || p.dx > _M.width || p.dy < 0) return;
    final stubTop = _M.tearY + _view.drop;
    if (p.dy >= stubTop && p.dy <= _M.height + _view.drop) {
      _onStub = true;
    } else if (p.dy < _M.tearY) {
      _onStub = false;
    } else {
      return;
    }
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _dragging = false;
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || !_onStub) return;
    final delta = e.localPosition - _downAt;
    if (!_dragging) {
      if (delta.distance < 4) return;
      _takeOver();
      _dragging = true;
    }
    _hold = _M.userHold;
    _pull = math.max(0, delta.dy);
    if (!_detached && _pull >= _M.tearAt) {
      _detached = true;
      HapticFeedback.mediumImpact();
      widget.onTear?.call();
    }
    _present();
    wake();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_dragging) {
      if (_detached) HapticFeedback.lightImpact();
      _dragging = false;
      _pull = 0;
      _detached = false;
    } else if (!_onStub &&
        e is PointerUpEvent &&
        (e.localPosition - _downAt).distance < 10) {
      _tap();
    }
    _present();
    wake();
  }

  void _tap() {
    _takeOver();
    _sinceFlap = 0;
    HapticFeedback.lightImpact();
    widget.onPress?.call();
  }

  String get _summary {
    final w = widget,
        details = w.fields.map((f) => '${f.label} ${f.value}').join(', ');
    return '${w.airline} ${w.flight}, ${w.origin.name} to ${w.destination.name}, ${w.cabin}, ${w.date}. $details';
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: rgb(0xf3f3f5),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest,
              padding = MediaQuery.paddingOf(context);
          _origin = Offset(
            (size.width - _M.width) / 2,
            padding.top +
                (size.height - padding.top - padding.bottom - _M.height) / 2,
          );
          return Semantics(
            container: true,
            label: _summary,
            button: true,
            onTap: () {
              if (widget.previewTime != null) return;
              _tap();
              _present();
              wake();
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: _Painter(_frame, _view, _Art.of(widget), _origin),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }
}

/// The ticket's art for one configuration: pieces, gradients and buffers, built once.
class _Art {
  _Art(this.w);
  final DepartureBoardTicket w;

  static _Art? _last;
  static _Art of(DepartureBoardTicket w) {
    final last = _last;
    if (last != null && _same(last.w, w)) return last;
    return _last = _Art(w);
  }

  static bool _same(DepartureBoardTicket a, DepartureBoardTicket b) =>
      a.fields == b.fields &&
      a.origin == b.origin &&
      a.destination == b.destination &&
      a.airline == b.airline &&
      a.flight == b.flight &&
      a.cabin == b.cabin &&
      a.date == b.date;

  /// The outline cut in two along the perforation.
  static final (Path, Path) pieces = () {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, _M.width, _M.height),
          const Radius.circular(_M.radius),
        ),
      );
    final holes = Path();
    void punch(double x, double r) =>
        holes.addOval(Rect.fromCircle(center: Offset(x, _M.tearY), radius: r));
    punch(0, _M.notch);
    punch(_M.width, _M.notch);
    const pitch = (_M.width - _M.holeInset * 2) / (_M.holes - 1);
    for (var n = 0; n < _M.holes; n++) {
      punch(_M.holeInset + pitch * n, _M.hole);
    }
    final upper = Path()
      ..addRect(const Rect.fromLTWH(0, 0, _M.width, _M.tearY));
    final lower = Path()
      ..addRect(
        const Rect.fromLTWH(0, _M.tearY, _M.width, _M.height - _M.tearY),
      );
    return (
      Path.combine(
        PathOperation.difference,
        Path.combine(PathOperation.intersect, outline, upper),
        holes,
      ),
      Path.combine(
        PathOperation.difference,
        Path.combine(PathOperation.intersect, outline, lower),
        holes,
      ),
    );
  }();

  // Three lights that circle slowly, once per loop: (colour, x, y, radius, drift x, drift y, phase).
  static const blobs = [
    (0x5a35c8, 300.0, 392.0, 150.0, 14.0, -12.0, 2.2),
    (0x1b2fd0, 170.0, 424.0, 176.0, -20.0, 10.0, 1.0),
    (0x19c8f0, 14.0, 462.0, 150.0, 16.0, 9.0, 0.0),
  ];

  /// Radial gradients centred on the origin; the canvas moves to each blob's centre.
  static final blobShaders = [
    for (final b in blobs)
      ui.Gradient.radial(
        Offset.zero,
        b.$4,
        [rgb(b.$1), rgb(b.$1, .5), rgb(b.$1, 0)],
        const [0, .5, 1],
      ),
  ];

  static final pale = rgb(0xb9d6ff);
  static final wash = ui.Gradient.linear(
    const Offset(0, _M.paleFrom),
    const Offset(0, _M.tearY),
    [pale.withValues(alpha: 0), pale.withValues(alpha: .3), pale],
    const [0, .5, 1],
  );
  static final stubFill = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _M.height - _M.tearY),
    [pale, rgb(0xa9c8f7)],
  );
  static final stubGlow = ui.Gradient.radial(
    const Offset(0, _M.height - _M.tearY),
    110,
    [rgb(0x4a5cc4, .5), rgb(0x4a5cc4, 0)],
  );
  static final arrow = Path()
    ..moveTo(7, 27.25)
    ..lineTo(19, 27.25)
    ..moveTo(15.5, 24)
    ..lineTo(19, 27.25)
    ..lineTo(15.5, 30.5);

  /// Dot centres of the big board (lit and unlit), refilled each frame.
  final lit = Float32List(2 * 6 * 35), dark = Float32List(2 * 6 * 35);
  late final codes = [
    w.origin.code.toUpperCase().codeUnits,
    w.destination.code.toUpperCase().codeUnits,
  ];

  /// The stub's small codes as dot centres, and the code width.
  late final (Float32List, double, double) small = () {
    final points = <double>[];
    double code(List<int> letters, double x) {
      var left = x;
      for (final c in letters) {
        final rows = _M.glyphRows(c);
        for (var row = 0; row < 7; row++) {
          for (var column = 0; column < 5; column++) {
            if (rows[row] & (16 >> column) != 0) {
              points
                ..add(left + _M.smallCell * column + _M.smallDot / 2)
                ..add(22 + _M.smallCell * row + _M.smallDot / 2);
            }
          }
        }
        left += _M.smallCell * 5 + 2.6;
      }
      return left - 2.6;
    }

    final end = code(codes[0], _M.stubPad);
    code(codes[1], end + 26);
    return (Float32List.fromList(points), end, 0.0);
  }();

  late final barRects = () {
    final bars = <Rect>[];
    var x = _M.width - _M.stubPad - _M.barcodeWidth;
    final unit = _M.barcodeWidth / _M.barcode.reduce((a, b) => a + b);
    for (var n = 0; n < _M.barcode.length; n++) {
      if (n.isEven) bars.add(Rect.fromLTWH(x, 22, _M.barcode[n] * unit, 40));
      x += _M.barcode[n] * unit;
    }
    return bars;
  }();

  /// Column widths of the field row.
  late final columns = () {
    final weights = [
      for (final f in w.fields) 4.0 + math.max(f.label.length, f.value.length),
    ];
    final unit =
        (_M.width - _M.fieldInset * 2) /
        math.max(1, weights.reduce((a, b) => a + b));
    return [for (final x in weights) x * unit];
  }();

  /// Field values while flapping, by field and step (a flap repeats the same strings).
  final _flapped = <int, String>{};
  String fieldText(int field, int step) {
    final local = step - (field + 1) * _M.flapStagger;
    if (local < 0 || local >= _M.fieldFlaps) return w.fields[field].value;
    return _flapped[field * 64 + local] ??= _M.flapText(
      w.fields[field].value,
      field,
      step,
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.frame, this.view, this.art, this.origin)
    : super(repaint: frame);
  final ValueNotifier<int> frame;
  final _View view;
  final _Art art;
  final Offset origin;

  static final _paint = Paint();
  static final _dots = Paint()
    ..strokeCap = StrokeCap.square
    ..isAntiAlias = true;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.1;
  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);

  static final _white = rgb(0xFFFFFF);
  static final _styles = [
    typeStyle(
      6.5,
      rgb(0xFFFFFF, .9),
      weight: FontWeight.w600,
      kerning: .9,
    ), // field label
    typeStyle(
      12.5,
      rgb(0xFFFFFF),
      weight: FontWeight.w700,
      tabular: true,
    ), // field value
    typeStyle(11.5, rgb(0xFFFFFF), weight: FontWeight.w600), // airport
    typeStyle(
      7.5,
      rgb(0xFFFFFF, .45),
      weight: FontWeight.w500,
      kerning: 1.2,
    ), // city
    typeStyle(
      9.5,
      rgb(0xFFFFFF, .78),
      weight: FontWeight.w600,
      kerning: 2.2,
    ), // airline
    typeStyle(12.5, rgb(0xFFFFFF), weight: FontWeight.w700), // flight
    typeStyle(
      7.5,
      rgb(0xFFFFFF),
      weight: FontWeight.w700,
      kerning: 1.2,
    ), // cabin pill
    typeStyle(12, rgb(0x6c85b0), weight: FontWeight.w700), // stub date
    typeStyle(
      6.5,
      rgb(0x6c85b0),
      weight: FontWeight.w600,
      kerning: 1.6,
    ), // stub cabin
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final (body, stub) = _Art.pieces;
    final lift = (view.drop / _M.drop).clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);

    // Soft shadows of both pieces.
    _shadow.color = Color.fromRGBO(24, 32, 72, .2);
    canvas.save();
    canvas.translate(0, 14);
    canvas.drawPath(body, _shadow);
    canvas.restore();
    _shadow.color = Color.fromRGBO(24, 32, 72, .2 + .14 * lift);
    canvas.save();
    _pose(canvas);
    canvas.translate(0, 14 + 8 * lift - _M.tearY);
    canvas.drawPath(stub, _shadow);
    canvas.restore();

    _top(canvas, body);

    canvas.save();
    _pose(canvas);
    _stub(canvas, stub);
    canvas.restore();
    canvas.restore();
  }

  void _pose(Canvas canvas) {
    canvas.translate(0, _M.tearY + view.drop);
    canvas.rotate(view.angle * math.pi / 180);
  }

  void _top(Canvas canvas, Path body) {
    final w = art.w;
    canvas.save();
    canvas.clipPath(body);
    _paint.color = const Color(0xFF000000);
    canvas.drawRect(const Rect.fromLTWH(0, 0, _M.width, _M.tearY), _paint);
    for (var i = 0; i < _Art.blobs.length; i++) {
      final b = _Art.blobs[i];
      _paint.shader = _Art.blobShaders[i];
      canvas.save();
      canvas.translate(
        b.$2 + b.$5 * math.sin(view.turn + b.$7),
        b.$3 + b.$6 * math.cos(view.turn + b.$7),
      );
      canvas.drawCircle(Offset.zero, b.$4, _paint);
      canvas.restore();
    }
    _paint.shader = _Art.wash;
    canvas.drawRect(
      const Rect.fromLTWH(0, _M.paleFrom, _M.width, _M.tearY - _M.paleFrom),
      _paint,
    );
    _paint.shader = null;
    _codes(canvas);
    canvas.restore();

    // The field row.
    var x = _M.fieldInset;
    final step = view.step;
    for (var i = 0; i < w.fields.length; i++) {
      final width = art.columns[i];
      final label = textPainter(w.fields[i].label, _styles[0]);
      final value = textPainter(art.fieldText(i, step), _styles[1]);
      final top = 14 + (34 - label.height - 5 - value.height) / 2;
      label.paint(canvas, Offset(x + (width - label.width) / 2, top));
      value.paint(
        canvas,
        Offset(x + (width - value.width) / 2, top + label.height + 5),
      );
      if (i > 0) {
        _paint.color = rgb(0xFFFFFF, .28);
        canvas.drawRect(Rect.fromLTWH(x, 14 + 4, 1, 26), _paint);
      }
      x += width;
    }

    _airport(canvas, w.origin, _M.originTop);
    _airport(canvas, w.destination, _M.destinationTop);

    final airline = textPainter(w.airline, _styles[4]);
    airline.paint(canvas, const Offset(_M.pad, 427));
    textPainter(
      w.flight,
      _styles[5],
    ).paint(canvas, Offset(_M.pad, 427 + airline.height + 5));

    final cabin = textPainter(w.cabin, _styles[6]);
    final pill = Rect.fromLTWH(
      _M.width - _M.pad - cabin.width - 20,
      427,
      cabin.width + 20,
      20,
    );
    _paint.color = rgb(0xFFFFFF, .24);
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(5)),
      _paint,
    );
    cabin.paint(canvas, Offset(pill.left + 10, 427 + (20 - cabin.height) / 2));
  }

  void _airport(
    Canvas canvas,
    DepartureBoardTicketAirport airport,
    double top,
  ) {
    final y = top + _M.cell * 7 + 24;
    final name = textPainter(airport.name, _styles[2], maxLines: 1);
    final city = textPainter(airport.city, _styles[3], maxLines: 1);
    name.paint(canvas, Offset((_M.width - name.width) / 2, y));
    city.paint(
      canvas,
      Offset((_M.width - city.width) / 2, y + name.height + 7),
    );
  }

  void _codes(Canvas canvas) {
    final step = view.step;
    var nLit = 0, nDark = 0;
    final lit = art.lit, dark = art.dark;
    var position = 0;
    for (var c = 0; c < 2; c++) {
      final letters = art.codes[c];
      final top = c == 0 ? _M.originTop : _M.destinationTop;
      const pitch = _M.cell * 5 + _M.letterGap;
      final left = (_M.width - (pitch * letters.length - _M.letterGap)) / 2;
      for (var n = 0; n < letters.length; n++, position++) {
        final rows = _M.flapGlyph(letters[n], position, step);
        for (var row = 0; row < 7; row++) {
          for (var column = 0; column < 5; column++) {
            final x = left + pitch * n + _M.cell * column + _M.cell / 2,
                y = top + _M.cell * row + _M.cell / 2;
            if (rows[row] & (16 >> column) != 0) {
              if (nLit + 2 > lit.length) continue;
              lit[nLit++] = x;
              lit[nLit++] = y;
            } else {
              if (nDark + 2 > dark.length) continue;
              dark[nDark++] = x;
              dark[nDark++] = y;
            }
          }
        }
      }
    }
    _dots.strokeWidth = _M.dot;
    final grid = view.grid;
    if (grid > 0 && nDark > 0) {
      _dots.color = rgb(0xFFFFFF, .1 * grid);
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.sublistView(dark, 0, nDark),
        _dots,
      );
    }
    if (nLit > 0) {
      _dots.color = _white;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.sublistView(lit, 0, nLit),
        _dots,
      );
    }
  }

  void _stub(Canvas canvas, Path stub) {
    const h = _M.height - _M.tearY;
    canvas.save();
    canvas.translate(0, -_M.tearY);
    canvas.clipPath(stub);
    canvas.translate(0, _M.tearY);
    _paint
      ..color = const Color(0xFF000000)
      ..shader = _Art.stubFill;
    canvas.drawRect(const Rect.fromLTWH(0, 0, _M.width, h), _paint);
    _paint.shader = _Art.stubGlow;
    canvas.drawCircle(const Offset(0, h), 110, _paint);
    _paint.shader = null;

    final ink = rgb(0x1f2f5c);
    final (points, end, _) = art.small;
    _dots
      ..strokeWidth = _M.smallDot
      ..color = ink;
    canvas.drawRawPoints(ui.PointMode.points, points, _dots);
    _stroke.color = ink;
    canvas.save();
    canvas.translate(end, 0);
    canvas.drawPath(_Art.arrow, _stroke);
    canvas.restore();
    _paint.color = ink;
    for (final bar in art.barRects) {
      canvas.drawRect(bar, _paint);
    }
    final date = textPainter(art.w.date, _styles[7]);
    date.paint(canvas, const Offset(_M.stubPad, 43));
    textPainter(
      art.w.cabin,
      _styles[8],
    ).paint(canvas, Offset(_M.stubPad, 43 + date.height + 8));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.art != art || old.origin != origin;
}
