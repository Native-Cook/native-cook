import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'driver.dart';

const _dir = 'lib/blocks/cards/glass_orb_shelf';
const _bold = 'GlassOrbShelfInterBold';
const _semi = 'GlassOrbShelfInterSemiBold';
const _regular = 'GlassOrbShelfInterRegular';
const _page = 0x0D0E11, _card = 0x17181D, _ink = 0xF2F3F5;
const _body = 0xA4A7AF, _mute = 0x6C707A;

typedef _App = (String first, String rest, int tint, String body);
const _apps = <_App>[
  (
    'Non-fiction',
    'summaries',
    0x5DD39C,
    'Detailed outlines of popular non-fiction books, to learn a topic in ten minutes.',
  ),
  (
    'Travel',
    'bucket list',
    0x78B4FF,
    'Keep track of places you’ve been and dream of visiting, on beautiful cards.',
  ),
  (
    'Film photo',
    'studio',
    0x62D2DF,
    'Turn your photos into soft film shots with grain, light leaks and classic stocks.',
  ),
  (
    'Receipt to',
    'recipe',
    0xFF8A73,
    'Snap your grocery bill and get three recipes made from what you bought.',
  ),
];

/// The orb's shader, loaded once.
abstract final class GlassOrbShelfResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset('$_dir/glass_orb_shelf.frag');
  }
}

/// A dark "Featured" shelf of mini apps: one large glass orb holds a clay scene for the card under
/// it (a book, a globe, a film camera, a bowl before a receipt), and the scenes melt into each other
/// as the cards page. Drag the cards, tap beside them to page, tap the orb to pop and spin it.
/// The orb is one fragment shader (the Swift build's `colorEffect`).
class GlassOrbShelf extends StatefulWidget {
  const GlassOrbShelf({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [GlassOrbShelfMotion.loop]).
  final double? previewTime;

  @override
  State<GlassOrbShelf> createState() => _GlassOrbShelfState();
}

class _GlassOrbShelfState extends State<GlassOrbShelf>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = GlassOrbShelfDriver();
  final _frame = ValueNotifier(0);
  late final _painter = _GlassOrbShelfPainter(this, _frame);
  GlassOrbShelfLayout? layout;
  double fontScale = 1, dpr = 1;
  int _current = 0;
  int? _pointer;
  Offset _start = Offset.zero, _last = Offset.zero;
  Duration _lastStamp = Duration.zero;
  double _velocity = 0;

  @override
  void initState() {
    super.initState();
    _configure();
    if (!GlassOrbShelfResources.ready) {
      GlassOrbShelfResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.drop();
    _frame.value++;
  }

  void _configure() {
    driver.configure(
      auto: widget.autoPlay,
      reduce: reducedMotion,
      now: now,
      pinTime: widget.previewTime,
    );
    driver.frame(now);
    _current = driver.look.offset.round().clamp(0, 3);
  }

  @override
  void didUpdateWidget(GlassOrbShelf old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      _configure();
      wake();
      _frame.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    _configure();
    _frame.value++;
  }

  @override
  bool get moving => widget.previewTime == null && !reducedMotion;

  @override
  void onTick(double now, double dt) => _update();

  void _update() {
    final o = driver.frame(now).offset;
    final current = o.round().clamp(0, 3);
    if (current != _current) {
      final t = driver.time(now);
      if (!driver.isAuto(t)) HapticFeedback.selectionClick();
      _current = current;
      scheduleMicrotask(() {
        if (mounted) setState(() {});
      });
    }
    _frame.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.drop();
    _frame.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition;
    if (p.dy < l.stripTop || p.dy > l.stripBottom) return;
    _pointer = e.pointer;
    _start = _last = p;
    _lastStamp = e.timeStamp;
    _velocity = 0;
    driver.began(now);
    _update();
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    final p = e.localPosition;
    final dt = math.max(.001, (e.timeStamp - _lastStamp).inMicroseconds / 1e6);
    _velocity = (p.dx - _last.dx) / dt;
    _last = p;
    _lastStamp = e.timeStamp;
    driver.changed(now, p.dx - _start.dx, p.dy - _start.dy, l);
    _update();
  }

  void _up(PointerEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _pointer = null;
    final tapped = driver.ended(
      now,
      _velocity,
      e.localPosition.dx,
      e.localPosition.dy,
      l,
      cancelled: e is PointerCancelEvent,
    );
    if (tapped) HapticFeedback.lightImpact();
    _update();
    wake();
  }

  void _adjust(int direction) {
    if (widget.previewTime != null) return;
    driver.adjust(direction, now);
    _update();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    fontScale = math.min(1.3, media.textScaler.scale(17) / 17);
    dpr = media.devicePixelRatio;
    final app = _apps[_current];
    return ColoredBox(
      color: rgb(_page),
      child: LayoutBuilder(
        builder: (context, box) {
          final l =
              layout != null &&
                  layout!.w == box.maxWidth &&
                  layout!.headerTop == media.padding.top + 12
              ? layout!
              : (layout = GlassOrbShelfLayout(box.maxWidth, media.padding.top));
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRect(child: CustomPaint(painter: _painter)),
                ),
                Positioned(
                  left: 0,
                  top: l.headerTop,
                  width: l.w,
                  height: 44,
                  child: Semantics(
                    header: true,
                    label: 'Featured',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: l.stripTop,
                  width: l.w,
                  height: l.stripBottom - l.stripTop,
                  child: Semantics(
                    container: true,
                    label: '${app.$1} ${app.$2}. ${app.$4}',
                    hint: 'Swipe up or down with one finger to see other apps.',
                    value: 'App ${_current + 1} of 4',
                    increasedValue: 'App ${math.min(4, _current + 2)} of 4',
                    decreasedValue: 'App ${math.max(1, _current)} of 4',
                    onIncrease: () => _adjust(1),
                    onDecrease: () => _adjust(-1),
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

class _GlassOrbShelfPainter extends CustomPainter {
  _GlassOrbShelfPainter(this.state, Listenable frame) : super(repaint: frame);
  final _GlassOrbShelfState state;
  final _cards = <ui.Image>[];
  Object? _cardsKey;
  ui.FragmentShader? _shader;
  final _orb = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _dot = Paint();

  void drop() {
    for (final c in _cards) {
      c.dispose();
    }
    _cards.clear();
    _cardsKey = null;
  }

  static TextStyle _style(
    String family,
    double size,
    int color, {
    double? line,
    double kerning = 0,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: rgb(color),
    letterSpacing: kerning,
    height: line == null ? null : line / size,
    leadingDistribution: line == null ? null : TextLeadingDistribution.even,
  );

  /// GlassOrbShelfTheme.cardImage: the static card art, baked once per width, text scale and dpr.
  ui.Image _cardImage(_App app, double width, double fs, double dpr) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(dpr);
    final rr = RRect.fromRectAndRadius(
      Rect.fromLTWH(.5, .5, width - 1, 195),
      const Radius.circular(26),
    );
    c.drawRRect(rr, Paint()..color = rgb(_card));
    c.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .06),
    );
    final ts = math.min(fs, 1.2), bs = math.min(fs, 1.25);
    final titleLine = 26 * ts, bodyLine = 20 * bs;
    final titleStyle = _style(
      _semi,
      22 * ts,
      _ink,
      line: titleLine,
      kerning: -.45 * ts,
    );
    final title = TextPainter(
      text: TextSpan(
        style: titleStyle,
        children: [
          TextSpan(
            text: app.$1,
            style: TextStyle(color: rgb(app.$3)),
          ),
          TextSpan(text: ' ${app.$2}'),
        ],
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width - 42);
    title.paint(c, const Offset(21, 21));
    final titleH = title.computeLineMetrics().length * titleLine;
    final body = TextPainter(
      text: TextSpan(
        text: app.$4,
        style: _style(_regular, 15 * bs, _body, line: bodyLine),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 3,
    )..layout(maxWidth: width - 42);
    body.paint(c, Offset(21, 21 + titleH + 8));
    final open = TextPainter(
      text: TextSpan(text: 'Open', style: _style(_semi, 15 * fs, _page)),
      textDirection: TextDirection.ltr,
    )..layout();
    final pillW = open.width + 36;
    final pill = Rect.fromLTWH(width - 21 - pillW, 139, pillW, 36);
    c.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(18)),
      Paint()..color = rgb(_ink),
    );
    open.paint(c, pill.center - Offset(open.width / 2, open.height / 2));
    final meta = TextPainter(
      text: TextSpan(
        text: 'Mini app · Free',
        style: _style(_regular, 13 * fs, _mute),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    meta.paint(c, Offset(21, pill.center.dy - meta.height / 2));
    for (final p in [title, body, open, meta]) {
      p.dispose();
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync((width * dpr).ceil(), (196 * dpr).ceil());
    picture.dispose();
    return image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    final look = state.driver.look, fs = state.fontScale, dpr = state.dpr;
    final reduced = state.reducedMotion;
    final o = look.offset;

    // "Featured"
    final featured = textPainter(
      'Featured',
      TextStyle(
        fontFamily: _bold,
        fontSize: 28 * fs,
        letterSpacing: -.6 * fs,
        color: rgb(_ink),
      ),
    );
    featured.paint(canvas, Offset(24, l.headerTop));

    // The orb.
    final program = GlassOrbShelfResources.program;
    if (program != null) {
      final shader = _shader ??= program.fragmentShader();
      final frac = o - o.roundToDouble();
      final radius =
          l.orbR *
          (1 - .03 * math.sin(math.min(1, frac.abs() * 2) * math.pi * .5));
      final scene = reduced
          ? math.max(0.0, o).roundToDouble()
          : o.clamp(0.0, 3.0);
      var i = 0;
      void set(double v) => shader.setFloat(i++, v);
      set(l.orbX);
      set(l.orbY);
      set(radius);
      set(dpr);
      set(scene);
      set(look.spin);
      set(look.lean);
      set(.12 + look.lean * .3);
      set(look.pop);
      set(13 / 255);
      set(14 / 255);
      set(17 / 255);
      _orb.shader = shader;
      canvas.drawRect(
        Rect.fromLTWH(
          l.orbX - l.orbR * 1.3,
          l.orbY - l.orbR * 1.25,
          l.orbR * 2.6,
          l.orbR * 2.6,
        ),
        _orb,
      );
    }

    // The cards.
    final key = (l.cardW, fs, dpr);
    if (_cardsKey != key) {
      drop();
      for (final app in _apps) {
        _cards.add(_cardImage(app, l.cardW, fs, dpr));
      }
      _cardsKey = key;
    }
    final src = Rect.fromLTWH(
      0,
      0,
      _cards[0].width.toDouble(),
      _cards[0].height.toDouble(),
    );
    for (var i = 0; i < _cards.length; i++) {
      final d = i - o, k = math.min(1.0, d.abs());
      final cx = l.w / 2 + d * l.step;
      if (cx + l.cardW < 0 || cx - l.cardW > l.w) continue;
      final s = 1 - .06 * k;
      _image.color = Color.fromRGBO(255, 255, 255, 1 - .45 * k);
      canvas.drawImageRect(
        _cards[i],
        src,
        Rect.fromCenter(
          center: Offset(cx, l.cardTop + 98),
          width: l.cardW * s,
          height: 196 * s,
        ),
        _image,
      );
    }

    // The page dots.
    var width = 0.0;
    for (var i = 0; i < 4; i++) {
      width += 6 + 12 * math.max(0, 1 - (i - o).abs());
    }
    var x = (l.w - width - 18) / 2;
    for (var i = 0; i < 4; i++) {
      final k = math.max(0.0, 1 - (i - o).abs());
      final w = 6 + 12 * k;
      _dot.color = rgb(_ink, .35 + .65 * k);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, l.dotsTop, w, 6),
          const Radius.circular(3),
        ),
        _dot,
      );
      x += w + 6;
    }
  }

  @override
  bool shouldRepaint(_GlassOrbShelfPainter old) => false;
}
