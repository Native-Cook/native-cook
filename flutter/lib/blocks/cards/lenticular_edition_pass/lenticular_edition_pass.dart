import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

/// A lenticular edition card: 230 ridges in the card's material show one print or the other as the
/// card turns. The 8 s film turns it to the second view and back; drag the card to turn it yourself
/// (it settles on the view you threw it to), tap a thumbnail to choose a view, or add it to the
/// collection. 2 s after a touch it eases back to rest and the film starts again. Under Reduce Motion
/// the card lies flat and the thumbnails switch views with a short fade.
class LenticularEditionPass extends StatefulWidget {
  const LenticularEditionPass({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the film at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = LepMath.loop;

  @override
  State<LenticularEditionPass> createState() => LenticularEditionPassState();
}

class _Session {
  _Session(
    this.pointer,
    this.base,
    this.anchor,
    this.time,
    this.stamp,
    this.hapticView,
  ) : last = anchor,
      supportTime = time;
  final int pointer;
  final LepFrame base;
  final Offset anchor;
  final double time;
  Offset last;
  double stamp, supportTime;
  Offset velocity = Offset.zero, translation = Offset.zero;
  LepVelocitySupport yaw = const LepVelocitySupport(),
      pitch = const LepVelocitySupport();
  bool changed = false, hapticArmed = true;
  int hapticView;
}

enum _Kind { release, cancel, collect, reduced }

class _Event {
  _Event(
    this.time,
    this.from,
    this.kind, {
    this.view = 0,
    this.base,
    this.collection = false,
  });
  final double time;
  final LepFrame from;
  final _Kind kind;
  final double view;
  final LepFrame? base;
  final bool collection;
  double get settle => switch (kind) {
    _Kind.release => .75,
    _Kind.cancel => .24,
    _ => .18,
  };
  bool get hasCollection =>
      kind == _Kind.reduced && (collection || from.collectionMix > 0);
}

// Design rects (393 x 852 pt) of the controls.
const _backRect = Rect.fromLTWH(14, 70, 44, 44);
Rect _thumbRect(int view) => Rect.fromCenter(
  center: Offset(53 + view * 70.0, 669.5),
  width: 58,
  height: 44,
);
Rect _collectRect(double lift) =>
    Rect.fromCenter(center: Offset(196.5, 782 - lift), width: 345, height: 54);
const _cardRect = Rect.fromLTWH(21.5, 242.5, 350, 265);

class LenticularEditionPassState extends State<LenticularEditionPass>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  LepFrame current = LepMath.rest();
  double _loopStart = 0;
  _Session? _session;
  _Event? _event;
  LepFrame _reducedBase = const LepFrame(LepPose.zero, explicitViewB: 0);
  double _reducedTarget = 0;
  double _scale = 1, _lift = 0;
  int? _tapPointer;
  Rect? _tapRect;
  void Function()? _tapAction;
  bool _viewB = false;
  ui.FragmentShader? _lensShader;

  bool get _ready => LenticularEditionPassResources.ready;

  @override
  void initState() {
    super.initState();
    if (!_ready) {
      LenticularEditionPassResources.load().then((_) {
        if (!mounted) return;
        wake();
        _repaint.value++;
      });
    }
    current = _compute();
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    final s = _session;
    if (s != null) return s.changed && now - s.supportTime < .6;
    if (_event != null) return true;
    return widget.autoPlay && !reducedMotion;
  }

  @override
  void onReducedMotion(bool reduced) {
    _clear();
    _reducedTarget = 0;
    _reducedBase = const LepFrame(LepPose.zero, explicitViewB: 0);
    _refresh();
  }

  @override
  void didUpdateWidget(LenticularEditionPass old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime ||
        old.autoPlay != widget.autoPlay)
      _clear();
    _refresh();
    wake();
  }

  @override
  void dispose() {
    _lensShader?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _clear() {
    _session = null;
    _event = null;
    _loopStart = now;
    _reducedBase = _reducedBase.copyWith(collectionMix: 0);
    if (reducedMotion)
      _reducedBase = LepFrame(LepPose.zero, explicitViewB: _reducedTarget);
  }

  @override
  void onTick(double now, double dt) {
    final e = _event;
    if (e != null) {
      final age = now - e.time;
      if (e.kind == _Kind.reduced && !e.hasCollection) {
        if (age >= e.settle) {
          _reducedBase = _eventFrame(e, e.settle);
          _event = null;
        }
      } else {
        final end = e.kind == _Kind.reduced ? 2.18 : 2.65;
        if (age >= end) {
          if (e.kind == _Kind.reduced) _reducedBase = _eventFrame(e, end);
          _loopStart = e.time + end;
          _event = null;
        }
      }
    }
    _refresh();
    final s = _session;
    if (s != null) _haptic(s);
  }

  void _refresh() {
    current = _compute();
    final b = LepGeometry.meanViewB(current) > .5;
    if (b != _viewB) {
      _viewB = b;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  LepFrame _compute() {
    final e = _event;
    if (reducedMotion)
      return e != null
          ? _eventFrame(e, math.max(0.0, now - e.time))
          : _reducedBase;
    final p = widget.previewTime;
    if (p != null) return LepMath.authored(p);
    final s = _session;
    if (s != null) return _held(s);
    if (e != null) {
      final elapsed = math.max(0.0, now - e.time);
      if (elapsed < 2) return _eventFrame(e, math.min(elapsed, e.settle));
      if (elapsed < 2.65)
        return LepMath.recovering(_eventFrame(e, 2), elapsed - 2);
      return widget.autoPlay
          ? LepMath.authored(elapsed - 2.65)
          : LepMath.rest();
    }
    return widget.autoPlay
        ? LepMath.authored(math.max(0.0, now - _loopStart))
        : LepMath.rest();
  }

  LepFrame _eventFrame(_Event e, double age) {
    switch (e.kind) {
      case _Kind.release:
        return LepMath.released(e.from, e.view.round(), age);
      case _Kind.cancel:
        return LepMath.cancelled(e.from, e.base!, age);
      case _Kind.collect:
        return LepMath.collecting(e.from, age);
      case _Kind.reduced:
        var r = LepMath.reduced(e.from, e.view, age);
        var mix = r.collectionMix;
        if (e.collection)
          mix =
              e.from.collectionMix +
              (1 - e.from.collectionMix) * LepMath.ease(age / .18);
        if (age >= 2) mix *= 1 - LepMath.ease((age - 2) / .18);
        r = r.copyWith(collectionMix: mix);
        return r;
    }
  }

  LepFrame _held(_Session s) {
    if (!s.changed) return s.base.copyWith(velocity: LepPose.zero);
    return LepMath.dragged(
      s.base,
      s.translation,
      s.yaw,
      s.pitch,
      math.max(0.0, now - s.supportTime),
    );
  }

  int _fullView(LepFrame f) =>
      f.pose.yaw <= -7.5 ? 0 : (f.pose.yaw >= 7.5 ? 1 : -1);

  void _haptic(_Session s) {
    final v = _fullView(current);
    if (v == -1) {
      s.hapticArmed = true;
    } else if (v != s.hapticView && s.hapticArmed) {
      s.hapticView = v;
      s.hapticArmed = false;
      _impact();
    }
  }

  void _impact() => HapticFeedback.lightImpact();

  bool get _canAct => widget.previewTime == null && _session == null;

  void chooseView(int view) {
    if (!_canAct) return;
    final captured = current;
    if (reducedMotion) _reducedTarget = view.toDouble();
    _event = _Event(
      now,
      captured,
      reducedMotion ? _Kind.reduced : _Kind.release,
      view: view.toDouble(),
    );
    _impact();
    wake();
    _refresh();
  }

  void collect() {
    if (!_canAct) return;
    final captured = current;
    _event = reducedMotion
        ? _Event(
            now,
            captured,
            _Kind.reduced,
            view: _reducedTarget,
            collection: true,
          )
        : _Event(now, captured, _Kind.collect);
    _impact();
    wake();
    _refresh();
  }

  void _back() {
    if (!_canAct) return;
    _clear();
    Navigator.maybePop(context);
  }

  Offset _design(Offset p) => p / _scale;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    final p = _design(e.localPosition);
    if (_cardRect.contains(p) && !reducedMotion && _session == null) {
      if (LepGeometry.inverseHit(p, current.pose) != null) {
        _event = null;
        final stamp = e.timeStamp.inMicroseconds / 1e6;
        _session = _Session(
          e.pointer,
          current,
          p,
          now,
          stamp,
          LepGeometry.meanViewB(current) > .5 ? 1 : 0,
        );
        _refresh();
        return;
      }
    }
    if (_tapPointer != null) return;
    final targets = <(Rect, void Function())>[
      (_backRect, _back),
      (_thumbRect(0), () => chooseView(0)),
      (_thumbRect(1), () => chooseView(1)),
      (_collectRect(_lift), collect),
    ];
    for (final (r, action) in targets) {
      if (r.contains(p)) {
        _tapPointer = e.pointer;
        _tapRect = r;
        _tapAction = action;
        return;
      }
    }
  }

  void _move(PointerMoveEvent e) {
    final s = _session;
    if (s == null || s.pointer != e.pointer) return;
    _moveTo(s, _design(e.localPosition), e.timeStamp.inMicroseconds / 1e6);
  }

  void _moveTo(_Session s, Offset p, double stamp) {
    if (p == s.last) return;
    final dt = math.max(1 / 240, stamp - s.stamp);
    final v = (p - s.last) / dt;
    final age = math.max(0.0, now - s.supportTime);
    s.yaw = s.yaw.retarget(v.dx, age);
    s.pitch = s.pitch.retarget(-v.dy, age);
    s.supportTime = now;
    s.last = p;
    s.stamp = stamp;
    s.velocity = v;
    s.translation = p - s.anchor;
    s.changed = true;
    wake();
    _refresh();
  }

  void _up(PointerEvent e) {
    if (e.pointer == _tapPointer) {
      final action = _tapAction;
      final inside = _tapRect!.contains(_design(e.localPosition));
      _tapPointer = null;
      _tapAction = null;
      if (inside && e is PointerUpEvent) action?.call();
      return;
    }
    final s = _session;
    if (s == null || s.pointer != e.pointer) return;
    final cancelled = e is PointerCancelEvent;
    final stamp = e.timeStamp.inMicroseconds / 1e6;
    if (!cancelled) _moveTo(s, _design(e.localPosition), stamp);
    var captured = _held(s);
    captured = captured.copyWith(
      velocity: LepMath.releaseVelocity(
        base: s.base,
        translation: s.translation,
        pointer: s.velocity,
        candidateAge: math.max(0.0, stamp - s.stamp),
        inherited: s.changed ? null : s.base.velocity,
        yaw: s.yaw,
        pitch: s.pitch,
        supportAge: math.max(0.0, now - s.supportTime),
      ),
    );
    final aged = 1 - LepMath.smooth(math.max(0.0, stamp - s.stamp) / .12);
    final pointer = Offset(
      LepMath.clamp(s.velocity.dx, -1200, 1200) * aged,
      LepMath.clamp(s.velocity.dy, -1200, 1200) * aged,
    );
    final view = LepMath.targetView(captured, pointer);
    _session = null;
    _event = cancelled
        ? _Event(now, captured, _Kind.cancel, base: s.base)
        : _Event(now, captured, _Kind.release, view: view.toDouble());
    wake();
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        _scale = box.maxWidth / 393;
        final height = math.max(852.0, box.maxHeight / _scale);
        _lift = math.max(0.0, media.padding.bottom / _scale - 34);
        Rect screen(Rect r) => Rect.fromLTWH(
          r.left * _scale,
          r.top * _scale,
          r.width * _scale,
          r.height * _scale,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
                child: ClipRect(
                  child: CustomPaint(
                    painter: _Painter(this, height),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: screen(_cardRect),
              child: Semantics(
                label: 'Quiet Orbit, edition 7 of 128',
                value: _viewB ? 'View two of two' : 'View one of two',
                increasedValue: 'View two of two',
                decreasedValue: 'View one of two',
                hint: 'Drag to turn the card, or adjust to choose a view.',
                onIncrease: () => chooseView(1),
                onDecrease: () => chooseView(0),
              ),
            ),
            Positioned.fromRect(
              rect: screen(_backRect),
              child: Semantics(button: true, label: 'Back', onTap: _back),
            ),
            for (var v = 0; v < 2; v++)
              Positioned.fromRect(
                rect: screen(_thumbRect(v)),
                child: Semantics(
                  button: true,
                  selected: (v == 1) == _viewB,
                  label: v == 0 ? 'View one' : 'View two',
                  onTap: () => chooseView(v),
                ),
              ),
            Positioned.fromRect(
              rect: screen(_collectRect(_lift)),
              child: Semantics(
                button: true,
                label: current.collectionMix >= .5
                    ? 'Collected'
                    : 'Add to collection',
                onTap: collect,
              ),
            ),
          ],
        );
      },
    );
  }
}

const _ink = 0x192C35, _secondary = 0x78868B, _hair = 0xCDD4D0;

class _Painter extends CustomPainter {
  _Painter(this.s, this.height) : super(repaint: s._repaint);
  final LenticularEditionPassState s;
  final double height;
  static final _fill = Paint();
  static final _ambient = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 27);
  static final _contact = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _outline = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final frame = s.current;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0xEDEFE9));
    canvas.save();
    canvas.scale(s._scale);
    final paper = LenticularEditionPassResources.paper;
    if (paper != null) {
      canvas.drawImageRect(
        paper,
        const Rect.fromLTWH(0, 0, 393, 1024),
        const Rect.fromLTWH(0, 0, 393, 1024),
        _fill..color = const Color(0xFFFFFFFF),
      );
    }
    _shadows(canvas, frame);
    _lens(canvas, frame);
    _controls(canvas, frame);
    canvas.restore();
  }

  void _shadows(Canvas canvas, LepFrame frame) {
    var minX = double.infinity,
        maxX = -double.infinity,
        rMin = double.infinity,
        rMax = -double.infinity;
    for (final c in LepGeometry.localCorners) {
      final p = LepGeometry.project(c, frame.pose, depth: 0);
      final r = LepGeometry.project(c, LepPose.rest, depth: 0);
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      rMin = math.min(rMin, r.dx);
      rMax = math.max(rMax, r.dx);
    }
    final center = LepGeometry.project(Offset.zero, frame.pose);
    final width =
        250.0 * math.min(1.04, math.max(.92, (maxX - minX) / (rMax - rMin)));
    final x = 196.5 + .18 * (center.dx - 196.5);
    canvas.drawOval(
      Rect.fromLTWH(x - width / 2, 487, width, 30),
      _ambient..color = rgb(_ink, .14),
    );
    // The card's rounded outline, projected, as the contact shadow.
    const centers = [
      Offset(160.5, -99.5),
      Offset(160.5, 99.5),
      Offset(-160.5, 99.5),
      Offset(-160.5, -99.5),
    ];
    _outline.reset();
    for (var corner = 0; corner < 4; corner++) {
      for (var step = 0; step <= 12; step++) {
        final a = (-90 + corner * 90 + step * 7.5) * math.pi / 180;
        final local = Offset(
          centers[corner].dx + 6 * math.cos(a),
          centers[corner].dy + 6 * math.sin(a),
        );
        final p = LepGeometry.project(local, frame.pose);
        if (corner == 0 && step == 0) {
          _outline.moveTo(p.dx, p.dy + 1.5);
        } else {
          _outline.lineTo(p.dx, p.dy + 1.5);
        }
      }
    }
    _outline.close();
    canvas.drawPath(_outline, _contact..color = rgb(_ink, .23));
  }

  void _lens(Canvas canvas, LepFrame frame) {
    final program = LenticularEditionPassResources.program,
        atlas = LenticularEditionPassResources.atlas;
    if (program == null || atlas == null) return;
    final shader = s._lensShader ??= program.fragmentShader();
    final m = LepGeometry.rotation(frame.pose);
    for (var i = 0; i < 9; i++) {
      shader.setFloat(i, m[i]);
    }
    shader
      ..setFloat(9, frame.pose.yaw)
      ..setFloat(10, frame.explicitViewB ?? -1)
      ..setImageSampler(0, atlas, filterQuality: FilterQuality.low);
    canvas
      ..save()
      ..translate(21.5, 242.5)
      ..drawRect(const Rect.fromLTWH(0, 0, 350, 265), _fill..shader = shader)
      ..restore();
    _fill.shader = null;
  }

  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double left,
    double centerY,
  ) {
    final p = textPainter(text, style);
    p.paint(canvas, Offset(left, centerY - p.height / 2));
  }

  void _controls(Canvas canvas, LepFrame frame) {
    final ink = rgb(_ink), secondary = rgb(_secondary);
    // Back arrow (SF Symbol arrow.left, 20 pt regular, drawn as a path).
    canvas.drawPath(
      Path()
        ..moveTo(44.5, 92)
        ..lineTo(28, 92)
        ..moveTo(35, 84.6)
        ..lineTo(27.5, 92)
        ..lineTo(35, 99.4),
      _line
        ..color = ink
        ..strokeWidth = 1.9,
    );
    _text(
      canvas,
      'EDITION / 07',
      typeStyle(10.5, ink, weight: FontWeight.w500, kerning: 1.6),
      62,
      91,
    );
    final title = typeStyle(32, ink, kerning: -.8);
    textPainter('Between', title).paint(canvas, const Offset(24, 121));
    textPainter('two views', title).paint(canvas, const Offset(24, 156));
    final views = textPainter(
      '02 VIEWS',
      typeStyle(10, ink, weight: FontWeight.w500, kerning: 1),
    );
    views.paint(
      canvas,
      Offset(322 - views.width / 2, 222.5 - views.height / 2),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: const Offset(322, 222.5),
          width: 94,
          height: 25,
        ),
        const Radius.circular(12.5),
      ),
      _stroke
        ..color = rgb(_hair)
        ..strokeWidth = .8,
    );
    _text(
      canvas,
      'Quiet Orbit',
      typeStyle(23, ink, weight: FontWeight.w500),
      24,
      564.5,
    );
    _text(canvas, 'No. 07 of 128', typeStyle(12.5, secondary), 24, 595.5);
    _text(
      canvas,
      'An angle changes the story.',
      typeStyle(12.5, secondary),
      24,
      617.5,
    );
    final viewB = LepGeometry.meanViewB(frame) > .5;
    final art = LenticularEditionPassResources.art;
    for (var v = 0; v < 2; v++) {
      final r = Rect.fromCenter(
        center: Offset(53 + v * 70.0, 669.5),
        width: 58,
        height: 37,
      );
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(3));
      if (art.length == 2) {
        final img = art[v];
        canvas
          ..save()
          ..clipRRect(rr)
          ..drawImageRect(
            img,
            Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            r,
            _fill
              ..color = const Color(0xFFFFFFFF)
              ..filterQuality = FilterQuality.medium,
          )
          ..restore();
      }
      final selected = (v == 1) == viewB;
      canvas.drawRRect(
        rr,
        _stroke
          ..color = selected ? ink : rgb(_hair)
          ..strokeWidth = selected ? 1.2 : .6,
      );
    }
    _text(
      canvas,
      'Turn it in your hands.',
      typeStyle(12, secondary),
      24,
      720.5,
    );
    final button = _collectRect(s._lift);
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(27)),
      _fill..color = rgb(0x20343E),
    );
    final label = typeStyle(15.5, rgb(0xF2F2E9), weight: FontWeight.w600);
    final mix = clamp01(frame.collectionMix);
    if (mix < 1) {
      paintGroup(canvas, button, 1 - mix, () {
        final p = textPainter('Add to collection', label);
        p.paint(canvas, button.center - Offset(p.width / 2, p.height / 2));
      });
    }
    if (mix > 0) {
      paintGroup(canvas, button, mix, () {
        final p = textPainter('Collected', label);
        const check = 13.0, gap = 8.0;
        final left = button.center.dx - (check + gap + p.width) / 2;
        canvas.drawPath(
          Path()
            ..moveTo(left + 1, button.center.dy + .5)
            ..lineTo(left + 4.8, button.center.dy + 4.5)
            ..lineTo(left + 12, button.center.dy - 5),
          _line
            ..color = rgb(0xF2F2E9)
            ..strokeWidth = 1.9,
        );
        p.paint(
          canvas,
          Offset(left + check + gap, button.center.dy - p.height / 2),
        );
      });
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s || old.height != height;
}
