import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = GooeyRadialPickerMetrics;

/// A radial picker made of drops. A white disc in the middle shows the chosen mood large; the options sit round
/// it as small translucent circles with grey faces. The chosen one is opaque, in colour, and joined to the disc
/// by a neck. Dragging round the ring (or tapping an option) moves an orange marker: the neck lets go of the
/// circle it leaves and flows out to each circle the marker reaches, and the face in the middle shrinks to a dot
/// and pops back as the new one.
///
/// [autoPlay] follows an 8 s script (half a turn back, two single steps, the rest of the turn). A touch stops it;
/// 2 s after the finger lifts the marker sweeps back to [selection] and the script starts over. Reduce Motion:
/// no script, and every change is a jump.
class GooeyRadialPicker extends StatefulWidget {
  const GooeyRadialPicker({
    super.key,
    this.selection = 2,
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
  });

  /// The option chosen at first; autoplay comes back to it at the end of every loop.
  final int selection;
  final bool autoPlay;

  /// Freezes the script at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the option the marker reached.
  final ValueChanged<int>? onChange;

  static const double loop = GooeyRadialPickerMetrics.loop;
  static const options = GooeyRadialPickerMood.values;

  @override
  State<GooeyRadialPicker> createState() => GooeyRadialPickerState();
}

class GooeyRadialPickerState extends State<GooeyRadialPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  late GooeyRadialPickerSim sim = _fresh();
  GooeyRadialPickerSim? _preview;
  double? _previewAt;
  final _film = GooeyRadialPickerFilm();
  final _repaint = ValueNotifier(0);
  late final _painter = _GooeyPainter(this, _repaint);

  bool _playing = true, _holding = false;
  double _loopT = 0;
  double? _resumeAt, _restartAt;
  int? _pointer;
  int _selected = 0;

  int get _rest =>
      widget.selection.clamp(0, GooeyRadialPicker.options.length - 1);
  bool get _auto => widget.autoPlay && !reducedMotion;
  bool get playing => _playing;

  /// The simulation on screen (the frozen replay under previewTime).
  GooeyRadialPickerSim get shown {
    final t = widget.previewTime;
    if (t == null) return sim;
    final at = t % _K.loop;
    final p = _preview ??= _fresh();
    if (_previewAt != at) {
      GooeyRadialPickerFilm.replay(p, at);
      _previewAt = at;
    }
    return p;
  }

  GooeyRadialPickerSim _fresh() =>
      GooeyRadialPickerSim(GooeyRadialPicker.options.length, _rest);

  @override
  void initState() {
    super.initState();
    _selected = _rest;
    _playing = widget.autoPlay;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_playing && _auto ||
          _holding ||
          _resumeAt != null ||
          _restartAt != null ||
          !sim.resting);

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _playing = false;
      _resumeAt = _restartAt = null;
      sim.settle();
    } else if (widget.autoPlay && !_holding) {
      _restart(0);
    }
    _repaint.value++;
  }

  void _restart(double t) {
    _playing = true;
    _loopT = t;
    sim.home();
  }

  @override
  void onTick(double now, double dt) {
    if (_playing && _auto) {
      final before = _loopT;
      var after = before + dt;
      if (after >= _K.loop) {
        _film.fire(sim, before, _K.loop);
        after -= _K.loop;
        sim.home();
        _film.fire(sim, -1, after);
      } else {
        _film.fire(sim, before, after);
      }
      _loopT = after;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      sim.travelTo(_rest, _K.sweepTime);
      _restartAt = resume + _K.sweepTime;
    }
    final restart = _restartAt;
    if (restart != null && now >= restart) {
      _restartAt = null;
      _restart(0);
    }
    sim.advance(dt, still: reducedMotion);
    if (sim.hot != _selected) {
      _selected = sim.hot;
      if (_holding) HapticFeedback.selectionClick();
      widget.onChange?.call(_selected);
      setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(GooeyRadialPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selection != widget.selection) {
      sim = _fresh();
      _preview = null;
      _selected = _rest;
    }
    _previewAt = null;
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _takeOver() {
    _playing = false;
    _resumeAt = _restartAt = null;
  }

  void _step(int direction) {
    _takeOver();
    sim.travelBy(direction, _K.stepTime);
    if (_auto) _resumeAt = now + _K.resumeAfter;
    wake();
  }

  Offset _local(Offset p, Size size) =>
      p - Offset(size.width / 2, size.height / 2);

  void _down(PointerDownEvent e, Size size) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _holding = true;
    _takeOver();
    sim.point(_local(e.localPosition, size));
    wake();
  }

  void _move(PointerMoveEvent e, Size size) {
    if (e.pointer != _pointer) return;
    sim.point(_local(e.localPosition, size));
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    sim.release();
    _holding = false;
    if (_auto) _resumeAt = now + _K.resumeAfter;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final options = GooeyRadialPicker.options;
    final n = options.length;
    final live = widget.previewTime == null;
    return Center(
      child: SizedBox.square(
        dimension: _K.size,
        child: Semantics(
          label: 'Mood',
          value: options[_selected].title,
          increasedValue: options[(_selected + 1) % n].title,
          decreasedValue: options[(_selected - 1 + n) % n].title,
          onIncrease: live ? () => _step(1) : null,
          onDecrease: live ? () => _step(-1) : null,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _down(e, size),
                onPointerMove: (e) => _move(e, size),
                onPointerUp: _up,
                onPointerCancel: _up,
                child: CustomPaint(painter: _painter, size: size),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A face's colours: in colour, or the grey of an option that is not chosen.
class _Palette {
  const _Palette(this.fill, this.side, this.ink, this.cheek);
  final Color fill, side, ink;
  final Color? cheek;
}

const _color = _Palette(
  Color(0xFFFBDD2E),
  Color(0xFFF2B03A),
  Color(0xFF4A3A2A),
  Color(0xFFF79E86),
);
const _grey = _Palette(
  Color(0xFFC9CDD2),
  Color(0xFFAEB2B8),
  Color(0xFF8E9399),
  null,
);

class _GooeyPainter extends CustomPainter {
  _GooeyPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final GooeyRadialPickerState state;
  final _fill = Paint();
  final _pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _marker = Paint()
    ..style = PaintingStyle.stroke
    ..color = rgb(0xF2B45A, .8);
  final _layer = Paint();
  final _shadow = Paint()
    ..imageFilter = ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8)
    ..colorFilter = ColorFilter.mode(rgb(0x8FA3B5, .45), BlendMode.srcIn);
  final _path = Path();
  final _cx = List<double>.filled(8, 0), _cy = List<double>.filled(8, 0);

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.shown;
    final n = f.count;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    final disc = _K.disc + f.bump;
    for (var i = 0; i < n; i++) {
      final a = i / n * 2 * math.pi - math.pi / 2;
      final r = _K.ring - _K.reach * f.pull[i].clamp(0.0, 1.2);
      _cx[i] = math.cos(a) * r;
      _cy[i] = math.sin(a) * r;
    }
    _fill.color = const Color(0xFFFFFFFF).withValues(alpha: .55);
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(Offset(_cx[i], _cy[i]), _K.dot, _fill);
    }

    // The disc, the necks and the circles they hold are one shape with one shadow.
    const reach = _K.size / 2 + _K.bleed;
    final bounds = Rect.fromLTRB(-reach, -reach, reach, reach);
    canvas.saveLayer(bounds, _shadow);
    canvas.translate(12, 16);
    _lifted(canvas, f, disc);
    canvas.restore();
    _lifted(canvas, f, disc);

    for (var i = 0; i < n; i++) {
      _face(
        canvas,
        GooeyRadialPicker.options[i],
        _cx[i],
        _cy[i],
        _K.small,
        clamp01(f.pull[i]),
      );
    }
    if (f.face > .03)
      _face(
        canvas,
        GooeyRadialPicker.options[f.shown],
        0,
        0,
        _K.large * f.face,
        1,
      );

    _pill(canvas, f);
    canvas.restore();
  }

  void _lifted(Canvas canvas, GooeyRadialPickerSim f, double disc) {
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawCircle(Offset.zero, disc, _fill);
    for (var i = 0; i < f.count; i++) {
      if (f.pull[i] <= .02) continue;
      if (_neck(disc, _cx[i], _cy[i], _K.dot, .5 * math.min(f.pull[i], 1.3))) {
        _fill.color = const Color(0xFFFFFFFF);
        canvas.drawPath(_path, _fill);
      }
      _fill.color = const Color(
        0xFFFFFFFF,
      ).withValues(alpha: clamp01(f.pull[i] * 2.5));
      canvas.drawCircle(Offset(_cx[i], _cy[i]), _K.dot, _fill);
    }
  }

  /// The bridge between a circle of radius [r1] at the origin and one of radius [r2] at (x2, y2), into [_path].
  bool _neck(double r1, double x2, double y2, double r2, double v) {
    final d = math.sqrt(x2 * x2 + y2 * y2);
    if (!(d > (r1 - r2).abs()) || v <= 0) return false;
    final overlap = d < r1 + r2;
    final u1 = overlap
        ? math.acos((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d))
        : 0.0;
    final u2 = overlap
        ? math.acos((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d))
        : 0.0;
    final base = math.atan2(y2, x2);
    final spread = math.acos((r1 - r2) / d);
    final a1 = base + u1 + (spread - u1) * v;
    final a2 = base - u1 - (spread - u1) * v;
    final a3 = base + math.pi - u2 - (math.pi - u2 - spread) * v;
    final a4 = base - math.pi + u2 + (math.pi - u2 - spread) * v;
    final p1x = math.cos(a1) * r1, p1y = math.sin(a1) * r1;
    final p2x = math.cos(a2) * r1, p2y = math.sin(a2) * r1;
    final p3x = x2 + math.cos(a3) * r2, p3y = y2 + math.sin(a3) * r2;
    final p4x = x2 + math.cos(a4) * r2, p4y = y2 + math.sin(a4) * r2;
    final span = math.sqrt(
      (p1x - p3x) * (p1x - p3x) + (p1y - p3y) * (p1y - p3y),
    );
    final handle =
        math.min(v * 2.4, span / (r1 + r2)) * math.min(1, d * 2 / (r1 + r2));
    final h1 = r1 * handle, h2 = r2 * handle;
    _path
      ..reset()
      ..moveTo(p1x, p1y)
      ..cubicTo(
        p1x + math.cos(a1 - math.pi / 2) * h1,
        p1y + math.sin(a1 - math.pi / 2) * h1,
        p3x + math.cos(a3 + math.pi / 2) * h2,
        p3y + math.sin(a3 + math.pi / 2) * h2,
        p3x,
        p3y,
      )
      ..lineTo(p4x, p4y)
      ..cubicTo(
        p4x + math.cos(a4 - math.pi / 2) * h2,
        p4y + math.sin(a4 - math.pi / 2) * h2,
        p2x + math.cos(a2 + math.pi / 2) * h1,
        p2y + math.sin(a2 + math.pi / 2) * h1,
        p2x,
        p2y,
      )
      ..close();
    return true;
  }

  /// The marker: a ring at rest, stretched into a pill between its tail and its head as it moves.
  void _pill(Canvas canvas, GooeyRadialPickerSim f) {
    final tx = f.lagX, ty = f.lagY, hx = f.leadX, hy = f.leadY;
    final length = math.sqrt((hx - tx) * (hx - tx) + (hy - ty) * (hy - ty));
    final line =
        _K.markerLine + (_K.marker - _K.markerLine) * clamp01(length / 26);
    final r = _K.marker - line / 2;
    final ux = length > .01 ? (hx - tx) / length : 1.0,
        uy = length > .01 ? (hy - ty) / length : 0.0;
    final k = .5523 * r;
    _ux = ux;
    _uy = uy;
    _path
      ..reset()
      ..moveTo(_x(tx, 0, r), _y(ty, 0, r))
      ..lineTo(_x(hx, 0, r), _y(hy, 0, r))
      ..cubicTo(
        _x(hx, k, r),
        _y(hy, k, r),
        _x(hx, r, k),
        _y(hy, r, k),
        _x(hx, r, 0),
        _y(hy, r, 0),
      )
      ..cubicTo(
        _x(hx, r, -k),
        _y(hy, r, -k),
        _x(hx, k, -r),
        _y(hy, k, -r),
        _x(hx, 0, -r),
        _y(hy, 0, -r),
      )
      ..lineTo(_x(tx, 0, -r), _y(ty, 0, -r))
      ..cubicTo(
        _x(tx, -k, -r),
        _y(ty, -k, -r),
        _x(tx, -r, -k),
        _y(ty, -r, -k),
        _x(tx, -r, 0),
        _y(ty, -r, 0),
      )
      ..cubicTo(
        _x(tx, -r, k),
        _y(ty, -r, k),
        _x(tx, -k, r),
        _y(ty, -k, r),
        _x(tx, 0, r),
        _y(ty, 0, r),
      )
      ..close();
    canvas.drawPath(_path, _marker..strokeWidth = line);
  }

  /// A mood's face: grey under, colour over at [tint].
  void _face(
    Canvas canvas,
    GooeyRadialPickerMood mood,
    double x,
    double y,
    double r,
    double tint,
  ) {
    if (tint < .99) _drawFace(canvas, mood, x, y, r, _grey);
    if (tint > .01) {
      if (tint >= .99) {
        _drawFace(canvas, mood, x, y, r, _color);
      } else {
        final box = Rect.fromCircle(center: Offset(x, y), radius: r * 1.2);
        canvas.saveLayer(
          box,
          _layer..color = Color.fromRGBO(255, 255, 255, tint),
        );
        _drawFace(canvas, mood, x, y, r, _color);
        canvas.restore();
      }
    }
  }

  void _drawFace(
    Canvas canvas,
    GooeyRadialPickerMood mood,
    double cx,
    double cy,
    double r,
    _Palette palette,
  ) {
    _fx = cx;
    _fy = cy;
    _fr = r;
    canvas.drawCircle(
      Offset(_px(.07), _py(.09)),
      r,
      _fill..color = palette.side,
    );
    canvas.drawCircle(Offset(cx, cy), r, _fill..color = palette.fill);
    final cheek = palette.cheek;
    final cheeks =
        mood == GooeyRadialPickerMood.happy ||
        mood == GooeyRadialPickerMood.calm ||
        mood == GooeyRadialPickerMood.playful;
    if (cheeks && cheek != null) {
      _fill.color = cheek;
      canvas.drawCircle(Offset(_px(-.6), _py(.2)), .14 * r, _fill);
      canvas.drawCircle(Offset(_px(.6), _py(.2)), .14 * r, _fill);
    }
    _pen
      ..color = palette.ink
      ..strokeWidth = .1 * r;
    _fill.color = palette.ink;
    // Eyes: 0 dot, 1 up, 2 down, 3 line.
    final (left, right) = switch (mood) {
      GooeyRadialPickerMood.joyful => (1, 1),
      GooeyRadialPickerMood.calm => (2, 2),
      GooeyRadialPickerMood.playful => (0, 1),
      GooeyRadialPickerMood.sleepy => (3, 3),
      _ => (0, 0),
    };
    for (var side = 0; side < 2; side++) {
      final eye = side == 0 ? left : right;
      final x = side == 0 ? -.34 : .34;
      const y = -.14;
      _path.reset();
      switch (eye) {
        case 0:
          canvas.drawCircle(Offset(_px(x), _py(y)), .11 * r, _fill);
          continue;
        case 1:
          _path
            ..moveTo(_px(x - .15), _py(y + .06))
            ..quadraticBezierTo(
              _px(x),
              _py(y - .2),
              _px(x + .15),
              _py(y + .06),
            );
        case 2:
          _path
            ..moveTo(_px(x - .15), _py(y - .04))
            ..quadraticBezierTo(
              _px(x),
              _py(y + .2),
              _px(x + .15),
              _py(y - .04),
            );
        default:
          _path
            ..moveTo(_px(x - .14), _py(y))
            ..lineTo(_px(x + .14), _py(y));
      }
      canvas.drawPath(_path, _pen);
    }
    _path.reset();
    switch (mood) {
      case GooeyRadialPickerMood.happy || GooeyRadialPickerMood.calm:
        _path
          ..moveTo(_px(-.28), _py(.26))
          ..quadraticBezierTo(_px(0), _py(.6), _px(.28), _py(.26));
      case GooeyRadialPickerMood.joyful || GooeyRadialPickerMood.playful:
        _path
          ..moveTo(_px(-.34), _py(.24))
          ..lineTo(_px(.34), _py(.24))
          ..cubicTo(_px(.32), _py(.7), _px(-.32), _py(.7), _px(-.34), _py(.24))
          ..close();
        canvas.drawPath(_path, _fill);
      case GooeyRadialPickerMood.surprised:
        canvas.drawOval(
          Rect.fromLTWH(cx - .14 * r, cy + .22 * r, .28 * r, .36 * r),
          _fill,
        );
        return;
      case GooeyRadialPickerMood.unsure:
        _path
          ..moveTo(_px(-.22), _py(.46))
          ..lineTo(_px(.22), _py(.34));
      case GooeyRadialPickerMood.sad:
        _path
          ..moveTo(_px(-.26), _py(.5))
          ..quadraticBezierTo(_px(0), _py(.22), _px(.26), _py(.5));
      case GooeyRadialPickerMood.sleepy:
        _path
          ..moveTo(_px(-.2), _py(.4))
          ..lineTo(_px(.2), _py(.4));
    }
    canvas.drawPath(_path, _pen);
  }

  double _fx = 0, _fy = 0, _fr = 1, _ux = 1, _uy = 0;
  double _px(double u) => _fx + u * _fr;
  double _py(double v) => _fy + v * _fr;
  double _x(double p, double along, double across) =>
      p + _ux * along - _uy * across;
  double _y(double p, double along, double across) =>
      p + _uy * along + _ux * across;

  @override
  bool shouldRepaint(_GooeyPainter oldDelegate) => false;
}
