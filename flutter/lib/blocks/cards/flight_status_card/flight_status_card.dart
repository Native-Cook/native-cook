import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FscMetrics;

/// One end of the flight.
class FlightStatusCardStop {
  const FlightStatusCardStop({
    required this.code,
    required this.city,
    required this.time,
  });
  final String code, city, time;
}

/// One of the three small fields at the bottom of the panel.
class FlightStatusCardField {
  const FlightStatusCardField(this.label, this.value);
  final String label, value;
}

/// The bundled photo (a view over the wing, Unsplash), decoded once.
abstract final class FlightStatusCardResources {
  static ui.Image? photo;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    final data = await rootBundle.load(
      'lib/blocks/cards/flight_status_card/assets/photo.jpg',
    );
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    photo = (await codec.getNextFrame()).image;
  }();
}

/// A flight on a square photo card: a view over the wing, and a white panel with the two airports, a
/// dashed line the plane's badge travels along, the time left and three small fields. As the flight
/// progresses the line turns solid behind the badge, the status chip on the photo flips from Boarding
/// to In flight to Landed, the time counts down and the photo drifts past; on landing the badge turns
/// green with a small bounce. Dragging the badge scrubs the flight.
class FlightStatusCard extends StatefulWidget {
  const FlightStatusCard({
    super.key,
    this.tint = const Color(0xFFA4ABB1),
    this.from = const FlightStatusCardStop(
      code: 'SUB',
      city: 'Surabaya',
      time: '08:45 PM',
    ),
    this.to = const FlightStatusCardStop(
      code: 'SIN',
      city: 'Singapore',
      time: '12:10 AM',
    ),
    this.flight = 'NB-880',
    this.minutes = 205,
    this.statuses = const ['Boarding', 'In flight', 'Landed'],
    this.hourWords = const ['Hour', 'Hours'],
    this.minuteWords = const ['Minute', 'Minutes'],
    this.arrived = 'Arrived',
    this.fields = const [
      FlightStatusCardField('Airline', 'Nimbus Air'),
      FlightStatusCardField('Flight Code', 'NB 880'),
      FlightStatusCardField('Class', 'Economy'),
    ],
    this.autoPlay = false,
    this.onScrub,
    this.onLand,
    this.previewTime,
  });

  /// The photo's main colour, shown until it arrives.
  final Color tint;
  final FlightStatusCardStop from, to;
  final String flight;

  /// Length of the flight in minutes: what is left of it counts down under the line.
  final int minutes;
  final List<String> statuses, hourWords, minuteWords;
  final String arrived;
  final List<FlightStatusCardField> fields;

  /// Plays the flight, holds on the landing, then rewinds to the gate, in a loop.
  final bool autoPlay;

  /// Called with the share of the flight, 0...1, while the badge is dragged.
  final ValueChanged<double>? onScrub;

  /// Called when the plane lands.
  final VoidCallback? onLand;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  static const loop = _M.loop;
  static const size = _M.size;

  @override
  State<FlightStatusCard> createState() => FlightStatusCardState();
}

class FlightStatusCardState extends State<FlightStatusCard>
    with SingleTickerProviderStateMixin, EngineClock {
  late final model = FscModel(onLand: () => widget.onLand?.call());
  final _frame = ValueNotifier(0);
  int? _pointer;
  Offset _down = Offset.zero;
  (int, int) _announced = (0, 0);

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  bool get moving => widget.previewTime == null && model.animating;

  @override
  void initState() {
    super.initState();
    _announced = (0, widget.minutes);
    if (FlightStatusCardResources.photo == null) {
      FlightStatusCardResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  void didChangeDependencies() {
    final first = !_started;
    super.didChangeDependencies();
    if (first) {
      _started = true;
      model.start(_auto);
      wake();
    }
  }

  bool _started = false;

  @override
  void onReducedMotion(bool reduced) {
    if (_started) model.start(_auto);
    _frame.value++;
  }

  @override
  void didUpdateWidget(FlightStatusCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime) _preview = null;
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime)
      model.start(_auto);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    model.tick(dt > .25 ? 1 / 60 : dt);
    _frame.value++;
    _sync();
  }

  int _left(double p) => (widget.minutes * (1 - p)).round();

  void _sync() {
    final value = (model.status, _left(model.progress));
    if (value != _announced) setState(() => _announced = value);
  }

  /// The model to draw: the live one, or the film frozen at a time.
  FscModel modelFor() {
    final t = widget.previewTime;
    if (t == null) return model;
    return _preview ??= FscModel.at(t % _M.loop);
  }

  FscModel? _preview;

  String remaining(int left) {
    if (left <= 0) return widget.arrived;
    final hours = left ~/ 60, rest = left % 60;
    final hw = hours == 1 ? widget.hourWords.first : widget.hourWords.last;
    final mw = rest == 1 ? widget.minuteWords.first : widget.minuteWords.last;
    return '$hours $hw ${rest < 10 ? '0' : ''}$rest $mw';
  }

  static final _dragArea = Rect.fromLTWH(
    8 + _M.lineX - 16,
    _M.panelY + 22,
    _M.lineW + 32,
    44,
  );

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null ||
        _pointer != null ||
        !_dragArea.contains(e.localPosition))
      return;
    _pointer = e.pointer;
    _down = e.localPosition;
    model.grab();
    HapticFeedback.lightImpact();
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (model.scrub(e.localPosition.dx - _down.dx)) {
      HapticFeedback.mediumImpact();
      widget.onLand?.call();
    }
    widget.onScrub?.call(model.progress);
    _frame.value++;
    _sync();
    wake();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    model.release();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final (status, left) = _announced;
    return Semantics(
      container: true,
      label: '${widget.flight}, ${widget.from.city} to ${widget.to.city}',
      value:
          '${widget.statuses[math.min(status, widget.statuses.length - 1)]}, ${remaining(left)}',
      child: Listener(
        onPointerDown: _onDown,
        onPointerMove: _onMove,
        onPointerUp: _onUp,
        onPointerCancel: _onUp,
        child: CustomPaint(
          size: const Size.square(_M.size),
          painter: _FscPainter(this),
        ),
      ),
    );
  }
}

class _FscPainter extends CustomPainter {
  _FscPainter(this.s) : super(repaint: s._frame);
  final FlightStatusCardState s;
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _blur = Paint();
  final _dash = Path();
  static const _ink = Color(0xFF121316);
  static const _grey = Color(0xFF8B8F97);
  static const _dots = [
    Color(0xFFFBBF24),
    Color(0xFF7DD3FC),
    Color(0xFF4ADE80),
  ];
  static final _plane = () {
    const pts = [
      (11.4, 7.6),
      (18.0, 11.6),
      (18.0, 13.4),
      (11.4, 11.4),
      (11.4, 15.4),
      (13.6, 17.0),
      (13.6, 18.4),
      (10.0, 17.4), //
      (6.4, 18.4),
      (6.4, 17.0),
      (8.6, 15.4),
      (8.6, 11.4),
      (2.0, 13.4),
      (2.0, 11.6),
      (8.6, 7.6),
      (8.6, 4.0),
    ];
    final p = Path()
      ..moveTo(10, 1.5)
      ..quadraticBezierTo(11.4, 1.5, 11.4, 4);
    for (final (x, y) in pts) {
      p.lineTo(x, y);
    }
    return p
      ..quadraticBezierTo(8.6, 1.5, 10, 1.5)
      ..close();
  }();

  static TextStyle _t(
    double size,
    Color c, {
    FontWeight? w,
    double kerning = 0,
    bool tabular = false,
  }) => typeStyle(size, c, weight: w, kerning: kerning, tabular: tabular);

  /// Text in a box at (x, y, w, h): vertically centred, aligned 0 left, .5 centre, 1 right.
  void _text(
    Canvas c,
    String text,
    TextStyle style,
    double x,
    double y,
    double w,
    double h,
    double align,
  ) {
    final p = textPainter(text, style, maxLines: 1, width: null);
    p.paint(c, Offset(x + (w - p.width) * align, y + (h - p.height) / 2));
  }

  @override
  void paint(Canvas c, Size size) {
    final w = s.widget,
        m = s.modelFor(),
        reduced = s.reducedMotion,
        p = m.progress;
    final card = RRect.fromRectAndRadius(
      Offset.zero & const Size.square(_M.size),
      const Radius.circular(_M.radius),
    );
    c.drawRRect(
      card.shift(const Offset(0, 16)),
      _blur
        ..color = const Color.fromRGBO(0, 0, 0, .12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.5),
    );
    c
      ..save()
      ..clipRRect(card)
      ..drawRect(
        Offset.zero & const Size.square(_M.size),
        _fill..color = w.tint,
      );
    final photo = FlightStatusCardResources.photo;
    if (photo != null) {
      final cx = _M.size / 2 + (reduced ? 0 : _M.drift * (1 - 2 * p)),
          cy = _M.photoY + _M.photoH / 2;
      final k = reduced ? 1.0 : 1 + _M.zoom * p;
      final pw = photo.width.toDouble(), ph = photo.height.toDouble();
      // scaledToFill of the photo into 400 x 267.
      final fit = math.max(_M.photoW / pw, _M.photoH / ph);
      final sw = _M.photoW / fit, sh = _M.photoH / fit;
      final src = Rect.fromCenter(
        center: Offset(pw / 2, ph / 2),
        width: sw,
        height: sh,
      );
      final dst = Rect.fromCenter(
        center: Offset(cx, cy),
        width: _M.photoW * k,
        height: _M.photoH * k,
      );
      c.drawImageRect(
        photo,
        src,
        dst,
        _fill..filterQuality = FilterQuality.medium,
      );
    }
    c.drawRect(
      Rect.fromLTWH(0, _M.fadeY, _M.size, _M.size - _M.fadeY),
      _fill
        ..shader = ui.Gradient.linear(
          const Offset(0, _M.fadeY),
          const Offset(0, _M.size),
          const [Color(0x007C7A86), Color(0xFF7C7A86), Color(0xFF4A5068)],
          const [0, .23, 1],
        ),
    );
    _fill.shader = null;

    // The status chips (the old one tips out, the new one tips in about the x axis).
    for (var k = 0; k < math.min(3, w.statuses.length); k++) {
      final (angle, opacity) = m.chipLook(k, reduced);
      if (opacity <= .001) continue;
      final label = textPainter(
        w.statuses[k],
        _t(11.5, const Color(0xFFFFFFFF), w: FontWeight.w600),
      );
      final cw = 10 + 6 + 6 + label.width + 10;
      const box = Rect.fromLTWH(14, 14, 160, 26);
      c.save();
      if (angle != 0) {
        final a = angle * math.pi / 180;
        final mtx = Matrix4.translationValues(box.center.dx, box.center.dy, 0)
          ..multiply(Matrix4.identity()..setEntry(3, 2, -.6 / 160))
          ..multiply(Matrix4.rotationX(a))
          ..multiply(
            Matrix4.translationValues(-box.center.dx, -box.center.dy, 0),
          );
        c.transform(mtx.storage);
      }
      paintGroup(c, box.inflate(4), opacity, () {
        final chip = RRect.fromRectAndRadius(
          Rect.fromLTWH(14, 14, cw, 26),
          const Radius.circular(13),
        );
        c
          ..drawRRect(chip, _fill..color = const Color.fromRGBO(16, 20, 30, .5))
          ..drawRRect(
            chip.deflate(.5),
            _stroke
              ..strokeWidth = 1
              ..color = const Color.fromRGBO(255, 255, 255, .25),
          )
          ..drawCircle(
            const Offset(14 + 10 + 3, 27),
            3,
            _fill..color = _dots[k],
          );
        label.paint(c, Offset(14 + 10 + 6 + 6, 27 - label.height / 2));
      });
      c.restore();
    }

    // The white panel.
    c
      ..save()
      ..translate((_M.size - _M.panelW) / 2, _M.panelY)
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, _M.panelW, _M.panelH),
          const Radius.circular(22),
        ),
        _fill..color = const Color(0xFFFFFFFF),
      );
    for (final (stop, x, align) in [(w.from, 20.0, 0.0), (w.to, 124.0, 1.0)]) {
      _text(
        c,
        stop.time,
        _t(10.5, _grey, tabular: true),
        x,
        14,
        180,
        14,
        align,
      );
      _text(
        c,
        stop.code,
        _t(22, _ink, w: FontWeight.w700, kerning: -.2),
        x,
        30,
        180,
        28,
        align,
      );
      _text(
        c,
        stop.city,
        _t(12, const Color(0xFF6F7379)),
        x,
        60,
        180,
        16,
        align,
      );
    }
    _text(c, w.flight, _t(10.5, _grey), 102, 14, 120, 14, .5);
    _line(c, p, m.green, reduced ? 0 : m.bounce);
    _text(
      c,
      s.remaining(s._left(p)),
      _t(10.5, _grey, tabular: true),
      82,
      62,
      160,
      14,
      .5,
    );
    final box = RRect.fromRectAndRadius(
      const Rect.fromLTWH(12, 88, 300, 60),
      const Radius.circular(14),
    );
    c
      ..drawRRect(box, _fill..color = const Color(0xFFFAFAFA))
      ..drawRRect(
        box.deflate(.5),
        _stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFECECEE),
      );
    for (var k = 0; k < math.min(3, w.fields.length); k++) {
      final x = 12 + k * 100.0;
      if (k > 0)
        c.drawRect(
          Rect.fromLTWH(x - .5, 100, 1, 36),
          _fill..color = const Color(0xFFECECEE),
        );
      _text(c, w.fields[k].label, _t(10.5, _grey), x, 100, 100, 14, .5);
      _text(
        c,
        w.fields[k].value,
        _t(12.5, _ink, w: FontWeight.w500),
        x,
        119,
        100,
        17,
        .5,
      );
    }
    c
      ..restore()
      ..restore()
      ..drawRRect(
        card.deflate(1),
        _stroke
          ..strokeWidth = 2
          ..color = const Color.fromRGBO(255, 255, 255, .9),
      );
  }

  void _line(Canvas c, double p, double green, double bounce) {
    final x = _M.lineX + _M.badge + (_M.lineW - _M.badge * 2) * p;
    const y = _M.lineY;
    _dash.reset();
    for (var d = 0.0; d < _M.lineW; d += 6) {
      _dash
        ..moveTo(_M.lineX + d, y)
        ..lineTo(_M.lineX + math.min(d + 3, _M.lineW), y);
    }
    c
      ..drawPath(
        _dash,
        _stroke
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.butt
          ..color = const Color(0xFFCFD2D6),
      )
      ..drawLine(
        const Offset(_M.lineX, y),
        Offset(x, y),
        _stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = _ink,
      );
    _stroke.strokeCap = StrokeCap.butt;
    c
      ..save()
      ..translate(x, y)
      ..scale(1 + bounce)
      ..drawCircle(
        const Offset(0, 2),
        _M.badge,
        _blur
          ..color = const Color.fromRGBO(0, 0, 0, .22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      ..drawCircle(Offset.zero, _M.badge, _fill..color = _ink);
    if (green > .001)
      c.drawCircle(
        Offset.zero,
        _M.badge,
        _fill..color = Color.fromRGBO(31, 160, 85, green),
      );
    c
      ..rotate(math.pi / 2)
      ..scale(.62)
      ..translate(-10, -10)
      ..drawPath(_plane, _fill..color = const Color(0xFFFFFFFF))
      ..restore();
  }

  @override
  bool shouldRepaint(_FscPainter old) => old.s != s;
}
