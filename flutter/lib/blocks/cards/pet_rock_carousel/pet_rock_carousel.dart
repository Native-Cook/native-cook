import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = PetRockCarouselMotion;

const _paperTop = Color(0xFFF2F0EB), _paperBottom = Color(0xFFE6E2DB);
const _ink = Color(0xFF141414), _muted = Color(0xFF8A857D);

TextStyle _helvetica(
  double size,
  Color color,
  FontWeight weight, {
  double kerning = 0,
  bool tabular = false,
}) => TextStyle(
  fontFamily: 'Helvetica Neue',
  fontFamilyFallback: const ['CupertinoSystemText'],
  fontSize: size,
  fontWeight: weight,
  letterSpacing: kerning,
  color: color,
  fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
);

final _titleStyle = _helvetica(
  _M.titleSize,
  _ink,
  FontWeight.w500,
  kerning: -.6,
);
const _letters = ['P', 'E', 'T', 'R', 'O', 'C', 'K'];
const _side = [-1.0, -1.0, -1.0, 1.0, 1.0, 1.0, 1.0];
const _rank = [2, 1, 0, 0, 1, 2, 3];

/// A carousel of painted pet rocks on paper. It opens on the title "PET ROCK" with a tiny rock for the
/// gap between the words; Enter grows that rock into the carousel as the letters split away. Drag to
/// scroll, release to snap; a rock at rest blurs into its next face and its googly eyes jiggle; a tap
/// squashes it. The stone photos are bundled crops of the Unsplash photos the Swift build downloads.
class PetRockCarousel extends StatefulWidget {
  const PetRockCarousel({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onFocus,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [PetRockCarouselMotion.loop]).
  final double? previewTime;

  /// Called with a rock's name whenever one comes to rest in front.
  final ValueChanged<String>? onFocus;

  @override
  State<PetRockCarousel> createState() => _PetRockCarouselState();
}

class _Host implements PetRockHost {
  _Host(this.state);
  final _PetRockCarouselState state;
  @override
  void selection() => HapticFeedback.selectionClick();
  @override
  void light() => HapticFeedback.lightImpact();
  @override
  void medium() => HapticFeedback.mediumImpact();
  @override
  void soft() => HapticFeedback.lightImpact();
  @override
  void focused(String name) {
    final cb = state.widget.onFocus;
    if (cb != null) scheduleMicrotask(() => cb(name));
  }
}

class _PetRockCarouselState extends State<PetRockCarousel>
    with SingleTickerProviderStateMixin, EngineClock {
  late PetRockEngine engine = PetRockEngine(_Host(this));
  final art = PetRockArt();
  final _frame = ValueNotifier(0);
  PetRockLayout? layout;
  EdgeInsets insets = EdgeInsets.zero;
  double dpr = 1;
  bool _configured = false;
  bool pressed = false;
  bool _semanticsInCarousel = false;
  double? _previewAt;

  int? _pointer;
  Offset _start = Offset.zero;
  int _target = 0; // 0 stage, 1 enter, 2 header
  VelocityTracker? _velocity;

  @override
  void initState() {
    super.initState();
    if (!PetRockResources.ready) {
      PetRockResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    art.dispose();
    _frame.value++;
  }

  @override
  void didChangeDependencies() {
    if (!_configured) {
      _configured = true;
      engine.reducedMotion = MediaQuery.disableAnimationsOf(context);
      engine.setAutoPlay(widget.autoPlay && !engine.reducedMotion);
    }
    super.didChangeDependencies();
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.reducedMotion = reduced;
    engine.setAutoPlay(widget.autoPlay && !reduced);
  }

  @override
  void didUpdateWidget(PetRockCarousel old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) {
      engine.setAutoPlay(widget.autoPlay && !reducedMotion);
      wake();
    }
    _frame.value++;
  }

  @override
  bool get moving => widget.previewTime == null && engine.busy;

  @override
  void onTick(double now, double dt) {
    engine.step(dt <= 0 ? 1 / 60 : math.min(dt, .064));
    _frame.value++;
    // The semantics swap Enter for the header button.
    if (engine.inCarousel != _semanticsInCarousel)
      setState(() => _semanticsInCarousel = engine.inCarousel);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    art.dispose();
    _frame.dispose();
    super.dispose();
  }

  /// The film frozen at [t]: one silent loop first, so t = 0 is the state every later loop starts on.
  PetRockEngine _previewEngine(double t, PetRockLayout l) {
    final e = PetRockEngine()
      ..reducedMotion = false
      ..layout = l
      ..setAutoPlay(true);
    final steps = ((_M.loop + t % _M.loop) * 60).round();
    for (var i = 0; i < steps; i++) {
      e.step(1 / 60);
    }
    return e;
  }

  PetRockEngine get shown {
    final t = widget.previewTime, l = layout;
    if (t == null || l == null) return engine;
    if (_previewAt != t || !identical(_previewLayout, l)) {
      _previewAt = t;
      _previewLayout = l;
      _preview = _previewEngine(t, l);
    }
    return _preview!;
  }

  PetRockEngine? _preview;
  PetRockLayout? _previewLayout;

  static double _letterWidth(String c) {
    final p = TextPainter(
      text: TextSpan(text: c, style: _titleStyle),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  (List<double>, double) titleCentres(double width) {
    const gap = _M.titleRock + 6;
    final widths = [for (final c in _letters) _letterWidth(c)];
    var x = (width - (widths.reduce((a, b) => a + b) + gap)) / 2;
    final centres = <double>[];
    var gapCentre = 0.0;
    for (var k = 0; k < widths.length; k++) {
      if (k == 3) {
        gapCentre = x + gap / 2;
        x += gap;
      }
      centres.add(x + widths[k] / 2);
      x += widths[k];
    }
    return (centres, gapCentre);
  }

  List<double> centres = const [];

  Rect enterRect(PetRockLayout l) =>
      Rect.fromLTWH(22, l.height - insets.bottom - 14 - 50, l.width - 44, 50);

  Rect headerRect(PetRockLayout l) {
    final p = textPainter(
      'PET ROCK',
      _helvetica(13, _ink, FontWeight.w600, kerning: 3),
    );
    return Rect.fromLTWH(
      (l.width - p.width) / 2 - 12,
      insets.top + 8 - 12,
      p.width + 24,
      p.height + 24,
    );
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    if (!engine.inCarousel && enterRect(l).contains(e.localPosition)) {
      _target = 1;
      pressed = true;
    } else if (engine.inCarousel && headerRect(l).contains(e.localPosition)) {
      _target = 2;
    } else {
      _target = 0;
      engine.touchDown(e.timeStamp.inMicroseconds / 1e6);
      _velocity = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.localPosition);
    }
    wake();
    _frame.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (_target == 1) {
      final inside = enterRect(layout!).inflate(20).contains(e.localPosition);
      if (inside != pressed) {
        pressed = inside;
        _frame.value++;
      }
      return;
    }
    if (_target != 0) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _start;
    engine.touchMoved(d.dx, d.dy);
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final l = layout!;
    if (_target == 1) {
      if (pressed && e is PointerUpEvent) engine.enterPressed();
      pressed = false;
    } else if (_target == 2) {
      if (e is PointerUpEvent &&
          headerRect(l).inflate(20).contains(e.localPosition))
        engine.titlePressed();
    } else if (e is PointerUpEvent) {
      final v = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
      engine.touchEnded(
        e.timeStamp.inMicroseconds / 1e6,
        e.localPosition.dx,
        e.localPosition.dy,
        v,
      );
    } else {
      engine.touchCancelled();
    }
    _velocity = null;
    wake();
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    insets = media.padding;
    dpr = media.devicePixelRatio;
    return ColoredBox(
      color: const Color(0xFFEDEAE4),
      child: LayoutBuilder(
        builder: (context, box) {
          final (c, gapX) = titleCentres(box.maxWidth);
          centres = c;
          final old = layout;
          if (old == null ||
              old.width != box.maxWidth ||
              old.height != box.maxHeight ||
              old.titleX != gapX) {
            layout = PetRockLayout(box.maxWidth, box.maxHeight, gapX);
            engine.layout = layout!;
          }
          final l = layout!;
          return Semantics(
            container: true,
            label: 'Pet rocks: ${petRocks.map((r) => r.name).join(', ')}',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _PetRockPainter(this, _frame)),
                  ),
                  if (!engine.inCarousel)
                    Positioned.fromRect(
                      rect: enterRect(l),
                      child: Semantics(
                        container: true,
                        button: true,
                        label: 'Enter',
                        onTap: () {
                          if (widget.previewTime != null) return;
                          engine.enterPressed();
                          wake();
                          setState(() {});
                        },
                        child: const SizedBox.expand(),
                      ),
                    )
                  else
                    Positioned.fromRect(
                      rect: headerRect(l),
                      child: Semantics(
                        container: true,
                        button: true,
                        label: 'Back to the title',
                        onTap: () {
                          engine.titlePressed();
                          wake();
                          setState(() {});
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
    );
  }
}

class _PetRockPainter extends CustomPainter {
  _PetRockPainter(this.s, Listenable frame) : super(repaint: frame);
  final _PetRockCarouselState s;

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final e = s.shown;
    final reduced = s.reducedMotion && s.widget.previewTime == null;
    final w = l.width, h = l.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), const [
          _paperTop,
          _paperBottom,
        ]),
    );
    if (PetRockResources.ready) {
      s.art.prepare(s.dpr * l.big / 200);
      for (var i = 0; i < petRocks.length; i++) {
        s.art.drawRock(canvas, i, e, l, reduced);
      }
    }
    final top = s.insets.top, bottom = h - s.insets.bottom;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, top + 130),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, top + 34),
          Offset(0, top + 130),
          [_paperTop, _paperTop.withValues(alpha: 0)],
        ),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, bottom - 130, w, s.insets.bottom + 130),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, bottom - 130),
          Offset(0, bottom - 40),
          [_paperBottom.withValues(alpha: 0), _paperBottom],
        ),
    );

    final intro = e.intro.value;
    final introE = _M.clamp(intro, 0, 1);
    final chrome = _M.clamp((intro - .5) * 2, 0, 1);

    // The title: PET, the gap the little rock sits in, ROCK.
    final titleAlpha = 1 - _M.clamp(intro * 2, 0, 1);
    if (titleAlpha > 0) {
      for (var k = 0; k < _letters.length; k++) {
        final p = _M.clamp((intro - _rank[k] * _M.splitLag) / .62, 0, 1);
        final a = titleAlpha * (1 - _M.clamp(p * 1.5, 0, 1));
        if (a <= 0) continue;
        final painter = textPainter(_letters[k], _titleStyle);
        final dx = reduced
            ? 0.0
            : _side[k] * p * p * (_M.split + _rank[k] * 18);
        final at = Offset(
          s.centres[k] + dx - painter.width / 2,
          l.titleY - 1.4 - painter.height / 2,
        );
        paintGroup(
          canvas,
          at & painter.size,
          a,
          () => painter.paint(canvas, at),
        );
      }
    }

    // Enter.
    final enterAlpha = 1 - _M.clamp(introE * 2.2, 0, 1);
    if (enterAlpha > 0) {
      final r = s.enterRect(l).shift(Offset(0, reduced ? 0 : introE * 120));
      final scale =
          e.press.value * (s.pressed && s.widget.previewTime == null ? .97 : 1);
      paintGroup(canvas, r.inflate(2), enterAlpha, () {
        paintAbout(canvas, r.center, () {
          canvas.drawRRect(
            RRect.fromRectAndRadius(r, const Radius.circular(25)),
            Paint()..color = _ink,
          );
          final t = textPainter(
            'Enter',
            _helvetica(16, const Color(0xFFF4F1EA), FontWeight.w500),
          );
          t.paint(canvas, r.center - Offset(t.width / 2, t.height / 2));
        }, scale: scale);
      });
    }

    if (chrome > 0) {
      // Header.
      final header = textPainter(
        'PET ROCK',
        _helvetica(13, _ink, FontWeight.w600, kerning: 3),
      );
      final hp = Offset((w - header.width) / 2, s.insets.top + 8);
      paintGroup(
        canvas,
        hp & header.size,
        chrome,
        () => header.paint(canvas, hp),
      );

      // Caption and the count.
      final base = h - s.insets.bottom - 22;
      final count = textPainter(
        '${(e.focus + 1).toString().padLeft(2, '0')} / ${petRocks.length.toString().padLeft(2, '0')}',
        _helvetica(13, _muted, FontWeight.w500, tabular: true),
      );
      final countAt = Offset(w - 24 - count.width, base - count.height);
      paintGroup(
        canvas,
        countAt & count.size,
        chrome,
        () => count.paint(canvas, countAt),
      );
      final old = e.oldCaption;
      if (old != null) {
        final t = _M.clamp((e.elapsed - old.at) / _M.captionOut, 0, 1);
        if (t < 1)
          _captionLine(canvas, old, chrome * (1 - _M.inOutQuad(t)), base);
      }
      final now = e.caption;
      final t = now.at < 0
          ? 1.0
          : _M.clamp((e.elapsed - now.at) / _M.captionIn, 0, 1);
      _captionLine(canvas, now, chrome * _M.inOutQuad(t), base);
    }
  }

  void _captionLine(
    Canvas canvas,
    PetRockCaption c,
    double alpha,
    double bottom,
  ) {
    if (alpha <= 0) return;
    final name = textPainter(
      petRocks[c.focus].name,
      _helvetica(22, _ink, FontWeight.w600, kerning: -.3),
    );
    final mood = textPainter(
      _M.moods[c.face],
      _helvetica(14, _muted, FontWeight.w400),
    );
    final top = bottom - mood.height - 2 - name.height;
    final bounds = Rect.fromLTWH(
      24,
      top,
      math.max(name.width, mood.width),
      bottom - top,
    );
    paintGroup(canvas, bounds, alpha, () {
      name.paint(canvas, Offset(24, top));
      mood.paint(canvas, Offset(24, bottom - mood.height));
    });
  }

  @override
  bool shouldRepaint(_PetRockPainter old) => false;
}
