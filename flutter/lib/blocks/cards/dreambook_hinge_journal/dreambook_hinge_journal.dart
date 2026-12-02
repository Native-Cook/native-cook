import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _Pose = DreambookHingeJournalPose;
typedef _M = DreambookHingeJournalMotion;

/// A clothbound dream journal ("Night Atlas") that opens at its spine, grows into a reading page,
/// goes full screen as a writing page, and folds shut again. Drag the book left to unfold it (it
/// snaps open or shut on release), tap it to look closer; Write and Reflect open the writing page,
/// the cross closes it. 2 s after the last touch the journal settles back and the film restarts.
class DreambookHingeJournal extends StatefulWidget {
  const DreambookHingeJournal({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [DreambookHingeJournalMotion.loop]).
  final double? previewTime;

  @override
  State<DreambookHingeJournal> createState() => DreambookHingeJournalState();
}

class DreambookHingeJournalState extends State<DreambookHingeJournal>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _DreambookHingeJournalPainter(this, _repaint);
  final mesh = DreambookHingeJournalMesh();
  _Pose pose = _Pose.rest;

  double? _lastTouch;
  double _transitionStarted = -100, _releaseVelocity = 0, _lastHaptic = -100;
  _Pose _from = _Pose.rest,
      _to = _Pose.rest,
      _held = _Pose.rest,
      _dragStart = _Pose.rest;
  bool dragging = false, reflected = false, _crossedOpen = false;

  int? _pointer;
  Offset _down = Offset.zero, _translation = Offset.zero;
  VelocityTracker? _velocity;
  String? _button;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _sync();
  }

  void _fontsChanged() {
    _painter.art.drop();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.art.drop();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DreambookHingeJournal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _sync();

  double? get _touchAge => _lastTouch == null ? null : now - _lastTouch!;

  @override
  bool get moving {
    if (widget.previewTime != null || reducedMotion) return false;
    final age = _touchAge;
    return widget.autoPlay || dragging || (age != null && age < 2.65);
  }

  @override
  void onTick(double now, double dt) => _sync();

  /// The pose now, as the reference's `currentPose(at:)`.
  _Pose _currentPose() {
    final preview = widget.previewTime;
    if (preview != null)
      return reducedMotion ? _Pose.reduced : _M.loopPose(preview);
    if (reducedMotion) return _Pose.reduced;
    if (dragging) return _held;
    final age = _touchAge;
    if (age != null && age < 2.6) {
      final shown = _Pose.transition(
        _from,
        _to,
        math.max(0, now - _transitionStarted),
        _releaseVelocity,
      );
      final rest = _Pose.rest..closing = 1;
      return shown.blend(rest, dhjEase((age - 2) / .6));
    }
    if (!widget.autoPlay) return _Pose.rest;
    return _M.loopPose(age == null ? now : age - 2.6);
  }

  void _sync() {
    pose = _currentPose();
    mesh.update(pose);
    _repaint.value++;
  }

  void _haptic() {
    if (now - _lastHaptic <= .16) return;
    _lastHaptic = now;
    HapticFeedback.lightImpact();
  }

  void _animate(_Pose target, {_Pose? from, bool keepVelocity = false}) {
    _from = from ?? _currentPose();
    _to = target;
    _transitionStarted = now;
    _lastTouch = now;
    if (!keepVelocity) _releaseVelocity = 0;
    _haptic();
    wake();
    _sync();
  }

  /// Tap on the book: open it, or switch between the reading and writing pages.
  void togglePage([_Pose? supplied]) {
    final shown = supplied ?? _currentPose();
    if (reducedMotion) {
      reflected = !reflected;
      _animate(_Pose.reading);
    } else if (shown.openness < .5) {
      _animate(_Pose.reading, from: shown);
    } else {
      _animate(shown.fullscreen > .5 ? _Pose.reading : _Pose.full, from: shown);
    }
  }

  void write() {
    if (reducedMotion) reflected = !reflected;
    _animate(_Pose.full);
  }

  void reflect() {
    reflected = !reflected;
    _animate(_Pose.full);
  }

  void closePage() => _animate(_Pose.reading);

  // MARK: pointers (stage coordinates: the 393 x 852 design, scaled to fit and centred)

  Offset _toStage(Offset p) {
    final size = (context.findRenderObject() as RenderBox).size;
    final s = math.min(size.width / 393, size.height / 852);
    return Offset(
      (p.dx - (size.width - 393 * s) / 2) / s,
      (p.dy - (size.height - 852 * s) / 2) / s,
    );
  }

  static Rect closeRect = const Rect.fromLTWH(333, 62, 44, 44);
  Rect get buttonsRect =>
      Rect.fromLTWH(30, 720 + 120 * (1 - pose.header), 333, 94);

  bool _onBook(Offset p) {
    final path = Path()..fillType = PathFillType.nonZero;
    void add(Float64List points) {
      path.moveTo(points[0], points[1]);
      for (var i = 2; i < points.length; i += 2) {
        path.lineTo(points[i], points[i + 1]);
      }
      path.close();
    }

    if (mesh.paperAlpha > .01) add(mesh.paper);
    if (mesh.coverAlpha > .01) add(mesh.cover);
    return path.contains(p);
  }

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = _toStage(event.localPosition);
    _button = null;
    if (pose.fullscreen > .4 && closeRect.contains(p)) {
      _button = 'close';
    } else if (pose.header > .45 && buttonsRect.contains(p)) {
      _button = p.dx < 196.5 ? 'write' : 'reflect';
    } else if (!_onBook(p)) {
      return;
    }
    _pointer = event.pointer;
    _down = event.localPosition;
    _translation = Offset.zero;
    if (_button != null) return;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
    _dragStart = _currentPose();
    _held = _dragStart;
    _crossedOpen = _dragStart.openness > .86;
    dragging = true;
    _dragChanged();
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _translation = (event.localPosition - _down) / _stageScale;
    if (_button != null) return;
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    _dragChanged();
  }

  double get _stageScale {
    final size = (context.findRenderObject() as RenderBox).size;
    return math.min(size.width / 393, size.height / 852);
  }

  void _dragChanged() {
    _lastTouch = now;
    wake();
    if (reducedMotion) return;
    final d = _translation;
    final start = _dragStart;
    final openness = _M.rubberBand(start.openness - d.dx / 180);
    final activation = dhjEase(d.dx.abs() / 24);
    final expanded = dhjEase((openness - .66) / .34);
    final held = _Pose.manual(
      openness: openness,
      expansion: start.expansion + (expanded - start.expansion) * activation,
      fullscreen: start.fullscreen * (1 - activation),
      extraAngle: (d.dy * .035).clamp(-4.0, 4.0),
    );
    held
      ..closing = start.closing
      ..header = start.header + (held.header - start.header) * activation
      ..calendar =
          start.calendar + (held.calendar - start.calendar) * activation
      ..angle = start.angle + (held.angle - start.angle) * activation
      ..lift = start.lift + (held.lift - start.lift) * activation
      ..scale = start.scale + (1 - start.scale) * activation;
    _held = held;
    if (openness > .86 && !_crossedOpen) {
      _crossedOpen = true;
      _haptic();
    }
    if (openness < .08 && _crossedOpen) {
      _crossedOpen = false;
      _haptic();
    }
    _sync();
  }

  void _pointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final button = _button;
    if (button != null) {
      _button = null;
      final p = _toStage(event.localPosition);
      if (button == 'close' && closeRect.contains(p)) closePage();
      if (button != 'close' && buttonsRect.contains(p))
        button == 'write' ? write() : reflect();
      return;
    }
    dragging = false;
    final d = _translation;
    if (d.distance < 6) {
      togglePage(_held);
      return;
    }
    final vx = (_velocity?.getVelocity().pixelsPerSecond.dx ?? 0) / _stageScale;
    final projected = _held.openness - vx * .0008;
    _releaseVelocity = (-vx / 180).clamp(-2.0, 2.0);
    _animate(
      projected > .5 ? _Pose.reading : _Pose.rest,
      from: _held,
      keepVelocity: true,
    );
  }

  void _pointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _button = null;
    if (dragging) {
      dragging = false;
      _animate(_held.openness > .5 ? _Pose.reading : _Pose.rest, from: _held);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: pose.openness < .5 ? 'Night Atlas journal' : 'Dream journal page',
    value: pose.openness < .5 ? 'Closed' : 'Open',
    hint: 'Drag left to unfold the journal, or tap to look closer',
    onTap: togglePage,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _pointerDown,
      onPointerMove: _pointerMove,
      onPointerUp: _pointerUp,
      onPointerCancel: _pointerCancel,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(child: CustomPaint(painter: _painter)),
          Semantics(
            button: true,
            label: 'Write',
            onTap: write,
            child: const SizedBox.shrink(),
          ),
          Semantics(
            button: true,
            label: 'Reflect',
            onTap: reflect,
            child: const SizedBox.shrink(),
          ),
          if (pose.fullscreen > .4)
            Semantics(
              button: true,
              label: 'Close writing page',
              onTap: closePage,
              child: const SizedBox.shrink(),
            ),
        ],
      ),
    ),
  );
}

class _DreambookHingeJournalPainter extends CustomPainter {
  _DreambookHingeJournalPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final DreambookHingeJournalState state;
  final art = DreambookHingeJournalArt();

  static const _upper = [0, 1, 2, 5],
      _lower = [5, 2, 3, 4],
      _quad = [0, 1, 2, 3];
  final _matrix = Float64List(16);
  final _outline = Path();
  final _layer = Paint();
  final _fill = Paint();
  final _ambient = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26);
  final _contact = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
  final _coverShadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);
  final _crease = Paint()..style = PaintingStyle.stroke;
  final _sheen = Paint()
    ..shader = LinearGradient(
      colors: [rgb(0xFFFFFF, 0), rgb(0xFFFFFF, .10), rgb(0xFFFFFF, 0)],
    ).createShader(const Rect.fromLTWH(0, 0, 105, 352));

  bool _fade(Canvas canvas, Rect bounds, double alpha) {
    if (alpha >= 1) return false;
    _layer.color = Color.fromRGBO(255, 255, 255, alpha);
    canvas.saveLayer(bounds, _layer);
    return true;
  }

  void _path(Float64List points) {
    _outline
      ..reset()
      ..moveTo(points[0], points[1]);
    for (var i = 2; i < points.length; i += 2) {
      _outline.lineTo(points[i], points[i + 1]);
    }
    _outline.close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    art.prepare();
    final pose = state.pose, mesh = state.mesh;
    final q = pose.fullscreen;
    final s = math.min(size.width / 393, size.height / 852);
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x2A2629));
    canvas.save();
    canvas.translate((size.width - 393 * s) / 2, (size.height - 852 * s) / 2);
    canvas.scale(s);
    const stage = Rect.fromLTWH(0, 0, 393, 852);
    canvas.clipRect(stage);
    canvas.drawPicture(art.background!);

    // Header.
    if (q < 1) {
      final faded = _fade(canvas, const Rect.fromLTWH(0, 0, 393, 205), 1 - q);
      canvas.drawPicture(art.headerRow!);
      final welcome = dhjEase((pose.header - .45) / .55);
      if (welcome > 0) {
        final f = _fade(canvas, const Rect.fromLTWH(24, 102, 345, 80), welcome);
        final text = textPainter(
          'Give your dreams\na place to stay.',
          dhjSerifStyle(31, 0xDEDCDE, lineHeight: 36.2),
          width: 345,
          align: TextAlign.center,
        );
        text.paint(canvas, Offset(24, 142 - text.height / 2));
        if (f) canvas.restore();
      }
      final pages = 1 - dhjEase(pose.header / .55);
      if (pages > 0) {
        final f = _fade(canvas, const Rect.fromLTWH(24, 101, 345, 40), pages);
        final text = textPainter(
          'Pages from the night',
          dhjSerifStyle(26, 0xDEDCDE),
        );
        text.paint(
          canvas,
          Offset(196.5 - text.width / 2, 121 - text.height / 2),
        );
        if (f) canvas.restore();
      }
      if (faded) canvas.restore();
    }

    _paintBook(canvas, pose, mesh);

    // Calendar.
    final calendar = pose.calendar * (1 - q);
    if (calendar > 0) {
      final f = _fade(canvas, const Rect.fromLTWH(10, 711, 373, 132), calendar);
      canvas.drawPicture(art.calendar!);
      if (f) canvas.restore();
    }

    // Footer.
    if (pose.header > 0) {
      final f = _fade(canvas, stage, pose.header);
      canvas.save();
      canvas.translate(0, 120 * (1 - pose.header));
      if (!state.reducedMotion) {
        final text = textPainter(
          'Save a dream while it is still near.\nReturn when the day grows quiet.',
          dhjSerifStyle(18, 0xB2AEB3, lineHeight: 22.6),
          width: 345,
          align: TextAlign.center,
        );
        text.paint(canvas, Offset(24, 683 - text.height / 2));
      }
      canvas.drawPicture(art.footer!);
      canvas.restore();
      if (f) canvas.restore();
    }

    // Close button of the writing page.
    if (q > .4) {
      final f = _fade(canvas, DreambookHingeJournalState.closeRect, q);
      const c = Offset(355, 84);
      canvas.drawCircle(c, 14, _fill..color = rgb(0, .04));
      DreambookHingeJournalSymbols.xmark(canvas, c, 11, rgb(0x777378));
      if (f) canvas.restore();
    }
    canvas.restore();
  }

  void _paintBook(
    Canvas canvas,
    DreambookHingeJournalPose pose,
    DreambookHingeJournalMesh mesh,
  ) {
    final q = pose.fullscreen;
    if (mesh.paperAlpha > .001) {
      final a = mesh.paperAlpha;
      _path(mesh.paper);
      canvas.save();
      canvas.translate(0, 16);
      canvas.drawPath(_outline, _ambient..color = rgb(0, .20 * a));
      canvas.translate(0, -14);
      canvas.drawPath(_outline, _contact..color = rgb(0, .22 * a));
      canvas.restore();
      if (q < 1) {
        for (var index = 5; index >= 1; index--) {
          canvas.save();
          canvas.translate(index * .38, index * .45);
          canvas.drawPath(
            _outline,
            _fill..color = rgb(index.isEven ? 0x68656A : 0x79767A, (1 - q) * a),
          );
          canvas.restore();
        }
      }
    }
    if (mesh.coverAlpha > .001) {
      _path(mesh.cover);
      canvas.save();
      canvas.translate(0, 12);
      canvas.drawPath(
        _outline,
        _coverShadow..color = rgb(0, .25 * mesh.coverAlpha),
      );
      canvas.restore();
    }
    if (mesh.reverseAlpha > .001) {
      canvas.save();
      dhjProjection(_matrix, 253, 352, mesh.reverse, _quad);
      canvas.transform(_matrix);
      final f = _fade(
        canvas,
        const Rect.fromLTWH(0, 0, 253, 352),
        mesh.reverseAlpha,
      );
      canvas.drawPicture(art.back!);
      if (f) canvas.restore();
      canvas.restore();
    }
    if (mesh.paperAlpha > .001) {
      final rect = pose.pageFrame;
      final half = rect.height * .5;
      for (final lower in const [false, true]) {
        canvas.save();
        dhjProjection(
          _matrix,
          rect.width,
          half,
          mesh.paper,
          lower ? _lower : _upper,
        );
        canvas.transform(_matrix);
        final bounds = Rect.fromLTWH(0, 0, rect.width, half);
        final f = _fade(canvas, bounds, mesh.paperAlpha);
        canvas.clipRect(bounds);
        if (lower) canvas.translate(0, -half);
        DreambookHingeJournalFace.paint(
          canvas,
          pose,
          rect.size,
          reflected: state.reflected,
          ink: mesh.ink,
        );
        if (f) canvas.restore();
        canvas.restore();
      }
      final open = math.sin(math.pi * pose.openness.clamp(0.0, 1.0));
      final alpha = (.16 + .22 * open) * mesh.paperAlpha * (1 - q);
      if (alpha > 0) {
        _crease
          ..strokeWidth = .6 + 1.8 * open
          ..color = rgb(0x8E8990, alpha);
        canvas.drawLine(
          mesh.point(mesh.paper, 5),
          mesh.point(mesh.paper, 2),
          _crease,
        );
      }
    }
    if (mesh.coverAlpha > .001) {
      canvas.save();
      dhjProjection(_matrix, 253, 352, mesh.cover, _quad);
      canvas.transform(_matrix);
      final f = _fade(
        canvas,
        const Rect.fromLTWH(0, 0, 253, 352),
        mesh.coverAlpha,
      );
      canvas.clipRRect(DreambookHingeJournalArt.coverRRect);
      canvas.drawPicture(art.front!);
      final o = pose.openness;
      final sheen = math.max(0.0, math.sin(o * math.pi));
      if (sheen > 0) {
        canvas.save();
        canvas.translate(253 / 2 - 105 / 2 + 180 * o - 68, 0);
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 105, 352),
          _sheen..color = Color.fromRGBO(0, 0, 0, sheen),
        );
        canvas.restore();
      }
      if (f) canvas.restore();
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DreambookHingeJournalPainter oldDelegate) => false;
}
