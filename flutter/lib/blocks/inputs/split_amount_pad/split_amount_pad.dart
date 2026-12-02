import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

typedef _M = SplitAmountPadMotion;
typedef _L = SapLayout;

/// "Split the bill" in an invented payments app. A custom number pad types an amount whose digits
/// are tiles: each press drops one in on a spring, the amount re-centres, a thousands comma pops in,
/// and the four shares under the avatars roll to their new values. Backspace flicks the last digit
/// away (held, it clears), a key that would pass $2,500 shakes the amount instead, and tapping a
/// friend takes them out of the split.
///
/// autoPlay: a 9 s loop. A ghost finger types 1 2 8 . 4 0, the shares settle on $32.10, Tobi is
/// tapped out ($42.80 each), backspace is held until the amount clears, Tobi comes back. A touch
/// takes over at once; 2 s after the last touch the amount clears and the loop restarts. Reduced
/// motion: the finished state ($128.40, $32.10 each) with no loop; keys still work, without springs.
class SplitAmountPad extends StatefulWidget {
  const SplitAmountPad({super.key, this.autoPlay = true, this.previewTime});

  static const double loop = SplitAmountPadMotion.loop;

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [loop]).
  final double? previewTime;

  @override
  State<SplitAmountPad> createState() => SplitAmountPadState();
}

/// The paper grain, made once.
abstract final class SplitAmountPadResources {
  static ui.Image? grain;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    const side = 256;
    final pixels = Uint8List(side * side * 4);
    var seed = 0x9E3779B9;
    for (var i = 0; i < side * side; i++) {
      seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF;
      final n = (seed >> 8) / (1 << 24);
      final a = n * n * .05;
      // premultiplied
      pixels[i * 4] = (.16 * a * 255).round();
      pixels[i * 4 + 1] = (.13 * a * 255).round();
      pixels[i * 4 + 2] = (.08 * a * 255).round();
      pixels[i * 4 + 3] = (a * 255).round();
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: side,
      height: side,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    grain = (await codec.getNextFrame()).image;
    codec.dispose();
    descriptor.dispose();
  }
}

abstract final class _C {
  static final paper = [rgb(0xF7F3EB), rgb(0xF2EDE3), rgb(0xEAE4D7)];
  static final ink = rgb(0x1E1B16);
  static final mute = rgb(0x7B7568);
  static final faint = rgb(0xA8A294);
  static final accent = rgb(0x1F6B4E);
  static final accentInk = rgb(0xF4FBF6);
  static final key = rgb(0xFFFEFB);
  static Color shade(double a) => Color.fromRGBO(40, 32, 20, a);
}

class _Person {
  const _Person(this.name, this.initials, this.tint, this.ink);
  final String name, initials;
  final int tint, ink;
}

const _people = [
  _Person('You', 'AK', 0xDCE8DD, 0x2F6B4A),
  _Person('Maren', 'MH', 0xF6DFD2, 0xA0502C),
  _Person('Tobi', 'TO', 0xD9E4F1, 0x355C88),
  _Person('Ines', 'IV', 0xF2E6BF, 0x7A5E14),
];
const _keyLabels = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', ''];

/// The code each pad cell sends (10 the dot, 11 backspace).
const _keyCodes = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 0, 11];
const _glyphs = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '.'];
const _dollarScale = .56, _ghost = 44.0;

const _rounded = '.AppleSystemUIFontRounded';

TextStyle _round(
  double size,
  Color color,
  FontWeight weight, {
  bool tabular = false,
  double kerning = 0,
}) => typeStyle(
  size,
  color,
  weight: weight,
  family: _rounded,
  tabular: tabular,
  kerning: kerning,
).copyWith(fontFamilyFallback: [systemFamily(size)]);

/// The text styles of one layout.
class _Type {
  _Type(_L l)
    : digit = _round(l.amount, _C.ink, FontWeight.w700, tabular: true),
      zero = _round(l.amount, _C.ink, FontWeight.w700, tabular: true),
      dollar = _round(l.amount * _dollarScale, _C.mute, FontWeight.w600),
      initials = [
        for (final p in _people)
          _round(l.disc * .34, rgb(p.ink), FontWeight.w700, kerning: .2),
      ] {
    for (var cell = 0; cell < 12; cell++) {
      final shape = Path()
        ..addRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            _keyRect(l, cell),
            const Radius.circular(18),
          ),
        );
      keys.add(shape);
      keyLips.add((_inset(shape, 1), _inset(shape, -1)));
    }
    for (var i = 0; i < 4; i++) {
      final c = Offset(
        _L.side + i * l.column + l.column / 2,
        l.seatsY + l.disc / 2,
      );
      final disc = Path()
        ..addOval(Rect.fromCircle(center: c, radius: l.disc / 2));
      discs.add((disc, _inset(disc, 1)));
    }
    final ctaRect = Rect.fromLTWH(
      _L.side,
      l.ctaY,
      l.width - _L.side * 2,
      l.cta,
    );
    final ctaShape = Path()
      ..addRRect(RRect.fromRectAndRadius(ctaRect, Radius.circular(l.cta / 2)));
    ctaPath = (ctaShape, _inset(ctaShape, 1));
    final back = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(_L.side + 18, l.top + 22), radius: 18),
      );
    nav = (back, _inset(back, 1));
  }

  final keys = <Path>[];
  final keyLips = <(Path, Path)>[];
  final discs = <(Path, Path)>[];
  late final (Path, Path) ctaPath, nav;

  final TextStyle digit, zero, dollar;
  final List<TextStyle> initials;
  static final title = typeStyle(
    17,
    _C.ink,
    weight: FontWeight.w600,
    kerning: -.2,
  );
  static final sub = typeStyle(14, _C.mute, weight: FontWeight.w500);
  static final between = typeStyle(13, _C.mute, weight: FontWeight.w500);
  static final limit = typeStyle(
    13,
    _C.ink,
    weight: FontWeight.w500,
    tabular: true,
  );
  static final name = typeStyle(13, _C.ink, weight: FontWeight.w500);
  static final sitsOut = typeStyle(13, _C.faint, weight: FontWeight.w500);
  static final share = typeStyle(15, _C.ink, weight: FontWeight.w600);
  static final shareDigit = typeStyle(
    15,
    _C.ink,
    weight: FontWeight.w600,
    tabular: true,
  );
  static final key = _round(26, _C.ink, FontWeight.w500, tabular: true);
  static final cta = typeStyle(
    17,
    _C.accentInk,
    weight: FontWeight.w600,
    kerning: -.2,
  );

  SapMetrics metrics() => SapMetrics(
    textPainter('0', digit).width,
    textPainter('.', digit).width,
    textPainter(',', digit).width,
    textPainter(r'$', dollar).width,
  );
}

class SplitAmountPadState extends State<SplitAmountPad>
    with SingleTickerProviderStateMixin, EngineClock {
  SplitAmountPadModel model = SplitAmountPadModel();
  final _frame = ValueNotifier(0);
  _L? layout;
  _Type? _type;
  double _busyUntil = -1;
  SplitAmountPadModel? _preview;
  (double, _L, SapMetrics, bool)? _previewKey;

  /// Which target each pointer pressed: a pad cell (0…11) or a friend (100 + i).
  final _pointers = <int, int>{};

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (SplitAmountPadResources.grain == null) {
      SplitAmountPadResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  void _fontsChanged() {
    if (!mounted) return;
    setState(() {});
    _frame.value++;
  }

  @override
  void didUpdateWidget(SplitAmountPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto ||
          model.holdAt != null ||
          model.returning ||
          model.waitingToReturn ||
          model.held ||
          now < _busyUntil);

  @override
  void onTick(double now, double dt) {
    model.advance(now);
    _haptics();
    _frame.value++;
  }

  void _haptics() {
    for (final selection in model.haptics) {
      if (selection) {
        HapticFeedback.selectionClick();
      } else {
        HapticFeedback.heavyImpact();
      }
    }
    model.haptics.clear();
  }

  /// The model drawn: the live one, or the loop at [SplitAmountPad.previewTime].
  SplitAmountPadModel shown(_L l, SapMetrics m) {
    final p = widget.previewTime;
    if (p == null) return model;
    final key = (p % _M.loop, l, m, reducedMotion);
    if (_preview == null || _previewKey != key) {
      _previewKey = key;
      _preview = SplitAmountPadModel.at(key.$1, l, m, reduced: reducedMotion);
    }
    return _preview!;
  }

  // MARK: touch

  int? _hit(Offset p) {
    final l = layout;
    if (l == null) return null;
    for (var cell = 0; cell < 12; cell++) {
      if (_keyRect(l, cell).contains(p)) return cell;
    }
    for (var i = 0; i < 4; i++) {
      if (_friendRect(l, i).contains(p)) return 100 + i;
    }
    return null;
  }

  void _down(int target) {
    if (widget.previewTime != null) return;
    _busyUntil = now + 2.5;
    if (target >= 100) {
      model.touchDownFriend(target - 100, now);
    } else {
      model.touchDownKey(target, _keyCodes[target], now);
    }
    _haptics();
    _frame.value++;
    wake();
  }

  void _up(int target) {
    _busyUntil = now + 2.5;
    if (target >= 100) {
      model.touchUpFriend(target - 100, now);
    } else {
      model.touchUpKey(target, _keyCodes[target], now);
    }
    _frame.value++;
    wake();
  }

  /// A semantic tap: down and up at once.
  void tapTarget(int target) {
    _down(target);
    _up(target);
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final l = _L(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          top: padding.top,
          bottom: padding.bottom,
        );
        final type = _type != null && layout == l ? _type! : _Type(l);
        _type = type;
        final metrics = type.metrics();
        final first = layout == null;
        layout = l;
        model.configure(l, metrics, autoPlay: _auto, reduced: reducedMotion);
        if (first) {
          WidgetsBinding.instance.addPostFrameCallback((_) => wake());
        }
        return Semantics(
          label: 'Split the bill',
          hint:
              'Type an amount on the pad; tap a friend to take them in or out of the split',
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    final target = _hit(e.localPosition);
                    if (target == null) return;
                    _pointers[e.pointer] = target;
                    _down(target);
                  },
                  onPointerUp: (e) {
                    final target = _pointers.remove(e.pointer);
                    if (target != null) _up(target);
                  },
                  onPointerCancel: (e) {
                    final target = _pointers.remove(e.pointer);
                    if (target != null) _up(target);
                  },
                  child: CustomPaint(
                    size: Size(l.width, l.height),
                    painter: _Painter(this, l, type, metrics),
                  ),
                ),
              ),
              for (var cell = 0; cell < 12; cell++)
                Positioned.fromRect(
                  rect: _keyRect(l, cell),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: _keyCodes[cell] == _M.keyBack
                        ? 'Delete'
                        : _keyCodes[cell] == _M.keyDot
                        ? 'Decimal point'
                        : _keyLabels[cell],
                    onTap: () => tapTarget(cell),
                    child: const SizedBox.expand(),
                  ),
                ),
              for (var i = 0; i < 4; i++)
                Positioned.fromRect(
                  rect: _friendRect(l, i),
                  child: ListenableBuilder(
                    listenable: _frame,
                    builder: (context, _) => Semantics(
                      container: true,
                      button: true,
                      label: _people[i].name,
                      value: model.active[i] > 0 ? 'In the split' : 'Sits out',
                      onTap: () => tapTarget(100 + i),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

Rect _keyRect(_L l, int cell) => Rect.fromLTWH(
  _L.side + (cell % 3) * (l.keyW + l.gap),
  l.padY + (cell ~/ 3) * (l.keyH + l.gap),
  l.keyW,
  l.keyH,
);

Rect _friendRect(_L l, int i) => Rect.fromLTWH(
  _L.side + i * l.column,
  l.seatsY,
  l.column,
  l.disc + 8 + _L.label + 2 + _L.shareLine,
);

/// The shape minus itself moved by [dy]: the one-point lip of an inset highlight.
Path _inset(Path shape, double dy) =>
    Path.combine(PathOperation.difference, shape, shape.shift(Offset(0, dy)));

final _chevron = Path()
  ..moveTo(11, 3.5)
  ..lineTo(5.5, 9)
  ..lineTo(11, 14.5);

final _check = Path()
  ..moveTo(1.8, 5.3)
  ..lineTo(4.1, 7.5)
  ..lineTo(8.3, 2.8);

/// The backspace key's mark, 30 × 30.
final _backspace = Path()
  ..moveTo(11.2, 7.5)
  ..lineTo(22.5, 7.5)
  ..arcToPoint(const Offset(25.5, 10.5), radius: const Radius.circular(3))
  ..lineTo(25.5, 19.5)
  ..arcToPoint(const Offset(22.5, 22.5), radius: const Radius.circular(3))
  ..lineTo(11.2, 22.5)
  ..quadraticBezierTo(9.8, 22.5, 8.9, 21.4)
  ..lineTo(4, 15)
  ..lineTo(8.9, 8.6)
  ..quadraticBezierTo(9.8, 7.5, 11.2, 7.5)
  ..close()
  ..moveTo(14, 12)
  ..lineTo(19.6, 18)
  ..moveTo(19.6, 12)
  ..lineTo(14, 18);

class _Painter extends CustomPainter {
  _Painter(this.state, this.l, this.type, this.metrics)
    : super(repaint: state._frame);

  final SplitAmountPadState state;
  final _L l;
  final _Type type;
  final SapMetrics metrics;

  static final _fill = Paint();
  static final _shadow = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _grain = Paint()..filterQuality = FilterQuality.none;
  static final _layer = Paint();
  static final _blurs = <double, MaskFilter>{};
  static ui.Image? _grainImage;

  late SplitAmountPadModel m;
  late double t;

  @override
  void paint(Canvas canvas, Size size) {
    m = state.shown(l, metrics);
    t = m.clock;
    final screen = Offset.zero & size;
    canvas.clipRect(screen);
    _fill
      ..color = _C.paper[1]
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        _C.paper,
        const [0, .5, 1],
      );
    canvas.drawRect(screen, _fill);
    _fill.shader = null;
    final grain = SplitAmountPadResources.grain;
    if (grain != null) {
      if (_grainImage != grain) {
        _grainImage = grain;
        _grain.shader = ImageShader(
          grain,
          TileMode.repeated,
          TileMode.repeated,
          Float64List.fromList([
            .5,
            0,
            0,
            0,
            0,
            .5,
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
        );
      }
      canvas.drawRect(screen, _grain);
    }

    _nav(canvas);
    _amountBlock(canvas);
    _centredV(
      canvas,
      textPainter('Split evenly between', _Type.between),
      _L.side,
      l.betweenY,
      _L.label,
    );
    for (var i = 0; i < 4; i++) {
      _friend(canvas, i);
    }
    for (var cell = 0; cell < 12; cell++) {
      _key(canvas, cell);
    }
    _cta(canvas);

    final ghost = m.ghostAlpha;
    if (ghost > .001) {
      final r = _ghost / 2 * (1 - .14 * m.autoPress);
      final c = Offset(m.ghostX, m.ghostY);
      _fill.color = Color.fromRGBO(30, 27, 22, .14 * ghost);
      canvas.drawCircle(c, r, _fill);
      _stroke
        ..strokeWidth = 1 * (1 - .14 * m.autoPress)
        ..color = Color.fromRGBO(30, 27, 22, .26 * ghost);
      canvas.drawCircle(c, r - _stroke.strokeWidth / 2, _stroke);
    }
  }

  /// [painter] with its line box centred vertically in a box at [x], [y] of height [h].
  void _centredV(
    Canvas canvas,
    TextPainter painter,
    double x,
    double y,
    double h,
  ) => painter.paint(canvas, Offset(x, y + (h - painter.height) / 2));

  /// [painter] centred on [c].
  void _centred(Canvas canvas, TextPainter painter, Offset c) =>
      painter.paint(canvas, c - Offset(painter.width / 2, painter.height / 2));

  void _drawShadow(
    Canvas canvas,
    Path shape,
    Color color,
    double radius,
    double dy,
  ) {
    _shadow
      ..color = color
      ..maskFilter = _blurs[radius] ??= MaskFilter.blur(
        BlurStyle.normal,
        radius / 2,
      );
    canvas.save();
    canvas.translate(0, dy);
    canvas.drawPath(shape, _shadow);
    canvas.restore();
  }

  /// A group's opacity (SwiftUI `.compositingGroup().opacity`): a layer only while 0 < a < 1.
  void _group(Canvas canvas, Rect bounds, double alpha, void Function() draw) {
    if (alpha <= .001) return;
    if (alpha >= .999) {
      draw();
      return;
    }
    canvas.saveLayer(
      bounds,
      _layer..color = Color.fromRGBO(255, 255, 255, alpha),
    );
    draw();
    canvas.restore();
  }

  void _nav(Canvas canvas) {
    final y = l.top;
    _centred(
      canvas,
      textPainter('Split the bill', _Type.title),
      Offset(l.width / 2, y + 22),
    );
    final c = Offset(_L.side + 18, y + 22);
    final (disc, lip) = type.nav;
    _drawShadow(canvas, disc, _C.shade(.14), .75, 1);
    _drawShadow(canvas, disc, _C.shade(.07), 5, 4);
    _fill.color = _C.key;
    canvas.drawPath(disc, _fill);
    _fill.color = const Color(0xE6FFFFFF);
    canvas.drawPath(lip, _fill);
    _stroke
      ..strokeWidth = 2
      ..color = _C.ink;
    canvas.save();
    canvas.translate(c.dx - 9, c.dy - 9);
    canvas.drawPath(_chevron, _stroke);
    canvas.restore();
  }

  void _amountBlock(Canvas canvas) {
    final pad = l.compact ? 4.0 : 8.0, pad2 = l.compact ? 2.0 : 6.0;
    final h = l.betweenY - (l.top + 44);
    final content = 17 + pad + l.line + pad2 + _L.label;
    final y0 = l.top + 44 + (h - content) / 2;
    final mid = l.width / 2;
    _centred(
      canvas,
      textPainter("Dinner at Marlow's · Friday", _Type.sub),
      Offset(mid, y0 + 17 / 2),
    );

    canvas.save();
    canvas.translate(m.shake.at(t), 0);
    _amount(canvas, mid, y0 + 17 + pad + l.line / 2);
    canvas.restore();

    final flash = m.limit.at(t);
    final label = textPainter(r'Up to $2,500 a bill', _Type.limit);
    final lc = Offset(mid, y0 + 17 + pad + l.line + pad2 + _L.label / 2);
    final box = Rect.fromCenter(
      center: lc,
      width: label.width + 8,
      height: _L.label + 8,
    );
    _group(canvas, box.inflate(4), .62 + .38 * flash, () {
      paintAbout(
        canvas,
        lc,
        () => _centred(canvas, label, lc),
        scale: 1 + .04 * flash,
      );
    });
  }

  void _amount(Canvas canvas, double mid, double y) {
    final dollar = textPainter(r'$', type.dollar);
    dollar.paint(
      canvas,
      Offset(mid + m.dollarX.at(t), y - l.amount * .14 - dollar.height / 2),
    );

    final empty = m.empty.at(t);
    if (empty > .001) {
      final zero = textPainter('0', type.zero);
      final c = Offset(
        mid + (metrics.dollar + SplitAmountPadModel.dollarGap) / 2,
        y,
      );
      _group(
        canvas,
        Rect.fromCenter(
          center: c,
          width: zero.width + 8,
          height: zero.height + 8,
        ),
        empty * .24,
        () {
          _centred(canvas, zero, c);
        },
      );
    }

    final comma = m.commaOn.at(t);
    if (comma > .001) {
      final p = textPainter(',', type.digit);
      final c = Offset(mid + m.commaX.at(t), y + 6 * (1 - comma));
      final s = .6 + .4 * comma;
      _group(
        canvas,
        Rect.fromCenter(
          center: c,
          width: p.width * 2 + 8,
          height: p.height * 2,
        ),
        math.min(1.0, comma),
        () {
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.scale(s, s);
          _centred(canvas, p, Offset.zero);
          canvas.restore();
        },
      );
    }

    for (final tile in m.tiles) {
      if (tile.state == SapTileState.hidden) continue;
      final e = tile.enter.at(t);
      final leave = tile.leave.at(t);
      final alpha = (e * 3).clamp(0.0, 1.0) * (1 - leave * leave);
      if (alpha <= .001) continue;
      final p = textPainter(_glyphs[tile.glyph], type.digit);
      final c = Offset(
        mid + tile.x.at(t) + _M.flickX * leave,
        y +
            _M.dropRise * (1 - e) +
            _M.flickUp * leave +
            _M.flickFall * leave * leave,
      );
      final scale =
          (_M.dropScale + (1 - _M.dropScale) * e) *
          (1 - _M.flickShrink * leave);
      final turn = (tile.turn * (1 - e) + _M.flickTurn * leave) * math.pi / 180;
      _group(
        canvas,
        Rect.fromCenter(center: c, width: p.height * 2, height: p.height * 2),
        alpha,
        () {
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(turn);
          canvas.scale(scale, scale);
          _centred(canvas, p, Offset.zero);
          canvas.restore();
        },
      );
    }
  }

  void _friend(Canvas canvas, int i) {
    final person = _people[i];
    final x0 = _L.side + i * l.column, y0 = l.seatsY;
    final on = m.friendOn[i].at(t);
    final press = math.max(
      m.friendPress[i].at(t),
      m.autoFriend == i ? m.autoPress : 0.0,
    );
    final seated = clamp01(on);
    final c = Offset(x0 + l.column / 2, y0 + l.disc / 2);
    final r = l.disc / 2;
    final groupScale = (.9 + .1 * on) * (1 - .06 * press);
    _group(
      canvas,
      Rect.fromCircle(center: c, radius: r + 24),
      .4 + .6 * seated,
      () {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.scale(groupScale, groupScale);
        canvas.translate(-c.dx, -c.dy);
        final (disc, lip) = type.discs[i];
        _drawShadow(canvas, disc, _C.shade(.14), 1, 1);
        _drawShadow(canvas, disc, _C.shade(.08), 7, 6);
        _fill.color = rgb(person.tint);
        canvas.drawPath(disc, _fill);
        _fill.color = const Color(0x8CFFFFFF);
        canvas.drawPath(lip, _fill);
        _centred(canvas, textPainter(person.initials, type.initials[i]), c);
        if (i > 0) {
          final bs = math.max(0.0, on);
          final ba = clamp01(on * 2);
          final bc = Offset(
            c.dx - r + l.disc - 10 + 3,
            c.dy - r + l.disc - 10 + 3,
          );
          if (bs > .001 && ba > .001) {
            _group(canvas, Rect.fromCircle(center: bc, radius: 14), ba, () {
              canvas.save();
              canvas.translate(bc.dx, bc.dy);
              canvas.scale(bs, bs);
              _fill.color = _C.accent;
              canvas.drawCircle(Offset.zero, 10, _fill);
              _stroke
                ..strokeWidth = 2
                ..color = _C.paper[1];
              canvas.drawCircle(Offset.zero, 9, _stroke);
              _stroke
                ..strokeWidth = 1.7
                ..color = _C.accentInk;
              canvas.translate(-5, -5);
              canvas.drawPath(_check, _stroke);
              canvas.restore();
            });
          }
        }
        canvas.restore();
      },
    );

    final nameY = y0 + l.disc + 8;
    _centred(
      canvas,
      textPainter(person.name, _Type.name),
      Offset(c.dx, nameY + _L.label / 2),
    );
    final shareY = nameY + _L.label + 2;
    final shareRect = Rect.fromLTWH(x0, shareY, l.column, _L.shareLine);
    _group(
      canvas,
      shareRect.inflate(4),
      seated,
      () => _share(canvas, i, shareRect),
    );
    _group(canvas, shareRect.inflate(4), 1 - seated, () {
      _centred(
        canvas,
        textPainter('Sits out', _Type.sitsOut),
        shareRect.center,
      );
    });
  }

  /// A share: six digit columns ("$0,000.00" at most), each a strip of 0…9 rolled to its digit;
  /// leading columns fade out and the group re-centres.
  void _share(Canvas canvas, int friend, Rect rect) {
    const dw = SplitAmountPadModel.shareDigit,
        mw = SplitAmountPadModel.shareMark;
    const line = _L.shareLine;
    final hidden = m.hidden[friend].at(t);
    final y = rect.top + line / 2;
    var x = rect.left + (rect.width - (dw * 7 + mw * 2)) / 2 - hidden / 2;
    canvas.save();
    canvas.clipRect(rect);

    void mark(String text, double width, [double shift = 0, double alpha = 1]) {
      if (alpha > .001) {
        final p = textPainter(text, _Type.share);
        final c = Offset(x + shift + width / 2, y);
        _group(
          canvas,
          Rect.fromCenter(center: c, width: 20, height: line + 8),
          alpha,
          () => _centred(canvas, p, c),
        );
      }
      x += width;
    }

    void column(int place) {
      final alpha = clamp01(m.shown[friend][place].at(t));
      if (alpha > .001) {
        final d = m.digit[friend][place].at(t);
        final base = d.floor();
        final cx = x + dw / 2;
        _group(
          canvas,
          Rect.fromLTWH(x - 4, rect.top - line, dw + 8, line * 3),
          alpha,
          () {
            for (
              var g = (base - 1).clamp(0, 9);
              g <= (base + 1).clamp(0, 9);
              g++
            ) {
              final dy = (g - d) * line;
              if (dy.abs() >= line) continue;
              _centred(
                canvas,
                textPainter(_glyphs[g], _Type.shareDigit),
                Offset(cx, y + dy),
              );
            }
          },
        );
      }
      x += dw;
    }

    mark(r'$', dw, hidden);
    column(5);
    mark(',', mw, 0, m.thousands[friend].at(t));
    column(4);
    column(3);
    column(2);
    mark('.', mw);
    column(1);
    column(0);
    canvas.restore();
  }

  void _key(Canvas canvas, int cell) {
    final code = _keyCodes[cell];
    final p = math.max(
      m.keyPress[cell].at(t),
      m.autoKey == cell ? m.autoPress : 0.0,
    );
    final rect = _keyRect(l, cell);
    final c = rect.center;
    final shape = type.keys[cell];
    final (lipUp, lipDown) = type.keyLips[cell];

    // lifted, the key throws a soft shadow; pressed, only the tight contact shadow is left
    final lift = 1 - .8 * p;
    if (lift > .001) {
      canvas.save();
      paintAbout(
        canvas,
        c,
        () => _drawShadow(canvas, shape, _C.shade(.10 * lift), 8, 7),
        scale: 1 - .03 * p,
      );
      canvas.restore();
    }

    canvas.save();
    canvas.translate(c.dx, c.dy + 2 * p);
    canvas.scale(1 + .012 * p, 1 - .05 * p);
    canvas.translate(-c.dx, -c.dy);
    _drawShadow(canvas, shape, _C.shade(.18), .75, 1);
    _fill.color = _C.key;
    canvas.drawPath(shape, _fill);
    _fill.color = const Color(0xF2FFFFFF);
    canvas.drawPath(lipUp, _fill);
    _fill.color = _C.shade(.05);
    canvas.drawPath(lipDown, _fill);
    if (code == _M.keyBack) {
      _stroke
        ..strokeWidth = 1.8
        ..color = _C.ink;
      canvas.save();
      canvas.translate(c.dx - 15, c.dy - 15);
      canvas.drawPath(_backspace, _stroke);
      canvas.restore();
    } else {
      _centred(canvas, textPainter(_keyLabels[cell], _Type.key), c);
    }
    if (p > .001) {
      _fill.color = _C.shade(.07 * p);
      canvas.drawPath(shape, _fill);
    }
    canvas.restore();
  }

  void _cta(Canvas canvas) {
    final empty = m.empty.at(t);
    final rect = Rect.fromLTWH(_L.side, l.ctaY, l.width - _L.side * 2, l.cta);
    final (shape, lip) = type.ctaPath;
    _group(canvas, rect.inflate(30), .42 + .58 * (1 - empty), () {
      _drawShadow(canvas, shape, const Color.fromRGBO(18, 60, 44, .30), 1, 1);
      _drawShadow(canvas, shape, const Color.fromRGBO(18, 60, 44, .18), 9, 8);
      _fill.color = _C.accent;
      canvas.drawPath(shape, _fill);
      _fill.color = const Color(0x2EFFFFFF);
      canvas.drawPath(lip, _fill);
      _centred(canvas, textPainter('Send requests', _Type.cta), rect.center);
    });
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.l != l ||
      old.type != type ||
      old.metrics != metrics ||
      old.state != state;
}
