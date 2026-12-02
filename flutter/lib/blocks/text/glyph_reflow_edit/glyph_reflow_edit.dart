import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GlyphReflowEditMotion;

/// One rewrite a chip offers.
class GlyphReflowEditVersion {
  const GlyphReflowEditVersion(this.label, this.text);
  final String label;
  final String text;
}

/// "Quill": a writing assistant rewrites a paragraph, and the letters both versions share glide to
/// their new places along short arcs; removed glyphs fade and drop, new ones fade in from the accent,
/// line breaks reflow.
///
/// Letters are measured once (the system font at the 12 pt optical size, no kerning, as Swift's
/// CoreText layout) and drawn one cached painter each from one morph value. The 9 s loop morphs to
/// Shorter, scrubs back with the bar, switches to Warmer, morphs there and back. Tap a chip to rewrite;
/// drag the bar under the card to move between the two versions. 2 s after the last touch it springs
/// back to the original and the loop restarts. Reduce Motion: the first rewrite in place, a chip swaps
/// the text at once, the bar still scrubs.
class GlyphReflowEdit extends StatefulWidget {
  const GlyphReflowEdit({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.original = originalText,
    this.versions = defaultVersions,
    this.title = 'Note to the team',
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [GlyphReflowEditMotion.loop]).
  final double? previewTime;
  final String original;
  final List<GlyphReflowEditVersion> versions;
  final String title;

  static const originalText =
      'Hi everyone, I wanted to let you know that the launch of the new onboarding has been moved to next Thursday because we still need a little more time to finish testing the payment screens. Please send me anything that is still open by Tuesday.';
  static const defaultVersions = [
    GlyphReflowEditVersion(
      'Shorter',
      'Hi all, the new onboarding now launches next Thursday. We need more time to test the payment screens. Please send open items by Tuesday.',
    ),
    GlyphReflowEditVersion(
      'Warmer',
      'Hi everyone, thank you for your patience. We are moving the new onboarding to next Thursday so the payment screens get the testing they deserve. If anything is still open, send it my way by Tuesday.',
    ),
    GlyphReflowEditVersion(
      'Clearer',
      'The new onboarding launch moves to next Thursday. Testing of the payment screens is not finished. Send me every open item by Tuesday.',
    ),
  ];

  @override
  State<GlyphReflowEdit> createState() => GlyphReflowEditState();
}

/// One frame of the block: what the painter reads.
class GlyphReflowEditFrame {
  double clock = 0, progress = 0, velocity = 0, indicator = 0;
  int tone = 0;
  bool held = false, auto = true;
}

/// The layout numbers of Swift's `Geo`.
class GlyphReflowEditGeo {
  GlyphReflowEditGeo(Size size, EdgeInsets ins, int versions) {
    w = size.width;
    h = size.height;
    final column = math.min(w, maxWidth);
    left = (w - column) / 2 + side;
    inner = column - side * 2;
    textWidth = inner - cardPad * 2;
    top = ins.top + 4;
    final bottom = math.max(ins.bottom, 12.0);
    cardHeight = math.max(
      h - top - bottom - header - gap - chips - gap - bar - gap - statsH,
      180.0,
    );
    chipsTop = top + header + cardHeight + gap;
    barTop = chipsTop + chips + gap;
    chipWidth = inner / math.max(versions, 1);
    trackLeft = left + thumb / 2;
    trackWidth = inner - thumb;
    trackY = barTop + barLabels + (bar - barLabels) / 2;
  }

  static const side = 16.0,
      maxWidth = 560.0,
      header = 56.0,
      cardPad = 20.0,
      gap = 12.0;
  static const chips = 44.0,
      bar = 58.0,
      barLabels = 20.0,
      statsH = 68.0,
      thumb = 28.0;

  late final double w,
      h,
      left,
      inner,
      textWidth,
      top,
      cardHeight,
      chipsTop,
      barTop,
      chipWidth;
  late final double trackLeft, trackWidth, trackY;

  Rect get card => Rect.fromLTWH(left, top + header, inner, cardHeight);
  Rect chip(int i) =>
      Rect.fromLTWH(left + chipWidth * i, chipsTop, chipWidth, chips);
  Rect get chipRow => Rect.fromLTWH(left, chipsTop, inner, chips);

  /// The bar's touch area (Swift's track frame inset by -10).
  Rect get track => Rect.fromLTWH(
    left,
    barTop + barLabels,
    inner,
    bar - barLabels,
  ).inflate(10);
  Rect get stats => Rect.fromLTWH(left, barTop + bar + gap, inner, statsH);
}

/// The page as drawn: the chosen size, the letter metrics and one morph per rewrite.
class GlyphReflowEditPage {
  GlyphReflowEditPage(
    String original,
    List<String> versions, {
    required double textWidth,
    required double textRoom,
  }) {
    for (final s in sizes) {
      final advances = <int, double>{};
      final probe = _painter('H', s);
      final metrics = probe.computeLineMetrics().first;
      probe.dispose();
      double advance(int unit) => advances[unit] ??= _advance(unit, s);
      final lineHeight = _M.jsRound(s * leading);
      GlyphReflowEditLaid lay(String text) => GlyphReflowEditLayout.layOut(
        text,
        advance,
        width: textWidth,
        lineHeight: lineHeight,
        ascent: metrics.ascent,
        descent: metrics.descent,
      );
      final base = lay(original);
      final laid = [for (final v in versions) lay(v)];
      final tallest = laid.fold(base.height, (h, l) => math.max(h, l.height));
      size = s;
      ascent = metrics.ascent;
      morphs = [
        for (var i = 0; i < versions.length; i++)
          GlyphReflowEditLayout.buildMorph(
            original,
            versions[i],
            base,
            laid[i],
            width: textWidth,
          ),
      ];
      if (tallest <= textRoom) break;
    }
  }

  static const sizes = <double>[
    31,
    30,
    29,
    28,
    27,
    26,
    25,
    24,
    23,
    22,
    21,
    20,
    19,
    18,
    17,
    16,
  ];
  static const leading = 1.38;

  late double size, ascent;
  late List<GlyphReflowEditMorph> morphs;

  /// The system face at the 12 pt optical size (Swift scales the 12 pt face), no kerning or ligatures.
  static TextStyle style(double size, Color color) => TextStyle(
    fontFamily: 'CupertinoSystemText',
    fontSize: size,
    color: color,
    fontVariations: const [ui.FontVariation('opsz', 12)],
    fontFeatures: const [
      ui.FontFeature.disable('kern'),
      ui.FontFeature.disable('liga'),
      ui.FontFeature.disable('calt'),
    ],
  );

  static TextPainter _painter(String text, double size) => TextPainter(
    text: TextSpan(text: text, style: style(size, const Color(0xFF000000))),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  static double _advance(int unit, double size) {
    final bar = _painter('|', size),
        both = _painter('${String.fromCharCode(unit)}|', size);
    final w = both.width - bar.width;
    bar.dispose();
    both.dispose();
    return w;
  }
}

class GlyphReflowEditState extends State<GlyphReflowEdit>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _model = _Model();
  final _preview = GlyphReflowEditFrame();
  late final _painter = _Painter(this, _repaint);

  GlyphReflowEditPage? _page;
  String _pageKey = '';
  List<(String, String, String)>? _stats;

  // Letter painters at the page's size, keyed by code unit * 32 + ink (0 ink, 1..8 out, 9..16 in).
  final _glyphs = <int, TextPainter>{};

  EdgeInsets _insets = EdgeInsets.zero;
  double dpr = 1;

  // Pointer state.
  int? _pointer;
  bool _scrubbing = false;
  int _chipDown = -1;
  Offset _downAt = Offset.zero;
  double _lastX = 0, _lastStamp = -1, _velocity = 0;

  bool get playing => widget.autoPlay && !reducedMotion;

  /// The frame drawn: the loop film while previewing, else the model's.
  GlyphReflowEditFrame get frame {
    final preview = widget.previewTime;
    if (preview == null) return _model.f;
    final t = preview % _M.loop;
    _preview
      ..clock = t
      ..progress = _M.progressAt(t)
      ..tone = _M.toneAt(t)
      ..indicator = _M.toneIndicatorAt(t)
      ..velocity = 0
      ..held = false
      ..auto = true;
    return _preview;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void didChangeDependencies() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced != reducedMotion) _model.reset(reduced: reduced);
    super.didChangeDependencies();
  }

  void _fontsChanged() {
    _dropPage();
    _repaint.value++;
  }

  void _dropPage() {
    _page = null;
    _pageKey = '';
    for (final p in _glyphs.values) {
      p.dispose();
    }
    _glyphs.clear();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _dropPage();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(GlyphReflowEdit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.original != widget.original ||
        oldWidget.versions != widget.versions) {
      _dropPage();
      _stats = null;
    }
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (playing || !_model.still);

  @override
  void onTick(double now, double dt) {
    _model.step(dt, playing: playing, reduced: reducedMotion);
    _repaint.value++;
  }

  GlyphReflowEditPage page(GlyphReflowEditGeo g) {
    final key = '${g.textWidth}|${g.cardHeight}';
    if (_page != null && key == _pageKey) return _page!;
    _dropPage();
    _pageKey = key;
    return _page = GlyphReflowEditPage(
      widget.original,
      [for (final v in widget.versions) v.text],
      textWidth: g.textWidth,
      textRoom: g.cardHeight - GlyphReflowEditGeo.cardPad * 2,
    );
  }

  TextPainter glyph(int unit, int ink, Color color, double size) =>
      _glyphs[unit * 32 + ink] ??= TextPainter(
        text: TextSpan(
          text: String.fromCharCode(unit),
          style: GlyphReflowEditPage.style(size, color),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();

  List<(String, String, String)> get stats => _stats ??= [
    GlyphReflowEditLayout.stats(widget.original, widget.original),
    for (final v in widget.versions)
      GlyphReflowEditLayout.stats(widget.original, v.text),
  ];

  GlyphReflowEditGeo geo(Size size) =>
      GlyphReflowEditGeo(size, _insets, widget.versions.length);

  // MARK: touch

  void chip(int index) {
    if (widget.previewTime != null) return;
    HapticFeedback.selectionClick();
    _model.chip(index, reduced: reducedMotion);
    _repaint.value++;
    wake();
  }

  double _stamp(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e, Size size) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    final g = geo(size);
    _downAt = e.localPosition;
    _chipDown = -1;
    _scrubbing = g.track.contains(e.localPosition);
    if (_scrubbing) {
      _lastX = e.localPosition.dx;
      _lastStamp = _stamp(e);
      _velocity = 0;
      _scrub(g, e.localPosition.dx);
    } else if (g.chipRow.contains(e.localPosition)) {
      _chipDown = ((e.localPosition.dx - g.left) / g.chipWidth).floor().clamp(
        0,
        widget.versions.length - 1,
      );
    }
  }

  void _scrub(GlyphReflowEditGeo g, double x) {
    final value = _M.rubber(
      (x - g.left - GlyphReflowEditGeo.thumb / 2) / g.trackWidth,
    );
    if (_model.scrub(value, _velocity / g.trackWidth))
      HapticFeedback.selectionClick();
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e, Size size) {
    if (e.pointer != _pointer || !_scrubbing) return;
    final stamp = _stamp(e);
    final dt = stamp - _lastStamp;
    if (dt > 1e-4) {
      _velocity = (e.localPosition.dx - _lastX) / dt;
      _lastX = e.localPosition.dx;
      _lastStamp = stamp;
    }
    _scrub(geo(size), e.localPosition.dx);
  }

  void _up(PointerEvent e, Size size, {bool cancel = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_scrubbing) {
      _scrubbing = false;
      _model.release(reduced: reducedMotion);
      _repaint.value++;
      wake();
    } else if (!cancel && _chipDown >= 0) {
      final g = geo(size);
      if (g.chip(_chipDown).contains(e.localPosition) &&
          (e.localPosition - _downAt).distance < 20)
        chip(_chipDown);
    }
    _chipDown = -1;
  }

  @override
  Widget build(BuildContext context) {
    _insets = MediaQuery.paddingOf(context);
    dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: _Painter.desk,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final g = geo(size);
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _down(e, size),
                  onPointerMove: (e) => _move(e, size),
                  onPointerUp: (e) => _up(e, size),
                  onPointerCancel: (e) => _up(e, size, cancel: true),
                  child: CustomPaint(painter: _painter, size: Size.infinite),
                ),
              ),
              Positioned.fromRect(
                rect: g.card,
                child: Semantics(
                  container: true,
                  label: widget.original,
                  child: const SizedBox.expand(),
                ),
              ),
              for (var i = 0; i < widget.versions.length; i++)
                Positioned.fromRect(
                  rect: g.chip(i),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: 'Rewrite ${widget.versions[i].label.toLowerCase()}',
                    onTap: () => chip(i),
                    child: const SizedBox.expand(),
                  ),
                ),
              Positioned.fromRect(
                rect: g.track.deflate(10),
                child: Semantics(
                  container: true,
                  label: 'Scrub between the original and the rewrite',
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The loop clock, the spring of the bar and the touch state (Swift's GlyphReflowEditModel). The
/// loop clock adds the raw frame time; only the spring gets Swift's 0.048 s clamp.
class _Model {
  final f = GlyphReflowEditFrame();
  double _target = 0, _idle = 0;
  int _pending = -1, _side = 0;
  bool _returning = false, _touched = false;

  /// Nothing left to do without a finger (springs at rest, the loop not owed).
  bool get still =>
      f.auto ||
      (!f.held &&
          !_touched &&
          _pending < 0 &&
          f.progress == _target &&
          f.velocity == 0 &&
          f.indicator == (_returning && f.progress.abs() < .015 ? 0 : f.tone) &&
          !_returning);

  void reset({required bool reduced}) {
    f
      ..clock = 0
      ..auto = true
      ..tone = 0
      ..indicator = 0
      ..velocity = 0
      ..progress = reduced ? 1 : 0;
    _returning = false;
    _pending = -1;
    _target = reduced ? 1 : 0;
  }

  void step(double raw, {required bool playing, required bool reduced}) {
    final dt = math.min(math.max(raw, 0.0), .048);
    if (reduced || dt <= 0) return;

    if (_touched) {
      _touched = false;
      _idle = 0;
      _returning = false;
      if (f.auto) {
        f.auto = false;
        f.velocity = 0;
      }
    }

    if (f.auto) {
      if (!playing) return;
      var t = f.clock + raw;
      t %= _M.loop;
      if (_M.loop - t < 1e-9) t = 0;
      f
        ..clock = t
        ..progress = _M.progressAt(t)
        ..tone = _M.toneAt(t)
        ..indicator = _M.toneIndicatorAt(t);
      return;
    }

    var p = f.progress, v = f.velocity;
    if (!f.held) {
      _idle += dt;
      if (_pending >= 0 && p.abs() < .015 && v.abs() < .6) {
        f.tone = _pending;
        _pending = -1;
        _target = 1;
      }
      v += (_M.stiffness * (_target - p) - _M.damping * v) * dt;
      p += v * dt;
      if ((_target - p).abs() < .0008 && v.abs() < .01) {
        p = _target;
        v = 0;
      }
      f
        ..velocity = v
        ..progress = p;
      if (playing && !_returning && _idle >= _M.resumeAfter) {
        _returning = true;
        _pending = -1;
        _target = 0;
      }
    }

    final wanted = _returning && p.abs() < .015 ? 0.0 : f.tone.toDouble();
    final moved =
        f.indicator + (wanted - f.indicator) * (1 - math.exp(-dt * 14));
    f.indicator = (wanted - moved).abs() < .002 ? wanted : moved;

    if (_returning && p == 0) {
      f.tone = 0;
      if (f.indicator == 0) {
        _returning = false;
        f
          ..auto = true
          ..clock = 0;
      }
    }
  }

  void chip(int index, {required bool reduced}) {
    if (reduced) {
      // No glide: the chip swaps the text at once.
      f
        ..tone = index
        ..indicator = index.toDouble()
        ..progress = 1;
      _target = 1;
      _pending = -1;
      return;
    }
    _touched = true;
    if (f.tone == index && _pending < 0) {
      _target = f.progress > .5 ? 0 : 1;
    } else {
      _pending = index;
      _target = 0;
    }
  }

  /// Returns true when the thumb crosses the middle (a tick).
  bool scrub(double value, double velocity) {
    _touched = true;
    if (!f.held) {
      f
        ..held = true
        ..velocity = 0
        ..progress = value;
      _pending = -1;
      _side = value > .5 ? 1 : 0;
      _target = value;
      return false;
    }
    f
      ..progress = value
      ..velocity = velocity;
    _target = value;
    final side = value > .5 ? 1 : 0;
    if (side == _side) return false;
    _side = side;
    return true;
  }

  void release({required bool reduced}) {
    f.held = false;
    _idle = 0;
    if (reduced) {
      final settled = f.progress.clamp(0.0, 1.0);
      _target = settled;
      f
        ..progress = settled
        ..velocity = 0;
      return;
    }
    _target = f.progress + f.velocity * .16 > .5 ? 1 : 0;
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final GlyphReflowEditState s;

  static final desk = rgb(0xE8EBE4);
  static final paper = rgb(0xFBFBF6);
  static final ink = rgb(0x1F2522);
  static final inkSoft = rgb(0x6C756F);
  static final hairlineColor = rgb(0x1F2522, .1);
  static final accent = rgb(0x2C6E51);
  static final accentSoft = rgb(0xD9E7DF);
  static const buckets = 8;

  static final incoming = [
    for (var b = 0; b < 8; b++)
      Color.from(
        alpha: (b + 1) / 8,
        red: _M.mix(0x2C / 255, 0x1F / 255, math.pow(b / 7, 2).toDouble()),
        green: _M.mix(0x6E / 255, 0x25 / 255, math.pow(b / 7, 2).toDouble()),
        blue: _M.mix(0x51 / 255, 0x22 / 255, math.pow(b / 7, 2).toDouble()),
      ),
  ];
  static final outgoing = [
    for (var b = 0; b < 8; b++) rgb(0x1F2522, (b + 1) / 8),
  ];

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _shadow = Paint();

  static TextStyle _ui(
    double size,
    Color color, [
    FontWeight? weight,
    bool tabular = false,
  ]) => typeStyle(size, color, weight: weight, tabular: tabular);

  @override
  void paint(Canvas canvas, Size size) {
    final g = s.geo(size);
    final f = s.frame;
    final page = s.page(g);
    final hair = 1 / s.dpr;
    _header(canvas, g, hair);
    _card(canvas, g, page, f, hair);
    _chips(canvas, g, f);
    _bar(canvas, g, f, hair);
    _statsRow(canvas, g, f, hair);
    _ghost(canvas, g, f);
  }

  void _header(Canvas canvas, GlyphReflowEditGeo g, double hair) {
    final cy = g.top + GlyphReflowEditGeo.header / 2;
    final badge = Rect.fromLTWH(g.left, cy - 18, 36, 36);
    final shape = RSuperellipse.fromRectAndRadius(
      badge,
      const Radius.circular(11),
    );
    canvas.drawRSuperellipse(shape, _fill..color = accent);
    _stroke
      ..strokeWidth = hair
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        badge.topCenter,
        badge.bottomCenter,
        [rgb(0xFFFFFF, .4), rgb(0xFFFFFF, 0)],
        [0, .3],
      );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        badge.deflate(hair / 2),
        Radius.circular(11 - hair / 2),
      ),
      _stroke,
    );
    _stroke.shader = null;
    final q = textPainter('Q', _ui(19, rgb(0xF5F8F2), FontWeight.w700));
    q.paint(canvas, badge.center - Offset(q.width / 2, q.height / 2));

    final title = textPainter(
      s.widget.title,
      _ui(17, ink, FontWeight.w600),
      maxLines: 1,
    );
    final sub = textPainter('Quill suggestion', _ui(13, inkSoft), maxLines: 1);
    final saved = textPainter('Saved', _ui(13, inkSoft, FontWeight.w500));
    final top = cy - (title.height + 1 + sub.height) / 2;
    final x = badge.right + 10;
    final room = g.left + g.inner - saved.width - 10 - x;
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTWH(x, g.top, math.max(room, 0), GlyphReflowEditGeo.header),
      );
    title.paint(canvas, Offset(x, top));
    sub.paint(canvas, Offset(x, top + title.height + 1));
    canvas.restore();
    saved.paint(
      canvas,
      Offset(g.left + g.inner - saved.width, cy - saved.height / 2),
    );
  }

  void _card(
    Canvas canvas,
    GlyphReflowEditGeo g,
    GlyphReflowEditPage page,
    GlyphReflowEditFrame f,
    double hair,
  ) {
    final rect = g.card;
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(22),
    );
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 12)),
      _shadow
        ..color = rgb(0x1F2522, .1)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 1)),
      _shadow
        ..color = rgb(0x1F2522, .14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .75),
    );
    canvas.drawRSuperellipse(shape, _fill..color = paper);

    canvas
      ..save()
      ..clipRSuperellipse(shape)
      ..translate(
        rect.left + GlyphReflowEditGeo.cardPad,
        rect.top + GlyphReflowEditGeo.cardPad,
      );
    _morph(
      canvas,
      page,
      page.morphs[math.min(f.tone, page.morphs.length - 1)],
      f.progress,
    );
    canvas.restore();

    // The inset highlight along the top edge, then the hairline.
    _stroke
      ..strokeWidth = 1
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        rect.topCenter,
        rect.bottomCenter,
        [rgb(0xFFFFFF, .9), rgb(0xFFFFFF, 0)],
        [0, .04],
      );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        rect.deflate(.5),
        const Radius.circular(21.5),
      ),
      _stroke,
    );
    _stroke
      ..shader = null
      ..strokeWidth = hair
      ..color = hairlineColor;
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        rect.deflate(hair / 2),
        Radius.circular(22 - hair / 2),
      ),
      _stroke,
    );
  }

  void _letter(
    Canvas canvas,
    GlyphReflowEditPage page,
    int unit,
    int ink,
    Color color,
    double x,
    double y,
  ) {
    s
        .glyph(unit, ink, color, page.size)
        .paint(canvas, Offset(x, y - page.ascent));
  }

  void _morph(
    Canvas canvas,
    GlyphReflowEditPage page,
    GlyphReflowEditMorph m,
    double amount,
  ) {
    final p = clamp01(amount);
    for (var i = 0; i < m.ids.length; i++) {
      final start = m.delay[i] * _M.spread;
      final k = _M.easeInOutCubic(_M.seg(p, start, start + 1 - _M.spread));
      final lift = 4 * k * (1 - k) * m.arc[i];
      _letter(
        canvas,
        page,
        m.ids[i],
        0,
        ink,
        _M.mix(m.ax[i], m.bx[i], k),
        _M.mix(m.ay[i], m.by[i], k) + lift,
      );
    }
    if (p < 1) {
      for (var i = 0; i < m.outIds.length; i++) {
        final start = m.outDelay[i] * _M.outStagger;
        final k = _M.seg(p, start, start + _M.outEnd);
        if (k >= 1) continue;
        final b = math.min(((1 - k) * buckets).floor(), buckets - 1);
        _letter(
          canvas,
          page,
          m.outIds[i],
          1 + b,
          outgoing[b],
          m.outX[i],
          m.outY[i] + k * k * _M.drop,
        );
      }
    }
    if (p > _M.inStart) {
      for (var i = 0; i < m.inIds.length; i++) {
        final start = _M.inStart + m.inDelay[i] * _M.inStagger;
        final k = _M.seg(p, start, start + _M.inLength);
        if (k <= 0) continue;
        final b = math.min((k * buckets).floor(), buckets - 1);
        _letter(
          canvas,
          page,
          m.inIds[i],
          9 + b,
          incoming[b],
          m.inX[i],
          m.inY[i] + (1 - _M.easeOutCubic(k)) * _M.rise,
        );
      }
    }
  }

  void _chips(Canvas canvas, GlyphReflowEditGeo g, GlyphReflowEditFrame f) {
    final row = g.chipRow;
    final capsule = RRect.fromRectAndRadius(
      row,
      Radius.circular(row.height / 2),
    );
    canvas
      ..save()
      ..clipRRect(capsule)
      ..drawRRect(capsule, _fill..color = rgb(0x1F2522, .07));
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        row.left + f.indicator * g.chipWidth,
        row.top + 3,
        g.chipWidth,
        GlyphReflowEditGeo.chips - 6,
      ),
      const Radius.circular(19),
    );
    canvas
      ..drawRRect(
        pill.shift(const Offset(0, 1)),
        _shadow
          ..color = rgb(0x1F2522, .3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
      )
      ..drawRRect(pill, _fill..color = ink);
    final versions = s.widget.versions;
    for (var i = 0; i < versions.length; i++) {
      final on = 1.0 - math.min((f.indicator - i).abs(), 1.0);
      final c = g.chip(i).center;
      final dark = textPainter(
        versions[i].label,
        _ui(15, ink, FontWeight.w600),
      );
      final at = c - Offset(dark.width / 2, dark.height / 2);
      if (on < .999) dark.paint(canvas, at);
      final light = textPainter(
        versions[i].label,
        _ui(15, rgb(0xF5F7F1), FontWeight.w600),
      );
      paintGroup(canvas, at & light.size, on, () => light.paint(canvas, at));
    }
    canvas.restore();
  }

  void _bar(
    Canvas canvas,
    GlyphReflowEditGeo g,
    GlyphReflowEditFrame f,
    double hair,
  ) {
    final p = f.progress;
    final clamped = clamp01(p);
    final labelMid = g.barTop + GlyphReflowEditGeo.barLabels / 2;
    final original = textPainter('Original', _ui(13, inkSoft, FontWeight.w500));
    final at = Offset(g.left, labelMid - original.height / 2);
    paintGroup(
      canvas,
      at & original.size,
      _M.mix(1, .45, clamped),
      () => original.paint(canvas, at),
    );
    final versions = s.widget.versions;
    for (var i = 0; i < versions.length; i++) {
      final label = textPainter(
        versions[i].label,
        _ui(13, accent, FontWeight.w600),
      );
      final o = Offset(
        g.left + g.inner - label.width,
        labelMid - label.height / 2,
      );
      paintGroup(
        canvas,
        o & label.size,
        1.0 - math.min((f.indicator - i).abs(), 1.0),
        () => label.paint(canvas, o),
      );
    }

    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(g.trackLeft, g.trackY - 2, g.trackWidth, 4),
      const Radius.circular(2),
    );
    canvas
      ..save()
      ..clipRRect(track)
      ..drawRRect(track, _fill..color = rgb(0x1F2522, .13))
      ..drawRect(
        Rect.fromLTWH(g.trackLeft, g.trackY - 2, g.trackWidth * clamped, 4),
        _fill..color = accent,
      )
      ..restore();

    final stretch = math.min(f.velocity.abs() * .03, .16);
    final lift = f.held ? 1.08 : 1.0;
    final c = Offset(g.trackLeft + p * g.trackWidth, g.trackY);
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale((1 + stretch) * lift, (1 - stretch * .6) * lift);
    const r = GlyphReflowEditGeo.thumb / 2;
    canvas
      ..drawCircle(
        const Offset(0, 4),
        r,
        _shadow
          ..color = rgb(0x1F2522, .18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      ..drawCircle(
        const Offset(0, 1),
        r,
        _shadow
          ..color = rgb(0x1F2522, .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
      )
      ..drawCircle(Offset.zero, r, _fill..color = paper)
      ..drawCircle(
        Offset.zero,
        r - hair / 2,
        _stroke
          ..strokeWidth = hair
          ..color = hairlineColor,
      )
      ..restore();
  }

  void _statsRow(
    Canvas canvas,
    GlyphReflowEditGeo g,
    GlyphReflowEditFrame f,
    double hair,
  ) {
    final box = g.stats;
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(box, const Radius.circular(18)),
      _fill..color = accentSoft,
    );
    final column = (box.width - 2 * hair) / 3;
    for (var r = 1; r <= 2; r++) {
      final x = box.left + column * r + hair * (r - 1);
      canvas.drawRect(
        Rect.fromLTWH(x, box.center.dy - 15, hair, 30),
        _fill..color = rgb(0x1F2522, .18),
      );
    }
    final rows = s.stats;
    final p = clamp01(f.progress);
    const labels = ['Words', 'Read time', 'Length'];
    for (var c = 0; c < 3; c++) {
      final cx = box.left + (column + hair) * c + column / 2;
      final label = textPainter(labels[c], _ui(12, rgb(0x4F5D55)));
      final top = box.center.dy - (26 + 2 + label.height) / 2;
      for (var i = 0; i < rows.length; i++) {
        final shown = i == 0 ? 1 - p : (f.tone == i - 1 ? p : 0.0);
        if (shown <= .001) continue;
        final row = rows[i];
        final value = textPainter(
          c == 0 ? row.$1 : (c == 1 ? row.$2 : row.$3),
          _ui(20, ink, FontWeight.w700, true),
        );
        final o = Offset(cx - value.width / 2, top + 13 - value.height / 2);
        paintGroup(canvas, o & value.size, shown, () => value.paint(canvas, o));
      }
      label.paint(canvas, Offset(cx - label.width / 2, top + 28));
    }
  }

  void _ghost(Canvas canvas, GlyphReflowEditGeo g, GlyphReflowEditFrame f) {
    final t = f.clock;
    final opacity = f.auto && s.playing ? _M.ghostOpacityAt(t) : 0.0;
    if (opacity <= .001) return;
    var x = g.left + g.chipWidth * .5;
    var y = g.chipsTop + GlyphReflowEditGeo.chips / 2;
    if (t >= 4.45) {
      x = g.left + g.chipWidth * 1.5;
    } else if (t >= _M.morphA.$2) {
      x =
          g.trackLeft +
          (t < _M.scrubBack.$1 ? 1 : clamp01(f.progress)) * g.trackWidth;
      y = g.trackY;
    }
    final c = Offset(x, y);
    final scale = 1 - _M.ghostPressAt(t) * .18;
    paintGroup(canvas, Rect.fromCircle(center: c, radius: 23), opacity, () {
      canvas
        ..drawCircle(c, 22 * scale, _fill..color = rgb(0x1F2522, .2))
        ..drawCircle(
          c,
          (22 - .5) * scale,
          _stroke
            ..strokeWidth = scale
            ..color = rgb(0xFFFFFF, .75),
        );
    });
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
