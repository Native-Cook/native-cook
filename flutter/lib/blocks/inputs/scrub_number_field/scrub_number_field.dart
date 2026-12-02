import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

typedef _M = ScrubNumberFieldMotion;
typedef _Track = ScrubNumberFieldTrack;
typedef _Kind = ScrubNumberFieldTrackKind;

/// The photo and its grading shader, loaded once.
abstract final class ScrubNumberFieldResources {
  static ui.FragmentProgram? grade;
  static ui.Image? photo;
  static Future<void>? _loading;
  static bool get ready => grade != null && photo != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    grade = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/scrub_number_field/grade.frag',
    );
    final data = await rootBundle.load(
      'lib/blocks/inputs/scrub_number_field/assets/valley.jpg',
    );
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    photo = frame.image;
  }
}

// ---------------------------------------------------------------- look and layout (pt)

abstract final class _Look {
  static final page = rgb(0x111312);
  static final panel = rgb(0x1C1F1D);
  static final ink = rgb(0xF0EDE5);
  static final mute = rgb(0x8D938E);
  static final accent = rgb(0xF2B441);
  static final tickMinor = rgb(0xF0EDE5, .30);
  static final tickMajor = rgb(0xF0EDE5, .62);

  static const side = 16.0;
  static const navH = 44.0;
  static const captionH = 20.0;
  static const fieldGap = 10.0;
  static const fieldsGap = 16.0;
  static const hintGap = 12.0;
  static const hintH = 18.0;
  static const fieldRadius = 20.0;
  static const photoRadius = 22.0;
  static const numberRight = 18.0;
  static const rulerBottom = 10.0;
  static const rulerFade = .2;
  static const dot = 44.0;
  static const dragFrom = .44;
  static const dragUp = 20.0;
  static const tapAt = Offset(.56, .56);

  static const idle = 2.0;
  static const returnS = .7;
  static const returnHold = .15;
  static const columns = 3;
  static const smearPad = 28.0;
}

/// Where everything sits for one screen size and safe area (Swift's body arithmetic).
class _Layout {
  _Layout(this.size, EdgeInsets insets) {
    final width = size.width, height = size.height;
    compact = height < 740;
    final contentW = math.min(width, 480.0);
    w = contentW - _Look.side * 2;
    left = (width - contentW) / 2 + _Look.side;
    fieldH = compact ? 66.0 : 76.0;
    navTop = insets.top + 4;
    final photoTop = navTop + _Look.navH + (compact ? 8 : 12);
    const n = _M.fieldCount;
    final fieldsBlock = n * fieldH + (n - 1) * _Look.fieldGap;
    final below =
        12 +
        _Look.captionH +
        _Look.fieldsGap +
        fieldsBlock +
        _Look.hintGap +
        _Look.hintH +
        math.max(insets.bottom, 12) +
        8;
    final photoH = _M
        .clamp(height - photoTop - below, w * .5, w * 1.25)
        .roundToDouble();
    photo = Rect.fromLTWH(left, photoTop, w, photoH);
    captionTop = photoTop + photoH + 12;
    fieldsTop = captionTop + _Look.captionH + _Look.fieldsGap;
    hintTop = fieldsTop + fieldsBlock + _Look.hintGap;
    fields = [
      for (var i = 0; i < n; i++)
        Rect.fromLTWH(
          left,
          fieldsTop + i * (fieldH + _Look.fieldGap),
          w,
          fieldH,
        ),
    ];
    digitSize = compact ? 28 : 30;
  }

  final Size size;
  late final bool compact;
  late final double w, left, fieldH, navTop, captionTop, fieldsTop, hintTop;
  late final Rect photo;
  late final List<Rect> fields;
  late final double digitSize;

  int fieldAt(Offset p) {
    for (var i = 0; i < fields.length; i++) {
      if (fields[i].contains(p)) return i;
    }
    return -1;
  }
}

class _FieldState {
  _FieldState(double rest) : pos = _Track.hold(rest), shown = rest;
  _Track pos;
  _Track active = const _Track.hold(0);
  _Track stretch = const _Track.hold(0);
  double raw = 0;
  bool pressed = false, dragging = false;
  double lastX = 0;
  double shown; // the settled step, for screen readers
}

/// One instant of the screen.
class _Snapshot {
  bool auto = false;
  double tau = 0;
  final pos = Float64List(3);
  final active = Float64List(3);
  final stretch = Float64List(3);
  final speed = Float64List(3);
}

/// Number fields you scrub like in a design tool: press one and drag sideways. A ruler slides under
/// the number, the digits roll like an odometer (and smear when the drag is fast, which also makes
/// the steps coarser), the field stretches after the finger and a spring snaps to the step on
/// release. Three of them edit a photo live through one fragment shader. In the 9 s film a ghost
/// finger scrubs Exposure, flicks Warmth, scrubs Vignette and double taps the photo to roll the
/// values back; a touch takes over and the film returns 2 s after the last one.
class ScrubNumberField extends StatefulWidget {
  const ScrubNumberField({super.key, this.autoPlay = true, this.previewTime});

  static const loop = ScrubNumberFieldMotion.loop;

  final bool autoPlay;

  /// Freezes the film at this loop time (seconds, modulo [loop]).
  final double? previewTime;

  @override
  State<ScrubNumberField> createState() => ScrubNumberFieldState();
}

class ScrubNumberFieldState extends State<ScrubNumberField>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final fields = [for (final r in _M.rest) _FieldState(r)];
  bool manual = false;
  double lastTouch = 0, loopStart = 0;
  int holding = 0;
  double _settleUntil = 0;

  // the speed meter under a finger (one-pole filter between frames)
  final _meterSpeed = Float64List(3);
  final _meterPrev = Float64List.fromList(_M.rest);
  double _meterLast = 0, _lastDetent = -1;

  final snapshot = _Snapshot();
  final _scratch = _Snapshot();
  _Layout? _layout;

  bool get film => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _refresh();
    if (!ScrubNumberFieldResources.ready) {
      ScrubNumberFieldResources.load().then((_) {
        if (!mounted) return;
        _frame.value++;
      });
    }
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ScrubNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refresh();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _refresh();

  @override
  bool get moving =>
      widget.previewTime == null && (film || holding > 0 || now < _settleUntil);

  @override
  void onTick(double now, double dt) => _refresh();

  void _refresh() {
    final p = widget.previewTime;
    if (p != null) {
      _filmSnapshot(snapshot, p % _M.loop);
    } else {
      _resolve(snapshot, now);
      if (snapshot.auto) {
        _meterPrev.setAll(0, snapshot.pos);
        _meterSpeed.setAll(0, snapshot.speed);
        _meterLast = now;
      } else {
        _advanceMeter(snapshot.pos, now);
        snapshot.speed.setAll(0, _meterSpeed);
      }
    }
    _frame.value++;
  }

  void _advanceMeter(Float64List pos, double now) {
    if (now <= _meterLast) return;
    final dt = _M.clamp(now - _meterLast, 1 / 240, .05);
    _meterLast = now;
    final k = 1 - math.exp(-dt / _M.speedTau);
    for (var i = 0; i < 3; i++) {
      final s =
          _meterSpeed[i] +
          ((pos[i] - _meterPrev[i]).abs() / dt - _meterSpeed[i]) * k;
      _meterSpeed[i] = s < .05 ? 0 : s;
    }
    _meterPrev.setAll(0, pos);
  }

  // ------------------------------------------------------------ the state at an instant

  static void _filmSnapshot(_Snapshot s, double tau) {
    s
      ..auto = true
      ..tau = tau;
    for (var i = 0; i < _M.fieldCount; i++) {
      s.pos[i] = _M.filmPos(i, tau);
      s.active[i] = _M.filmActive(i, tau);
      s.stretch[i] = _M.filmStretch(i, tau);
      s.speed[i] = _M.filmSpeed(i, tau);
    }
  }

  /// The state at `now`, without the measured speed.
  void _resolve(_Snapshot s, double now) {
    if (film && !manual) {
      _filmSnapshot(s, math.max(0.0, (now - loopStart) % _M.loop));
      return;
    }
    final returnAt = lastTouch + _Look.idle;
    final returning = film && holding <= 0 && now > returnAt;
    if (returning && now > returnAt + _Look.returnS + _Look.returnHold) {
      _filmSnapshot(
        s,
        (now - returnAt - _Look.returnS - _Look.returnHold) % _M.loop,
      );
      return;
    }
    s
      ..auto = false
      ..tau = 0;
    for (var i = 0; i < _M.fieldCount; i++) {
      final f = fields[i];
      if (returning) {
        final from = f.pos.value(returnAt);
        s.pos[i] =
            from +
            (_M.rest[i] - from) *
                _M.easeInOutCubic((now - returnAt) / _Look.returnS);
      } else {
        s.pos[i] = f.pos.value(now);
      }
      s.active[i] = f.active.value(now);
      s.stretch[i] = f.stretch.value(now);
      s.speed[i] = 0;
    }
  }

  // ------------------------------------------------------------ fingers

  /// A finger anywhere: the film stops and every value settles on the step it is nearest.
  void _take(double now) {
    _resolve(_scratch, now);
    final cur = _scratch;
    final returnAt = lastTouch + _Look.idle;
    if (cur.auto) {
      for (var i = 0; i < _M.fieldCount; i++) {
        fields[i]
          ..pos = _Track(
            kind: _Kind.spring,
            from: cur.pos[i],
            to: _M.round(cur.pos[i]),
            t0: now,
          )
          ..active = _Track(
            kind: _Kind.quad,
            from: cur.active[i],
            to: 0,
            t0: now,
            duration: .2,
          )
          ..stretch = _Track(
            kind: _Kind.quad,
            from: cur.stretch[i],
            to: 0,
            t0: now,
            duration: .2,
          );
      }
    } else if (film && manual && holding <= 0 && now > returnAt) {
      // caught on the way back to rest: keep that move
      for (var i = 0; i < _M.fieldCount; i++) {
        final from = fields[i].pos.value(returnAt);
        fields[i].pos = _Track(
          kind: _Kind.cubic,
          from: from,
          to: _M.rest[i],
          t0: returnAt,
          duration: _Look.returnS,
        );
      }
    }
    manual = true;
    lastTouch = now;
    _awake();
  }

  void _awake() {
    _settleUntil = now + 1.6;
    wake();
  }

  /// A double tap: one field (or all, index < 0) rolls back to where the screen opened.
  void reset(int index) {
    _take(now);
    var n = 0;
    for (var i = 0; i < _M.fieldCount; i++) {
      if (index >= 0 && i != index) continue;
      final from = fields[i].pos.value(now);
      final delay = reducedMotion ? 0.0 : n * _M.resetStagger;
      fields[i]
        ..pos = _Track(
          kind: _Kind.cubic,
          from: from,
          to: _M.rest[i],
          t0: now + delay,
          duration: reducedMotion ? .18 : _M.resetS,
        )
        ..shown = _M.rest[i];
      n++;
    }
    HapticFeedback.lightImpact();
    setState(() {});
    _refresh();
  }

  void _dragChanged(int i, double x, double vx) {
    final spec = _M.fields[i];
    final f = fields[i];
    if (!f.pressed) {
      _take(now);
      f
        ..pressed = true
        ..dragging = false
        ..active = _Track(
          kind: _Kind.quad,
          from: f.active.value(now),
          to: 1,
          t0: now,
          duration: .16,
        );
      holding++;
    }
    if (!f.dragging && x.abs() > 4) {
      // catch the value wherever its spring is
      f
        ..raw = f.pos.value(now)
        ..dragging = true
        ..lastX = x;
    }
    if (f.dragging) {
      final before = _M.round(f.pos.value(now));
      final next = f.raw + (x - f.lastX) / _M.tick * _M.scrubGain(vx.abs());
      f
        ..lastX = x
        ..raw = _M.clamp(next, spec.min - 60, spec.max + 60);
      final pos = _M.rubber(f.raw, spec.min, spec.max);
      f.pos = _Track.hold(pos);
      if (!reducedMotion) {
        final st = f.stretch.value(now);
        f.stretch = _Track.hold(
          st + (_M.clamp(vx / _M.stretchSpeed, -1, 1) - st) * .3,
        );
      }
      // a detent for every step that passes under the finger, at most about 14 a second
      if (_M.round(pos) != before && now - _lastDetent >= .07) {
        _lastDetent = now;
        HapticFeedback.selectionClick();
      }
    }
    lastTouch = now;
    _refresh();
  }

  /// The finger is gone, lifted (with its speed) or cancelled (vx = 0).
  void _release(int i, double vx) {
    final spec = _M.fields[i];
    final f = fields[i];
    if (!f.pressed) return;
    if (f.dragging) {
      final v = vx / _M.tick * _M.scrubGain(vx.abs()); // steps per second
      final p = f.pos.value(now);
      final inside = p >= spec.min && p <= spec.max;
      final goal = _M.clamp(
        _M.round(p + (inside ? v * _M.project : 0)),
        spec.min,
        spec.max,
      );
      f
        ..pos = reducedMotion
            ? _Track(
                kind: _Kind.quad,
                from: p,
                to: goal,
                t0: now,
                duration: .16,
              )
            : _Track(
                kind: _Kind.spring,
                from: p,
                to: goal,
                v0: inside ? v : 0,
                t0: now,
              )
        ..shown = goal;
    }
    holding = math.max(0, holding - 1);
    f
      ..pressed = false
      ..dragging = false
      ..active = _Track(
        kind: _Kind.quad,
        from: f.active.value(now),
        to: 0,
        t0: now,
        duration: .32,
      )
      ..stretch = _Track(
        kind: _Kind.spring,
        from: f.stretch.value(now),
        to: 0,
        t0: now,
      );
    lastTouch = now;
    _awake();
    setState(() {});
    _refresh();
  }

  void nudge(int i, double by) {
    _take(now);
    final spec = _M.fields[i];
    final f = fields[i];
    final goal = math.min(spec.max, math.max(spec.min, f.shown + by));
    f
      ..shown = goal
      ..pos = _Track(
        kind: _Kind.quad,
        from: f.pos.value(now),
        to: goal,
        t0: now,
        duration: .16,
      );
    setState(() {});
    _refresh();
  }

  // ------------------------------------------------------------ pointers

  int? _pointer;
  int _target = -2; // field index, -1 the photo, -2 nothing
  double _downX = 0, _downY = 0;
  Duration _downStamp = Duration.zero;
  double _downClock = 0;
  VelocityTracker? _velocity;
  int _tapTarget = -3;
  double _tapAt = -10;

  double _stampSeconds(Duration stamp, double fallback) =>
      stamp == Duration.zero ? fallback : stamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final layout = _layout;
    if (layout == null) return;
    final i = layout.fieldAt(e.localPosition);
    final target = i >= 0
        ? i
        : (layout.photo.contains(e.localPosition) ? -1 : -2);
    if (target == -2) return;
    _pointer = e.pointer;
    _target = target;
    _downX = e.position.dx;
    _downY = e.position.dy;
    _downStamp = e.timeStamp;
    _downClock = now;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
    if (target >= 0) {
      _dragChanged(target, 0, 0);
    } else {
      if (!manual || now - lastTouch > .05) _take(now);
      _refresh();
    }
  }

  double _vx() {
    final v = _velocity?.getVelocityEstimate();
    return v?.pixelsPerSecond.dx ?? 0;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.position);
    if (_target >= 0) {
      _dragChanged(_target, e.position.dx - _downX, _vx());
    } else {
      if (!manual || now - lastTouch > .05) _take(now);
    }
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.position);
    final target = _target;
    if (target >= 0) _release(target, _vx());
    _pointer = null;
    _target = -2;
    // taps: two short ones on the same target make a double tap
    final moved =
        (e.position - Offset(_downX, _downY)).distance; // a tap moves little
    final at = _stampSeconds(e.timeStamp, now);
    final held = at - _stampSeconds(_downStamp, _downClock);
    if (moved < 10 && held < .4) {
      if (_tapTarget == target && at - _tapAt < .35) {
        _tapTarget = -3;
        reset(target >= 0 ? target : -1);
      } else {
        _tapTarget = target;
        _tapAt = at;
      }
    } else {
      _tapTarget = -3;
    }
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    if (_target >= 0) _release(_target, 0);
    _pointer = null;
    _target = -2;
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        var layout = _layout;
        if (layout == null || layout.size != size) {
          layout = _layout = _Layout(size, insets);
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _cancel,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _Painter(this, layout, _frame),
                  isComplex: true,
                ),
              ),
              Positioned.fromRect(
                rect: layout.photo,
                child: Semantics(
                  image: true,
                  label:
                      'A valley between snowy mountains, seen over spruce trees',
                  hint: 'Double tap twice to reset the adjustments',
                ),
              ),
              for (var i = 0; i < _M.fieldCount; i++)
                Positioned.fromRect(
                  rect: layout.fields[i],
                  child: _semantics(i),
                ),
            ],
          ),
        );
      },
    );
  }

  String _valueText(int i, double shown) {
    final spec = _M.fields[i];
    return '${_M.formatValue(spec, shown)} ${spec.unit}'.trim();
  }

  Widget _semantics(int i) {
    final spec = _M.fields[i];
    final shown = fields[i].shown;
    final canUp = shown < spec.max, canDown = shown > spec.min;
    return Semantics(
      label: spec.label,
      value: _valueText(i, shown),
      increasedValue: canUp ? _valueText(i, shown + 1) : null,
      decreasedValue: canDown ? _valueText(i, shown - 1) : null,
      hint: 'Drag sideways to change. Double tap twice to reset.',
      onIncrease: canUp ? () => nudge(i, 1) : null,
      onDecrease: canDown ? () => nudge(i, -1) : null,
    );
  }
}

// ---------------------------------------------------------------- painting

class _Painter extends CustomPainter {
  _Painter(this.state, this.layout, Listenable repaint)
    : super(repaint: repaint);

  final ScrubNumberFieldState state;
  final _Layout layout;

  static final _fill = Paint();
  static final _blurFill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _round = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final _fade = Paint()..blendMode = BlendMode.dstIn;
  static ui.FragmentShader? _shader;
  static final _minor = Path(), _major = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final s = state.snapshot;
    final dpr =
        ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3;
    final hair = 1 / math.max(dpr, 1);
    canvas.drawRect(Offset.zero & size, _fill..color = _Look.page);
    _nav(canvas);
    _photo(canvas, s, hair, dpr);
    _caption(canvas);
    final digits = _Digits(layout.digitSize);
    for (var i = 0; i < _M.fieldCount; i++) {
      _field(canvas, i, s, digits, hair);
    }
    final hint = textPainter(
      'Drag a value sideways to change it. Double-tap to reset.',
      typeStyle(13, _Look.mute),
      maxLines: 1,
    );
    hint.paint(
      canvas,
      Offset(layout.left + (layout.w - hint.width) / 2, layout.hintTop),
    );
    _ghost(canvas, s);
  }

  void _nav(Canvas canvas) {
    final l = layout.left, w = layout.w;
    final cy = layout.navTop + _Look.navH / 2;
    final cancel = textPainter('Cancel', typeStyle(17, _Look.mute));
    cancel.paint(canvas, Offset(l, cy - cancel.height / 2));
    final title = textPainter(
      'Adjust',
      typeStyle(17, _Look.ink, weight: FontWeight.w600),
    );
    title.paint(
      canvas,
      Offset(l + (w - title.width) / 2, cy - title.height / 2),
    );
    final done = textPainter(
      'Done',
      typeStyle(15, _Look.page, weight: FontWeight.w600),
    );
    final pill = Rect.fromLTWH(
      l + w - done.width - 28,
      cy - done.height / 2 - 6,
      done.width + 28,
      done.height + 12,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(16)),
      _fill..color = _Look.accent,
    );
    done.paint(canvas, Offset(pill.left + 14, pill.top + 6));
  }

  void _photo(Canvas canvas, _Snapshot s, double hair, double dpr) {
    final r = layout.photo;
    final shape = RRect.fromRectAndRadius(
      r,
      const Radius.circular(_Look.photoRadius),
    );
    // the panel and its two shadows
    canvas.drawRRect(
      shape.shift(const Offset(0, 18)),
      _blurFill
        ..color = rgb(0x000000, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawRRect(
      shape.shift(const Offset(0, 2)),
      _blurFill
        ..color = rgb(0x000000, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
    );
    canvas.drawRRect(shape, _fill..color = _Look.panel);
    final program = ScrubNumberFieldResources.grade;
    final photo = ScrubNumberFieldResources.photo;
    if (program != null && photo != null) {
      final shader = _shader ??= program.fragmentShader();
      shader
        ..setFloat(0, r.left)
        ..setFloat(1, r.top)
        ..setFloat(2, r.width)
        ..setFloat(3, r.height)
        ..setFloat(4, photo.width.toDouble())
        ..setFloat(5, photo.height.toDouble())
        ..setFloat(6, s.pos[0] * .05)
        ..setFloat(7, s.pos[1] * .01)
        ..setFloat(8, math.max(0, s.pos[2] * .01))
        ..setFloat(9, dpr)
        ..setImageSampler(0, photo, filterQuality: ui.FilterQuality.medium);
      canvas.drawRRect(
        shape,
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      );
      _fill.shader = null;
    }
    canvas.drawRRect(
      shape.deflate(hair / 2),
      _stroke
        ..color = rgb(0xFFFFFF, .16)
        ..strokeWidth = hair
        ..shader = null,
    );
  }

  void _caption(Canvas canvas) {
    final cy = layout.captionTop + _Look.captionH / 2;
    final title = textPainter(
      'Valley overlook',
      typeStyle(14, _Look.ink, weight: FontWeight.w600),
    );
    title.paint(canvas, Offset(layout.left + 4, cy - title.height / 2));
    final meta = textPainter(
      '35 mm · f/8 · 1/640 s · ISO 100',
      typeStyle(13, _Look.mute, tabular: true),
    );
    meta.paint(
      canvas,
      Offset(layout.left + layout.w - 4 - meta.width, cy - meta.height / 2),
    );
  }

  // ------------------------------------------------------------ one field

  void _field(Canvas canvas, int i, _Snapshot s, _Digits digits, double hair) {
    final spec = _M.fields[i];
    final r = layout.fields[i];
    final w = r.width, h = r.height;
    final active = _M.clamp01(s.active[i]);
    final st = s.stretch[i];
    final sx = 1 + _M.stretchMax * st.abs();
    final sy = 1 - _M.squashMax * st.abs();
    final sigma = state.reducedMotion ? 0.0 : _M.digitBlur(s.speed[i]);

    canvas.save();
    final ox = (st < 0 ? -1 : 1) * (sx - 1) * w / 2;
    canvas
      ..translate(r.center.dx + ox, r.center.dy)
      ..scale(sx, sy)
      ..translate(r.left - r.center.dx, r.top - r.center.dy);

    final box = Rect.fromLTWH(0, 0, w, h);
    final shape = RSuperellipse.fromRectAndRadius(
      box,
      const Radius.circular(_Look.fieldRadius),
    );
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 10)),
      _blurFill
        ..color = rgb(0x000000, .22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 1)),
      _blurFill
        ..color = rgb(0x000000, .40)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    canvas.drawRSuperellipse(shape, _fill..color = _Look.panel);
    // a hairline highlight along the top edge
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        box.deflate(hair / 2),
        Radius.circular(_Look.fieldRadius - hair / 2),
      ),
      _stroke
        ..strokeWidth = hair
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h * .22), [
          rgb(0xFFFFFF, .10),
          rgb(0xFFFFFF, 0),
        ]),
    );
    _stroke.shader = null;
    // pressed: a faint fill and an amber edge
    if (active > 0) {
      canvas.drawRSuperellipse(
        shape,
        _fill..color = rgb(0xF0EDE5, .045 * active),
      );
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          box.deflate(.5),
          const Radius.circular(_Look.fieldRadius - .5),
        ),
        _stroke
          ..strokeWidth = 1
          ..color = rgb(0xF2B441, .55 * active),
      );
    }

    // symbol and label
    ScrubNumberFieldIcons.paint(
      canvas,
      spec.symbol,
      Offset(16 + 10, h / 2),
      _Look.mute,
    );
    final label = textPainter(
      spec.label,
      typeStyle(16, _Look.ink, weight: FontWeight.w500, kerning: -.2),
    );
    label.paint(canvas, Offset(16 + 20 + 9, (h - label.height) / 2));

    if (active > 0) _ruler(canvas, spec, s.pos[i], w, h, active);
    _number(canvas, spec, s.pos[i], -_M.lift * active, sigma, digits, w, h);
    canvas.restore();
  }

  /// The ruler: every step a tick, the value under a fixed amber index in the middle, its ends
  /// faded out inside one layer.
  void _ruler(
    Canvas canvas,
    ScrubNumberFieldSpec spec,
    double pos,
    double width,
    double height,
    double opacity,
  ) {
    final rulerY = height - _Look.rulerBottom;
    final centre = width / 2;
    final bounds = Rect.fromLTWH(-2, rulerY - 16, width + 4, 18);
    canvas.saveLayer(
      bounds,
      Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
    );
    final lo = math.max(spec.min.toInt(), (pos - centre / _M.tick).floor() - 1);
    final hi = math.min(spec.max.toInt(), (pos + centre / _M.tick).ceil() + 1);
    _minor.reset();
    _major.reset();
    for (var step = lo; step <= hi; step++) {
      if (step == 0) continue;
      final x = centre + (step - pos) * _M.tick;
      if (step % _M.majorEvery == 0) {
        _major
          ..moveTo(x, rulerY)
          ..lineTo(x, rulerY - 9);
      } else {
        _minor
          ..moveTo(x, rulerY)
          ..lineTo(x, rulerY - 5);
      }
    }
    canvas.drawPath(
      _minor,
      _stroke
        ..strokeWidth = 1
        ..color = _Look.tickMinor,
    );
    canvas.drawPath(
      _major,
      _round
        ..strokeWidth = 1.5
        ..color = _Look.tickMajor,
    );
    if (spec.min < 0) {
      final x = centre - pos * _M.tick;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 1, rulerY - 12, 2, 12),
          const Radius.circular(1),
        ),
        _fill..color = _Look.ink,
      );
    }
    canvas.drawRect(
      bounds,
      _fade
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(width, 0),
          const [
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          const [0, _Look.rulerFade, 1 - _Look.rulerFade, 1],
        ),
    );
    canvas.restore();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(centre - 1, rulerY - 15, 2, 15),
        const Radius.circular(1),
      ),
      _fill..color = rgb(0xF2B441, opacity),
    );
  }

  static final _cycleExposure = [
    for (var g = 0; g < 10; g += 5) '$g',
  ]; // 0 and 5
  static final _cycleAll = [for (var g = 0; g < 10; g++) '$g'];
  static final _p = Float64List(3);

  /// The number, always shown: one strip of digits per column, right-aligned at a fixed inset. The
  /// two fastest columns are blurred vertically and cut to the one-digit window.
  void _number(
    Canvas canvas,
    ScrubNumberFieldSpec spec,
    double pos,
    double lift,
    double sigma,
    _Digits digits,
    double width,
    double height,
  ) {
    final ups = spec.unitsPerStep;
    final colW = digits.colW;
    final cellH = digits.cellH;
    final minDigits = spec.decimals + 1;
    final xr = width - _Look.numberRight;
    final dotW = spec.decimals > 0 ? digits.dotW : 0.0;
    final col0 = xr - colW, col1 = xr - colW * 2, col2 = xr - colW * 3 - dotW;
    final signLeft = col2 - math.max(digits.plusW, digits.minusW) - 1.5;
    final x = pos.abs() * ups;
    final cy = height / 2 + lift;
    for (var k = 0; k < _Look.columns; k++) {
      _p[k] = k == 0 ? _M.odoLow(x, ups) : _M.odoHigh(x, k, ups);
    }
    final f1 = _p[1] - _p[1].floorToDouble();
    final slotTop = cy - cellH / 2 - 1, slotBottom = cy + cellH / 2 + 1;
    final base = cy + digits.baseline;

    if (spec.signed) {
      var hidden = 0.0;
      for (var k = minDigits; k < _Look.columns; k++) {
        hidden += (1 - _M.clamp01(_M.odoHigh(x, k, ups))) * colW;
      }
      digits.draw(canvas, '+', signLeft + hidden, base, _M.clamp01(pos / .5));
      digits.draw(canvas, '−', signLeft + hidden, base, _M.clamp01(-pos / .5));
    }
    if (spec.decimals > 0)
      digits.draw(canvas, '.', xr - colW * 2 - dotW, base, 1);

    for (var k = 0; k < _Look.columns; k++) {
      final cycle = k == 0 && ups == 5 ? _cycleExposure : _cycleAll;
      final n = cycle.length.toDouble();
      final v = _M.rollEase(_p[k]);
      final at = v - (v / n).floorToDouble() * n;
      final opacity = k < minDigits ? 1.0 : _M.clamp01(_p[k]);
      if (opacity <= 0) continue;
      final left = k == 0 ? col0 : (k == 1 ? col1 : col2);
      final colSigma = k == 0
          ? sigma
          : (k == 1 ? sigma * 4 * f1 * (1 - f1) : 0.0);
      final reach = k < 2 ? cellH + _Look.smearPad : cellH;
      canvas.save();
      final clip = k == 0
          ? Rect.fromLTRB(left - 1, slotTop, left + colW + 1, slotBottom)
          : (k == 1
                ? Rect.fromLTRB(left - 1, slotTop, left + colW - 1, slotBottom)
                : Rect.fromLTRB(
                    left - 1,
                    slotTop,
                    left + colW + 1,
                    slotBottom,
                  ));
      canvas.clipRect(clip);
      final blurred = k < 2 && colSigma >= .05;
      if (blurred) {
        canvas.saveLayer(
          clip.inflate(colSigma * 3),
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: .001,
              sigmaY: colSigma,
              tileMode: TileMode.decal,
            ),
        );
      }
      for (var i = 0; i <= cycle.length; i++) {
        final dy = (i - at) * cellH;
        if (dy.abs() >= reach) continue;
        final g = cycle[i % cycle.length];
        digits.draw(
          canvas,
          g,
          left + (colW - digits.width(g)) / 2,
          base + dy,
          opacity,
        );
      }
      if (blurred) canvas.restore();
      canvas.restore();
    }
  }

  // ------------------------------------------------------------ the ghost finger

  void _ghost(Canvas canvas, _Snapshot s) {
    if (!s.auto) return;
    final t = s.tau;
    final dragX = layout.left + layout.w * _Look.dragFrom;
    final fieldY = layout.fieldsTop + layout.fieldH - _Look.dragUp;
    final pitch = layout.fieldH + _Look.fieldGap;
    var alpha = _M.filmTapAlpha(t);
    var x = layout.left + layout.w * _Look.tapAt.dx;
    var y = layout.photo.top + layout.photo.height * _Look.tapAt.dy;
    var press = _M.filmTapPress(t);
    for (var i = 0; i < _M.fieldCount; i++) {
      final a = _M.filmDotAlpha(i, t);
      if (a > alpha) {
        alpha = a;
        x = dragX + _M.filmFinger(i, t);
        y = fieldY + i * pitch;
        press =
            _M.smooth(
              _M.seg(t, _M.dragA[i] - _M.pressLead, _M.dragA[i] - .02),
            ) *
            (1 - _M.smooth(_M.seg(t, _M.dragB[i], _M.dragB[i] + .12)));
      }
    }
    if (alpha <= 0) return;
    final r = _Look.dot / 2 * (1 - .16 * press);
    final c = Offset(x, y);
    canvas.drawCircle(c, r, _fill..color = rgb(0xF0EDE5, .22 * alpha));
    final k = 1 - .16 * press;
    canvas.drawCircle(
      c,
      r - .75 * k,
      _stroke
        ..strokeWidth = 1.5 * k
        ..color = rgb(0xF0EDE5, .55 * alpha),
    );
  }

  @override
  bool shouldRepaint(_Painter old) => old.layout != layout;
}

/// The digit face (system semibold set at 17 pt and drawn larger, as Swift does) and what the
/// odometer needs to know about it. Widths are read from the cached painters every frame.
class _Digits {
  _Digits(double size)
    : k = size / opticalSize,
      cellH = (size * 1.2).roundToDouble() {
    var widest = 0.0;
    for (var g = 0; g < 10; g++) {
      widest = math.max(widest, width('$g'));
    }
    colW = widest.ceilToDouble() + 1;
    // the "0" sits centred on its cell (its ink centre, measured with CoreText: .3523 em)
    baseline = .3523 * size;
  }

  static const opticalSize = 17.0;
  final double k;
  final double cellH;
  late final double colW, baseline;

  static TextStyle _style(double alpha) => typeStyle(
    opticalSize,
    rgb(0xF0EDE5, (alpha * 50).round() / 50),
    weight: FontWeight.w600,
  );

  double width(String g) => textPainter(g, _style(1)).width * k;
  double get dotW => width('.');
  double get plusW => width('+');
  double get minusW => width('−');

  void draw(
    Canvas canvas,
    String g,
    double x,
    double baseline,
    double opacity,
  ) {
    if (opacity <= 0) return;
    final p = textPainter(g, _style(opacity));
    canvas
      ..save()
      ..translate(x, baseline)
      ..scale(k);
    paintBaseline(canvas, p, 0, 0);
    canvas.restore();
  }
}
