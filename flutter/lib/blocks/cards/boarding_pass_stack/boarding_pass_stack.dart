import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = BpsMetrics;

/// One boarding pass's colours and fields.
class BoardingPass {
  const BoardingPass({
    required this.color,
    required this.deep,
    required this.fromCity,
    required this.fromCode,
    required this.toCity,
    required this.toCode,
    required this.arrival,
    required this.localTime,
    required this.flight,
    required this.date,
    required this.boarding,
    required this.cabin,
    required this.gate,
    required this.seat,
    required this.status,
    required this.sequence,
    required this.bags,
  });

  /// The pass's colour at its top and at its bottom.
  final int color, deep;
  final String fromCity, fromCode, toCity, toCode, arrival, localTime;
  final String flight,
      date,
      boarding,
      cabin,
      gate,
      seat,
      status,
      sequence,
      bags;

  static const samples = [
    BoardingPass(
      color: 0xF0BD2E,
      deep: 0xDBA616,
      fromCity: 'Berlin',
      fromCode: 'BER',
      toCity: 'Lisbon',
      toCode: 'LIS',
      arrival: '19:30',
      localTime: '18:30',
      flight: 'TN582',
      date: '03 OCT',
      boarding: '17:35',
      cabin: 'First',
      gate: 'Z52',
      seat: '2A',
      status: 'Gold',
      sequence: '042',
      bags: '2 × 32 kg',
    ),
    BoardingPass(
      color: 0xF58468,
      deep: 0xE5674A,
      fromCity: 'Oslo',
      fromCode: 'OSL',
      toCity: 'Tokyo',
      toCode: 'HND',
      arrival: '08:05',
      localTime: '16:05',
      flight: 'TN204',
      date: '11 NOV',
      boarding: '12:10',
      cabin: 'Business',
      gate: 'C14',
      seat: '7K',
      status: 'Gold',
      sequence: '118',
      bags: '2 × 23 kg',
    ),
    BoardingPass(
      color: 0x86DCBB,
      deep: 0x62C79F,
      fromCity: 'Madrid',
      fromCode: 'MAD',
      toCity: 'Reykjavik',
      toCode: 'KEF',
      arrival: '23:45',
      localTime: '21:45',
      flight: 'TN931',
      date: '24 JAN',
      boarding: '20:15',
      cabin: 'Economy',
      gate: 'A7',
      seat: '23F',
      status: 'Gold',
      sequence: '207',
      bags: '1 × 23 kg',
    ),
  ];
}

/// A wallet of boarding passes on a dark 340 × 600 panel, under a header with the destination of
/// the pass in front. A tap on a pass behind, or a swipe up, shuffles the stack: the front pass
/// ducks down, the next one is pulled up out of the stack, tips towards the viewer and drops in
/// front, and the old one tucks in at the back. The header rolls to the new city and times.
class BoardingPassStack extends StatefulWidget {
  const BoardingPassStack({
    super.key,
    this.passes = BoardingPass.samples,
    this.autoPlay = true,
    this.previewTime,
    this.airline = 'Tern Airways',
    this.passenger = 'Lena Hartwell',
    this.onChange,
    this.onRide,
  });

  static const loop = BpsMetrics.loop;

  /// The passes, front first. At least three.
  final List<BoardingPass> passes;

  /// Brings the next pass to the front every 2.4 seconds, as if a finger pulled it.
  final bool autoPlay;

  /// Freezes the loop at this many seconds.
  final double? previewTime;
  final String airline, passenger;

  /// Called with the index of the pass that is now in front.
  final ValueChanged<int>? onChange;
  final VoidCallback? onRide;

  @override
  State<BoardingPassStack> createState() => BoardingPassStackState();
}

class BoardingPassStackState extends State<BoardingPassStack>
    with SingleTickerProviderStateMixin, EngineClock {
  final deck = BpsDeck();
  final _repaint = ValueNotifier(0);
  int _front = 0;

  int? _pointer;
  Offset _down = Offset.zero;

  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The stack's position: shuffles so far, the fraction of the running one.
  double get pos {
    final t = widget.previewTime;
    if (t != null && !reducedMotion) {
      return bpsScript(t % _M.loop, widget.passes.length);
    }
    return deck.pos;
  }

  int get front => bpsWrap(pos.round(), widget.passes.length);

  @override
  bool get moving => !_previewing && deck.moving;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      deck.sync(_auto);
      wake();
    });
  }

  @override
  void onTick(double now, double dt) {
    deck.advance(
      dt,
      widget.passes.length,
      reducedMotion ? _M.shuffleReduced : _M.shuffle,
    );
    final f = front;
    if (f != _front) {
      _front = f;
      widget.onChange?.call(f);
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    deck.sync(_auto);
    _repaint.value++;
  }

  @override
  void didUpdateWidget(BoardingPassStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) deck.sync(_auto);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  /// A touch takes over from the loop, which starts again from rest a little later.
  void pull(int count) {
    if (_previewing) return;
    deck
      ..hold = _M.userHold
      ..requests += count;
    HapticFeedback.lightImpact();
    wake();
  }

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _down = event.localPosition;
  }

  void _pointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final move = event.localPosition - _down;
    if (_down.dy < _M.stackY)
      return; // the stack's touch area starts under the header
    if (move.dy < -_M.swipe && move.dy.abs() > move.dx.abs()) {
      pull(1);
    } else if (move.dx.abs() < _M.tapSlop && move.dy.abs() < _M.tapSlop) {
      // A tap: the strips of the two passes behind lie above the front pass.
      final y = _down.dy - _M.stackY;
      if (y < _M.frontY - _M.stackY &&
          (deck.pos - deck.pos.roundToDouble()).abs() < .001) {
        pull(y < _M.frontY + _M.slotB.top - _M.stackY ? 2 : 1);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pass = widget.passes[front];
    return SizedBox(
      width: _M.width,
      height: _M.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              label:
                  '${pass.toCity}. Boarding pass ${pass.fromCity} to ${pass.toCity}, flight ${pass.flight}, '
                  '${pass.date}, boarding ${pass.boarding}, gate ${pass.gate}, seat ${pass.seat}',
              hint: 'Swipe up or tap a pass behind to see the next pass',
              customSemanticsActions: {
                const CustomSemanticsAction(label: 'Next pass'): () => pull(1),
              },
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _pointerDown,
                onPointerUp: _pointerUp,
                onPointerCancel: (e) {
                  if (e.pointer == _pointer) _pointer = null;
                },
                child: CustomPaint(painter: _Painter(this)),
              ),
            ),
          ),
          Positioned(
            left: 20 + _M.column,
            top: _M.rowY,
            width: _M.column,
            height: _M.rowHeight,
            child: Semantics(
              button: true,
              label: 'Book a ride',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onRide,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: drawing

final _fill = Paint();
final _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _shadow = Paint()
  ..color = const Color(0x4D000000)
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
final _matrix = Matrix4.identity(), _step = Matrix4.identity();

final _background = ui.Gradient.linear(
  Offset.zero,
  const Offset(0, _M.height),
  [rgb(0x161D30), rgb(0x0A0E18)],
);
final _glowShaders = <int, Shader>{};
final _passShaders = <int, Shader>{};
final _panel = RRect.fromRectAndRadius(
  const Rect.fromLTWH(0, 0, _M.width, _M.height),
  const Radius.circular(_M.radius),
);

/// The outline of a pass: a rounded rectangle with a half-round notch at each end of the tear.
final _passShape = () {
  const w = _M.passWidth, h = _M.passHeight, r = _M.passRadius;
  const n = _M.notch, tear = _M.tear;
  return Path()
    ..moveTo(r, 0)
    ..lineTo(w - r, 0)
    ..arcToPoint(const Offset(w, r), radius: const Radius.circular(r))
    ..lineTo(w, tear - n)
    ..arcToPoint(
      const Offset(w, tear + n),
      radius: const Radius.circular(n),
      clockwise: false,
    )
    ..lineTo(w, h - r)
    ..arcToPoint(const Offset(w - r, h), radius: const Radius.circular(r))
    ..lineTo(r, h)
    ..arcToPoint(const Offset(0, h - r), radius: const Radius.circular(r))
    ..lineTo(0, tear + n)
    ..arcToPoint(
      const Offset(0, tear - n),
      radius: const Radius.circular(n),
      clockwise: false,
    )
    ..lineTo(0, r)
    ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
    ..close();
}();

/// The airline's mark: a tern's wing in a ring, in a 20 × 20 box.
final _mark = Path()
  ..addOval(const Rect.fromLTWH(1.5, 1.5, 17, 17))
  ..moveTo(5, 12.6)
  ..lineTo(8.8, 8.4)
  ..lineTo(10.8, 11)
  ..lineTo(15, 6.6);

/// A plane seen from above, flying to the right, in a 24 × 24 box.
final _plane = () {
  const outline = [
    (22.0, 12.0),
    (20.6, 12.75),
    (15.0, 12.9),
    (10.2, 20.5),
    (8.2, 20.5),
    (10.6, 12.9),
    (5.6, 12.85),
    (4.2, 16.2),
    (2.8, 16.2),
    (3.4, 12.0),
    (2.8, 7.8),
    (4.2, 7.8),
    (5.6, 11.15),
    (10.6, 11.1),
    (8.2, 3.5),
    (10.2, 3.5),
    (15.0, 11.1),
    (20.6, 11.25),
  ];
  final p = Path()..moveTo(outline[0].$1, outline[0].$2);
  for (final (x, y) in outline.skip(1)) {
    p.lineTo(x, y);
  }
  return p..close();
}();

/// The perforation between the two notches: dots of 1 every 6 points.
final _perforation = () {
  final p = Path();
  for (var x = _M.notch + 6; x <= _M.passWidth - _M.notch - 6; x += 6) {
    p
      ..moveTo(x, _M.tear)
      ..lineTo(x + 1, _M.tear);
  }
  return p;
}();

/// A drawn stand-in for the pass's code: 21 × 21 squares with the three corner marks.
final _codes = <Path>[
  for (var seed = 0; seed < 8; seed++)
    () {
      const unit = 58 / 21;
      final p = Path();
      for (var y = 0; y < 21; y++) {
        for (var x = 0; x < 21; x++) {
          if (_codeSquare(x, y, seed)) {
            p.addRect(Rect.fromLTWH(x * unit, y * unit, unit, unit));
          }
        }
      }
      return p;
    }(),
];

bool _codeSquare(int x, int y, int seed) {
  for (final (cx, cy) in const [(0, 0), (14, 0), (0, 14)]) {
    final lx = x - cx, ly = y - cy;
    if (lx >= -1 && lx <= 7 && ly >= -1 && ly <= 7) {
      if (lx < 0 || lx > 6 || ly < 0 || ly > 6) return false;
      return lx == 0 ||
          lx == 6 ||
          ly == 0 ||
          ly == 6 ||
          (lx >= 2 && lx <= 4 && ly >= 2 && ly <= 4);
    }
  }
  return (x * 73 + y * 151 + x * y * 17 + (seed + 1) * 31) % 97 % 2 == 0;
}

TextStyle _type(
  double size,
  int color, {
  double alpha = 1,
  FontWeight? weight,
  double kerning = 0,
  bool tabular = false,
}) => typeStyle(
  size,
  rgb(color, alpha),
  weight: weight,
  kerning: kerning,
  tabular: tabular,
);

/// [painter] centred vertically in a box of [height] from [top]; [anchor] 0 left, 1 right.
void _boxed(
  Canvas c,
  TextPainter painter,
  double x,
  double top,
  double height, [
  double anchor = 0,
]) {
  painter.paint(
    c,
    Offset(x - anchor * painter.width, top + (height - painter.height) / 2),
  );
}

/// Swift's `field`: a small label over its value; returns its width. [anchor] 1 aligns right.
double _field(
  Canvas c,
  String label,
  String value,
  double x,
  double y, {
  double size = 13,
  double anchor = 0,
}) {
  final l = textPainter(
    label,
    _type(7.5, _M.ink, alpha: .55, weight: FontWeight.bold, kerning: .3),
  );
  final v = textPainter(value, _type(size, _M.ink, tabular: true));
  final w = math.max(l.width, v.width);
  final left = x - anchor * w;
  _boxed(c, l, left + anchor * (w - l.width), y, 10);
  _boxed(c, v, left + anchor * (w - v.width), y + 11, size + 4);
  return w;
}

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._repaint);
  final BoardingPassStackState state;
  final _poses = List.generate(8, (_) => BpsPose());
  final _order = List.filled(8, 0);

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    final passes = s.widget.passes;
    final count = passes.length;
    final pos = s.pos;
    final reduced = s.reducedMotion;

    canvas
      ..save()
      ..clipRRect(_panel);
    _fill.color = const Color(0xFF000000);
    _fill.shader = _background;
    canvas.drawRect(_panel.outerRect, _fill);
    _fill.shader = null;
    _glow(canvas, 0x4A6FE0, .2, 60, 30);
    for (var i = 0; i < count; i++) {
      final a = .2 * math.max(0, 1 - bpsCentered(i, pos, count).abs());
      if (a > .001) _glow(canvas, passes[i].color, a, 290, 120);
    }
    _header(canvas, passes, pos, count, reduced);

    // Passes, back to front.
    for (var i = 0; i < count; i++) {
      bpsPose(bpsRelative(i, pos, count), count, reduced, _poses[i]);
      _order[i] = i;
    }
    for (var i = 1; i < count; i++) {
      final k = _order[i];
      var j = i - 1;
      while (j >= 0 && _poses[_order[j]].z > _poses[k].z) {
        _order[j + 1] = _order[j];
        j--;
      }
      _order[j + 1] = k;
    }
    for (var o = 0; o < count; o++) {
      final i = _order[o];
      final pose = _poses[i];
      if (pose.alpha <= .001) continue;
      _pass(canvas, passes[i], i, pose);
    }
    canvas.restore();
  }

  void _glow(Canvas c, int color, double alpha, double x, double y) {
    final shader = _glowShaders[color] ??= ui.Gradient.radial(
      Offset.zero,
      _M.glowRadius,
      [rgb(color), rgb(color, 0)],
    );
    _fill
      ..shader = shader
      ..color = Color.fromRGBO(0, 0, 0, alpha);
    c
      ..save()
      ..translate(x, y)
      ..drawCircle(Offset.zero, _M.glowRadius, _fill)
      ..restore();
    _fill
      ..shader = null
      ..color = const Color(0xFF000000);
  }

  void _roller(
    Canvas c,
    Rect box,
    double at,
    int count,
    bool reduced,
    TextPainter Function(int) content,
  ) {
    c
      ..save()
      ..clipRect(box);
    for (var i = 0; i < count; i++) {
      final place = bpsCentered(i, at, count);
      final alpha = reduced
          ? math.max(0.0, 1 - place.abs())
          : bpsRollFade(place);
      if (alpha <= .001) continue;
      final p = content(i);
      final dy = reduced ? 0.0 : place * box.height;
      paintGroup(c, box, alpha, () {
        p.paint(
          c,
          Offset(
            box.center.dx - p.width / 2,
            box.center.dy - p.height / 2 + dy,
          ),
        );
      });
    }
    c.restore();
  }

  void _header(
    Canvas c,
    List<BoardingPass> passes,
    double pos,
    int count,
    bool reduced,
  ) {
    final cityAt = bpsHeaderPosition(pos, .3, .75);
    final timesAt = bpsHeaderPosition(pos, .55, .98);
    final city = _type(42, 0xFFFFFF, weight: FontWeight.w100);
    _roller(
      c,
      const Rect.fromLTWH(20, 26, _M.width - 40, _M.cityBox),
      cityAt,
      count,
      reduced,
      (i) => textPainter(passes[i].toCity, city),
    );
    _boxed(
      c,
      textPainter(
        'DESTINATION',
        _type(10, 0xFFFFFF, alpha: .45, weight: FontWeight.w600, kerning: 1.5),
      ),
      _M.width / 2 + .75,
      82,
      14,
      .5,
    );
    final time = _type(22, 0xFFFFFF, weight: FontWeight.w100, tabular: true);
    final label = _type(10, 0xFFFFFF, alpha: .5);
    for (var side = 0; side < 2; side++) {
      final x = 20 + side * _M.column * 2;
      _roller(
        c,
        Rect.fromLTWH(x, _M.rowY, _M.column, _M.timeBox),
        timesAt,
        count,
        reduced,
        (i) => textPainter(
          side == 0 ? passes[i].arrival : passes[i].localTime,
          time,
        ),
      );
      _boxed(
        c,
        textPainter(side == 0 ? 'Arrival time' : 'Local time', label),
        x + _M.column / 2,
        _M.rowY + _M.timeBox + 2,
        13,
        .5,
      );
    }
    _boxed(
      c,
      textPainter('Book a ride', _type(15, 0xFFFFFF, weight: FontWeight.w300)),
      20 + _M.column * 1.5,
      _M.rowY,
      _M.rowHeight,
      .5,
    );
    _stroke
      ..color = rgb(0xFFFFFF, .22)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.butt;
    for (final x in const [20 + _M.column, 20 + _M.column * 2]) {
      for (var y = _M.rowY + 3; y < _M.rowY + _M.rowHeight - 3; y += 6) {
        c.drawLine(
          Offset(x, y),
          Offset(x, math.min(y + 3, _M.rowY + _M.rowHeight - 3)),
          _stroke,
        );
      }
    }
    _stroke.strokeCap = StrokeCap.round;
  }

  /// One SwiftUI `scaleEffect` + `rotation3DEffect` (lens −1/900 about the pass's centre,
  /// flattened) + `offset`, into [_matrix].
  void _place(BpsPose pose) {
    const cx = _M.passWidth / 2, cy = _M.passHeight / 2;
    _matrix
      ..setIdentity()
      ..setTranslationRaw(
        _M.passX + cx,
        _M.frontY + pose.top - (1 - pose.scale) * _M.passHeight / 2 + cy,
        0,
      );
    _step
      ..setIdentity()
      ..setEntry(3, 2, -1 / _M.perspective);
    _matrix.multiply(_step);
    _step.setRotationX(pose.tilt * math.pi / 180);
    _matrix.multiply(_step);
    for (var i = 0; i < 4; i++) {
      _matrix
        ..setEntry(2, i, 0)
        ..setEntry(i, 2, 0);
    }
    _matrix
      ..setEntry(2, 2, 1)
      ..scaleByDouble(pose.scale, pose.scale, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
  }

  void _pass(Canvas c, BoardingPass pass, int seed, BpsPose pose) {
    _place(pose);
    const bounds = Rect.fromLTWH(
      -30,
      -40,
      _M.passWidth + 60,
      _M.passHeight + 80,
    );
    c
      ..save()
      ..transform(_matrix.storage);
    paintGroup(c, bounds, pose.alpha, () => _card(c, pass, seed, pose));
    c.restore();
  }

  void _card(Canvas c, BoardingPass pass, int seed, BpsPose pose) {
    const w = _M.passWidth;
    c
      ..save()
      ..translate(0, -4)
      ..drawPath(_passShape, _shadow)
      ..restore();
    _fill.color = const Color(0xFF000000);
    _fill.shader = _passShaders[pass.color] ??= ui.Gradient.linear(
      Offset.zero,
      const Offset(0, _M.passHeight),
      [rgb(pass.color), rgb(pass.deep)],
    );
    c.drawPath(_passShape, _fill);
    _fill
      ..shader = null
      ..color = rgb(0xFFFFFF, .1);
    c
      ..save()
      ..clipRect(const Rect.fromLTWH(0, 0, w, _M.strip))
      ..drawPath(_passShape, _fill)
      ..restore();

    // The strip: the mark and the airline, the gate and the seat.
    _stroke
      ..color = rgb(_M.ink)
      ..strokeWidth = 1.6;
    c
      ..save()
      ..translate(18, _M.strip / 2 - 10)
      ..drawPath(_mark, _stroke)
      ..restore();
    _boxed(
      c,
      textPainter(
        state.widget.airline,
        _type(15, _M.ink, weight: FontWeight.bold),
      ),
      46,
      0,
      _M.strip,
    );
    final seat = _field(
      c,
      'SEAT',
      pass.seat,
      w - 18,
      10.5,
      size: 16,
      anchor: 1,
    );
    _field(c, 'GATE', pass.gate, w - 18 - seat - 14, 10.5, size: 16, anchor: 1);
    _fill.color = rgb(_M.ink, .14);
    c.drawRect(const Rect.fromLTWH(0, _M.strip, w, 1), _fill);

    // The route.
    final small = _type(
      9,
      _M.ink,
      alpha: .62,
      weight: FontWeight.w600,
      kerning: .4,
    );
    _boxed(c, textPainter(pass.fromCity.toUpperCase(), small), 18, 66, 12);
    final to = textPainter(pass.toCity.toUpperCase(), small);
    _boxed(c, to, w - 18 + .4, 66, 12, 1);
    final code = _type(44, _M.ink, alpha: .92, weight: FontWeight.w100);
    _boxed(c, textPainter(pass.fromCode, code), 16, 78, 48);
    _boxed(c, textPainter(pass.toCode, code), w - 16, 78, 48, 1);

    // The plane flies in from the origin's side each time the pass arrives in front.
    final f = pose.flight;
    final planeAlpha = bpsSegment(f, 0, .3);
    if (planeAlpha > .001) {
      final s = (.8 + .2 * f) * 26 / 24;
      _fill.color = rgb(_M.ink, .7 * planeAlpha);
      c
        ..save()
        ..translate(w / 2 - _M.flight * (1 - f), 89 + 13)
        ..scale(s)
        ..translate(-12, -12)
        ..drawPath(_plane, _fill)
        ..restore();
    }

    // The fields.
    _field(c, 'FLIGHT', pass.flight, 18, 140);
    _field(c, 'DATE', pass.date, 18 + 74, 140);
    _field(c, 'BOARDING', pass.boarding, 18 + 146, 140);
    _field(c, 'CLASS', pass.cabin, w - 18, 140, anchor: 1);
    _field(c, 'PASSENGER', state.widget.passenger, 18, 184);
    _field(c, 'STATUS', pass.status, w - 18, 184, anchor: 1);

    // The stub.
    _stroke
      ..color = rgb(_M.ink, .3)
      ..strokeWidth = 1.2;
    c.drawPath(_perforation, _stroke);
    _fill.color = rgb(0xFFFFFF, .92);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(18, 244, 72, 72),
        const Radius.circular(8),
      ),
      _fill,
    );
    _fill.color = rgb(_M.ink);
    c
      ..save()
      ..translate(25, 251)
      ..drawPath(_codes[seed % _codes.length], _fill)
      ..restore();
    _field(c, 'SEQUENCE', pass.sequence, 108, 247);
    _field(c, 'BAGS', pass.bags, 108, 247 + 28 + 9);
    final route = textPainter(
      '${pass.fromCode} – ${pass.toCode}',
      _type(12, _M.ink, alpha: .62, weight: FontWeight.w600, tabular: true),
    );
    route.paint(c, Offset(w - 18 - route.width, 247));

    if (pose.shade > .001) {
      _fill.color = Color.fromRGBO(0, 0, 0, pose.shade);
      c.drawPath(_passShape, _fill);
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
