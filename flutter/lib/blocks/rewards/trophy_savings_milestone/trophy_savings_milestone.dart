import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';
import 'sheets.dart';

const _dir = 'lib/blocks/rewards/trophy_savings_milestone';

/// The streamer guides, the roll of paper at the streamer's tip and the cup's shimmer.
abstract final class TrophySavingsMilestoneResources {
  static TsmGuides? guides;
  static ui.Image? roll;
  static ui.FragmentProgram? shimmer;
  static Future<void>? _loading;

  static bool get ready => guides != null && roll != null && shimmer != null;

  static Future<void> load() => _loading ??= () async {
    guides = TsmGuides(await rootBundle.load('$_dir/assets/guides.f32'));
    final data = await rootBundle.load('$_dir/assets/roll.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    roll = (await codec.getNextFrame()).image;
    shimmer = await ui.FragmentProgram.fromAsset('$_dir/shimmer.frag');
  }();
}

/// A savings goal reached: a gold trophy on a dotted page, "You Did It!", a note and three milestone
/// cards, with Set New Goal and View Summary. The loop feeds a pink paper streamer around the cup and
/// lets it go to the right: confetti wakes as the paper passes, the cup flashes and a gold shimmer
/// sweeps across it. Tap the trophy to replay the celebration; drag across it to feed the streamer
/// by hand. Set New Goal opens a small form sheet and View Summary an alert (both drawn here in the
/// look of the iOS ones); the hero pauses under them.
class TrophySavingsMilestone extends StatefulWidget {
  const TrophySavingsMilestone({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  static const loop = TsmMotion.loop;

  @override
  State<TrophySavingsMilestone> createState() => TrophySavingsMilestoneState();
}

class TrophySavingsMilestoneState extends State<TrophySavingsMilestone>
    with SingleTickerProviderStateMixin, EngineClock {
  final motion = TsmState();
  final _anchor = TsmScene();
  final scene = TsmScene();
  final _scratch = TsmScene();
  final _paused = TsmScene();
  double _sceneEpoch = 0;
  bool _hasPaused = false;
  double _pausedProgress = 0, _pausedPose = 0;
  double progress = 0, pose = 0;
  final _frame = ValueNotifier(0);
  final _press = ValueNotifier(0);
  TsmStreamer? streamer;

  // The Task.sleep steps of scheduleFinish, on this clock.
  int _token = -1;
  double? _impactAt, _finishAt, _resumeAt;
  double? _feedbackAt;

  /// 0 none, 1 the goal sheet, 2 the summary alert.
  int sheet = 0;

  bool get _overlay => sheet != 0;
  bool get _preview => widget.previewTime != null;

  @override
  bool get moving {
    if (_preview) return false;
    if (_feedbackAt != null) return true;
    if (_overlay || reducedMotion) return false;
    return _finishAt != null ||
        _resumeAt != null ||
        motion.mode == TsmMode.loop ||
        motion.mode == TsmMode.event ||
        motion.mode == TsmMode.drag;
  }

  @override
  void initState() {
    super.initState();
    _ensureStreamer();
    if (!TrophySavingsMilestoneResources.ready) {
      TrophySavingsMilestoneResources.load().then((_) {
        if (!mounted) return;
        _ensureStreamer();
        _frame.value++;
        _press.value++;
      });
    }
    _reset();
  }

  void _ensureStreamer() {
    final guides = TrophySavingsMilestoneResources.guides;
    if (streamer == null && guides != null) streamer = TsmStreamer(guides);
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _frame.value++;
  }

  @override
  void didUpdateWidget(TrophySavingsMilestone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime)
      _reset();
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    _press.dispose();
    super.dispose();
  }

  void _cancel() {
    _impactAt = _finishAt = _resumeAt = null;
  }

  void _reset() {
    _cancel();
    final token = motion.generation + 1;
    motion
      ..clear()
      ..generation = token
      ..epoch = now
      ..mode = widget.autoPlay && !reducedMotion && !_preview && !_overlay
          ? TsmMode.loop
          : TsmMode.idle;
    _anchor
      ..reset()
      ..reduced = reducedMotion;
    _sceneEpoch = now;
    _hasPaused = false;
  }

  static double _smooth(double x) => TsmMotion.smooth(x);

  /// The controller's `frame(at:)`, written into [out]; returns (progress, pose) through fields.
  double _fp = 0, _fpose = 0;

  void _frameAt(double t, TsmScene out) {
    if (reducedMotion) {
      out
        ..reset()
        ..reduced = true;
      _fp = _fpose = 0;
      return;
    }
    final preview = widget.previewTime;
    if (preview != null) {
      _fp = TsmMotion.loopProgress(preview);
      _fpose = TsmMotion.loopPose(preview);
      out.gallery(preview, motion.generation);
      return;
    }
    if (_hasPaused) {
      _fp = _pausedProgress;
      _fpose = _pausedPose;
      out.copyFrom(_paused);
      return;
    }
    if (motion.mode == TsmMode.loop) {
      final lt = t - motion.epoch;
      _fp = TsmMotion.loopProgress(lt);
      _fpose = TsmMotion.loopPose(lt);
      out.gallery(lt, motion.generation);
      return;
    }
    if (motion.mode == TsmMode.idle || motion.mode == TsmMode.waiting) {
      out.reset();
      _fp = _fpose = 0;
      return;
    }
    final pose = motion.presentedPose(t), p = pose <= 1 ? pose : 2 - pose;
    out
      ..copyFrom(_anchor)
      ..clock = math.max(_anchor.clock, t - _sceneEpoch)
      ..progress = p
      ..generation = motion.generation
      ..active = true;
    if (motion.mode == TsmMode.event && motion.eventDemo) {
      final opening = TsmMotion.openDuration(motion.eventOrigin);
      // Analytical latches keep every forward crossing through the recoil and its tail.
      final reached = t >= motion.eventStarted + opening ? 1.0 : p;
      for (var i = 0; i < 18; i++) {
        final threshold = TsmScene.thresholds[i];
        if (out.wakeStarts[i] < 0 &&
            reached >= threshold &&
            threshold > motion.eventOrigin) {
          out.wakeStarts[i] = _crossing(threshold, opening);
        }
      }
      if (out.contactStart < 0 && reached >= 0.88 && motion.eventOrigin < 0.88)
        out.contactStart = _crossing(0.88, opening);
    }
    _fp = p;
    _fpose = pose;
  }

  double _crossing(double threshold, double opening) {
    var low = 0.0, high = opening;
    for (var i = 0; i < 18; i++) {
      final mid = (low + high) * 0.5;
      final q =
          motion.eventOrigin +
          (1 - motion.eventOrigin) * _smooth(mid / opening);
      if (q < threshold) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return motion.eventStarted - _sceneEpoch + (low + high) * 0.5;
  }

  void _preserve(double at) {
    _anchor.copyFrom(_scratch);
    _sceneEpoch = at - _anchor.clock;
  }

  /// A tap on the trophy: replays the celebration (a brief dim under Reduce Motion).
  void demonstrate() {
    if (_overlay || _preview) return;
    if (reducedMotion) {
      _feedbackAt = now;
      wake();
      return;
    }
    if (motion.mode == TsmMode.event &&
        motion.eventDemo &&
        now - motion.eventStarted < motion.peakTime + TsmMotion.peakHold) {
      return;
    }
    _frameAt(now, _scratch);
    final p = _fp;
    _preserve(now);
    if (p <= 0.000001 && _scratch.settled) {
      _anchor.reset();
      _sceneEpoch = now;
    }
    motion.begin(p, demo: true, userPeak: true, now: now);
    _hasPaused = false;
    _scheduleFinish();
    wake();
  }

  void drag(double translation, double velocity) {
    if (_overlay || reducedMotion || _preview) return;
    if (motion.mode != TsmMode.drag) {
      _frameAt(now, _scratch);
      final p = _fp;
      var pose = _fpose;
      _cancel();
      _preserve(now);
      if (p <= 0.000001 && _scratch.settled) {
        _anchor.reset();
        _sceneEpoch = now;
      }
      if (p <= 0.000001 && pose >= 1.999999) pose = 0;
      motion
        ..generation += 1
        ..mode = TsmMode.drag
        ..progress = p
        ..pose = pose
        ..contactOrigin = p
        ..contactPoseOrigin = pose
        ..translationOrigin = translation
        ..contactDirection = p > 0
            ? (motion.direction == 0 ? 1 : motion.direction)
            : 0;
      if (motion.contactDirection == 0 && translation.abs() > 0.5)
        motion.contactDirection = translation < 0 ? -1 : 1;
    }
    if (motion.contactDirection == 0 && translation.abs() > 0.5)
      motion.contactDirection = translation < 0 ? -1 : 1;
    final p = TsmMotion.clamp(
      motion.contactOrigin +
          motion.contactDirection *
              (translation - motion.translationOrigin) /
              120,
    );
    _frameAt(now, _scratch);
    _scratch.advance(now - _sceneEpoch, p, motion.generation);
    _anchor.copyFrom(_scratch);
    motion
      ..progress = p
      ..pose = motion.contactPoseOrigin >= 1 ? 2 - p : p
      ..contactVelocity = TsmMotion.clamp(
        motion.contactDirection * velocity / 120,
        -4,
        4,
      )
      ..direction = motion.contactDirection;
    wake();
    _frame.value++;
  }

  void release(bool cancelled) {
    if (motion.mode != TsmMode.drag || _overlay || reducedMotion || _preview)
      return;
    _frameAt(now, _scratch);
    final p = _fp;
    _preserve(now);
    motion.begin(
      p,
      demo: false,
      userPeak: !cancelled && p >= 0.985,
      now: now,
      velocity: cancelled ? 0 : motion.contactVelocity,
    );
    _scheduleFinish();
    wake();
  }

  void _scheduleFinish() {
    _cancel();
    _token = motion.generation;
    final paperEnd = motion.eventStarted + motion.endTime;
    _frameAt(paperEnd, _scratch);
    final effectEnd =
        _sceneEpoch + _scratch.lastStart + TsmScene.settle * _scratch.cadence;
    _finishAt = math.max(paperEnd, effectEnd);
    _resumeAt = motion.eventStarted + math.max(2, motion.endTime);
    if (motion.eventUserPeak) _impactAt = motion.eventStarted + motion.peakTime;
  }

  void _pause() {
    _frameAt(now, _scratch);
    _cancel();
    _preserve(now);
    _paused.copyFrom(_scratch);
    _pausedProgress = _fp;
    _pausedPose = _fpose;
    _hasPaused = true;
    motion
      ..generation += 1
      ..mode = TsmMode.paused
      ..pose = _fpose
      ..progress = _fp
      ..eventUserPeak = false;
  }

  void _resume() {
    if (reducedMotion || _preview) {
      _reset();
      return;
    }
    final p = _hasPaused ? _pausedProgress : 0.0;
    _scratch.copyFrom(_paused);
    if (!_hasPaused) _scratch.reset();
    _preserve(now);
    _hasPaused = false;
    motion.begin(p, demo: false, userPeak: false, now: now);
    _scheduleFinish();
    wake();
  }

  void openSheet(int which) {
    if (_overlay) return;
    if (!reducedMotion && !_preview) _pause();
    setState(() => sheet = which);
  }

  void closeSheet() {
    if (!_overlay) return;
    setState(() => sheet = 0);
    _resume();
    _frame.value++;
  }

  /// The trophy's dim under Reduce Motion: 1 -> .88 over .12 s, back over .1 s (ease out).
  double get trophyAlpha {
    final at = _feedbackAt;
    if (at == null) return 1;
    final t = now - at;
    if (t < .12) return 1 - .12 * Curves.easeOut.transform(t / .12);
    if (t < .22) return .88 + .12 * Curves.easeOut.transform((t - .12) / .1);
    return 1;
  }

  @override
  void onTick(double now, double dt) {
    if (_feedbackAt != null && now - _feedbackAt! >= .22) _feedbackAt = null;
    if (motion.generation == _token) {
      final impact = _impactAt;
      if (impact != null && now >= impact) {
        _impactAt = null;
        HapticFeedback.lightImpact();
      }
      final finish = _finishAt;
      if (finish != null && now >= finish) {
        _finishAt = null;
        motion
          ..mode = TsmMode.waiting
          ..progress = 0
          ..pose = 0;
        _anchor.reset();
      }
      final resume = _resumeAt;
      if (_finishAt == null && resume != null && now >= resume) {
        _resumeAt = null;
        motion
          ..mode = widget.autoPlay ? TsmMode.loop : TsmMode.idle
          ..epoch = resume;
        _sceneEpoch = resume;
      }
    } else {
      _cancel();
    }
    _frame.value++;
  }

  /// Computes the snapshot to draw (called by the painter).
  void sample() {
    _frameAt(now, scene);
    progress = _fp;
    pose = _fpose;
    streamer?.frame(progress, pose);
  }

  // Pointers, in design points.
  double scale = 1;
  Offset origin = Offset.zero;
  int? _pointer;
  Offset _down = Offset.zero;
  bool _dragging = false;
  int _target = 0; // 1 hero, 2 Set New Goal, 3 View Summary
  VelocityTracker? _velocity;

  static const heroRect = Rect.fromLTWH(19.5, 73, 353, 260);
  static final goalRect = Rect.fromCenter(
    center: const Offset(122.5, 762.5),
    width: 187,
    height: 49,
  );
  static final summaryRect = Rect.fromCenter(
    center: const Offset(299, 762.5),
    width: 134,
    height: 49,
  );

  /// Which button is held (2 or 3), for the press look.
  int pressed = 0;

  Offset _design(Offset p) => (p - origin) / scale;

  void _onDown(PointerDownEvent e) {
    if (_pointer != null || _preview || _overlay) return;
    final p = _design(e.localPosition);
    _target = heroRect.contains(p)
        ? 1
        : (goalRect.contains(p) ? 2 : (summaryRect.contains(p) ? 3 : 0));
    if (_target == 0) return;
    _pointer = e.pointer;
    _down = p;
    _dragging = false;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    if (_target >= 2) {
      pressed = _target;
      _press.value++;
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final p = _design(e.localPosition);
    if (_target >= 2) {
      final rect = _target == 2 ? goalRect : summaryRect;
      final inside = rect.inflate(20).contains(p);
      if ((pressed != 0) != inside) {
        pressed = inside ? _target : 0;
        _press.value++;
      }
      return;
    }
    if (reducedMotion) return;
    if (!_dragging && (p - _down).distance >= 6) _dragging = true;
    if (_dragging) {
      final v = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
      drag(p.dx - _down.dx, v / scale);
    }
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final cancelled = e is PointerCancelEvent;
    if (_target >= 2) {
      final open = pressed == _target && !cancelled;
      pressed = 0;
      _press.value++;
      if (open) openSheet(_target - 1);
      return;
    }
    if (_dragging) {
      release(cancelled);
    } else if (!cancelled && heroRect.contains(_design(e.localPosition))) {
      demonstrate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        scale = math.min(size.width / 393, size.height / 852);
        origin = Offset(
          (size.width - 393 * scale) / 2,
          (size.height - 852 * scale) / 2,
        );
        Rect at(Rect r) => Rect.fromLTWH(
          origin.dx + r.left * scale,
          origin.dy + r.top * scale,
          r.width * scale,
          r.height * scale,
        );
        Widget node(Rect r, Widget child) =>
            Positioned.fromRect(rect: at(r), child: child);
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: _onUp,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(painter: _PagePainter(this, _press)),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(painter: _HeroPainter(this, _frame)),
                    ),
                  ],
                ),
              ),
            ),
            node(
              heroRect,
              Semantics(
                button: true,
                label: 'Savings trophy',
                hint: reducedMotion
                    ? 'Replay brief celebration feedback.'
                    : 'Replay the celebration. Drag horizontally to feed the paper streamer.',
                onTap: demonstrate,
                child: const SizedBox.expand(),
              ),
            ),
            node(
              const Rect.fromLTWH(104, 362.5, 150, 38),
              Semantics(
                header: true,
                label: 'You Did It!',
                child: const SizedBox.expand(),
              ),
            ),
            node(
              const Rect.fromLTWH(26.5, 412.5, 340, 60),
              Semantics(
                label:
                    "You've successfully reached your savings goal for School Fees. Every little step added up to something great!",
                child: const SizedBox.expand(),
              ),
            ),
            for (final m in tsmMetrics)
              node(
                m.rect,
                Semantics(
                  label: '${m.title}, ${m.value}',
                  child: const SizedBox.expand(),
                ),
              ),
            node(
              goalRect,
              Semantics(
                button: true,
                label: 'Set New Goal',
                onTap: () => openSheet(1),
                child: const SizedBox.expand(),
              ),
            ),
            node(
              summaryRect,
              Semantics(
                button: true,
                label: 'View Summary',
                onTap: () => openSheet(2),
                child: const SizedBox.expand(),
              ),
            ),
            if (sheet == 1)
              Positioned.fill(child: TsmGoalSheet(onClose: closeSheet)),
            if (sheet == 2)
              Positioned.fill(child: TsmSummaryAlert(onClose: closeSheet)),
          ],
        );
      },
    );
  }
}

/// One milestone card.
class TsmMetric {
  const TsmMetric(
    this.title,
    this.value,
    this.kind,
    this.accent,
    this.fill,
    this.rect,
  );
  final String title, value;
  final int kind, accent, fill;
  final Rect rect;
}

const tsmMetrics = [
  TsmMetric(
    'Target Reached',
    '₦70,000',
    0,
    0x1BA14D,
    0xF5FEF9,
    Rect.fromLTWH(20, 537, 353, 73),
  ),
  TsmMetric(
    'Duration',
    '3 months',
    1,
    0x327FE9,
    0xF6F9FE,
    Rect.fromLTWH(20, 617, 173, 73),
  ),
  TsmMetric(
    'Transfers',
    '5',
    2,
    0xDB0DD1,
    0xFFF5FE,
    Rect.fromLTWH(200, 617, 173, 73),
  ),
];

/// The backdrop and everything under the trophy (still; only the buttons' press changes it).
class _PagePainter extends CustomPainter {
  _PagePainter(this.state, Listenable press) : super(repaint: press);
  final TrophySavingsMilestoneState state;

  static ui.Picture? _backdrop;

  static ui.Picture _recordBackdrop() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 393, 852),
      Paint()..color = rgb(0xEFEFEF),
    );
    final dot = Paint();
    for (var y = 7.25; y < 380.0; y += 11.5) {
      final fade = math.max(0.0, math.min(1.0, (380 - y) / 30));
      dot.color = Color.fromRGBO(0, 0, 0, 0.09 * fade);
      for (var x = 0.25; x < 393.0; x += 11.5) {
        canvas.drawOval(Rect.fromLTWH(x - 0.55, y - 0.55, 1.1, 1.1), dot);
      }
    }
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = rgb(0xEFEFEF));
    canvas
      ..save()
      ..translate(state.origin.dx, state.origin.dy)
      ..scale(state.scale)
      ..drawPicture(_backdrop ??= _recordBackdrop());

    final title = textPainter(
      'You Did It!',
      typeStyle(31, rgb(0x222222), weight: FontWeight.w700, kerning: 0.15),
    );
    title.paint(canvas, Offset(104, 381.5 - title.height / 2));
    canvas
      ..save()
      ..translate(255.5, 369);
    tsmPaintTarget(canvas);
    canvas.restore();

    final note = textPainter(
      "You've successfully reached your savings\ngoal for School Fees. Every little step added\nup to something great!",
      typeStyle(14.5, rgb(0x444444), lineHeight: 19.3),
      width: 340,
      align: TextAlign.center,
    );
    note.paint(canvas, Offset(26.5, 442.5 - note.height / 2 + 1));

    final details = textPainter(
      'Milestone Details',
      typeStyle(15, rgb(0x222222), weight: FontWeight.w500),
    );
    details.paint(canvas, Offset(20, 513 - details.height / 2));

    for (final m in tsmMetrics) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(m.rect, const Radius.circular(24)),
        Paint()..color = rgb(m.fill),
      );
      canvas
        ..save()
        ..translate(m.rect.left + 16, m.rect.center.dy - 16);
      tsmPaintMetricIcon(canvas, m.kind, rgb(m.accent));
      canvas.restore();
      final top = textPainter(m.title, typeStyle(13, rgb(0x868686)));
      final value = textPainter(
        m.value,
        typeStyle(17, rgb(0x222222), weight: FontWeight.w600),
      );
      final h = top.height + 3 + value.height;
      final y = m.rect.center.dy - h / 2;
      top.paint(canvas, Offset(m.rect.left + 56, y));
      value.paint(canvas, Offset(m.rect.left + 56, y + top.height + 3));
    }

    _button(
      canvas,
      TrophySavingsMilestoneState.goalRect,
      'Set New Goal',
      rgb(0x222222),
      rgb(0xFFFFFF),
      state.pressed == 2,
    );
    _button(
      canvas,
      TrophySavingsMilestoneState.summaryRect,
      'View Summary',
      rgb(0xF7F7F7),
      rgb(0x222222),
      state.pressed == 3,
    );
    canvas.restore();
  }

  void _button(
    Canvas canvas,
    Rect rect,
    String label,
    Color fill,
    Color ink,
    bool pressed,
  ) {
    paintGroup(canvas, rect, pressed ? .88 : 1, () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
        Paint()..color = fill,
      );
      final text = textPainter(
        label,
        typeStyle(14, ink, weight: FontWeight.w500),
      );
      text.paint(canvas, rect.center - Offset(text.width / 2, text.height / 2));
    });
  }

  @override
  bool shouldRepaint(_PagePainter old) => true;
}

/// The trophy, its streamer, confetti, flash and shimmer.
class _HeroPainter extends CustomPainter {
  _HeroPainter(this.state, Listenable frame) : super(repaint: frame);
  final TrophySavingsMilestoneState state;

  static ui.Picture? _artwork, _paper;
  static ui.FragmentShader? _shine;
  static final _paint = Paint();

  static ui.Picture _recordArtwork() {
    final recorder = ui.PictureRecorder();
    tsmPaintArtwork(Canvas(recorder));
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    state.sample();
    final scene = state.scene;
    final s = state.streamer;
    final roll = TrophySavingsMilestoneResources.roll;
    canvas
      ..save()
      ..translate(state.origin.dx, state.origin.dy)
      ..scale(state.scale)
      // Rear confetti.
      ..drawPicture(_paper ??= TsmPaper.recordStatic());
    TsmPaper.paintGlow(canvas, scene);
    for (var i = 6; i < 18; i++) {
      TsmPaper.paintPiece(canvas, scene, i);
    }
    if (s != null) TsmRibbon.paint(canvas, s, false, roll);

    // The trophy.
    final alpha = state.trophyAlpha;
    canvas
      ..save()
      ..translate(108, 96);
    paintGroup(canvas, const Rect.fromLTWH(0, 0, 176, 214), alpha, () {
      canvas.drawPicture(_artwork ??= _recordArtwork());
    });
    canvas.restore();

    _cupLight(canvas, scene);
    _shimmer(canvas, scene);
    if (s != null) TsmRibbon.paint(canvas, s, true, roll);
    for (var i = 0; i < 6; i++) {
      TsmPaper.paintPiece(canvas, scene, i);
    }
    canvas.restore();
  }

  void _cupLight(Canvas canvas, TsmScene scene) {
    final age = (scene.clock - scene.contactStart) / scene.cadence;
    if (!(scene.active &&
        !scene.reduced &&
        scene.contactStart >= 0 &&
        age >= 0 &&
        age < 0.42))
      return;
    final flash =
        TsmMotion.smooth(age / 0.07) *
        (1 - TsmMotion.smooth((age - 0.11) / 0.31));
    canvas
      ..save()
      ..clipPath(TsmShapes.bowl)
      ..drawPath(
        TsmShapes.facet,
        _paint
          ..color = Color.fromRGBO(
            255,
            255,
            255,
            (0.28 * flash).clamp(0.0, 1.0),
          )
          ..shader = _facetGradient,
      );
    _paint.shader = null;
    canvas
      ..drawPath(
        TsmShapes.glint,
        _paint
          ..color = Color.fromRGBO(
            255,
            255,
            255,
            (0.65 * flash).clamp(0.0, 1.0),
          ),
      )
      ..restore();
  }

  static final _facetGradient = ui.Gradient.linear(
    const Offset(158, 128),
    const Offset(184, 199),
    [rgb(0xFFFCE3), rgb(0xFFF4BB)],
  );

  void _shimmer(Canvas canvas, TsmScene scene) {
    final program = TrophySavingsMilestoneResources.shimmer;
    if (program == null) return;
    final age =
        (scene.clock - scene.contactStart) / math.max(0.001, scene.cadence);
    final visible =
        scene.active &&
        !scene.reduced &&
        scene.contactStart >= 0 &&
        age >= 0 &&
        age < 0.30;
    if (!visible) return;
    final travel = TsmMotion.clamp(age / 0.22);
    final sweep = 123 + 160 * (1 - (1 - travel) * (1 - travel));
    final strength =
        TsmMotion.smooth(age / 0.035) *
        (1 - TsmMotion.smooth((age - 0.08) / 0.22));
    if (strength <= 0) return;
    final shader = _shine ??= program.fragmentShader();
    shader
      ..setFloat(0, sweep)
      ..setFloat(1, strength);
    canvas
      ..save()
      ..clipPath(TsmShapes.gold)
      ..drawRect(
        const Rect.fromLTWH(130, 90, 130, 180),
        _paint
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      )
      ..restore();
    _paint.shader = null;
  }

  @override
  bool shouldRepaint(_HeroPainter old) => true;
}
