import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = DiscTrayPickerMetrics;

/// One disc: its name, its print (the first two colours blend corner to corner, the third and the
/// fourth are soft spots on it) and how strong its rainbow sheen is.
class DiscTrayPickerDisc {
  const DiscTrayPickerDisc(this.name, this.colors, this.sheen);
  final String name;
  final List<int> colors;
  final double sheen;

  static const samples = [
    DiscTrayPickerDisc('Olive Hours', [
      0x3a3716,
      0x16150a,
      0xd9b24a,
      0x6b5a1e,
    ], .7),
    DiscTrayPickerDisc('Crimson Static', [
      0x8f1020,
      0x14040a,
      0xf0364c,
      0x3a0a12,
    ], 1),
    DiscTrayPickerDisc('Rose Signal', [
      0xf7a8e0,
      0xd63fb8,
      0xffe1f6,
      0xb3279a,
    ], .55),
    DiscTrayPickerDisc('Ember Coast', [
      0xff5a1f,
      0xc81e0c,
      0xffa040,
      0x9c1408,
    ], .6),
    DiscTrayPickerDisc('Silver Tide', [
      0x2a2d34,
      0x0b0c0f,
      0xc9d0da,
      0x5a6170,
    ], .95),
    DiscTrayPickerDisc('Aqua Motel', [
      0x1a8f93,
      0x0a4b52,
      0xb5fff4,
      0x52d6cd,
    ], .65),
  ];
}

/// A disc player seen from above, over a grid of compact discs. Tapping a disc lifts it out of the
/// grid and flies it into the tray, where it grows to the well's size and turns under a rainbow
/// sheen that stays with the light; tapping another one swaps them in mid-air, and tapping the disc
/// in the tray sends it back to its place. The name of the loaded disc shows under the tray.
///
/// [autoPlay] loads three discs one after the other and empties the tray, in an 8 s loop. A tap
/// takes over; 2 s after the last one the tray empties and the loop restarts. Reduce Motion: no
/// loop, every change is a jump and the loaded disc does not turn.
class DiscTrayPicker extends StatefulWidget {
  const DiscTrayPicker({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSelect,
    this.onContinue,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the disc that goes into the tray, or null when the tray is emptied.
  final ValueChanged<int?>? onSelect;

  /// Called with the index of the loaded disc when the button is tapped.
  final ValueChanged<int?>? onContinue;

  static const double loop = DiscTrayPickerMetrics.loop;
  static const title = 'Welcome to Sidetrack',
      prompt = 'Choose a disc',
      action = 'Continue';

  @override
  State<DiscTrayPicker> createState() => DiscTrayPickerState();
}

class DiscTrayPickerState extends State<DiscTrayPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  static const discs = DiscTrayPickerDisc.samples;
  final _film = DiscTrayModel(discs.length, null);
  final _live = DiscTrayModel(discs.length, null);
  final _repaint = ValueNotifier(0);
  late final _painter = _TrayPainter(this, _repaint);

  double _t = 0, _lastTouch = -100, _shimmerShift = 0;
  bool _owned = false, _byHand = false, _seated = false;
  double? _resumedAt;
  int? _semanticLoaded;

  bool get _auto => widget.autoPlay && !reducedMotion;
  bool get _filming => widget.previewTime != null || !_owned && _auto;

  /// The model on screen, its clock, and the clock of the sheen's shimmer.
  DiscTrayModel get shown => _filming ? _film : _live;
  double get clock => _filming ? (widget.previewTime ?? _t) % _K.loop : now;
  double get shimmerTime => _filming
      ? clock + (widget.previewTime != null ? 0 : _shimmerShift)
      : now - _live.began;
  bool get owned => _owned;
  int? get loaded => shown.loaded;

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || _live.moving(now) || _resumedAt != null);

  @override
  void onReducedMotion(bool reduced) {
    if (!_owned || reduced) _live.reset(now, reduced: reduced);
    if (reduced) _owned = true;
    if (!reduced && !_auto) _owned = false;
    _t = 0;
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (_auto && !_owned) {
      _t = (_t + dt) % _K.loop;
      if (_K.loop - _t < 1e-9) _t = 0;
    } else if (_auto && _owned && now - _lastTouch >= _K.resumeAfter) {
      final at = _resumedAt;
      if (at == null) {
        // Quiet for 2 s: put the tray back the way it began and start over.
        _resumedAt = now;
        _byHand = false;
        _live.select(null, now);
      } else if (now - at >= _K.resumeRest) {
        _resumedAt = null;
        _owned = false;
        _t = 0;
        // The shimmer carries on where the finger left it.
        _shimmerShift = (now - _live.began) % _K.shimmerTime;
      }
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null || _auto && !_owned)
      _film.film((preview ?? _t) % _K.loop);
    final m = shown, c = clock;
    final l = m.loaded;
    final seated = l != null && m.flight[l].value(c) >= 1;
    if (seated && !_seated && _byHand && !_filming)
      HapticFeedback.lightImpact();
    _seated = seated;
    if (l != _semanticLoaded) {
      _semanticLoaded = l;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(DiscTrayPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _touch() {
    if (!_owned) {
      if (_auto) _live.copy(_film, now - _t);
      _owned = true;
    }
    _resumedAt = null;
    _byHand = true;
    _lastTouch = now;
    HapticFeedback.selectionClick();
  }

  /// A tap on disc [i]: into the tray, or back out of it when it is the one loaded.
  void pick(int i) {
    if (widget.previewTime != null) return;
    _touch();
    final next = _live.loaded == i ? null : i;
    if (next != _live.loaded) {
      _live.select(next, now);
      widget.onSelect?.call(next);
    }
    _present();
    wake();
  }

  void proceed() {
    if (widget.previewTime != null) return;
    _touch();
    _live.pressButton(now);
    widget.onContinue?.call(_live.loaded);
    _present();
    wake();
  }

  static Offset slot(int i) {
    const pitch = _K.disc + _K.gap;
    return Offset(
      _K.width / 2 + (i % 3 - 1) * pitch,
      _K.gridY + _K.disc / 2 + (i ~/ 3) * pitch,
    );
  }

  static const button = Rect.fromLTWH(
    _K.buttonX,
    _K.buttonY,
    _K.buttonW,
    _K.buttonH,
  );

  void _tap(Offset p) {
    if (widget.previewTime != null) return;
    final loaded = _owned ? _live.loaded : shown.loaded;
    if (button.inflate(6).contains(p)) {
      proceed();
    } else if (loaded != null &&
        (p - const Offset(_K.wellX, _K.wellY)).distance < _K.loaded / 2) {
      pick(loaded);
    } else {
      for (var i = 0; i < discs.length; i++) {
        if (i != loaded && (p - slot(i)).distance < _K.disc / 2 + _K.gap / 2) {
          pick(i);
          return;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _K.width,
    height: _K.height,
    child: Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _tap(d.localPosition),
            child: RepaintBoundary(child: CustomPaint(painter: _painter)),
          ),
        ),
        Positioned.fill(
          child: Semantics(
            label: DiscTrayPicker.title,
            explicitChildNodes: true,
            child: Stack(
              children: [
                for (var i = 0; i < discs.length; i++)
                  Positioned.fromRect(
                    rect: Rect.fromCircle(center: slot(i), radius: _K.disc / 2),
                    child: Semantics(
                      button: true,
                      selected: _semanticLoaded == i,
                      label: discs[i].name,
                      onTap: () => pick(i),
                      child: const SizedBox.expand(),
                    ),
                  ),
                Positioned.fromRect(
                  rect: button,
                  child: Semantics(
                    button: true,
                    label: DiscTrayPicker.action,
                    onTap: proceed,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _TrayPainter extends CustomPainter {
  _TrayPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final DiscTrayPickerState state;
  final _fill = Paint();
  final _line = Paint()..style = PaintingStyle.stroke;
  final _blur = Paint();
  final _layer = Paint();
  static final _shadows = <int, MaskFilter>{};

  static final _title = typeStyle(17, rgb(0x1a1a1a), weight: FontWeight.w700);
  static final _caption = typeStyle(13, rgb(0x8a8a8a), weight: FontWeight.w500);
  static final _action = typeStyle(15, rgb(0xFFFFFF), weight: FontWeight.w700);

  static const _trayBox = Rect.fromLTWH(
    (_K.width - _K.tray) / 2,
    _K.trayY,
    _K.tray,
    _K.tray,
  );
  static final _tray = RSuperellipse.fromRectAndRadius(
    _trayBox,
    const Radius.circular(_K.trayRadius),
  );
  static final _trayPaint = Paint()
    ..shader = ui.Gradient.linear(
      Offset(0, _trayBox.top),
      Offset(0, _trayBox.bottom),
      [rgb(0xe1e1e1), rgb(0xd5d5d5)],
    );
  static final _trayShadow = Paint()
    ..color = rgb(0, .1)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.5);
  static final _wellPaint = Paint()
    ..shader = ui.Gradient.radial(
      const Offset(_K.wellX, _K.wellY),
      _K.wellSize / 2,
      [rgb(0xbababa), rgb(0xb0b0b0)],
    );

  /// Per disc, in unit coordinates: the print's three fills, the sheen and the vignette.
  static final _prints = [
    for (final d in DiscTrayPickerDisc.samples)
      (
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(-.75, -.75),
            const Offset(.75, .75),
            [rgb(d.colors[0]), rgb(d.colors[1])],
          ),
        Paint()
          ..shader = ui.Gradient.radial(const Offset(.42, -.36), .8, [
            rgb(d.colors[2]),
            rgb(d.colors[2], 0),
          ]),
        Paint()
          ..shader = ui.Gradient.radial(const Offset(-.5, .45), .75, [
            rgb(d.colors[3]),
            rgb(d.colors[3], 0),
          ]),
        Paint()
          ..shader = _sheen
          ..blendMode = BlendMode.screen
          ..color = Color.fromRGBO(255, 255, 255, d.sheen),
      ),
  ];
  static final _vignette = Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      [rgb(0, 0), rgb(0, 0), rgb(0, .22)],
      const [0, .7, 1],
    );

  /// Two opposite rainbow wedges and two faint white ones between them, clockwise from 3 o'clock.
  static final ui.Gradient _sheen = () {
    const clear = Color(0x00FFFFFF);
    const rainbow = [0xff2d55, 0xffd60a, 0x30d158, 0x40c8ff, 0x7d5cff];
    final colors = <Color>[clear], stops = <double>[0];
    void add(Color c, double at) {
      colors.add(c);
      stops.add(at);
    }

    for (final start in const [.07, .57]) {
      add(clear, start - .07);
      add(rgb(0xFFFFFF, .3), start - .02);
      add(clear, start + .03);
      add(clear, start + .1);
      for (var k = 0; k < rainbow.length; k++) {
        add(rgb(rainbow[k], .85), start + .13 + .03 * k);
      }
      add(clear, start + .29);
    }
    add(clear, 1);
    return ui.Gradient.sweep(Offset.zero, colors, stops);
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final m = state.shown, now = state.clock;
    final t = textPainter(DiscTrayPicker.title, _title);
    t.paint(
      canvas,
      Offset(_K.width / 2 - t.width / 2, _K.titleY - t.height / 2),
    );

    // The tray.
    canvas.drawRSuperellipse(_tray.shift(const Offset(0, 10)), _trayShadow);
    canvas.drawRSuperellipse(_tray, _trayPaint);
    const well = Offset(_K.wellX, _K.wellY), r = _K.wellSize / 2;
    canvas.drawCircle(well, r, _wellPaint);
    canvas.drawCircle(
      well,
      r - 1.5,
      _line
        ..strokeWidth = 3
        ..color = rgb(0xc6c6c6),
    );
    canvas.drawCircle(
      well,
      r - 3.5,
      _line
        ..strokeWidth = 1
        ..color = rgb(0, .05),
    );
    canvas.drawCircle(well, 5, _fill..color = rgb(0x9c9c9c));

    // The prompt and the discs' names share one line; the one that applies is the one that shows.
    for (var k = 0; k < m.shown.length; k++) {
      final shown = m.shown[k].value(now);
      if (shown <= .01) continue;
      final p = textPainter(
        k == 0 ? DiscTrayPicker.prompt : DiscTrayPickerDisc.samples[k - 1].name,
        _caption,
      );
      final at = Offset(
        _K.width / 2 - p.width / 2,
        _K.captionY + _K.captionShift * (1 - shown) - p.height / 2,
      );
      if (shown < .999) {
        canvas.saveLayer(
          at & p.size,
          _layer..color = Color.fromRGBO(255, 255, 255, shown),
        );
        p.paint(canvas, at);
        canvas.restore();
      } else {
        p.paint(canvas, at);
      }
    }

    for (var i = 0; i < m.count; i++) {
      canvas.drawCircle(
        DiscTrayPickerState.slot(i),
        _K.disc / 2,
        _fill..color = rgb(0xe6e6e6),
      );
    }
    for (final i in m.order) {
      _disc(canvas, m, i, now);
    }

    // The button.
    final press = m.button.value(now);
    const box = DiscTrayPickerState.button;
    canvas.save();
    canvas.translate(box.center.dx, box.center.dy);
    canvas.scale(1 - .04 * press);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: box.width,
          height: box.height,
        ),
        Radius.circular(box.height / 2),
      ),
      _fill..color = rgb(0x111111),
    );
    final a = textPainter(DiscTrayPicker.action, _action);
    a.paint(canvas, Offset(-a.width / 2, -a.height / 2));
    canvas.restore();
  }

  void _disc(Canvas canvas, DiscTrayModel m, int i, double now) {
    final disc = DiscTrayPickerDisc.samples[i];
    final way = m.flight[i].value(now);
    // Off the ground in the middle of the flight.
    final lift = math.sin(math.pi * clamp01(way));
    final from = DiscTrayPickerState.slot(i);
    // The path bows away from the middle column, so two discs swapping pass side by side.
    final side = from.dx < _K.width / 2 ? -1.0 : 1.0;
    final cx = from.dx + (_K.wellX - from.dx) * way + side * _K.bow * lift;
    final cy = from.dy + (_K.wellY - from.dy) * way;
    final size =
        (_K.disc + (_K.loaded - _K.disc) * way) *
        (1 - _K.dip * m.press[i].value(now)) *
        (1 + _K.swell * m.seat[i].value(now));
    final radius = size / 2;
    // The sheen belongs to the light: it shifts as the disc changes place, and shimmers a little at rest.
    final shimmer = state.reducedMotion
        ? 0.0
        : _K.shimmer *
              math.sin(
                2 * math.pi * (state.shimmerTime / _K.shimmerTime + i / 3),
              );
    final sheenAngle = _K.sheenTurn * way + shimmer * (1 - way);

    final sigma = (4 + 8 * lift + 3 * way) / 2;
    canvas.drawCircle(
      Offset(cx, cy + 3 + 10 * lift + 2 * way),
      radius - .5,
      _blur
        ..color = rgb(0, .2 + .08 * lift)
        ..maskFilter = _shadows[(sigma * 20).round()] ??= MaskFilter.blur(
          BlurStyle.normal,
          (sigma * 20).round() / 20,
        ),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      radius - .5,
      _fill..color = rgb(disc.colors[1]),
    );

    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(radius);
    canvas.save();
    canvas.clipPath(_unit);
    final (linear, spot1, spot2, sheen) = _prints[i];
    canvas.save();
    canvas.rotate(m.printAngle(i, now) * math.pi / 180);
    canvas.drawCircle(Offset.zero, 1, linear);
    canvas.drawCircle(Offset.zero, 1, spot1);
    canvas.drawCircle(Offset.zero, 1, spot2);
    canvas.drawOval(
      const Rect.fromLTWH(-.95, -.2, 1.3, 1.3),
      _line
        ..strokeWidth = .035
        ..color = rgb(0xFFFFFF, .16),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-.1, -1.05, 1, 1),
      _line
        ..strokeWidth = .05
        ..color = rgb(0, .14),
    );
    canvas.restore();
    canvas.save();
    canvas.rotate(sheenAngle * math.pi / 180);
    canvas.drawCircle(Offset.zero, 1, sheen);
    canvas.restore();
    canvas.drawCircle(Offset.zero, 1, _vignette);
    canvas.restore();
    canvas.drawCircle(
      Offset.zero,
      .985,
      _line
        ..strokeWidth = .02
        ..color = rgb(0xFFFFFF, .45),
    );
    // The hub: a white ring with a dark edge, a grey ring inside it and the hole.
    for (final (r, fill, edge, w) in _hub) {
      canvas.drawCircle(Offset.zero, r, _fill..color = fill);
      canvas.drawCircle(
        Offset.zero,
        r,
        _line
          ..strokeWidth = w
          ..color = edge,
      );
    }
    canvas.restore();
  }

  static final _unit = Path()..addOval(const Rect.fromLTWH(-1, -1, 2, 2));
  static final _hub = [
    (.32, rgb(0xf6f6f6), rgb(0x1e1e1e), .022),
    (.21, rgb(0xcfcfcf), rgb(0x8f8f8f), .016),
    (.105, rgb(0xa6a6a6), rgb(0x2a2a2a), .02),
  ];

  @override
  bool shouldRepaint(_TrayPainter old) => false;
}
