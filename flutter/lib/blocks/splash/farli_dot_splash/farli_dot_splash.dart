import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = FarliDotMotion;

/// A wordmark becomes a falling dot, then launches an aperture into a travel feed.
///
/// Port of Swift's `FarliDotSplash`: an 8 s film on a 393×852 design canvas, letterboxed. A drag
/// scrubs the film by the finger's x (0...7.3 s), a tap plays the launch; 2 s after the release it
/// eases back to rest over 0.6 s and the loop starts again. Reduce Motion holds the open feed.
class FarliDotSplash extends StatefulWidget {
  const FarliDotSplash({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;
  final double? previewTime;

  @override
  State<FarliDotSplash> createState() => FarliDotSplashState();
}

class FarliDotSplashState extends State<FarliDotSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _FarliPainter(this, _frame);

  double _epoch = 0;
  bool _touching = false, _launchOnRelease = false, _passedLaunch = false;
  bool _didScrub = false;
  double _heldTime = 0;
  double? _releasedAt;
  Offset _downAt = Offset.zero;
  double _width = 393;

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  /// The film time to draw (Swift's `phase`).
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return math.max(0.0, preview) % _M.loop;
    if (reducedMotion) return _M.reducedTime;
    if (_touching) return _heldTime;
    final release = _releasedAt;
    if (release != null) {
      final elapsed = math.max(0.0, now - release);
      if (elapsed < _M.hold + _M.settle) {
        return _M.released(_heldTime, elapsed, _launchOnRelease);
      }
      return widget.autoPlay ? (elapsed - _M.hold - _M.settle) % _M.loop : 0;
    }
    return widget.autoPlay ? math.max(0.0, now - _epoch) % _M.loop : 0;
  }

  @override
  bool get moving =>
      _interactive && (widget.autoPlay || _touching || _releasedAt != null);

  @override
  void initState() {
    super.initState();
    if (!FarliDotSplashResources.ready) {
      FarliDotSplashResources.load().then((_) {
        if (mounted) _refresh();
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_refresh);
  }

  /// Photos or fonts arrived: the recorded feed and the letter slots are stale.
  void _refresh() {
    _painter.dropHome();
    _frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    final release = _releasedAt;
    if (release != null && now - release >= _M.hold + _M.settle) {
      _epoch = release + _M.hold + _M.settle;
      _releasedAt = null;
      _heldTime = 0;
      _launchOnRelease = false;
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touching = false;
    _releasedAt = null;
    _frame.value++;
  }

  @override
  void didUpdateWidget(FarliDotSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  void _down(PointerDownEvent e) {
    if (!_interactive) return;
    _heldTime = time;
    _releasedAt = null;
    _launchOnRelease = false;
    _touching = true;
    _passedLaunch = false;
    _didScrub = false;
    _downAt = e.localPosition;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!_interactive || !_touching) return;
    if ((e.localPosition - _downAt).distance > _M.scrubSlop) {
      _didScrub = true;
      _heldTime = (e.localPosition.dx / _width * _M.scrubSpan).clamp(
        0.0,
        _M.scrubSpan,
      );
      if (_heldTime >= _M.launch && !_passedLaunch) {
        _passedLaunch = true;
        HapticFeedback.lightImpact();
      }
      _frame.value++;
    }
  }

  void _up(PointerEvent e) {
    if (!_interactive || !_touching) return;
    _launchOnRelease = !_didScrub;
    if (_launchOnRelease) HapticFeedback.lightImpact();
    _touching = false;
    _releasedAt = now;
    wake();
  }

  /// The accessibility action "Launch travel feed".
  void launch() {
    if (!_interactive) return;
    _touching = false;
    _launchOnRelease = true;
    _releasedAt = now;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refresh);
    _painter.dropHome();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _width = constraints.maxWidth;
      return Semantics(
        container: true,
        identifier: 'farli-dot-splash',
        label: reducedMotion
            ? 'Farli travel home. Find your somewhere.'
            : 'Farli splash and travel preview.',
        value:
            'The quiet side of everywhere. Explore the valley. A little closer: Amber Canyon, 12 local adventures. Moss Coast, 8 slow escapes.',
        hint: reducedMotion
            ? null
            : 'Drag to scrub the splash, or tap to launch the travel feed.',
        customSemanticsActions: _interactive
            ? {const CustomSemanticsAction(label: 'Launch travel feed'): launch}
            : null,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _painter),
          ),
        ),
      );
    },
  );
}

class _FarliPainter extends CustomPainter {
  _FarliPainter(this.state, Listenable frame) : super(repaint: frame);
  final FarliDotSplashState state;
  ui.Picture? _home;
  List<double>? _slots;

  static const _glyphs = ['F', 'A', 'R', 'L', 'I'];
  final _fill = Paint();
  final _markStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 10
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _bend = Path()
    ..moveTo(-17, 22)
    ..lineTo(-17, -11)
    ..quadraticBezierTo(-17, -21, -7, -21)
    ..lineTo(19, -21);
  static final _arrow = Path()
    ..moveTo(7, -33)
    ..lineTo(20, -21)
    ..lineTo(7, -9);

  void dropHome() {
    _home?.dispose();
    _home = null;
    _slots = null;
  }

  static TextStyle _glyphStyle() =>
      typeStyle(36, FarliColors.paper, weight: FontWeight.w700);

  /// Each letter's centre x (Swift's `glyphSlots`: widths summed with 1.5 pt gaps, centred).
  List<double> _glyphSlots() {
    final widths = [
      for (final g in _glyphs) textPainter(g, _glyphStyle()).width,
    ];
    final total = widths.reduce((a, b) => a + b) + 6;
    var x = _M.center - total / 2;
    final slots = <double>[];
    for (final w in widths) {
      slots.add(x + w / 2);
      x += w + 1.5;
    }
    return slots;
  }

  ui.Picture _homePicture() {
    final recorder = ui.PictureRecorder();
    paintFarliHome(Canvas(recorder));
    return recorder.endRecording();
  }

  static double _q(double a) => (a.clamp(0.0, 1.0) * 50).round() / 50;

  @override
  void paint(Canvas canvas, Size size) {
    final t = state.time;
    canvas.drawRect(Offset.zero & size, _fill..color = FarliColors.orange);
    final scale = math.min(size.width / 393, size.height / 852);
    canvas
      ..save()
      ..translate(
        (size.width - 393 * scale) / 2,
        (size.height - 852 * scale) / 2,
      )
      ..scale(scale);

    // The mark: a turn arrow with an orange notch.
    final markAlpha = _M.markOpacity(t);
    const markBounds = Rect.fromLTWH(_M.center - 60, _M.middle - 60, 120, 120);
    paintGroup(canvas, markBounds, markAlpha, () {
      canvas
        ..save()
        ..translate(_M.center, _M.middle)
        ..scale(_M.markScale(t));
      _markStroke.color = FarliColors.paper;
      canvas
        ..drawPath(_bend, _markStroke)
        ..drawPath(_arrow, _markStroke)
        ..drawOval(
          const Rect.fromLTWH(-22, 13, 10, 10),
          _fill..color = FarliColors.orange,
        )
        ..restore();
    });

    // FARLI gathers to the middle and shrinks into the dot.
    if (t > .98 && t < 2.45) {
      final slots = _slots ??= _glyphSlots();
      for (var i = 0; i < _glyphs.length; i++) {
        final g = _M.glyph(t, i, slots[i]);
        if (g == null || g.$1 <= 0) continue;
        final painter = textPainter(
          _glyphs[i],
          typeStyle(36, rgb(0xFFFDF7, _q(g.$1)), weight: FontWeight.w700),
        );
        canvas
          ..save()
          ..translate(g.$2, _M.middle)
          ..scale(g.$3);
        painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
        canvas.restore();
      }
    }

    final dot = _M.dot(t);
    if (dot != null) {
      final (y, r, s) = dot;
      final w = r / math.sqrt(s);
      canvas.drawOval(
        Rect.fromLTRB(_M.center - w, y - r * s, _M.center + w, y + r * s),
        _fill..color = FarliColors.paper,
      );
    }

    final aperture = _M.aperture(t);
    if (aperture != null) {
      canvas
        ..save()
        ..clipPath(
          Path()..addOval(
            Rect.fromCircle(
              center: const Offset(_M.center, 92),
              radius: aperture,
            ),
          ),
        )
        ..drawRect(
          const Rect.fromLTWH(-1000, -1000, 2393, 2852),
          _fill..color = FarliColors.paper,
        )
        ..drawPicture(_home ??= _homePicture())
        ..restore();
    }

    final hint = _M.hintOpacity(t);
    if (hint > 0) {
      farliText(
        canvas,
        'Drag to explore',
        _M.center,
        776,
        11,
        rgb(0xFFFDF7, _q(.72 * hint)),
        weight: FontWeight.w500,
        ax: .5,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FarliPainter old) => false;
}
