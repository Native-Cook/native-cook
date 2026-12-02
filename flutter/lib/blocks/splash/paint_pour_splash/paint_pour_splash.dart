import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _dir = 'lib/blocks/splash/paint_pour_splash';

/// The shader and the photograph, loaded once (tests await [load] in `runAsync`).
abstract final class PaintPourResources {
  static ui.FragmentProgram? program;
  static ui.Image? image;
  static Future<void>? _loading;
  static bool get ready => program != null && image != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      '$_dir/paint_pour_splash.frag',
    );
    final data = await rootBundle.load('$_dir/assets/paint.webp');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    image = frame.image;
  }
}

/// Paint Pour Splash — the launch screen of "Hue", a paint brand: a photograph of rainbow paint
/// pouring from a tin into a splash, brought to life by one fragment shader. The stream slides
/// down in two cross-faded phases with a little noise (two identical 2 s cycles, loop 4 s) and the
/// pool ripples out from the splash; "Hue" and "Colour for every wall." sit right-aligned over it.
///
/// No touch, as in Swift. Reduced motion: the photograph itself, still (its edge columns stretched
/// to the sides). With `autoPlay` off the shader holds the loop's first frame.
class PaintPourSplash extends StatefulWidget {
  const PaintPourSplash({super.key, this.autoPlay = true, this.previewTime});

  /// Lets the paint pour.
  final bool autoPlay;

  /// Freezes the loop at this time (taken `% loop`); for tests and stills.
  final double? previewTime;

  static const loop = PaintPourMotion.loop;

  @override
  State<PaintPourSplash> createState() => PaintPourSplashState();
}

class PaintPourSplashState extends State<PaintPourSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  late final _painter = _PaintPourPainter(this);

  /// The loop's clock, 0...[PaintPourMotion.loop].
  double clock = 0;

  bool get _previewing => widget.previewTime != null;

  /// What the painter shows: the shader's time, or null for the still photograph.
  double? get shaderTime {
    if (reducedMotion) return null;
    final preview = widget.previewTime;
    if (preview != null) return PaintPourMotion.shaderTime(preview);
    return clock;
  }

  @override
  bool get moving => !_previewing && widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    if (!PaintPourResources.ready) {
      PaintPourResources.load().then((_) {
        if (mounted) frame.value++;
      });
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    clock = 0;
    frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    clock = (clock + dt) % PaintPourMotion.loop;
    frame.value++;
  }

  @override
  void didUpdateWidget(PaintPourSplash old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay && !widget.autoPlay) clock = 0;
    frame.value++;
    wake();
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    label: PaintPourMotion.label,
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(painter: _painter, size: Size.infinite),
      ),
    ),
  );
}

class _PaintPourPainter extends CustomPainter {
  _PaintPourPainter(this.state) : super(repaint: state.frame);

  final PaintPourSplashState state;
  ui.FragmentShader? _shader;
  final _fill = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;

  static const _plain = [
    ui.FontFeature.disable('kern'),
    ui.FontFeature.disable('liga'),
    ui.FontFeature.disable('calt'),
  ];
  static final _word = TextStyle(
    fontFamily: 'PaintPourSplashArchivoExpandedBlack',
    fontSize: PaintPourMotion.wordSize,
    color: PaintPourMotion.wordInk,
    fontFeatures: _plain,
  );
  static final _line = TextStyle(
    fontFamily: 'PaintPourSplashInterMedium',
    fontSize: PaintPourMotion.lineSize,
    color: PaintPourMotion.lineInk,
    fontFeatures: _plain,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = PaintPourMotion.paper);
    final image = PaintPourResources.image;
    final program = PaintPourResources.program;
    final time = state.shaderTime;
    if (image != null) {
      if (time == null || program == null) {
        _still(canvas, size, image);
      } else {
        final shader = _shader ??= program.fragmentShader()
          ..setImageSampler(0, image, filterQuality: FilterQuality.low);
        shader
          ..setFloat(0, size.width)
          ..setFloat(1, size.height)
          ..setFloat(2, time);
        canvas.drawRect(
          Offset.zero & size,
          _fill
            ..color = const Color(0xFFFFFFFF)
            ..shader = shader,
        );
        _fill.shader = null;
      }
    }
    final fy = size.height / PaintPourMotion.designHeight;
    _run(
      canvas,
      PaintPourMotion.word,
      _word,
      size.width - PaintPourMotion.wordRight,
      PaintPourMotion.wordBaseline * fy,
      PaintPourMotion.wordTracking,
    );
    for (var i = 0; i < 2; i++) {
      _run(
        canvas,
        PaintPourMotion.lines[i],
        _line,
        size.width - PaintPourMotion.lineRight,
        PaintPourMotion.lineBaselines[i] * fy,
        0,
      );
    }
  }

  /// One glyph after another at its own advance plus [tracking], the run ending at [right]
  /// (no trailing tracking), as Swift's CoreText glyph run.
  void _run(
    Canvas canvas,
    String text,
    TextStyle style,
    double right,
    double baseline,
    double tracking,
  ) {
    var width = tracking * (text.length - 1);
    for (var i = 0; i < text.length; i++) {
      width += textPainter(text[i], style).width;
    }
    var x = right - width;
    for (var i = 0; i < text.length; i++) {
      final glyph = textPainter(text[i], style);
      paintBaseline(canvas, glyph, x, baseline);
      x += glyph.width + tracking;
    }
  }

  /// The photograph fitted to the height, its edge columns stretched to the sides.
  void _still(Canvas canvas, Size size, ui.Image image) {
    final rect = PaintPourMotion.imageRect(size);
    final w = image.width.toDouble(), h = image.height.toDouble();
    canvas.drawImageRect(image, Rect.fromLTWH(0, 0, w, h), rect, _image);
    if (rect.left > 0) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, 1, h),
        Rect.fromLTRB(0, 0, rect.left, size.height),
        _image,
      );
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(w - 1, 0, 1, h),
        Rect.fromLTRB(rect.right, 0, size.width, size.height),
        _image,
      );
    }
  }

  @override
  bool shouldRepaint(_PaintPourPainter old) => false;
}
