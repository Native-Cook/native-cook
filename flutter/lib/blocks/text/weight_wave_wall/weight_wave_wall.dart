import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = WeightWaveWallMotion;

/// Weight Wave Wall: a wall of one word, every letter on its own weight of a variable font (Epilogue,
/// 100 hairline to 900 black), with bands of black letters rolling through it like surf (7 s loop, two
/// 3.5 s wave periods; groups of four rows run in opposite directions). Each letter advances by its own
/// weight's width, so the black bands push their neighbours along the row.
///
/// A finger drops a stone into the wall: the letters near it go black and rings run outward; the
/// field fades in over 0.35 s and follows the finger. 2 s after the last touch the loop starts over
/// while the field fades out over 0.6 s. Reduced motion holds the first frame and ignores touch.
class WeightWaveWall extends StatefulWidget {
  const WeightWaveWall({
    super.key,
    this.word = 'waves',
    this.kicker = 'Focus sounds — 04',
    this.title = 'Let it roll in.',
    this.subtitle = 'Twenty minutes of slow surf for deep work.',
    this.action = 'Play waves',
    this.autoPlay = true,
    this.onAction,
    this.previewTime,
  });

  final String word, kicker, title, subtitle, action;
  final bool autoPlay;
  final VoidCallback? onAction;

  /// Freezes the loop at this time (seconds, taken modulo [WeightWaveWallMotion.loop]).
  final double? previewTime;

  @override
  State<WeightWaveWall> createState() => WeightWaveWallState();
}

/// The word's letters at each weight step, sized so two words of the heaviest weight fill a row.
class WeightWaveWallFace {
  WeightWaveWallFace(this.word, this.width) {
    const unit = 100.0;
    var heavy = 0.0;
    for (final c in word.split('')) {
      final p = _letter(c, 900, unit, 1);
      heavy += p.width;
      p.dispose();
    }
    size = (width - 32) / (2 * heavy / unit + .2);
    xHeight = _M.xHeight * size;
    pitch = xHeight / .7;
    column = heavy / unit * size;
    gap = .2 * size;
    painters = [
      for (var level = 0; level < _M.levels; level++)
        [
          for (final c in word.split(''))
            _letter(c, _M.weightOf(level), size, _M.opacityOf(level)),
        ],
    ];
    ascents = [
      for (final row in painters)
        [
          for (final p in row)
            p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ],
    ];
  }

  final String word;
  final double width;
  static const family = 'WeightWaveWallEpilogueVF';
  static const margin = 16.0;
  late final double size, xHeight, pitch, column, gap;

  /// Per weight step, per letter of the word.
  late final List<List<TextPainter>> painters;
  late final List<List<double>> ascents;

  static TextPainter _letter(
    String c,
    double weight,
    double size,
    double opacity,
  ) => TextPainter(
    text: TextSpan(
      text: c,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        fontVariations: [ui.FontVariation('wght', weight)],
        color: Color.fromRGBO(255, 255, 255, opacity),
        fontFeatures: const [
          ui.FontFeature.disable('kern'),
          ui.FontFeature.disable('liga'),
        ],
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  void dispose() {
    for (final row in painters) {
      for (final p in row) {
        p.dispose();
      }
    }
  }
}

class WeightWaveWallState extends State<WeightWaveWall>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final blend = WeightWaveWallTween();
  WeightWaveWallFace? _face;

  double loopTime = 0;
  Offset finger = Offset.zero;
  double touchStart = 0;
  bool dragging = false;
  double? _settleAt;

  bool get _previewing => widget.previewTime != null;

  /// The wave's loop time drawn now.
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    return reducedMotion ? 0 : loopTime;
  }

  /// How much of the touch's field is mixed in (0 … 1).
  double get field => _previewing || reducedMotion ? 0 : blend.value(now);

  WeightWaveWallFace face(double width) {
    final f = _face;
    if (f != null && f.width == width && f.word == widget.word) return f;
    f?.dispose();
    return _face = WeightWaveWallFace(widget.word, width);
  }

  @override
  bool get moving =>
      !_previewing &&
      !reducedMotion &&
      (widget.autoPlay ||
          dragging ||
          _settleAt != null ||
          !blend.settled(now) ||
          blend.value(now) > 0);

  @override
  void onTick(double now, double dt) {
    if (widget.autoPlay) {
      loopTime = (loopTime + dt) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
    }
    final settle = _settleAt;
    if (settle != null && now >= settle && !dragging) {
      _settleAt = null;
      loopTime = widget.autoPlay ? (now - settle) % _M.loop : 0;
      blend.retarget(settle, 0, _M.blendOut, _M.easeInOut);
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _face?.dispose();
    _face = null;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(WeightWaveWall oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _face?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (reducedMotion || _previewing) return;
    finger = e.localPosition;
    if (!dragging) {
      dragging = true;
      _settleAt = null;
      touchStart = now;
      blend.retarget(
        now,
        1,
        _M.blendIn * (1 - blend.value(now)),
        easeOutStrong,
      );
      HapticFeedback.lightImpact();
    }
    wake();
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    if (!dragging) return;
    finger = e.localPosition;
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (!dragging) return;
    dragging = false;
    _settleAt = now + _M.idle;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final w = widget;
    const mono = '.AppleSystemUIFontMonospaced';
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: CustomPaint(painter: _WallPainter(this, _repaint)),
            ),
            // The status bar and the copy each sit on a fade to black.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: safe.top + 44,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF000000),
                        Color(0xBF000000),
                        Color(0x00000000),
                      ],
                      stops: [0, .5, 1],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 440 + safe.bottom,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x00000000),
                        Color(0xEB000000),
                        Color(0xFF000000),
                        Color(0xFF000000),
                      ],
                      stops: [0, .4, .55, 1],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: safe.bottom + (math.max(safe.bottom, 16) > 16 ? 8 : 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    w.kicker.toUpperCase(),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontFamily: mono,
                      fontFamilyFallback: const ['SF Mono', 'Menlo', 'Courier'],
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 2,
                      color: rgb(0xFFFFFF, .55),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      w.title,
                      maxLines: 1,
                      softWrap: false,
                      textScaler: TextScaler.noScaling,
                      style: typeStyle(
                        34,
                        rgb(0xFFFFFF),
                        weight: FontWeight.w600,
                        kerning: -.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    w.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: typeStyle(15, rgb(0xFFFFFF, .6), kerning: -.23),
                  ),
                  const SizedBox(height: 24),
                  Semantics(
                    button: true,
                    label: w.action,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: w.onAction,
                      child: Container(
                        height: 56,
                        alignment: Alignment.center,
                        decoration: const ShapeDecoration(
                          color: Color(0xFFFFFFFF),
                          shape: StadiumBorder(),
                        ),
                        child: Text(
                          w.action,
                          textScaler: TextScaler.noScaling,
                          style: typeStyle(
                            17,
                            rgb(0x000000),
                            weight: FontWeight.w600,
                            kerning: -.43,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WallPainter extends CustomPainter {
  _WallPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final WeightWaveWallState state;

  @override
  void paint(Canvas canvas, Size size) {
    final wall = state.face(size.width);
    final letters = state.widget.word.length;
    if (letters == 0) return;
    final t = state.time;
    final k = state.field;
    final since = state.now - state.touchStart;
    final finger = state.finger;
    final perRow = letters * 2;
    final rows = (size.height / wall.pitch).ceil() + 1;
    final firstBaseline =
        (size.height - (rows - 1) * wall.pitch) / 2 + wall.xHeight / 2;
    for (var row = 0; row < rows; row++) {
      final baseline = firstBaseline + row * wall.pitch;
      final middle = baseline - wall.xHeight / 2;
      for (var column = 0; column < 2; column++) {
        final left =
            WeightWaveWallFace.margin + column * (wall.column + wall.gap);
        var x = left;
        for (var i = 0; i < letters; i++) {
          final u = (column * letters + i + .5) / perRow;
          var s = _M.wave(u, row, t);
          if (k > 0) {
            final cx = left + (i + .5) * wall.column / letters;
            final d = math.sqrt(
              (cx - finger.dx) * (cx - finger.dx) +
                  (middle - finger.dy) * (middle - finger.dy),
            );
            s += (_M.touch(d, since) - s) * k;
          }
          final level = _M.level(s);
          final glyph = wall.painters[level][i];
          glyph.paint(canvas, Offset(x, baseline - wall.ascents[level][i]));
          x += glyph.width;
        }
      }
    }
  }

  @override
  bool shouldRepaint(_WallPainter old) => old.state != state;
}
