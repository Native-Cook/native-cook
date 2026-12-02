import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GleamLineIntroMotion;
typedef _F = GleamLineIntroFont;

/// The opening of a journaling app: short lines of Newsreader on black, each word arriving with a
/// gleam (a blur clearing, a 7 pt rise, a white highlight sweeping along the line), then fading for
/// the next beat. Three thin segments at the top fill with the beats; a hint sits at the bottom
/// during the first two, a white "Begin writing" pill on the last. A tap skips to the next beat;
/// 2 s after the last tap the last beat comes back and the loop carries on from rest.
class GleamLineIntro extends StatefulWidget {
  const GleamLineIntro({
    super.key,
    this.beats = const [
      'Some days are loud.\nMost of them go *unwritten.*',
      'A thought on the train.\nA name you almost forgot.\nThe light at six o’clock.',
      'Keep them here,\n*one line a day.*',
    ],
    this.hint = 'Tap to continue',
    this.action = 'Begin writing',
    this.autoPlay = true,
    this.onAction,
    this.previewTime,
  });

  /// Three beats; `*…*` marks italic words.
  final List<String> beats;
  final String hint, action;
  final bool autoPlay;
  final VoidCallback? onAction;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<GleamLineIntro> createState() => GleamLineIntroState();
}

class GleamLineIntroState extends State<GleamLineIntro>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);

  /// The autoplay clock, 0 <= loopTime < loop.
  double loopTime = 0;

  /// A beat shown by hand, and when it was asked for.
  int? manualBeat;
  double _manualAt = 0;

  /// What was on screen when the last change was asked for, frozen at that loop time, and when.
  double? _outE;
  double _outAt = 0;

  /// 1: waiting for the quiet time after a tap; 2: the last beat is coming back.
  int _resume = 0;
  double _resumeAt = 0;

  _Layout? _layout;
  Size? _layoutSize;

  bool get _previewing => widget.previewTime != null;
  bool get _autoplays => widget.autoPlay && !reducedMotion;

  @override
  bool get moving {
    if (_previewing) return false;
    if (_resume != 0) return true;
    final beat = manualBeat;
    if (beat == null) return _autoplays;
    final b = _M.beats[beat];
    return now - _manualAt < _M.swap + b.hold - b.reveal + .05 ||
        now - _outAt < _M.swap;
  }

  /// The loop time that shows what is asked for.
  double get e {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    final beat = manualBeat;
    if (beat != null) {
      final b = _M.beats[beat];
      final t = b.reveal + math.max(0.0, now - _manualAt - _M.swap) - .001;
      return math.min(t, b.hold);
    }
    return _autoplays ? loopTime : 0;
  }

  /// The outgoing frame's weight, 0 once it has faded.
  double get outgoing {
    if (_previewing || _outE == null) return 0;
    return 1 - _M.smoothstep(0, _M.swap, now - _outAt);
  }

  /// The beat on screen, for semantics and tests.
  int get beat => _M.shown(e);

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _layout?.dispose();
    _layout = null;
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _layout?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(GleamLineIntro oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.beats != widget.beats) _fontsChanged();
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  _Layout layoutFor(Size size) {
    if (_layout == null || _layoutSize != size) {
      _layout?.dispose();
      _layout = _Layout(widget.beats, size);
      _layoutSize = size;
    }
    return _layout!;
  }

  @override
  void onTick(double now, double dt) {
    if (manualBeat == null && _autoplays) {
      loopTime = (loopTime + dt) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
    }
    if (_resume == 1 && now >= _resumeAt) {
      if (manualBeat != 2) {
        _show(2, _resumeAt);
        _resume = 2;
        _resumeAt += _M.comeBack;
      } else {
        _resume = 2;
      }
    }
    if (_resume == 2 && now >= _resumeAt) {
      _outE = null;
      manualBeat = null;
      loopTime = math.max(0.0, now - _resumeAt);
      _resume = 0;
    }
    _repaint.value++;
  }

  void _show(int beat, double at) {
    _outE = e;
    _outAt = at;
    manualBeat = beat;
    _manualAt = at;
  }

  /// A tap anywhere skips to the next beat; on the shown pill it is the pill's action.
  void tap(Offset position) {
    if (_previewing) return;
    final size = _layoutSize;
    if (size != null && _pillAlpha() > .9) {
      final insets = MediaQuery.paddingOf(context);
      if (_pillRect(size, insets).contains(position)) {
        widget.onAction?.call();
        return;
      }
    }
    HapticFeedback.lightImpact();
    _show(_M.next(e), now);
    if (_autoplays) {
      _resume = 1;
      _resumeAt = now + _M.quiet;
    } else {
      _resume = 0;
    }
    _repaint.value++;
    wake();
  }

  final _chromeNow = GleamLineIntroChrome(),
      _chromeWas = GleamLineIntroChrome();

  double _pillAlpha() {
    _M.chrome(_chromeNow, e);
    final k = outgoing;
    if (k <= 0) return _chromeNow.pill;
    _M.chrome(_chromeWas, _outE!);
    return _chromeNow.pill * (1 - k) + _chromeWas.pill * k;
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: const Color(0xFF000000),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => tap(d.localPosition),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ValueListenableBuilder(
                    valueListenable: _repaint,
                    builder: (context, _, child) => Semantics(
                      label: widget.beats[beat].replaceAll('*', ''),
                      hint: widget.hint,
                      child: child,
                    ),
                    child: CustomPaint(
                      painter: _Painter(this, insets, _repaint),
                      size: Size.infinite,
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: _pillRect(size, insets),
                  child: Semantics(
                    button: true,
                    label: widget.action,
                    onTap: widget.onAction,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

Rect _pillRect(Size size, EdgeInsets insets) => Rect.fromLTWH(
  32,
  size.height - math.max(insets.bottom, 20) - 16 - 56,
  size.width - 64,
  56,
);

class _Word {
  _Word(
    this.settled,
    this.mask,
    this.x,
    this.baseline,
    this.line,
    this.index,
    this.place,
  );
  final TextPainter settled, mask;
  final double x, baseline;
  final int line, index, place;
}

/// Every word of every beat: its painters, where its baseline starts, its line and its place.
class _Layout {
  _Layout(List<String> texts, Size size) {
    TextStyle style(bool italic, Color color) => TextStyle(
      fontFamily: italic ? _F.italic : _F.regular,
      fontSize: _M.fontSize,
      color: color,
    );
    TextPainter painter(String text, TextStyle s) => TextPainter(
      text: TextSpan(text: text, style: s),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();

    final probe = painter('Ag', style(false, rgb(0xFFFFFF)));
    final metrics = probe.computeLineMetrics().first;
    ascent = metrics.ascent;
    descent = metrics.descent;
    final bar = painter('|', style(false, rgb(0xFFFFFF)));
    final spaced = painter(' |', style(false, rgb(0xFFFFFF)));
    final space = spaced.width - bar.width;
    for (final p in [probe, bar, spaced]) {
      p.dispose();
    }

    const lineHeight = 1.3 * _M.fontSize;
    const left = 32.0;
    final maxWidth = size.width - 64;
    for (final text in texts) {
      // Words with their style; lines wrap greedily if a line is too long.
      final lines = <List<(String, bool, TextPainter)>>[];
      for (final raw in text.split('\n')) {
        var line = <(String, bool, TextPainter)>[];
        var width = 0.0, inItalic = false;
        for (var w in raw.split(' ').where((s) => s.isNotEmpty)) {
          if (w.startsWith('*')) {
            inItalic = true;
            w = w.substring(1);
          }
          final italic = inItalic;
          if (w.endsWith('*')) {
            inItalic = false;
            w = w.substring(0, w.length - 1);
          }
          final settled = painter(w, style(italic, rgb(_M.settled)));
          final a = settled.width;
          if (line.isNotEmpty && width + space + a > maxWidth) {
            lines.add(line);
            line = [];
            width = 0;
          }
          width += (line.isEmpty ? 0 : space) + a;
          line.add((w, italic, settled));
        }
        lines.add(line);
      }
      final top = size.height * .46 - lines.length * lineHeight / 2;
      final words = <_Word>[];
      var count = 0;
      for (var li = 0; li < lines.length; li++) {
        final baseline =
            top +
            li * lineHeight +
            (lineHeight - ascent - descent) / 2 +
            ascent;
        var x = left;
        for (var wi = 0; wi < lines[li].length; wi++) {
          final (w, italic, settled) = lines[li][wi];
          final mask = painter(w, style(italic, rgb(0xFFFFFF)));
          words.add(_Word(settled, mask, x, baseline, li, count, wi));
          count++;
          x += settled.width + space;
        }
      }
      beats.add(words);
    }
  }

  late final double ascent, descent;
  final beats = <List<_Word>>[];

  void dispose() {
    for (final words in beats) {
      for (final w in words) {
        w.settled.dispose();
        w.mask.dispose();
      }
    }
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.insets, Listenable repaint)
    : super(repaint: repaint);
  final GleamLineIntroState state;
  final EdgeInsets insets;

  static final _fill = Paint();
  static final _layer = Paint();
  static final _look = GleamLineIntroLook();
  static final _now = GleamLineIntroChrome(), _was = GleamLineIntroChrome();

  static double _q(double a) => (a.clamp(0.0, 1.0) * 50).round() / 50;

  @override
  void paint(Canvas canvas, Size size) {
    final layout = state.layoutFor(size);
    final e = state.e, k = state.outgoing;
    final reduced = state.reducedMotion;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x000000));
    if (k > 0) _words(canvas, layout, state._outE!, k, reduced);
    _words(canvas, layout, e, 1, reduced);

    _M.chrome(_now, e);
    if (k > 0) _M.chrome(_was, state._outE!);
    double blend(double a, double b) => k > 0 ? a * (1 - k) + b * k : a;

    // Progress segments.
    final segment = (size.width - 64 - 16) / 3;
    final y = insets.top + 14;
    for (var i = 0; i < 3; i++) {
      final x = 32 + i * (segment + 8);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, segment, 2),
          const Radius.circular(1),
        ),
        _fill..color = rgb(0xFFFFFF, .16),
      );
      final fill = segment * blend(_now.fills[i], _was.fills[i]);
      if (fill > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, fill, 2),
            Radius.circular(math.min(1, fill / 2)),
          ),
          _fill..color = rgb(0xFFFFFF, .85),
        );
      }
    }

    final hintAlpha = _q(blend(_now.hint, _was.hint));
    if (hintAlpha > 0) {
      final hint = textPainter(
        state.widget.hint,
        typeStyle(
          13,
          rgb(_M.hintInk, hintAlpha),
          weight: FontWeight.w500,
          kerning: .3,
        ),
      );
      hint.paint(
        canvas,
        Offset(
          (size.width - hint.width) / 2,
          size.height - math.max(insets.bottom, 20) - 16 - 28 - 9,
        ),
      );
    }

    final pill = _pillRect(size, insets);
    paintGroup(canvas, pill, blend(_now.pill, _was.pill), () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(pill, const Radius.circular(28)),
        _fill..color = rgb(0xFFFFFF),
      );
      final label = textPainter(
        state.widget.action,
        typeStyle(16, rgb(0x000000), weight: FontWeight.w600),
      );
      label.paint(
        canvas,
        pill.center - Offset(label.width / 2, label.height / 2),
      );
    });
  }

  void _words(
    Canvas canvas,
    _Layout layout,
    double e,
    double fade,
    bool reduced,
  ) {
    final look = _look;
    for (var bi = 0; bi < layout.beats.length && bi < 3; bi++) {
      for (final w in layout.beats[bi]) {
        _M.look(look, bi, w.line, w.index, w.place, e, reduced);
        final alpha = look.alpha * fade;
        if (alpha < .004) continue;
        final top = w.baseline + look.dy - layout.ascent;
        final at = Offset(w.x, top);
        final box = Rect.fromLTWH(
          w.x,
          top,
          w.settled.width,
          layout.ascent + layout.descent,
        );
        final g = look.gleam;
        if (g > .01) {
          // A white glow blooms behind the word.
          canvas.saveLayer(
            box.inflate(26),
            _layer
              ..imageFilter = ui.ImageFilter.blur(
                sigmaX: 8,
                sigmaY: 8,
                tileMode: TileMode.decal,
              )
              ..colorFilter = ColorFilter.mode(
                rgb(0xFFFFFF, .6 * g * alpha),
                BlendMode.srcIn,
              ),
          );
          w.mask.paint(canvas, at);
          canvas.restore();
        }
        final blur = look.blur;
        if (g <= .01 && blur <= .05 && alpha >= .999) {
          w.settled.paint(canvas, at);
          continue;
        }
        // The colour runs from warm grey to white with the gleam.
        final color = Color.lerp(rgb(_M.settled), rgb(0xFFFFFF), g)!;
        _layer
          ..imageFilter = blur > .05
              ? ui.ImageFilter.blur(
                  sigmaX: blur,
                  sigmaY: blur,
                  tileMode: TileMode.decal,
                )
              : null
          ..colorFilter = ColorFilter.mode(
            color.withValues(alpha: alpha),
            BlendMode.srcIn,
          );
        canvas.saveLayer(box.inflate(blur * 3 + 2), _layer);
        w.mask.paint(canvas, at);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.state != state || old.insets != insets;
}
