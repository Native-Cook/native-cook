import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

export 'engine.dart' show EtchSketchSignatureLayout, EtchSketchSignatureModel;

typedef _M = EtchSketchSignatureMotion;

abstract final class _C {
  static final root = rgb(0xECEAE5);
  static final ink = rgb(0x1F2328);
  static final mute = rgb(0x1F2328, .58);
  static final red = [rgb(0xE5493D), rgb(0xCB3129), rgb(0xA2221C)];
}

/// The two shaders and the frame's grain, loaded once.
abstract final class EtchSketchSignatureResources {
  static ui.FragmentProgram? screen, line;
  static ui.Image? grain;
  static Future<void>? _loading;
  static bool get ready => screen != null && line != null && grain != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    screen = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/etch_sketch_signature/screen.frag',
    );
    line = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/etch_sketch_signature/line.frag',
    );
    // 1.5 px per pt, 100 pt square: the hash the shaders use, as grey.
    const n = 150;
    final bytes = Uint8List(n * n * 4);
    for (var j = 0; j < n; j++) {
      for (var i = 0; i < n; i++) {
        final s = math.sin(i * 12.9898 + j * 78.233) * 43758.5453;
        final v = ((s - s.floorToDouble()) * 255).clamp(0, 255).toInt();
        final o = (j * n + i) * 4;
        bytes[o] = v;
        bytes[o + 1] = v;
        bytes[o + 2] = v;
        bytes[o + 3] = 255;
      }
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: n,
      height: n,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    grain = (await codec.getNextFrame()).image;
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

/// A proof-of-delivery screen whose signature pad is a red etch-a-sketch. The two knobs turn and
/// the stylus scrapes a stair-stepped "J" with a wavy flourish through the aluminium powder; then
/// the toy shakes, the powder resettles from the top and wipes the line, and it signs again.
/// Draw on the screen with a finger, turn a knob by dragging on it, or shake it clear with two fingers.
class EtchSketchSignature extends StatefulWidget {
  const EtchSketchSignature({
    super.key,
    this.autoPlay = false,
    this.previewTime,
  });

  /// Turns the knobs to sign a stair-stepped "J" with a flourish, then shakes it clear, every 10 s.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [EtchSketchSignatureMotion.loop]).
  final double? previewTime;

  static const loop = EtchSketchSignatureMotion.loop;

  @override
  State<EtchSketchSignature> createState() => EtchSketchSignatureState();
}

class EtchSketchSignatureState extends State<EtchSketchSignature>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = EtchSketchSignatureModel();
  final _repaint = ValueNotifier(0);
  EtchSketchSignatureLayout? layout;
  final _preview = EtchSketchSignatureEtch();
  ui.FragmentShader? screenShader, lipShader, coreShader;

  // Fingers on the powder screen.
  final _fingers = <int, Offset>{};
  Offset _start = Offset.zero;
  int? _knobPointer;
  Offset _knobStart = Offset.zero;

  bool get looping => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    model.onHaptic = HapticFeedback.lightImpact;
    if (EtchSketchSignatureResources.ready) {
      _shaders();
    } else {
      EtchSketchSignatureResources.load().then((_) {
        if (!mounted) return;
        _shaders();
        _repaint.value++;
      });
    }
  }

  void _shaders() {
    screenShader = EtchSketchSignatureResources.screen!.fragmentShader();
    lipShader = EtchSketchSignatureResources.line!.fragmentShader();
    coreShader = EtchSketchSignatureResources.line!.fragmentShader();
  }

  @override
  void dispose() {
    screenShader?.dispose();
    lipShader?.dispose();
    coreShader?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(EtchSketchSignature oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    final l = layout;
    if (l != null) model.step(0, looping, l);
    _repaint.value++;
  }

  @override
  bool get moving => widget.previewTime == null && (looping || !model.resting);

  @override
  void onTick(double now, double dt) {
    final l = layout;
    if (l != null) model.step(dt, looping, l);
    _repaint.value++;
  }

  /// The state drawn this frame.
  EtchSketchSignatureEtch etchFor(EtchSketchSignatureLayout l) {
    final t = widget.previewTime;
    if (t == null) return model.etch;
    _M.etchAt(t % _M.loop, l.sig, l.screen.top, l.screen.height, _preview);
    return _preview;
  }

  Path lineFor(EtchSketchSignatureLayout l, EtchSketchSignatureEtch e) {
    if (widget.previewTime != null) {
      _M.linePath(l.sig, e.drawn, _previewLine);
      return _previewLine;
    }
    return model.line(l, e);
  }

  final _previewLine = Path();

  void _wake() {
    _repaint.value++;
    wake();
  }

  // MARK: the screen pad

  Offset _centre() {
    var x = 0.0, y = 0.0;
    for (final p in _fingers.values) {
      x += p.dx;
      y += p.dy;
    }
    final n = math.max(1, _fingers.length);
    return Offset(x / n, y / n);
  }

  void _padDown(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    final first = _fingers.isEmpty;
    _fingers[e.pointer] = e.localPosition + l.screen.topLeft;
    final c = _centre();
    _start = c;
    if (first) {
      model.padStart(c, _fingers.length, l);
    } else {
      model.padMove(c, _fingers.length, 0);
    }
    _wake();
  }

  void _padMove(PointerMoveEvent e) {
    final l = layout;
    if (l == null || !_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.localPosition + l.screen.topLeft;
    final c = _centre();
    model.padMove(c, _fingers.length, (c - _start).distance);
  }

  void _padUp(PointerEvent e) {
    if (_fingers.remove(e.pointer) == null) return;
    if (_fingers.isEmpty) {
      model.padEnd();
    } else {
      _start = _centre();
    }
    _wake();
  }

  // MARK: the knobs

  Widget _knob(
    EtchSketchSignatureLayout l,
    double x,
    bool horizontal,
    String label,
  ) => Positioned(
    left: x - 44,
    top: l.knobY - 44,
    width: 88,
    height: 88,
    child: Semantics(
      label: label,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_knobPointer != null || widget.previewTime != null) return;
          _knobPointer = e.pointer;
          _knobStart = e.localPosition;
          model.knobStart(l);
          model.knobMove(Offset.zero, horizontal, l);
          _wake();
        },
        onPointerMove: (e) {
          if (e.pointer != _knobPointer) return;
          model.knobMove(e.localPosition - _knobStart, horizontal, l);
        },
        onPointerUp: (e) => _knobUp(e.pointer),
        onPointerCancel: (e) => _knobUp(e.pointer),
      ),
    ),
  );

  void _knobUp(int pointer) {
    if (pointer != _knobPointer) return;
    _knobPointer = null;
    model.knobEnd();
    _wake();
  }

  void clear() {
    final l = layout;
    if (l == null) return;
    model.clearButton(l);
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _C.root,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          var l = layout;
          if (l == null || !l.same(size, insets.top, insets.bottom)) {
            l = layout = EtchSketchSignatureLayout(
              size,
              insets.top,
              insets.bottom,
            );
            model.step(0, looping, l);
          }
          final s = l.screen;
          return Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _Painter(this, _repaint)),
                ),
              ),
              Positioned(
                left: s.left,
                top: s.top,
                width: s.width,
                height: s.height,
                child: Semantics(
                  label:
                      'Signature pad. Draw with your finger, or turn the knobs.',
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _padDown,
                    onPointerMove: _padMove,
                    onPointerUp: _padUp,
                    onPointerCancel: _padUp,
                  ),
                ),
              ),
              _knob(l, l.knobLX, true, 'Left knob: draws across'),
              _knob(l, l.knobRX, false, 'Right knob: draws up and down'),
              ..._texts(l),
              _actions(l),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _texts(EtchSketchSignatureLayout l) => [
    Positioned(
      left: 20,
      top: l.top + 12,
      width: l.width - 40,
      height: 24,
      child: IgnorePointer(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'PROOF OF DELIVERY',
                softWrap: false,
                style: typeStyle(
                  12,
                  _C.mute,
                  weight: FontWeight.w700,
                  kerning: 1.4,
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Step 2 of 2',
                softWrap: false,
                style: typeStyle(
                  13,
                  _C.mute,
                  weight: FontWeight.w600,
                  tabular: true,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    Positioned(
      left: 20,
      top: l.top + 42,
      width: l.width - 40,
      child: IgnorePointer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sign for parcel #A-2291',
              style: typeStyle(
                26,
                _C.ink,
                weight: FontWeight.w800,
                kerning: -.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Dana Whitfield · 14 Larch Lane, Apt 3',
              style: typeStyle(15, _C.mute, weight: FontWeight.w500),
            ),
          ],
        ),
      ),
    ),
    Positioned(
      left: 20,
      top: l.frame.bottom + 14,
      width: l.width - 40,
      child: IgnorePointer(
        child: Text(
          'Turn the knobs or draw · two fingers shake it clear',
          textAlign: TextAlign.center,
          style: typeStyle(13, _C.mute, weight: FontWeight.w500),
        ),
      ),
    ),
  ];

  Widget _actions(EtchSketchSignatureLayout l) {
    final clearW = (l.width - 32 - 12) / 3;
    final label = typeStyle(17, _C.ink, weight: FontWeight.w700);
    return Positioned(
      left: 16,
      top: l.buttonsTop,
      width: l.width - 32,
      height: 52,
      child: Row(
        children: [
          SizedBox(
            width: clearW,
            child: _Press(
              onTap: clear,
              semantics: 'Clear',
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: rgb(0x1F2328, .06),
                  shape: StadiumBorder(
                    side: BorderSide(color: rgb(0x1F2328, .12)),
                  ),
                ),
                child: Center(child: Text('Clear', style: label)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _repaint,
              builder: (context, _, child) => Opacity(
                opacity: .45 + .55 * _M.clamp01(etchFor(l).signed),
                child: child,
              ),
              child: _Press(
                onTap: () {},
                semantics: 'Confirm delivery',
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: _C.ink,
                    shape: const StadiumBorder(),
                    shadows: [
                      BoxShadow(
                        color: rgb(0x0A0C10, .2),
                        blurRadius: 22,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: rgb(0x0A0C10, .35),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      'Confirm delivery',
                      style: label.copyWith(color: rgb(0xF7F5F2)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Press extends StatefulWidget {
  const _Press({
    required this.onTap,
    required this.semantics,
    required this.child,
  });
  final VoidCallback onTap;
  final String semantics;
  final Widget child;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.semantics,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? .97 : 1,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutBack,
        child: widget.child,
      ),
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final EtchSketchSignatureState s;

  ui.Picture? _frame;
  EtchSketchSignatureLayout? _frameFor;
  bool _frameGrain = false;
  static final _ridges = _M.knobRidges(EtchSketchSignatureLayout.knobR);

  final _paint = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  ui.Picture _record(EtchSketchSignatureLayout l) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final f = l.frame, sc = l.screen;
    final body = RRect.fromRectAndRadius(f, const Radius.circular(34));
    // Red plastic frame: two shadows, a lit top edge, a darker lower lip, a little grain.
    for (final (blur, dy, a) in const [(34.0, 18.0, .28), (3.0, 2.0, .4)]) {
      c.drawRRect(
        body.shift(Offset(0, dy)),
        Paint()
          ..color = Color.fromRGBO(90, 20, 15, a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }
    c.drawRRect(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, f.top),
          Offset(0, f.bottom),
          _C.red,
          const [0, .5, 1],
        ),
    );
    final grain = EtchSketchSignatureResources.grain;
    if (grain != null) {
      c
        ..save()
        ..clipRRect(body)
        ..drawRRect(
          body,
          Paint()
            ..blendMode = BlendMode.softLight
            ..color = const Color.fromRGBO(0, 0, 0, .3)
            ..shader = ImageShader(
              grain,
              TileMode.repeated,
              TileMode.repeated,
              Float64List.fromList([
                1 / 1.5,
                0,
                0,
                0,
                0,
                1 / 1.5,
                0,
                0,
                0,
                0,
                1,
                0,
                0,
                0,
                0,
                1,
              ]),
              filterQuality: FilterQuality.none,
            ),
        )
        ..restore();
    }
    c
      ..drawRRect(
        RRect.fromRectAndRadius(f.deflate(1), const Radius.circular(33)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color.fromRGBO(255, 190, 180, .45),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(f.left + 6, f.bottom - 30, f.width - 12, 24),
          const Radius.circular(14),
        ),
        Paint()..color = const Color.fromRGBO(80, 10, 8, .12),
      );
    // The bezel around the powder screen.
    final bezel = sc.inflate(7);
    c.drawRRect(
      RRect.fromRectAndRadius(bezel, const Radius.circular(20)),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, bezel.top),
          Offset(0, bezel.bottom),
          [rgb(0x8E1A16), rgb(0xB32820), rgb(0xD5463A)],
          const [0, .5, 1],
        ),
    );
    // The label between the knobs.
    final label = textPainter(
      'SIGN HERE',
      typeStyle(
        11,
        rgb(0xF3CF7A),
        weight: FontWeight.w700,
        kerning: 3,
      ).copyWith(
        shadows: const [
          Shadow(
            color: Color.fromRGBO(90, 10, 6, .6),
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
    );
    paintBaseline(c, label, l.width / 2, l.knobY + 4, anchor: .5);
    // Knob bodies: a soft socket shadow, then cream plastic lit from the top left.
    const r = EtchSketchSignatureLayout.knobR;
    for (final kx in [l.knobLX, l.knobRX]) {
      c
        ..drawCircle(
          Offset(kx, l.knobY + 3),
          r + 1,
          Paint()..color = const Color.fromRGBO(70, 8, 6, .35),
        )
        ..drawCircle(
          Offset(kx, l.knobY + 4),
          r,
          Paint()
            ..color = const Color.fromRGBO(70, 8, 6, .4)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        )
        ..drawCircle(
          Offset(kx, l.knobY),
          r,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(kx - 9, l.knobY - 11),
              r * 1.5,
              [rgb(0xFFFFFC), rgb(0xEEEAE2), rgb(0xCFC8BC)],
              const [0, .5, 1],
            ),
        )
        ..drawCircle(
          Offset(kx, l.knobY),
          r - 9,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color.fromRGBO(255, 255, 255, .8),
        );
    }
    return rec.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    // The page: a soft warm gradient.
    canvas.drawRect(
      Offset.zero & size,
      _paint
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(.3 * size.width, size.height),
          [rgb(0xF4F3F0), rgb(0xECEAE5), rgb(0xE2DFD8)],
          const [0, .5, 1],
        ),
    );
    _paint.shader = null;
    final grainReady = EtchSketchSignatureResources.grain != null;
    if (_frame == null ||
        !identical(_frameFor, l) ||
        _frameGrain != grainReady) {
      _frame?.dispose();
      _frame = _record(l);
      _frameFor = l;
      _frameGrain = grainReady;
    }
    final e = s.etchFor(l);
    final c = l.toyCenter;
    canvas
      ..save()
      ..translate(e.wobble * 140 + c.dx, c.dy)
      ..rotate(e.wobble)
      ..translate(-c.dx, -c.dy)
      ..drawPicture(_frame!);
    final sc = l.screen;
    final screen = s.screenShader;
    final rr = RRect.fromRectAndRadius(sc, const Radius.circular(14));
    if (screen != null) {
      screen
        ..setFloat(0, sc.left)
        ..setFloat(1, sc.top)
        ..setFloat(2, sc.width)
        ..setFloat(3, sc.height)
        ..setFloat(4, e.wobble)
        ..setFloat(5, e.sweep)
        ..setFloat(6, e.band);
      canvas.drawRRect(rr, _paint..shader = screen);
      _paint.shader = null;
    } else {
      canvas.drawRRect(rr, _paint..color = rgb(0xC7C9CE));
    }
    final line = s.lineFor(l, e);
    final lip = s.lipShader, core = s.coreShader;
    if (lip != null && core != null) {
      // A faint light lip just below a dark graphite core, so it reads as a groove.
      lip
        ..setFloat(0, e.sweep - 1.3)
        ..setFloat(1, .97)
        ..setFloat(2, .98)
        ..setFloat(3, 1)
        ..setFloat(4, .6);
      core
        ..setFloat(0, e.sweep)
        ..setFloat(1, .16)
        ..setFloat(2, .17)
        ..setFloat(3, .19)
        ..setFloat(4, 1);
      canvas
        ..save()
        ..translate(0, 1.3)
        ..drawPath(
          line,
          _stroke
            ..strokeWidth = 1.5
            ..shader = lip,
        )
        ..restore()
        ..drawPath(
          line,
          _stroke
            ..strokeWidth = 1.9
            ..shader = core,
        );
      _stroke.shader = null;
    }
    // The stylus.
    canvas
      ..drawCircle(Offset(e.sx, e.sy), 2.4, _paint..color = rgb(0x3A3D42))
      ..drawCircle(
        Offset(e.sx, e.sy),
        1,
        _paint..color = const Color.fromRGBO(255, 255, 255, .5),
      );
    // The knobs' grip and marker dot turn with the stylus's travel.
    const r = EtchSketchSignatureLayout.knobR;
    for (var k = 0; k < 2; k++) {
      final kx = k == 0 ? l.knobLX : l.knobRX;
      final turn = k == 0
          ? (e.sx - l.sig.xs[0]) / _M.ptPerTurn
          : (e.sy - l.sig.ys[0]) / _M.ptPerTurn;
      canvas
        ..save()
        ..translate(kx, l.knobY)
        ..rotate(turn * math.pi * 2)
        ..drawPath(
          _ridges,
          _stroke
            ..strokeWidth = 1.4
            ..color = const Color.fromRGBO(120, 110, 95, .45),
        )
        ..drawCircle(
          const Offset(0, -r + 13),
          2.6,
          _paint..color = rgb(0xC9302A),
        )
        ..restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => true;
}
