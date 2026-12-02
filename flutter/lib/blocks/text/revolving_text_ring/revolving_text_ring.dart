import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = RevolvingTextRingMotion;

/// An open-air festival poster whose name runs around a turning 3D ring.
///
/// Two bands of capitals are wrapped around a vertical cylinder seen from 22° above: a big band
/// and, under it, a small tracked band with the dates and place, each sized to go round exactly
/// once. Every glyph is a flat tile tangent to the cylinder (the projection's affine map at its
/// centre), so the far side reads mirrored through the open ring; back glyphs fade to 30 %.
/// The ring turns once every 4 s and the colours invert half way through the 8 s loop. Dragging
/// turns the ring (with a glide on release), a tap inverts the colours, and 2 s after the last
/// touch it eases back and the loop starts again.
class RevolvingTextRing extends StatefulWidget {
  const RevolvingTextRing({
    super.key,
    this.bigBand = 'OPEN AIR • OPEN AIR • ',
    this.smallBand = 'FRIDAY TO SUNDAY · RIVERSIDE PARK · GATES AT 4 PM · ',
    this.header = 'OPEN AIR 26',
    this.dates = 'JUN 26–28',
    this.title = 'Three days by the river.',
    this.subtitle = 'Forty artists, two stages and one long weekend outdoors.',
    this.action = 'Get passes',
    this.autoPlay = true,
    this.onAction,
    this.previewTime,
  });

  final String bigBand;
  final String smallBand;
  final String header;
  final String dates;
  final String title;
  final String subtitle;
  final String action;

  /// Turns the ring and inverts the colours on a loop of [loop] s.
  final bool autoPlay;
  final VoidCallback? onAction;

  /// Freezes the loop at one moment (taken `% loop`): tests and stills.
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<RevolvingTextRing> createState() => RevolvingTextRingState();
}

TextStyle _archivo(
  double size, {
  double tracking = 0,
  Color color = const Color(0xFFFFFFFF),
}) => TextStyle(
  fontFamily: revolvingTextRingFamily,
  fontSize: size,
  letterSpacing: tracking,
  color: color,
);

class RevolvingTextRingState extends State<RevolvingTextRing>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  RevolvingTextRingGeometry? _ring;
  String? _ringKey;
  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;

  // The clock, as Swift's view state: the loop's start, the manual angle and its glide, the
  // colours by hand, the ease back.
  double? _autoStart;
  double _theta = 0;
  (double, double)? _release; // (time, speed rad/s)
  double? _dragStart;
  Offset _down = Offset.zero;
  bool _moved = false;
  int _lastTick = 0;
  double _darkFrom = 0;
  double _darkTo = 0;
  double _darkSince = -100;
  (double, double, double, double)? _returning; // (time, theta, target, dark)
  double? _resumeAt;
  VelocityTracker? _velocity;

  bool get _previewing => widget.previewTime != null;

  /// The ring's geometry on the current screen (null before the first layout).
  RevolvingTextRingGeometry? get ring => _ring;

  @override
  void initState() {
    super.initState();
    if (widget.autoPlay && widget.previewTime == null) _autoStart = 0;
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _ringKey = null;
    _GlyphMasks.clear();
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(RevolvingTextRing old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay && widget.autoPlay && !reducedMotion)
      _autoStart = now;
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  /// The ring's angle now.
  double get angle {
    final t = widget.previewTime;
    if (t != null) return reducedMotion ? 0 : _M.angleAt(t % _M.loop);
    final start = _autoStart;
    if (start != null && now >= start && !reducedMotion)
      return _M.angleAt((now - start) % _M.loop);
    final r = _returning;
    if (r != null) {
      final u = _M.easeInOut(((now - r.$1) / 1).clamp(0.0, 1.0));
      return r.$2 + (r.$3 - r.$2) * u;
    }
    final release = _release;
    if (release != null && !reducedMotion) {
      final t = math.max(0.0, now - release.$1);
      return _theta + release.$2 * _M.glide * (1 - math.exp(-t / _M.glide));
    }
    return _theta;
  }

  /// How dark the screen is now (0 light ... 1 dark).
  double get dark {
    final t = widget.previewTime;
    if (t != null) return reducedMotion ? 0 : _M.darkAt(t % _M.loop);
    final start = _autoStart;
    if (start != null && now >= start && !reducedMotion)
      return _M.darkAt((now - start) % _M.loop);
    final r = _returning;
    if (r != null) {
      final u = _M.easeInOut(((now - r.$1) / 1).clamp(0.0, 1.0));
      return r.$4 * (1 - u);
    }
    final u = _M.easeInOut(((now - _darkSince) / .6).clamp(0.0, 1.0));
    return _darkFrom + (_darkTo - _darkFrom) * u;
  }

  @override
  bool get moving {
    if (_previewing) return false;
    if (_autoStart != null && !reducedMotion) return true;
    if (_dragStart != null || _resumeAt != null || _returning != null)
      return true;
    if (now - _darkSince < .7) return true;
    final release = _release;
    return release != null &&
        !reducedMotion &&
        now - release.$1 < 10 * _M.glide;
  }

  @override
  void onTick(double now, double dt) {
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      // Ease back to the nearest whole turn and the light colours, then the loop starts again.
      _resumeAt = null;
      final a = angle;
      final target = (a / (2 * math.pi)).roundToDouble() * 2 * math.pi;
      _returning = (now, a, target, dark);
      _autoStart = now + 1;
    }
    final start = _autoStart;
    if (start != null && now >= start) _returning = null;
    _frame.value++;
  }

  /// Freezes whatever is playing into the manual state.
  void _takeOver() {
    _resumeAt = null;
    final a = angle;
    final d = dark;
    _theta = a;
    _release = null;
    _returning = null;
    _autoStart = null;
    _darkFrom = d;
    _darkTo = d;
    _darkSince = now;
  }

  void _scheduleResume() {
    _resumeAt = widget.autoPlay && !reducedMotion ? now + 2 : null;
  }

  void _pointerDown(PointerDownEvent e) {
    if (_previewing || _ring == null) return;
    _takeOver();
    _dragStart = _theta;
    _down = e.localPosition;
    _moved = false;
    _lastTick = (_theta / _M.tick).floor();
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    final start = _dragStart;
    final ring = _ring;
    if (start == null || ring == null) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _down;
    if (d.distance > 6) _moved = true;
    if (d.dx.abs() <= 2 && d.dy.abs() <= 6) return;
    _theta = start - d.dx / ring.radius;
    final t = (_theta / _M.tick).floor();
    if (t != _lastTick) {
      _lastTick = t;
      HapticFeedback.selectionClick();
    }
    _frame.value++;
  }

  void _pointerUp(PointerEvent e) {
    final ring = _ring;
    if (_dragStart == null || ring == null) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final moved = _moved || (e.localPosition - _down).distance > 6;
    _dragStart = null;
    if (moved) {
      if (!reducedMotion) {
        final vx = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
        _release = (now, (-vx / ring.radius).clamp(-12.0, 12.0));
      }
    } else if (e is PointerUpEvent) {
      final d = dark;
      _darkFrom = d;
      _darkTo = d > .5 ? 0 : 1;
      _darkSince = now;
      HapticFeedback.lightImpact();
    }
    _velocity = null;
    _scheduleResume();
    wake();
  }

  void _prepareRing() {
    final key = '${widget.bigBand}|${widget.smallBand}|${_size.width}';
    if (_ringKey == key && _ring != null) return;
    _ringKey = key;
    _ring = RevolvingTextRingGeometry(
      big: widget.bigBand,
      small: widget.smallBand,
      width: _size.width,
      bigAdvances: _advances(widget.bigBand),
      smallAdvances: _advances(widget.smallBand),
    );
  }

  /// Each character's advance at 1 pt, set alone (no kerning), measured at 100 pt.
  static List<double> _advances(String text) => [
    for (var i = 0; i < text.length; i++)
      textPainter(text[i], _archivo(100)).width / 100,
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _size = constraints.biggest;
      _insets = MediaQuery.paddingOf(context);
      _prepareRing();
      final bottom = math.max(_insets.bottom, 20.0);
      final buttonTop = _size.height - bottom - 16 - 56;
      return Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: _pointerUp,
              onPointerCancel: _pointerUp,
              child: Semantics(
                label: '${widget.bigBand} ${widget.smallBand}',
                hint: 'Drag to turn the ring; tap to invert the colours.',
                child: CustomPaint(painter: _RingPainter(this, _frame)),
              ),
            ),
          ),
          Positioned(
            left: 24,
            top: buttonTop,
            width: _size.width - 48,
            height: 56,
            child: Semantics(
              button: true,
              label: widget.action,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final callback = widget.onAction;
                  if (callback != null) scheduleMicrotask(callback);
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// White masks of the ring's glyphs, one image per (character, size), tinted when drawn.
abstract final class _GlyphMasks {
  static const scale = 4.0;
  static final _images = <(String, double), (ui.Image, double, double)>{};

  static (ui.Image, double, double) of(String ch, double size) =>
      _images[(ch, size)] ??= () {
        final painter = TextPainter(
          text: TextSpan(text: ch, style: _archivo(size)),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final w = painter.width;
        final h = painter.height;
        final recorder = ui.PictureRecorder();
        final c = Canvas(recorder)..scale(scale);
        painter.paint(c, Offset.zero);
        painter.dispose();
        final picture = recorder.endRecording();
        final image = picture.toImageSync(
          math.max(1, (w * scale).ceil()),
          math.max(1, (h * scale).ceil()),
        );
        picture.dispose();
        return (image, w, h);
      }();

  static void clear() {
    for (final v in _images.values) {
      v.$1.dispose();
    }
    _images.clear();
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.state, ValueNotifier<int> frame) : super(repaint: frame);
  final RevolvingTextRingState state;

  static final _matrix = Float64List(16)
    ..[10] = 1
    ..[15] = 1;
  static final _glyphPaint = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = state._ring;
    if (ring == null) return;
    final dark = state.dark;
    final bg = _M.mix(_M.paper, _M.night, dark);
    final ink = _M.mix(_M.night, _M.paper, dark);
    final full = Offset.zero & size;
    canvas.drawRect(full, Paint()..color = bg);

    // The ring: tiles back to front, each a white glyph mask tinted with the ink.
    ring.layout(state.angle, size.width / 2, size.height * .43);
    final t = ring.transforms;
    canvas.saveLayer(
      full,
      Paint()..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn),
    );
    for (final i in ring.order) {
      final (image, w, h) = _GlyphMasks.of(
        ring.chars[i],
        ring.isBig[i] ? ring.bigSize : ring.smallSize,
      );
      final j = i * 6;
      _matrix
        ..[0] = t[j]
        ..[1] = t[j + 1]
        ..[4] = t[j + 2]
        ..[5] = t[j + 3]
        ..[12] = t[j + 4]
        ..[13] = t[j + 5];
      canvas.save();
      canvas.transform(_matrix);
      _glyphPaint.color = Color.fromRGBO(255, 255, 255, ring.opacity[i]);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(-w / 2, -h / 2, w, h),
        _glyphPaint,
      );
      canvas.restore();
    }
    canvas.restore();

    final widget = state.widget;
    final insets = state._insets;
    final w = size.width;
    final bottom = math.max(insets.bottom, 20.0);

    // The header, the title and the subtitle, in the ink.
    canvas.saveLayer(
      full,
      Paint()..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn),
    );
    final head = _archivo(13, tracking: 1.5);
    textPainter(widget.header, head).paint(canvas, Offset(24, insets.top + 16));
    final dates = textPainter(widget.dates, head);
    dates.paint(canvas, Offset(w - 24 - dates.width, insets.top + 16));
    final textTop = size.height - bottom - 16 - 56 - 32 - 112;
    final title = textPainter(
      widget.title,
      _archivo(26),
      width: w - 48,
      maxLines: 2,
    );
    title.paint(canvas, Offset(24, textTop));
    final sub = textPainter(
      widget.subtitle,
      typeStyle(16, const Color(0x99FFFFFF), lineHeight: 22.1),
      width: w - 48,
    );
    sub.paint(canvas, Offset(24, textTop + title.height + 10));
    canvas.restore();

    // The button: an ink capsule with the label in the paper colour.
    final buttonTop = size.height - bottom - 16 - 56;
    final button = RRect.fromRectAndRadius(
      Rect.fromLTWH(24, buttonTop, w - 48, 56),
      const Radius.circular(28),
    );
    canvas.drawRRect(button, Paint()..color = ink);
    canvas.saveLayer(
      button.outerRect,
      Paint()..colorFilter = ColorFilter.mode(bg, BlendMode.srcIn),
    );
    final label = textPainter(widget.action, _archivo(16, tracking: .5));
    label.paint(
      canvas,
      Offset(
        24 + (w - 48 - label.width) / 2,
        buttonTop + (56 - label.height) / 2,
      ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.state != state;
}
