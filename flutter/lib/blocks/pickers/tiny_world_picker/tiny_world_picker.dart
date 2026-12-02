import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = TinyWorldPickerMotion;
typedef _W = TinyWorldPickerWorld;

/// The world shader, loaded once.
abstract final class TinyWorldPickerResources {
  static ui.FragmentProgram? world;
  static Future<void>? _load;
  static bool get ready => world != null;

  static Future<void> load() => _load ??= () async {
    world = await ui.FragmentProgram.fromAsset(
      'lib/blocks/pickers/tiny_world_picker/world.frag',
    );
  }();
}

/// Tiny World Picker: a game's world select. One ray-marched toy planet turns in the middle of a
/// teal night (Cloud Nest, Kart Loop, Bun Summit, Old Arena), morphing into the next with a squash and
/// a wobble, under a HUD of level, energy, coins and stars, with the world's name, status, stats and a
/// yellow call to action below.
///
/// [autoPlay]: a 9 s loop through the four worlds. A horizontal drag scrubs the morph (62 % of the width
/// a world) and a release commits past 42 % or on a fling; a tap squashes the planet; the dots jump to
/// a world. 3.5 s after the last touch the script takes over from the world shown. Haptics as in the
/// Swift build; its sounds are not played here. Reduce Motion: the first world, still.
class TinyWorldPicker extends StatefulWidget {
  const TinyWorldPicker({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<TinyWorldPicker> createState() => _TinyWorldPickerState();
}

class _TinyWorldPickerState extends State<TinyWorldPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final clock = TinyWorldPickerClock();
  final _preview = TinyWorldPickerFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _TinyWorldPickerPainter(this, _repaint);
  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;
  double _dpr = 3;
  int _shown = -1;

  // touch
  int? _pointer;
  Offset _start = Offset.zero, _origin = Offset.zero;
  Duration _startAt = Duration.zero;
  int _pan = 0; // 0 possible, 1 began, 2 failed, 3 a button
  int _button = -1;
  VelocityTracker? _velocity;

  TinyWorldPickerFrame get frame =>
      widget.previewTime != null ? _preview : clock.frame;

  double get cy => (_size.height * .47).roundToDouble();

  @override
  void initState() {
    super.initState();
    clock.onHaptic = (kind) {
      if (kind == 0) {
        HapticFeedback.selectionClick();
      } else if (kind == 1) {
        HapticFeedback.lightImpact();
      } else {
        HapticFeedback.mediumImpact();
      }
    };
    _syncPreview();
    if (!TinyWorldPickerResources.ready) {
      TinyWorldPickerResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  void _syncPreview() {
    final p = widget.previewTime;
    if (p != null) _M.at(p, _preview);
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || !clock.settled);

  @override
  void didUpdateWidget(TinyWorldPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPreview();
    _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    clock.sample(dt, widget.autoPlay, reducedMotion);
    _present();
  }

  void _present() {
    final i = frame.cur;
    if (i != _shown && mounted) setState(() => _shown = i);
    _repaint.value++;
  }

  @override
  void dispose() {
    _painter.dispose();
    _repaint.dispose();
    super.dispose();
  }

  // MARK: touch

  /// The controls over the pan area, in Swift's order: snapshot, rewards, map, info, collection,
  /// the call to action; then the four dots (6...9).
  Rect _control(int i) {
    final w = _size.width, h = _size.height, by = h - _insets.bottom - 68;
    return switch (i) {
      0 => Rect.fromLTWH(w - 60, cy - 176, 44, 44),
      1 => Rect.fromLTWH(w - 60, cy - 120, 44, 44),
      2 => Rect.fromLTWH(w - 60, cy - 64, 44, 44),
      3 => Rect.fromLTWH(16, by + 2, 52, 52),
      4 => Rect.fromLTWH(w - 68, by + 2, 52, 52),
      5 => Rect.fromLTWH(80, by, w - 160, 56),
      _ => Rect.fromCenter(
        center: Offset(w / 2 - 45 + (i - 6) * 30, cy + 274),
        width: 30,
        height: 44,
      ),
    };
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition;
    for (var i = 0; i < 10; i++) {
      if (_control(i).contains(p)) {
        _pointer = e.pointer;
        _pan = 3;
        _button = i;
        if (i < 6) clock.pressed = i;
        _present();
        wake();
        return;
      }
    }
    if ((p.dy - cy).abs() > 170) return;
    _pointer = e.pointer;
    _start = p;
    _startAt = e.timeStamp;
    _pan = 0;
    _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    clock.begin();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition;
    if (_pan == 3) {
      final inside = _control(_button).inflate(20).contains(p);
      final pressed = inside && _button < 6 ? _button : -1;
      if (pressed != clock.pressed) {
        clock.pressed = pressed;
        _present();
      }
      return;
    }
    _velocity?.addPosition(e.timeStamp, p);
    if (_pan == 0) {
      final t = p - _start;
      if (t.dy.abs() > 24) {
        _pan = 2;
      } else if (t.dx.abs() > 8) {
        _pan = 1;
        _origin = p;
        clock.startDrag();
      }
    }
    if (_pan == 1) {
      clock.update(p.dx - _origin.dx, _size.width, reducedMotion);
      _present();
      wake();
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final cancelled = e is PointerCancelEvent;
    if (_pan == 3) {
      final hit = _control(_button).inflate(20).contains(e.localPosition);
      clock.pressed = -1;
      if (!cancelled && hit && _button >= 6) clock.goTo(_button - 6);
      if (!cancelled && hit && _button < 6) HapticFeedback.lightImpact();
      _button = -1;
    } else if (_pan == 1) {
      final v = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
      clock.end(cancelled ? 0 : v, _size.width, reducedMotion);
    } else if (!cancelled && (e.timeStamp - _startAt).inMilliseconds <= 260) {
      clock.tap(reducedMotion);
    }
    _present();
    wake();
  }

  void _step(int d) {
    final i = frame.cur + d;
    if (i < 0 || i > 3) return;
    clock.goTo(i);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    _insets = MediaQuery.paddingOf(context);
    _dpr = MediaQuery.devicePixelRatioOf(context);
    final w = _W.all[frame.cur];
    final i = frame.cur;
    String value(int k) =>
        '${_W.all[k].name}, ${_W.all[k].status.toLowerCase()}, world ${k + 1} of 4';
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final width = _size.width;
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
                child: RepaintBoundary(
                  child: CustomPaint(painter: _painter, size: Size.infinite),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: cy - 170,
              width: width,
              height: 340,
              child: Semantics(
                container: true,
                label: 'World',
                value: value(i),
                hint:
                    'Drag sideways or swipe up and down with VoiceOver to pick another world',
                increasedValue: i < 3 ? value(i + 1) : null,
                decreasedValue: i > 0 ? value(i - 1) : null,
                onIncrease: i < 3 ? () => _step(1) : null,
                onDecrease: i > 0 ? () => _step(-1) : null,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fromRect(
              rect: _control(5),
              child: Semantics(
                container: true,
                button: true,
                label: '${w.cta}, ${w.name}',
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TinyWorldPickerPainter extends CustomPainter {
  _TinyWorldPickerPainter(this.state, Listenable repaint)
    : super(repaint: repaint) {
    PaintingBinding.instance.systemFonts.addListener(_drop);
  }

  final _TinyWorldPickerState state;

  static const _titan = 'TinyWorldPickerTitanOneRegular';
  static const _black = 'TinyWorldPickerNunitoBlack';
  static const _extra = 'TinyWorldPickerNunitoExtraBold';
  static const _ion = 'TinyWorldPickerIonicons';
  static const _mdi = 'TinyWorldPickerMaterialCommunityIcons';

  /// 70 stars from Swift's seeded generator: x, y, radius, phase, rate.
  static final Float64List _stars = () {
    var seed = 7;
    double rnd() {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    }

    final out = Float64List(70 * 5);
    for (var i = 0; i < 70; i++) {
      out[i * 5] = rnd();
      out[i * 5 + 1] = rnd();
      out[i * 5 + 2] = .6 + rnd() * 1.1;
      out[i * 5 + 3] = rnd() * 6.283;
      out[i * 5 + 4] = 1 + (rnd() * 3).floorToDouble();
    }
    return out;
  }();

  /// The stars' colour at 64 alpha steps (no Color per star and frame).
  static final List<Color> _starInk = List.generate(
    65,
    (i) => rgb(0xB6E4EC, i / 64),
  );

  ui.FragmentShader? _world;
  final _paint = Paint();
  final _fill = Paint();
  final _layer = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  ui.Picture? _sky, _chrome;
  Object? _key;
  int _haloKey = -1;
  Shader? _halo;
  final _crop = Path()..fillType = PathFillType.evenOdd;

  void _drop() {
    _sky?.dispose();
    _chrome?.dispose();
    _sky = _chrome = null;
  }

  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_drop);
    _drop();
  }

  static TextPainter _label(
    String s,
    String family,
    double size, {
    int ink = 0xFFFFFF,
    double alpha = 1,
    double spacing = 0,
    double? lineHeight,
  }) {
    final tabular =
        (family == _black || family == _extra) && (size == 13 || size == 14);
    return textPainter(
      s,
      TextStyle(
        fontFamily: family,
        fontSize: size,
        color: rgb(ink, alpha),
        letterSpacing: spacing,
        height: lineHeight == null ? null : lineHeight / size,
        leadingDistribution: TextLeadingDistribution.even,
        fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
      ),
    );
  }

  static TextPainter _icon(
    int code,
    double size, {
    int ink = 0xCFEFF4,
    double alpha = 1,
    bool material = false,
  }) => textPainter(
    String.fromCharCode(code),
    TextStyle(
      fontFamily: material ? _mdi : _ion,
      fontSize: size,
      color: rgb(ink, alpha),
      height: 1,
    ),
  );

  static void _center(Canvas c, TextPainter p, double x, double y) =>
      p.paint(c, Offset(x - p.width / 2, y - p.height / 2));

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final st = state;
    final f = st.frame;
    final w = size.width, h = size.height, cy = (h * .47).roundToDouble();
    final dpr = st._dpr;
    final key = (size, st._insets, dpr);
    if (_sky == null || _key != key) {
      _drop();
      _key = key;
      var rec = ui.PictureRecorder();
      Canvas(rec).drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, h),
            [rgb(0x163C49), rgb(0x0E2A34), rgb(0x081A21)],
            const [0, .5, 1],
          ),
      );
      _sky = rec.endRecording();
      rec = ui.PictureRecorder();
      _drawChrome(Canvas(rec), size, st._insets, dpr);
      _chrome = rec.endRecording();
    }
    canvas.drawPicture(_sky!);

    // The halo behind the world, its tint following the morph.
    final a = _W.all[f.cur].halo, b = _W.all[f.nxt].halo;
    final tint = _haloTint(a, b, f.m);
    if (tint != _haloKey) {
      _haloKey = tint;
      _halo = ui.Gradient.radial(Offset(w / 2, cy), w * .62, [
        Color(tint).withValues(alpha: .32),
        const Color.fromARGB(0, 18, 48, 58),
      ]);
    }
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = _halo;
    canvas.drawRect(Rect.fromLTWH(0, cy - 260, w, 520), _paint);
    _paint.shader = null;

    // Dust.
    for (var i = 0; i < 70; i++) {
      final s = i * 5;
      final o =
          .18 +
          .42 *
              (.5 +
                  .5 *
                      math.sin(
                        f.t * 2 * math.pi * _stars[s + 4] / _M.loop +
                            _stars[s + 3],
                      ));
      _fill.color = _starInk[(o * 64).round()];
      canvas.drawCircle(
        Offset(_stars[s] * w, _stars[s + 1] * h),
        _stars[s + 2],
        _fill,
      );
    }

    if (TinyWorldPickerResources.ready) _drawWorld(canvas, w, cy, dpr, f);
    _foreground(canvas, size, cy, f, st.clock.pressed);
  }

  static int _haloTint(int a, int b, double m) {
    final p = _M.smooth(.2, .8, m);
    int channel(int shift) {
      final x = ((a >> shift) & 255) / 255, y = ((b >> shift) & 255) / 255;
      return (math.pow(
                math.pow(x, 2.2) * (1 - p) + math.pow(y, 2.2) * p,
                1 / 2.2,
              ) *
              255)
          .round();
    }

    return 0xFF000000 | channel(16) << 16 | channel(8) << 8 | channel(0);
  }

  void _drawWorld(
    Canvas canvas,
    double w,
    double cy,
    double dpr,
    TinyWorldPickerFrame f,
  ) {
    final s = (w * .44).roundToDouble();
    final sh = _world ??= TinyWorldPickerResources.world!.fragmentShader();
    sh
      ..setFloat(0, w / 2)
      ..setFloat(1, cy)
      ..setFloat(2, s)
      ..setFloat(3, f.yaw)
      ..setFloat(4, f.cur.toDouble())
      ..setFloat(5, f.nxt.toDouble())
      ..setFloat(6, math.min(f.m, 1.03))
      ..setFloat(7, f.sq)
      ..setFloat(8, f.glow)
      ..setFloat(9, 1 / (s * dpr))
      ..setFloat(10, f.tm);
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..shader = sh;
    // The bounding sphere (radius 1.45 at 4.98 units, focal 4) never reaches past 1.25 s.
    final r = s * 1.25;
    final box = Rect.fromLTWH(
      0,
      cy - 250,
      w,
      500,
    ).intersect(Rect.fromCircle(center: Offset(w / 2, cy), radius: r));
    canvas.drawRect(box, _paint);
    _paint.shader = null;
  }

  /// The HUD, the side and bottom buttons and the call to action's face: drawn once per size.
  void _drawChrome(Canvas c, Size size, EdgeInsets insets, double scale) {
    final w = size.width, h = size.height, cy = (h * .47).roundToDouble();
    final top = insets.top, bottom = insets.bottom;
    final border = 2 / scale;
    final fill = Paint(), stroke = Paint()..style = PaintingStyle.stroke;
    RRect rr(Rect r, double radius) => RRect.fromRectAndRadius(
      r,
      Radius.circular(math.min(radius, r.shortestSide / 2)),
    );
    void glass(Rect r, double radius) {
      c.drawRRect(rr(r, radius), fill..color = rgb(0x071A21, .62));
      c.drawRRect(
        rr(r.deflate(border / 2), radius - border / 2),
        stroke
          ..color = rgb(0xA0E6F0, .16)
          ..strokeWidth = border,
      );
    }

    final hudY = top + 6;
    c.drawOval(Rect.fromLTWH(16, hudY, 42, 42), fill..color = rgb(0x0B2129));
    c.drawOval(
      Rect.fromLTWH(17.5, hudY + 1.5, 39, 39),
      stroke
        ..color = rgb(0xFFD84A)
        ..strokeWidth = 3,
    );
    _center(c, _label('20', _titan, 16), 37, hudY + 21.5);

    final energy = _label('17,963', _black, 14);
    final energyW = border * 2 + 20 + 14 + 64 + energy.width + 12;
    glass(Rect.fromLTWH(66, hudY + 5, energyW, 32), 16);
    final energyX = 66 + border + 10;
    _center(c, _icon(62230, 14, ink: 0xFFD84A), energyX + 7, hudY + 21);
    final track = Rect.fromLTWH(energyX + 20, hudY + 17, 64, 8);
    c.drawRRect(rr(track, 4), fill..color = const Color(0x1FFFFFFF));
    c.drawRRect(
      rr(Rect.fromLTWH(track.left, track.top, 64 * .72, 8), 4),
      fill..color = rgb(0xFFD84A),
    );
    energy.paint(c, Offset(track.right + 6, hudY + 21 - energy.height / 2));

    final coins = _label('13,401,935', _black, 14);
    final coinW = border * 2 + 24 + 16 + 6 + coins.width;
    glass(Rect.fromLTWH(w - 16 - coinW, hudY, coinW, 32), 16);
    final coinX = w - 16 - coinW + border + 12;
    c.drawOval(
      Rect.fromLTWH(coinX, hudY + 8, 16, 16),
      fill..color = rgb(0xFFC531),
    );
    c.drawOval(
      Rect.fromLTWH(coinX + 4.75, hudY + 12.75, 6.5, 6.5),
      stroke
        ..color = rgb(0xE39A12)
        ..strokeWidth = 1.5,
    );
    coins.paint(c, Offset(coinX + 22, hudY + 16 - coins.height / 2));

    final stars = _label('18,313', _black, 14);
    final maxStars = _label(' / 20,000', _extra, 14, ink: 0xCFEFF4, alpha: .55);
    final starsW = border * 2 + 24 + 13 + 6 + stars.width + maxStars.width;
    glass(Rect.fromLTWH(w - 16 - starsW, hudY + 40, starsW, 32), 16);
    final starsX = w - 16 - starsW + border + 12;
    _center(c, _icon(62869, 13, ink: 0xFFB84A), starsX + 6.5, hudY + 56);
    stars.paint(c, Offset(starsX + 19, hudY + 56 - stars.height / 2));
    maxStars.paint(
      c,
      Offset(starsX + 19 + stars.width, hudY + 56 - maxStars.height / 2),
    );

    const side = [61916, 62264, 62531];
    for (var i = 0; i < 3; i++) {
      final y = cy - 176 + i * 56;
      glass(Rect.fromLTWH(w - 60, y, 44, 44), 15);
      _center(c, _icon(side[i], 21), w - 38, y + 22);
    }
    final by = h - bottom - 12 - 56;
    glass(Rect.fromLTWH(16, by + 2, 52, 52), 18);
    glass(Rect.fromLTWH(w - 68, by + 2, 52, 52), 18);
    _center(c, _icon(62361, 24), 42, by + 28);
    _center(c, _icon(62294, 24), w - 42, by + 28);
    final cta = rr(Rect.fromLTWH(80, by, w - 160, 56), 28);
    c.drawRRect(cta, fill..color = rgb(0xFFD84A));
    c.save();
    c.clipRRect(cta);
    c.drawRect(
      Rect.fromLTWH(80, by + 52, w - 160, 4),
      fill..color = rgb(0xD9A21E),
    );
    c.restore();
    final badgeLabel = _label('2', _black, 11);
    final badgeW = math.max(20.0, badgeLabel.width + 14);
    final badge = Rect.fromLTWH(
      w - 11 - border - badgeW,
      by - 3 + border,
      badgeW,
      20,
    );
    c.drawRRect(rr(badge, 10), fill..color = rgb(0xFF5A4E));
    c.drawRRect(
      rr(badge.deflate(1), 9),
      stroke
        ..color = rgb(0x0B2129)
        ..strokeWidth = 2,
    );
    _center(c, badgeLabel, badge.center.dx, badge.center.dy);
  }

  void _foreground(
    Canvas c,
    Size size,
    double cy,
    TinyWorldPickerFrame f,
    int pressed,
  ) {
    final w = size.width, h = size.height;
    final bottom = state._insets.bottom;
    final by = h - bottom - 68;
    if (pressed >= 0 && pressed < 6) {
      final rect = state._control(pressed);
      final crop = pressed == 4 ? rect.inflate(6) : rect;
      _crop
        ..reset()
        ..addRect(Offset.zero & size)
        ..addRect(crop);
      c.save();
      c.clipPath(_crop);
      c.drawPicture(_chrome!);
      c.restore();
      c.save();
      c.translate(rect.center.dx, rect.center.dy);
      c.scale(.96);
      c.translate(-rect.center.dx, -rect.center.dy);
      c.clipRect(crop);
      c.drawPicture(_chrome!);
      c.restore();
    } else {
      c.drawPicture(_chrome!);
    }

    final s = math.sin(math.pi * _M.clamp(f.m));
    final bob = math.sin(f.t * 2 * math.pi * 2 / _M.loop) * 2.5 - s * 6;
    final dpr = state._dpr;
    c.save();
    c.translate(w / 2, cy - 156 + bob);
    c.scale(1 - .12 * s);
    c.drawRRect(
      RRect.fromLTRBR(-22, -22, 22, 22, const Radius.circular(14)),
      _fill..color = const Color(0x24FFFFFF),
    );
    final px = 1 / dpr;
    c.drawRRect(
      RRect.fromLTRBR(
        -22 + px,
        -22 + px,
        22 - px,
        22 - px,
        Radius.circular(14 - px),
      ),
      _stroke
        ..color = rgb(0xA0E6F0, .16)
        ..strokeWidth = 2 * px,
    );
    for (var i = 0; i < 4; i++) {
      final vis = _M.visibility(i, f);
      if (vis <= .0001) continue;
      final g = _icon(_W.all[i].glyph, 24, ink: 0xFFFFFF, material: true);
      _alpha(c, Rect.fromLTRB(-16, -16, 16, 16), vis);
      _center(c, g, 0, 0);
      if (vis < .999) c.restore();
    }
    c.restore();

    for (var i = 0; i < 4; i++) {
      final wd = _W.all[i];
      final v = _M.labelVisibility(i, f), vis = _M.visibility(i, f);
      if (v > .0001) {
        final incoming = i == f.nxt && f.nxt != f.cur;
        final oy = cy + 180 + (1 - v) * (incoming ? 10 : -8);
        _alpha(c, Rect.fromLTWH(0, oy - 60, w, 110), v);
        c.save();
        c.translate(w / 2, oy);
        c.scale(.96 + .04 * v);
        final title = _label(wd.name, _titan, 32, lineHeight: 38);
        final shadow = _label(
          wd.name,
          _titan,
          32,
          ink: 0x000000,
          alpha: .25,
          lineHeight: 38,
        );
        _center(c, shadow, 0, -21 + 2);
        _center(c, title, 0, -21);
        final tint = wd.done ? 0x6BDC74 : (i == 2 ? 0xFFC14D : 0x7FE6F5);
        final status = _label(wd.status, _black, 12, ink: tint, spacing: 1.4);
        final statusW = status.width + 24 + 3 + (wd.done ? 20 : 0);
        final rect = Rect.fromLTWH(-statusW / 2, 8, statusW, 28);
        c.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(14)),
          _fill..color = rgb(tint, 31 / 255),
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            rect.deflate(.75),
            const Radius.circular(13.25),
          ),
          _stroke
            ..color = rgb(tint, 136 / 255)
            ..strokeWidth = 1.5,
        );
        if (wd.done) {
          _center(c, _icon(61982, 14, ink: tint), -statusW / 2 + 13.5 + 7, 22);
        }
        _center(c, status, wd.done ? 10 : 0, 22);
        c.restore();
        if (v < .999) c.restore();

        // Stats.
        final y = cy + 236 + (1 - v) * 6;
        _alpha(c, Rect.fromLTWH(0, y - 12, w, 24), v);
        var total = 36.0;
        for (final s in wd.stats) {
          total += _label(s, _extra, 13, ink: 0xCFEFF4, alpha: .78).width + 19;
        }
        var x = (w - total) / 2;
        const icons = [62942, 61985, 62264];
        for (var k = 0; k < 3; k++) {
          final label = _label(
            wd.stats[k],
            _extra,
            13,
            ink: 0xCFEFF4,
            alpha: .78,
          );
          _center(c, _icon(icons[k], 14, ink: 0xCFEFF4, alpha: .62), x + 7, y);
          _center(c, label, x + 19 + label.width / 2, y);
          x += 19 + label.width + 18;
        }
        if (v < .999) c.restore();

        // The call to action's words.
        final cy2 = h - bottom - 42 + (1 - v) * 6;
        _alpha(c, Rect.fromLTWH(80, cy2 - 20, w - 160, 40), v);
        c.save();
        if (pressed == 5) {
          c.translate(w / 2, by + 28);
          c.scale(.96);
          c.translate(-w / 2, -by - 28);
        }
        _center(
          c,
          _label(wd.cta, _black, 18, ink: 0x2A1E05, spacing: .2),
          w / 2,
          cy2,
        );
        c.restore();
        if (v < .999) c.restore();
      }
      final dotW = 7 + 15 * vis;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w / 2 - 45 + i * 30, cy + 274),
            width: dotW,
            height: 7,
          ),
          const Radius.circular(3.5),
        ),
        _fill..color = rgb(0xCFEFF4, .35 + .65 * vis),
      );
    }
  }

  /// Opens a layer at [alpha] when 0 < alpha < 1 (close it with `restore` when alpha < .999).
  void _alpha(Canvas c, Rect bounds, double alpha) {
    if (alpha >= .999) return;
    c.saveLayer(
      bounds,
      _layer..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0)),
    );
  }

  @override
  bool shouldRepaint(covariant _TinyWorldPickerPainter oldDelegate) => false;
}
