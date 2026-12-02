import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = StpMetrics;

enum StpStampKind { ring, plate, oval, triangle }

/// A passport stamp: an outline with three short lines of text in it.
class StpStamp {
  const StpStamp(this.kind, this.lines, this.ink, this.x, this.y, this.angle);
  final StpStampKind kind;
  final List<String> lines;
  final int ink;
  final double x, y, angle;
}

class StpTicket {
  const StpTicket(this.color, this.date, this.title, this.place, this.stamp);
  final int color;
  final String date;
  final List<String> title;
  final String place;
  final StpStamp stamp;

  static const samples = [
    StpTicket(
      0xffb877,
      'Jul 11 – Sep 6',
      ['Surfing and', 'beaches'],
      'Denpasar, Kuta and Umalas',
      StpStamp(
        StpStampKind.triangle,
        ['ENTRY', '11 JUL', 'GATE 7'],
        0x1d1b1a,
        118,
        196,
        14,
      ),
    ),
    StpTicket(
      0xeae1da,
      'Jan 7 – Jan 16',
      ['Ancient Egypt', 'adventure'],
      'Cairo and Alexandria',
      StpStamp(
        StpStampKind.ring,
        ['ARRIVAL', '07 JAN', '2025'],
        0x34389a,
        120,
        198,
        -14,
      ),
    ),
    StpTicket(
      0xdfe4ff,
      'Apr 21 – Jun 7',
      ['Road trip', 'with friends'],
      'Lisbon, Porto and Faro',
      StpStamp(
        StpStampKind.plate,
        ['ENTRY PERMIT', '21 APR 2025', 'VISITOR · 90 DAYS'],
        0xa5362c,
        112,
        200,
        -9,
      ),
    ),
    StpTicket(
      0xffe500,
      'Mar 28 – Apr 4',
      ['Spring in', 'the Alps'],
      'Chamonix and Annecy',
      StpStamp(
        StpStampKind.oval,
        ['DEPARTED', '28 MAR', 'TERMINAL 2'],
        0x1d1b1a,
        116,
        198,
        11,
      ),
    ),
  ];
}

/// A loose pile of four trip tickets, each a different colour and angle, with the trip's dates, its
/// name on black label strips, a place and a passport stamp. The tickets are dealt from below one by
/// one and stamped as they land; a tap sends the top one out to the side and under the pile.
class StampedTicketPile extends StatefulWidget {
  const StampedTicketPile({
    super.key,
    this.tickets = StpTicket.samples,
    this.autoPlay = true,
    this.previewTime,
    this.labelColor = 0x0e0e10,
    this.labelTextColor = 0xffffff,
    this.inkColor = 0x1c1c1c,
    this.onShuffle,
  });

  static const loop = StpMetrics.loop;

  /// Four tickets, the top of the pile first.
  final List<StpTicket> tickets;

  /// Shuffles through the pile, drops it, deals it again and starts over, every 8.6 s.
  final bool autoPlay;

  /// Freezes the loop at this many seconds (`% loop`), replayed from the loop's start.
  final double? previewTime;
  final int labelColor, labelTextColor, inkColor;

  /// Called with the index of the ticket a tap sends to the back.
  final ValueChanged<int>? onShuffle;

  @override
  State<StampedTicketPile> createState() => StampedTicketPileState();
}

class StampedTicketPileState extends State<StampedTicketPile>
    with SingleTickerProviderStateMixin, EngineClock {
  final sim = StpSimulation();
  final _preview = StpSimulation();
  double? _previewKey;
  final _repaint = ValueNotifier(0);
  double _awakeUntil = -1;
  bool _synced = false;

  int get count => math.min(widget.tickets.length, _K.slots.length);
  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The simulation drawn now.
  StpSimulation get shown {
    final t = widget.previewTime;
    if (t == null) return sim;
    final at = t % _K.loop;
    if (_previewKey != at || _preview.count != count) {
      _preview.reset(count, true);
      final steps = (at * 60).round();
      for (var i = 0; i < steps; i++) {
        _preview.advance(1 / 60);
      }
      _previewKey = at;
    }
    return _preview;
  }

  @override
  bool get moving => !_previewing && (_auto || sim.time < _awakeUntil);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_synced) {
      _synced = true;
      _sync(true);
      wake();
    }
  }

  void _sync(bool appearing) {
    sim.reset(count, _auto);
    _awakeUntil = -1;
    if (!appearing || _auto || reducedMotion) return;
    // Without the loop the pile makes its entrance once: dealt and stamped.
    sim.deal(_K.entranceAt);
    _awakeUntil = _K.entranceAt + _K.dealTime + .5;
  }

  @override
  void onTick(double now, double dt) {
    if (sim.count != count) sim.reset(count, _auto);
    sim.advance(dt);
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _sync(false);
    _repaint.value++;
  }

  @override
  void didUpdateWidget(StampedTicketPile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.tickets.length != widget.tickets.length)
      _sync(false);
    _previewKey = null;
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  /// The ticket on top of the pile.
  int? get front {
    final s = shown;
    for (var i = 0; i < s.count; i++) {
      if (s.slot[i] == 0) return i;
    }
    return null;
  }

  void tap() {
    if (_previewing || count < 2 || sim.time < sim.busyUntil) return;
    final top = front;
    sim
      ..shuffle(sim.time, reducedMotion)
      ..hold = _K.shuffleGap + _K.userHold;
    _awakeUntil = sim.time + _K.dealTime + .5;
    HapticFeedback.lightImpact();
    if (top != null) widget.onShuffle?.call(top);
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final top = front;
    return Center(
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: Semantics(
          container: true,
          button: true,
          label: top == null ? '' : widget.tickets[top].title.join(' '),
          hint: 'Shows the next ticket',
          onTap: tap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: tap,
            child: CustomPaint(painter: _Painter(this), isComplex: true),
          ),
        ),
      ),
    );
  }
}

// MARK: drawing

final _outline = () {
  const w = _K.ticketWidth,
      h = _K.ticketHeight,
      r = _K.ticketRadius,
      n = _K.notch,
      k = .5523;
  return Path()
    ..moveTo(r, 0)
    ..lineTo(w - r, 0)
    ..cubicTo(w - r + r * k, 0, w, r - r * k, w, r)
    ..lineTo(w, h - r)
    ..cubicTo(w, h - r + r * k, w - r + r * k, h, w - r, h)
    ..lineTo(w / 2 + n, h)
    ..cubicTo(w / 2 + n, h - n * k, w / 2 + n * k, h - n, w / 2, h - n)
    ..cubicTo(w / 2 - n * k, h - n, w / 2 - n, h - n * k, w / 2 - n, h)
    ..lineTo(r, h)
    ..cubicTo(r - r * k, h, 0, h - r + r * k, 0, h - r)
    ..lineTo(0, r)
    ..cubicTo(0, r - r * k, r - r * k, 0, r, 0)
    ..close();
}();

final _pin = Path()
  ..moveTo(4, 0)
  ..cubicTo(1.8, 0, 0, 1.8, 0, 4)
  ..cubicTo(0, 7, 4, 11, 4, 11)
  ..cubicTo(4, 11, 8, 7, 8, 4)
  ..cubicTo(8, 1.8, 6.2, 0, 4, 0)
  ..close();

Path _triangle(List<double> p) => Path()
  ..moveTo(p[0], p[1])
  ..lineTo(p[2], p[3])
  ..lineTo(p[4], p[5])
  ..close();

/// Where a kind of stamp puts its three lines, and how large it sets them.
class _Look {
  const _Look(
    this.topY,
    this.topSize,
    this.topTracking,
    this.mainY,
    this.mainSize,
    this.bottomY,
    this.bottomSize,
    this.bottomTracking,
  );
  final double topY,
      topSize,
      topTracking,
      mainY,
      mainSize,
      bottomY,
      bottomSize,
      bottomTracking;
}

const _looks = {
  StpStampKind.ring: _Look(0, 8, 0, 52, 14, 66, 7.5, 1),
  StpStampKind.plate: _Look(33, 7, 1.2, 49.5, 11.5, 66, 6.5, .8),
  StpStampKind.oval: _Look(36, 6.5, 1.2, 50, 12.5, 64, 6.5, .8),
  StpStampKind.triangle: _Look(47, 7, .8, 61, 11.5, 73, 6, .6),
};

/// A dashed outline: dashes of [dash] along [path].
Path _dashed(Path path, double dash) {
  final out = Path();
  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d < metric.length; d += dash * 2) {
      out.addPath(
        metric.extractPath(d, math.min(d + dash, metric.length)),
        Offset.zero,
      );
    }
  }
  return out;
}

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._repaint);
  final StampedTicketPileState state;

  // The tickets' paper and print (everything but the stamp), and the stamps, drawn once.
  static final _cards = <Object, ui.Picture>{};
  static final _marks = <Object, ui.Picture>{};
  static bool _watching = false;
  static final _poses = List.generate(4, (_) => StpPose());
  static final _order = <int>[0, 1, 2, 3];
  static final _look = [1.0, 0.0];
  static final _paint = Paint();
  static final _shadowTight = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _K.shadowRadius / 2);
  static final _shadowWide = Paint()
    ..maskFilter = const MaskFilter.blur(
      BlurStyle.normal,
      _K.liftShadowRadius / 2,
    );

  @override
  void paint(Canvas canvas, Size size) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(() {
        _cards.clear();
        _marks.clear();
      });
    }
    final s = state.shown;
    final count = s.count;
    for (var i = 0; i < count; i++) {
      s.pose(i, _poses[i]);
    }
    // Back to front by stack order.
    for (var i = 0; i < 4; i++) {
      _order[i] = i;
    }
    for (var i = 1; i < count; i++) {
      final v = _order[i];
      var j = i - 1;
      while (j >= 0 && _poses[_order[j]].z > _poses[v].z) {
        _order[j + 1] = _order[j];
        j--;
      }
      _order[j + 1] = v;
    }
    final w = state.widget;
    for (var k = 0; k < count; k++) {
      final i = _order[k];
      final pose = _poses[i];
      if (pose.opacity <= .001) continue;
      final ticket = w.tickets[i];
      stpStampLook(s.time - s.stampAt[i], _look);
      canvas
        ..save()
        ..translate(_K.width / 2 + pose.x, _K.height / 2 + pose.y)
        ..rotate(pose.turn * math.pi / 180)
        ..scale(pose.scale)
        ..translate(-_K.ticketWidth / 2, -_K.ticketHeight / 2);
      final layered = pose.opacity < .999;
      if (layered) {
        canvas.saveLayer(
          const Rect.fromLTWH(
            -60,
            -60,
            _K.ticketWidth + 120,
            _K.ticketHeight + 120,
          ),
          _paint..color = Color.fromRGBO(0, 0, 0, pose.opacity),
        );
      }
      final tight = _K.shadowOpacity * (1 - pose.lift),
          wide = _K.liftShadowOpacity * pose.lift;
      if (tight > .001) {
        canvas
          ..save()
          ..translate(0, _K.shadowY)
          ..drawPath(
            _outline,
            _shadowTight..color = Color.fromRGBO(0, 0, 0, tight),
          )
          ..restore();
      }
      if (wide > .001) {
        canvas
          ..save()
          ..translate(0, _K.liftShadowY)
          ..drawPath(
            _outline,
            _shadowWide..color = Color.fromRGBO(0, 0, 0, wide),
          )
          ..restore();
      }
      canvas.drawPicture(
        _cards[(ticket, w.labelColor, w.labelTextColor, w.inkColor)] ??= _card(
          ticket,
        ),
      );
      if (_look[1] > .001) {
        final st = ticket.stamp;
        canvas
          ..save()
          ..translate(st.x, st.y)
          ..rotate(st.angle * math.pi / 180)
          ..scale(_look[0])
          ..translate(-_K.stampBox / 2, -_K.stampBox / 2);
        paintGroup(
          canvas,
          const Rect.fromLTWH(-10, -10, 120, 120),
          _look[1],
          () {
            canvas.drawPicture(_marks[st] ??= _mark(st));
          },
        );
        canvas.restore();
      }
      if (layered) canvas.restore();
      canvas.restore();
    }
  }

  ui.Picture _card(StpTicket t) {
    final w = state.widget;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawPath(_outline, Paint()..color = rgb(t.color));
    final ink = rgb(w.inkColor);
    final date = textPainter(
      t.date,
      typeStyle(9.5, ink, weight: FontWeight.w500),
    );
    c..drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          _K.left,
          _K.chipTop,
          date.width + _K.chipPad * 2,
          _K.chipHeight,
        ),
        const Radius.circular(_K.chipRadius),
      ),
      Paint()..color = rgb(0x000000, .07),
    );
    date.paint(
      c,
      Offset(
        _K.left + _K.chipPad,
        _K.chipTop + (_K.chipHeight - date.height) / 2,
      ),
    );
    for (var line = 0; line < t.title.length; line++) {
      final text = textPainter(
        t.title[line],
        typeStyle(
          19,
          rgb(w.labelTextColor),
          weight: FontWeight.w700,
          kerning: -.2,
        ),
      );
      final top = _K.titleTop + line * _K.stripStep;
      final tilt = line.isEven ? _K.stripTilt : -_K.stripTilt * .75;
      c
        ..save()
        ..translate(_K.stripLeft, top + _K.stripHeight / 2)
        ..rotate(tilt * math.pi / 180)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              0,
              -_K.stripHeight / 2,
              text.width + _K.stripPad * 2,
              _K.stripHeight,
            ),
            const Radius.circular(_K.stripRadius),
          ),
          Paint()..color = rgb(w.labelColor),
        );
      text.paint(c, Offset(_K.stripPad, -text.height / 2));
      c.restore();
    }
    final y = _K.titleTop + t.title.length * _K.stripStep + _K.placeGap;
    final place = textPainter(t.place, typeStyle(9.5, ink));
    c
      ..save()
      ..translate(_K.left, y + .5)
      ..drawPath(_pin, Paint()..color = ink)
      ..drawCircle(const Offset(4, 4), 1.5, Paint()..color = rgb(t.color))
      ..restore();
    place.paint(c, Offset(_K.left + 12, y + (12 - place.height) / 2));
    return recorder.endRecording();
  }

  ui.Picture _mark(StpStamp st) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final ink = rgb(st.ink);
    final bold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _K.stampStroke
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    final fine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _K.stampHairline
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    const centre = Offset(_K.stampBox / 2, _K.stampBox / 2);
    switch (st.kind) {
      case StpStampKind.ring:
        c
          ..drawCircle(centre, 42, bold)
          ..drawPath(
            _dashed(
              Path()..addOval(Rect.fromCircle(center: centre, radius: 36)),
              _K.stampDash,
            ),
            fine,
          );
      case StpStampKind.plate:
        c
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: centre, width: 96, height: 60),
              const Radius.circular(8),
            ),
            bold,
          )
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: centre, width: 86, height: 50),
              const Radius.circular(4),
            ),
            fine,
          );
      case StpStampKind.oval:
        c
          ..drawOval(
            Rect.fromCenter(center: centre, width: 96, height: 62),
            bold,
          )
          ..drawPath(
            _dashed(
              Path()..addOval(
                Rect.fromCenter(center: centre, width: 85, height: 51),
              ),
              _K.stampDash,
            ),
            fine,
          );
      case StpStampKind.triangle:
        c
          ..drawPath(_triangle(_K.triangle), bold)
          ..drawPath(_triangle(_K.triangleInner), fine);
    }
    final look = _looks[st.kind]!;
    void centred(
      String text,
      double y,
      double size,
      FontWeight weight,
      double tracking,
    ) {
      final p = textPainter(
        text,
        typeStyle(size, ink, weight: weight, kerning: tracking),
      );
      p.paint(c, Offset(_K.stampBox / 2 - p.width / 2, y - p.height / 2));
    }

    if (st.kind == StpStampKind.ring) {
      final letters = st.lines[0].split('');
      for (var i = 0; i < letters.length; i++) {
        final angle =
            (i - (letters.length - 1) / 2) * _K.arcStep * math.pi / 180;
        final p = textPainter(
          letters[i],
          typeStyle(look.topSize, ink, weight: FontWeight.w800),
        );
        c
          ..save()
          ..translate(
            _K.stampBox / 2 + _K.arcRadius * math.sin(angle),
            _K.stampBox / 2 - _K.arcRadius * math.cos(angle),
          )
          ..rotate(angle);
        p.paint(c, Offset(-p.width / 2, -p.height / 2));
        c.restore();
      }
    } else {
      centred(
        st.lines[0],
        look.topY,
        look.topSize,
        FontWeight.w800,
        look.topTracking,
      );
    }
    centred(st.lines[1], look.mainY, look.mainSize, FontWeight.w800, .4);
    centred(
      st.lines[2],
      look.bottomY,
      look.bottomSize,
      FontWeight.w700,
      look.bottomTracking,
    );
    return recorder.endRecording();
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
