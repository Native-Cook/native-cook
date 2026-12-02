import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback, rootBundle;
import 'package:flutter/semantics.dart'
    show CustomSemanticsAction, SemanticsService;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = VelvetNapStudioMath;
typedef _D = VelvetNapStudioDriver;
typedef _R = VelvetNapStudioResources;

/// The shader, the baked velvet (the Kotlin twin's atlas, shadow and path grid) and the outline.
abstract final class VelvetNapStudioResources {
  static const _dir = 'lib/blocks/pickers/velvet_nap_studio';
  static ui.FragmentProgram? nap;
  static late ui.Image atlas, shadow, path, sprite, flat;
  static final front = Path()
    ..moveTo(30, 45)
    ..cubicTo(105, 42, 196, 30, 244, 22)
    ..quadraticBezierTo(260, 116, 271, 223)
    ..quadraticBezierTo(159, 244, 61, 258)
    ..quadraticBezierTo(28, 237, 20, 217)
    ..quadraticBezierTo(22, 112, 30, 45)
    ..close();

  /// Points every 2 pt along [front]'s outline, for the 24 pt stroked hit area.
  static final outline = () {
    final out = <Offset>[];
    for (final m in front.computeMetrics()) {
      for (var d = 0.0; d <= m.length; d += 2) {
        out.add(m.getTangentForOffset(d)!.position);
      }
    }
    return out;
  }();

  static Future<void>? _load;
  static bool get ready => nap != null;

  static Future<void> load() => _load ??= () async {
    final bin = await rootBundle.load('$_dir/assets/path.bin');
    _M.grid = Float32List.fromList(
      Float32List.sublistView(bin.buffer.asUint8List(bin.offsetInBytes, 65536)),
    );
    atlas = await _image('atlas.png');
    shadow = await _image('shadow.png');
    path = await _pathImage();
    final r = ui.PictureRecorder();
    Canvas(r).drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    sprite = r.endRecording().toImageSync(1, 1);
    final f = ui.PictureRecorder();
    Canvas(f).drawRect(
      const Rect.fromLTWH(0, 0, 64, 64),
      Paint()..color = const Color(0xFF800000),
    );
    flat = f.endRecording().toImageSync(64, 64);
    nap = await ui.FragmentProgram.fromAsset('$_dir/nap.frag');
  }();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  /// The path grid as raw 16-bit values, four texels per cell (s, distance, angle, delay).
  static Future<ui.Image> _pathImage() async {
    final bytes = Uint8List(256 * 64 * 4);
    final g = _M.grid;
    for (var i = 0; i < 4096; i++) {
      final x = i % 64, y = i ~/ 64;
      final values = [
        (g[i * 4] + .5) / 2,
        g[i * 4 + 1] / 256,
        (g[i * 4 + 2] + math.pi) / (2 * math.pi),
        g[i * 4 + 3] / .2,
      ];
      for (var k = 0; k < 4; k++) {
        final n = (_M.clamp(values[k]) * 65535).round();
        final o = (y * 256 + x * 4 + k) * 4;
        bytes
          ..[o] = n >> 8
          ..[o + 1] = n & 255
          ..[o + 2] = 0
          ..[o + 3] = 255;
      }
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: 256,
      height: 64,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    return (await (await descriptor.instantiateCodec()).getNextFrame()).image;
  }

  /// Inside the velvet's front, or within 12 pt of its outline ([p] in art points).
  static bool hits(Offset p) {
    if (front.contains(p)) return true;
    for (final o in outline) {
      if ((o - p).distanceSquared <= 144) return true;
    }
    return false;
  }
}

/// One tappable control of the page, in the 393 × 852 design.
enum _Control { back, bag, swatch, heart, color, yards, minus, plus, add }

/// Velvet Nap Studio — "Material studio", an invented fabric shop's page for a folded sample of navy
/// crushed velvet, with eight colour swatches, quantity and "Add to samples".
///
/// Brushing the velvet lays its pile: with the light, the trail turns lighter; against it, darker,
/// while the folds and the shadow stay where they are. [autoPlay]: an 8 s loop that sweeps a bright
/// forward lay along one path (1–2.85 s), a dark reverse lay back along it (3–4.85 s), holds, and
/// relaxes to rest by 7.55 s. A touch takes over (a stamp every 4 pt, eased in over 90 ms); 2 s after
/// the release it relaxes over 0.6 s and the loop restarts. Swatches recolour the fabric in 180 ms.
/// Reduce Motion: the resting sample, still; brushing still works, without easing.
class VelvetNapStudio extends StatefulWidget {
  const VelvetNapStudio({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<VelvetNapStudio> createState() => _VelvetNapStudioState();
}

class _VelvetNapStudioState extends State<VelvetNapStudio>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = VelvetNapStudioDriver();
  final frame = VelvetNapStudioFrame();
  final tint = VelvetNapStudioTint();
  final _repaint = ValueNotifier(0);
  late final _painter = _VelvetNapStudioPainter(this, _repaint);
  double scale = 1;
  Offset origin = Offset.zero;
  String _label = '';

  // The summed manual lay as a 64 × 64 image, rebuilt only when its fields or weights change.
  ui.Image? field;
  final _fieldKeys = List<VelvetNapStudioField?>.filled(4, null);
  final _fieldWeights = Float64List(4);
  int _fieldCount = 0;
  final _colors = Int32List(4096);
  final _transforms = Float32List(4096 * 4);
  final _rects = Float32List(4096 * 4);
  final _sum = Float64List(4096);
  final _spritePaint = Paint();

  int? _pointer;
  int _session = -1;
  _Control? _control;
  int _controlIndex = 0;
  bool _controlInside = false;

  bool get _reduced => reducedMotion;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < 4096; i++) {
      _transforms
        ..[i * 4] = 1
        ..[i * 4 + 2] = (i % 64).toDouble()
        ..[i * 4 + 3] = (i ~/ 64).toDouble();
      _rects
        ..[i * 4 + 2] = 1
        ..[i * 4 + 3] = 1;
    }
    driver.clear(now);
    if (!VelvetNapStudioResources.ready) {
      VelvetNapStudioResources.load().then((_) {
        if (mounted) _present();
      });
    }
  }

  @override
  bool get moving =>
      driver.moving(now, widget.autoPlay, _reduced, widget.previewTime);

  @override
  void onReducedMotion(bool reduced) {
    driver.clear(now);
    _present();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _present();
  }

  @override
  void didUpdateWidget(VelvetNapStudio oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime) {
      driver.clear(now);
    }
    _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    driver.complete(now, _reduced);
    _present();
  }

  void _present() {
    driver.frameInto(frame, now, widget.autoPlay, _reduced, widget.previewTime);
    driver.tintInto(now, tint);
    driver.rendered.setFrom(frame);
    driver.renderedTint.setFrom(tint);
    driver.hasRendered = true;
    if (VelvetNapStudioResources.ready) _syncField();
    final added = driver.confirmation(now);
    final label = '${driver.selected} ${driver.yards} ${driver.liked} $added';
    if (label != _label && mounted) setState(() => _label = label);
    _repaint.value++;
  }

  void _syncField() {
    var same = frame.count == _fieldCount;
    for (var k = 0; same && k < frame.count; k++) {
      same =
          identical(frame.fields[k], _fieldKeys[k]) &&
          frame.weights[k] == _fieldWeights[k];
    }
    if (same) return;
    _fieldCount = frame.count;
    for (var k = 0; k < 4; k++) {
      _fieldKeys[k] = k < frame.count ? frame.fields[k] : null;
      _fieldWeights[k] = k < frame.count ? frame.weights[k] : 0;
    }
    field?.dispose();
    field = null;
    if (frame.count == 0) return;
    _sum.fillRange(0, 4096, 0);
    for (var k = 0; k < frame.count; k++) {
      final v = frame.fields[k]!.values, w = frame.weights[k];
      for (var i = 0; i < 4096; i++) {
        _sum[i] += (v[i] - 1) * w;
      }
    }
    for (var i = 0; i < 4096; i++) {
      final n = ((_M.clamp(_sum[i], -1, 1) + 1) / 2 * 65535).round();
      _colors[i] = 0xFF000000 | (n >> 8) << 16 | (n & 255) << 8;
    }
    final r = ui.PictureRecorder();
    Canvas(r).drawRawAtlas(
      VelvetNapStudioResources.sprite,
      _transforms,
      _rects,
      _colors,
      BlendMode.modulate,
      null,
      _spritePaint,
    );
    field = r.endRecording().toImageSync(64, 64);
  }

  @override
  void dispose() {
    field?.dispose();
    _painter.dispose();
    _repaint.dispose();
    super.dispose();
  }

  /// The control under a design point, with its index for the swatches.
  (_Control, int)? _hitControl(Offset d) {
    for (final (c, i, r) in _controls(driver.selected)) {
      if (r.contains(d)) return (c, i);
    }
    return null;
  }

  static Iterable<(_Control, int, Rect)> _controls(int selected) sync* {
    yield (_Control.back, 0, const Rect.fromLTWH(16, 55, 44, 44));
    yield (_Control.bag, 0, const Rect.fromLTWH(333, 55, 44, 44));
    for (var i = 0; i < 8; i++) {
      yield (_Control.swatch, i, Rect.fromLTWH(23 + 43.0 * i, 400, 44, 44));
    }
    yield (_Control.heart, 0, const Rect.fromLTWH(329, 457, 44, 44));
    yield (_Control.color, 0, const Rect.fromLTWH(24, 556, 167, 44));
    yield (_Control.yards, 0, const Rect.fromLTWH(202, 556, 167, 44));
    yield (_Control.minus, 0, const Rect.fromLTWH(24, 755, 44, 52));
    yield (_Control.plus, 0, const Rect.fromLTWH(79, 755, 44, 52));
    yield (_Control.add, 0, const Rect.fromLTWH(135, 755, 234, 52));
  }

  Offset _design(Offset local) => (local - origin) / scale;
  static double _seconds(Duration d) => d.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final d = _design(e.localPosition);
    final art = d - const Offset(43, 121);
    if (const Rect.fromLTWH(31, 109, 331, 298).contains(d) &&
        VelvetNapStudioResources.ready &&
        VelvetNapStudioResources.hits(art)) {
      final id = driver.begin(
        art,
        now,
        _seconds(e.timeStamp),
        widget.autoPlay,
        _reduced,
      );
      if (id < 0) return;
      _pointer = e.pointer;
      _session = id;
      _present();
      wake();
      return;
    }
    final hit = _hitControl(d);
    if (hit == null) return;
    _pointer = e.pointer;
    _control = hit.$1;
    _controlIndex = hit.$2;
    _controlInside = true;
    driver.controlPressed(true, now, widget.autoPlay, _reduced);
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = _design(e.localPosition);
    final c = _control;
    if (c != null) {
      final inside = _hitControl(d)?.$1 == c;
      if (inside != _controlInside) {
        _controlInside = inside;
        driver.controlPressed(inside, now, widget.autoPlay, _reduced);
        _present();
        wake();
      }
      return;
    }
    final art = d - const Offset(43, 121);
    final wasSettled = driver.session?.settled ?? false;
    if (driver.move(_session, art, now, _seconds(e.timeStamp), _reduced)) {
      if (wasSettled) wake();
      _present();
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final c = _control;
    _control = null;
    if (c != null) {
      if (_controlInside) {
        driver.controlPressed(false, now, widget.autoPlay, _reduced);
        if (e is! PointerCancelEvent) _act(c, _controlIndex);
      }
    } else {
      driver.finish(
        _session,
        _design(e.localPosition) - const Offset(43, 121),
        now,
        _seconds(e.timeStamp),
        _reduced,
        cancelled: e is PointerCancelEvent,
      );
      _session = -1;
    }
    _present();
    wake();
  }

  void _act(_Control c, int index) {
    final auto = widget.autoPlay;
    switch (c) {
      case _Control.back:
        driver.clear(now);
        Navigator.maybePop(context);
      case _Control.bag:
      case _Control.add:
        driver.save(now, auto, _reduced);
        HapticFeedback.lightImpact();
        SemanticsService.sendAnnouncement(
          View.of(context),
          'Sample added',
          Directionality.of(context),
        );
      case _Control.swatch:
        if (driver.choose(index, now, auto, _reduced))
          HapticFeedback.lightImpact();
      case _Control.color:
        if (driver.choose((driver.selected + 1) % 8, now, auto, _reduced)) {
          HapticFeedback.lightImpact();
        }
      case _Control.heart:
        driver.captureControl(now, auto, _reduced);
        driver.liked = !driver.liked;
      case _Control.yards:
        driver.captureControl(now, auto, _reduced);
        driver.yards = driver.yards == 8 ? 1 : driver.yards + 1;
      case _Control.minus:
        driver.captureControl(now, auto, _reduced);
        driver.yards = math.max(1, driver.yards - 1);
      case _Control.plus:
        driver.captureControl(now, auto, _reduced);
        driver.yards = math.min(8, driver.yards + 1);
    }
  }

  void _semantic(_Control c, [int index = 0]) {
    _act(c, index);
    _present();
    wake();
  }

  void _brush(bool up) {
    driver.accessibleBrush(up, now, widget.autoPlay, _reduced);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        scale = math.min(size.width / 393, size.height / 852);
        origin = Offset(
          (size.width - 393 * scale) / 2,
          (size.height - 852 * scale) / 2,
        );
        Widget at(Rect r, Widget child) => Positioned(
          left: origin.dx + r.left * scale,
          top: origin.dy + r.top * scale,
          width: r.width * scale,
          height: r.height * scale,
          child: child,
        );
        Widget button(
          Rect r,
          String label,
          VoidCallback onTap, {
          bool? selected,
        }) => at(
          r,
          Semantics(
            container: true,
            button: true,
            selected: selected,
            label: label,
            onTap: onTap,
            child: const SizedBox.expand(),
          ),
        );
        final name = _D.names[driver.selected];
        final added = driver.addedAt != null;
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
            at(
              const Rect.fromLTWH(43, 121, 307, 274),
              Semantics(
                container: true,
                label: 'Folded crushed velvet fabric',
                value: 'Directional pile, $name',
                hint: 'Brush the fabric in either direction to change the nap.',
                customSemanticsActions: {
                  const CustomSemanticsAction(label: 'Brush up'): () =>
                      _brush(true),
                  const CustomSemanticsAction(label: 'Brush down'): () =>
                      _brush(false),
                },
                child: const SizedBox.expand(),
              ),
            ),
            button(
              const Rect.fromLTWH(16, 55, 44, 44),
              'Back',
              () => _semantic(_Control.back),
            ),
            button(
              const Rect.fromLTWH(333, 55, 44, 44),
              'Sample bag',
              () => _semantic(_Control.bag),
            ),
            for (var i = 0; i < 8; i++)
              button(
                Rect.fromLTWH(23 + 43.0 * i, 400, 44, 44),
                '${_D.names[i]} fabric',
                () => _semantic(_Control.swatch, i),
                selected: driver.selected == i,
              ),
            at(
              const Rect.fromLTWH(24, 463, 303, 44),
              Semantics(
                container: true,
                label:
                    'Crushed velvet, $name No. ${(driver.selected + 1).toString().padLeft(2, '0')}',
                child: const SizedBox.expand(),
              ),
            ),
            button(
              const Rect.fromLTWH(329, 457, 44, 44),
              driver.liked ? 'Remove favorite' : 'Favorite fabric',
              () => _semantic(_Control.heart),
            ),
            button(
              const Rect.fromLTWH(24, 556, 167, 44),
              'Color, $name',
              () => _semantic(_Control.color),
            ),
            button(
              const Rect.fromLTWH(202, 556, 167, 44),
              'Yards, ${driver.yards}',
              () => _semantic(_Control.yards),
            ),
            button(
              const Rect.fromLTWH(24, 755, 44, 52),
              'Decrease yards',
              () => _semantic(_Control.minus),
            ),
            button(
              const Rect.fromLTWH(79, 755, 44, 52),
              'Increase yards',
              () => _semantic(_Control.plus),
            ),
            button(
              const Rect.fromLTWH(135, 755, 234, 52),
              added ? 'Sample added' : 'Add to samples',
              () => _semantic(_Control.add),
            ),
          ],
        );
      },
    );
  }
}

class _VelvetNapStudioPainter extends CustomPainter {
  _VelvetNapStudioPainter(this.state, Listenable repaint)
    : super(repaint: repaint) {
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  final _VelvetNapStudioState state;
  ui.FragmentShader? _shader;
  ui.Picture? _static;
  final _fill = Paint()..isAntiAlias = true;
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _art = Paint();
  final _path = Path();

  static const _ink = 0x171C16, _muted = 0x787E72;
  static const _artRect = Rect.fromLTWH(0, 0, 307, 274);
  static const _shadowRect = Rect.fromLTWH(-24, -24, 355, 322);

  /// The recorded copy holds laid-out text: record it again when the fonts arrive.
  void _fontsChanged() {
    _static?.dispose();
    _static = null;
  }

  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _static?.dispose();
    _shader?.dispose();
  }

  static TextStyle _style(double size, FontWeight weight, [int color = _ink]) =>
      typeStyle(size, rgb(color), weight: weight);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final st = state;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0xFAFBF7));
    if (!VelvetNapStudioResources.ready) return;
    canvas.save();
    canvas.translate(st.origin.dx, st.origin.dy);
    canvas.scale(st.scale);
    _drawArt(canvas, st);
    canvas.drawPicture(_static ??= _record());
    _dynamic(canvas, st);
    canvas.restore();
  }

  void _drawArt(Canvas c, _VelvetNapStudioState st) {
    final f = st.frame, t = st.tint;
    c.save();
    c.translate(43, 121);
    c.drawImageRect(
      _R.shadow,
      Rect.fromLTWH(
        0,
        0,
        _R.shadow.width.toDouble(),
        _R.shadow.height.toDouble(),
      ),
      _shadowRect,
      _image,
    );
    final s = _shader ??= _R.nap!.fragmentShader();
    s
      ..setFloat(0, f.time)
      ..setFloat(1, f.strength)
      ..setFloat(2, _M.pathLength)
      ..setFloat(3, f.authorWeight)
      ..setFloat(4, t.r)
      ..setFloat(5, t.g)
      ..setFloat(6, t.b)
      ..setFloat(7, st.field != null ? 1 : 0)
      ..setImageSampler(0, _R.atlas, filterQuality: FilterQuality.low)
      ..setImageSampler(1, _R.path)
      ..setImageSampler(2, st.field ?? _R.flat);
    c.drawRect(_artRect, _art..shader = s);
    c.restore();
  }

  /// Everything that never changes: the swatches, the header, the copy, the capsules.
  ui.Picture _record() {
    final r = ui.PictureRecorder();
    final c = Canvas(r);
    for (var i = 0; i < 8; i++) {
      final t = _D.paletteTint(i);
      c.save();
      c.translate(33 + 43.0 * i, 411.29);
      c.scale(24 / 307);
      c.clipRect(_artRect);
      c.drawImageRect(
        _R.shadow,
        Rect.fromLTWH(
          0,
          0,
          _R.shadow.width.toDouble(),
          _R.shadow.height.toDouble(),
        ),
        _shadowRect,
        _image,
      );
      c.drawImageRect(
        _R.atlas,
        Rect.fromLTWH(
          0,
          0,
          _R.atlas.width.toDouble(),
          _R.atlas.height.toDouble(),
        ),
        _artRect,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = ColorFilter.matrix([
            t.r, 0, 0, 0, 0, //
            0, t.g, 0, 0, 0,
            0, 0, t.b, 0, 0,
            0, 0, 0, 1, 0,
          ]),
      );
      c.restore();
    }
    _icon(c, 'back', 38, 77, 18);
    _icon(c, 'bag', 355, 77, 18);
    _centered(c, 'Material studio', 196.5, 79, _style(13, FontWeight.w500));
    textPainter(
      'Crushed velvet',
      _style(18, FontWeight.w600),
    ).paint(c, const Offset(24, 463));
    final price = textPainter(r'$8.40 / yd', _style(18, FontWeight.w600));
    price.paint(c, Offset(24, 529 - price.height / 2));
    final reviews = textPainter(
      '4.8 (126 reviews)',
      _style(10, FontWeight.w400),
    );
    reviews.paint(c, Offset(369 - reviews.width, 531 - reviews.height / 2));
    _icon(c, 'star', 369 - reviews.width - 3 - 4, 531, 8);
    _capsule(c, const Rect.fromLTWH(24, 559, 167, 38), 0xF0F2EB);
    final color = textPainter('Color', _style(10, FontWeight.w400));
    color.paint(c, Offset(41, 578 - color.height / 2));
    _icon(c, 'down', 170.5, 578, 8);
    _capsule(c, const Rect.fromLTWH(202, 559, 167, 38), 0xF0F2EB);
    final yards = textPainter('Yards', _style(11, FontWeight.w400));
    yards.paint(c, Offset(219, 578 - yards.height / 2));
    _icon(c, 'down', 348.5, 578, 8);
    _centeredLeft(c, 'Description', 24, 627, _style(13, FontWeight.w600));
    final body = _style(12, FontWeight.w400, _muted);
    final line = textPainter('A soft crushed pile with a quiet sheen.', body);
    line.paint(c, const Offset(24, 647));
    textPainter(
      'Brush both ways to feel the difference.',
      body,
    ).paint(c, Offset(24, 647 + line.height + 2));
    const feature = [0xD6D8CA, 0xBFC4B1, 0xE0DECC, 0xC9CAB9];
    const icons = ['leaf', 'spark', 'grid', 'cut'];
    for (var i = 0; i < 4; i++) {
      c.drawCircle(
        Offset(31 + 14.0 * i, 707),
        11.5,
        _fill..color = rgb(feature[i]),
      );
      _icon(c, icons[i], 31 + 14.0 * i, 707, 9, 0x626A58);
    }
    _centeredLeft(
      c,
      'Made for slow projects',
      96,
      707,
      _style(11, FontWeight.w400, _muted),
    );
    _capsule(c, const Rect.fromLTWH(24, 755, 99, 52), 0xF0F2EB);
    _icon(c, 'minus', 46, 781, 12);
    _icon(c, 'plus', 101, 781, 12);
    _capsule(c, const Rect.fromLTWH(135, 755, 234, 52), 0xAFCC4F);
    return r.endRecording();
  }

  void _dynamic(Canvas c, _VelvetNapStudioState st) {
    final d = st.driver;
    c.drawCircle(
      Offset(45 + 43 * d.ring(st.now, st._reduced), 422),
      20,
      _line
        ..color = rgb(0xBDC8AB)
        ..strokeWidth = 1,
    );
    final number = (d.selected + 1).toString().padLeft(2, '0');
    textPainter(
      '${_D.names[d.selected]} No. $number',
      _style(18, FontWeight.w600),
    ).paint(c, const Offset(24, 485));
    _icon(c, d.liked ? 'heartFill' : 'heart', 351, 479, 18);
    final colorWidth = textPainter('Color', _style(10, FontWeight.w400)).width;
    c.drawOval(
      Rect.fromLTWH(41 + colorWidth + 15, 571, 32, 14),
      _fill..color = rgb(_D.colors[d.selected]),
    );
    final yards = textPainter('${d.yards}', _style(12, FontWeight.w400));
    yards.paint(c, Offset(336 - yards.width, 578 - yards.height / 2));
    _centered(c, '${d.yards}', 73.5, 781, _style(12, FontWeight.w500));
    final added = d.confirmation(st.now);
    final label = textPainter(
      added ? 'Sample added' : 'Add to samples',
      _style(14, FontWeight.w600, 0x25310F),
    );
    final left = 252 - (label.width + 25) / 2;
    _icon(c, added ? 'check' : 'bag', left + 8, 781, 16, 0x25310F);
    label.paint(c, Offset(left + 25, 781 - label.height / 2));
  }

  void _centered(Canvas c, String text, double x, double y, TextStyle style) {
    final p = textPainter(text, style);
    p.paint(c, Offset(x - p.width / 2, y - p.height / 2));
  }

  void _centeredLeft(
    Canvas c,
    String text,
    double x,
    double y,
    TextStyle style,
  ) {
    final p = textPainter(text, style);
    p.paint(c, Offset(x, y - p.height / 2));
  }

  void _capsule(Canvas c, Rect r, int color) => c.drawRRect(
    RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
    _fill..color = rgb(color),
  );

  /// The Kotlin twin's line icons (18 pt grid), standing in for the SF Symbols.
  void _icon(
    Canvas c,
    String name,
    double x,
    double y,
    double size, [
    int color = _ink,
  ]) {
    c.save();
    c.translate(x, y);
    c.scale(size / 18);
    final p = _path..reset();
    var paint = _line
      ..color = rgb(color)
      ..strokeWidth = 1.25;
    switch (name) {
      case 'back':
        p
          ..moveTo(3, -7)
          ..lineTo(-3, 0)
          ..lineTo(3, 7);
      case 'down':
        p
          ..moveTo(-5, -2)
          ..lineTo(0, 3)
          ..lineTo(5, -2);
      case 'plus' || 'minus':
        p
          ..moveTo(-5, 0)
          ..lineTo(5, 0);
        if (name == 'plus') {
          p
            ..moveTo(0, -5)
            ..lineTo(0, 5);
        }
      case 'bag':
        p
          ..addRRect(
            RRect.fromLTRBR(-6.5, -4, 6.5, 8, const Radius.circular(1.2)),
          )
          ..moveTo(-3.5, -3)
          ..cubicTo(-3.5, -11, 3.5, -11, 3.5, -3);
      case 'check':
        p
          ..moveTo(-6, 0)
          ..lineTo(-1.5, 4.5)
          ..lineTo(7, -5);
        paint.strokeWidth = 1.8;
      case 'heart' || 'heartFill':
        p
          ..moveTo(0, 7)
          ..cubicTo(-14, -2, -7, -12, 0, -5)
          ..cubicTo(7, -12, 14, -2, 0, 7);
        if (name == 'heartFill') paint = _fill..color = rgb(color);
      case 'star' || 'spark':
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5, r = i.isEven ? 8.0 : 3.3;
          i == 0
              ? p.moveTo(math.cos(a) * r, math.sin(a) * r)
              : p.lineTo(math.cos(a) * r, math.sin(a) * r);
        }
        p.close();
        paint = _fill..color = rgb(color);
      case 'grid':
        for (final yy in const [-4.0, 4.0]) {
          for (final xx in const [-4.0, 4.0]) {
            p.addOval(Rect.fromCircle(center: Offset(xx, yy), radius: 2.4));
          }
        }
      case 'leaf':
        p
          ..moveTo(-6, 6)
          ..cubicTo(-9, -5, 3, -8, 7, -7)
          ..cubicTo(9, 4, 0, 8, -6, 6)
          ..moveTo(-6, 6)
          ..lineTo(4, -4);
      case 'cut':
        p
          ..addOval(Rect.fromCircle(center: const Offset(-4, 4), radius: 2.5))
          ..addOval(Rect.fromCircle(center: const Offset(4, 4), radius: 2.5))
          ..moveTo(-3, 2)
          ..lineTo(6, -7)
          ..moveTo(3, 2)
          ..lineTo(-6, -7);
    }
    c.drawPath(p, paint);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _VelvetNapStudioPainter oldDelegate) => false;
}
