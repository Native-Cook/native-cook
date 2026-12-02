import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'driver.dart';
import 'motion.dart';

typedef _M = CardVacuumSealMotion;

/// A dark bank "Cards" screen whose card is vacuum-sealed in clear film: the loop drapes a sheet over it,
/// draws the air out along a contact front and locks it (Protect Card → Protected). Hold the Protect tile to
/// seal or unseal it, squeeze the film over the card with a finger, or press the sealed film for a dimple.
/// The film is one fragment shader over a snapshot of the card. Sounds of the Swift build are left out.
class CardVacuumSeal extends StatefulWidget {
  const CardVacuumSeal({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [CardVacuumSealMotion.loop]).
  final double? previewTime;

  @override
  State<CardVacuumSeal> createState() => _CardVacuumSealState();
}

/// The screen's geometry: the 402-wide design scaled to the width, safe area kept (CardVacuumSealLayout).
class CardVacuumSealLayout {
  CardVacuumSealLayout(this.width, this.height, this.top, this.bottom);
  final double width, height, top, bottom;
  double get scale => width / 402;
  double get dy => math.max(top, 20) - 62 * scale;
  double y(double design) => dy + design * scale;
  double get contentHeight => math.max(height, y(825) + bottom);
  Rect get protectTile =>
      Rect.fromLTWH(145 * scale, y(367), 112 * scale, 112 * scale);
  Rect get card => Rect.fromLTWH(24 * scale, y(128), 354 * scale, 223 * scale);

  bool same(CardVacuumSealLayout o) =>
      o.width == width &&
      o.height == height &&
      o.top == top &&
      o.bottom == bottom;
}

class _CardVacuumSealState extends State<CardVacuumSeal>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = CardVacuumSealDriver();
  final _frame = ValueNotifier(0);
  late final _painter = _CardVacuumSealPainter(this, _frame);
  CardVacuumSealLayout? layout;
  double typeScale = 1, dpr = 1;
  int? _pointer;
  int _kind = -1;

  @override
  void initState() {
    super.initState();
    driver.onSealed = (_) {
      if (mounted) setState(() {});
    };
    _configure();
    if (!CardVacuumSealResources.ready) {
      CardVacuumSealResources.load().then((_) {
        if (!mounted) return;
        _painter.drop();
        _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.drop();
    _frame.value++;
  }

  void _configure() {
    driver.configure(autoPlay: widget.autoPlay, reduced: reducedMotion);
    final t = widget.previewTime;
    if (t != null) driver.pin(t);
  }

  @override
  void didUpdateWidget(CardVacuumSeal old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      _configure();
      wake();
      _frame.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) => _configure();

  @override
  bool get moving => widget.previewTime == null && driver.active;

  @override
  void onTick(double now, double dt) {
    driver.tick(dt);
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
    if (l.protectTile.contains(e.localPosition)) {
      _kind = 0;
      driver.beginHold();
      driver.moveHold(e.localPosition - l.protectTile.topLeft, l.scale);
    } else if (l.card.contains(e.localPosition)) {
      _kind = 1;
      driver.beginFilm((e.localPosition - l.card.topLeft) / l.scale);
    } else {
      return;
    }
    _pointer = e.pointer;
    wake();
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    if (_kind == 0) {
      driver.moveHold(e.localPosition - l.protectTile.topLeft, l.scale);
    } else {
      driver.moveFilm((e.localPosition - l.card.topLeft) / l.scale);
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    driver.end();
    wake();
  }

  void _toggle() {
    if (widget.previewTime != null) return;
    driver.toggleAccessible();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    typeScale = math.min(1.3, media.textScaler.scale(17) / 17);
    dpr = media.devicePixelRatio;
    return ColoredBox(
      color: const Color(0xFF0A0A0C),
      child: LayoutBuilder(
        builder: (context, box) {
          final next = CardVacuumSealLayout(
            box.maxWidth,
            box.maxHeight,
            media.padding.top,
            media.padding.bottom,
          );
          final l = layout != null && layout!.same(next)
              ? layout!
              : (layout = next);
          final content = SizedBox(
            width: l.width,
            height: l.contentHeight,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _painter)),
                  Positioned.fromRect(
                    rect: l.card,
                    child: Semantics(
                      container: true,
                      button: true,
                      toggled: driver.sealed,
                      label: driver.sealed
                          ? 'Halden card, North Studio, protected'
                          : 'Halden card, North Studio',
                      onTap: _toggle,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: l.protectTile,
                    child: Semantics(
                      container: true,
                      button: true,
                      toggled: driver.sealed,
                      label: 'Protect card',
                      hint:
                          'Seals the card so it cannot be used. Hold to watch the film tighten.',
                      onTap: _toggle,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          );
          return Semantics(
            label: 'Cards',
            hint:
                'Hold Protect card to seal the card in film; squeeze the film over the card.',
            child: l.contentHeight <= l.height
                ? content
                : SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: content,
                  ),
          );
        },
      ),
    );
  }
}

class _CardVacuumSealPainter extends CustomPainter {
  _CardVacuumSealPainter(this.state, Listenable frame) : super(repaint: frame);
  final _CardVacuumSealState state;
  ui.Picture? _page;
  Object? _pageKey;
  ui.Image? _map;
  double _mapK = 0;
  ui.FragmentShader? _shader;
  final _layer = Paint();
  final _film = Paint();

  void drop() {
    _page?.dispose();
    _page = null;
    _map?.dispose();
    _map = null;
  }

  ui.Picture _pagePicture(CardVacuumSealLayout l, double f) {
    final key = (
      l.width,
      l.contentHeight,
      l.dy,
      f,
      CardVacuumSealResources.ready,
    );
    if (_page != null && key == _pageKey) return _page!;
    _page?.dispose();
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.save();
    // The SVG user-space elliptical radial gradient starts at the physical page origin.
    c.scale(1, 1.15 / .95);
    c.drawRect(
      Rect.fromLTWH(0, 0, l.width, l.contentHeight),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          l.width * .95,
          const [Color(0x336B3FD8), Color(0x0F6B3FD8), Color(0x006B3FD8)],
          const [0, .45, 1],
        ),
    );
    c.restore();
    c.scale(l.scale);
    c.translate(0, l.dy / l.scale);
    CardVacuumSealArt.page(c, (l.contentHeight - l.dy) / l.scale, f, l.scale);
    _pageKey = key;
    return _page = recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    final d = state.driver, look = d.look, s = l.scale, f = state.typeScale;
    final page = _pagePicture(l, f);
    final layered = d.shown < 1;
    if (d.shown <= 0) return;
    if (layered) {
      canvas.saveLayer(
        Offset.zero & size,
        _layer..color = Color.fromRGBO(255, 255, 255, d.shown),
      );
    }
    canvas.drawPicture(page);
    canvas.save();
    canvas.scale(s);
    canvas.translate(0, l.dy / s);
    CardVacuumSealArt.tiles(canvas, look, d.label, state.reducedMotion, f);
    canvas.restore();

    final program = CardVacuumSealResources.program,
        crease = CardVacuumSealResources.crease;
    if (program != null && crease != null) {
      final mapK = (354 * s * state.dpr).ceilToDouble() / 354;
      if (_map == null || mapK != _mapK) {
        _map?.dispose();
        _map = cardVacuumSealCardMap(mapK);
        _mapK = mapK;
      }
      final map = _map!;
      final shader = _shader ??= program.fragmentShader();
      final az = _M.lightAzimuth + _M.lightDrift(d.ambient);
      var i = 0;
      void set(double v) => shader.setFloat(i++, v);
      set(map.width.toDouble());
      set(map.height.toDouble());
      set(1);
      set(s);
      set(217);
      set(211.5);
      set(177);
      set(111.5);
      set(16);
      set(6);
      set(14);
      set(look.p);
      set(look.puff);
      set(look.settle);
      set(look.glint);
      set(look.sweep);
      set(look.sweepK);
      set(az);
      set(d.dimple.dx + 40);
      set(d.dimple.dy + 100);
      set(d.dimpleK);
      set(d.finger.dx + 40);
      set(d.finger.dy + 100);
      set(d.fingerK);
      set(d.stretchV);
      set(_M.wrap(d.ambient) / 6);
      set(d.fadeV);
      set(mapK);
      set(d.seed);
      set(d.amp);
      set(d.extra);
      shader.setImageSampler(0, map, filterQuality: FilterQuality.low);
      shader.setImageSampler(1, crease, filterQuality: FilterQuality.low);
      canvas.save();
      canvas.translate(-16 * s, l.y(128) - 100 * s);
      _film.shader = shader;
      canvas.drawRect(Rect.fromLTWH(0, 0, 434 * s, 403 * s), _film);
      canvas.restore();
    }
    if (layered) canvas.restore();
  }

  @override
  bool shouldRepaint(_CardVacuumSealPainter old) => false;
}
