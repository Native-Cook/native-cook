import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';
import 'screen.dart';

typedef _M = ElasticFoodCardsMotion;

const _dir = 'lib/blocks/cards/elastic_food_cards';

/// The photos, the three hand poses and the relief shader, loaded once.
abstract final class ElasticFoodCardsResources {
  static final images = <String, ui.Image>{};
  static ui.FragmentProgram? surface;
  static Future<void>? _loading;
  static bool get ready => surface != null && images.length == names.length;
  static const names = [
    'ramen',
    'rolls',
    'nigiri',
    'miso',
    'hand',
    'hand-half',
    'hand-fist',
    'promo',
    'avatar',
  ];
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    surface = await ui.FragmentProgram.fromAsset('$_dir/surface.frag');
    for (final name in names) {
      final data = await rootBundle.load('$_dir/assets/$name.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[name] = (await codec.getNextFrame()).image;
    }
  }
}

/// A pale food delivery screen. A soft pink hand comes down from the camera cutout, gathers the
/// blank header into creases and pulls the menu bands down, which follow with delayed compression
/// and rebound, then lets go. Drag the header down to pull it yourself; 2 s after the last touch it
/// recovers and the film restarts. Categories, view all and the hearts work; the search button
/// only takes the screen over (the system search alert of the native versions is not here).
class ElasticFoodCards extends StatefulWidget {
  const ElasticFoodCards({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [ElasticFoodCardsMotion.loop]).
  final double? previewTime;

  @override
  State<ElasticFoodCards> createState() => ElasticFoodCardsState();
}

class ElasticFoodCardsState extends State<ElasticFoodCards>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = ElasticFoodCardsPainter(this, _repaint);
  EfcFrame current = EfcFrame();

  double _epoch = 0, _lastTouch = 0;
  double? _resetAt;
  EfcDrive? _drive;
  bool held = false, _heroPan = false, _detentPlayed = false;
  EfcFrame _panStart = EfcFrame();
  final saved = <int>{};
  int selectedCategory = 0;

  int? _pointer;
  Offset _down = Offset.zero;
  double _moved = 0;
  VelocityTracker? _velocity;

  @override
  void initState() {
    super.initState();
    if (!ElasticFoodCardsResources.ready) {
      ElasticFoodCardsResources.load().then((_) {
        if (mounted) _sync();
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _sync();
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ElasticFoodCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _sync();
  }

  bool get _previewing => widget.previewTime != null;

  @override
  bool get moving {
    if (_previewing || reducedMotion) return false;
    if (held && now - _lastTouch >= 2) return false;
    return widget.autoPlay || _drive != null;
  }

  @override
  void onTick(double now, double dt) {
    final resetAt = _resetAt;
    if (resetAt != null && now >= resetAt && !held) _reset();
    _sync();
  }

  void _reset() {
    _resetAt = null;
    held = false;
    _heroPan = false;
    _drive = null;
    _epoch = now;
    saved.clear();
    selectedCategory = 0;
  }

  /// The reference's `frame(now)`.
  EfcFrame frameAt(double now) {
    if (reducedMotion) return EfcFrame();
    final preview = widget.previewTime;
    if (preview != null) return _M.frame(preview);
    final drive = _drive;
    if (drive == null) return _M.frame(widget.autoPlay ? now - _epoch : 0);
    final shown = drive.frame(now);
    if (held) return shown;
    final idle = now - _lastTouch - 2;
    if (idle <= 0) return shown;
    final origin = drive.frame(_lastTouch + 2);
    final duration = _M.recoveryDuration(origin);
    if (idle < duration) return _M.recovery(idle, origin);
    return _M.frame(widget.autoPlay ? idle - duration : 0);
  }

  void _sync() {
    current = frameAt(now);
    _repaint.value++;
  }

  void _scheduleReset() {
    if (reducedMotion) return;
    final origin = _drive?.frame(_lastTouch + 2) ?? EfcFrame();
    _resetAt = now + 2 + _M.recoveryDuration(origin);
  }

  /// A button press: the screen holds where it is, then recovers 2 s later.
  void registerAction() {
    final shown = frameAt(now);
    held = false;
    _heroPan = false;
    _drive = EfcDrive(shown, now)..append(shown, now, expanding: true);
    _lastTouch = now;
    _scheduleReset();
    wake();
    _sync();
  }

  void toggleSaved(int index) {
    registerAction();
    if (!saved.remove(index)) saved.add(index);
    HapticFeedback.lightImpact();
    _sync();
  }

  void selectCategory(int index) {
    registerAction();
    selectedCategory = index;
    _sync();
  }

  // MARK: pointers

  double get _scale =>
      (context.findRenderObject() as RenderBox).size.width / 393;
  double get _baseY {
    final size = (context.findRenderObject() as RenderBox).size;
    return math.max(0, (size.height - 852 * _scale) / 2);
  }

  Offset _toStage(Offset p) => Offset(p.dx / _scale, (p.dy - _baseY) / _scale);

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null || _previewing) return;
    _pointer = event.pointer;
    _down = event.localPosition;
    _moved = 0;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
    if (reducedMotion) return;
    _panStart = frameAt(now);
    _drive = EfcDrive(_panStart, now)..append(_panStart, now, expanding: true);
    held = true;
    _resetAt = null;
    _detentPlayed = _panStart.q[0] >= .9;
    _heroPan = _toStage(_down).dy <= 220 + 148 * math.max(0, _panStart.q[0]);
    _lastTouch = now;
    wake();
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    final d = (event.localPosition - _down) / _scale;
    _moved = math.max(_moved, d.distance);
    if (!held) return;
    _lastTouch = now;
    wake();
    if (!_heroPan) return;
    final start = _panStart;
    final target =
        start.q[0] +
        EfcMath.rubber(start.q[0] + d.dy / 148) -
        EfcMath.rubber(start.q[0]);
    final delta = target - start.q[0];
    final blend = EfcMath.smooth(d.dy.abs() / 60);
    final pose = EfcFrame.open(
      target,
      angle: start.handAngle + EfcMath.clamp(d.dx * .03, -6, 6),
    );
    pose.handBX += EfcMath.clamp(d.dx * .04, -12, 12);
    final r = EfcMath.rotated(4, 16, pose.handAngle);
    pose.gatherX = pose.handBX - r.$1;
    pose.gatherY = pose.handBY - r.$2;
    final next = start.mixed(pose, EfcMath.smooth(d.dy.abs() / 40));
    for (var i = 0; i < 6; i++) {
      next.q[i] = EfcMath.mix(start.q[i] + delta, target, blend);
    }
    next.q[5] = next.q[4];
    _drive?.append(next, now, expanding: true);
    if (target >= .9 && !_detentPlayed) {
      _detentPlayed = true;
      HapticFeedback.lightImpact();
    }
    _sync();
  }

  void _pointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_moved < 10) {
      final action = _hit(_toStage(event.localPosition));
      if (action != null) {
        action();
        return;
      }
    }
    _finishPan((_velocity?.getVelocity().pixelsPerSecond.dy ?? 0) / _scale);
  }

  void _pointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _finishPan(0);
  }

  void _finishPan(double velocity) {
    if (!held) return;
    final shown = frameAt(now);
    held = false;
    final initial = shown.copy();
    for (var i = 0; i < 6; i++) {
      initial.qVel[i] = EfcMath.clamp(shown.qVel[i], -700 / 148, 700 / 148);
    }
    final q = shown.q[0] >= .55 || velocity >= 650 ? 1.0 : 0.0;
    final target = _heroPan ? EfcFrame.open(q, angle: shown.handAngle) : shown;
    _drive = EfcDrive(initial, now)
      ..append(target, now, expanding: !_heroPan || q >= shown.q[0]);
    _heroPan = false;
    _lastTouch = now;
    _scheduleReset();
    wake();
    _sync();
  }

  /// The button under [p] (stage points), as the reference's controls.
  VoidCallback? _hit(Offset p) {
    final f = current;
    bool inside(double left, double top, double w, double h) =>
        p.dx >= left && p.dx <= left + w && p.dy >= top && p.dy <= top + h;
    if (inside(22, 66 + 148 * f.q[0], 44, 44)) return registerAction;
    if (inside(293, 132.5 + 148 * f.q[1], 84, 44))
      return () => selectCategory(0);
    final categoryY = 194 + 148 * f.q[2];
    for (var i = 0; i < 4; i++) {
      final (x, w) = efcCategoryFrames[i];
      if (inside(x, categoryY, w, 45)) return () => selectCategory(i);
    }
    final clipTop = efcClipTop(f);
    for (var index = 3; index >= 0; index--) {
      final card = efcCardOrigin(index, f);
      if (p.dy >= clipTop && inside(card.dx + 1.5, card.dy + 7.5, 44, 44))
        return () => toggleSaved(index);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    _painter.cutoutTop = MediaQuery.viewPaddingOf(context).top;
    return Semantics(
      label:
          'Popular Food: Harbor Ramen, Sunrise Rolls, Salmon Bites and Garden Miso',
      hint: 'Drag the header down to refresh',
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
              label: 'Search food',
              onTap: registerAction,
              child: const SizedBox.shrink(),
            ),
            Semantics(
              button: true,
              label: 'View all food',
              onTap: () => selectCategory(0),
              child: const SizedBox.shrink(),
            ),
            for (var i = 0; i < 4; i++)
              Semantics(
                button: true,
                label:
                    '${efcNames[i]}, ${efcPrices[i]}, rated ${efcRatings[i]} out of 5',
                hint: saved.contains(i) ? 'Unsave food' : 'Save food',
                onTap: () => toggleSaved(i),
                child: const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }
}

/// Draws the stage (393 x 852, scaled to the width) from the state's current frame.
class ElasticFoodCardsPainter extends CustomPainter {
  ElasticFoodCardsPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final ElasticFoodCardsState state;
  double cutoutTop = 0;
  final _screen = ElasticFoodCardsScreen();
  ui.FragmentShader? _shader;
  final _surface = Paint();

  void dispose() {
    _shader?.dispose();
    _screen.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 393;
    final baseY = math.max(0.0, (size.height - 852 * s) / 2);
    canvas.drawRect(Offset.zero & size, _surface..color = efcPage);
    if (!ElasticFoodCardsResources.ready) return;
    final f = state.current;
    canvas.save();
    canvas.translate(0, baseY);
    canvas.scale(s);

    if (f.reliefAmplitude > 0 && f.fanWidth > 0) {
      final shader = _shader ??= ElasticFoodCardsResources.surface!
          .fragmentShader();
      shader
        ..setFloat(0, f.gatherX)
        ..setFloat(1, f.gatherY)
        ..setFloat(2, EfcMath.clamp(f.reliefAmplitude, 0, 24))
        ..setFloat(3, EfcMath.clamp(f.fanWidth, 0, 378))
        ..setFloat(4, EfcMath.clamp(f.tailY, 160, 263))
        ..setFloat(5, EfcMath.clamp(f.grip));
      _surface.shader = shader;
      canvas.drawRect(const Rect.fromLTWH(0, 0, 393, 300), _surface);
      _surface.shader = null;
    }
    final clipTop = cutoutTop >= 44
        ? math.max(0.0, (cutoutTop - 14 - baseY) / s)
        : 0.0;
    _screen.paintHand(canvas, f, clipTop);
    _screen.paintBands(
      canvas,
      f,
      saved: state.saved,
      category: state.selectedCategory,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(ElasticFoodCardsPainter oldDelegate) => false;
}

/// The page colour behind everything (223, 223, 221).
const efcPage = Color(0xFFDFDFDD);
