import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _TL = KaraokeLyricsHighlightTimeline;
typedef _L = KaraokeLyricsHighlightLayout;
typedef _Song = KaraokeLyricsHighlightSong;

/// What the screen shows at a moment.
class KaraokeLyricsHighlightShown {
  double scroll = 0;

  /// The line being sung and how far into its slot; while returning, blended towards [restLine].
  int line = 0, restLine = 0;
  double tau = 0, rest = 0;
  double playhead = _Song.chorusAt;

  /// Loop time for the drift and the waveform.
  double clock = 0;

  /// 1 normally, 0 while a finger is dragging the lyrics.
  double blurScale = 1;
}

/// Karaoke Lyrics Highlight: a "now playing" lyrics screen that sings its chorus word by word.
///
/// An invented song ("Paper Satellites" by Lumen Fair) on a drifting violet–magenta field. Big
/// left-aligned lines in Poppins Bold 32 pt fill the screen; the line being sung sits with its top
/// at 30 % of the height. A word fills left to right with white behind a glowing edge; the word being
/// sung lifts and grows; the held "Ohhh," waves. Loop 10 s: four 2.5 s line slots, then one chorus
/// further down, which is the first frame again.
///
/// Touch: dragging scrolls the lyrics freely (lines un-blur while the finger is down); tapping a line
/// jumps the song to it and the loop carries on from there. 2 s after a drag the list eases back to
/// the chorus's first line and the loop starts again. Reduce Motion: no loop, drift, lift or wave; the
/// first line shows fully sung; dragging still scrolls and a tap moves the focus to a line.
class KaraokeLyricsHighlight extends StatefulWidget {
  const KaraokeLyricsHighlight({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [KaraokeLyricsHighlightTimeline.loop]).
  final double? previewTime;

  @override
  State<KaraokeLyricsHighlight> createState() => KaraokeLyricsHighlightState();
}

class KaraokeLyricsHighlightState extends State<KaraokeLyricsHighlight>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  final shown = KaraokeLyricsHighlightShown();
  EdgeInsets insets = EdgeInsets.zero;
  Size _size = Size.zero;
  KaraokeLyricsHighlightLayout? _layout;
  double _layoutWidth = -1;

  /// The loop's t = 0, and the absolute line it starts on.
  double? _autoStart;
  int _origin = 0;

  /// A tap's glide: when, and the difference in lines between the list and the tapped line.
  (double, double)? _correction;

  /// The manual state: scroll offset in points, the line being sung and how far, the playhead.
  double _manualOffset = 0;
  (int, double, double) _frozen = (0, 0, _Song.chorusAt);
  (double, double, double)? _returning; // when, from, playhead
  double? _dragStartOffset;
  bool _moved = false;
  double? _pressedAt, _releasedAt, _resumeAt;
  int? _pointer;
  bool _started = false;
  Offset _downAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void didChangeDependencies() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!_started || reduced != reducedMotion) _start(reduced);
    _started = true;
    super.didChangeDependencies();
  }

  /// Swift's onAppear.
  void _start(bool reduced) {
    _frozen = (0, reduced ? _TL.slot : 0, _Song.chorusAt);
    _manualOffset = 0;
    _origin = 0;
    _correction = _returning = _resumeAt = null;
    _autoStart = widget.autoPlay && !reduced ? now : null;
  }

  void _fontsChanged() {
    _layout = null;
    _painter.fontsChanged();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(KaraokeLyricsHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _start(reducedMotion);
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  bool get _blurChanging {
    if (_pressedAt == null || !_moved) return false;
    return now - _pressedAt! < .25 ||
        (_releasedAt != null && now - _releasedAt! < .4);
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (_dragStartOffset != null) return true;
    if (reducedMotion) return false;
    return _autoStart != null ||
        _returning != null ||
        _resumeAt != null ||
        _blurChanging;
  }

  @override
  void onTick(double now, double dt) {
    final at = _resumeAt;
    if (at != null && now >= at) {
      _resumeAt = null;
      _resume();
    }
    _repaint.value++;
  }

  KaraokeLyricsHighlightLayout layout(double width) {
    if (_layout == null || width != _layoutWidth) {
      _layout = KaraokeLyricsHighlightLayout(width);
      _layoutWidth = width;
    }
    return _layout!;
  }

  // MARK: time

  /// Fills [shown] for this moment (Swift's `shown(at:)`).
  KaraokeLyricsHighlightShown show(KaraokeLyricsHighlightLayout layout) {
    final s = shown;
    final preview = widget.previewTime;
    if (preview != null) {
      final e = preview % _TL.loop;
      final (k, tau) = _TL.singing(e);
      s
        ..scroll = _TL.scroll(e)
        ..line = k
        ..restLine = k
        ..tau = tau
        ..rest = 0
        ..playhead = _TL.playhead(e)
        ..clock = e
        ..blurScale = 1;
      return s;
    }
    var blurScale = 1.0;
    if (_pressedAt != null && _moved) {
      blurScale = 1 - _TL.smoothstep(0, .25, now - _pressedAt!);
      if (_releasedAt != null)
        blurScale = math.max(
          blurScale,
          _TL.smoothstep(0, .4, now - _releasedAt!),
        );
    }
    s.blurScale = blurScale;
    final start = _autoStart;
    if (start != null && now >= start && !reducedMotion) {
      final t = now - start;
      final cycles = (t / _TL.loop).floorToDouble();
      final e = t - cycles * _TL.loop;
      final base = _origin + 4 * cycles.toInt();
      var scroll = base + _TL.scroll(e);
      final c = _correction;
      if (c != null) {
        final u = (now - c.$1) / .55;
        if (u < 1) scroll += c.$2 * (1 - _TL.easeOutBack(u));
      }
      final (k, tau) = _TL.singing(e);
      s
        ..scroll = scroll
        ..line = base + k
        ..restLine = base + k
        ..tau = tau
        ..rest = 0
        ..playhead = _TL.playhead(e)
        ..clock = e;
      return s;
    }
    final r = _returning;
    if (r != null) {
      final u = _TL.easeInOut((now - r.$1) / .6);
      s
        ..scroll = r.$2 + (_origin - r.$2) * u
        ..line = _frozen.$1
        ..tau = _frozen.$2
        ..restLine = _origin
        ..rest = u
        ..playhead = r.$3 + (_Song.chorusAt - r.$3) * u
        ..clock = 0;
      return s;
    }
    s
      ..scroll = layout.position(_manualOffset)
      ..line = _frozen.$1
      ..tau = _frozen.$2
      ..restLine = _frozen.$1
      ..rest = 0
      ..playhead = _frozen.$3
      ..clock = 0;
    return s;
  }

  /// How much word [w] of absolute line [i] is filled.
  static double fill(
    int i,
    KaraokeLyricsHighlightWord w,
    KaraokeLyricsHighlightShown s,
  ) {
    double base(int line, double tau) =>
        i < line ? 1 : (i > line ? 0 : _TL.fill(w, tau));
    final a = base(s.line, s.tau);
    if (s.rest <= 0) return a;
    return a + (base(s.restLine, 0) - a) * s.rest;
  }

  /// Freezes whatever plays into the manual state.
  void _takeOver(KaraokeLyricsHighlightLayout layout) {
    _resumeAt = null;
    final s = show(layout);
    _manualOffset = layout.offset(s.scroll);
    _frozen = (
      s.rest >= 1 ? s.restLine : s.line,
      s.rest >= 1 ? 0 : s.tau,
      s.playhead,
    );
    _autoStart = null;
    _returning = null;
    _correction = null;
  }

  void _scheduleResume() {
    _resumeAt = null;
    if (!widget.autoPlay || reducedMotion) return;
    _resumeAt = now + 2;
  }

  void _resume() {
    final layout = this.layout(_size.width);
    final s = layout.position(_manualOffset);
    // The nearest first line of the chorus.
    _origin = (s / 4).round() * 4;
    _returning = (now, s, _frozen.$3);
    _autoStart = now + .6;
    _correction = null;
  }

  // MARK: touch

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _takeOver(layout(_size.width));
    _dragStartOffset = _manualOffset;
    _moved = false;
    _pressedAt = _releasedAt = null;
    _changed();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _downAt;
    if (!_moved && d.distance > 6) {
      _moved = true;
      _pressedAt = now;
      HapticFeedback.lightImpact();
    }
    if (_moved) _manualOffset = _dragStartOffset! - d.dy;
    _changed();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _dragStartOffset = null;
    if (_moved) {
      _releasedAt = now;
      _scheduleResume();
    } else {
      tapAt(e.localPosition);
    }
    _changed();
  }

  /// Jumps the song to the line under [point]; the loop carries on from it.
  void tapAt(Offset point) {
    final layout = this.layout(_size.width);
    final s = layout.position(_manualOffset);
    final focus = _size.height * .3;
    final first = s.floor() - 4;
    int? hit;
    for (var i = first; i <= first + 12; i++) {
      final top = focus + layout.top(i) - layout.offset(s);
      if (point.dy >= top - _L.gap / 2 &&
          point.dy < top + layout.line(i).height + _L.gap / 2)
        hit = i;
    }
    if (hit == null) return _scheduleResume();
    final i = hit;
    HapticFeedback.mediumImpact();
    final k = ((i % 4) + 4) % 4;
    if (reducedMotion) {
      _manualOffset = layout.offset(i.toDouble());
      _frozen = (i, _TL.slot, _frozen.$3);
      return;
    }
    _origin = i - k;
    _autoStart = now - k * _TL.slot;
    _correction = (now, s - i);
    _pressedAt = null;
  }

  void _changed() {
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _Painter.ground,
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Semantics(
            container: true,
            label:
                '${_Song.title} by ${_Song.artist}. '
                '${_Song.chorus.map((l) => l.map((w) => w.text).join(' ')).join(', ')}',
            hint: 'Drag to scroll the lyrics, tap a line to jump to it',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final KaraokeLyricsHighlightState s;

  static const ground = Color.from(
    alpha: 1,
    red: .071,
    green: .024,
    blue: .165,
  );
  static const _white = Color(0xFFFFFFFF);

  final _fill = Paint();
  final _layer = Paint();
  final _mask = Paint()..blendMode = BlendMode.dstIn;
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  // Opaque white letters of the held word (alpha comes from the layers).
  final _letters = <String, TextPainter>{};

  static final _word = _L.style(_L.size, _white);

  @override
  void paint(Canvas canvas, Size size) {
    final layout = s.layout(size.width);
    final shown = s.show(layout);
    _background(canvas, size, shown.clock);
    _lyrics(canvas, size, layout, shown);
    _header(canvas, size, shown.clock);
    _scrubber(canvas, size, shown.playhead);
  }

  void _blob(Canvas canvas, Size size, Offset c, double r, Color color) {
    canvas.drawRect(
      Offset.zero & size,
      _fill
        ..color = _white
        ..shader = ui.Gradient.radial(c, r, [
          color,
          color.withValues(alpha: 0),
        ]),
    );
  }

  void _background(Canvas canvas, Size size, double clock) {
    final a = 2 * math.pi * clock / _TL.loop;
    final still = s.reducedMotion ? 0.0 : 1.0;
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, _fill..color = ground);
    _blob(
      canvas,
      size,
      Offset(
        w * (.25 + still * .08 * math.sin(a)),
        h * (.22 + still * .05 * math.cos(a)),
      ),
      w * .95,
      const Color.from(alpha: .75, red: .835, green: .227, blue: .616),
    );
    _blob(
      canvas,
      size,
      Offset(
        w * (.8 + still * .07 * math.cos(a)),
        h * (.7 + still * .06 * math.sin(a)),
      ),
      w * 1.0,
      const Color.from(alpha: .9, red: .353, green: .122, blue: .659),
    );
    _blob(
      canvas,
      size,
      Offset(w * (.92 - still * .05 * math.sin(a)), h * .12),
      w * .6,
      const Color.from(alpha: .35, red: 1, green: .478, blue: .349),
    );
    canvas.drawRect(
      Offset.zero & size,
      _fill
        ..color = _white
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
          rgb(0, .1),
          rgb(0, .45),
        ]),
    );
    _fill.shader = null;
  }

  TextPainter _letter(String ch) {
    return _letters[ch] ??= TextPainter(
      text: TextSpan(text: ch, style: _word),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
  }

  /// Drops the held word's letters when fonts change.
  void fontsChanged() {
    for (final p in _letters.values) {
      p.dispose();
    }
    _letters.clear();
  }

  void _drawWord(
    Canvas c,
    KaraokeLyricsHighlightPlaced pw,
    double baseline,
    double lift,
    double tau,
  ) {
    if (pw.word.held) {
      final text = pw.word.text;
      for (var li = 0; li < text.length; li++) {
        final wave = 2.5 * math.sin(2 * math.pi * 1.6 * tau - li * .7) * lift;
        paintBaseline(
          c,
          _letter(text[li]),
          pw.x + pw.letters[li],
          baseline - wave,
        );
      }
    } else {
      paintBaseline(c, textPainter(pw.word.text, _word), pw.x, baseline);
    }
  }

  void _layerAlpha(
    Canvas c,
    Rect bounds,
    double alpha, [
    ui.ImageFilter? filter,
  ]) {
    c.saveLayer(
      bounds,
      _layer
        ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0))
        ..imageFilter = filter,
    );
  }

  void _lyrics(
    Canvas canvas,
    Size size,
    KaraokeLyricsHighlightLayout layout,
    KaraokeLyricsHighlightShown sh,
  ) {
    final h = size.height;
    final focus = h * .3;
    final headerBottom = s.insets.top + 12 + 48;
    final scrubTop = h - math.max(s.insets.bottom, 20) - 44;
    final reduce = s.reducedMotion;
    final screen = Offset.zero & size;
    canvas.saveLayer(screen, Paint());
    final first = sh.scroll.floor() - 4;
    for (var i = first; i <= first + 12; i++) {
      final line = layout.line(i);
      final top = focus + layout.top(i) - layout.offset(sh.scroll);
      if (top > h + 20 || top + line.height < -20) continue;
      final d = i - sh.scroll;
      final blur = _TL.blur(d) * sh.blurScale;
      final sungA = _TL.sungAlpha(d), unsungA = _TL.unsungAlpha(d);
      final lineRect = Rect.fromLTWH(0, top - 30, size.width, line.height + 60);
      final blurred = blur > .1;
      if (blurred) {
        canvas.saveLayer(
          lineRect,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.decal,
            ),
        );
      }
      for (final pw in line.words) {
        final f = KaraokeLyricsHighlightState.fill(i, pw.word, sh);
        final lift = (reduce || sh.rest > 0 || i != sh.line)
            ? 0.0
            : _TL.lift(pw.word, sh.tau);
        // The caps' middle sits on the middle of the row.
        final baseline =
            top +
            pw.row * _L.rowHeight +
            _L.rowHeight / 2 +
            .35 * _L.size -
            2 * lift;
        final rect = Rect.fromLTWH(
          pw.x - 4,
          baseline - _L.size * 1.1,
          pw.width + 8,
          _L.size * 1.5,
        );
        canvas.save();
        // Grow 3 % about the word's centre.
        final grow = 1 + .03 * lift;
        if (grow != 1) {
          final cy = baseline - .35 * _L.size;
          canvas
            ..translate(rect.center.dx, cy)
            ..scale(grow)
            ..translate(-rect.center.dx, -cy);
        }
        if (f < 1) {
          _layerAlpha(canvas, rect, unsungA);
          _drawWord(canvas, pw, baseline, lift, sh.tau);
          canvas.restore();
        }
        if (f >= 1) {
          _layerAlpha(canvas, rect, sungA);
          _drawWord(canvas, pw, baseline, lift, sh.tau);
          canvas.restore();
        } else if (f > 0) {
          final edge = pw.x + f * pw.width;
          _layerAlpha(canvas, rect, sungA);
          _drawWord(canvas, pw, baseline, lift, sh.tau);
          canvas
            ..drawRect(
              rect,
              _mask
                ..shader = ui.Gradient.linear(
                  Offset(edge - 16, 0),
                  Offset(edge + 8, 0),
                  [_white, _white, const Color(0x00FFFFFF)],
                  [0, .5, 1],
                ),
            )
            ..restore();
          // The glowing leading edge.
          final glow = rect.inflate(10);
          _layerAlpha(
            canvas,
            glow.inflate(15),
            .9 * sungA,
            ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5, tileMode: TileMode.decal),
          );
          canvas.saveLayer(glow, Paint());
          _drawWord(canvas, pw, baseline, lift, sh.tau);
          canvas
            ..drawRect(
              glow,
              _mask
                ..shader = ui.Gradient.linear(
                  Offset(edge - 28, 0),
                  Offset(edge + 4, 0),
                  [const Color(0x00FFFFFF), _white, const Color(0x00FFFFFF)],
                  [0, .85, 1],
                ),
            )
            ..restore()
            ..restore();
        }
        canvas.restore();
      }
      if (blurred) canvas.restore();
    }
    // The lyrics fade out under the header and above the scrubber.
    canvas
      ..drawRect(
        screen,
        _mask
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, h),
            [const Color(0x00FFFFFF), _white, _white, const Color(0x00FFFFFF)],
            [
              (headerBottom / h).clamp(0.0, 1.0),
              ((headerBottom + 56) / h).clamp(0.0, 1.0),
              ((scrubTop - 64) / h).clamp(0.0, 1.0),
              ((scrubTop - 12) / h).clamp(0.0, 1.0),
            ],
          ),
      )
      ..restore();
  }

  void _header(Canvas canvas, Size size, double clock) {
    final top = s.insets.top + 12;
    final art = Rect.fromLTWH(24, top, 48, 48);
    final shape = RSuperellipse.fromRectAndRadius(
      art,
      const Radius.circular(12),
    );
    canvas
      ..save()
      ..clipRSuperellipse(shape)
      ..drawRect(
        art,
        _fill
          ..color = _white
          ..shader = ui.Gradient.linear(
            art.topLeft,
            art.bottomRight,
            const [
              Color.from(alpha: 1, red: 1, green: .478, blue: .349),
              Color.from(alpha: 1, red: .835, green: .227, blue: .616),
              Color.from(alpha: 1, red: .169, green: .063, blue: .333),
            ],
            [0, .5, 1],
          ),
      );
    _fill.shader = null;
    canvas
      ..drawCircle(art.center, 13 - .75, _ring..color = rgb(0xFFFFFF, .7))
      ..drawCircle(art.center + const Offset(9, -9), 3, _fill..color = _white)
      ..restore();

    final title = textPainter(_Song.title, _L.style(17, _white), maxLines: 1);
    final artist = textPainter(
      _Song.artist,
      typeStyle(14, rgb(0xFFFFFF, .6)),
      maxLines: 1,
    );
    final textTop = top + (48 - title.height - 2 - artist.height) / 2;
    title.paint(canvas, Offset(art.right + 12, textTop));
    artist.paint(canvas, Offset(art.right + 12, textTop + title.height + 2));

    // A small live waveform: five bars, each moving a whole number of times per loop.
    const cycles = [3.0, 5, 4, 6, 3];
    var x = size.width - 24 - (5 * 3 + 4 * 3);
    final cy = top + 24;
    _fill.color = rgb(0xFFFFFF, .85);
    for (var b = 0; b < 5; b++) {
      final h = s.reducedMotion
          ? 8.0
          : 6 +
                12 *
                    (.5 +
                        .5 *
                            math.sin(
                              2 * math.pi * cycles[b] * clock / _TL.loop +
                                  b * 1.3,
                            ));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, cy - h / 2, 3, h),
          const Radius.circular(1.5),
        ),
        _fill,
      );
      x += 6;
    }
  }

  static String _time(double seconds) {
    final t = seconds.toInt();
    return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
  }

  void _scrubber(Canvas canvas, Size size, double playhead) {
    final y = size.height - math.max(s.insets.bottom, 20) - 44;
    final w = size.width - 48;
    const x = 24.0;
    const len = _Song.length;
    final p = playhead / len;
    const a = _Song.chorusAt / len;
    const b = (_Song.chorusAt + _TL.loop - _TL.rewind) / len;
    RRect capsule(double left, double top, double width, double height) =>
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, width, height),
          Radius.circular(height / 2),
        );
    canvas
      ..drawRRect(capsule(x, y, w, 4), _fill..color = rgb(0xFFFFFF, .2))
      ..drawRRect(capsule(x, y, w * p, 4), _fill..color = rgb(0xFFFFFF, .9))
      // The chorus being looped, marked above the track.
      ..drawRRect(
        capsule(x + w * a, y - 6, w * (b - a), 2),
        _fill..color = rgb(0xFFFFFF, .45),
      )
      ..drawCircle(Offset(x + w * p, y + 2), 6, _fill..color = _white);
    final style = typeStyle(
      12,
      rgb(0xFFFFFF, .6),
      weight: FontWeight.w500,
      tabular: true,
    );
    final left = textPainter(_time(playhead), style);
    final right = textPainter('-${_time(len - playhead)}', style);
    left.paint(canvas, Offset(x, y + 14));
    right.paint(canvas, Offset(x + w - right.width, y + 14));
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
