import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/mesh3d.dart';
import '../../../shared/paint_kit.dart';
import 'controller.dart';
import 'motion.dart';
import 'scene.dart';

typedef _M = DfsMotion;

/// A smart-home fan control around a real 3D retro desk fan: a seafoam enamel body, a chrome cage, four brass
/// blades and four piano keys. The segmented control sets Off, 1, 2 or 3; the blades spin up and down with
/// inertia, the key for the level goes down on the base, the head oscillates and airflow lines drift across.
///
/// The film: the blade angle is a pure function of the loop time, 20 whole turns a 10 s loop. Touch: the control
/// sets the level and the motor chases it; a sideways drag on the fan aims the head. 2 s after the last touch the
/// fan goes Off, the blades coast to a stop and the film restarts. Reduce Motion: a still at level 2, nothing spins.
class DeskFanSpeed extends StatefulWidget {
  const DeskFanSpeed({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onLevelChange,
  });

  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// A finger picked a level (0 = off, 1..3).
  final ValueChanged<int>? onLevelChange;

  static const double loop = DfsMotion.loop;

  /// Loads the model (tests call it inside `runAsync`).
  static Future<Mesh3D> load() => Mesh3D.load(DfsStage.asset);

  @override
  State<DeskFanSpeed> createState() => DeskFanSpeedState();
}

class DeskFanSpeedState extends State<DeskFanSpeed>
    with SingleTickerProviderStateMixin, EngineClock {
  late DfsController controller = DfsController(
    autoPlay: widget.autoPlay,
    reduced: false,
  );
  final frame = DfsFrame();
  final _repaint = ValueNotifier(0);
  DfsStage? _stage;

  /// The block's clock: frame deltas, a stalled frame counted as one frame.
  double clock = 0;
  double? _shownAt;
  int _thumbTo = 0;
  double _thumbFrom = 0, _thumbAt = -100;
  double thumb = 0;

  // touch
  int? _pointer;
  int _zone = 0; // 1 stage candidate, 2 stage drag, 3 refused, 4 picker
  Offset _start = Offset.zero;
  final _samples = <(double, double)>[];

  @override
  void initState() {
    super.initState();
    final cached = Mesh3D.cached(DfsStage.asset);
    if (cached != null) {
      _stage = DfsStage(cached);
    } else {
      DeskFanSpeed.load().then((m) {
        if (!mounted) return;
        _stage = DfsStage(m);
        _present();
        wake();
      });
    }
  }

  @override
  void didUpdateWidget(DeskFanSpeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _reset();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _reset() {
    final wasReady = controller.ready;
    controller = DfsController(
      autoPlay: widget.autoPlay,
      reduced: reducedMotion,
    )..ready = wasReady;
    _thumbTo = reducedMotion ? 2 : 0;
    _thumbFrom = _thumbTo.toDouble();
    _thumbAt = -100;
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _present();
  }

  bool get _meshReady {
    final s = _stage;
    return s != null && MeshPainter.ready(s.mesh);
  }

  /// How far the stage has faded in (SwiftUI's 0.32 s ease once the model is drawn).
  double get stageOpacity {
    if (widget.previewTime != null) return 1;
    final at = _shownAt;
    if (at == null) return 0;
    if (reducedMotion) return 1;
    return ease(Curves.easeInOut, (clock - at) / .32);
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || _shownAt == null);

  @override
  void onTick(double now, double dt) {
    clock += dt > .1 ? 1 / 60 : dt;
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      DfsController.filmFrame(preview % _M.loop, frame);
      thumb = _M.filmThumb(preview % _M.loop);
    } else {
      if (_shownAt == null && (_meshReady || clock >= 3)) {
        _shownAt = clock;
        controller.ready = true;
      }
      controller.frame(clock, frame);
      if (frame.level != _thumbTo) {
        _thumbFrom = thumb;
        _thumbTo = frame.level;
        _thumbAt = reducedMotion ? -100 : clock;
      }
      thumb = _M.thumbAt(_thumbFrom, _thumbTo.toDouble(), clock - _thumbAt);
    }
    _repaint.value++;
  }

  // MARK: touch

  void _pick(int v) {
    if (widget.previewTime != null || v == frame.level) return;
    HapticFeedback.selectionClick();
    widget.onLevelChange?.call(v);
    controller.userLevel(v, clock);
    _present();
    wake();
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final l = DfsLayout(context.size!, MediaQuery.paddingOf(context));
    final p = e.localPosition;
    _start = p;
    if (l.picker.inflate(6).contains(p)) {
      _pointer = e.pointer;
      _zone = 4;
    } else if (p.dy < l.panelTop && p.dy < l.stageH) {
      _pointer = e.pointer;
      _zone = 1;
      _samples.clear();
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _start;
    final t = e.timeStamp.inMicroseconds / 1e6;
    if (_zone == 1 && d.distance >= 8) {
      if (d.dy.abs() > d.dx.abs()) {
        _zone = 3;
        return;
      }
      _zone = 2;
      controller.dragBegan(clock);
      wake();
    }
    if (_zone == 2) {
      _samples.add((t, d.dx));
      while (_samples.length > 2 && t - _samples.first.$1 > .1) {
        _samples.removeAt(0);
      }
      controller.dragMoved(d.dx, context.size!.width);
      _present();
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_zone == 2) {
      var v = 0.0;
      if (_samples.length >= 2) {
        final a = _samples.first, b = _samples.last;
        if (b.$1 > a.$1) v = (b.$2 - a.$2) / (b.$1 - a.$1);
      }
      controller.dragEnded(v, context.size!.width, clock);
      _present();
      wake();
    } else if (_zone == 4 && e is PointerUpEvent) {
      final l = DfsLayout(context.size!, MediaQuery.paddingOf(context));
      if (l.picker.inflate(24).contains(e.localPosition))
        _pick(l.cellAt(e.localPosition.dx));
    }
    _zone = 0;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final l = DfsLayout(box.biggest, padding);
        final segments = <Widget>[
          for (var i = 0; i < 4; i++)
            Positioned.fromRect(
              rect: Rect.fromLTWH(
                l.picker.left + i * l.cell,
                l.picker.top,
                l.cell,
                l.picker.height,
              ),
              child: Semantics(
                button: true,
                selected: frame.level == i,
                label: i == 0 ? 'Fan off' : 'Fan speed ${_M.levels[i]}',
                onTap: () => _pick(i),
                child: const SizedBox.expand(),
              ),
            ),
        ];
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Desk fan',
                  hint: 'Drag sideways to aim the fan',
                  child: CustomPaint(painter: _Painter(this, _repaint)),
                ),
              ),
              ...segments,
            ],
          ),
        );
      },
    );
  }
}

/// Where everything sits on a screen of [size] with the safe area [pad] (the Swift numbers).
class DfsLayout {
  DfsLayout(this.size, this.pad) {
    final w = size.width, h = size.height;
    stageH = math.max(260, h - panelH - pad.bottom + panelR);
    panelTop = h - panelH - pad.bottom;
    inner = math.min(w, 560) - gutter * 2;
    innerLeft = (w - inner) / 2;
    cell = inner / 4;
    final pickerTop = panelTop + top + headH + gap;
    picker = Rect.fromLTWH(innerLeft, pickerTop, inner, pickerH);
    stats = Rect.fromLTWH(innerLeft, pickerTop + pickerH + gap, inner, statsH);
  }

  static const double gutter = 20, panelR = 28;
  static const double top = 18,
      headH = 30,
      gap = 14,
      pickerH = 36,
      statsH = 74,
      bottom = 16;
  static const double panelH =
      top + headH + gap + pickerH + gap + statsH + bottom;
  static const double hair = 1 / 3, dot = 44;

  final Size size;
  final EdgeInsets pad;
  late final double stageH, panelTop, inner, innerLeft, cell;
  late final Rect picker, stats;

  int cellAt(double x) => ((x - innerLeft) / cell).floor().clamp(0, 3);
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);

  final DeskFanSpeedState s;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _thumbShadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
  static final _flow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;

  // the airflow's seven currents, built once per size
  static const _lines = <(double, double, double, double)>[
    (.2, 11, .4, .62),
    (.34, 15, 1.9, 1),
    (.47, 12, 3.1, .8),
    (.6, 16, 4.4, .95), //
    (.73, 10, 5.5, .6), (.88, 13, .9, .72), (1.02, 9, 2.5, .5),
  ];
  static Size? _flowSize;
  static final _flowMetrics = <ui.PathMetric>[];

  @override
  void paint(Canvas canvas, Size size) {
    final l = DfsLayout(size, MediaQuery.paddingOf(s.context));
    final f = s.frame;
    final w = size.width;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_M.backdrop));

    // the stage
    final stage = Rect.fromLTWH(0, 0, w, l.stageH);
    final st = s._stage;
    if (st != null && MeshPainter.ready(st.mesh)) {
      canvas
        ..save()
        ..clipRect(stage);
      paintGroup(
        canvas,
        stage,
        s.stageOpacity,
        () => st.paint(canvas, stage, f.pose),
      );
      canvas.restore();
    }
    // the backdrop's colour over the top of the sweep
    final topH = l.pad.top + 64;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, topH),
      _fill
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, topH),
          [rgb(_M.backdrop), rgb(_M.backdrop, .6), rgb(_M.backdrop, 0)],
          [0, .55, 1],
        ),
    );
    _fill.shader = null;

    final app = textPainter(
      _M.app,
      typeStyle(17, rgb(_M.ink), weight: FontWeight.w600),
    );
    app.paint(
      canvas,
      Offset(DfsLayout.gutter, l.pad.top + 10 + (22 - app.height) / 2),
    );

    _panel(canvas, size, l, f);
    _airflow(canvas, size, l, f.pose);
  }

  void _panel(Canvas canvas, Size size, DfsLayout l, DfsFrame f) {
    final w = size.width;
    final sheet = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, l.panelTop, w, size.height - l.panelTop),
      topLeft: const Radius.circular(DfsLayout.panelR),
      topRight: const Radius.circular(DfsLayout.panelR),
    );
    canvas.drawRRect(
      sheet.shift(const Offset(0, -8)),
      _shadow..color = const Color.fromRGBO(60, 48, 24, .18),
    );
    canvas.drawRRect(sheet, _fill..color = rgb(_M.panel));
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, l.panelTop - 1, w, DfsLayout.panelR + 1));
    canvas.drawRRect(
      sheet,
      _stroke
        ..strokeWidth = DfsLayout.hair
        ..color = const Color.fromRGBO(255, 255, 255, .95),
    );
    canvas.restore();

    // the head row
    final x0 = l.innerLeft, x1 = l.innerLeft + l.inner;
    final rowY = l.panelTop + DfsLayout.top;
    final room = textPainter(
      _M.room,
      typeStyle(20, rgb(_M.ink), weight: FontWeight.w700, kerning: -.3),
    );
    room.paint(canvas, Offset(x0, rowY + (DfsLayout.headH - room.height) / 2));
    final state = textPainter(
      f.level == 0 ? 'Off' : 'Speed ${f.level}',
      typeStyle(15, rgb(_M.mute), weight: FontWeight.w500, tabular: true),
    );
    state.paint(
      canvas,
      Offset(x1 - state.width, rowY + (DfsLayout.headH - state.height) / 2),
    );

    _segmented(canvas, l, f);
    _stats(canvas, l, f.pose.speed);

    // the film's finger, tapping the control at each change
    if (!s.controller.reduced && f.filming) {
      final t = f.t;
      final a = _M.ghostOpacity(t) * .9;
      if (a > .001) {
        final c = Offset(
          l.picker.left + l.cell * (_M.ghostLevel(t) + .5),
          l.picker.center.dy,
        );
        final r = DfsLayout.dot / 2 * (1 - .16 * _M.ghostPressed(t));
        canvas.drawCircle(c, r, _fill..color = rgb(_M.green, .16 * a));
        canvas.drawCircle(
          c,
          r - .75 * (1 - .16 * _M.ghostPressed(t)),
          _stroke
            ..strokeWidth = 1.5 * (1 - .16 * _M.ghostPressed(t))
            ..color = rgb(_M.green, .34 * a),
        );
      }
    }
  }

  /// The system segmented control: a grey pill track, a white thumb that slides to the level.
  void _segmented(Canvas canvas, DfsLayout l, DfsFrame f) {
    const trackH = 32.0, inset = 2.0;
    final p = l.picker;
    final track = Rect.fromLTWH(
      p.left,
      p.center.dy - trackH / 2,
      p.width,
      trackH,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(track, const Radius.circular(trackH / 2)),
      _fill..color = const Color.fromRGBO(118, 118, 128, .12),
    );
    final thumb = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        track.left + l.cell * s.thumb + inset,
        track.top + inset,
        l.cell - inset * 2,
        trackH - inset * 2,
      ),
      const Radius.circular(trackH / 2 - inset),
    );
    canvas.drawRRect(
      thumb.shift(const Offset(0, 1)),
      _thumbShadow..color = const Color.fromRGBO(0, 0, 0, .1),
    );
    canvas.drawRRect(thumb, _fill..color = const Color(0xFFFFFFFF));
    for (var i = 0; i < 4; i++) {
      final t = textPainter(
        _M.levels[i],
        typeStyle(14, const Color(0xFF000000), weight: FontWeight.w500),
      );
      t.paint(
        canvas,
        Offset(
          p.left + l.cell * (i + .5) - t.width / 2,
          track.center.dy - t.height / 2,
        ),
      );
    }
  }

  void _stats(Canvas canvas, DfsLayout l, double speed) {
    final r = l.stats;
    final shape = RRect.fromRectAndRadius(r, const Radius.circular(16));
    canvas.drawRRect(shape, _fill..color = rgb(_M.card));
    canvas.drawRRect(
      shape.deflate(DfsLayout.hair / 2),
      _stroke
        ..strokeWidth = DfsLayout.hair
        ..color = rgb(_M.ink, .09),
    );
    final half = (r.width - DfsLayout.hair) / 2;
    canvas.drawRect(
      Rect.fromLTWH(r.left + half, r.center.dy - 20, DfsLayout.hair, 40),
      _fill..color = rgb(_M.ink, .09),
    );
    _reading(canvas, r.left, r.top, 'Motor', _M.rpmAt(speed), 'rpm');
    _reading(
      canvas,
      r.left + half + DfsLayout.hair,
      r.top,
      'Power',
      _M.wattsAt(speed),
      'W',
    );
  }

  void _reading(
    Canvas canvas,
    double x,
    double top,
    String label,
    int value,
    String unit,
  ) {
    final x0 = x + 16;
    final y0 = top + (DfsLayout.statsH - 52) / 2;
    final lp = textPainter(label, typeStyle(13, rgb(_M.mute)));
    lp.paint(canvas, Offset(x0, y0 + (18 - lp.height) / 2));
    final vp = textPainter(
      '$value',
      typeStyle(26, rgb(_M.ink), weight: FontWeight.w700, tabular: true),
    );
    final up = textPainter(unit, typeStyle(14, rgb(_M.mute)));
    final baseline =
        y0 +
        18 +
        (34 - vp.height) / 2 +
        vp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    paintBaseline(canvas, vp, x0, baseline);
    paintBaseline(canvas, up, x0 + math.max(76, vp.width) + 4, baseline);
  }

  /// Seven dashed currents across the screen, moving half a pattern per blade turn, as strong as the blades are fast.
  void _airflow(Canvas canvas, Size size, DfsLayout l, DfsPose pose) {
    final opacity = _M.clamp01(pose.speed / 3.2) * .34;
    if (opacity <= .001) return;
    final area = Size(size.width, l.stageH + 40);
    if (_flowSize != area) {
      _flowSize = area;
      _flowMetrics.clear();
      for (final line in _lines) {
        final p = Path();
        final y = area.height * line.$1, amp = line.$2, ph = line.$3;
        for (var i = 0; i <= 28; i++) {
          final k = i / 28;
          final px = -20 + (area.width + 40) * k;
          final py =
              y +
              amp * math.sin(k * math.pi * 2.2 + ph) +
              amp * .35 * math.sin(k * math.pi * 5.1 + ph * 1.7);
          i == 0 ? p.moveTo(px, py) : p.lineTo(px, py);
        }
        _flowMetrics.add(p.computeMetrics().first);
      }
    }
    const period = _M.flowPeriod;
    final phase = -(((pose.turns * _M.flowPerTurn) % 1) * period);
    final ph = (phase % period + period) % period;
    canvas
      ..save()
      ..clipRect(Offset.zero & area);
    _flow.color = rgb(_M.green, opacity);
    for (var i = 0; i < _lines.length; i++) {
      final m = _flowMetrics[i];
      final on = 26 * _lines[i].$4 + 8;
      // on where (s + ph) mod period < on
      for (var s0 = -ph; s0 < m.length; s0 += period) {
        final a = math.max(0.0, s0), b = math.min(m.length, s0 + on);
        if (b > a) canvas.drawPath(m.extractPath(a, b), _flow);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
