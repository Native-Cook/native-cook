import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// The photo, the film program and the desk's grain tile, made once.
abstract final class FilmNegativeCardResources {
  static ui.Image? photo, grain;
  static ui.FragmentProgram? program;
  static Future<void>? _loading;

  static bool get ready => photo != null && program != null && grain != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    const dir = 'lib/blocks/cards/film_negative_card';
    program = await ui.FragmentProgram.fromAsset('$dir/strip.frag');
    final data = await rootBundle.load('$dir/assets/portrait.jpg');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    photo = (await codec.getNextFrame()).image;
    // A 128 px tile of seeded grain (the Swift tile's hash).
    const n = 128;
    final bytes = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final h = math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
        final v = ((h - h.floorToDouble()) * 255).clamp(0, 255).toInt();
        final i = (y * n + x) * 4;
        bytes
          ..[i] = v
          ..[i + 1] = v
          ..[i + 2] = v
          ..[i + 3] = 255;
      }
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: n,
      height: n,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    grain = (await (await descriptor.instantiateCodec()).getNextFrame()).image;
  }
}

abstract final class _C {
  static const bg = Color(0xFF16110F);
  static const ink = Color(0xFFF4EADB);
  static final mute = rgb(0xF4EADB, .58);
  static const accent = Color(0xFFF2A65A);
  static const edgeDark = Color.fromRGBO(58, 24, 8, .8);
  static const edgeLit = Color.fromRGBO(255, 226, 182, .82);
}

/// A photo-lab screen ("Darkroom Club, Roll 12, frame 7") with a strip of 35 mm colour negative on a
/// dark desk above a light table. Drag the strip onto the light: where it overlaps the lit panel the
/// negative turns into the positive photo (one fragment shader), the light's soft edge sweeping across
/// the frame; a loupe drifts over the face while it rests there. Release springs it to the light or
/// back to the desk, whichever the flick points at; 2 s after the last touch it eases back (0.9 s) and
/// the film starts again. [autoPlay] plays an 8 s loop; Reduce Motion rests it on the light.
class FilmNegativeCard extends StatefulWidget {
  const FilmNegativeCard({super.key, this.autoPlay = false, this.previewTime});

  static const loop = FncMotion.loop;
  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<FilmNegativeCard> createState() => FilmNegativeCardState();
}

class FilmNegativeCardState extends State<FilmNegativeCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _desk = ValueNotifier(0);
  final drive = FncDrive();
  final view = FncView();
  final _scratch = FncView();
  final _pose = FncPose();
  FncLayout? layout;
  ui.FragmentShader? _strip, _roll;
  bool pressed = false;
  int? _pointer;
  bool _onButton = false, _grabbed = false;
  Offset _down = Offset.zero;
  VelocityTracker? _tracker;

  bool get _preview => widget.previewTime != null;

  @override
  bool get moving =>
      !_preview &&
      !reducedMotion &&
      layout != null &&
      (widget.autoPlay || !drive.settled);

  @override
  void initState() {
    super.initState();
    drive.begin(0);
    if (!FilmNegativeCardResources.ready) {
      FilmNegativeCardResources.load().then((_) {
        if (!mounted) return;
        _frame.value++;
        _desk.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _frame.value++;
    _desk.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  void didUpdateWidget(FilmNegativeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) drive.begin(now);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _strip?.dispose();
    _roll?.dispose();
    _frame.dispose();
    _desk.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) => _frame.value++;

  /// The view to draw now (the film frozen at a time, or the drive).
  FncView viewFor(FncLayout l) {
    final t = widget.previewTime;
    if (t != null || reducedMotion) {
      FncMotion.pose(reducedMotion ? 3.02 : t! % FncMotion.loop, _pose);
      view
        ..y = l.restY + _pose.on * (l.onY - l.restY)
        ..x = 0
        ..lift = _pose.lift
        ..loupe = _pose.loupe
        ..loupeDx = _pose.loupeDx
        ..loupeDy = _pose.loupeDy;
      return view;
    }
    drive.view(now, l, widget.autoPlay, false, view);
    return view;
  }

  ui.FragmentShader? stripShader() =>
      _strip ??= FilmNegativeCardResources.program?.fragmentShader();
  ui.FragmentShader? rollShader() =>
      _roll ??= FilmNegativeCardResources.program?.fragmentShader();

  void _onDown(PointerDownEvent e) {
    final l = layout;
    if (l == null || _pointer != null || _preview) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _onButton = _FncArt.button(l).contains(e.localPosition);
    _grabbed = false;
    if (_onButton) {
      pressed = true;
      HapticFeedback.selectionClick();
      _frame.value++;
      return;
    }
    if (reducedMotion) return;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _grabbed = drive.grab(
      now,
      e.localPosition.dy,
      l,
      widget.autoPlay,
      _scratch,
    );
    if (_grabbed) {
      wake();
      _frame.value++;
    }
  }

  void _onMove(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    if (_onButton) {
      final inside = _FncArt.button(l).inflate(20).contains(e.localPosition);
      if (inside != pressed) {
        pressed = inside;
        _frame.value++;
      }
      return;
    }
    if (!_grabbed) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _down;
    if (drive.move(now, d.dx, d.dy, l)) HapticFeedback.selectionClick();
    _frame.value++;
  }

  void _onUp(PointerEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _pointer = null;
    if (_onButton) {
      _onButton = false;
      pressed = false;
      _frame.value++;
      return;
    }
    if (!_grabbed) return;
    _grabbed = false;
    final v = e is PointerUpEvent
        ? (_tracker?.getVelocity().pixelsPerSecond ?? Offset.zero)
        : Offset.zero;
    if (drive.release(now, v.dx, v.dy, l)) HapticFeedback.lightImpact();
    _tracker = null;
    wake();
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _C.bg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final l = FncLayout(
            size.width,
            size.height,
            padding.top,
            padding.bottom,
          );
          if (layout != l) {
            layout = l;
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
          final button = _FncArt.button(l);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _DeskPainter(this)),
                  ),
                ),
                Positioned.fill(
                  child: CustomPaint(painter: _MovingPainter(this)),
                ),
                Positioned(
                  left: 24,
                  top: l.top + 12,
                  width: l.w - 48,
                  height: _FncArt.headerHeight(),
                  child: Semantics(
                    container: true,
                    label:
                        'Darkroom Club, Roll 12, frame 7, LUMA 400, 36 exposures, developed Oct 14, f/2.8, 1/250 s, 50 mm',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: l.restY - 16,
                  width: l.w,
                  height: l.onY + l.stripH - l.restY + 32,
                  child: Semantics(
                    label:
                        'A strip of colour negative film. Drag it onto the light table to see it as a positive photo.',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned(
                  left: 24,
                  top: l.footerY,
                  width: button.left - 32,
                  height: FncLayout.footerH,
                  child: Semantics(
                    label: r'Lustre print, 4 × 6 in, $0.45, ready Thursday',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: button,
                  child: Semantics(
                    button: true,
                    label: 'Order print',
                    onTap: () {},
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

/// Text, the edge print and the fixed rects shared by the painters, the touch code and the tests.
abstract final class _FncArt {
  static TextStyle _t(
    double size,
    Color c,
    FontWeight w, {
    double kerning = 0,
    bool tabular = false,
  }) => typeStyle(size, c, weight: w, kerning: kerning, tabular: tabular);

  static TextPainter get club => textPainter(
    'DARKROOM CLUB',
    _t(12, _C.accent, FontWeight.w700, kerning: 2.2),
  );
  static TextPainter get title => textPainter(
    'Roll 12, frame 7',
    _t(30, _C.ink, FontWeight.w700, kerning: -.6),
  );
  static TextPainter get sub => textPainter(
    'LUMA 400 · 36 exposures · developed Oct 14',
    _t(14, _C.mute, FontWeight.w500),
  );
  static TextPainter get specs => textPainter(
    'f/2.8 · 1/250 s · 50 mm',
    _t(12, _C.mute, FontWeight.w500, tabular: true),
  );
  static TextPainter chip(String s) =>
      textPainter(s, _t(11, _C.ink, FontWeight.w700, kerning: 1.4));
  static TextPainter get price1 =>
      textPainter('Lustre print, 4 × 6 in', _t(13, _C.mute, FontWeight.w500));
  static TextPainter get price2 => textPainter(
    r'$0.45 · ready Thursday',
    _t(17, _C.ink, FontWeight.w600, tabular: true),
  );
  static TextPainter get order => textPainter(
    'Order print',
    _t(16, const Color(0xFF2B1608), FontWeight.w700),
  );
  static TextPainter edge(String s, Color c) =>
      textPainter(s, _t(7.5, c, FontWeight.w700));

  /// The chip row's top, from the header's top.
  static double chipRowTop() =>
      club.height + 4 + title.height + 2 + sub.height + 12;
  static double headerHeight() => chipRowTop() + 24;

  static Rect button(FncLayout l) {
    final w = order.width + 48;
    final right = 24 + l.w - 44;
    return Rect.fromLTWH(
      right - w,
      l.footerY + (FncLayout.footerH - 48) / 2,
      w,
      48,
    );
  }

  static void drawEdge(Canvas c, FncLayout l, bool roll, Color color) {
    final yTop = l.holeTop - l.holeH / 2 - 3.5,
        yBot = l.holeBottom + l.holeH / 2 + 9,
        f = l.frame;
    for (var i = -1; i <= 1; i++) {
      final x0 = f.left + i * (f.width + l.gap), n = 7 + i - (roll ? 4 : 0);
      paintBaseline(c, edge('LUMA 400', color), x0 + 6, yTop);
      paintBaseline(c, edge('$n', color), x0 + f.width * .64, yTop);
      paintBaseline(c, edge('$n', color), x0 + f.width * .12, yBot);
      paintBaseline(c, edge('${n}A', color), x0 + f.width * .58, yBot);
    }
  }

  static final _paint = Paint();

  /// The strip shader over (0, 0, stripW, stripH) in the strip's own space.
  static void drawStrip(
    Canvas c,
    ui.FragmentShader sh,
    FncLayout l,
    Rect light,
    double lx,
    double ly,
    double lr,
    double la,
    double sheen,
    bool roll,
  ) {
    final photo = FilmNegativeCardResources.photo!;
    var i = 0;
    void put(double v) => sh.setFloat(i++, v);
    put(photo.width.toDouble());
    put(photo.height.toDouble());
    put(0);
    put(0);
    put(l.stripW);
    put(l.stripH);
    put(l.frame.left);
    put(l.frame.top);
    put(l.frame.width);
    put(l.frame.height);
    put(l.gap);
    put(light.left);
    put(light.top);
    put(light.width);
    put(light.height);
    put(lx);
    put(ly);
    put(lr);
    put(la);
    put(l.pitch);
    put(l.holeW);
    put(l.holeH);
    put(l.phase);
    put(l.holeTop);
    put(l.holeBottom);
    put(sheen);
    put(roll ? 1 : 0);
    sh.setImageSampler(0, photo, filterQuality: ui.FilterQuality.low);
    c.drawRect(Rect.fromLTWH(0, 0, l.stripW, l.stripH), _paint..shader = sh);
  }
}

/// The desk, the light table, the rest of the roll, the header text and the footer's price: drawn
/// only when the layout, the resources or the fonts change.
class _DeskPainter extends CustomPainter {
  _DeskPainter(this.s) : super(repaint: s._desk);
  final FilmNegativeCardState s;

  @override
  void paint(Canvas c, Size size) {
    final l = s.layout;
    if (l == null) return;
    final w = l.w, h = l.h, t = l.table, p = l.panel, full = Offset.zero & size;
    c
      ..drawRect(
        full,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, h),
            const [Color(0xFF1C1512), Color(0xFF16110F), Color(0xFF110D0C)],
            const [0, .55, 1],
          ),
      )
      ..drawRect(
        full,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(w * .92, -20),
            w * .95,
            const [
              Color.fromRGBO(196, 74, 42, .22),
              Color.fromRGBO(150, 52, 32, .08),
              Color(0x00000000),
            ],
            const [0, .45, 1],
          ),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(t.left - 6, t.top - 4, t.width + 12, t.height + 14),
          const Radius.circular(22),
        ),
        Paint()
          ..color = const Color.fromRGBO(255, 214, 150, .24)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(t.translate(0, 14), const Radius.circular(18)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(t.translate(0, 1.5), const Radius.circular(18)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(t, const Radius.circular(18)),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, t.top),
            Offset(0, t.bottom),
            const [Color(0xFF4A4541), Color(0xFF2B2725), Color(0xFF38332F)],
            const [0, .5, 1],
          ),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(t.deflate(.5), const Radius.circular(17.5)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = ui.Gradient.linear(
            Offset(0, t.top),
            Offset(0, t.bottom),
            const [
              Color.fromRGBO(255, 244, 228, .30),
              Color.fromRGBO(255, 244, 228, .04),
              Color.fromRGBO(0, 0, 0, .35),
            ],
            const [0, .3, 1],
          ),
      );
    final panel = RRect.fromRectAndRadius(p, const Radius.circular(9));
    c
      ..drawRRect(
        panel,
        Paint()
          ..shader = ui.Gradient.radial(
            p.center,
            math.max(p.width, p.height) * .62,
            const [Color(0xFFFFFBF2), Color(0xFFFBF1DE), Color(0xFFEADCC2)],
            const [0, .6, 1],
          ),
      )
      ..save()
      ..clipRRect(panel);
    final grid = Path();
    for (var x = p.left + 12; x < p.right; x += 20) {
      grid
        ..moveTo(x, p.top)
        ..lineTo(x, p.bottom);
    }
    for (var y = p.top + 10; y < p.bottom; y += 20) {
      grid
        ..moveTo(p.left, y)
        ..lineTo(p.right, y);
    }
    c
      ..drawPath(
        grid,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6
          ..color = const Color.fromRGBO(150, 120, 80, .13),
      )
      ..drawRRect(
        panel,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color.fromRGBO(120, 90, 50, .16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..restore();
    final grain = FilmNegativeCardResources.grain;
    if (grain != null) {
      c.drawRect(
        full,
        Paint()
          ..shader = ImageShader(
            grain,
            TileMode.repeated,
            TileMode.repeated,
            Matrix4.diagonal3Values(.5, .5, 1).storage,
          )
          ..color = const Color.fromRGBO(0, 0, 0, .05)
          ..blendMode = BlendMode.overlay,
      );
    }
    c.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w / 2, h * .46),
          h * .72,
          const [
            Color(0x00000000),
            Color.fromRGBO(0, 0, 0, .12),
            Color.fromRGBO(0, 0, 0, .5),
          ],
          const [0, .6, 1],
        ),
    );

    // The rest of the roll, dimmed on the desk behind the strip.
    final roll = s.rollShader();
    if (roll != null && FilmNegativeCardResources.photo != null) {
      c
        ..save()
        ..translate(FncLayout.stripX + 6, l.restY - 10)
        ..rotate(-.022)
        ..scale(.95);
      paintGroup(
        c,
        Rect.fromLTWH(-20, -20, l.stripW + 40, l.stripH + 50),
        .62,
        () {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(4, 10, l.stripW - 8, l.stripH),
              const Radius.circular(6),
            ),
            Paint()
              ..color = const Color.fromRGBO(0, 0, 0, .5)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
          );
          _FncArt.drawStrip(
            c,
            roll,
            l,
            const Rect.fromLTWH(-9999, -9999, 1, 1),
            0,
            0,
            1,
            0,
            l.restY - 80,
            true,
          );
          _FncArt.drawEdge(c, l, true, _C.edgeDark);
        },
      );
      c.restore();
    }

    // The header (the chip rolls with the strip: the moving painter draws it).
    var y = l.top + 12;
    _FncArt.club.paint(c, Offset(24, y));
    y += _FncArt.club.height + 4;
    _FncArt.title.paint(c, Offset(24, y));
    y += _FncArt.title.height + 2;
    _FncArt.sub.paint(c, Offset(24, y));
    final row = l.top + 12 + _FncArt.chipRowTop();
    final specs = _FncArt.specs;
    specs.paint(c, Offset(w - 24 - specs.width, row + 12 - specs.height / 2));

    // The footer's price (the button presses: the moving painter draws it).
    final p1 = _FncArt.price1, p2 = _FncArt.price2;
    final top = l.footerY + (FncLayout.footerH - p1.height - 2 - p2.height) / 2;
    p1.paint(c, Offset(24, top));
    p2.paint(c, Offset(24, top + p1.height + 2));
  }

  @override
  bool shouldRepaint(_DeskPainter old) => old.s != s;
}

class _MovingPainter extends CustomPainter {
  _MovingPainter(this.s) : super(repaint: s._frame);
  final FilmNegativeCardState s;
  final _fill = Paint();
  final _blur = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _chrome = [
    0x8C8782,
    0xF3F0EA,
    0x6A6662,
    0xD9D4CC,
    0x7D7873,
    0xEDE9E2,
    0x8C8782,
  ].map(rgb).toList();
  static const _chromeStops = [0.0, 1 / 6, 2 / 6, 3 / 6, 4 / 6, 5 / 6, 1.0];

  @override
  void paint(Canvas c, Size size) {
    final l = s.layout;
    if (l == null) return;
    final v = s.viewFor(l);
    final sc = 1 + .018 * v.lift;
    final tx = FncLayout.stripX + v.x + l.stripW / 2 * (1 - sc),
        ty = v.y + l.stripH / 2 * (1 - sc);
    final onAmount = FncMotion.clamp01(
      (v.y - l.restY) / math.max(1, l.onY - l.restY),
    );
    final p = l.panel, f = l.frame;
    final lit = Rect.fromLTWH(
      (p.left - tx) / sc,
      (p.top - ty) / sc,
      p.width / sc,
      p.height / sc,
    );
    final lx = f.left + f.width * .66 + v.loupeDx,
        ly = f.top + f.height * .4 + v.loupeDy,
        lr = f.height * .3;
    final la = v.loupe;

    // Shadows: a soft one that grows with the lift, a tight contact one.
    final grow = 6 * v.lift;
    final soft = math.max(0.0, .5 - .18 * v.lift - .2 * onAmount);
    if (soft > .001) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            FncLayout.stripX + v.x - grow / 2,
            v.y + 8 + 14 * v.lift,
            l.stripW + grow,
            l.stripH,
          ),
          const Radius.circular(8),
        ),
        _blur
          ..color = Color.fromRGBO(0, 0, 0, soft)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }
    final contact = .75 * (1 - FncMotion.clamp01(v.lift));
    if (contact > .001) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            FncLayout.stripX + v.x + 2,
            v.y + 1.5 + 3 * v.lift,
            l.stripW - 4,
            l.stripH,
          ),
          const Radius.circular(5),
        ),
        _blur
          ..color = Color.fromRGBO(0, 0, 0, contact)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
    }

    final sh = s.stripShader();
    if (sh != null && FilmNegativeCardResources.photo != null) {
      c
        ..save()
        ..translate(tx, ty)
        ..scale(sc);
      _FncArt.drawStrip(c, sh, l, lit, lx, ly, lr, la, v.y, false);
      _FncArt.drawEdge(c, l, false, _C.edgeDark);
      c
        ..save()
        ..clipRect(lit);
      _FncArt.drawEdge(c, l, false, _C.edgeLit);
      c
        ..restore()
        ..restore();
    }

    // The loupe's chrome ring, in screen space.
    if (la > .001) {
      final cx = tx + lx * sc,
          cy = ty + ly * sc,
          r = lr * sc * (.94 + .06 * la);
      paintGroup(
        c,
        Rect.fromCircle(center: Offset(cx, cy), radius: r + 40),
        la,
        () {
          c
            ..drawCircle(
              Offset(cx, cy + 7),
              r + 4,
              _blur
                ..color = const Color.fromRGBO(0, 0, 0, .42)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
            )
            ..drawCircle(
              Offset(cx, cy),
              r + 4,
              _stroke
                ..strokeWidth = 8
                ..shader = ui.Gradient.sweep(
                  Offset(cx, cy),
                  _chrome,
                  _chromeStops,
                ),
            );
          _stroke.shader = null;
          c
            ..drawCircle(
              Offset(cx, cy),
              r - .5,
              _stroke
                ..strokeWidth = 1.2
                ..color = const Color.fromRGBO(20, 14, 10, .6),
            )
            ..drawCircle(
              Offset(cx, cy),
              r + 8.4,
              _stroke
                ..strokeWidth = .8
                ..color = const Color.fromRGBO(255, 250, 240, .35),
            );
        },
      );
    }

    // The NEGATIVE / POSITIVE chip.
    final neg = _FncArt.chip('NEGATIVE'), pos = _FncArt.chip('POSITIVE');
    final cw = 34.0 + math.max(neg.width, pos.width);
    final row = l.top + 12 + _FncArt.chipRowTop();
    final chip = RRect.fromRectAndRadius(
      Rect.fromLTWH(24, row, cw, 24),
      const Radius.circular(12),
    );
    c
      ..drawRRect(chip, _fill..color = const Color.fromRGBO(242, 166, 90, .12))
      ..drawRRect(
        chip.deflate(.25),
        _stroke
          ..strokeWidth = .5
          ..color = const Color.fromRGBO(242, 166, 90, .4),
      )
      ..drawCircle(Offset(24 + 10 + 3, row + 12), 3, _fill..color = _C.accent);
    const rollH = 16.0;
    final shift = rollH * FncMotion.smoothstep(.66, .86, onAmount),
        tx0 = 24.0 + 10 + 6 + 8,
        ty0 = row + 4;
    c
      ..save()
      ..clipRect(Rect.fromLTWH(tx0, ty0, cw, rollH));
    neg.paint(c, Offset(tx0, ty0 - shift + (rollH - neg.height) / 2));
    pos.paint(c, Offset(tx0, ty0 + rollH - shift + (rollH - pos.height) / 2));
    c.restore();

    // Order print.
    final b = _FncArt.button(l);
    paintAbout(c, b.center, () {
      final rr = RRect.fromRectAndRadius(b, const Radius.circular(24));
      c
        ..drawRRect(
          rr.shift(const Offset(0, 10)),
          _blur
            ..color = _C.accent.withValues(alpha: .22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
        )
        ..drawRRect(
          rr.shift(const Offset(0, 1)),
          _blur
            ..color = const Color.fromRGBO(0, 0, 0, .35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
        )
        ..drawRRect(rr, _fill..color = _C.accent)
        ..drawRRect(
          rr.deflate(.5),
          _stroke
            ..strokeWidth = 1
            ..shader = ui.Gradient.linear(b.topCenter, b.center, const [
              Color.fromRGBO(255, 255, 255, .35),
              Color(0x00FFFFFF),
            ]),
        );
      _stroke.shader = null;
      final o = _FncArt.order;
      o.paint(c, b.center - Offset(o.width / 2, o.height / 2));
    }, scale: s.pressed ? .97 : 1);
  }

  @override
  bool shouldRepaint(_MovingPainter old) => old.s != s;
}
