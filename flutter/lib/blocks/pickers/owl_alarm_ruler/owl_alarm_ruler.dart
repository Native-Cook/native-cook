import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _T = OwlTheme;
typedef _M = OwlMotion;

const _dir = 'lib/blocks/pickers/owl_alarm_ruler';

/// The mascot and its pupil (Swift's bundled PNGs, as webp).
class OwlAlarmRulerResources {
  static ui.Image? mascot, pupil;
  static Future<void>? _loading;

  static bool get ready => mascot != null && pupil != null;

  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name.webp');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static Future<void> _load() async {
    // One by one: `Future.wait` over asset loads breaks under flutter test.
    mascot = await _image('mascot');
    pupil = await _image('pupil');
  }
}

/// An onboarding step that sets an alarm: an owl at a laptop above "You chose your goal. Now set the
/// alarm.", a rolling clock (digit wheels, an AM/PM card that flips), a ruler of five-minute ticks under a
/// red needle and an orange "Set alarm for 1:05 PM" button. The owl leans and looks with the ruler's
/// speed, blinks, and jumps when the button is pressed; the light band behind it turns with the hour.
///
/// [autoPlay]: a 10 s film drags the ruler three times (across noon once), then presses the button.
/// A touch on the ruler catches it and drags it (it glides on to a whole tick when let go); the button
/// startles the owl. 2 s after the last touch it eases home to 1:05 PM and the film restarts.
/// Reduce Motion: no film, no lean, eyes, bend or jump; the ruler still drags and the AM/PM card fades.
class OwlAlarmRuler extends StatefulWidget {
  const OwlAlarmRuler({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = OwlMotion.loop;

  @override
  State<OwlAlarmRuler> createState() => OwlAlarmRulerState();
}

enum _Target { ruler, cta, back }

class OwlAlarmRulerState extends State<OwlAlarmRuler>
    with SingleTickerProviderStateMixin, EngineClock {
  late OwlEngine engine;
  final frame = OwlFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _OwlPainter(this, _repaint);

  bool _started = false, _moving = true;
  double labelTick = 0, _labelAt = -1, _lastTick = 0, _lastHaptic = -1;

  // The back button's press (a plain ease, as in Swift).
  double backValue = 0, _backFrom = 0, _backTo = 0, _backAt = -1e9;

  // The finger.
  int? _pointer;
  _Target? _target;
  Offset _origin = Offset.zero, _previous = Offset.zero;
  double _previousTime = 0, _velocity = 0;
  bool _rejected = false;

  Size size = Size.zero;
  double top = 0, bottom = 0;

  bool get still => engine.still;
  String get label => _M.timeLabel(labelTick);

  @override
  void initState() {
    super.initState();
    engine = _M.createEngine(0, widget.autoPlay, false);
    _sample(0, notify: false);
    if (!OwlAlarmRulerResources.ready) {
      OwlAlarmRulerResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void didUpdateWidget(OwlAlarmRuler old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay)
      engine = _M.setAutoPlay(engine, widget.autoPlay, reducedMotion, now);
    _sample(now, notify: false);
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    engine = _M.setAutoPlay(
      engine,
      widget.autoPlay,
      reduced,
      now,
      fresh: !_started,
    );
    _sample(now, notify: false);
  }

  @override
  bool get moving => widget.previewTime == null && _moving;

  @override
  void onTick(double now, double dt) {
    _started = true;
    _sample(now);
  }

  void _sample(double time, {bool notify = true}) {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.frameAt(preview, frame);
      _setLabel(_M.jsRound(frame.pos), notify);
      _moving = false;
      _repaint.value++;
      return;
    }
    final e = engine;
    final haptic = _M.step(e, time, frame);
    final tick = _M.jsRound(frame.pos);
    if (tick != _lastTick) {
      if (haptic && time - _lastHaptic >= _M.hapticGap) {
        HapticFeedback.selectionClick();
        _lastHaptic = time;
      }
      _lastTick = tick;
    }
    if (tick != labelTick && time - _labelAt >= _M.labelGap) {
      _labelAt = time;
      _setLabel(tick, notify);
    }
    backValue = _backPress(time);
    _moving =
        e.mode != _M.live ||
        e.dragging ||
        e.glideAt >= 0 ||
        frame.startle >= 0 ||
        frame.press > .001 ||
        e.fx.abs() > .01 ||
        e.fv.abs() > .1 ||
        (e.attention > .005 && e.attention < .995) ||
        (frame.flip - e.flipTo).abs() > .05 ||
        frame.blink > 0 ||
        (e.autoPlay && !e.still) ||
        (backValue - _backTo).abs() > .0001 ||
        _pointer != null;
    _repaint.value++;
  }

  void _setLabel(double tick, bool notify) {
    if (tick == labelTick) return;
    labelTick = tick;
    if (notify && mounted) setState(() {});
  }

  double _backPress(double time) {
    final duration = _backTo == 1 ? _M.pressIn : _M.pressOut;
    return _M.lerp(
      _backFrom,
      _backTo,
      _M.easeOut(_M.seg(time, _backAt, _backAt + duration)),
    );
  }

  void _setBack(bool pressed, double time) {
    _backFrom = _backPress(time);
    _backTo = pressed ? 1 : 0;
    _backAt = time;
  }

  // MARK: touch

  Rect get rulerRect =>
      Rect.fromLTWH(0, top + _T.touchTop, size.width, _T.touchH);

  Rect get ctaRect => Rect.fromLTWH(
    _T.screenInset,
    size.height - bottom - _T.ctaBottom - _T.ctaH,
    size.width - 2 * _T.screenInset,
    _T.ctaH,
  );

  Rect get backCircle =>
      Rect.fromLTWH(_T.backInset, top + _T.headerTop, _T.backD, _T.backD);

  Rect get backRect => backCircle.inflate((_T.hit - _T.backD) / 2 + 2);

  static double _seconds(PointerEvent e) => e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent event) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = event.localPosition;
    final _Target target;
    if (rulerRect.contains(p)) {
      target = _Target.ruler;
      _M.rulerDown(engine, now);
    } else if (ctaRect.contains(p)) {
      target = _Target.cta;
      _M.pressDown(engine, now);
    } else if (backRect.contains(p)) {
      target = _Target.back;
      _setBack(true, now);
    } else {
      return;
    }
    _pointer = event.pointer;
    _target = target;
    _origin = _previous = p;
    _previousTime = _seconds(event);
    _velocity = 0;
    _rejected = false;
    _after();
  }

  void _move(PointerEvent event) {
    if (event.pointer != _pointer || _target != _Target.ruler || _rejected)
      return;
    final p = event.localPosition, time = _seconds(event);
    final dx = p.dx - _origin.dx, dy = p.dy - _origin.dy;
    if (!engine.dragging && dy.abs() > 14) {
      _rejected = true;
      _M.release(engine, now, 0, _T.rulerSpacing);
    } else {
      if (!engine.dragging && dx.abs() > 6) _M.dragStart(engine, now);
      if (time > _previousTime)
        _velocity = (p.dx - _previous.dx) / (time - _previousTime);
      _M.dragMove(engine, now, dx, _velocity, _T.rulerSpacing);
    }
    _previous = p;
    _previousTime = time;
    _after();
  }

  void _up(PointerEvent event, {required bool ended}) {
    if (event.pointer != _pointer) return;
    final time = _seconds(event);
    switch (_target) {
      case _Target.ruler:
        if (!_rejected) {
          if (time - _previousTime > .1 || !ended) _velocity = 0;
          _M.release(engine, now, _velocity, _T.rulerSpacing);
        }
      case _Target.cta:
        _M.pressUp(engine, now, false);
        if (ended && ctaRect.contains(event.localPosition)) _commit();
      case _Target.back:
        _setBack(false, now);
      case null:
        break;
    }
    _pointer = null;
    _target = null;
    _after();
  }

  void _commit() {
    HapticFeedback.mediumImpact(); // Swift: a success notification
    if (!engine.still && now - engine.startleAt >= _M.stEnd)
      engine.startleAt = now;
    engine.lastTouch = now;
  }

  void _after() {
    _sample(now);
    wake();
  }

  void _adjust(double direction) {
    _M.stepBy(engine, now, direction);
    _after();
  }

  void _activateCta() {
    _M.pressDown(engine, now);
    _M.pressUp(engine, now, false);
    _commit();
    _after();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    top = padding.top;
    bottom = padding.bottom;
    return LayoutBuilder(
      builder: (context, box) {
        size = box.biggest;
        final w = size.width;
        final value = label;
        Widget at(Rect r, Widget child) =>
            Positioned.fromRect(rect: r, child: child);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: (e) => _up(e, ended: true),
          onPointerCancel: (e) => _up(e, ended: false),
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(child: CustomPaint(painter: _painter)),
              ),
              at(
                backRect,
                Semantics(
                  container: true,
                  button: true,
                  label: _T.a11yBack,
                  onTap: () {},
                  child: const SizedBox.expand(),
                ),
              ),
              at(
                Rect.fromLTWH(0, top + _T.headline[0] - _T.ascent * 30, w, 70),
                Semantics(
                  container: true,
                  header: true,
                  label: '${_T.line1} ${_T.line2}',
                  child: const SizedBox.expand(),
                ),
              ),
              at(
                rulerRect,
                Semantics(
                  container: true,
                  slider: true,
                  label: _T.a11yRuler,
                  hint: _T.a11yRulerHint,
                  value: value,
                  increasedValue: _M.timeLabel(labelTick + 1),
                  decreasedValue: _M.timeLabel(labelTick - 1),
                  onIncrease: () => _adjust(1),
                  onDecrease: () => _adjust(-1),
                  child: const SizedBox.expand(),
                ),
              ),
              at(
                Rect.fromLTWH(
                  0,
                  top + _T.captionBase - _T.ascent * 14.2,
                  w,
                  20,
                ),
                Semantics(
                  container: true,
                  label: _T.captionText,
                  child: const SizedBox.expand(),
                ),
              ),
              at(
                ctaRect,
                Semantics(
                  container: true,
                  button: true,
                  label: '${_T.ctaText} $value',
                  onTap: _activateCta,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

const _rounded = '.AppleSystemUIFontRounded';

TextStyle _style(
  double size,
  Color color,
  FontWeight weight, {
  double ls = 0,
  bool tabular = false,
  bool round = false,
}) => TextStyle(
  fontFamily: round ? _rounded : systemFamily(size),
  fontFamilyFallback: round ? const ['CupertinoSystemDisplay'] : null,
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: ls,
  fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
);

final _headlineStyle = _style(
  _T.headlineSize,
  _T.ink,
  FontWeight.w600,
  ls: _T.headlineLs,
);
final _timeStyle = _style(_T.timeSize, _T.ink, FontWeight.w800, round: true);
final _digitStyle = _style(
  _T.timeSize,
  _T.ink,
  FontWeight.w800,
  round: true,
  tabular: true,
);
final _meridiemStyle = _style(_T.meridiemSize, _T.ink, FontWeight.w600);
final _captionStyle = _style(_T.captionSize, _T.caption, FontWeight.w400);
final _ctaStyle = _style(
  _T.ctaSize,
  _T.white,
  FontWeight.w500,
  ls: _T.ctaLs,
  tabular: true,
);

const _hours = [
  '12',
  '1',
  '2',
  '3',
  '4',
  '5',
  '6',
  '7',
  '8',
  '9',
  '10',
  '11',
  '12',
];
const _tens = ['0', '1', '2', '3', '4', '5', '0'];
const _ones = ['0', '5', '0'];

class _OwlPainter extends CustomPainter {
  _OwlPainter(this.s, Listenable repaint) : super(repaint: repaint);

  final OwlAlarmRulerState s;
  final _pose = OwlPose();
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _path = Path();
  final _flip = Matrix4.identity();
  final _lens = Matrix4.identity()..setEntry(3, 2, -1 / 260);

  static const double _lidClose = .6;

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.frame, top = s.top;
    _M.poseOf(f, s.still, _pose);
    final p = _pose, w = size.width;
    _backdrop(canvas, size, top, p);
    _header(canvas, w, top);
    _mascot(canvas, w, top, p);
    for (var i = 0; i < 2; i++) {
      paintBaseline(
        canvas,
        textPainter(i == 0 ? _T.line1 : _T.line2, _headlineStyle),
        w / 2,
        top + _T.headline[i],
        anchor: .5,
      );
    }
    _odometer(canvas, w, top, f.pos);
    _meridiem(canvas, w, top, f.flip);
    _ruler(canvas, w, top, f.pos, p.needle);
    paintBaseline(
      canvas,
      textPainter(_T.captionText, _captionStyle),
      w / 2,
      top + _T.captionBase,
      anchor: .5,
    );
    _cta(canvas, s.ctaRect, f.press, p.arrow);
  }

  void _backdrop(Canvas canvas, Size size, double top, OwlPose p) {
    final w = size.width;
    canvas.drawRect(Offset.zero & size, _fill..color = _T.page);
    final reach = w + size.height, y0 = top + _T.diagonalY0;
    _path
      ..reset()
      ..moveTo(-reach, y0 - reach * _T.diagonalSlope)
      ..lineTo(reach, y0 + reach * _T.diagonalSlope)
      ..lineTo(reach, -reach)
      ..lineTo(-reach, -reach)
      ..close();
    paintAbout(
      canvas,
      Offset(w / 2, top + _T.sundialPivotY),
      () => canvas.drawPath(_path, _fill..color = _T.band),
      rotation: p.sundial * math.pi / 180,
    );
    final lift = clamp01(p.lift), scale = 1 - .3 * lift;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2 + _T.shadowDx, top + _T.shadowCy),
        width: _T.shadowRx * 2 * scale,
        height: _T.shadowRy * 2 * scale,
      ),
      _fill..color = _T.shadow.withValues(alpha: 1 - .45 * lift),
    );
  }

  void _header(Canvas canvas, double w, double top) {
    final back = s.backCircle;
    paintAbout(canvas, back.center, () {
      canvas.drawOval(back, _fill..color = _T.backFill);
      final cy = back.center.dy, x = back.left;
      _path
        ..reset()
        ..moveTo(x + _T.arrowArmX, cy - _T.arrowArmDy)
        ..lineTo(x + _T.arrowTipX, cy)
        ..lineTo(x + _T.arrowArmX, cy + _T.arrowArmDy)
        ..moveTo(x + _T.arrowTipX, cy)
        ..lineTo(x + _T.arrowEndX, cy);
      canvas.drawPath(
        _path,
        _stroke
          ..color = _T.ink
          ..strokeWidth = _T.arrowStroke,
      );
    }, scale: 1 - (1 - .97) * clamp01(s.backValue));

    final track = Rect.fromLTWH(
      (w - _T.trackW) / 2,
      back.center.dy - _T.trackH / 2,
      _T.trackW,
      _T.trackH,
    );
    final r = Radius.circular(_T.trackH / 2);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(track, r))
      ..drawRect(track, _fill..color = _T.track)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(track.left, track.top, _T.trackFill, _T.trackH),
          r,
        ),
        _fill..color = _T.ink,
      )
      ..restore();
  }

  void _mascot(Canvas canvas, double w, double top, OwlPose p) {
    final mascot = OwlAlarmRulerResources.mascot,
        pupil = OwlAlarmRulerResources.pupil;
    if (mascot == null || pupil == null) return;
    final rect = Rect.fromLTWH(
      w / 2 + _T.mascotDx - _T.mascotW / 2,
      top + _T.mascotY,
      _T.mascotW,
      _T.mascotH,
    );
    final pivot = Offset(
      rect.center.dx,
      rect.top + _T.mascotH * _T.mascotPivotY,
    );
    canvas
      ..save()
      ..translate(pivot.dx, pivot.dy + p.jumpY)
      ..rotate(p.lean * math.pi / 180)
      ..scale(p.sx, p.sy)
      ..translate(-pivot.dx, -pivot.dy);
    _image.color = const Color(0xFFFFFFFF);
    canvas.drawImageRect(
      mascot,
      Rect.fromLTWH(0, 0, mascot.width.toDouble(), mascot.height.toDouble()),
      rect,
      _image,
    );
    for (var i = 0; i < 2; i++) {
      _eye(canvas, rect, i, p, pupil);
    }
    canvas.restore();
  }

  void _eye(Canvas canvas, Rect image, int index, OwlPose p, ui.Image pupil) {
    final eye = _T.eyes[index], r = eye.r;
    final eyeRect = Rect.fromLTWH(
      image.left + eye.cx - r,
      image.top + eye.cy - r,
      2 * r,
      2 * r,
    );
    canvas
      ..save()
      ..clipPath(
        _path
          ..reset()
          ..addOval(eyeRect),
      );
    final rest = _T.pupilRest[index], d = _T.pupilD;
    final pupilRect = Rect.fromLTWH(
      eyeRect.left + r - d / 2 + rest.x + p.pupilDX,
      eyeRect.top + r - d / 2 + rest.y + p.pupilDY,
      d,
      d,
    );
    paintAbout(
      canvas,
      pupilRect.center,
      () => canvas.drawImageRect(
        pupil,
        Rect.fromLTWH(0, 0, pupil.width.toDouble(), pupil.height.toDouble()),
        pupilRect,
        _image,
      ),
      scale: p.pupilScale,
    );
    final blink = clamp01(p.blink);
    final upperY =
        eyeRect.top - 2 * r - 1 + (2 * r + 1 - 2 * r * (1 - _lidClose)) * blink;
    final lowerY =
        eyeRect.top + 2 * r + 1 - (2 * r + 1 - 2 * r * _lidClose) * blink;
    final lash = _T.lashH / 3;
    canvas
      ..drawRect(
        Rect.fromLTWH(eyeRect.left, upperY, eyeRect.width, eyeRect.height),
        _fill..color = _T.lid,
      )
      ..drawRect(
        Rect.fromLTWH(
          eyeRect.left,
          upperY + eyeRect.height - lash,
          eyeRect.width,
          lash,
        ),
        _fill..color = _T.lash,
      )
      ..drawRect(
        Rect.fromLTWH(eyeRect.left, lowerY, eyeRect.width, eyeRect.height),
        _fill..color = _T.lid,
      )
      ..restore();
  }

  void _odometer(Canvas canvas, double w, double top, double pos) {
    _M.wheels(pos);
    final hour = _M.wheelHour;
    final hi = hour.floor(), hf = hour - hi;
    double hourWidth(int i) =>
        textPainter(_hours[math.min(i, _hours.length - 1)], _timeStyle).width;
    var widest = 0.0;
    for (final h in _hours) {
      widest = math.max(widest, textPainter(h, _timeStyle).width);
    }
    final current = hourWidth(hi) + (hourWidth(hi + 1) - hourWidth(hi)) * hf;
    final digit = textPainter('0', _digitStyle).width;
    final colon = textPainter(':', _timeStyle);
    final total =
        widest +
        _T.colonGap +
        colon.width +
        _T.tight +
        digit +
        _T.tight +
        digit;
    final center = w / 2 + _T.timeDx - (widest - current) / 2;
    final left = center - total / 2;
    final rowTop = top + _T.timeBase - _T.ascent * _T.timeSize;
    final cell = _T.lineEm * _T.timeSize;

    _wheel(
      canvas,
      _hours,
      hour,
      Rect.fromLTWH(left, rowTop, widest, cell),
      1,
      _timeStyle,
    );
    final colonX = left + widest + _T.colonGap;
    paintBaseline(canvas, colon, colonX, top + _T.timeBase - _T.colonRise);
    final tensX = colonX + colon.width + _T.tight;
    _wheel(
      canvas,
      _tens,
      _M.wheelTens,
      Rect.fromLTWH(tensX, rowTop, digit, cell),
      .5,
      _digitStyle,
    );
    final onesX = tensX + digit + _T.tight;
    _wheel(
      canvas,
      _ones,
      _M.wheelOnes,
      Rect.fromLTWH(onesX, rowTop, digit, cell),
      .5,
      _digitStyle,
    );
  }

  void _wheel(
    Canvas canvas,
    List<String> values,
    double value,
    Rect rect,
    double anchor,
    TextStyle style,
  ) {
    canvas
      ..save()
      ..clipRect(rect);
    final cell = rect.height;
    for (var i = 0; i < values.length; i++) {
      final y = rect.top + (i - value) * cell;
      if (y > rect.bottom || y + cell < rect.top) continue;
      final x = anchor == 1 ? rect.right : rect.center.dx;
      paintBaseline(
        canvas,
        textPainter(values[i], style),
        x,
        y + _T.ascent * _T.timeSize,
        anchor: anchor,
      );
    }
    canvas.restore();
  }

  void _meridiem(Canvas canvas, double w, double top, double flip) {
    final cx = w / 2 + _T.meridiemDx;
    final baseline = top + _T.meridiemBase;
    final cy =
        baseline -
        _T.ascent * _T.meridiemSize +
        _T.lineEm * _T.meridiemSize / 2;
    final cosine = math.cos(flip * math.pi / 180);
    for (var i = 0; i < 2; i++) {
      final pm = i == 0;
      final painter = textPainter(pm ? 'PM' : 'AM', _meridiemStyle);
      if (s.still) {
        final alpha = math.max(0.0, pm ? cosine : -cosine);
        if (alpha <= 0) continue;
        paintGroup(
          canvas,
          Rect.fromCenter(
            center: Offset(cx, cy),
            width: _T.meridiemW,
            height: 40,
          ),
          alpha,
          () => paintBaseline(canvas, painter, cx, baseline, anchor: .5),
        );
        continue;
      }
      if (pm ? cosine <= 0 : cosine >= 0) continue;
      final angle = (pm ? -flip : 180 - flip) * math.pi / 180;
      _flip
        ..setIdentity()
        ..translateByDouble(cx, cy, 0, 1)
        ..multiply(_lens)
        ..rotateX(angle)
        ..translateByDouble(-cx, -cy, 0, 1);
      canvas
        ..save()
        ..transform(_flip.storage);
      paintBaseline(canvas, painter, cx, baseline, anchor: .5);
      canvas.restore();
    }
  }

  void _ruler(
    Canvas canvas,
    double w,
    double top,
    double position,
    double bend,
  ) {
    final cx = w / 2, baseline = top + _T.rulerBase;
    final limit = w / 2 - _T.screenInset - _T.tickW / 2 + .01;
    final reach = (limit / _T.rulerSpacing + _T.rulerFade).ceil() + 1;
    final zero = (position + .5).floor();
    const dark = _T.tickDark, light = _T.tickLight;
    for (var tick = zero - reach; tick <= zero + reach; tick++) {
      final distance = tick - position;
      final x = cx + distance * _T.rulerSpacing;
      final alpha =
          1 -
          clamp01(((x - cx).abs() - limit) / (_T.rulerFade * _T.rulerSpacing));
      if (alpha <= 0) continue;
      final shade = _M.tickShade(distance);
      final red = (dark[0] + (light[0] - dark[0]) * shade).round();
      final green = (dark[1] + (light[1] - dark[1]) * shade).round();
      final blue = (dark[2] + (light[2] - dark[2]) * shade).round();
      final h = _M.tickHeight(distance);
      _fill.color = Color.fromARGB((alpha * 255).round(), red, green, blue);
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - _T.tickW / 2,
          baseline - h,
          x + _T.tickW / 2,
          baseline,
          const Radius.circular(_T.tickW / 2),
        ),
        _fill,
      );
    }
    final foot = top + _T.needleCy + _T.needleH / 2;
    canvas
      ..save()
      ..translate(cx, foot)
      ..rotate(bend * math.pi / 180)
      ..translate(-cx, -foot)
      ..drawRRect(
        RRect.fromLTRBR(
          cx - _T.needleW / 2,
          foot - _T.needleH,
          cx + _T.needleW / 2,
          foot,
          const Radius.circular(_T.needleW / 2),
        ),
        _fill..color = _T.needle,
      )
      ..restore();
  }

  void _cta(Canvas canvas, Rect rect, double press, double arrowOffset) {
    paintAbout(canvas, rect.center, () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(_T.ctaRadius)),
        _fill..color = _T.cta,
      );
      paintBaseline(
        canvas,
        textPainter('${_T.ctaText} ${s.label}', _ctaStyle),
        rect.left + _T.ctaPadStart,
        rect.top + _T.ctaBase,
      );
      final stroke = _T.ctaArrowStroke,
          headW = _T.ctaArrowHeadW,
          headH = _T.ctaArrowHeadH;
      const headR = _T.ctaArrowHeadR;
      final shaft = _T.ctaArrowShaft + stroke / 2;
      final ox = rect.right - _T.ctaPadEnd - shaft - headW + arrowOffset;
      final oy = rect.center.dy - headH / 2;
      _stroke
        ..color = _T.white
        ..strokeWidth = stroke;
      canvas.drawLine(
        Offset(ox + stroke / 2, oy + headH / 2),
        Offset(ox + shaft + headW * .4, oy + headH / 2),
        _stroke,
      );
      _path
        ..reset()
        ..moveTo(ox + shaft + headR, oy + headR)
        ..lineTo(ox + shaft + headW - headR, oy + headH / 2)
        ..lineTo(ox + shaft + headR, oy + headH - headR)
        ..close();
      canvas
        ..drawPath(_path, _fill..color = _T.white)
        ..drawPath(_path, _stroke..strokeWidth = 2 * headR);
    }, scale: 1 - (1 - _M.pressScale) * clamp01(press));
  }

  @override
  bool shouldRepaint(_OwlPainter old) => false;
}
