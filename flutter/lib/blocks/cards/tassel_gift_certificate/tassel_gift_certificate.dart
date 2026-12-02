import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = TasselGiftCertificateMotion;

/// An ivory gift certificate over a burgundy backing on warm paper, tied at a gold eyelet with a
/// cord and twenty-four fine strands. Dragging sideways on the artwork fans the tassel while the
/// paper turns a little; the button saves the keepsake (its copy changes) and fans it for the
/// quiet period. With [autoPlay] the tassel fans and falls back on an 8-second loop.
class TasselGiftCertificate extends StatefulWidget {
  const TasselGiftCertificate({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = TasselGiftCertificateMotion.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<TasselGiftCertificate> createState() => TasselGiftCertificateState();
}

/// The SwiftUI design frame (393 × 760 points, every view placed by its centre), scaled into the
/// safe area.
abstract final class TasselGiftCertificateLayout {
  static const width = 393.0, height = 760.0;

  /// The artwork canvas (337 × 330 centred at 196.5, 385) and the button (337 × 54 at 680).
  static const artwork = Rect.fromLTWH(28, 220, 337, 330);
  static const button = Rect.fromLTWH(28, 653, 337, 54);

  /// The system font's line box: 1.193 em.
  static double lineBox(double size) => size * 1.193;

  /// New York's line box as the recording measures it (two 38 pt lines 40.4 apart): 1.09 em.
  static double serifBox(double size) => size * 1.09;
}

class TasselGiftCertificateState extends State<TasselGiftCertificate>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  double _loopTime = 0;
  double? _manual;
  bool _touching = false, _detent = false;
  double _release = 0, _dragStart = 0;

  /// The button has been pressed once: its label reads "Saved to keepsakes".
  bool activated = false;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _onArt = false, _onButton = false, _pressed = false;
  double _pressAt = -10, _pressFrom = 0;
  Offset _origin = Offset.zero;
  double _scale = 1;

  bool get _previewing => widget.previewTime != null;

  /// The tassel's fan, 0 (hanging) ... 1 (fanned), on this frame.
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
  void didUpdateWidget(TasselGiftCertificate oldWidget) {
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
    _onArt = TasselGiftCertificateLayout.artwork.contains(p);
    _onButton = TasselGiftCertificateLayout.button.contains(p);
    if (_onButton) _setPressed(true);
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final p = _design(event.localPosition);
    if (_onButton) {
      _setPressed(TasselGiftCertificateLayout.button.inflate(30).contains(p));
      return;
    }
    if (!_onArt) return;
    if (!_touching) {
      if ((p - _down).distance < 1) return;
      _dragStart = pose;
      _touching = true;
      _detent = false;
    }
    final next = (_dragStart + (p.dx - _down.dx) / (_M.dragSpan * _scale))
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
      if (inside) saveKeepsake();
    }
    if (_touching) {
      _touching = false;
      _release = now;
    }
    _onButton = _onArt = false;
    _frame.value++;
    wake();
  }

  /// The button's action: fans the tassel for the quiet period and marks the keepsake saved.
  void saveKeepsake() {
    if (_previewing) return;
    setState(() => activated = true);
    _manual = 1;
    _touching = false;
    _release = now;
    HapticFeedback.selectionClick();
    _frame.value++;
    wake();
  }

  void _fan(bool fanned) {
    if (_previewing) return;
    _manual = fanned ? 1 : 0;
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
          w / TasselGiftCertificateLayout.width,
          h / TasselGiftCertificateLayout.height,
        );
        _origin = Offset(
          padding.left + (w - TasselGiftCertificateLayout.width * _scale) / 2,
          padding.top + (h - TasselGiftCertificateLayout.height * _scale) / 2,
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

const _paper = 0xEEE8E1, _ink = 0x272832, _accent = 0x731C38;

class _Painter extends CustomPainter {
  _Painter(this.state, this.origin, this.scale, this.activated)
    : super(repaint: state._frame);
  final TasselGiftCertificateState state;
  final Offset origin;
  final double scale;
  final bool activated;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _round = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _shadow = Paint()
    ..color = rgb(0, .13)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  static final _thread = Path();
  static final _buttonShape = RSuperellipse.fromRectAndRadius(
    TasselGiftCertificateLayout.button,
    const Radius.circular(18),
  );
  static final _backing = RRect.fromRectAndRadius(
    const Rect.fromLTWH(56, 55, 225, 262),
    const Radius.circular(3),
  );
  static final _paperCard = RRect.fromRectAndRadius(
    const Rect.fromLTWH(58, 75, 220, 233),
    const Radius.circular(3),
  );

  /// The header's mark as the recording shows it: SF Symbol `sparkle` outlined (15 pt medium), a
  /// four-point star with concave sides in a 15 × 15 box (the Swift source names `gift`).
  static final Path _markIcon = Path()
    ..moveTo(7.5, .8)
    ..quadraticBezierTo(8.4, 6.6, 14.2, 7.5)
    ..quadraticBezierTo(8.4, 8.4, 7.5, 14.2)
    ..quadraticBezierTo(6.6, 8.4, .8, 7.5)
    ..quadraticBezierTo(6.6, 6.6, 7.5, .8)
    ..close();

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
        TasselGiftCertificateLayout.artwork.left,
        TasselGiftCertificateLayout.artwork.top,
      );
    _artwork(canvas, state.pose);
    canvas.restore();
    _button(canvas);
    canvas.restore();
  }

  void _chrome(Canvas canvas) {
    // Header: icon, label, the number.
    canvas
      ..save()
      ..translate(28, 32 - 7.5);
    _round
      ..color = rgb(_ink)
      ..strokeWidth = 1.4;
    canvas.drawPath(_markIcon, _round);
    canvas.restore();
    _text(
      canvas,
      'ATELIER / A SMALL GIFT',
      _style(10, 1, weight: FontWeight.w600, kerning: 1.8),
      28 + 15 + 8,
      32,
      anchor: 0,
    );
    _text(canvas, '0148', _style(10, .55, mono: true), 365, 32, anchor: 1);

    // The title: two New York lines, -1 pt of line spacing, centred on y 118.
    final title = _style(
      38,
      1,
      weight: FontWeight.w600,
      kerning: -1.2,
      serif: true,
    );
    final line = TasselGiftCertificateLayout.serifBox(38);
    _text(canvas, 'Something', title, 196.5, 118 - (line - 1) / 2);
    _text(canvas, 'just for you.', title, 196.5, 118 + (line - 1) / 2);
    _text(
      canvas,
      'A keepsake for a moment of your own.',
      _style(13, .6),
      196.5,
      186,
    );

    // The detail: a serif line over a tracked caption, 8 pt apart, centred on y 591.
    final serifH = TasselGiftCertificateLayout.serifBox(17);
    final captionH = TasselGiftCertificateLayout.lineBox(8);
    final top = 591 - (serifH + 8 + captionH) / 2;
    _text(
      canvas,
      activated
          ? 'Saved to your keepsakes'
          : 'A small gesture. A lasting memory.',
      _style(17, 1, serif: true),
      196.5,
      top + serifH / 2,
    );
    _text(
      canvas,
      'THOUGHTFULLY CHOSEN  /  NO. 0148',
      _style(8, .5, kerning: 1.7),
      196.5,
      top + serifH + 8 + captionH / 2,
    );

    _text(
      canvas,
      'DRAG SIDEWAYS ON THE TASSEL',
      _style(9, .45, weight: FontWeight.w500, kerning: 1.6),
      196.5,
      735,
    );
  }

  void _button(Canvas canvas) {
    final press = state.reducedMotion ? 0.0 : state.press;
    final opacity = 1 - .2 * state.press;
    final shape = TasselGiftCertificateLayout.button;
    paintAbout(canvas, shape.center, scale: 1 - .03 * press, () {
      paintGroup(canvas, shape, opacity, () {
        _fill.color = rgb(_accent);
        canvas.drawRSuperellipse(_buttonShape, _fill);
        final label = activated ? 'Saved to keepsakes' : 'Save keepsake';
        final style = _style(15, 1, weight: FontWeight.w600, color: 0xFFFFFF);
        final painter = textPainter(label, style);
        final iconW = activated ? 14.0 : 13.0;
        final x = shape.center.dx - (iconW + 9 + painter.width) / 2;
        canvas
          ..save()
          ..translate(x, shape.center.dy - 6.5);
        _round
          ..color = rgb(0xFFFFFF)
          ..strokeWidth = 1.9;
        canvas.drawPath(activated ? _checkIcon : _arrowIcon, _round);
        canvas.restore();
        painter.paint(
          canvas,
          Offset(x + iconW + 9, shape.center.dy - painter.height / 2),
        );
      });
    });
  }

  /// `translate(168, 190) rotate(deg) translate(-168, -190)`: the Canvas' own pivot.
  static void _turn(Canvas canvas, double degrees) {
    canvas
      ..translate(168, 190)
      ..rotate(degrees * math.pi / 180)
      ..translate(-168, -190);
  }

  void _artwork(Canvas canvas, double p) {
    // The burgundy backing with its soft shadow.
    canvas.save();
    _turn(canvas, -7 + p * 1.5);
    canvas.drawRRect(_backing.shift(const Offset(0, 10)), _shadow);
    _fill.color = rgb(_accent);
    canvas.drawRRect(_backing, _fill);
    canvas.restore();

    // The ivory certificate and its print.
    canvas.save();
    _turn(canvas, 2 + p * 1.5);
    _fill.color = rgb(0xFFFCF5);
    canvas.drawRRect(_paperCard, _fill);
    _stroke
      ..color = rgb(0xFFFFFF, .7)
      ..strokeWidth = 1;
    canvas.drawRRect(_paperCard, _stroke);
    _fill.color = rgb(_accent);
    for (var i = 0; i < 12; i++) {
      canvas.drawOval(Rect.fromLTWH(65 + i * 18.0, 300, 8, 8), _fill);
    }
    _text(canvas, 'GIFT', _style(36, 1, weight: FontWeight.w600), 168, 135);
    _text(
      canvas,
      'FOR A LITTLE MOMENT',
      _style(9, 1, weight: FontWeight.w600, color: _accent),
      168,
      167,
    );
    _text(canvas, 'TO     Someone wonderful', _style(10, .7), 166, 216);
    _stroke.color = rgb(_ink, .15);
    canvas.drawLine(const Offset(81, 235), const Offset(254, 235), _stroke);
    _text(canvas, 'A keepsake, chosen with care.', _style(9, .55), 168, 262);
    _text(
      canvas,
      'CERTIFICATE     0148',
      _style(8, 1, color: _accent),
      168,
      289,
    );
    canvas.restore();

    // The eyelet, the cord and the strands, drawn flat over both cards.
    final knotX = 243 + 40 * p, knotY = 40 - 12 * p;
    _stroke
      ..color = rgb(0xA56C41)
      ..strokeWidth = 3;
    canvas.drawOval(const Rect.fromLTWH(236, 75, 14, 14), _stroke);
    _round
      ..color = rgb(_accent)
      ..strokeWidth = 4;
    _thread
      ..reset()
      ..moveTo(243, 82)
      ..quadraticBezierTo(268 + 34 * p, 59 + 12 * p, knotX, knotY);
    canvas.drawPath(_thread, _round);
    for (var i = 0; i < 24; i++) {
      final n = i - 11.5;
      final light = i % 3 == 0;
      _round
        ..color = rgb(light ? 0xB64460 : _accent)
        ..strokeWidth = light ? 1.3 : .85;
      _thread
        ..reset()
        ..moveTo(knotX, knotY)
        ..quadraticBezierTo(
          knotX + n * .3 + 19 * p,
          19,
          knotX + n * (1.25 + 1.3 * p),
          4 + math.sin(i * .7) * 5,
        );
      canvas.drawPath(_thread, _round);
    }
    _fill.color = rgb(_accent);
    canvas.drawCircle(Offset(knotX, knotY), 5, _fill);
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
    final fanned = state.pose > .7;
    const fan = 'Tassel fanned', ready = 'Tassel ready to pull';
    return [
      CustomPainterSemantics(
        rect: box(TasselGiftCertificateLayout.artwork),
        properties: SemanticsProperties(
          label: 'Tassel Gift Certificate',
          hint: 'Drag sideways on the tassel',
          value: fanned ? fan : ready,
          increasedValue: fan,
          decreasedValue: ready,
          textDirection: TextDirection.ltr,
          onIncrease: () => state._fan(true),
          onDecrease: () => state._fan(false),
        ),
      ),
      CustomPainterSemantics(
        rect: box(TasselGiftCertificateLayout.button),
        properties: SemanticsProperties(
          label: activated ? 'Saved to keepsakes' : 'Save keepsake',
          button: true,
          textDirection: TextDirection.ltr,
          onTap: state.saveKeepsake,
        ),
      ),
    ];
  };
}
