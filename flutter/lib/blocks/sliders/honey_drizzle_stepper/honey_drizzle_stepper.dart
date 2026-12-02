import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = HoneyDrizzleStepperMotion;

/// The honey photograph and its shader, loaded once.
abstract final class HoneyDrizzleStepperResources {
  static ui.FragmentProgram? program;
  static ui.Image? photo;
  static Future<void>? _loading;
  static bool get ready => program != null && photo != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    const dir = 'lib/blocks/sliders/honey_drizzle_stepper';
    program = await ui.FragmentProgram.fromAsset('$dir/honey.frag');
    final data = await rootBundle.load('$dir/assets/honey.webp');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    photo = frame.image;
    codec.dispose();
  }
}

/// Buzz Breakfast's "How sweet?": a full-screen photo of a dipper drizzling honey into a dish. Drag
/// the dipper up (or tap − / +) for 1 to 5 teaspoons: the stream thickens and the mound grows, the
/// big number pops on each step. Autoplay pours 2 → 5 → 2 in a 6 s loop; Reduce Motion shows the
/// still photograph.
class HoneyDrizzleStepper extends StatefulWidget {
  const HoneyDrizzleStepper({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [HoneyDrizzleStepperMotion.loop]).
  final double? previewTime;

  @override
  State<HoneyDrizzleStepper> createState() => HoneyDrizzleStepperState();
}

class HoneyDrizzleStepperState extends State<HoneyDrizzleStepper>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  final core = _M();
  final _preview = HoneyFrame();
  ui.FragmentShader? shader;
  int _ticksSeen = 0, _number = 2;
  double _downY = 0;
  bool _held = false;

  /// The frame drawn.
  HoneyFrame get frame {
    final t = widget.previewTime;
    if (t == null) return core.out;
    _M.loopFrame(_preview, t);
    _preview.still = false;
    return _preview;
  }

  @override
  void initState() {
    super.initState();
    if (HoneyDrizzleStepperResources.ready) {
      shader = HoneyDrizzleStepperResources.program!.fragmentShader();
    } else {
      HoneyDrizzleStepperResources.load().then((_) {
        if (!mounted) return;
        shader = HoneyDrizzleStepperResources.program!.fragmentShader();
        _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.dropChrome();
    _repaint.value++;
  }

  @override
  void didChangeDependencies() {
    core.setStill(MediaQuery.disableAnimationsOf(context));
    super.didChangeDependencies();
  }

  @override
  void onReducedMotion(bool reduced) {
    core.setStill(reduced);
    _repaint.value++;
  }

  @override
  void didUpdateWidget(HoneyDrizzleStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    shader?.dispose();
    _painter.dropChrome();
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion || core.age >= 0 || core.dragging);

  @override
  void onTick(double now, double dt) {
    core.step(now, autoPlay: widget.autoPlay);
    for (var i = _ticksSeen; i < core.ticks; i++) {
      HapticFeedback.selectionClick();
    }
    _ticksSeen = core.ticks;
    if (core.out.number != _number) setState(() => _number = core.out.number);
    _repaint.value++;
  }

  /// Steps the honey by one teaspoon (a button or the adjustable action).
  void stepBy(int dir) {
    if (widget.previewTime != null) return;
    core.stepBy(dir);
    _settleStill();
    wake();
  }

  /// Under Reduce Motion the clock may be asleep: run one frame so the value changes at once.
  void _settleStill() {
    if (!reducedMotion) return;
    core.step(now, autoPlay: widget.autoPlay);
    _repaint.value++;
  }

  void _areaDown(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _held = true;
    _downY = e.localPosition.dy;
    core.touchDown();
    core.dragStart();
    wake();
  }

  void _areaMove(PointerMoveEvent e) {
    if (!_held) return;
    core.dragTo(e.localPosition.dy - _downY);
    if (reducedMotion) _settleStill();
    wake();
  }

  void _areaUp(PointerEvent e) {
    if (!_held) return;
    _held = false;
    core.dragEnd();
    core.touchUp();
    wake();
  }

  void _buttonDown(int dir) {
    if (widget.previewTime != null) return;
    core.touchDown();
    stepBy(dir);
  }

  void _buttonUp() {
    if (widget.previewTime != null) return;
    core.touchUp();
    wake();
  }

  static String _value(int n) => '$n ${n == 1 ? 'teaspoon' : 'teaspoons'}';

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: rgb(0xF26A1B),
      child: LayoutBuilder(
        builder: (context, box) {
          final sy = box.maxHeight / 852;
          final top = 776 * sy;
          final n = widget.previewTime == null ? _number : frame.number;
          return Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: CustomPaint(painter: _painter, size: Size.infinite),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                right: 0,
                height: 556 * sy,
                child: Semantics(
                  label: 'Honey',
                  value: _value(n),
                  increasedValue: n < 5 ? _value(n + 1) : null,
                  decreasedValue: n > 1 ? _value(n - 1) : null,
                  onIncrease: n < 5 ? () => stepBy(1) : null,
                  onDecrease: n > 1 ? () => stepBy(-1) : null,
                  hint: 'Drag the dipper up for more',
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _areaDown,
                    onPointerMove: _areaMove,
                    onPointerUp: _areaUp,
                    onPointerCancel: _areaUp,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              for (final dir in const [-1, 1])
                Positioned(
                  left: dir < 0 ? 239 : 300,
                  top: top,
                  width: 61,
                  height: 58,
                  child: Semantics(
                    button: true,
                    label: dir < 0 ? 'Less honey' : 'More honey',
                    onTap: () => stepBy(dir),
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (_) => _buttonDown(dir),
                      onPointerUp: (_) => _buttonUp(),
                      onPointerCancel: (_) => _buttonUp(),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final HoneyDrizzleStepperState s;
  final _shaderPaint = Paint();
  final _photoPaint = Paint()..filterQuality = FilterQuality.low;
  ui.Picture? _chrome;
  Size _chromeSize = Size.zero;

  static const _inter = 'HoneyDrizzleStepperInterSemiBold';
  static const _medium = 'HoneyDrizzleStepperInterMedium';
  static const _fraunces = 'HoneyDrizzleStepperFrauncesSemiBold';
  static const _anton = 'HoneyDrizzleStepperAntonRegular';

  void dropChrome() {
    _chrome?.dispose();
    _chrome = null;
  }

  static TextStyle _style(
    String family,
    double size,
    int hex,
    double tracking,
  ) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: rgb(hex),
    letterSpacing: tracking,
  );

  /// Text at a baseline as CoreText sets it: the first glyph at [x], tracking after each glyph.
  static void _text(
    Canvas c,
    String text,
    String family,
    double size,
    double x,
    double y,
    int hex, {
    double tracking = 0,
    bool center = false,
  }) {
    final p = textPainter(text, _style(family, size, hex, tracking));
    final left = (center ? x - p.width / 2 : x) - tracking / 2;
    paintBaseline(c, p, left, y);
  }

  ui.Picture _record(Size size) {
    final r = ui.PictureRecorder();
    final c = Canvas(r);
    final sy = size.height / 852, top = 776 * sy;
    _text(
      c,
      'BUZZ · BREAKFAST',
      _inter,
      12,
      28,
      318 * sy,
      0xFFE3C7,
      tracking: 4,
    );
    _text(c, 'How', _fraunces, 56, 26, 376 * sy, 0xFFF6EA, tracking: -2);
    _text(c, 'sweet?', _fraunces, 56, 26, 431 * sy, 0xFFF6EA, tracking: -2);
    _text(
      c,
      'Drag the dipper up for more.',
      _medium,
      14,
      104,
      760 * sy,
      0xFFD1A8,
    );
    _text(c, 'tsp honey', _inter, 20, 104, 786 * sy, 0xFFE3C7);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(239, top, 122, 58),
        const Radius.circular(29),
      ),
      Paint()..color = rgb(0xFFF6EA),
    );
    _text(c, '−', _inter, 28, 269, top + 38, 0xC23A00, center: true);
    _text(c, '+', _inter, 28, 331, top + 38, 0xC23A00, center: true);
    c.drawRect(
      Rect.fromLTWH(299.5, top + 16, 1, 26),
      Paint()..color = rgb(0xF2C9A8),
    );
    return r.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.frame;
    final sy = size.height / 852;
    final photo = HoneyDrizzleStepperResources.photo;
    final shader = s.shader;
    final full = Offset.zero & size;
    if (f.still || shader == null) {
      // Reduce Motion: the original photograph, with neither growth nor flow.
      if (photo != null) {
        const k = 520 / 1024;
        final dst = Rect.fromLTWH(-12, 10 * sy, 1024 * k, 1536 * k);
        canvas.save();
        canvas.clipRect(full);
        // Edge pixels stretched like the shader's clamped sampler.
        _photoPaint.shader = ImageShader(
          photo,
          TileMode.clamp,
          TileMode.clamp,
          _photoMatrix(dst),
          filterQuality: FilterQuality.low,
        );
        canvas.drawRect(full, _photoPaint);
        _photoPaint.shader = null;
        canvas.restore();
      }
    } else {
      shader
        ..setFloat(0, f.amount)
        ..setFloat(1, f.flow)
        ..setFloat(2, -12)
        ..setFloat(3, 10 * sy)
        ..setImageSampler(0, photo!, filterQuality: FilterQuality.low);
      canvas.drawRect(full, _shaderPaint..shader = shader);
    }

    if (_chrome == null || _chromeSize != size) {
      _chrome?.dispose();
      _chrome = _record(size);
      _chromeSize = size;
    }
    canvas.drawPicture(_chrome!);

    canvas.save();
    canvas.translate(30, 804 * sy);
    if (f.pop != 1) canvas.scale(f.pop);
    _text(canvas, '${f.number}', _anton, 128, 0, 0, 0xFFF6EA);
    canvas.restore();
  }

  static Float64List _photoMatrix(Rect dst) {
    final k = dst.width / 1024;
    return Float64List(16)
      ..[0] = k
      ..[5] = k
      ..[10] = 1
      ..[12] = dst.left
      ..[13] = dst.top
      ..[15] = 1;
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
