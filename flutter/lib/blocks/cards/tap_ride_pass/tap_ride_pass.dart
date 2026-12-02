import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'faces.dart';
import 'motion.dart';

typedef _M = TapRidePassMotion;
typedef _T = TapRidePassType;

const _dir = 'lib/blocks/cards/tap_ride_pass';

/// The pictures and the paper shader, loaded once.
abstract final class TapRidePassResources {
  static ui.Image? backdrop, validator, card, coil;
  static ui.FragmentProgram? paper;
  static Future<void>? _loading;

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static Future<void> load() => _loading ??= () async {
    final images = await Future.wait([
      _image('backdrop.jpg'),
      _image('validator.webp'),
      _image('card.webp'),
      _image('card-coil.webp'),
    ]);
    backdrop = images[0];
    validator = images[1];
    card = images[2];
    coil = images[3];
    paper = await ui.FragmentProgram.fromAsset('$_dir/paper.frag');
  }();

  static bool get ready => paper != null;
}

/// A night-station transit pass: bring the acrylic card to the reader (drag it, or tap it and it goes
/// by itself), the ring turns green, a thermal ticket prints out of the slot and rises to the middle of
/// the screen with the balance rolling to the fare's result. Done or a tap on the ticket closes it.
class TapRidePass extends StatefulWidget {
  const TapRidePass({super.key, this.autoPlay = false, this.previewTime});

  /// Reads the card and prints the ticket by itself every 9 s.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds).
  final double? previewTime;

  @override
  State<TapRidePass> createState() => TapRidePassState();
}

enum _Zone { none, card, ticket, done }

class TapRidePassState extends State<TapRidePass>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _TapRidePassPainter(this, _repaint);
  final driver = TapRidePassDriver();
  final drawing = TapRidePassDrawing();
  EdgeInsets insets = EdgeInsets.zero;
  Size _size = Size.zero;
  double? _pinned;
  ui.FragmentShader? paperShader;

  int? _pointer;
  _Zone _zone = _Zone.none;
  Offset _start = Offset.zero;
  bool donePressed = false;
  double _donePressAt = -1, _doneFrom = 1;
  bool _ticketShown = false;

  bool get _auto => widget.autoPlay && !reducedMotion;

  TapRidePassGeometry geometry(Size size) =>
      TapRidePassGeometry(size.width, size.height, insets.top, insets.bottom);

  /// Brings the driver to the frame to draw on a screen of [size].
  void prepare(Size size) {
    final layout = geometry(size);
    final t = widget.previewTime;
    driver.reduceMotion = reducedMotion;
    if (t != null) {
      if (_pinned != t || _size != size) {
        _pinned = t;
        _size = size;
        driver.pin(t, layout);
      }
    } else {
      _size = size;
      driver.configure(layout);
    }
    drawing.resolve(driver, layout, reducedMotion);
  }

  double doneScale() {
    final to = donePressed ? .97 : 1.0;
    if (_donePressAt < 0) return to;
    return _doneFrom +
        (to - _doneFrom) * ease(easeOutStrong, (now - _donePressAt) / .15);
  }

  @override
  void initState() {
    super.initState();
    if (TapRidePassResources.ready) {
      paperShader = TapRidePassResources.paper!.fragmentShader();
    } else {
      TapRidePassResources.load().then((_) {
        if (!mounted) return;
        paperShader = TapRidePassResources.paper!.fragmentShader();
        _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.forget();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    paperShader?.dispose();
    _painter.forget();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TapRidePass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime) _pinned = null;
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reduceMotion = reduced;
    _pinned = null;
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion ||
          _auto ||
          _pointer != null ||
          !driver.still ||
          now - _donePressAt < .2);

  @override
  void onTick(double now, double dt) {
    if (_size.isEmpty) return;
    driver.sample(dt == 0 ? .016 : dt, geometry(_size), _auto);
    _flush();
  }

  void _flush() {
    for (final cue in driver.cues) {
      switch (cue) {
        case TapRidePassCue.tick:
          HapticFeedback.selectionClick();
        case TapRidePassCue.dock:
          HapticFeedback.lightImpact();
        case TapRidePassCue.read:
          HapticFeedback.mediumImpact();
      }
    }
    driver.cues.clear();
    _repaint.value++;
    final shown = driver.ticketProgress > .9;
    if (shown != _ticketShown) {
      _ticketShown = shown;
      setState(() {});
    }
  }

  void _act(void Function() action) {
    if (widget.previewTime != null) return;
    action();
    _flush();
    wake();
  }

  void _pressDone(bool down) {
    if (donePressed == down) return;
    _doneFrom = doneScale();
    donePressed = down;
    _donePressAt = now;
    wake();
  }

  Rect _cardRect(TapRidePassGeometry l) => Rect.fromCenter(
    center: Offset(drawing.cardX, drawing.cardY),
    width: l.cardWidth * drawing.cardScale,
    height: l.cardHeight * drawing.cardScale * math.cos(drawing.rotationX),
  );

  Rect _paperRect() => Rect.fromCenter(
    center: Offset(drawing.paperX, drawing.paperY),
    width: drawing.paperWidth,
    height: drawing.paperHeight,
  );

  Rect _doneRect(TapRidePassGeometry l) => Rect.fromCenter(
    center: Offset(
      l.width / 2,
      l.ticketY + TapRidePassGeometry.ticketHeight / 2 + 46,
    ),
    width: 140,
    height: 48,
  );

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null || _size.isEmpty) return;
    final l = geometry(_size);
    final p = e.localPosition;
    _zone = _Zone.none;
    if (driver.ticketProgress > .9) {
      if (_doneRect(l).contains(p)) {
        _zone = _Zone.done;
        _pressDone(true);
      } else if (_paperRect().contains(p)) {
        _zone = _Zone.ticket;
      }
    } else if (_cardRect(l).contains(p)) {
      _zone = _Zone.card;
      _act(driver.begin);
    }
    if (_zone != _Zone.none) {
      _pointer = e.pointer;
      _start = p;
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final t = e.localPosition - _start;
    if (_zone == _Zone.card) {
      _act(() => driver.drag(t.dx, t.dy));
    } else if (_zone == _Zone.done &&
        !_doneRect(geometry(_size)).inflate(20).contains(e.localPosition)) {
      _pressDone(false);
      _zone = _Zone.none;
    }
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    switch (_zone) {
      case _Zone.card:
        _act(driver.end);
      case _Zone.done:
        _pressDone(false);
        if (!cancelled) _act(driver.close);
      case _Zone.ticket:
        if (!cancelled && (e.localPosition - _start).distance < 10)
          _act(driver.close);
      case _Zone.none:
        break;
    }
    _zone = _Zone.none;
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0x070708),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = Size(box.maxWidth, box.maxHeight);
          final l = geometry(size);
          prepare(size);
          final ticket = driver.ticketProgress > .9;
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: (e) => _up(e, cancelled: true),
                  child: CustomPaint(painter: _painter, size: Size.infinite),
                ),
              ),
              Positioned.fromRect(
                rect: Rect.fromCenter(
                  center: Offset(l.width / 2, l.safeTop + 67),
                  width: l.width - 48,
                  height: 42,
                ),
                child: Semantics(
                  header: true,
                  label: driver.ticketProgress > .7
                      ? 'You’re through'
                      : 'Harbor Gate',
                  child: const SizedBox.expand(),
                ),
              ),
              if (!ticket)
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: Offset(l.homeX, l.homeY),
                    width: l.cardWidth,
                    height: l.cardHeight,
                  ),
                  child: Semantics(
                    container: true,
                    button: true,
                    label:
                        'Riverline commuter card, balance ${tapRidePassMoney(driver.balance)}',
                    hint: 'Touches the card to the reader to pay the fare',
                    onTap: () => _act(driver.assist),
                    child: const SizedBox.expand(),
                  ),
                )
              else ...[
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: Offset(l.homeX, l.ticketY),
                    width: l.ticketWidth,
                    height: TapRidePassGeometry.ticketHeight,
                  ),
                  child: Semantics(
                    container: true,
                    label:
                        'Single ride ticket, Harbor Gate to Old Mill, fare \$2.75, balance '
                        '${tapRidePassMoney(driver.balanceAfterFare)}. Gate 3 open.',
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: _doneRect(l),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: 'Done',
                    onTap: () => _act(driver.close),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// The 3D placement of a w × h view at its centre (cx, cy): translate · lens · rotateX · rotateZ · scale,
/// about its centre, with Core Animation's `m34 = -1 / 1100`. Column-major, as `Canvas.transform` takes it.
void _project(
  Float64List m,
  double cx,
  double cy,
  double w,
  double h,
  double s,
  double rx,
  double rz,
) {
  final a = s * math.cos(rz),
      b = -s * math.sin(rz),
      c = s * math.sin(rz),
      d = s * math.cos(rz);
  final cosX = math.cos(rx), sinX = math.sin(rx), k = sinX / 1100;
  // Rows of the map from (u - w/2, v - h/2) to (x, y, z, w).
  final xu = a - cx * k * c, xv = b - cx * k * d;
  final yu = cosX * c - cy * k * c, yv = cosX * d - cy * k * d;
  final zu = sinX * c, zv = sinX * d;
  final wu = -k * c, wv = -k * d;
  m
    ..[0] = xu
    ..[1] = yu
    ..[2] = zu
    ..[3] = wu
    ..[4] = xv
    ..[5] = yv
    ..[6] = zv
    ..[7] = wv
    ..[8] = 0
    ..[9] = 0
    ..[10] = 1
    ..[11] = 0
    ..[12] = cx - xu * w / 2 - xv * h / 2
    ..[13] = cy - yu * w / 2 - yv * h / 2
    ..[14] = -zu * w / 2 - zv * h / 2
    ..[15] = 1 - wu * w / 2 - wv * h / 2;
}

class _TapRidePassPainter extends CustomPainter {
  _TapRidePassPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final TapRidePassState state;

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _layer = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _matrix = Float64List(16);
  final _shaders = <Object, Shader>{};
  ui.Picture? _cardFace, _ticketFace;
  (double, double)? _cardKey;
  double? _ticketKey;
  Path? _outline, _cut;
  Size? _paperKey;
  double _rollY = 0, _gateY = 0;

  void forget() {
    _cardFace?.dispose();
    _ticketFace?.dispose();
    _cardFace = _ticketFace = null;
    _cardKey = null;
    _ticketKey = null;
  }

  Rect _oval(TapRidePassGeometry l, double s) => Rect.fromCenter(
    center: Offset(l.readerX, l.readerEllipseY),
    width: l.readerRadiusX * 2 * s,
    height: l.readerRadiusY * 2 * s,
  );

  void _group(
    Canvas c,
    Rect? bounds,
    double opacity, {
    BlendMode blend = BlendMode.srcOver,
    double blur = 0,
  }) {
    _layer
      ..color = Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0))
      ..blendMode = blend
      ..imageFilter = blur > 0
          ? ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.decal,
            )
          : null;
    c.saveLayer(bounds, _layer);
  }

  void _drawImage(Canvas c, ui.Image? image, Rect rect, [Paint? paint]) {
    if (image == null) return;
    c.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      paint ?? _image,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = canvas;
    final st = state;
    st.prepare(size);
    final l = st.geometry(size);
    final d = st.driver;
    final g = st.drawing;
    final reduced = st.reducedMotion;
    final cw = l.cardWidth, ch = l.cardHeight;

    if (_cardKey != (cw, d.balance)) {
      _cardFace?.dispose();
      _cardFace = tapRidePassCardFace(cw, ch, d.balance);
      _cardKey = (cw, d.balance);
    }
    if (_ticketKey != l.ticketWidth) {
      _ticketFace?.dispose();
      _ticketFace = tapRidePassTicketFace(l.ticketWidth);
      _ticketKey = l.ticketWidth;
      _rollY = tapRidePassRollY();
      _gateY = tapRidePassGateCentreY();
    }

    _background(c, l, g, reduced);

    if (d.ticketProgress > .0005 && g.inSlot) {
      c
        ..save()
        ..clipRect(Rect.fromLTWH(0, 0, l.width, l.slotY));
      _paper(c, l, g, shadow: false);
      c.restore();
    }

    // The reader's antenna glow under the card.
    final spill = g.coil * _M.smooth(.5, 1, g.dockProgress) * .55;
    if (spill > .001) {
      final r = _oval(l, 1.45);
      _fill
        ..color = rgb(0xffffff, spill)
        ..blendMode = BlendMode.plus
        ..shader =
            _shaders[(
              'spill',
              l.readerX,
              l.readerEllipseY,
              l.readerRadiusX,
            )] ??= ui.Gradient.radial(
              Offset(l.readerX, l.readerEllipseY),
              l.readerRadiusX * 1.45,
              [rgb(0xFFAA50, .9), rgb(0xFF8C32, .25), rgb(0xFF8C32, 0)],
              [0, .5, 1],
            );
      c.drawOval(r, _fill);
      _fill
        ..shader = null
        ..blendMode = BlendMode.srcOver;
    }

    // The card's shadow.
    _project(
      _matrix,
      g.cardX + 4 * (1 - g.dockProgress),
      g.cardY + (14 + 30 * d.lift) * (1 - .75 * g.dockProgress),
      cw,
      ch,
      g.cardScale * .97,
      g.rotationX,
      g.rotationZ,
    );
    c
      ..save()
      ..transform(_matrix);
    _fill
      ..color = rgb(0, .55 - .15 * d.lift)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        10 + 14 * d.lift * (1 - g.dockProgress),
      );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(6, 6, cw - 12, ch - 8),
        const Radius.circular(18),
      ),
      _fill,
    );
    _fill.maskFilter = null;
    c.restore();

    // The card, its powered antenna and its printing.
    _project(
      _matrix,
      g.cardX,
      g.cardY,
      cw,
      ch,
      g.cardScale,
      g.rotationX,
      g.rotationZ,
    );
    c
      ..save()
      ..transform(_matrix);
    _fill.color = rgb(0x0C0D12, .42);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3, 3, cw - 6, ch - 6),
        Radius.circular(cw * .034),
      ),
      _fill,
    );
    final cardRect = Rect.fromLTWH(0, 0, cw, ch);
    _drawImage(c, TapRidePassResources.card, cardRect);
    if (g.coil > .001) {
      _group(
        c,
        cardRect.inflate(16),
        g.coil * .9,
        blend: BlendMode.plus,
        blur: 5,
      );
      _image.colorFilter = ColorFilter.mode(rgb(0xFF9A3C), BlendMode.srcIn);
      _drawImage(c, TapRidePassResources.coil, cardRect);
      c.restore();
      _group(c, cardRect, g.coil, blend: BlendMode.plus);
      _image.colorFilter = ColorFilter.mode(rgb(0xFFD9A0), BlendMode.srcIn);
      _drawImage(c, TapRidePassResources.coil, cardRect);
      _image.colorFilter = null;
      c.restore();
    }
    c
      ..drawPicture(_cardFace!)
      ..restore();

    // The room dims behind the ticket.
    final dim = .62 * _M.smooth(.4, .85, d.ticketProgress);
    if (dim > 0) {
      _fill.color = rgb(0x050506, dim);
      c.drawRect(Offset.zero & size, _fill);
    }
    if (d.ticketProgress > .0005 && !g.inSlot) _paper(c, l, g, shadow: true);

    _labels(c, l, d, g, reduced);

    // Done.
    final shown = _M.smooth(.85, 1, d.ticketProgress);
    if (shown > .001) {
      final centre = Offset(
        l.width / 2,
        l.ticketY +
            TapRidePassGeometry.ticketHeight / 2 +
            46 +
            10 * (1 - shown),
      );
      final r = Rect.fromCenter(center: centre, width: 140, height: 48);
      _group(c, r.inflate(4), shown);
      final s = st.doneScale();
      c
        ..translate(centre.dx, centre.dy)
        ..scale(s)
        ..translate(-centre.dx, -centre.dy);
      final capsule = RRect.fromRectAndRadius(
        r.deflate(.5),
        const Radius.circular(24),
      );
      _fill.color = rgb(0xffffff, st.donePressed ? .1 + .067 * .9 : .1);
      c.drawRRect(capsule, _fill);
      _stroke
        ..color = rgb(0xffffff, .16)
        ..strokeWidth = 1;
      c.drawRRect(capsule, _stroke);
      final w = _T.width('Done', 'SemiBold', 16);
      _T.draw(
        c,
        'Done',
        r.left + (140 - w) / 2,
        r.top,
        'SemiBold',
        16,
        0xF3EEE6,
        lineHeight: 48,
      );
      c.restore();
    }
  }

  void _background(
    Canvas c,
    TapRidePassGeometry l,
    TapRidePassDrawing g,
    bool reduced,
  ) {
    _fill.color = rgb(0x070708);
    c.drawRect(Rect.fromLTWH(0, 0, l.width, l.height), _fill);
    final px = reduced ? 0.0 : (g.cardX - l.width / 2) * -.04;
    final py = reduced ? 0.0 : (g.cardY - l.homeY) * -.015;
    c
      ..save()
      ..clipRect(
        Rect.fromLTWH(
          -l.width * .04 + px,
          -l.height * .02 + py,
          l.width * 1.08,
          l.height * 1.04,
        ),
      );
    final scale = math.max(l.width * 1.08 / 1206, l.height * 1.04 / 2622);
    final iw = 1206 * scale, ih = 2622 * scale;
    _drawImage(
      c,
      TapRidePassResources.backdrop,
      Rect.fromLTWH(
        l.width / 2 - iw / 2 + px,
        l.height / 2 - ih / 2 + py,
        iw,
        ih,
      ),
    );
    c.restore();
    final shadeH = l.safeTop + 170;
    _fill.shader = _shaders[('shade', shadeH)] ??= ui.Gradient.linear(
      Offset.zero,
      Offset(0, shadeH),
      [rgb(0x060608, .92), rgb(0x060608, .55), rgb(0x060608, 0)],
      [0, .55, 1],
    );
    _fill.color = const Color(0xFFFFFFFF);
    c.drawRect(Rect.fromLTWH(0, 0, l.width, shadeH), _fill);
    _fill.shader = null;
    if (g.flash > 0) {
      _fill
        ..color = rgb(0xFFD9A8, g.flash * .1)
        ..blendMode = BlendMode.plus;
      c.drawRect(Rect.fromLTWH(0, 0, l.width, l.height), _fill);
      _fill.blendMode = BlendMode.srcOver;
    }
    _drawImage(
      c,
      TapRidePassResources.validator,
      Rect.fromLTWH(
        l.validatorX,
        l.validatorY,
        l.validatorWidth,
        l.validatorHeight,
      ),
    );

    final inset = _oval(l, .97);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader =
          _shaders[(
            'well',
            l.readerX,
            l.readerEllipseY,
            l.readerRadiusX,
          )] ??= ui.Gradient.radial(
            Offset(l.readerX, l.readerEllipseY - l.readerRadiusY * .3),
            l.readerRadiusX,
            [rgb(0x16161A, .35), rgb(0x08080A, .55)],
          );
    c.drawOval(inset, _fill);
    _fill.shader = null;
    _stroke
      ..strokeWidth = 1
      ..color = const Color(0xFFFFFFFF)
      ..shader = _shaders[('rim', l.readerEllipseY, l.readerRadiusY)] ??=
          ui.Gradient.linear(
            Offset(0, l.readerEllipseY - l.readerRadiusY),
            Offset(0, l.readerEllipseY + l.readerRadiusY),
            [rgb(0, .6), rgb(0xffffff, .12)],
          );
    c.drawOval(inset, _stroke);
    _stroke.shader = null;

    final ring = Color.fromRGBO(
      (255 + (98 - 255) * g.ringSuccess).round(),
      (178 + (227 - 178) * g.ringSuccess).round(),
      (94 + (166 - 94) * g.ringSuccess).round(),
      g.ringAlpha.clamp(0.0, 1.0),
    );
    final oval = _oval(l, 1);
    _stroke
      ..color = ring
      ..strokeWidth = 6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    c.drawOval(oval, _stroke);
    _stroke
      ..maskFilter = null
      ..strokeWidth = 1.4;
    c.drawOval(oval, _stroke);
    if (g.rippleAlpha > .001) {
      _stroke
        ..color = rgb(0xFFB25E, g.rippleAlpha)
        ..strokeWidth = 1.2;
      c.drawOval(_oval(l, g.rippleScale), _stroke);
    }
    if (g.flash > 0) {
      final r = l.readerRadiusX * (1.1 + .9 * g.flash);
      c
        ..save()
        ..translate(l.readerX, l.readerEllipseY)
        ..scale(r, r * l.readerRadiusY / l.readerRadiusX);
      _fill
        ..color = rgb(0xffffff, g.flash)
        ..blendMode = BlendMode.plus
        ..shader = _shaders['flash'] ??= ui.Gradient.radial(
          Offset.zero,
          1,
          [rgb(0xFFF4DC), rgb(0xFFB25E, .55), rgb(0xFFB25E, 0)],
          [0, .4, 1],
        );
      c.drawCircle(Offset.zero, 1, _fill);
      _fill
        ..shader = null
        ..blendMode = BlendMode.srcOver;
      c.restore();
    }
    if (g.shockAlpha > 0) {
      _stroke
        ..color = rgb(0xFFE2B8, g.shockAlpha)
        ..strokeWidth = 2
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
      c.drawOval(_oval(l, g.shockScale), _stroke);
      _stroke.maskFilter = null;
    }
  }

  /// The thermal paper with its notches, red header stripe and perforation, centred on its pose.
  void _paper(
    Canvas c,
    TapRidePassGeometry l,
    TapRidePassDrawing g, {
    required bool shadow,
  }) {
    final w = g.paperWidth, h = g.paperHeight, k = w / l.ticketWidth;
    final key = Size(w, h);
    if (_paperKey != key) {
      _paperKey = key;
      final outline = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, w, h),
            Radius.circular(18 * k),
          ),
        );
      final notch = 12 * k, rowY = h * .74;
      final holes = Path()
        ..addOval(Rect.fromCircle(center: Offset(0, rowY), radius: notch))
        ..addOval(Rect.fromCircle(center: Offset(w, rowY), radius: notch));
      _outline = outline;
      _cut = Path.combine(PathOperation.difference, outline, holes);
    }
    c
      ..save()
      ..translate(g.paperX - w / 2, g.paperY - h / 2);
    if (shadow) {
      _fill
        ..color = rgb(0, .55 * g.paperExpansion)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(6, 18 * g.paperExpansion, w - 12, h),
          Radius.circular(18 * k),
        ),
        _fill,
      );
      _fill.maskFilter = null;
    }
    final shader = state.paperShader;
    if (shader != null) {
      shader
        ..setFloat(0, w)
        ..setFloat(1, h);
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = shader;
    } else {
      _fill.color = rgb(0xF2EEE6);
    }
    c.drawPath(_cut!, _fill);
    _fill.shader = null;
    c.clipPath(_outline!);
    _fill.color = rgb(0xE8452C);
    c.drawRect(Rect.fromLTWH(0, 0, w, 6 * k), _fill);
    final dash = shadow ? 5.0 : 4.0;
    _stroke
      ..color = rgb(0xC5BCAB)
      ..strokeWidth = shadow ? 1.3 : 1;
    final rowY = h * .74;
    for (var x = 22 * k; x < w - 22 * k; x += dash * 2) {
      c.drawLine(
        Offset(x, rowY),
        Offset(math.min(x + dash, w - 22 * k), rowY),
        _stroke,
      );
    }
    c.restore();
  }

  void _labels(
    Canvas c,
    TapRidePassGeometry l,
    TapRidePassDriver d,
    TapRidePassDrawing g,
    bool reduced,
  ) {
    final top = l.safeTop;
    _T.roundel(c, _fill, 24, top + 14, 20);
    _T.draw(
      c,
      'RIVERLINE · NORTHBOUND',
      24 + 28,
      top + 14,
      'Mono',
      11,
      0x9A9084,
      tracking: 1.6,
      lineHeight: 20,
    );
    final restFade = _M.smooth(.4, .7, d.ticketProgress);
    final successFade = _M.smooth(.62, .92, d.ticketProgress);
    for (var k = 0; k < 2; k++) {
      final a = k == 0 ? 1 - restFade : successFade;
      if (a <= .001) continue;
      final y = top + 34 + (k == 0 ? -6 * restFade : 6 * (1 - successFade));
      _group(c, Rect.fromLTWH(0, y, l.width, 90), a);
      _T.draw(
        c,
        k == 0 ? 'Harbor Gate' : 'You’re through',
        24,
        y + 12,
        'ExtraBold',
        38,
        0xF3EEE6,
        tracking: -.8,
        lineHeight: 42,
      );
      _T.draw(
        c,
        k == 0
            ? 'Platform 2 · next train in 2 min'
            : 'Gate 3 open · next train in 2 min',
        24,
        y + 58,
        'Medium',
        15,
        0x9A9084,
        lineHeight: 20,
      );
      c.restore();
    }
    if (d.ticketProgress <= .0005) return;
    if (g.inSlot && reduced) return;
    final tw = l.ticketWidth, scale = g.paperWidth / tw;
    c.save();
    if (g.inSlot) c.clipRect(Rect.fromLTWH(0, 0, l.width, l.slotY));
    c
      ..translate(g.paperX - g.paperWidth / 2, g.paperY - g.paperHeight / 2)
      ..scale(scale);
    final faceAlpha = reduced ? _M.smooth(.5, 1, d.ticketProgress) : 1.0;
    final grouped = faceAlpha < .999;
    if (grouped)
      _group(
        c,
        Rect.fromLTWH(0, 0, tw, TapRidePassGeometry.ticketHeight),
        faceAlpha,
      );
    c.drawPicture(_ticketFace!);
    // The balance rolls from the old amount to the new one.
    final bx = tw / 2 + 16 + tapRidePassPixel;
    c
      ..save()
      ..clipRect(Rect.fromLTWH(bx, _rollY, tw / 2 - 38, 30));
    for (var k = 0; k < 2; k++) {
      final a = k == 0 ? 1 - d.roll : d.roll;
      if (a <= .001) continue;
      final y = _rollY + (k == 0 ? -16 * d.roll : 16 * (1 - d.roll));
      _group(c, Rect.fromLTWH(bx, y, tw / 2, 30), a);
      _T.draw(
        c,
        tapRidePassMoney(k == 0 ? d.balance : d.balanceAfterFare),
        bx,
        y + 4,
        'SemiBold',
        19,
        0x17140F,
        lineHeight: 26,
      );
      c.restore();
    }
    c.restore();
    if (!reduced) {
      final p = (d.breathingTime % 1.5) / 1.5;
      final r = 4.5 * (1 + 1.6 * _M.easeOut(p));
      _fill.color = rgb(0x1FAF6A, .5 * (1 - p));
      c.drawCircle(Offset(26.5, _gateY), r, _fill);
    }
    if (grouped) c.restore();
    c.restore();
  }

  @override
  bool shouldRepaint(_TapRidePassPainter oldDelegate) => false;
}
