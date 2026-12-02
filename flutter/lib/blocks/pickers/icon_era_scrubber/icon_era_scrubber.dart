import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _dir = 'lib/blocks/pickers/icon_era_scrubber';
typedef _M = IconEraScrubberMotion;

class IconEraScrubberResources {
  static ui.FragmentProgram? icon;
  static Future<void>? _loading;

  static bool get ready => icon != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    icon = await ui.FragmentProgram.fromAsset('$_dir/icon.frag');
  }
}

/// "App icon history — Postbox": one app's icon, ray-marched in a shader, morphs through four design eras as a
/// year ruler is scrubbed from 2008 to 2026: Glossy (a bevelled blue tile and an airmail envelope with a red
/// stamp), Flat (a printed white envelope), Soft (rounded light) and Glass (clear glass that bends the room's two
/// drifting lights, the envelope folded into a paper plane). The year, the era's name and line sit under it, and
/// the icon leans with the scrubbing speed.
///
/// [autoPlay] runs a 10 s loop: a finger scrubs the ruler era by era to 2026 and flicks back to 2008. Touch:
/// drag the ruler (28 pt a year, rubber-banding past the ends, gliding to a year on release) or tap a year on it;
/// 2 s after the last touch the year glides back to 2008 and the loop restarts. Reduce Motion: no lean and no
/// drifting lights; the year eases between values.
class IconEraScrubber extends StatefulWidget {
  const IconEraScrubber({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = IconEraScrubberMotion.loop;

  @override
  State<IconEraScrubber> createState() => IconEraScrubberState();
}

class IconEraScrubberState extends State<IconEraScrubber>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = IconEraScrubberDriver();
  final frame = IconEraScrubberFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _IconEraPainter(this, _repaint);
  IconEraScrubberLayout layout = const IconEraScrubberLayout(393, 852, 59, 34);
  double pixelRatio = 3;
  int _shown = 2008;
  int? _pointer;
  Offset _down = Offset.zero;
  double _vx = 0, _lastX = 0, _lastT = 0;

  /// The year on screen, rounded.
  int get shown => _shown;

  @override
  bool get moving => widget.previewTime == null && driver.moving(now);

  @override
  void initState() {
    super.initState();
    driver.configure(widget.autoPlay, false, now);
    if (!IconEraScrubberResources.ready) {
      IconEraScrubberResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _compute();
    _shown = (frame.year.clamp(_M.first, _M.last) + .5).floor();
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.preferences(widget.autoPlay, reduced, now);
    _present();
  }

  @override
  void didUpdateWidget(IconEraScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay)
      driver.preferences(widget.autoPlay, reducedMotion, now);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  /// The light phase for this frame.
  double get phase => widget.previewTime != null
      ? 2 * math.pi * (widget.previewTime! % _M.loop) / _M.loop
      : driver.phase;

  void _compute() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.frameAt(preview % _M.loop, frame);
    } else {
      driver.sample(now, frame);
    }
  }

  @override
  void onTick(double now, double dt) => _present();

  void _present() {
    _compute();
    final shown = (frame.year.clamp(_M.first, _M.last) + .5).floor();
    if (shown != _shown) {
      if (driver.sampledManual && widget.previewTime == null)
        HapticFeedback.selectionClick();
      _shown = shown;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  void step(int direction) {
    if (widget.previewTime != null) return;
    driver.step(direction, now);
    _present();
    wake();
  }

  /// The event's time in seconds; synthetic events without a stamp use the clock.
  double _stamp(PointerEvent e) => e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _vx = 0;
    _lastX = e.localPosition.dx;
    _lastT = _stamp(e);
    driver.began(now, e.localPosition.dx, e.localPosition.dy, layout);
    _present();
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final t = _stamp(e);
    _vx = (e.localPosition.dx - _lastX) / math.max(.001, t - _lastT);
    _lastX = e.localPosition.dx;
    _lastT = t;
    final d = e.localPosition - _down;
    driver.changed(now, d.dx, d.dy, _vx);
    _present();
    wake();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    // A held ruler releases at rest, rather than reusing the last drag event's speed.
    if (_stamp(e) - _lastT > .05) _vx = 0;
    driver.ended(
      now,
      e.localPosition.dx,
      _vx,
      layout,
      cancelled: e is! PointerUpEvent,
    );
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final live = widget.previewTime == null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final l = IconEraScrubberLayout(
          size.width,
          size.height,
          pad.top,
          pad.bottom,
        );
        if (l.w != layout.w ||
            l.h != layout.h ||
            l.top != layout.top ||
            l.bottom != layout.bottom)
          layout = l;
        final era = IconEraScrubberPainterText
            .eras[math.min(3, (_M.eraOf(_shown.toDouble()) + .5).floor())]
            .$1;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: l.titleTop + 20,
                height: 26,
                child: Semantics(
                  header: true,
                  label: 'App icon history. Postbox',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: l.rulerTop - 24,
                height: 96,
                child: Semantics(
                  label: 'Postbox icon by year',
                  value: '$_shown, $era',
                  increasedValue: '${math.min(2026, _shown + 1)}',
                  decreasedValue: '${math.max(2008, _shown - 1)}',
                  onIncrease: live ? () => step(1) : null,
                  onDecrease: live ? () => step(-1) : null,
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

/// The words of the four eras.
abstract final class IconEraScrubberPainterText {
  static const eras = [
    ('Glossy', 'Gloss, bevels and airmail paper'),
    ('Flat', 'Thin lines and clean colour'),
    ('Soft', 'Rounded light and gentle depth'),
    ('Glass', 'Clear glass that bends the light'),
  ];
}

class _IconEraPainter extends CustomPainter {
  _IconEraPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final IconEraScrubberState state;
  ui.FragmentShader? _shader;
  final _fill = Paint();
  final _layer = Paint();
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = const Color(0xCCFFFFFF);

  static final _ink = rgb(0xF3F4F8),
      _mute = rgb(0x8C8FA0),
      _tick = rgb(0x5A5D6E);
  static const _inter = 'IconEraScrubberInter';
  static final _kicker = typeStyle(
    13,
    _mute,
    family: '${_inter}Medium',
    kerning: .4,
  );
  static final _app = typeStyle(20, _ink, family: '${_inter}SemiBold');
  static final _year = typeStyle(
    56,
    _ink,
    family: '${_inter}SemiBold',
    tabular: true,
  );
  static final _era = typeStyle(17, _ink, family: '${_inter}SemiBold');
  static final _line = typeStyle(14, _mute, family: '${_inter}Regular');
  static final _label = typeStyle(
    12,
    _mute,
    family: '${_inter}Medium',
    tabular: true,
  );
  static final _labels = [
    for (var y = 2008; y <= 2026; y += 2)
      "'${(y % 100).toString().padLeft(2, '0')}",
  ];
  static final _years = [for (var y = 2008; y <= 2026; y++) '$y'];

  /// [text] centred in a box [h] tall whose top is at [top], faded by [alpha].
  void _centred(
    Canvas c,
    String text,
    TextStyle style,
    double w,
    double top,
    double h, [
    double alpha = 1,
  ]) {
    if (alpha <= .001) return;
    final p = textPainter(text, style);
    final at = Offset((w - p.width) / 2, top + (h - p.height) / 2);
    if (alpha < .999) {
      c.saveLayer(
        at & p.size,
        _layer..color = Color.fromRGBO(255, 255, 255, alpha),
      );
      p.paint(c, at);
      c.restore();
    } else {
      p.paint(c, at);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = state, l = s.layout, f = s.frame;
    final program = IconEraScrubberResources.icon;
    if (program != null) {
      final sh = _shader ??= program.fragmentShader();
      sh
        ..setFloat(0, l.iconX)
        ..setFloat(1, l.iconY)
        ..setFloat(2, IconEraScrubberLayout.iconHalf)
        ..setFloat(3, s.pixelRatio)
        ..setFloat(4, _M.eraOf(f.year))
        ..setFloat(5, .14 + .35 * f.lean)
        ..setFloat(6, .1 + .05 * f.lean.abs())
        ..setFloat(7, s.phase)
        ..setFloat(8, l.w)
        ..setFloat(9, l.h)
        ..setFloat(10, 1)
        ..setFloat(11, 0);
      canvas.drawRect(Offset.zero & size, _fill..shader = sh);
      _fill.shader = null;
    } else {
      canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x09090F));
    }

    // The words.
    _centred(canvas, 'App icon history', _kicker, l.w, l.titleTop, 18);
    _centred(canvas, 'Postbox', _app, l.w, l.titleTop + 20, 26);
    _centred(canvas, _years[s.shown - 2008], _year, l.w, l.yearTop, 64);
    final era = _M.eraOf(f.year);
    for (var i = 0; i < 4; i++) {
      final d = era - i;
      // the nearer era's words show, swapping in a quick fade at the change's middle
      final k = ((.53 - d.abs()) / .06).clamp(0.0, 1.0);
      if (k <= 0) continue;
      final top = l.yearTop + 68 - 14 * d.clamp(-1.0, 1.0);
      _centred(
        canvas,
        IconEraScrubberPainterText.eras[i].$1,
        _era,
        l.w,
        top,
        24,
        k * k,
      );
      _centred(
        canvas,
        IconEraScrubberPainterText.eras[i].$2,
        _line,
        l.w,
        top + 26,
        20,
        k * k,
      );
    }

    // The ruler: unlabelled ticks past both ends fade out, so it runs off the screen at 2008 and 2026 too.
    for (var away = 1; away <= 8; away++) {
      _fill.color = _tick.withValues(alpha: .55 * (1 - away / 9));
      for (var side = 0; side < 2; side++) {
        final year = side == 0 ? 2008 - away : 2026 + away;
        final x = l.w / 2 + (year - f.year) * _M.step;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - .75, l.rulerTop, 1.5, 14),
            const Radius.circular(1),
          ),
          _fill,
        );
      }
    }
    for (var year = 2008; year <= 2026; year++) {
      final x = l.w / 2 + (year - f.year) * _M.step;
      final major = year % 2 == 0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - .75, l.rulerTop, 1.5, major ? 24 : 14),
          const Radius.circular(1),
        ),
        _fill..color = major ? _mute : _tick,
      );
      if (major) {
        final p = textPainter(_labels[(year - 2008) ~/ 2], _label);
        p.paint(canvas, Offset(x - p.width / 2, l.rulerTop + 32));
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(l.w / 2 - 1, l.rulerTop - 8, 2, 40),
        const Radius.circular(1),
      ),
      _fill..color = const Color(0xFFFFFFFF),
    );

    // The demo finger.
    final a = .85 * f.finger;
    if (a > .001) {
      final centre = Offset(l.w * .68 - f.fingerX * _M.step, l.rulerTop + 30);
      canvas.saveLayer(
        Rect.fromCircle(center: centre, radius: 24),
        _layer..color = Color.fromRGBO(255, 255, 255, a),
      );
      canvas.drawCircle(centre, 22, _fill..color = const Color(0x59FFFFFF));
      canvas.drawCircle(centre, 21.25, _ring);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_IconEraPainter oldDelegate) => false;
}
