import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DaylightMotion;

/// The bundled artwork: the glossy split day-and-night icon of an invented app.
abstract final class DaylightIconRevealResources {
  static ui.Image? icon;
  static Future<void>? _loading;
  static bool get ready => icon != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final data = await rootBundle.load(
      'lib/blocks/splash/daylight_icon_reveal/assets/daylight_icon.webp',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    icon = (await codec.getNextFrame()).image;
  }
}

/// Daylight Icon Reveal: the welcome screen of an invented app. A glossy split day-and-night icon
/// rises oversized from below on a perspective plane and settles in the upper third; the headline,
/// a line of copy, a violet Continue button and the small print come out of a soft focus under it.
///
/// Port of Swift's `DaylightIconReveal`: an 8.8 s loop that starts and ends on the empty lavender
/// page. A finger on the button stops the clock; 2 s after it lifts the screen settles (0.24 s) and
/// the loop starts again 0.65 s later. Continue (ready from 2.25 s to 7.2 s) stops the loop at the
/// settled screen and rewrites the copy; Replay welcome starts it again. Without [autoPlay] the screen
/// sits settled and Replay plays the introduction once. Under Reduce Motion everything is in place and
/// only the text fades. Large text sizes (over 1.4x) give a compact layout that scrolls; the
/// progressive edge blur Swift adds there is not drawn.
class DaylightIconReveal extends StatefulWidget {
  const DaylightIconReveal({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onContinue,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (and switches touch off).
  final double? previewTime;

  /// Called when Continue is pressed.
  final VoidCallback? onContinue;

  @override
  State<DaylightIconReveal> createState() => DaylightIconRevealState();
}

/// The text styles of the block at a text scale (`fontScale`).
class _Styles {
  _Styles(double scale)
    : title = typeStyle(
        31 * math.min(scale, 1.6),
        rgb(0x181820),
        weight: FontWeight.w700,
        lineHeight: 36 * math.min(scale, 1.6),
        kerning: -.65,
      ),
      subtitle = typeStyle(15 * scale, rgb(0x8E8C96), lineHeight: 20 * scale),
      button = typeStyle(
        16 * scale,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
        lineHeight: 22 * scale,
      ),
      note = typeStyle(9.5 * scale, rgb(0x9A98A2), lineHeight: 12.5 * scale);

  final TextStyle title, subtitle, button, note;
}

/// Where everything sits on the page (in scroll-content points). Sizes only, no painters.
class _Layout {
  _Layout(
    this.size,
    this.safeTop,
    this.safeBottom,
    this.fontScale,
    this.began,
  ) {
    final w = size.width, h = size.height;
    compact = fontScale > 1.4;
    styles = _Styles(fontScale);
    heroHeight = math.max(compact ? 240.0 : 320.0, h * (compact ? .38 : .57));
    final bottomPadding = math.max(safeBottom, 18.0);
    final inset = w > 420 ? 40.0 : 25.0;
    columnWidth = w - inset * 2;
    subtitleWidth = math.min(300.0, columnWidth);
    noteWidth = math.max(1.0, columnWidth - 112);
    final titleH = textPainter(
      DaylightCopy.title(began),
      styles.title,
      width: columnWidth,
      align: TextAlign.center,
    ).height;
    final subtitleH = textPainter(
      DaylightCopy.subtitle(began),
      styles.subtitle,
      width: subtitleWidth,
      align: TextAlign.center,
    ).height;
    final noteH = textPainter(
      DaylightCopy.note(began),
      styles.note,
      width: noteWidth,
      align: TextAlign.center,
    ).height;
    final buttonH = math.max(48.0, 22 * fontScale + 26);
    final topPad = compact ? 16.0 : 26.0;
    final content =
        topPad + titleH + 10 + subtitleH + 23 + buttonH + 14 + noteH + 12;
    final copyH = compact
        ? content
        : math.max(content, h - bottomPadding - heroHeight);
    var y = heroHeight + (copyH - content) / 2 + (compact ? 0 : h * .032);
    y += topPad;
    title = Rect.fromLTWH(inset, y, columnWidth, titleH);
    y += titleH + 10;
    subtitle = Rect.fromLTWH(inset, y, columnWidth, subtitleH);
    y += subtitleH + 23;
    final buttonW = math.min(columnWidth * .66, 300.0);
    button = Rect.fromLTWH((w - buttonW) / 2, y, buttonW, buttonH);
    y += buttonH + 14;
    note = Rect.fromLTWH(inset + 56, y, noteWidth, noteH);
    pageHeight = math.max(h, heroHeight + copyH + bottomPadding);
    // The icon's plane: the whole window, or 80% of it centred in a compact hero.
    artWidth = compact ? w * .8 : w;
    artHeight = compact ? h * .8 : h;
    artLeft = (w - artWidth) / 2;
    artTop = compact ? (heroHeight + safeTop) / 2 - artHeight * .35836 : 0;
    glowY = compact ? heroHeight / 2 : h * .358;
  }

  final Size size;
  final double safeTop, safeBottom, fontScale;
  final bool began;
  late final bool compact;
  late final _Styles styles;
  late final double heroHeight, columnWidth, subtitleWidth, noteWidth;
  late final double pageHeight, artWidth, artHeight, artLeft, artTop, glowY;
  late final Rect title, subtitle, button, note;

  bool same(Size s, double top, double bottom, double scale, bool b) =>
      s == size &&
      top == safeTop &&
      bottom == safeBottom &&
      scale == fontScale &&
      b == began;
}

enum _Segment { still, loop, ramp }

class DaylightIconRevealState extends State<DaylightIconReveal>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _DaylightPainter(this, _frame);
  _Layout? _layout;

  // The clock (Swift's `Segment`).
  _Segment _segment = _Segment.still;
  double _still = 0, _origin = 0;
  double _rampFrom = 0, _rampTo = 0, _rampStart = 0, _rampDuration = 1;
  bool _rampEases = false;

  // State the painter reads.
  bool began = false, previousBegan = false, pressed = false;
  double? _swapStart;
  bool _swapping = false;

  // Inputs and pending work (Swift's timers as deadlines on the block's clock).
  bool _holding = false, _landed = false;
  int _replayEpoch = 0;
  double? _restartAt, _playAt, _rampEndAt, _landAt, _swapEndAt;

  // The button press (`PressScale`): 0 up, 1 down, 150 ms on the strong ease-out.
  bool _down = false;
  double _pressFrom = 0, _pressTarget = 0, _pressAt = -1;

  // The finger on the button.
  bool _active = false, _inside = false;

  bool get _previewing => widget.previewTime != null;

  /// The loop time `t` in seconds.
  double get time => switch (_segment) {
    _Segment.still => _still,
    _Segment.loop => math.max(0.0, now - _origin) % _M.loop,
    _Segment.ramp =>
      _rampFrom +
          (_rampTo - _rampFrom) *
              (_rampEases
                  ? _M.easeOut((now - _rampStart) / _rampDuration)
                  : clamp01((now - _rampStart) / _rampDuration)),
  };

  /// 0...1 of the press animation.
  double get press {
    if (_pressAt < 0) return _pressTarget;
    return _pressFrom +
        (_pressTarget - _pressFrom) * _M.easeOut((now - _pressAt) / .15);
  }

  bool get ready => _M.isReady(time, reducedMotion);

  /// Seconds since the copy changed while it cross-fades; null otherwise.
  double? get swapElapsed {
    final start = _swapStart;
    return _swapping && start != null ? math.max(0.0, now - start) : null;
  }

  @override
  bool get moving =>
      _segment != _Segment.still ||
      _swapping ||
      _restartAt != null ||
      _playAt != null ||
      _rampEndAt != null ||
      _landAt != null ||
      _swapEndAt != null ||
      (_pressAt >= 0 && now - _pressAt < .15);

  @override
  void initState() {
    super.initState();
    _still = widget.previewTime != null
        ? _M.previewPhase(widget.previewTime!)
        : (widget.autoPlay ? 0 : 4);
    if (!DaylightIconRevealResources.ready) {
      DaylightIconRevealResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _sync();
  }

  void _fontsChanged() {
    _layout = null;
    if (mounted) setState(() {});
  }

  // MARK: clock control

  void _setStill(double value) {
    _segment = _Segment.still;
    _still = value;
  }

  void _freeze() => _setStill(time);

  void _startLoop() {
    _segment = _Segment.loop;
    _origin = now;
  }

  void _startRamp(
    double to,
    double from,
    double duration,
    bool eases,
    double at,
  ) {
    _segment = _Segment.ramp;
    _rampFrom = from;
    _rampTo = to;
    _rampStart = at;
    _rampDuration = duration;
    _rampEases = eases;
    _rampEndAt = at + duration;
  }

  void _cancelTimers() {
    _restartAt = _playAt = _rampEndAt = _landAt = null;
  }

  void _play() {
    if (!widget.autoPlay || reducedMotion || _holding || began || _previewing) {
      return;
    }
    _startLoop();
  }

  /// The component's effect: stop what runs and start what is due.
  void _sync() {
    _cancelTimers();
    _freeze();
    final preview = widget.previewTime;
    if (preview != null) {
      _setStill(_M.previewPhase(preview));
    } else if (!widget.autoPlay &&
        _replayEpoch > 0 &&
        !began &&
        !reducedMotion) {
      // Replay without autoPlay: the introduction runs once, over 4 s.
      _startRamp(4, 0, 4, false, now);
      if (!_landed) _landAt = now + 2.45;
    } else {
      _play();
    }
    _updateDown();
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    // Pending work, in the order it falls due.
    for (var guard = 0; guard < 6; guard++) {
      double? due;
      due = _earlier(due, _restartAt, now);
      due = _earlier(due, _rampEndAt, now);
      due = _earlier(due, _playAt, now);
      due = _earlier(due, _landAt, now);
      due = _earlier(due, _swapEndAt, now);
      if (due == null) break;
      if (_restartAt == due) {
        _restartAt = null;
        if (!began && widget.autoPlay && !reducedMotion && !_holding) {
          // Finish settling before starting the loop again.
          final from = time;
          _startRamp(4, from, .24, true, due);
          _playAt = due + .65;
        }
      } else if (_rampEndAt == due) {
        _rampEndAt = null;
        if (_segment == _Segment.ramp) _setStill(_rampTo);
      } else if (_playAt == due) {
        _playAt = null;
        _play();
        if (_segment == _Segment.loop) _origin = due;
      } else if (_landAt == due) {
        _landAt = null;
        if (!_landed) {
          _landed = true;
          HapticFeedback.lightImpact();
        }
      } else if (_swapEndAt == due) {
        _swapEndAt = null;
        _swapping = false;
      }
    }
    _updateDown();
    _frame.value++;
  }

  static double? _earlier(double? due, double? at, double now) =>
      at != null && at <= now + 1e-9 && (due == null || at < due) ? at : due;

  @override
  void onReducedMotion(bool reduced) => _sync();

  @override
  void didUpdateWidget(DaylightIconReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime ||
        oldWidget.autoPlay != widget.autoPlay) {
      _sync();
    }
    _frame.value++;
  }

  // MARK: the button

  void _updateDown() {
    final down = pressed && ready;
    if (down == _down) return;
    _pressFrom = press;
    _down = down;
    _pressTarget = down ? 1 : 0;
    _pressAt = now;
    wake();
  }

  void _pressIn() {
    if (_previewing) return;
    _holding = true;
    pressed = true;
    _cancelTimers();
    _freeze();
    _updateDown();
    _frame.value++;
    wake();
  }

  void _pressOut() {
    if (_previewing) return;
    _holding = false;
    pressed = false;
    _restartAt = now + 2;
    _updateDown();
    _frame.value++;
    wake();
  }

  /// `continueAction`: Continue begins the story, Replay welcome starts it over.
  void continueAction() {
    if (_previewing) return;
    _cancelTimers();
    _freeze();
    HapticFeedback.selectionClick();
    final wasBegan = began;
    if (wasBegan) {
      _landed = false;
      _replayEpoch++;
      began = false;
      if (reducedMotion) _setStill(4);
    } else {
      began = true;
      _setStill(4);
    }
    previousBegan = wasBegan;
    _swapStart = now;
    _swapping = true;
    _swapEndAt = now + _M.swapDuration + .1;
    if (!wasBegan) widget.onContinue?.call();
    setState(() {});
    _sync();
  }

  /// The button's centre in the block, where the copy is now (for tests).
  Offset get buttonCenter => _buttonRect.center;

  Rect get _buttonRect {
    final layout = _layout;
    if (layout == null) return Rect.zero;
    final dy = _M
        .reveal(
          DaylightBlock.button,
          time,
          reducedMotion,
          layout.size.height * .25,
        )
        .$3;
    return layout.button.shift(Offset(0, dy));
  }

  void _down_(PointerDownEvent e) {
    if (_previewing || _active) return;
    if (!_buttonRect.contains(e.localPosition)) return;
    if (!ready) return;
    _active = _inside = true;
    _pressIn();
  }

  void _move(PointerMoveEvent e) {
    if (!_active) return;
    final within = _buttonRect.inflate(16).contains(e.localPosition);
    if (_inside && !within) {
      _inside = false;
      _pressOut();
    } else if (!_inside && within) {
      _inside = true;
      _pressIn();
    }
  }

  void _up(PointerUpEvent e) {
    if (!_active) return;
    _active = false;
    if (_inside) {
      _inside = false;
      _pressOut();
      continueAction();
    }
  }

  void _cancel(PointerCancelEvent e) {
    if (!_active) return;
    _active = false;
    if (_inside) {
      _inside = false;
      _pressOut();
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final fontScale = media.textScaler.scale(1);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: _ground,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final top = media.padding.top, bottom = media.padding.bottom;
            var layout = _layout;
            if (layout == null ||
                !layout.same(size, top, bottom, fontScale, began)) {
              layout = _layout = _Layout(size, top, bottom, fontScale, began);
            }
            final button = layout.button;
            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: SizedBox(
                width: size.width,
                height: layout.pageHeight,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Semantics(
                        container: true,
                        identifier: 'daylight-icon-reveal',
                        label:
                            '${DaylightCopy.title(began).replaceAll('\n', ' ')} ${DaylightCopy.subtitle(began)}',
                        hint: DaylightCopy.note(began),
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: _down_,
                          onPointerMove: _move,
                          onPointerUp: _up,
                          onPointerCancel: _cancel,
                          child: RepaintBoundary(
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _painter,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fromRect(
                      rect: button,
                      child: Semantics(
                        container: true,
                        button: true,
                        label: DaylightCopy.button(began),
                        onTap: () {
                          if (ready) continueAction();
                        },
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

const _ground = Color(0xFFF0EFF5);

class _DaylightPainter extends CustomPainter {
  _DaylightPainter(this.state, Listenable frame) : super(repaint: frame);
  final DaylightIconRevealState state;

  final _fill = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _glintPaint = Paint();
  final _shadow = Paint()..color = rgb(0x503AD4, .75);
  final _plane = Float64List(16);
  Shader? _warm, _cool;
  double _glowRadius = -1;

  static final _glintShader = ui.Gradient.linear(
    Offset.zero,
    const Offset(96, 0),
    const [
      Color(0x00FFFFFF),
      Color(0x40FFFFFF),
      Color(0xB8FFFFFF),
      Color(0x40FFFFFF),
      Color(0x00FFFFFF),
    ],
    const [0, .3, .5, .7, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final layout = state._layout;
    if (layout == null) return;
    final t = state.time;
    final reduced = state.reducedMotion;
    canvas.drawRect(Offset.zero & size, _fill..color = _ground);
    _glow(canvas, layout, t, reduced);
    _icon(canvas, layout, t, reduced);
    _copy(canvas, layout, t, reduced);
  }

  // MARK: hero

  void _glow(Canvas canvas, _Layout layout, double t, bool reduced) {
    final w = layout.size.width;
    final rx = w * .42, ry = w * .36;
    if (_glowRadius != rx) {
      _glowRadius = rx;
      _warm = ui.Gradient.radial(Offset.zero, rx, [
        rgb(0xFFD35A, .42),
        rgb(0xFFD35A, 0),
      ]);
      _cool = ui.Gradient.radial(Offset.zero, rx, [
        rgb(0x5B4BE0, .34),
        rgb(0x5B4BE0, 0),
      ]);
    }
    final hero = Rect.fromLTWH(0, 0, w, layout.heroHeight);
    canvas
      ..save()
      ..clipRect(hero);
    paintGroup(canvas, hero, _M.glow(t, reduced), () {
      for (final (shader, cx) in [(_warm!, w * .36), (_cool!, w * .64)]) {
        canvas
          ..save()
          ..translate(cx, layout.glowY)
          ..scale(1, ry / rx)
          ..drawCircle(
            Offset.zero,
            rx,
            _fill
              ..color = const Color(0xFFFFFFFF)
              ..shader = shader,
          )
          ..restore();
      }
      _fill.shader = null;
    });
    canvas.restore();
  }

  void _icon(Canvas canvas, _Layout layout, double t, bool reduced) {
    final image = DaylightIconRevealResources.icon;
    if (image == null) return;
    final (recedeAlpha, recedeBlur, recedeScale) = _M.recede(t, reduced);
    final alpha = _M.iconOpacity(t, reduced) * recedeAlpha;
    if (alpha <= .001) return;
    _M.imagePlane(
      _M.iconTime(t, reduced),
      layout.artWidth,
      layout.artHeight,
      _plane,
    );
    const box = _M.imageSize;
    canvas
      ..save()
      ..translate(layout.artLeft, layout.artTop)
      ..transform(_plane);
    paintAbout(canvas, const Offset(box / 2, box / 2), scale: recedeScale, () {
      _image
        ..color = Color.fromRGBO(255, 255, 255, clamp01(alpha))
        ..imageFilter = recedeBlur > .01
            ? ui.ImageFilter.blur(
                sigmaX: recedeBlur * .25,
                sigmaY: recedeBlur * .25,
                tileMode: TileMode.decal,
              )
            : null;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        const Rect.fromLTWH(0, 0, box, box),
        _image,
      );
      final (glintAlpha, glintX) = _M.glint(t, reduced);
      final a = glintAlpha * alpha;
      if (a > .001) {
        const clipW = box * _M.bodyWidth, clipH = box * _M.bodyHeight;
        canvas
          ..save()
          ..translate(box * _M.bodyX, box * _M.bodyY)
          ..clipRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(0, 0, clipW, clipH),
              const Radius.circular(clipW * .235),
            ),
          )
          ..translate(glintX, -60)
          ..translate(48, (clipH + 120) / 2)
          ..rotate(18 * math.pi / 180)
          ..translate(-48, -(clipH + 120) / 2)
          ..drawRect(
            const Rect.fromLTWH(0, 0, 96, clipH + 120),
            _glintPaint
              ..shader = _glintShader
              ..color = Color.fromRGBO(255, 255, 255, clamp01(a)),
          )
          ..restore();
      }
    });
    canvas.restore();
  }

  // MARK: copy

  void _copy(Canvas canvas, _Layout layout, double t, bool reduced) {
    final h = layout.size.height;
    final began = state.began, previous = state.previousBegan;
    final elapsed = state.swapElapsed;
    final styles = layout.styles;

    void block(
      DaylightBlock which,
      Rect rect,
      double distance,
      void Function(Rect r) draw,
    ) {
      final (opacity, blur, dy) = _M.reveal(which, t, reduced, distance);
      final r = rect.shift(Offset(0, dy));
      // SwiftUI `.blur(radius: blur * 0.5)`, drawn at half that as a sigma.
      paintGroup(
        canvas,
        r.inflate(40),
        opacity,
        () => draw(r),
        blur: blur * .25,
      );
    }

    void swapText(
      Rect r,
      String text,
      String old,
      TextStyle style,
      double width,
      double delay,
    ) {
      final (incoming, lift, outgoing) = _M.swap(elapsed, reduced, delay);
      final cx = r.center.dx;
      final painter = textPainter(
        text,
        style,
        width: width,
        align: TextAlign.center,
      );
      paintGroup(canvas, r.inflate(20), incoming, () {
        painter.paint(canvas, Offset(cx - width / 2, r.top + lift));
      });
      if (outgoing > .001) {
        final before = textPainter(
          old,
          style,
          width: width,
          align: TextAlign.center,
        );
        paintGroup(canvas, r.inflate(40), outgoing, () {
          before.paint(canvas, Offset(cx - width / 2, r.top));
        });
      }
    }

    block(DaylightBlock.title, layout.title, h * .32, (r) {
      swapText(
        r,
        DaylightCopy.title(began),
        DaylightCopy.title(previous),
        styles.title,
        layout.columnWidth,
        0,
      );
    });
    block(DaylightBlock.subtitle, layout.subtitle, h * .29, (r) {
      swapText(
        r,
        DaylightCopy.subtitle(began),
        DaylightCopy.subtitle(previous),
        styles.subtitle,
        layout.subtitleWidth,
        .05,
      );
    });
    block(DaylightBlock.button, layout.button, h * .25, (r) {
      _button(canvas, r, layout, reduced);
    });
    block(DaylightBlock.note, layout.note, 8, (r) {
      swapText(
        r,
        DaylightCopy.note(began),
        DaylightCopy.note(previous),
        styles.note,
        layout.noteWidth,
        .1,
      );
    });
  }

  void _button(Canvas canvas, Rect r, _Layout layout, bool reduced) {
    final p = state.press;
    final draw = () {
      // `0 12px 22px -12px rgba(80,58,212,.75)`: the box shrunk by 12, 12 lower, blurred.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          r.deflate(12).shift(const Offset(0, 12)),
          const Radius.circular(4),
        ),
        _shadow..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      final face = RRect.fromRectAndRadius(r, const Radius.circular(16));
      canvas.drawRRect(face, _fill..color = rgb(0x503AD4));
      // `0 1px 0 rgba(255,255,255,.18) inset`: a 1 pt highlight along the top edge.
      canvas
        ..save()
        ..clipRRect(face)
        ..drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(r.inflate(20))
            ..addRRect(face.shift(const Offset(0, 1))),
          _fill..color = const Color(0x2EFFFFFF),
        )
        ..restore();
      final label = textPainter(
        DaylightCopy.button(state.began),
        layout.styles.button,
      );
      label.paint(
        canvas,
        Offset(r.center.dx - label.width / 2, r.center.dy - label.height / 2),
      );
    };
    if (reduced) {
      paintGroup(canvas, r.inflate(30), 1 - .28 * p, draw);
    } else {
      paintAbout(canvas, r.center, draw, scale: 1 - .04 * p);
    }
  }

  @override
  bool shouldRepaint(_DaylightPainter old) => false;
}
