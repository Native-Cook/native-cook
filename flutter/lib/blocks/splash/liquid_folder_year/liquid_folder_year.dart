import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = LiquidFolderMotion;

/// The surface shader, loaded once (a static cache the tests can await).
abstract final class LiquidFolderResources {
  static ui.FragmentProgram? surface;
  static Future<void>? _loading;
  static bool get ready => surface != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    surface = await ui.FragmentProgram.fromAsset(
      'lib/blocks/splash/liquid_folder_year/liquid_folder_year.frag',
    );
  }
}

/// Liquid Folder Year — the yearbook welcome of the invented Vela app on near-black. A violet
/// folder gains a luminous edge, liquefies into a glossy turquoise-and-purple mass and reforms as
/// rounded tubular 2026 numerals, then folds back (loop 8.8 s). The whole surface is one signed
/// distance field in `liquid_folder_year.frag` (the AGSL twin of Swift's Metal `colorEffect`);
/// the sparks and the copy are painted over it.
///
/// Touch: a horizontal drag moves the film by 5.2 s across the screen; a tap plays it on to the
/// year (4.8 s) over at most 1.3 s. One light haptic on release. 2 s after the release the
/// material settles over 0.6 s without rewinding, then the film restarts. Reduced motion: the
/// year, still.
class LiquidFolderYear extends StatefulWidget {
  const LiquidFolderYear({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the film by itself.
  final bool autoPlay;

  /// Freezes the film at this time (taken `% loop`); for tests and stills.
  final double? previewTime;

  static const loop = LiquidFolderMotion.loop;

  @override
  State<LiquidFolderYear> createState() => LiquidFolderYearState();
}

class LiquidFolderYearState extends State<LiquidFolderYear>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  late final _painter = _LiquidFolderPainter(this, frame);

  double _epoch = 0;
  double heldTime = 0;
  double? releasedAt;
  bool touching = false;
  double _touchOrigin = 0;
  double? _tapStartedAt;
  double _tapFrom = 0;
  int? _pointer;
  double _downX = 0, _lastX = 0, _width = _M.width;

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  /// The film time shown now (Swift `time(_:)`).
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (reducedMotion) return _M.year;
    if (touching) return heldTime;
    final tap = _tapStartedAt;
    if (tap != null) {
      final age = math.max(0.0, now - tap);
      if (age < (_M.year - _tapFrom) / _M.tapRate) {
        return _tapFrom + age * _M.tapRate;
      }
    }
    final release = releasedAt;
    if (release != null) {
      final elapsed = now - release;
      if (elapsed < _M.settle) return heldTime;
      return widget.autoPlay ? (elapsed - _M.settle) % _M.loop : 0;
    }
    return widget.autoPlay ? math.max(0.0, now - _epoch) % _M.loop : 0;
  }

  /// Swift `recovery(_:)`: settles the selected physical state, never rewinds the phases.
  double get recovery {
    if (reducedMotion || widget.previewTime != null) return 1;
    final release = releasedAt;
    if (touching || release == null) return 1;
    return _M.recoveryAt(now - release);
  }

  @override
  bool get moving {
    if (widget.previewTime != null || reducedMotion) return false;
    if (widget.autoPlay || touching) return true;
    final release = releasedAt;
    return release != null && now - release < _M.settle;
  }

  @override
  void initState() {
    super.initState();
    if (!LiquidFolderResources.ready) {
      LiquidFolderResources.load().then((_) {
        if (mounted) frame.value++;
      });
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    touching = false;
    _pointer = null;
    releasedAt = null;
    _tapStartedAt = null;
    frame.value++;
  }

  @override
  void didUpdateWidget(covariant LiquidFolderYear oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime ||
        oldWidget.autoPlay != widget.autoPlay) {
      frame.value++;
      wake();
    }
  }

  @override
  void onTick(double now, double dt) {
    final release = releasedAt;
    // Without autoplay the block returns to its still folder once the material has settled.
    if (!widget.autoPlay &&
        !touching &&
        release != null &&
        now - release >= _M.settle) {
      releasedAt = null;
    }
    frame.value++;
  }

  void _down(PointerDownEvent e) {
    if (!_interactive || _pointer != null) return;
    _pointer = e.pointer;
    heldTime = time;
    _touchOrigin = heldTime;
    _tapStartedAt = null;
    touching = true;
    _downX = _lastX = e.localPosition.dx;
    wake();
    frame.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _lastX = e.localPosition.dx;
    final travel = (_lastX - _downX) / _width * _M.dragSpan;
    heldTime = (_touchOrigin + travel).clamp(0.0, _M.dragSpan);
    frame.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if ((_lastX - _downX).abs() < _M.tapSlop) {
      _tapFrom = _touchOrigin >= _M.tapStart && _touchOrigin < _M.tapLimit
          ? _touchOrigin
          : _M.tapStart;
      _tapStartedAt = now;
      heldTime = _M.year;
    }
    releasedAt = now;
    HapticFeedback.lightImpact();
    touching = false;
    wake();
    frame.value++;
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    releasedAt = now;
    touching = false;
    wake();
    frame.value++;
  }

  /// The "Replay effect" action: the film starts over.
  void replay() {
    _epoch = now;
    releasedAt = null;
    _tapStartedAt = null;
    wake();
    frame.value++;
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label:
        'Vela yearbook. A folder turns into liquid and the new year. Drag to reveal.',
    customSemanticsActions: {
      const CustomSemanticsAction(label: 'Replay effect'): replay,
    },
    child: LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth.isFinite ? box.maxWidth : _M.width;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _cancel,
          child: CustomPaint(painter: _painter, size: Size.infinite),
        );
      },
    ),
  );
}

class _LiquidFolderPainter extends CustomPainter {
  _LiquidFolderPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final LiquidFolderYearState state;
  ui.FragmentShader? _shader;
  final _fill = Paint();
  final _surface = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = rgb(0x6E4282);

  static const _labels = <(String, double, double, int, FontWeight?)>[
    ('VELA / YEARBOOK', 122, 11, 0x908899, null),
    ('Make room for more.', 191, 27, 0xF4EEF8, FontWeight.bold),
    ('A new year. A whole new kind of canvas.', 228, 14, 0x908899, null),
    ('New possibilities', 568, 13, 0xF4EEF8, FontWeight.bold),
    ('Let’s start something new.', 599, 13, 0xA79AAE, null),
    ('Create your yearbook', 713, 15, 0xEEDDF5, FontWeight.bold),
    ('IDEAS HAVE A WAY OF FINDING YOU', 776, 11, 0x908899, null),
  ];
  static final _styles = [
    for (final l in _labels) typeStyle(l.$3, rgb(l.$4), weight: l.$5),
  ];
  static final _button = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(49, 687, 295, 52),
    const Radius.circular(26),
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x030305));
    final t = state.time, r = state.recovery;
    final scale = math.min(size.width / _M.width, size.height / _M.height);
    canvas.save();
    canvas.translate(
      (size.width - _M.width * scale) / 2,
      (size.height - _M.height * scale) / 2,
    );
    canvas.scale(scale);
    final program = LiquidFolderResources.surface;
    if (program != null) {
      final shader = _shader ??= program.fragmentShader();
      shader
        ..setFloat(0, t)
        ..setFloat(1, r);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, _M.width, _M.height),
        _surface..shader = shader,
      );
    }
    _sparks(canvas, t, r);
    for (var i = 0; i < _labels.length; i++) {
      final p = textPainter(_labels[i].$1, _styles[i]);
      p.paint(
        canvas,
        Offset(196.5 - p.width / 2, _labels[i].$2 - p.height / 2),
      );
      if (i == 4) canvas.drawRSuperellipse(_button, _stroke);
    }
    canvas.restore();
  }

  void _sparks(Canvas canvas, double t, double r) {
    final active = _M.sparks(t, r);
    if (active <= 0) return;
    for (var i = 0; i < 24; i++) {
      final phase = (t / _M.loop * 3 + _M.hash(i + 4.0)) % 1;
      final a = i * 2.39996;
      final radius = 58 + 85 * phase;
      final s = math.sin(phase * math.pi);
      _fill.color = rgb(i % 3 == 0 ? 0x7EF9EA : 0xE9A0FF, active * s * s);
      canvas.drawCircle(
        Offset(196.5 + math.cos(a) * radius, 405 + math.sin(a) * radius * .65),
        .6 + 1.2 * _M.hash(i + 5.0),
        _fill,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidFolderPainter oldDelegate) => true;
}
