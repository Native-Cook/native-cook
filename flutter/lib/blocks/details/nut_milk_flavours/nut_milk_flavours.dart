import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = NutMilkFlavoursMotion;

/// The bottles and nuts, decoded once.
abstract final class NutMilkFlavoursResources {
  static const _dir = 'lib/blocks/details/nut_milk_flavours/assets';
  static const font = 'NutMilkFlavoursInstrumentSerifRegular';
  static final bottles = <ui.Image>[], nuts = <ui.Image>[];
  static Future<void>? _loading;

  static bool get ready => nuts.length == 3;

  static Future<void> load() => _loading ??= () async {
    for (final name in const ['almond', 'hazelnut', 'walnut']) {
      bottles.add(await _decode('$_dir/bottle-$name.png'));
    }
    for (final name in const ['almond', 'hazelnut', 'walnut']) {
      nuts.add(await _decode('$_dir/$name.png'));
    }
  }();

  static Future<ui.Image> _decode(String asset) async {
    final buffer = await ui.ImmutableBuffer.fromAsset(asset);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}

/// A nut milk shop page: a glass bottle stands between the halves of its flavour's name while
/// nuts drop onto the table; every 2.6 s the bottle swings out, the letters slide away and the
/// next flavour, colour and price come in. Swiping sideways changes the flavour by hand.
/// With [autoPlay] it plays the three flavours on a 7.8-second loop.
class NutMilkFlavours extends StatefulWidget {
  const NutMilkFlavours({
    super.key,
    this.brand = 'Oatlier',
    this.action = 'Add to basket',
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = NutMilkFlavoursMotion.loop;

  final String brand, action;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<NutMilkFlavours> createState() => NutMilkFlavoursState();
}

class NutMilkFlavoursState extends State<NutMilkFlavours>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  double _clockOrigin = 0;
  bool _manual = false, _touching = false, _activated = false, _started = false;
  double _grabbed = 0, _heldIndex = 0, _frozenLocal = 1, _releaseTime = 0;
  double _snapFrom = 0, _snapTo = 0, _lastStep = 0;
  NutMilkFlavoursFrame _still = (index: 0, local: 1, clock: 0);
  int? _pointer;
  Offset _down = Offset.zero;
  Rect _footer = Rect.zero;
  int _shown = 0;

  bool get _previewing => widget.previewTime != null;

  /// The frame shown now.
  NutMilkFlavoursFrame get frame {
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      return widget.autoPlay ? _M.stopAt(t) : (index: 0, local: 1.2, clock: t);
    }
    if (reducedMotion) return _still;
    return _live();
  }

  NutMilkFlavoursFrame _live() {
    final clock = _M.mod(now - _clockOrigin, _M.loop);
    if (_touching)
      return (index: _heldIndex, local: _frozenLocal, clock: clock);
    if (_manual) {
      final since = math.max(0.0, now - _releaseTime);
      if (since < _M.snap) {
        return (
          index: _snapFrom + (_snapTo - _snapFrom) * _M.ease(since / _M.snap),
          local: _frozenLocal,
          clock: clock,
        );
      }
      if (since <= _M.snap + _M.hold) {
        return (
          index: _snapTo,
          local: math.min(1.2, since - _M.snap),
          clock: clock,
        );
      }
      final resumed = _M.mod(
        _M.mod(_snapTo, 3) * _M.stop + 1.2 + since - _M.snap - _M.hold,
        _M.loop,
      );
      return widget.autoPlay
          ? _M.stopAt(resumed)
          : (index: 0, local: 1.2, clock: resumed);
    }
    return widget.autoPlay
        ? _M.stopAt(clock)
        : (index: 0, local: 1.2, clock: clock);
  }

  /// The flavour shown (0 almond, 1 hazelnut, 2 walnut).
  int get flavour => _M.wrap((frame.index + .5).floor());

  @override
  bool get moving =>
      !_previewing && !reducedMotion && (widget.autoPlay || _manual);

  @override
  void initState() {
    super.initState();
    if (!NutMilkFlavoursResources.ready) {
      NutMilkFlavoursResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void onTick(double now, double dt) {
    _started = true;
    if (_manual && !_touching && now - _releaseTime >= _M.snap + _M.hold) {
      final overshoot = math.max(0.0, now - _releaseTime - _M.snap - _M.hold);
      _clockOrigin = now - _M.mod(_snapTo, 3) * _M.stop - 1.2 - overshoot;
      _manual = false;
    }
    _frame.value++;
    _syncFlavour();
  }

  /// Rebuilds the semantics when the flavour shown changes.
  void _syncFlavour() {
    if (flavour != _shown) setState(() {});
  }

  @override
  void onReducedMotion(bool reduced) {
    // The still frame is where the film stood; a block that starts reduced shows the first stop.
    if (reduced && _started) _still = _live();
    if (reduced) _pointer = null;
    _touching = false;
    _frame.value++;
  }

  @override
  void didUpdateWidget(NutMilkFlavours oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  void _pointerDown(PointerDownEvent event) {
    if (_previewing || reducedMotion || _pointer != null) return;
    if (_footer.contains(event.localPosition)) return;
    _pointer = event.pointer;
    _down = event.localPosition;
    // The stop freezes on touch, before the 4-point activation.
    final f = _live();
    _grabbed = _heldIndex = f.index;
    _frozenLocal = f.local;
    _lastStep = (f.index + .5).floorToDouble();
    _manual = _touching = true;
    _activated = false;
    _frame.value++;
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final d = event.localPosition - _down;
    if (d.distance >= _M.activation) _activated = true;
    if (!_activated) return;
    _heldIndex = _grabbed - d.dx / _M.dragSpan;
    final step = (_heldIndex + .5).floorToDouble();
    if (step != _lastStep) {
      _lastStep = step;
      HapticFeedback.selectionClick();
    }
    _frame.value++;
    _syncFlavour();
  }

  void _pointerUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (!_touching) return;
    _touching = false;
    _snapFrom = _heldIndex;
    _snapTo = (_heldIndex + .5).floorToDouble();
    _releaseTime = now;
    _frame.value++;
    _syncFlavour();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    _shown = flavour;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        // The footer sits outside the pan, as in the source.
        _footer = Rect.fromLTWH(
          24,
          size.height - safe.bottom - 156,
          size.width - 48,
          safe.bottom + 156,
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: CustomPaint(
            size: size,
            painter: _Painter(this, safe, widget.brand, widget.action, _shown),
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

const _ink = 0x2A1D12;

class _Painter extends CustomPainter {
  _Painter(this.state, this.safe, this.brand, this.action, this.shown)
    : super(repaint: state._frame);
  final NutMilkFlavoursState state;
  final EdgeInsets safe;
  final String brand, action;
  final int shown;

  static final _fill = Paint();
  static final _image = Paint()..filterQuality = FilterQuality.medium;

  static TextStyle _serif(double size, int color, {double kerning = 0}) =>
      TextStyle(
        fontFamily: NutMilkFlavoursResources.font,
        fontSize: size,
        color: rgb(color),
        letterSpacing: kerning,
      );

  static final _letterStyles = [
    for (final f in _M.flavours)
      TextStyle(
        fontFamily: NutMilkFlavoursResources.font,
        fontSize: 70,
        color: rgb(f.deep),
        letterSpacing: -2,
        height: 110 / 70,
        leadingDistribution: TextLeadingDistribution.even,
      ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.frame;
    final w = size.width, h = size.height, cx = w / 2;
    final bottleY = h * .42, tableY = h * .66;
    final base = f.index.floor(), fraction = f.index - base;
    final now = _M.flavours[_M.wrap(base)],
        next = _M.flavours[_M.wrap(base + 1)];
    canvas.drawColor(_M.mixed(now.tint, next.tint, fraction), BlendMode.src);

    // Header.
    final brandText = textPainter(brand, _serif(28, _ink));
    brandText.paint(
      canvas,
      Offset(24, safe.top + 8 + (34 - brandText.height) / 2),
    );
    final menu = textPainter(
      'Shop · Story · Basket (1)',
      typeStyle(13, rgb(_ink, .6), weight: FontWeight.w600),
    );
    menu.paint(
      canvas,
      Offset(w - 24 - menu.width, safe.top + 8 + (34 - menu.height) / 2),
    );

    _words(canvas, f, cx, h * .4 - 55);
    _fill.color = rgb(_ink, .18);
    canvas.drawRect(Rect.fromLTWH(24, tableY, w - 48, 1), _fill);

    if (NutMilkFlavoursResources.ready) {
      final nut = NutMilkFlavoursResources.nuts[_M.wrap(base)];
      _image.color = rgb(0xFFFFFF, 1 - fraction);
      for (final n in _M.nuts) {
        final height = _M.dropHeight(f.local - n.delay);
        final y = tableY - n.size / 2 + n.sink - height + fraction * 120;
        canvas
          ..save()
          ..translate(cx + n.dx, y)
          ..rotate((n.turn + height * .6) * math.pi / 180)
          ..drawImageRect(
            nut,
            Rect.fromLTWH(0, 0, nut.width.toDouble(), nut.height.toDouble()),
            Rect.fromCenter(center: Offset.zero, width: n.size, height: n.size),
            _image,
          )
          ..restore();
      }
      final sway = 2 * math.sin(f.clock / _M.loop * math.pi * 6);
      for (var j = 0; j < 3; j++) {
        final r = _M.offset(j, f.index), fade = 1 - r.abs();
        if (fade <= 0) continue;
        final bottle = NutMilkFlavoursResources.bottles[j];
        _image.color = rgb(0xFFFFFF, fade);
        canvas
          ..save()
          ..translate(cx + r * 360, bottleY + 180)
          ..rotate((-16 * r + sway * (1 - r.abs())) * math.pi / 180)
          ..translate(0, -180)
          ..drawImageRect(
            bottle,
            Rect.fromLTWH(
              0,
              0,
              bottle.width.toDouble(),
              bottle.height.toDouble(),
            ),
            const Rect.fromLTWH(-180, -180, 360, 360),
            _image,
          )
          ..restore();
      }
    }

    _footer(canvas, f, w, h);
  }

  /// The flavour names split around the bottle: each letter slides out of its half's clip and
  /// fades, staggered, as its flavour moves away.
  void _words(Canvas canvas, NutMilkFlavoursFrame f, double cx, double wordY) {
    for (var k = 0; k < 3; k++) {
      final r = _M.offset(k, f.index);
      // Every letter of this flavour is gone once the first one's lag (|r| * 1.25) reaches 1.
      if (r.abs() * 1.25 >= 1) continue;
      final style = _letterStyles[k];
      final flavour = _M.flavours[k];
      for (var side = 0; side < 2; side++) {
        final word = side == 0 ? flavour.left : flavour.right;
        var width = 0.0;
        for (var n = 0; n < word.length; n++) {
          width += textPainter(word[n], style).width;
        }
        var x = side == 0 ? cx - 70 - width : cx + 70;
        canvas
          ..save()
          ..clipRect(Rect.fromLTWH(x, wordY, width, 110));
        for (var n = 0; n < word.length; n++) {
          final letter = textPainter(word[n], style);
          final lag = _M.clamp(
            r.abs() * 1.25 - (n + (side == 0 ? 0 : 4)) * .04,
          );
          if (lag < 1) {
            final at = Offset(x, wordY + (r <= 0 ? -1 : 1) * lag * 110);
            paintGroup(
              canvas,
              at & Size(letter.width + 4, 110),
              1 - lag,
              () => letter.paint(canvas, at),
            );
          }
          x += letter.width;
        }
        canvas.restore();
      }
    }
  }

  void _footer(Canvas canvas, NutMilkFlavoursFrame f, double w, double h) {
    final footerY = h - safe.bottom - 14 - 142;
    for (var k = 0; k < 3; k++) {
      final flavour = _M.flavours[k];
      final opacity = 1 - _M.smooth(_M.offset(k, f.index).abs() / .45);
      paintGroup(canvas, Rect.fromLTWH(0, footerY - 10, w, 90), opacity, () {
        final name = textPainter(flavour.name, _serif(34, _ink));
        final price = textPainter(
          flavour.price,
          typeStyle(18, rgb(flavour.deep), weight: FontWeight.bold),
        );
        final detail = textPainter(
          flavour.line,
          typeStyle(15, rgb(_ink, .62), lineHeight: 20),
        );
        name.paint(canvas, Offset(24, footerY));
        final priceTop =
            name.computeDistanceToActualBaseline(TextBaseline.alphabetic) -
            price.computeDistanceToActualBaseline(TextBaseline.alphabetic);
        price.paint(canvas, Offset(w - 24 - price.width, footerY + priceTop));
        detail.paint(
          canvas,
          Offset(
            24,
            footerY + math.max(name.height, priceTop + price.height) + 2,
          ),
        );
      });
    }
    final base = f.index.floor(), fraction = f.index - base;
    final button = Rect.fromLTWH(24, footerY + 84, w - 48, 58);
    _fill.color = _M.mixed(
      _M.flavours[_M.wrap(base)].deep,
      _M.flavours[_M.wrap(base + 1)].deep,
      fraction,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(29)),
      _fill,
    );
    final label = textPainter(
      action,
      typeStyle(17, rgb(0xFFFFFF), weight: FontWeight.bold),
    );
    label.paint(
      canvas,
      Offset(
        button.center.dx - label.width / 2,
        button.center.dy - label.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.safe != safe || old.brand != brand || old.action != action;

  @override
  bool shouldRebuildSemantics(_Painter old) =>
      shouldRepaint(old) || old.shown != shown;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final name = _M.flavours[shown].name;
    final footerY = size.height - safe.bottom - 14 - 142;
    return [
      CustomPainterSemantics(
        rect: Offset.zero & size,
        properties: SemanticsProperties(
          label: '$brand. $name. Nut milk bottle. Swipe to change flavour.',
          textDirection: TextDirection.ltr,
        ),
      ),
      CustomPainterSemantics(
        rect: Rect.fromLTWH(24, footerY + 84, size.width - 48, 58),
        properties: SemanticsProperties(
          label: action,
          button: true,
          textDirection: TextDirection.ltr,
        ),
      ),
    ];
  };
}
