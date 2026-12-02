import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PearlJewelDrawerMotion;

/// A keepsake page for a silver jewel box: the brushed lid lifts off its tray to show a hoop, a
/// pendant and two pearls, then settles. Dragging the lid upward lifts it by hand, and the
/// button opens it for the quiet period. With [autoPlay] it lifts and settles on an 8-second loop.
class PearlJewelDrawer extends StatefulWidget {
  const PearlJewelDrawer({super.key, this.autoPlay = true, this.previewTime});

  static const loop = PearlJewelDrawerMotion.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<PearlJewelDrawer> createState() => PearlJewelDrawerState();
}

/// The SwiftUI design frame (393 × 760 points, every view placed by its centre), scaled into the
/// safe area.
abstract final class PearlJewelDrawerLayout {
  static const width = 393.0, height = 760.0;

  /// The artwork canvas (337 × 330 centred at 196.5, 385) and the button (337 × 54 at 680).
  static const artwork = Rect.fromLTWH(28, 220, 337, 330);
  static const button = Rect.fromLTWH(28, 653, 337, 54);

  /// The system font's line box: 1.193 em.
  static double lineBox(double size) => size * 1.193;

  /// New York's line box as the recording measures it (two 38 pt lines 40.4 apart): 1.09 em.
  static double serifBox(double size) => size * 1.09;
}

class PearlJewelDrawerState extends State<PearlJewelDrawer>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  double _loopTime = 0;
  double? _manual;
  bool _touching = false, _detent = false;
  double _release = 0, _dragStart = 0;

  /// The button has been pressed once: its label reads "Reveal collection".
  bool activated = false;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _onLid = false, _onButton = false, _pressed = false;
  double _pressAt = -10, _pressFrom = 0;
  Offset _origin = Offset.zero;
  double _scale = 1;

  bool get _previewing => widget.previewTime != null;

  /// The lid's lift, 0 (closed) ... 1 (open), on this frame.
  double get pose {
    if (reducedMotion) return _M.reducedPose;
    final preview = widget.previewTime;
    if (preview != null) return _M.pose(preview % _M.loop);
    final manual = _manual;
    if (manual != null) {
      return _touching ? manual : _M.released(manual, now - _release);
    }
    return widget.autoPlay ? _M.pose(_loopTime) : 0;
  }

  /// The button's press, 0 ... 1, eased out over 0.13 s each way.
  double get press {
    final k = ease(Curves.easeOut, (now - _pressAt) / _M.press);
    return _pressFrom + ((_pressed ? 1 : 0) - _pressFrom) * k;
  }

  bool get _pressMoving => now - _pressAt < _M.press;

  @override
  bool get moving =>
      !_previewing &&
      (_pressMoving ||
          !reducedMotion && (_manual == null ? widget.autoPlay : !_touching));

  @override
  void initState() {
    super.initState();
    // The layout exists from the first build; wake once it is on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void onTick(double now, double dt) {
    if (_manual == null) {
      if (widget.autoPlay && !reducedMotion) {
        _loopTime = (_loopTime + dt) % _M.loop;
      }
    } else if (!_touching && now - _release >= _M.hold + _M.settle) {
      _manual = null;
      _loopTime = 0;
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _manual = null;
    _touching = false;
    _loopTime = 0;
    _frame.value++;
  }

  @override
  void didUpdateWidget(PearlJewelDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  Offset _design(Offset p) => (p - _origin) / _scale;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    _pressFrom = press;
    _pressed = value;
    _pressAt = now;
    _frame.value++;
    wake();
  }

  void _pointerDown(PointerDownEvent event) {
    if (_previewing || _pointer != null) return;
    _pointer = event.pointer;
    final p = _design(event.localPosition);
    _down = p;
    _onLid = PearlJewelDrawerLayout.artwork.contains(p);
    _onButton = PearlJewelDrawerLayout.button.contains(p);
    if (_onButton) _setPressed(true);
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final p = _design(event.localPosition);
    if (_onButton) {
      _setPressed(PearlJewelDrawerLayout.button.inflate(30).contains(p));
      return;
    }
    if (!_onLid) return;
    if (!_touching) {
      if ((p - _down).distance < 1) return;
      _dragStart = pose;
      _touching = true;
      _detent = false;
    }
    final next = (_dragStart - (p.dy - _down.dy) / (_M.dragSpan * _scale))
        .clamp(0.0, 1.0);
    _manual = next;
    if (next > .85 && !_detent) {
      _detent = true;
      HapticFeedback.lightImpact();
    }
    _frame.value++;
  }

  void _pointerUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_onButton) {
      final inside = _pressed && event is PointerUpEvent;
      _setPressed(false);
      if (inside) openKeepsake();
    }
    if (_touching) {
      _touching = false;
      _release = now;
    }
    _onButton = _onLid = false;
    _frame.value++;
    wake();
  }

  /// The button's action: opens the lid for the quiet period and marks the collection revealed.
  void openKeepsake() {
    if (_previewing) return;
    setState(() => activated = true);
    _manual = 1;
    _touching = false;
    _release = now;
    HapticFeedback.selectionClick();
    _frame.value++;
    wake();
  }

  void _lift(bool up) {
    if (_previewing) return;
    _manual = up ? 1 : 0;
    _touching = false;
    _release = now;
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final w = size.width - padding.horizontal;
        final h = size.height - padding.vertical;
        _scale = math.min(
          w / PearlJewelDrawerLayout.width,
          h / PearlJewelDrawerLayout.height,
        );
        _origin = Offset(
          padding.left + (w - PearlJewelDrawerLayout.width * _scale) / 2,
          padding.top + (h - PearlJewelDrawerLayout.height * _scale) / 2,
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: CustomPaint(
            size: size,
            painter: _Painter(this, _origin, _scale, activated),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }
}

const _paper = 0xECEBE6, _ink = 0x272832, _accent = 0x7C2544;

class _Painter extends CustomPainter {
  _Painter(this.state, this.origin, this.scale, this.activated)
    : super(repaint: state._frame);
  final PearlJewelDrawerState state;
  final Offset origin;
  final double scale;
  final bool activated;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _shadow = Paint();
  static final _base = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(65, 61, 207, 258),
    const Radius.circular(32),
  );
  static final _basePath = Path()..addRSuperellipse(_base);
  static final _interior = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(76, 72, 185, 234),
    const Radius.circular(25),
  );
  static final _buttonShape = RSuperellipse.fromRectAndRadius(
    PearlJewelDrawerLayout.button,
    const Radius.circular(18),
  );
  static final _silver = [rgb(0xFEFEFA), rgb(0xB7BAB5), rgb(0xECEDE7)];
  static const _thirds = [0.0, .5, 1.0];
  static final _trayShader = ui.Gradient.linear(
    const Offset(65, 70),
    const Offset(272, 305),
    _silver,
    _thirds,
  );
  static final _lidShader = ui.Gradient.linear(
    const Offset(62, 61),
    const Offset(280, 319),
    _silver,
    _thirds,
  );
  static final _interiorShader = ui.Gradient.linear(
    const Offset(76, 72),
    const Offset(261, 306),
    [rgb(0x565A53), rgb(0x858B7F)],
  );
  static final _leafShader = ui.Gradient.linear(
    const Offset(-5, 0),
    const Offset(5, 0),
    _silver,
    _thirds,
  );
  static final _pearlShaders = [
    for (final (x, y) in const [(214.0, 279.0), (231.0, 287.0)])
      ui.Gradient.radial(Offset(x - 2, y - 2), 9, [
        rgb(0xFFFFFF),
        rgb(0xBEC3BA),
        rgb(0x737A70),
      ], _thirds),
  ];
  static final _leaf = Rect.fromCenter(
    center: Offset.zero,
    width: 10,
    height: 4,
  );

  /// SF Symbol `square.stack` (15 pt medium) in a 15 × 15 box: a square with two layers above it.
  static final Path _stackIcon = Path()
    ..addRRect(RRect.fromLTRBR(1.5, 5, 13.5, 14, const Radius.circular(2.2)))
    ..moveTo(3.2, 3)
    ..lineTo(11.8, 3)
    ..moveTo(5, 1)
    ..lineTo(10, 1);

  /// SF Symbol `arrow.up.right` (15 pt semibold) in a 13 × 13 box.
  static final Path _arrowIcon = Path()
    ..moveTo(2, 11)
    ..lineTo(11, 2)
    ..moveTo(3.6, 2)
    ..lineTo(11, 2)
    ..lineTo(11, 9.4);

  /// SF Symbol `checkmark` (15 pt semibold) in a 14 × 13 box.
  static final Path _checkIcon = Path()
    ..moveTo(1.5, 7.2)
    ..lineTo(5.4, 11.4)
    ..lineTo(12.6, 1.6);

  TextStyle _style(
    double size,
    double alpha, {
    FontWeight? weight,
    double kerning = 0,
    int color = _ink,
    bool serif = false,
    bool mono = false,
  }) {
    final style = typeStyle(
      size,
      rgb(color, alpha),
      weight: weight,
      kerning: kerning,
      family: serif
          ? '.AppleSystemUIFontSerif'
          : (mono ? '.AppleSystemUIFontMonospaced' : null),
    );
    if (serif) {
      // New York sets old-style figures in the recording ("03").
      return style.copyWith(
        fontFamilyFallback: ['New York', 'Georgia'],
        fontFeatures: const [ui.FontFeature.oldstyleFigures()],
      );
    }
    if (mono) {
      return style.copyWith(fontFamilyFallback: ['Menlo', systemFamily(size)]);
    }
    return style;
  }

  /// Width of [painter]'s visible run: SwiftUI's tracking trails the last glyph.
  static double _run(TextPainter painter, TextStyle style) =>
      painter.width - (style.letterSpacing ?? 0);

  /// [text] in its line box centred on ([x], [y]), anchored at [anchor].
  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double y, {
    double anchor = .5,
  }) {
    final painter = textPainter(text, style);
    final width = anchor == .5 ? _run(painter, style) : painter.width;
    painter.paint(canvas, Offset(x - anchor * width, y - painter.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(rgb(_paper), BlendMode.src);
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(scale);
    _chrome(canvas);
    canvas
      ..save()
      ..translate(
        PearlJewelDrawerLayout.artwork.left,
        PearlJewelDrawerLayout.artwork.top,
      );
    _artwork(canvas, state.pose);
    canvas.restore();
    _button(canvas);
    canvas.restore();
  }

  void _chrome(Canvas canvas) {
    // Header: icon, label, the finish.
    canvas
      ..save()
      ..translate(28, 32 - 7.5);
    _stroke
      ..color = rgb(_ink)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(_stackIcon, _stroke);
    canvas.restore();
    _text(
      canvas,
      'FORME / LITTLE TREASURES',
      _style(10, 1, weight: FontWeight.w600, kerning: 1.8),
      28 + 15 + 8,
      32,
      anchor: 0,
    );
    final silver = _style(10, .55, mono: true);
    _text(canvas, 'SILVER', silver, 365, 32, anchor: 1);

    // The title: two New York lines, -1 pt of line spacing, centred on y 118.
    final title = _style(
      38,
      1,
      weight: FontWeight.w600,
      kerning: -1.2,
      serif: true,
    );
    final line = PearlJewelDrawerLayout.serifBox(38);
    _text(canvas, 'Keep the', title, 196.5, 118 - (line - 1) / 2);
    _text(canvas, 'little things.', title, 196.5, 118 + (line - 1) / 2);
    _text(
      canvas,
      'A quiet place for your favorites.',
      _style(13, .6),
      196.5,
      186,
    );

    // The detail row: two serif figures over captions, a hairline between them.
    final figure = _style(22, 1, serif: true);
    final caption = _style(8, 1, kerning: 1.5);
    final columnH =
        PearlJewelDrawerLayout.serifBox(22) +
        6 +
        PearlJewelDrawerLayout.lineBox(8);
    double columnW(String a, String b) => math.max(
      _run(textPainter(a, figure), figure),
      _run(textPainter(b, caption), caption),
    );
    final left = columnW('03', 'TREASURES');
    final right = columnW('Silver', 'COLLECTION');
    final x0 = 196.5 - (left + 24 + 1 + 24 + right) / 2;
    final top = 591 - columnH / 2;
    final figureY = top + PearlJewelDrawerLayout.serifBox(22) / 2;
    final captionY = top + columnH - PearlJewelDrawerLayout.lineBox(8) / 2;
    _text(canvas, '03', figure, x0 + left / 2, figureY);
    _text(canvas, 'TREASURES', caption, x0 + left / 2, captionY);
    _fill.color = rgb(_ink, .15);
    canvas.drawRect(Rect.fromLTWH(x0 + left + 24, 591 - 16.5, 1, 33), _fill);
    final rx = x0 + left + 49 + right / 2;
    _text(canvas, 'Silver', figure, rx, figureY);
    _text(canvas, 'COLLECTION', caption, rx, captionY);

    _text(
      canvas,
      'DRAG THE LID UPWARD',
      _style(9, .45, weight: FontWeight.w500, kerning: 1.6),
      196.5,
      735,
    );
  }

  void _button(Canvas canvas) {
    final press = state.reducedMotion ? 0.0 : state.press;
    final opacity = 1 - .2 * state.press;
    final shape = PearlJewelDrawerLayout.button;
    paintAbout(canvas, shape.center, scale: 1 - .03 * press, () {
      paintGroup(canvas, shape, opacity, () {
        _fill.color = rgb(_accent);
        canvas.drawRSuperellipse(_buttonShape, _fill);
        final label = activated ? 'Reveal collection' : 'Open keepsake';
        final style = _style(15, 1, weight: FontWeight.w600, color: 0xFFFFFF);
        final painter = textPainter(label, style);
        const iconW = 13.0;
        final x = shape.center.dx - (iconW + 9 + painter.width) / 2;
        canvas
          ..save()
          ..translate(x, shape.center.dy - 6.5);
        _stroke
          ..color = rgb(0xFFFFFF)
          ..strokeWidth = 1.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(activated ? _checkIcon : _arrowIcon, _stroke);
        _stroke.strokeJoin = StrokeJoin.miter;
        canvas.restore();
        painter.paint(
          canvas,
          Offset(x + iconW + 9, shape.center.dy - painter.height / 2),
        );
      });
    });
  }

  /// SwiftUI `.shadow(color:radius:x:y:)` under [shape]: blurred by radius / 2.
  void _shadowOf(Canvas canvas, double alpha, double radius, Offset offset) {
    _shadow
      ..color = rgb(0, alpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2);
    canvas.drawPath(_basePath.shift(offset), _shadow);
  }

  void _artwork(Canvas canvas, double p) {
    canvas
      ..translate(30.3, 49)
      ..scale(.82);

    // The tray, its two shadows and rim, then the dark interior.
    _shadowOf(canvas, .2, 18, const Offset(0, 12));
    _shadowOf(canvas, .25, 2, const Offset(0, 2));
    _fill
      ..color = rgb(0)
      ..shader = _trayShader;
    canvas.drawRSuperellipse(_base, _fill);
    _stroke
      ..color = rgb(0xFFFFFF, .95)
      ..strokeWidth = 1.5;
    canvas.drawRSuperellipse(_base, _stroke);
    _fill.shader = _interiorShader;
    canvas.drawRSuperellipse(_interior, _fill);
    _fill.shader = null;

    // The treasures rise 5 points with the lid.
    canvas
      ..save()
      ..translate(0, -5 * p);
    const hoop = Rect.fromLTWH(105, 254, 44, 44);
    _stroke
      ..color = rgb(0xDFE2DA)
      ..strokeWidth = 3;
    canvas.drawOval(hoop, _stroke);
    _stroke
      ..color = rgb(0xFFFFFF, .7)
      ..strokeWidth = 1;
    canvas.drawOval(hoop, _stroke);
    _stroke
      ..color = rgb(0xECEEE4)
      ..strokeWidth = 3;
    canvas.drawOval(const Rect.fromLTWH(164, 222, 38, 38), _stroke);
    _fill
      ..color = rgb(0)
      ..shader = _leafShader;
    for (var i = 0; i < 16; i++) {
      final a = i * 2 * math.pi / 16;
      canvas
        ..save()
        ..translate(183 + math.cos(a) * 26, 241 + math.sin(a) * 26)
        ..rotate(a)
        ..drawOval(_leaf, _fill)
        ..restore();
    }
    _fill.shader = _pearlShaders[0];
    canvas.drawCircle(const Offset(214, 279), 6, _fill);
    _fill.shader = _pearlShaders[1];
    canvas.drawCircle(const Offset(231, 287), 6, _fill);
    _fill.shader = null;
    canvas.restore();

    // The lid: lifted 108 points and turned 4 degrees about its centre, with a deepening shadow.
    canvas
      ..save()
      ..translate(168.5, 190 - 108 * p)
      ..rotate(4 * p * math.pi / 180)
      ..translate(-168.5, -190);
    final radius = 4 + 10 * p;
    final offset = Offset(2, 4 + 8 * p);
    _shadowOf(canvas, .18, radius, offset);
    _fill
      ..color = rgb(0)
      ..shader = _lidShader;
    canvas.drawRSuperellipse(_base, _fill);
    _fill.shader = null;
    canvas
      ..save()
      ..clipRSuperellipse(_base);
    _stroke.strokeWidth = .7;
    for (var i = 0; i < 53; i++) {
      _stroke.color = rgb(0xFFFFFF, i.isEven ? .12 : .04);
      canvas.drawLine(
        Offset(65, 63 + i * 5.0),
        Offset(272, 60 + i * 5.0),
        _stroke,
      );
    }
    canvas.restore();
    _stroke
      ..color = rgb(0xFFFFFF, .9)
      ..strokeWidth = 1.5;
    canvas.drawRSuperellipse(_base, _stroke);

    // The seal: its shadow (the lid's filter applies to every shape on it), the disc, the ring.
    _shadow
      ..color = rgb(0, .18)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2);
    const disc = Rect.fromLTWH(130.5, 152, 76, 76);
    canvas.drawOval(disc.shift(offset), _shadow);
    _fill.color = rgb(_accent);
    canvas.drawOval(disc, _fill);
    _stroke
      ..color = rgb(0x4D172A)
      ..strokeWidth = 6;
    canvas.drawOval(const Rect.fromLTWH(151, 172, 34, 34), _stroke);
    _text(canvas, 'FORME', _style(9, .6, weight: FontWeight.w500), 168.5, 263);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.origin != origin || old.scale != scale || old.activated != activated;

  @override
  bool shouldRebuildSemantics(_Painter old) => shouldRepaint(old);

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    Rect box(Rect r) => Rect.fromLTWH(
      origin.dx + r.left * scale,
      origin.dy + r.top * scale,
      r.width * scale,
      r.height * scale,
    );
    final open = state.pose > .7;
    const opened = 'Three silver treasures revealed', closed = 'Lid closed';
    return [
      CustomPainterSemantics(
        rect: box(PearlJewelDrawerLayout.artwork),
        properties: SemanticsProperties(
          label: 'Pearl Jewel Drawer',
          hint: 'Drag the lid upward',
          value: open ? opened : closed,
          increasedValue: opened,
          decreasedValue: closed,
          textDirection: TextDirection.ltr,
          onIncrease: () => state._lift(true),
          onDecrease: () => state._lift(false),
        ),
      ),
      CustomPainterSemantics(
        rect: box(PearlJewelDrawerLayout.button),
        properties: SemanticsProperties(
          label: activated ? 'Reveal collection' : 'Open keepsake',
          button: true,
          textDirection: TextDirection.ltr,
          onTap: state.openKeepsake,
        ),
      ),
    ];
  };
}
