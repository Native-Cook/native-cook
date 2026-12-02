import 'dart:math' as math;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = CameraModeArcDialMetrics;

/// How a mode is drawn on the ring.
enum CameraModeArcDialMarkKind {
  /// A tulip, for close-ups.
  macro,

  /// Two peaks and a sun.
  landscape,

  /// A word in an outlined capsule.
  capsule,

  /// A letter on a white disc.
  disc,

  /// Bare monospaced text.
  plain,
}

class CameraModeArcDialMode {
  const CameraModeArcDialMode(this.kind, this.name, [this.text = '']);

  final CameraModeArcDialMarkKind kind;

  /// The word or letter of a capsule, disc or plain mark.
  final String text;

  /// Shown in the middle of the dial while the mode is under the index.
  final String name;

  static const samples = [
    CameraModeArcDialMode(CameraModeArcDialMarkKind.macro, 'Macro'),
    CameraModeArcDialMode(CameraModeArcDialMarkKind.landscape, 'Landscape'),
    CameraModeArcDialMode(CameraModeArcDialMarkKind.capsule, 'Auto', 'AUTO'),
    CameraModeArcDialMode(CameraModeArcDialMarkKind.disc, 'Program', 'P'),
    CameraModeArcDialMode(
      CameraModeArcDialMarkKind.disc,
      'Shutter priority',
      'S',
    ),
    CameraModeArcDialMode(
      CameraModeArcDialMarkKind.disc,
      'Aperture priority',
      'A',
    ),
    CameraModeArcDialMode(CameraModeArcDialMarkKind.disc, 'Manual', 'M'),
    CameraModeArcDialMode(CameraModeArcDialMarkKind.plain, 'Custom 1', 'C1'),
    CameraModeArcDialMode(CameraModeArcDialMarkKind.plain, 'Custom 2', 'C2'),
    CameraModeArcDialMode(CameraModeArcDialMarkKind.plain, 'Custom 3', 'C3'),
  ];
}

/// The top of a camera's mode dial, drawn flat: a fixed half circle of ticks with a long index at 12 o'clock, and
/// inside it a ring of mode marks that turns in clicks. Dragging around the centre turns the ring, a flick carries it
/// on, and it always settles with one mark under the index; tapping a mark brings it there. The mode's name shows in
/// the middle.
///
/// [autoPlay] rests on AUTO, clicks through the next seven modes and sweeps back, in an 8 s loop; 2 s after a touch
/// it turns back to AUTO and starts over. Reduce Motion: the ring jumps, nothing kicks.
class CameraModeArcDial extends StatefulWidget {
  const CameraModeArcDial({
    super.key,
    this.modes = CameraModeArcDialMode.samples,
    this.initial = 2,
    this.label = 'MODE',
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
  });

  /// The modes, in the order they sit on the ring (clockwise).
  final List<CameraModeArcDialMode> modes;

  /// Index of the mode under the index at first, and where [autoPlay] rests.
  final int initial;

  /// The small label over the mode's name.
  final String label;
  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the mode the ring settles on.
  final ValueChanged<int>? onChange;

  static const double loop = _K.loop;

  @override
  State<CameraModeArcDial> createState() => _CameraModeArcDialState();
}

class _CameraModeArcDialState extends State<CameraModeArcDial>
    with SingleTickerProviderStateMixin, EngineClock {
  late CameraModeArcDialModel _model = _make();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  int? _pointer;
  Offset _start = Offset.zero;
  VelocityTracker? _tracker;
  int _announced = -1;

  /// The model, for tests.
  CameraModeArcDialModel get model => _model;

  bool get _preview => widget.previewTime != null;

  CameraModeArcDialModel _make() => CameraModeArcDialModel(
    count: widget.modes.length,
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
      _model = CameraModeArcDialModel.filmAt(
        preview,
        count: widget.modes.length,
        initial: widget.initial,
      );
    } else {
      final m = _model;
      for (var i = 0; i < m.felt; i++) {
        HapticFeedback.selectionClick();
      }
      m.felt = 0;
      final onChange = widget.onChange;
      if (onChange != null) {
        for (final i in m.changes) {
          onChange(i);
        }
      }
      m.changes.clear();
    }
    if (_model.selected != _announced) {
      _announced = _model.selected;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks)
        setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(CameraModeArcDial old) {
    super.didUpdateWidget(old);
    if (old.modes.length != widget.modes.length ||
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

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _model.dragStart(e.localPosition.dx, e.localPosition.dy);
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final p = e.localPosition;
    _model.dragTo(p.dx, p.dy, (p - _start).distance);
    _present();
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition,
        v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
    _model.dragEnd(p.dx, p.dy, v.dx, v.dy, (p - _start).distance);
    _tracker = null;
    _present();
    wake();
  }

  void _step(int by) {
    _model
      ..touch()
      ..select(_model.selected + by);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final m = _model, modes = widget.modes;
    String name(int i) => i >= 0 && i < modes.length ? modes[i].name : '';
    return Semantics(
      container: true,
      label: widget.label,
      value: name(m.selected),
      increasedValue: m.selected < m.last ? name(m.selected + 1) : null,
      decreasedValue: m.selected > 0 ? name(m.selected - 1) : null,
      onIncrease: m.selected < m.last ? () => _step(1) : null,
      onDecrease: m.selected > 0 ? () => _step(-1) : null,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: SizedBox(
          width: _K.width,
          height: _K.height,
          child: CustomPaint(painter: _painter),
        ),
      ),
    );
  }
}

const _mono = '.AppleSystemUIFontMonospaced';

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _CameraModeArcDialState state;
  final _ticks = Path(), _layer = Paint(), _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _label = typeStyle(
    9.5,
    const Color(0x73FFFFFF),
    weight: FontWeight.w600,
    kerning: 2,
  );

  /// White text styles by quantised alpha (1/64), so a dimming mark lays nothing out after the first time.
  final _styles = <int, TextStyle>{};

  TextStyle _white(int kind, double alpha) {
    final a = (alpha * 64).round().clamp(0, 64);
    return _styles[kind * 100 + a] ??= switch (kind) {
      0 => typeStyle(
        11,
        Color.fromRGBO(255, 255, 255, a / 64),
        weight: FontWeight.w800,
        kerning: .4,
      ),
      1 => typeStyle(
        13,
        Color.fromRGBO(255, 255, 255, a / 64),
        weight: FontWeight.w700,
        family: _mono,
      ).copyWith(fontFamilyFallback: const ['Menlo', 'Courier']),
      _ => typeStyle(
        15,
        Color.fromRGBO(255, 255, 255, a / 64),
        weight: FontWeight.w600,
      ),
    };
  }

  final _disc = typeStyle(14, const Color(0xFF000000), weight: FontWeight.w700);

  static final _tulip = () {
    final p = Path()
      ..moveTo(-6.5, -10.5)
      ..lineTo(-3.25, -7.5)
      ..lineTo(0, -10.5)
      ..lineTo(3.25, -7.5)
      ..lineTo(6.5, -10.5)
      ..lineTo(6.5, -4.5)
      ..arcTo(
        Rect.fromCircle(center: const Offset(0, -4.5), radius: 6.5),
        0,
        math.pi,
        false,
      )
      ..close()
      ..addRect(const Rect.fromLTWH(-1, 1.5, 2, 10));
    for (final side in const [-1.0, 1.0]) {
      p
        ..moveTo(0, 11.5)
        ..quadraticBezierTo(side * 9, 11.5, side * 9, 3.5)
        ..quadraticBezierTo(side * 2, 5.5, 0, 11.5)
        ..close();
    }
    return p;
  }();

  static final _peaks = Path()
    ..moveTo(-11, 9)
    ..lineTo(-3.5, -8)
    ..lineTo(4, 9)
    ..close()
    ..moveTo(1.5, 9)
    ..lineTo(6.5, 0)
    ..lineTo(11.5, 9)
    ..close()
    ..addOval(const Rect.fromLTWH(5.4, -9, 5.2, 5.2));

  static Offset _point(double angle, double radius) => Offset(
    _K.centerX + radius * math.sin(angle),
    _K.centerY - radius * math.cos(angle),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final m = state._model, modes = state.widget.modes, now = m.now;
    final turn = m.turn.value(now), kick = m.kick.value(now);

    // The fixed half circle of ticks; the one at 12 o'clock is the index.
    if (_ticks.getBounds().isEmpty) {
      for (var i = 0; i < _K.ticks; i++) {
        if (i == _K.ticks ~/ 2) continue;
        final a = (-90 + 180 * i / (_K.ticks - 1)) * math.pi / 180;
        final from = _point(a, _K.radius - _K.tick), to = _point(a, _K.radius);
        _ticks
          ..moveTo(from.dx, from.dy)
          ..lineTo(to.dx, to.dy);
      }
    }
    _stroke
      ..color = const Color(0xE6FFFFFF)
      ..strokeWidth = 1.5;
    canvas.drawPath(_ticks, _stroke);
    _stroke
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 1.5 + .5 * kick;
    canvas.drawLine(
      const Offset(_K.centerX, _K.centerY - _K.radius + _K.index),
      Offset(_K.centerX, _K.centerY - _K.radius - _K.kick * kick),
      _stroke,
    );

    for (var i = 0; i < modes.length; i++) {
      _mark(canvas, modes[i], i - turn);
    }

    // The label and the mode's name, in the middle of the ring.
    final label = textPainter(state.widget.label, _label);
    label.paint(
      canvas,
      Offset(_K.centerX - label.width / 2, _K.centerY - 11 - label.height / 2),
    );
    final fade = clamp01((now - m.captionAt) / _K.captionFade);
    if (fade < 1 && m.captionWas >= 0 && m.captionWas < modes.length)
      _caption(canvas, modes[m.captionWas].name, 1 - fade);
    if (m.caption >= 0 && m.caption < modes.length)
      _caption(canvas, modes[m.caption].name, fade);
  }

  void _caption(Canvas canvas, String name, double alpha) {
    if (alpha <= .008) return;
    final p = textPainter(name, _white(2, alpha));
    p.paint(
      canvas,
      Offset(_K.centerX - p.width / 2, _K.centerY + 7 - p.height / 2),
    );
  }

  /// One mode's mark, [away] marks clockwise of the index. Its top points along the ring, so it stands upright at
  /// 9 o'clock and reads top to bottom under the index.
  void _mark(Canvas canvas, CameraModeArcDialMode mode, double away) {
    final degrees = away * _K.step;
    if (degrees.abs() >= 200) return;
    final near = math.max(0.0, 1 - away.abs());
    // Marks more than one place from the index dim a little, down to 60% four places away.
    final alpha = 1 - .4 * clamp01((away.abs() - 1) / 3);
    final center = _point(degrees * math.pi / 180, _K.ring);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate((degrees + 90) * math.pi / 180)
      ..scale(1 + _K.grow * near);
    switch (mode.kind) {
      case CameraModeArcDialMarkKind.macro:
        _fill.color = Color.fromRGBO(255, 255, 255, alpha);
        canvas.drawPath(_tulip, _fill);
      case CameraModeArcDialMarkKind.landscape:
        _fill.color = Color.fromRGBO(255, 255, 255, alpha);
        canvas.drawPath(_peaks, _fill);
      case CameraModeArcDialMarkKind.capsule:
        const w = _K.capsuleW - 1.5, h = _K.capsuleH - 1.5;
        _stroke
          ..color = Color.fromRGBO(255, 255, 255, alpha)
          ..strokeWidth = 1.5;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: w, height: h),
            const Radius.circular(h / 2),
          ),
          _stroke,
        );
        final p = textPainter(mode.text, _white(0, alpha));
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
      case CameraModeArcDialMarkKind.disc:
        // The black letter must not show the disc through it: a dimmed disc is one layer.
        final layered = alpha < .996;
        if (layered) {
          _layer.color = Color.fromRGBO(0, 0, 0, alpha);
          canvas.saveLayer(
            Rect.fromCircle(center: Offset.zero, radius: _K.disc / 2 + 1),
            _layer,
          );
        }
        _fill.color = const Color(0xFFFFFFFF);
        canvas.drawCircle(Offset.zero, _K.disc / 2, _fill);
        final p = textPainter(mode.text, _disc);
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
        if (layered) canvas.restore();
      case CameraModeArcDialMarkKind.plain:
        final p = textPainter(mode.text, _white(1, alpha));
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Painter old) => false;
}
