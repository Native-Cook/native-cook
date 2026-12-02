import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'driver.dart';
import 'motion.dart';

typedef _M = SkyMotion;

/// The sky shader, loaded once.
abstract final class SkyTimeScrubResources {
  static ui.FragmentProgram? sky;
  static Future<void>? _loading;
  static bool get ready => sky != null;
  static bool get started => _loading != null;
  // Once loaded, answer with a fresh future: the first one may belong to a zone that is gone
  // (a widget test's fake async), and awaiting it from another zone never completes.
  static Future<void> load() => ready
      ? Future.value()
      : _loading ??= () async {
          sky = await ui.FragmentProgram.fromAsset(
            'lib/blocks/pickers/sky_time_scrub/sky_time_scrub.frag',
          );
        }();
}

const _regular = 'SkyTimeScrubInterRegular';
const _medium = 'SkyTimeScrubInterMedium';
const _semiBold = 'SkyTimeScrubInterSemiBold';

/// A sky you scrub through the day: a ruler under a physically lit sky (sunset, dusk, night, noon),
/// a chip with the time, solar times that tick as the scrub crosses them, and three controls.
/// Swift's sound cues are left out (the Flutter app plays no sound); haptics are kept.
class SkyTimeScrub extends StatefulWidget {
  const SkyTimeScrub({
    super.key,
    this.autoPlay = true,
    this.now = 1086,
    this.haptics = true,
    this.turbidity = 2,
    this.previewTime,
  });

  static const loop = SkyMotion.loop;
  final bool autoPlay;

  /// Minutes after midnight the screen calls "now" (18:06).
  final double now;
  final bool haptics;
  final double turbidity;

  /// Freezes the film at one moment (taken `% loop`).
  final double? previewTime;

  @override
  State<SkyTimeScrub> createState() => SkyTimeScrubState();
}

enum _Hit { none, ruler, sun, chip, dismiss, sunButton, location, grid }

class SkyTimeScrubState extends State<SkyTimeScrub>
    with SingleTickerProviderStateMixin, EngineClock {
  late SkyDriver driver = SkyDriver(now: widget.now);
  final frame = ValueNotifier(0);
  final shown = SkyPose();
  final valueLabel = ValueNotifier('');
  SkyLayout? layout;
  bool scheduleOpen = false, hintDismissed = false;

  // SwiftUI animations of view state: the schedule's panel (0.12 s) and the hint's fade (0.16 s).
  double _revealFrom = 0,
      _revealTo = 0,
      _revealAt = -10,
      _hintFrom = 1,
      _hintTo = 1,
      _hintAt = -10;
  // Button presses: the spring of SkyTimeScrubButtonStyle per control (sun, location, grid).
  final _pressTo = [1.0, 1.0, 1.0],
      _pressFrom = [1.0, 1.0, 1.0],
      _pressVel = [0.0, 0.0, 0.0];
  final _pressAt = [-10.0, -10.0, -10.0];
  static const _pressK = 322.3, _pressC = 30.5;

  _Hit _hit = _Hit.none;
  int? _pointer;
  Offset _start = Offset.zero;
  VelocityTracker? _velocity;

  bool get hintLive => !hintDismissed && !scheduleOpen;
  double reveal(double t) => _tween(_revealFrom, _revealTo, _revealAt, .12, t);
  double hintFade(double t) => _tween(_hintFrom, _hintTo, _hintAt, .16, t);

  static double _tween(
    double from,
    double to,
    double at,
    double duration,
    double t,
  ) {
    final p = ((t - at) / duration).clamp(0.0, 1.0);
    final k = p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
    return from + (to - from) * k;
  }

  double pressScale(int i, double t) {
    if (reducedMotion) return 1;
    final at = _pressAt[i];
    return spring(
      _pressFrom[i],
      _pressTo[i],
      t - at,
      velocity: _pressVel[i],
      stiffness: _pressK,
      damping: _pressC / (2 * math.sqrt(_pressK)),
    );
  }

  bool _pressSettled(int i) =>
      now - _pressAt[i] >
      springSettleTime(
        stiffness: _pressK,
        damping: _pressC / (2 * math.sqrt(_pressK)),
        epsilon: 1e-4,
      );

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (layout == null) return true;
    return (widget.autoPlay && !reducedMotion) ||
        driver.busy ||
        now - _revealAt < .12 ||
        now - _hintAt < .16 ||
        !_pressSettled(0) ||
        !_pressSettled(1) ||
        !_pressSettled(2);
  }

  @override
  void initState() {
    super.initState();
    driver.haptics = widget.haptics;
    _sync();
    // The sky, sun and ruler are the shader: without it only the chip, rows and controls draw.
    if (!SkyTimeScrubResources.ready) {
      SkyTimeScrubResources.load().then(
        (_) {
          if (mounted) frame.value++;
        },
        onError: (Object e, StackTrace s) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: e,
            stack: s,
            library: 'sky_time_scrub',
          ),
        ),
      );
    }
  }

  @override
  void didUpdateWidget(SkyTimeScrub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.now != widget.now) driver = SkyDriver(now: widget.now);
    driver.haptics = widget.haptics;
    _sync();
    wake();
  }

  /// The pose to draw: the frozen film moment, or the driver's.
  void _sync() {
    final preview = widget.previewTime;
    if (preview != null) {
      driver.timeline.sample(reducedMotion ? 0 : preview, shown);
    } else {
      shown.copyFrom(driver.pose);
    }
    valueLabel.value = _M.label(
      shown.minutes,
      driver.timeline.day,
      driver.timeline.now,
    );
    frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    driver.frame(
      now,
      dt,
      auto: widget.autoPlay,
      reduce: reducedMotion,
      projection: l.projection,
    );
    _sync();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (widget.previewTime != null) _sync();
  }

  @override
  void dispose() {
    frame.dispose();
    valueLabel.dispose();
    super.dispose();
  }

  // MARK: actions

  void travel(double minutes) {
    driver.travel(minutes, reduce: reducedMotion, clock: now);
    wake();
  }

  void toggleSchedule() {
    final before = hintLive;
    setState(() => scheduleOpen = !scheduleOpen);
    _revealFrom = reveal(now);
    _revealTo = scheduleOpen ? 1 : 0;
    _revealAt = reducedMotion ? now - 1 : now;
    _hintChanged(before);
    if (widget.haptics) HapticFeedback.mediumImpact();
    wake();
    frame.value++;
  }

  void dismissHint() {
    final before = hintLive;
    setState(() => hintDismissed = true);
    _hintChanged(before);
    wake();
    frame.value++;
  }

  void _hintChanged(bool before) {
    if (before == hintLive) return;
    _hintFrom = hintFade(now);
    _hintTo = hintLive ? 1 : 0;
    _hintAt = reducedMotion ? now - 1 : now;
  }

  void _press(int i, bool down) {
    _pressFrom[i] = pressScale(i, now);
    _pressVel[i] = 0;
    _pressTo[i] = down ? .97 : 1;
    _pressAt[i] = now;
    wake();
  }

  // MARK: touch

  (double elevation, double x, double y) _sun(SkyLayout l) {
    final (e, x) = _M.solar(shown.minutes, driver.timeline.day);
    final night = e < -2;
    final y = night
        ? _M.arch(x, l.arcCentre / l.s, l.arcAmplitude / l.s) * l.s
        : l.horizon - _M.sunHeight(e, driver.timeline.day, l.projection) * l.s;
    return (e, x, y);
  }

  _Hit _hitAt(Offset p, SkyLayout l) {
    final controls = SkyControls(l);
    for (var i = 0; i < 3; i++) {
      if (controls.rect(i).contains(p))
        return const [_Hit.sunButton, _Hit.location, _Hit.grid][i];
    }
    if (hintLive && dismissRect(l).contains(p)) return _Hit.dismiss;
    if (chipVisible && chipHitRect(l).contains(p)) return _Hit.chip;
    final (e, x, y) = _sun(l);
    final night = e < -2;
    if (!(night && shown.held < .3) &&
        Rect.fromCenter(
          center: Offset(x * l.s, y),
          width: 48,
          height: 48,
        ).contains(p)) {
      return _Hit.sun;
    }
    if (Rect.fromLTWH(
      20 * l.s,
      l.rulerY - 40 * l.s,
      l.width - 40 * l.s,
      88 * l.s,
    ).contains(p))
      return _Hit.ruler;
    return _Hit.none;
  }

  bool get chipVisible =>
      shown.held > .001 ||
      _M.diff(_M.wrap(shown.minutes), driver.timeline.now) > 1;

  Rect chipHitRect(SkyLayout l) {
    final chipMax = math.min(
      l.width - 32 * l.s,
      220 * l.s * math.max(1, l.textScale),
    );
    return Rect.fromLTWH(
      (l.width - chipMax) / 2,
      l.chipY,
      chipMax,
      math.max(48 * l.s, 28 * l.s),
    );
  }

  Rect dismissRect(SkyLayout l) => Rect.fromLTWH(
    l.width - l.hintX - 16 * l.s - 24,
    l.hintY + l.hintH / 2 - 24,
    48,
    48,
  );

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || _pointer != null || widget.previewTime != null) return;
    _hit = _hitAt(e.localPosition, l);
    if (_hit == _Hit.none) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    switch (_hit) {
      case _Hit.ruler || _Hit.sun:
        _velocity = VelocityTracker.withKind(e.kind)
          ..addPosition(e.timeStamp, e.position);
        driver.begin(sun: _hit == _Hit.sun, clock: now);
        driver.move(0);
      case _Hit.sunButton:
        _press(0, true);
      case _Hit.location:
        _press(1, true);
      case _Hit.grid:
        _press(2, true);
      default:
        break;
    }
    wake();
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (e.pointer != _pointer || l == null) return;
    if (_hit == _Hit.ruler || _hit == _Hit.sun) {
      _velocity?.addPosition(e.timeStamp, e.position);
      driver.move((e.localPosition.dx - _start.dx) / l.s);
      wake();
    }
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    final l = layout;
    if (e.pointer != _pointer || l == null) return;
    _pointer = null;
    final inside = !cancel && _hitAt(e.localPosition, l) == _hit;
    switch (_hit) {
      case _Hit.ruler || _Hit.sun:
        _velocity?.addPosition(e.timeStamp, e.position);
        final v = cancel ? 0.0 : _velocity!.getVelocity().pixelsPerSecond.dx;
        driver.move((e.localPosition.dx - _start.dx) / l.s);
        driver.end(v / l.s, reduce: reducedMotion);
      case _Hit.sunButton:
        _press(0, false);
        if (inside) travel(driver.timeline.day.sunset);
      case _Hit.location:
        _press(1, false);
        if (inside) travel(driver.timeline.now);
      case _Hit.grid:
        _press(2, false);
        if (inside) toggleSchedule();
      case _Hit.chip:
        if (inside) travel(driver.timeline.now);
      case _Hit.dismiss:
        if (inside) dismissHint();
      case _Hit.none:
        break;
    }
    _hit = _Hit.none;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final fontScale = media.textScaler.scale(17) / 17;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final old = layout;
        if (old == null ||
            old.width != size.width ||
            old.height != size.height ||
            old.textScale != fontScale) {
          layout = SkyLayout(
            width: size.width,
            height: size.height,
            top: media.padding.top,
            bottom: media.padding.bottom,
            fontScale: fontScale,
          );
          if (old == null)
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
        }
        final l = layout!;
        final controls = SkyControls(l);
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: (e) => _up(e, cancel: true),
                child: CustomPaint(
                  painter: _SkyPainter(
                    this,
                    MediaQuery.devicePixelRatioOf(context),
                  ),
                  size: Size.infinite,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: Rect.fromLTWH(
                20 * l.s,
                l.rulerY - 40 * l.s,
                l.width - 40 * l.s,
                88 * l.s,
              ),
              child: ValueListenableBuilder(
                valueListenable: valueLabel,
                builder: (context, value, _) => Semantics(
                  container: true,
                  label: 'Time of day',
                  value: value,
                  increasedValue: _M.label(
                    shown.minutes + 15,
                    driver.timeline.day,
                    driver.timeline.now,
                  ),
                  decreasedValue: _M.label(
                    shown.minutes - 15,
                    driver.timeline.day,
                    driver.timeline.now,
                  ),
                  hint:
                      'Hold and slide to preview the light. Swipe up or down to adjust by fifteen minutes.',
                  onIncrease: () => travel(shown.minutes + 15),
                  onDecrease: () => travel(shown.minutes - 15),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            for (var i = 0; i < 3; i++)
              Positioned.fromRect(
                rect: controls.rect(i),
                child: Semantics(
                  container: true,
                  button: true,
                  label: [
                    'Preview sunset',
                    'Velora. Return to now',
                    scheduleOpen ? 'Hide solar times' : 'Show solar times',
                  ][i],
                  onTap: [
                    () => travel(driver.timeline.day.sunset),
                    () => travel(driver.timeline.now),
                    toggleSchedule,
                  ][i],
                  child: const SizedBox.expand(),
                ),
              ),
            if (hintLive)
              Positioned.fromRect(
                rect: dismissRect(l),
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Dismiss time travel hint',
                  onTap: dismissHint,
                  child: const SizedBox.expand(),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The three controls' rects (sun, location, grid) on the controls row.
class SkyControls {
  SkyControls(this.l);
  final SkyLayout l;
  static const _x = [31.0, 114.0, 309.0];

  double height(int i) => math.max(48, i == 1 ? l.controlsH : 62 * l.s);
  Rect rect(int i) => Rect.fromLTWH(
    _x[i] * l.s,
    l.controlsY,
    (i == 1 ? 175 : 62) * l.s,
    height(i),
  );
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.state, this.dpr) : super(repaint: state.frame);
  final SkyTimeScrubState state;
  final double dpr;

  static final _uniforms = Float64List(24);
  static final _lastSky = Float64List(24);
  static ui.FragmentShader? _skyShader, _cutShader;
  static ui.Image? _skyImage;
  static Size _skySize = Size.zero;
  static final _tint = List<double>.filled(9, 0);
  static final _fill = Paint();
  static final _shaderPaint = Paint();
  static final _image = Paint()..filterQuality = FilterQuality.low;
  static final _iconStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final _closeStroke = Paint()..style = PaintingStyle.stroke;
  static final _hairline = Paint()..style = PaintingStyle.stroke;
  static final _rim = Path()..fillType = PathFillType.evenOdd;
  static final _path = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    final pose = state.shown;
    final day = state.driver.timeline.day, now = state.driver.timeline.now;
    final (e, sunX) = _M.solar(pose.minutes, day);
    _M.skyTint(e, _tint);
    final t = state.now;
    final reduce = state.reducedMotion;

    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x020203));
    final program = SkyTimeScrubResources.sky;
    if (program != null) {
      final u = _uniforms;
      u[0] = l.s / 3;
      u[1] = l.horizon / l.s;
      u[2] = l.arcCentre / l.s;
      u[3] = l.arcAmplitude / l.s;
      u[4] = l.rulerY / l.s;
      u[5] = (_M.wrap(pose.minutes) - now) / 2.5;
      u[6] = sunX;
      u[7] = _M.sunHeight(e, day, l.projection);
      u[8] = e;
      u[9] = pose.ev;
      u[10] = _M.evTarget(e);
      u[11] = pose.held;
      u[12] = pose.press;
      u[13] = _M.clamp(state.widget.turbidity, 2, 8);
      u[14] = 0;
      u[15] = 1;
      u[16] = 107 / 255;
      u[17] = 131 / 255;
      u[18] = 216 / 255;
      u[19] = 0;
      u[20] = 2 / 255;
      u[21] = 2 / 255;
      u[22] = 3 / 255;
      u[23] = 0;
      _drawSky(canvas, size, program);
      final cut = _cutShader ??= program.fragmentShader();
      u[0] = l.s;
      u[14] = 1;
      for (var i = 0; i < 24; i++) {
        cut.setFloat(i, u[i]);
      }
      canvas.drawRect(Offset.zero & size, _shaderPaint..shader = cut);
    }

    _chip(canvas, l, pose, day, now, reduce);
    final reveal = state.reveal(t);
    if (reveal > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(24 * l.s, l.scheduleY, 354 * l.s, l.scheduleH),
          Radius.circular(29.5 * l.s),
        ),
        _fill..color = rgb(0x121222, reveal),
      );
    }
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(40 * l.s, l.scheduleY, l.width - 80 * l.s, l.scheduleH),
    );
    _row(
      canvas,
      l,
      0,
      'Solar noon',
      day.noon,
      0x75D9C7,
      pose,
      day,
      now,
      reveal,
    );
    _row(canvas, l, 1, 'Sunset', day.sunset, 0xFFA34E, pose, day, now, reveal);
    _row(
      canvas,
      l,
      2,
      'Night starts',
      day.night,
      0xEF7897,
      pose,
      day,
      now,
      reveal,
    );
    canvas.restore();
    _hint(canvas, l, pose, reduce, t);
    _controls(canvas, l, t);
  }

  /// Layer 0: the sky at a third of the size, rasterised at 1 px per point and scaled up (Swift's
  /// drawingGroup at displayScale 3), redrawn only when a uniform changed.
  void _drawSky(Canvas canvas, Size size, ui.FragmentProgram program) {
    var same = _skyImage != null && _skySize == size;
    for (var i = 0; i < 24 && same; i++) {
      if (_lastSky[i] != _uniforms[i]) same = false;
    }
    if (!same) {
      final shader = _skyShader ??= program.fragmentShader();
      for (var i = 0; i < 24; i++) {
        shader.setFloat(i, _uniforms[i]);
        _lastSky[i] = _uniforms[i];
      }
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder)..scale(3);
      c.drawRect(
        Rect.fromLTWH(0, 0, size.width / 3, size.height / 3),
        Paint()..shader = shader,
      );
      final picture = recorder.endRecording();
      _skyImage?.dispose();
      _skyImage = picture.toImageSync(size.width.ceil(), size.height.ceil());
      picture.dispose();
      _skySize = size;
    }
    final image = _skyImage!;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      _image,
    );
  }

  TextStyle _style(
    String family,
    double size,
    Color color, {
    bool tabular = false,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: color,
    fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
  );

  void _chip(
    Canvas canvas,
    SkyLayout l,
    SkyPose pose,
    SkyDay day,
    double now,
    bool reduce,
  ) {
    final label = _M.label(pose.minutes, day, now);
    final chipMax = math.min(
      l.width - 32 * l.s,
      220 * l.s * math.max(1, l.textScale),
    );
    final size = 14 * l.s * l.textScale;
    final measured =
        textPainter(label, _style(_medium, size, rgb(0xF3F5F8))).width +
        32 * l.s;
    final width = _M.clamp(measured, 76 * l.s, chipMax);
    final height = math.max(28 * l.s, (20 * l.textScale + 8) * l.s);
    final away = _M.diff(_M.wrap(pose.minutes), now) > 1;
    final base = away ? 1.0 : _M.clamp(pose.held * 4);
    final opacity =
        base *
        (state.hintLive && !reduce
            ? 1 - _M.smooth((pose.hint - .12) / .26)
            : 1);
    if (opacity <= 0) return;
    final c = _tint;
    final bg = Color.fromARGB(
      255,
      _M.round(_M.mix(34, c[3], .25)).toInt(),
      _M.round(_M.mix(60, c[4], .25)).toInt(),
      _M.round(_M.mix(99, c[5], .25)).toInt(),
    );
    final rect = Rect.fromLTWH((l.width - width) / 2, l.chipY, width, height);
    paintGroup(canvas, rect, opacity, () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(14 * l.s)),
        _fill..color = bg,
      );
      final p = textPainter(
        label,
        _style(_medium, size, rgb(0xF3F5F8), tabular: true),
      );
      p.paint(canvas, rect.center - Offset(p.width / 2, p.height / 2));
    });
  }

  void _row(
    Canvas canvas,
    SkyLayout l,
    int index,
    String title,
    double minutes,
    int hex,
    SkyPose pose,
    SkyDay day,
    double now,
    double reveal,
  ) {
    final age = pose.ticks[index];
    final env = age >= 0 && age < .3 ? math.exp(-age / .09) : 0.0;
    final opacity =
        .55 +
        .45 * math.max(_M.smooth((pose.wake - index * .04) / .22), reveal);
    final alpha = (opacity * 100).round() / 100;
    int channel(int v) {
      final dim = (v * .78 + .5).floorToDouble();
      return _M
          .round(
            math.pow(
                  _M.mix(
                    math.pow(dim / 255, 2.2).toDouble(),
                    math.pow(v / 255, 2.2).toDouble(),
                    env,
                  ),
                  1 / 2.2,
                ) *
                255,
          )
          .toInt();
    }

    final color = Color.fromARGB(
      (alpha * 255).round(),
      channel(hex >> 16 & 255),
      channel(hex >> 8 & 255),
      channel(hex & 255),
    );
    final top = l.scheduleY + index * l.rowH, mid = top + l.rowH / 2;
    final left = 40 * l.s, right = l.width - 40 * l.s;
    final titleP = textPainter(
      title,
      _style(_regular, 13 * l.s * l.textScale, rgb(0xF3F5F8, alpha)),
    );
    final valueP = textPainter(
      _M.label(minutes, day, now, named: false),
      _style(_semiBold, 26 * l.s * l.textScale, color, tabular: true),
    );
    if (l.largeText) {
      titleP.paint(
        canvas,
        Offset(
          left,
          top + (l.rowH - titleP.height - 8 * l.s - valueP.height) / 2,
        ),
      );
      valueP.paint(
        canvas,
        Offset(
          left,
          top + (l.rowH + titleP.height + 8 * l.s - valueP.height) / 2,
        ),
      );
      return;
    }
    titleP.paint(canvas, Offset(left, mid - titleP.height / 2));
    final scale = 1 + .06 * env;
    canvas.save();
    canvas.translate(right, mid);
    canvas.scale(scale);
    valueP.paint(canvas, Offset(-valueP.width, -valueP.height / 2));
    canvas.restore();
  }

  void _hint(Canvas canvas, SkyLayout l, SkyPose pose, bool reduce, double t) {
    final fade = state.hintFade(t);
    final groupOpacity = (state.hintLive || fade > 0)
        ? fade * (reduce ? pose.hint : 1)
        : 0.0;
    if (groupOpacity <= 0) return;
    final h = reduce ? 1.0 : pose.hint;
    final open = _M.smooth((h - .35) / .45);
    final w = _M.mix(76 * l.s, l.hintW, open),
        tall = _M.mix(28 * l.s, l.hintH, open);
    final pillOpacity = _M.smooth((h - .26) / .12);
    final grow =
        _M.smooth((h - .1) / .3) * math.max(0, l.tipY - (l.hintY + l.hintH));
    final dotScale = .4 + .6 * _M.smooth((h - .06) / .14);
    final dotOpacity = _M.smooth((h - .06) / .1);
    final yellow = rgb(0xEEFA3C);
    paintGroup(
      canvas,
      Rect.fromLTWH(0, 0, l.width, l.height),
      groupOpacity,
      () {
        if (grow > 0)
          canvas.drawRect(
            Rect.fromLTWH(l.width / 2 - l.s, l.tipY - grow, 2 * l.s, grow),
            _fill..color = yellow,
          );
        if (dotOpacity > 0) {
          canvas.drawCircle(
            Offset(l.width / 2, l.tipY),
            5 * l.s * dotScale,
            _fill..color = rgb(0xEEFA3C, dotOpacity),
          );
        }
        if (pillOpacity <= 0) return;
        final pill = Rect.fromLTWH(
          (l.width - w) / 2,
          l.hintY + l.hintH - tall,
          w,
          tall,
        );
        paintGroup(canvas, pill, pillOpacity, () {
          canvas.save();
          canvas.clipRRect(
            RRect.fromRectAndRadius(
              pill,
              Radius.circular(_M.mix(14 * l.s, 8 * l.s, open)),
            ),
          );
          canvas.drawRect(pill, _fill..color = yellow);
          final contentOpacity = reduce
              ? 1.0
              : _M.smooth((pose.hint - .72) / .28);
          if (contentOpacity > 0) {
            final left = pill.center.dx - l.hintW / 2;
            paintGroup(canvas, pill, contentOpacity, () {
              final p = textPainter(
                'Long press and slide to time travel',
                _style(_medium, 13 * l.s * l.textScale, rgb(0x15180A)),
                width: math.max(0, l.hintW - 10 * l.s - 4 * l.s - 24 * l.s),
              );
              p.paint(
                canvas,
                Offset(left + 10 * l.s, pill.center.dy - p.height / 2),
              );
              _closeIcon(
                canvas,
                Offset(left + l.hintW - 4 * l.s - 12 * l.s, pill.center.dy),
                16 * l.s,
              );
            });
          }
          canvas.restore();
        });
      },
    );
  }

  void _closeIcon(Canvas canvas, Offset centre, double size) {
    canvas.save();
    canvas.translate(centre.dx - size / 2, centre.dy - size / 2);
    canvas.scale(size / 16);
    canvas.drawCircle(const Offset(8, 8), 7, _fill..color = rgb(0x15180A));
    _closeStroke
      ..color = rgb(0xEEFA3C)
      ..strokeWidth = 1.4;
    canvas.drawLine(
      const Offset(5.5, 5.5),
      const Offset(10.5, 10.5),
      _closeStroke,
    );
    canvas.drawLine(
      const Offset(10.5, 5.5),
      const Offset(5.5, 10.5),
      _closeStroke,
    );
    canvas.restore();
  }

  void _controls(Canvas canvas, SkyLayout l, double t) {
    final controls = SkyControls(l);
    final c = _tint;
    final rimAlpha = .35 * (.2126 * c[3] + .7152 * c[4] + .0722 * c[5]) / 255;
    final rimColor = Color.fromARGB(
      (rimAlpha * 255).round(),
      _M.round(c[3]).toInt(),
      _M.round(c[4]).toInt(),
      _M.round(c[5]).toInt(),
    );
    for (var i = 0; i < 3; i++) {
      final rect = controls.rect(i);
      final scale = state.pressScale(i, t);
      final opacity = scale < 1 ? .7 : 1.0;
      final radius = 31 * l.s;
      paintAbout(canvas, rect.center, scale: scale, () {
        paintGroup(canvas, rect, opacity, () {
          final r = math.min(radius, rect.height / 2);
          final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r));
          canvas.drawRRect(rrect, _fill..color = rgb(0x151619));
          final hw = 1 / dpr;
          canvas.drawRRect(
            rrect.deflate(hw / 2),
            _hairline
              ..color = rgb(0x292B30)
              ..strokeWidth = hw,
          );
          _topRim(rect, r);
          canvas.drawPath(_rim, _fill..color = rimColor);
          final icon = 20 * l.s;
          if (i == 1) {
            final text = textPainter(
              'Velora',
              _style(_regular, 13 * l.s * l.textScale, rgb(0xF3F5F8)),
            );
            if (l.largeText) {
              final total = icon + 8 * l.s + text.height;
              final top = rect.center.dy - total / 2;
              _icon(
                canvas,
                'location',
                Offset(rect.center.dx, top + icon / 2),
                icon,
              );
              text.paint(
                canvas,
                Offset(rect.center.dx - text.width / 2, top + icon + 8 * l.s),
              );
            } else {
              final total = icon + 8 * l.s + text.width;
              final left = rect.center.dx - total / 2;
              _icon(
                canvas,
                'location',
                Offset(left + icon / 2, rect.center.dy),
                icon,
              );
              text.paint(
                canvas,
                Offset(left + icon + 8 * l.s, rect.center.dy - text.height / 2),
              );
            }
          } else {
            _icon(canvas, i == 0 ? 'sun' : 'grid', rect.center, icon);
          }
        });
      });
    }
  }

  /// SkyTimeScrubTopRim: RN's top-only border following the capsule's top quarter-arcs.
  void _topRim(Rect rect, double r) {
    _rim.reset();
    void half(double sy, double ty) {
      Offset at(double x, double y) =>
          Offset(rect.left + x, rect.top + ty + y * sy);
      _rim.moveTo(at(0, r).dx, at(0, r).dy);
      _rim.arcTo(
        Rect.fromLTWH(rect.left, rect.top + ty, 2 * r, 2 * r * sy),
        math.pi,
        math.pi / 2,
        false,
      );
      final p = at(rect.width - r, 0);
      _rim.lineTo(p.dx, p.dy);
      _rim.arcTo(
        Rect.fromLTWH(rect.right - 2 * r, rect.top + ty, 2 * r, 2 * r * sy),
        -math.pi / 2,
        math.pi / 2,
        false,
      );
      _rim.close();
    }

    half(1, 0);
    half((r - 1) / r, 1);
  }

  void _icon(Canvas canvas, String kind, Offset centre, double size) {
    canvas.save();
    canvas.translate(centre.dx - size / 2, centre.dy - size / 2);
    canvas.scale(size / 24);
    final muted = rgb(0xAEB3C1);
    final c = _tint;
    switch (kind) {
      case 'location':
        _path
          ..reset()
          ..moveTo(3, 10.3)
          ..lineTo(21, 3)
          ..lineTo(13.6, 21)
          ..lineTo(11.1, 12.9)
          ..close();
        canvas.drawPath(
          _path,
          _fill
            ..color = Color.fromARGB(
              255,
              _M.round(_M.mix(68, c[3], .2)).toInt(),
              _M.round(_M.mix(194, c[4], .2)).toInt(),
              _M.round(_M.mix(245, c[5], .2)).toInt(),
            ),
        );
      case 'grid':
        _fill.color = muted;
        canvas.drawRRect(
          RRect.fromLTRBR(3, 4, 13, 11, const Radius.circular(1)),
          _fill,
        );
        canvas.drawRRect(
          RRect.fromLTRBR(3, 14, 13, 20, const Radius.circular(1)),
          _fill,
        );
        canvas.drawRRect(
          RRect.fromLTRBR(16, 4, 21, 20, const Radius.circular(1)),
          _fill,
        );
      default:
        canvas.drawCircle(const Offset(12, 12), 4, _fill..color = muted);
        _iconStroke
          ..color = muted
          ..strokeWidth = 1.5;
        for (var i = 0; i < _sunLines.length; i += 4) {
          canvas.drawLine(
            Offset(_sunLines[i], _sunLines[i + 1]),
            Offset(_sunLines[i + 2], _sunLines[i + 3]),
            _iconStroke,
          );
        }
    }
    canvas.restore();
  }

  static const _sunLines = <double>[
    12, 2, 12, 4, 12, 20, 12, 22, 2, 12, 4, 12, 20, 12, 22, 12, //
    5, 5, 6.5, 6.5, 17.5, 17.5, 19, 19, 5, 19, 6.5, 17.5, 17.5, 6.5, 19, 5,
  ];

  @override
  bool shouldRepaint(_SkyPainter old) => old.dpr != dpr;
}
