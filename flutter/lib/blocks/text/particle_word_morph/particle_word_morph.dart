import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = ParticleWordMorphMetrics;

/// Thousands of small glowing particles that spell a word on a deep navy night. Every few seconds they
/// flow into the next word: each particle sets off a moment after its neighbour to the left, swings
/// along a curved path through a slowly turning field, and settles into the new letters while the
/// colours shift to the new word's. A finger pushes the particles aside like sand and they spring
/// back when it moves on; a tap forms the next word.
///
/// The letters are Avenir Next Heavy's outlines, bundled as path data (`glyphs.dart`), so the
/// particles spell the same shapes on every platform.
class ParticleWordMorph extends StatefulWidget {
  const ParticleWordMorph({
    super.key,
    this.words = _M.words,
    this.palettes = _M.palettes,
    this.autoPlay = true,
    this.onWord,
    this.previewTime,
  });

  /// The words the particles spell, in order. Short words (up to six letters) read best.
  final List<String> words;

  /// Two colours (0xRRGGBB) per word, left to right across it.
  final List<(int, int)> palettes;

  /// Cycles the words on a loop of [loop] s, with one pass of a finger through the third word.
  final bool autoPlay;

  /// Called with a word's index when it starts to form after a tap.
  final ValueChanged<int>? onWord;

  /// Freezes the loop at one moment (taken `% loop`): tests and stills.
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<ParticleWordMorph> createState() => ParticleWordMorphState();
}

/// Avenir Next as SwiftUI sets it here: demi bold (600) or medium (500), UIFont's line box.
TextStyle particleWordMorphType(
  double size,
  Color color, {
  bool demi = true,
  double kerning = 0,
  bool tabular = false,
}) => TextStyle(
  fontFamily: demi ? 'AvenirNext-DemiBold' : 'AvenirNext-Medium',
  fontFamilyFallback: const ['Avenir Next'],
  fontWeight: demi ? FontWeight.w600 : FontWeight.w500,
  fontSize: size,
  color: color,
  letterSpacing: kerning,
  height: 41 / 30,
  leadingDistribution: TextLeadingDistribution.even,
  fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
);

class ParticleWordMorphState extends State<ParticleWordMorph>
    with SingleTickerProviderStateMixin, EngineClock {
  ParticleWordMorphEngine _engine = ParticleWordMorphEngine();
  final _frame = ValueNotifier(0);
  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;
  List<double> _labelW = const [];
  String? _labelKey;
  // The preview: an engine replayed up to previewTime, kept for one (time, size).
  ParticleWordMorphEngine? _film;
  String? _filmKey;

  bool get _previewing => widget.previewTime != null;

  /// The live engine (a preview draws a replayed one instead).
  ParticleWordMorphEngine get engine => _engine;

  List<String> get _words => widget.words.isEmpty ? _M.words : widget.words;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _labelKey = null;
    _filmKey = null;
    _frame.value++;
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(ParticleWordMorph old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        (old.previewTime != null) != _previewing) {
      _engine = ParticleWordMorphEngine()..reducedMotion = reducedMotion;
    }
    _filmKey = null;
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
  void onReducedMotion(bool reduced) {
    _engine.reducedMotion = reduced;
    _filmKey = null;
    _frame.value++;
  }

  @override
  bool get moving => !_previewing && _size != Size.zero && _engine.moving;

  void _configure(ParticleWordMorphEngine e) => e.configure(
    size: _size,
    bottomInset: _insets.bottom,
    words: _words,
    palettes: widget.palettes,
    labelWidths: _labelW,
    autoPlay: widget.autoPlay && !_previewing,
  );

  @override
  void onTick(double now, double dt) {
    if (_previewing || _size == Size.zero) return;
    _configure(_engine);
    // A late frame counts as one frame; a long one is walked in steps of a frame.
    var left = dt > .25 ? 1 / 60 : dt;
    while (left > 1e-9) {
      final h = math.min(left, 1 / 60);
      _engine.advance(h);
      left -= h;
    }
    final tapped = _engine.tapped;
    if (tapped != null) {
      _engine.tapped = null;
      HapticFeedback.lightImpact();
      final callback = widget.onWord;
      if (callback != null) scheduleMicrotask(() => callback(tapped));
    }
    _frame.value++;
  }

  /// The engine drawn this frame: the live one, or one replayed at 60 Hz from a fresh start over
  /// one whole loop and then up to previewTime (so a still shows the loop as it repeats).
  ParticleWordMorphEngine _shown() {
    final t = widget.previewTime;
    if (t == null) return _engine;
    final at = t % _M.loop;
    final key = '$at:$_size:$_insets:${_labelW.join(',')}:$reducedMotion';
    if (_filmKey != key || _film == null) {
      _filmKey = key;
      final e = ParticleWordMorphEngine()..reducedMotion = reducedMotion;
      e.configure(
        size: _size,
        bottomInset: _insets.bottom,
        words: _words,
        palettes: widget.palettes,
        labelWidths: _labelW,
        autoPlay: widget.autoPlay,
      );
      if (!reducedMotion) {
        final steps = ((_M.loop + at) * 60).round();
        for (var i = 0; i < steps; i++) {
          e.advance(1 / 60);
        }
      }
      _film = e;
    }
    return _film!;
  }

  void _measureLabels() {
    final key = _words.join('\u0001');
    if (_labelKey == key) return;
    _labelKey = key;
    final style = particleWordMorphType(
      _M.labelSize,
      rgb(_M.ink),
      kerning: _M.tracking,
    );
    _labelW = [for (final w in _words) textPainter(w, style).width];
  }

  double _seconds(PointerEvent e) => e.timeStamp.inMicroseconds / 1e6;

  @override
  Widget build(BuildContext context) {
    final words = _words;
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        _insets = MediaQuery.paddingOf(context);
        _measureLabels();
        _configure(_engine);
        wake();
        return Semantics(
          label:
              'Particles spelling ${words.join(', ')}. Touch to scatter them; tap for the next word.',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              if (_previewing) return;
              _engine.touchChanged(e.localPosition, _seconds(e), down: true);
              wake();
            },
            onPointerMove: (e) {
              if (_previewing) return;
              _engine.touchChanged(e.localPosition, _seconds(e));
              wake();
            },
            onPointerUp: (e) {
              if (_previewing) return;
              _engine.touchEnded(e.localPosition, _seconds(e));
              wake();
            },
            onPointerCancel: (_) => _engine.touchCancelled(),
            child: CustomPaint(
              size: Size.infinite,
              painter: _ParticleWordMorphPainter(this, _frame),
            ),
          ),
        );
      },
    );
  }
}

class _ParticleWordMorphPainter extends CustomPainter {
  _ParticleWordMorphPainter(this.state, ValueNotifier<int> frame)
    : super(repaint: frame);
  final ParticleWordMorphState state;

  static final ui.Image _sprite = _makeSprite();
  static final _rst = Float32List(ParticleWordMorphEngine.n * 4);
  static final _rects = () {
    final r = Float32List(ParticleWordMorphEngine.n * 4);
    final side = _M.sprite * 3;
    for (var i = 0; i < ParticleWordMorphEngine.n; i++) {
      r[i * 4 + 2] = side;
      r[i * 4 + 3] = side;
    }
    return r;
  }();

  /// A soft white dot: solid in the middle, fading out towards its edge (48 px).
  static ui.Image _makeSprite() {
    const side = _M.sprite * 3;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    const centre = Offset(side / 2, side / 2);
    c.drawCircle(
      centre,
      side / 2,
      Paint()
        ..shader = ui.Gradient.radial(
          centre,
          side / 2,
          const [Color(0xFFFFFFFF), Color(0xD9FFFFFF), Color(0x00FFFFFF)],
          const [0, .45, 1],
        ),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(side.toInt(), side.toInt());
    picture.dispose();
    return image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = state._shown();
    final w = size.width;
    final h = size.height;
    final full = Offset.zero & size;
    canvas.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w / 2, h * _M.wordAt),
          math.max(w, h) * .78,
          [rgb(_M.nightGlow), rgb(_M.night), rgb(_M.nightEdge)],
          const [0, .48, 1],
        ),
    );
    if (!e.ready) return;

    // The particles: one atlas of soft dots, haloed in the word's colour and tinted by its gradient.
    final scale = e.scale;
    const side0 = _M.sprite * 3;
    for (var i = 0; i < ParticleWordMorphEngine.n; i++) {
      final side = _M.sprite * scale[i];
      final j = i * 4;
      _rst[j] = side / side0;
      _rst[j + 1] = 0;
      _rst[j + 2] = e.px[i] - side / 2;
      _rst[j + 3] = e.py[i] - side / 2;
    }
    final (c0, c1) = e.colors;
    final atlas = Paint()..filterQuality = FilterQuality.low;
    // SwiftUI's `.shadow(radius: 5)`: the layer's alpha in the glow colour, blurred (sigma r / 2).
    canvas.saveLayer(
      full,
      Paint()
        ..colorFilter = ColorFilter.mode(c1, BlendMode.srcIn)
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: _M.glowBlur / 2,
          sigmaY: _M.glowBlur / 2,
        ),
    );
    canvas.drawRawAtlas(_sprite, _rst, _rects, null, null, null, atlas);
    canvas.restore();
    canvas.saveLayer(full, Paint());
    canvas.drawRawAtlas(_sprite, _rst, _rects, null, null, null, atlas);
    canvas.drawRect(
      full,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..shader = ui.Gradient.linear(
          Offset(_M.wordMargin, 0),
          Offset(w - _M.wordMargin, h * .2),
          [c0, c1],
        ),
    );
    canvas.restore();

    // The labels at the top and the hint above the row of words.
    final insets = state._insets;
    final small = particleWordMorphType(
      11,
      _M.label,
      kerning: 2.2,
      tabular: true,
    );
    textPainter(
      'WORDS IN DUST',
      small,
    ).paint(canvas, Offset(_M.edge, insets.top + 22));
    final count = textPainter('2,600 PARTICLES', small);
    count.paint(canvas, Offset(w - _M.edge - count.width, insets.top + 22));
    final hint = textPainter(
      'Touch to scatter · Tap for the next word',
      particleWordMorphType(13, _M.label, demi: false),
    );
    hint.paint(
      canvas,
      Offset(
        (w - hint.width) / 2,
        h - insets.bottom - _M.rowAbove - _M.hintAbove - hint.height,
      ),
    );

    // Which word is on screen: the words in a row of small capitals, the current one lit and
    // underlined by a hairline that glides from word to word.
    final words = e.words;
    final n = math.min(
      words.length,
      math.min(e.labelX.length, e.labelW.length),
    );
    if (n == 0 || !e.rowY.isFinite || !e.mark.isFinite) return;
    for (var k = 0; k < n; k++) {
      final lit = _M.dim + (1 - _M.dim) * clamp01(1 - (e.mark - k).abs());
      final alpha = (lit * 50).round() / 50;
      final p = textPainter(
        words[k],
        particleWordMorphType(
          _M.labelSize,
          rgb(_M.ink, alpha),
          kerning: _M.tracking,
        ),
      );
      p.paint(canvas, Offset(e.labelX[k], e.rowY - p.height / 2));
    }
    final m = e.mark.clamp(0.0, n - 1.0);
    final a = m.floor();
    final b = math.min(n - 1, a + 1);
    final t = m - a;
    final markX = e.labelX[a] + (e.labelX[b] - e.labelX[a]) * t;
    final markW = e.labelW[a] + (e.labelW[b] - e.labelW[a]) * t - _M.tracking;
    if (!markX.isFinite || !markW.isFinite || markW <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(markX, e.rowY + _M.markBelow, markW, _M.markHeight),
        const Radius.circular(_M.markHeight / 2),
      ),
      Paint()..color = rgb(_M.ink),
    );
  }

  @override
  bool shouldRepaint(_ParticleWordMorphPainter old) => old.state != state;
}
