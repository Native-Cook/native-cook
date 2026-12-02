import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/rendering.dart' show SemanticsService;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = NeonContourMoodMotion;
typedef _T = NeonContourMoodTheme;

/// A market-mood picker on a dark sheet: a neon contour (seven glowing rings around a dark core, drawn by a
/// fragment shader) morphs between seven moods from PANIC to MANIA, the mood's word strikes in letter by letter
/// over it, a tag capsule names it, and a seven-stop slider with a glowing thumb chooses it.
///
/// [autoPlay] runs an 8 s film: the thumb glides from FEAR to CALM, holds, sweeps to MANIA with a ripple, and
/// eases back to FEAR. A drag on the slider or across the contour moves the mood (the rings trail and lean
/// towards the finger), a tap on the contour pulses it, Next settles on the nearest mood, the close button
/// returns to FEAR; 2 s after the last touch it eases back to FEAR and the film restarts. Reduce Motion: no
/// film, moods change at once with a short fade. The source's strike sound is not ported (no audio here); its
/// haptics are.
class NeonContourMood extends StatefulWidget {
  const NeonContourMood({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = NeonContourMoodMotion.loop;

  @override
  State<NeonContourMood> createState() => NeonContourMoodState();
}

/// Fonts bundled with the block (family = block + file stem).
abstract final class _Font {
  static const regular = 'NeonContourMoodInterRegular';
  static const medium = 'NeonContourMoodInterMedium';
  static const semiBold = 'NeonContourMoodInterSemiBold';
  static const word = 'NeonContourMoodNunitoExtraBold';
}

const _features = [
  ui.FontFeature.disable('kern'),
  ui.FontFeature.disable('liga'),
  ui.FontFeature.disable('calt'),
];

TextStyle _style(
  String family,
  double size,
  Color color, [
  double tracking = 0,
]) => TextStyle(
  fontFamily: family,
  fontFamilyFallback: const ['CupertinoSystemText'],
  fontSize: size,
  color: color,
  letterSpacing: tracking,
  fontFeatures: _features,
);

/// ncm-theme.makeLayout: every rect of the sheet from the screen size, the safe area and the text size.
class NeonContourMoodLayout implements NeonContourMoodGeometry {
  NeonContourMoodLayout(
    double width,
    double viewHeight,
    double top,
    double bottom,
    double fontScale,
  ) : width = width,
      scale = width / 402,
      fontScale = math.max(1, fontScale) {
    final s = scale, fs = this.fontScale, expanded = fs > 1.2;
    final extra = expanded ? (fs - 1) * 380 * s : 0.0;
    height = expanded
        ? math.max(viewHeight, 735 * s + top + bottom + extra)
        : viewHeight;
    final bottomShift = height - 874 * s - (bottom - 34 * s);
    final title = top + 49 * s + (fs > 1.6 ? 48 * s : 0);
    final bh = 60 * s * math.max(1, fs * 0.7);
    final by = 768 * s + bottomShift - (bh - 60 * s);
    questionLines = split(
      "What's your market mood?",
      fs > 1.6 ? 4 : (fs > 1.2 ? 3 : 2),
    );
    endpointStacked = fs > 2.4;
    endpointLines = [
      split('EXTREME FEAR', fs > 1.2 && !endpointStacked ? 2 : 1),
      split('EXTREME GREED', fs > 1.2 && !endpointStacked ? 2 : 1),
    ];
    final ey =
        by -
        35 * s -
        (endpointStacked ? 1 : endpointLines[0].length - 1) * 17 * s * fs;
    final sy = expanded ? ey - 32 * s - 60 * s : 650 * s + bottomShift;
    final qy = expanded
        ? sy - 38 * s - (questionLines.length - 1) * 34 * s * fs
        : 584 * s + bottomShift;
    final ty = expanded ? qy - 28 * s * fs - 36 * s : 536 * s + bottomShift;
    final hs = math.max(0.25, math.min(s, (ty - title + 28 * s) / 431));
    sheetY = top - 6 * s;
    titleY = title;
    titleLines = split('Market Feelings', fs > 1.6 ? 2 : 1);
    heroScale = hs;
    heroY = ty - 208 * hs;
    tagY = ty;
    questionY = qy;
    sliderY = sy;
    endpointY = expanded ? ey : 733 * s + bottomShift;
    buttonY = by;
    buttonHeight = bh;
    closeY = top + 20 * s;
  }

  @override
  final double width, scale;
  final double fontScale;
  late final double height,
      sheetY,
      titleY,
      heroScale,
      tagY,
      questionY,
      sliderY,
      endpointY,
      buttonY;
  late final double buttonHeight, closeY;
  @override
  late final double heroY;
  late final List<String> titleLines, questionLines;
  late final List<List<String>> endpointLines;
  late final bool endpointStacked;

  double get heroTop => titleY + 14 * scale;
  double get heroBottom => tagY - 18 * scale;
  @override
  double get firstX => 70 * scale;
  @override
  double get lastX => 340 * scale;
  double get sliderX => 37 * scale;
  double get sliderWidth => 336 * scale;
  double get sliderHeight => 60 * scale;
  double get closeX => 341 * scale;

  Rect get heroRect =>
      Rect.fromLTRB(0, heroTop, width, math.max(heroTop, heroBottom));
  Rect get sliderRect =>
      Rect.fromLTWH(sliderX, sliderY - 4, sliderWidth, sliderHeight + 8);
  Rect get closeRect {
    final side = math.max(48.0, 48 * scale);
    return Rect.fromLTWH(closeX - 2 * scale, closeY - 2 * scale, side, side);
  }

  Rect get nextRect => Rect.fromLTWH(
    32 * scale,
    buttonY,
    342 * scale,
    math.max(48, buttonHeight),
  );

  /// Splits words into [lines] runs with the shortest longest run (ties: longer runs first).
  static List<String> split(String text, int lines) {
    final words = text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final count = math.max(1, math.min(lines, words.length));
    if (count <= 1) return [words.join(' ')];
    var best = <String>[], bestMax = 1 << 30, bestLengths = <int>[];
    void walk(int start, int left, List<String> acc) {
      if (left == 1) {
        final runs = [...acc, words.sublist(start).join(' ')];
        final lengths = [for (final r in runs) r.length];
        final longest = lengths.reduce(math.max);
        var longerFirst = false;
        for (var i = 0; i < math.min(lengths.length, bestLengths.length); i++) {
          if (lengths[i] != bestLengths[i]) {
            longerFirst = lengths[i] > bestLengths[i];
            break;
          }
        }
        if (longest < bestMax || (longest == bestMax && longerFirst)) {
          best = runs;
          bestMax = longest;
          bestLengths = lengths;
        }
        return;
      }
      for (var end = start + 1; end <= words.length - left + 1; end++) {
        walk(end, left - 1, [...acc, words.sublist(start, end).join(' ')]);
      }
    }

    walk(0, count, const []);
    return best;
  }
}

/// One line of text: its style and its run width (advances plus tracking between glyphs, no kerning).
class _Line {
  _Line(this.text, this.style)
    : width = textPainter(text, style).width - (style.letterSpacing ?? 0);
  final String text;
  final TextStyle style;
  final double width;
}

/// One letter of a mood word baked as a white mask: its box relative to the pen at the baseline (54 pt).
class _Glyph {
  _Glyph(this.image, this.box);
  final ui.Image image;
  final Rect box;
}

class _Word {
  _Word(this.glyphs, this.positions, this.width);
  final List<_Glyph> glyphs;
  final List<double> positions;
  final double width;
}

/// Measured text of one layout (NeonContourMoodArt) and the baked mood words (NeonContourMoodResources.words).
class _Art {
  _Art(NeonContourMoodLayout l) {
    final s = l.scale, fs = l.fontScale;
    const white = Color(0xFFFFFFFF), ink = Color(0xFFFBF9FC);
    title = [
      for (final t in l.titleLines)
        _Line(t, _style(_Font.medium, 18 * s * fs, ink)),
    ];
    question = [
      for (final t in l.questionLines)
        _Line(t, _style(_Font.semiBold, 28 * s * fs, white)),
    ];
    endpoints = [
      for (final side in l.endpointLines)
        [
          for (final t in side)
            _Line(t, _style(_Font.regular, 12 * s * fs, white)),
        ],
    ];
    tags = [
      for (final m in _T.moods)
        _Line(m.tag, _style(_Font.medium, 13 * s * fs, ink, 1.25 * s)),
    ];
    button = _Line(
      'Next',
      _style(_Font.semiBold, 18 * s * fs, const Color(0xFF160D19)),
    );
    widths = [for (final t in tags) t.width + 18 * s];
    lengths = [for (final m in _T.moods) m.word.length];
    words = [for (final m in _T.moods) _bake(m.word)];
  }

  late final List<_Line> title, question, tags;
  late final List<List<_Line>> endpoints;
  late final _Line button;
  late final List<double> widths;
  late final List<int> lengths;
  late final List<_Word> words;

  static _Word _bake(String word) {
    const size = 54.0, tracking = 1.4, pad = 6.0, k = 3.0;
    final style = _style(_Font.word, size, const Color(0xFFFFFFFF));
    final glyphs = <_Glyph>[], positions = <double>[];
    var x = 0.0;
    for (var i = 0; i < word.length; i++) {
      final painter = TextPainter(
        text: TextSpan(text: word[i], style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      final ascent = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      final box = Rect.fromLTWH(
        -pad,
        -ascent - pad,
        painter.width + 2 * pad,
        painter.height + 2 * pad,
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(k);
      painter.paint(canvas, const Offset(pad, pad));
      final picture = recorder.endRecording();
      glyphs.add(
        _Glyph(
          picture.toImageSync((box.width * k).ceil(), (box.height * k).ceil()),
          box,
        ),
      );
      picture.dispose();
      positions.add(x);
      x += painter.width + (i < word.length - 1 ? tracking : 0);
      painter.dispose();
    }
    return _Word(glyphs, positions, x);
  }

  void dispose() {
    for (final w in words) {
      for (final g in w.glyphs) {
        g.image.dispose();
      }
    }
  }
}

/// The two fragment programs, loaded once (tests await [load] in `runAsync`).
abstract final class NeonContourMoodShaders {
  static ui.FragmentProgram? field, thumb;
  static Future<void>? _loading;
  static bool get ready => field != null && thumb != null;

  static Future<void> load() => _loading ??= () async {
    field = await ui.FragmentProgram.fromAsset(
      'lib/blocks/pickers/neon_contour_mood/field.frag',
    );
    thumb = await ui.FragmentProgram.fromAsset(
      'lib/blocks/pickers/neon_contour_mood/thumb.frag',
    );
  }();
}

class NeonContourMoodState extends State<NeonContourMood>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = NeonContourMoodDriver();
  final frame = NeonContourMoodFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _NeonPainter(this, _repaint);
  NeonContourMoodLayout? layout;
  _Art? _art;
  (double, double, double, double, double)? _layoutKey;
  int _shownIndex = 1;
  double _activeUntil = 0;

  int? _pointer;
  int _target = 0;
  Offset _down = Offset.zero;
  Duration _downTime = Duration.zero;
  double _travel = 0;
  VelocityTracker? _tracker;

  /// The mood the label shows (0 PANIC ... 6 MANIA).
  int get shownIndex => frame.lab[1].toInt();

  @override
  void initState() {
    super.initState();
    if (!NeonContourMoodShaders.ready) {
      NeonContourMoodShaders.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _art?.dispose();
    _art = null;
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(NeonContourMood old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) driver.reset();
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => driver.reset();

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (layout == null) return true;
    if (!reducedMotion)
      return widget.autoPlay || driver.live(now) || now < _activeUntil;
    return driver.live(now) ||
        now - driver.fadeAt < 0.15 ||
        widget.autoPlay && !driver.returning;
  }

  @override
  void onTick(double now, double dt) => _present();

  void _present() {
    final l = layout, art = _art;
    if (l == null || art == null) return;
    driver.frame(
      now,
      frame,
      auto: widget.autoPlay,
      reduced: reducedMotion,
      pin: widget.previewTime,
      widths: art.widths,
      lengths: art.lengths,
      scale: l.scale,
    );
    _repaint.value++;
    if (shownIndex != _shownIndex) {
      _shownIndex = shownIndex;
      if (mounted && widget.previewTime == null) setState(() {});
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _art?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  // MARK: touch

  int _hit(Offset p) {
    final l = layout!;
    if (l.nextRect.contains(p)) return 3;
    if (l.closeRect.contains(p)) return 4;
    if (l.sliderRect.contains(p)) return 2;
    if (l.heroRect.contains(p)) return 1;
    return 0;
  }

  void _touched() {
    _activeUntil = now + 3;
    wake();
    _present();
  }

  void _onDown(PointerDownEvent e) {
    if (_pointer != null || layout == null || widget.previewTime != null)
      return;
    final target = _hit(e.localPosition);
    if (target == 0) return;
    _pointer = e.pointer;
    _target = target;
    _down = e.localPosition;
    _downTime = e.timeStamp;
    _travel = 0;
    if (target <= 2) {
      _tracker = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.localPosition);
      driver.begin(now, reduced: reducedMotion, hero: target == 1);
      driver.move(
        0,
        0,
        _down.dx,
        _down.dy,
        l: layout!,
        hero: target == 1,
        reduced: reducedMotion,
        now: now,
      );
    } else {
      driver.buttonDown(target == 4, now, reduced: reducedMotion);
    }
    _touched();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _down;
    _travel = math.max(_travel, d.distance);
    if (_target <= 2) {
      _tracker?.addPosition(e.timeStamp, e.localPosition);
      final p = e.localPosition;
      driver.move(
        d.dx,
        d.dy,
        p.dx,
        p.dy,
        l: layout!,
        hero: _target == 1,
        reduced: reducedMotion,
        now: now,
      );
      _touched();
    }
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final l = layout!, p = e.localPosition, d = p - _down;
    if (_target <= 2) {
      _tracker?.addPosition(e.timeStamp, p);
      final v = _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
      driver.end(
        d.dx,
        p.dx,
        v,
        l: l,
        hero: _target == 1,
        reduced: reducedMotion,
        now: now,
      );
    } else {
      final rect = _target == 4 ? l.closeRect : l.nextRect;
      final success =
          rect.contains(p) &&
          math.max(_travel, d.distance) <= 10 &&
          (e.timeStamp - _downTime).inMicroseconds <= 500000;
      _press(_target == 4, success);
    }
    _touched();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_target <= 2) {
      driver.finalize(now);
    } else {
      driver.buttonUp(
        _target == 4,
        success: false,
        now: now,
        reduced: reducedMotion,
      );
    }
    _touched();
  }

  void _press(bool close, bool success) {
    final word = driver.buttonUp(
      close,
      success: success,
      now: now,
      reduced: reducedMotion,
    );
    if (word != null && mounted) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        '$word selected',
        TextDirection.ltr,
      );
    }
  }

  void _step(double delta) {
    driver.select(
      _M.clamp(frame.lab[1] + delta, 0, 6),
      now,
      reduced: reducedMotion,
    );
    _touched();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final fontScale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, box) {
        final key = (
          box.maxWidth,
          box.maxHeight,
          padding.top,
          padding.bottom,
          fontScale,
        );
        if (layout == null || key != _layoutKey) {
          _layoutKey = key;
          layout = NeonContourMoodLayout(
            box.maxWidth,
            box.maxHeight,
            padding.top,
            padding.bottom,
            fontScale,
          );
          _art?.dispose();
          _art = null;
        }
        if (_art == null) {
          _art = _Art(layout!);
          _present();
          WidgetsBinding.instance.addPostFrameCallback((_) => wake());
        } else if (widget.previewTime != null) {
          _present();
        }
        final l = layout!;
        final stage = SizedBox(
          width: l.width,
          height: l.height,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  onPointerDown: _onDown,
                  onPointerMove: _onMove,
                  onPointerUp: _onUp,
                  onPointerCancel: _onCancel,
                  child: CustomPaint(
                    painter: _painter,
                    size: Size(l.width, l.height),
                  ),
                ),
              ),
              ..._semantics(l),
            ],
          ),
        );
        final body = l.height > box.maxHeight + 1
            ? SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: stage,
              )
            : stage;
        return ColoredBox(color: const Color(0xFF110713), child: body);
      },
    );
  }

  List<Widget> _semantics(NeonContourMoodLayout l) {
    final i = _shownIndex;
    String value(int k) => '${_T.moods[k].word.toLowerCase()}, ${k + 1} of 7';
    return [
      Positioned(
        left: 48 * l.scale,
        top: l.titleY - 24 * l.scale,
        width: l.width - 108 * l.scale,
        height: 28 * l.scale,
        child: Semantics(
          container: true,
          header: true,
          label: 'Market Feelings',
          child: const SizedBox.expand(),
        ),
      ),
      Positioned.fromRect(
        rect: l.sliderRect,
        child: Semantics(
          container: true,
          slider: true,
          label: "What's your market mood?",
          value: value(i),
          hint: 'Swipe up or down to choose a mood',
          increasedValue: i < 6 ? value(i + 1) : null,
          decreasedValue: i > 0 ? value(i - 1) : null,
          onIncrease: i < 6 ? () => _step(1) : null,
          onDecrease: i > 0 ? () => _step(-1) : null,
          child: const SizedBox.expand(),
        ),
      ),
      Positioned.fromRect(
        rect: l.closeRect,
        child: Semantics(
          container: true,
          button: true,
          label: 'Close market feelings',
          onTap: () => _semanticPress(true),
          child: const SizedBox.expand(),
        ),
      ),
      Positioned.fromRect(
        rect: l.nextRect,
        child: Semantics(
          container: true,
          button: true,
          label: 'Next',
          hint: 'Use the selected market mood',
          onTap: () => _semanticPress(false),
          child: const SizedBox.expand(),
        ),
      ),
    ];
  }

  void _semanticPress(bool close) {
    _press(close, true);
    _touched();
  }
}

/// NeonContourMoodFrame: the field shader under the sheet's mask, chrome, labels, slider, thumb and button.
class _NeonPainter extends CustomPainter {
  _NeonPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final NeonContourMoodState state;

  final _rgb = Float64List(3),
      _hue = Float64List(3),
      _inkRgb = Float64List(3)
        ..[0] = 0xFB / 255
        ..[1] = 0xF9 / 255
        ..[2] = 0xFC / 255;
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _glyph = Paint()..filterQuality = FilterQuality.low;
  final _shaderPaint = Paint();
  ui.FragmentShader? _field, _thumb;
  final _blurs = <int, ui.ImageFilter>{};
  final _moodFilters = [
    for (final m in _T.moods)
      ui.ColorFilter.mode(rgb(m.ramp[0]), BlendMode.srcIn),
  ];

  static const _ink = 0xFBF9FC;

  Color _color(Float64List c, [double alpha = 1]) => Color.from(
    alpha: alpha.clamp(0.0, 1.0),
    red: c[0],
    green: c[1],
    blue: c[2],
  );

  void _blend(int a, Float64List b, double t, Float64List out) {
    for (var c = 0; c < 3; c++) {
      final x = _T.channel(a, c);
      out[c] = x + (b[c] - x) * t;
    }
  }

  ui.ImageFilter _blur(double sigma) {
    final key = (sigma * 20).round();
    return _blurs[key] ??= ui.ImageFilter.blur(
      sigmaX: key / 20,
      sigmaY: key / 20,
      tileMode: TileMode.decal,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout, art = state._art;
    if (l == null || art == null) return;
    final f = state.frame, look = f.look, s = l.scale;
    final full = Rect.fromLTWH(0, 0, l.width, l.height);
    canvas.drawRect(full, _fill..color = rgb(0x110713));
    final hue = _hue;
    _T.ramp(look.mood, 0, hue, 0);

    // The field, masked by the sheet.
    if (NeonContourMoodShaders.ready) {
      final shader = _field ??= NeonContourMoodShaders.field!.fragmentShader();
      _setField(shader, l, f);
      canvas
        ..save()
        ..clipRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, l.sheetY, l.width, l.height),
            Radius.circular(54 * s),
          ),
        );
      _shaderPaint
        ..shader = shader
        ..color = Color.fromRGBO(255, 255, 255, f.fade.clamp(0.0, 1.0));
      canvas
        ..drawRect(full, _shaderPaint)
        ..restore();
    }

    _drawChrome(canvas, l, art, f, hue);
    paintGroup(canvas, full, f.fade, () => _drawLabels(canvas, l, art, f));

    final thumbX =
        l.firstX +
        _M.clamp(look.mood, 0, 6) / 6 * (l.lastX - l.firstX) +
        f.edge;
    final thumbY = l.sliderY + l.sliderHeight / 2;
    final radius = 25 * s * (1 + 0.12 * math.max(look.press, f.press));
    _drawControls(canvas, l, art, f, hue, thumbX, thumbY, radius);

    if (NeonContourMoodShaders.ready) {
      final shader = _thumb ??= NeonContourMoodShaders.thumb!.fragmentShader();
      shader
        ..setFloat(0, thumbX)
        ..setFloat(1, thumbY)
        ..setFloat(2, radius)
        ..setFloat(3, f.press)
        ..setFloat(4, hue[0])
        ..setFloat(5, hue[1])
        ..setFloat(6, hue[2])
        ..setFloat(7, 0)
        ..setFloat(8, _T.channel(0x110713, 0))
        ..setFloat(9, _T.channel(0x110713, 1))
        ..setFloat(10, _T.channel(0x110713, 2))
        ..setFloat(11, 0);
      final rect = Rect.fromCircle(
        center: Offset(thumbX, thumbY),
        radius: radius,
      );
      canvas
        ..save()
        ..clipPath(Path()..addOval(rect));
      _shaderPaint
        ..shader = shader
        ..color = const Color(0xFFFFFFFF);
      canvas
        ..drawRect(rect, _shaderPaint)
        ..restore();
    }

    _drawEndpointsAndButton(canvas, l, art, f);
  }

  void _setField(
    ui.FragmentShader shader,
    NeonContourMoodLayout l,
    NeonContourMoodFrame f,
  ) {
    final look = f.look, s = l.scale;
    final m = _M.clamp(look.echoes[0], 0, 6),
        a = m.floor(),
        b = math.min(6, a + 1),
        fr = m - a;
    final w = fr * fr * (3 - 2 * fr);
    final warm = _M.mix(_T.moods[a].shape[7], _T.moods[b].shape[7], w);
    final head = <double>[
      l.width / 2, l.heroY, l.heroScale, l.tagY + 120 * s, //
      140 * s,
      look.wake,
      look.breath,
      look.radiate * math.max(0, look.time - 3.85) * 26,
      warm, f.pulse, 26 + f.squeeze, 7.0,
      f.leanX, f.leanY, 0.0, 0.0,
    ];
    for (var i = 0; i < 16; i++) {
      shader.setFloat(i, head[i]);
    }
    for (var k = 0; k < 7; k++) {
      final e = _M.clamp(look.echoes[k], 0, 6),
          i = e.floor(),
          j = math.min(6, i + 1),
          fm = e - i;
      final mix = fm * fm * (3 - 2 * fm);
      final si = _T.moods[i].shape, sj = _T.moods[j].shape;
      for (var c = 0; c < 4; c++) {
        shader.setFloat(16 + k * 4 + c, _M.mix(si[c], sj[c], mix));
      }
      for (var c = 0; c < 3; c++) {
        shader.setFloat(44 + k * 4 + c, _M.mix(si[4 + c], sj[4 + c], mix));
      }
      shader.setFloat(44 + k * 4 + 3, 0);
      _T.ramp(e, _T.stops[k], _rgb, 0, linear: true);
      for (var c = 0; c < 3; c++) {
        shader.setFloat(72 + k * 4 + c, _rgb[c]);
      }
      shader.setFloat(72 + k * 4 + 3, 0);
      _T.ramp(e, math.min(_T.stops[k], 2), _rgb, 0, linear: true);
      for (var c = 0; c < 3; c++) {
        shader.setFloat(100 + k * 4 + c, _rgb[c]);
      }
      shader.setFloat(100 + k * 4 + 3, 0);
    }
    _T.ramp(look.echoes[0], 0, _rgb, 0, linear: true);
    for (var c = 0; c < 3; c++) {
      shader
        ..setFloat(128 + c, _rgb[c])
        ..setFloat(132 + c, _T.channel(0x110713, c))
        ..setFloat(136 + c, _T.channel(0x1C0104, c));
    }
    shader
      ..setFloat(131, 0)
      ..setFloat(135, 0)
      ..setFloat(139, 0);
  }

  void _center(Canvas canvas, _Line line, double width, double baseline) {
    paintBaseline(
      canvas,
      textPainter(line.text, line.style),
      (width - line.width) / 2,
      baseline,
    );
  }

  /// White text tinted to [color] through a modulate layer (the colour changes every frame; the text does not).
  void _tinted(Canvas canvas, Rect bounds, Color color, void Function() draw) {
    canvas.saveLayer(
      bounds,
      Paint()..colorFilter = ui.ColorFilter.mode(color, BlendMode.modulate),
    );
    draw();
    canvas.restore();
  }

  void _drawChrome(
    Canvas canvas,
    NeonContourMoodLayout l,
    _Art art,
    NeonContourMoodFrame f,
    Float64List hue,
  ) {
    final s = l.scale, fs = l.fontScale;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH((l.width - 36 * s) / 2, l.sheetY + 16 * s, 36 * s, 4 * s),
        Radius.circular(2 * s),
      ),
      _fill..color = rgb(0x2A1A32),
    );
    for (var i = 0; i < art.title.length; i++) {
      _center(canvas, art.title[i], l.width, l.titleY + i * 24 * s * fs);
    }
    final alpha = 1 - f.closePress * 0.4;
    _blend(0x8E6F93, hue, 0.3, _rgb);
    canvas.drawCircle(
      Offset(l.closeX + 22 * s, l.closeY + 22 * s),
      22 * s,
      _stroke
        ..color = _color(_rgb, alpha)
        ..strokeWidth = 0.65 * s,
    );
    _stroke
      ..color = rgb(0xD2C7DF, alpha)
      ..strokeWidth = 1.5 * s;
    canvas
      ..drawLine(
        Offset(l.closeX + 14 * s, l.closeY + 14 * s),
        Offset(l.closeX + 30 * s, l.closeY + 30 * s),
        _stroke,
      )
      ..drawLine(
        Offset(l.closeX + 30 * s, l.closeY + 14 * s),
        Offset(l.closeX + 14 * s, l.closeY + 30 * s),
        _stroke,
      );
  }

  void _drawLabels(
    Canvas canvas,
    NeonContourMoodLayout l,
    _Art art,
    NeonContourMoodFrame f,
  ) {
    final s = l.scale, fs = l.fontScale, lab = f.lab, hs = l.heroScale;
    for (var index = 0; index < _T.moods.length; index++) {
      final word = art.words[index];
      var any = false;
      for (var j = 0; j < word.glyphs.length && !any; j++) {
        any =
            _M.letter(lab, index, j, 0) > 0.00001 ||
            _M.letter(lab, index, j, 1) > 0.00001;
      }
      if (!any) continue;
      final baseline = l.heroY + 19 * hs,
          cy = baseline - 54 * hs * 0.36,
          zoom = _M.word(lab, index);
      canvas
        ..save()
        ..translate(l.width / 2, cy)
        ..scale(zoom)
        ..translate(-l.width / 2, -cy)
        ..translate(l.width / 2 - word.width * hs / 2, baseline)
        ..scale(hs);
      _glyph.colorFilter = _moodFilters[index];
      for (var j = 0; j < word.glyphs.length; j++) {
        final level = _M.letter(lab, index, j, 0),
            bloom = _M.letter(lab, index, j, 1);
        final g = word.glyphs[j];
        final dst = g.box.shift(Offset(word.positions[j], 0));
        final src = Rect.fromLTWH(
          0,
          0,
          g.image.width.toDouble(),
          g.image.height.toDouble(),
        );
        if (bloom > 0.00001) {
          _glyph
            ..color = Color.fromRGBO(255, 255, 255, bloom.clamp(0.0, 1.0))
            ..imageFilter = _blur(_M.letter(lab, index, j, 2));
          canvas.drawImageRect(g.image, src, dst, _glyph);
        }
        if (level > 0.00001) {
          _glyph
            ..color = Color.fromRGBO(255, 255, 255, level.clamp(0.0, 1.0))
            ..imageFilter = _blur(2.4);
          canvas.drawImageRect(g.image, src, dst, _glyph);
          _glyph.imageFilter = null;
          canvas.drawImageRect(g.image, src, dst, _glyph);
        }
      }
      _glyph.imageFilter = null;
      canvas.restore();
    }
    final capsuleWidth = lab[3], capsuleH = 22 * s * fs;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          (l.width - capsuleWidth) / 2,
          l.tagY - capsuleH / 2,
          capsuleWidth,
          capsuleH,
        ),
        Radius.circular(11 * s * fs),
      ),
      _stroke
        ..color = rgb(_ink, _M.clamp(capsuleWidth / (18 * s)))
        ..strokeWidth = s * fs,
    );
    for (var i = 0; i < _T.moods.length; i++) {
      final alpha = _M.tag(lab, i, 0);
      if (alpha <= 0.00001) continue;
      final dy = _M.tag(lab, i, 1) * s * fs, zoom = _M.tag(lab, i, 2);
      final line = art.tags[i];
      final bounds = Rect.fromCenter(
        center: Offset(l.width / 2, l.tagY),
        width: line.width + 20,
        height: 30 * s * fs,
      );
      canvas
        ..save()
        ..translate(l.width / 2, l.tagY + dy)
        ..scale(zoom)
        ..translate(-l.width / 2, -l.tagY);
      paintGroup(
        canvas,
        bounds,
        alpha,
        () => _center(canvas, line, l.width, l.tagY + 4.5 * s * fs),
      );
      canvas.restore();
    }
  }

  void _drawControls(
    Canvas canvas,
    NeonContourMoodLayout l,
    _Art art,
    NeonContourMoodFrame f,
    Float64List hue,
    double thumbX,
    double thumbY,
    double radius,
  ) {
    final s = l.scale, fs = l.fontScale;
    _blend(_ink, hue, 0.1, _rgb);
    final qTop = l.questionY - 34 * s * fs;
    _tinted(
      canvas,
      Rect.fromLTWH(0, qTop, l.width, 34 * s * fs * (art.question.length + 1)),
      _color(_rgb),
      () {
        for (var i = 0; i < art.question.length; i++) {
          _center(
            canvas,
            art.question[i],
            l.width,
            l.questionY + i * 34 * s * fs,
          );
        }
      },
    );
    final trackRect = Rect.fromLTWH(
      l.sliderX,
      l.sliderY,
      l.sliderWidth,
      l.sliderHeight,
    );
    final track = RRect.fromRectAndRadius(trackRect, Radius.circular(30 * s));
    canvas
      ..drawRRect(track, _fill..color = rgb(0x211525))
      ..save()
      ..clipRRect(track);
    final hueColor = _color(hue);
    if (thumbX - l.sliderX > 0.01) {
      _fill
        ..color = const Color(0x80FFFFFF)
        ..shader = ui.Gradient.linear(
          Offset(l.sliderX, l.sliderY),
          Offset(thumbX, l.sliderY),
          [rgb(0x211525), hueColor, rgb(0x211525)],
          const [0, 0.75, 1],
        );
      canvas.drawRect(
        Rect.fromLTWH(l.sliderX, l.sliderY, thumbX - l.sliderX, l.sliderHeight),
        _fill,
      );
    }
    final pool = Offset(thumbX, thumbY);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.radial(pool, 46 * s, [
        _color(hue, 0.22),
        _color(hue, 0),
      ]);
    canvas.drawCircle(pool, 46 * s, _fill);
    _fill.shader = null;
    for (var k = 0; k < 7; k++) {
      final x = l.firstX + k / 6 * (l.lastX - l.firstX);
      final clear = _M.smooth(((x - thumbX).abs() - radius) / (4 * s));
      final passed = 0.3 * _M.smooth((f.look.mood - k) / 0.6) * clear;
      if (clear > 0.001)
        canvas.drawCircle(
          Offset(x, thumbY),
          4 * s,
          _fill..color = rgb(0x130B19, clear),
        );
      if (passed > 0.001)
        canvas.drawCircle(
          Offset(x, thumbY),
          4 * s,
          _fill..color = rgb(_T.moods[k].ramp[0], passed),
        );
    }
    canvas.restore();
  }

  void _drawEndpointsAndButton(
    Canvas canvas,
    NeonContourMoodLayout l,
    _Art art,
    NeonContourMoodFrame f,
  ) {
    final s = l.scale, fs = l.fontScale, mood = f.look.mood;
    final ink = _inkRgb;
    for (var side = 0; side < 2; side++) {
      final k = _M.clamp(1 - (side == 0 ? mood : 6 - mood) / 1.2);
      _blend(0xB9ADBD, ink, k, _rgb);
      final lines = art.endpoints[side];
      final rows = lines.length + (side == 1 && l.endpointStacked ? 1 : 0);
      final top = l.endpointY - 17 * s * fs;
      _tinted(
        canvas,
        Rect.fromLTWH(0, top, l.width, 17 * s * fs * (rows + 1)),
        _color(_rgb),
        () {
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            final x = l.endpointStacked
                ? (l.width - line.width) / 2
                : (side == 0 ? 49 * s : l.width - 43 * s - line.width);
            final row = i + (side == 1 && l.endpointStacked ? 1 : 0);
            paintBaseline(
              canvas,
              textPainter(line.text, line.style),
              x,
              l.endpointY + row * 17 * s * fs,
            );
          }
        },
      );
    }
    final cy = l.buttonY + l.buttonHeight / 2, scale = 1 - 0.03 * f.buttonPress;
    canvas
      ..save()
      ..translate(l.width / 2, cy)
      ..scale(scale)
      ..translate(-l.width / 2, -cy);
    final button = RRect.fromRectAndRadius(
      Rect.fromLTWH(32 * s, l.buttonY, 342 * s, l.buttonHeight),
      Radius.circular(30 * s),
    );
    canvas.drawRRect(button, _fill..color = rgb(0xFCFBFC));
    _T.ramp(mood, 1, _rgb, 0);
    canvas
      ..save()
      ..clipRRect(button);
    _stroke
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 3 * s
      ..shader = ui.Gradient.linear(
        Offset(0, l.buttonY),
        Offset(0, l.buttonY + l.buttonHeight),
        [_color(_rgb, 0.55), _color(_rgb, 0), _color(_rgb, 0)],
        const [0, 0.4, 1],
      );
    canvas
      ..drawRRect(button, _stroke)
      ..restore();
    _stroke.shader = null;
    _center(canvas, art.button, l.width, cy + 6 * s * fs);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NeonPainter old) => false;
}
