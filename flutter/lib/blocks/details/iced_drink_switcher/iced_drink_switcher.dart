import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = IcedDrinkSwitcherMotion;

const _dir = 'lib/blocks/details/iced_drink_switcher/assets';
const _black = 'IcedDrinkSwitcherArchivoExpandedBlack';
const _semi = 'IcedDrinkSwitcherArchivoSemiBold';

/// The glasses and the ingredient sprites, decoded once.
abstract final class IcedDrinkSwitcherResources {
  static final glasses = <ui.Image>[];
  static final sprites = <ui.Image>[];
  static Future<void>? _loading;

  static bool get ready => glasses.length == 3 && sprites.length == 3;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final g = <ui.Image>[], s = <ui.Image>[];
    for (final name in const ['matcha', 'coffee', 'cocoa']) {
      g.add(await _image('drink-$name.png'));
    }
    for (final name in const ['leaf', 'bean', 'cocoa']) {
      s.add(await _image('$name.png'));
    }
    glasses.addAll(g);
    sprites.addAll(s);
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/$name');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }
}

/// An iced-drink menu: three glasses on a carousel over a tint of the drink's colour, a huge word
/// behind them, leaves, beans or cocoa pieces floating around, and a white order card with the
/// name, price, sizes and an "Add to order" button whose colour follows the drink. Each drink holds
/// 1.8 s, then switches over 0.7 s (7.5 s loop); glasses bob, ingredients drift. A 300 pt swipe
/// above the card moves one drink (a tick per step); release snaps over 0.35 s, holds 2 s, then the
/// loop goes on from that drink. Reduce Motion shows the matcha, still.
class IcedDrinkSwitcher extends StatefulWidget {
  const IcedDrinkSwitcher({
    super.key,
    this.brand = 'chill.',
    this.action = 'Add to order',
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = _M.loop;
  final String brand, action;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds); touch is off.
  final double? previewTime;

  @override
  State<IcedDrinkSwitcher> createState() => _IcedDrinkSwitcherState();
}

class _IcedDrinkSwitcherState extends State<IcedDrinkSwitcher>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = IcedDrinkFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _IcedDrinkPainter(this);

  double _origin = 0, _grabbed = 0, _manual = 0, _lastStep = 0;
  double _snapFrom = 0, _snapTo = 0;
  double? _released;
  bool _touching = false, _activated = false;
  int? _pointer;
  Offset _down = Offset.zero;
  double _cardTop = double.infinity;
  int _shown = 0;

  @override
  bool get moving => widget.previewTime == null && !reducedMotion;

  @override
  void initState() {
    super.initState();
    if (!IcedDrinkSwitcherResources.ready) {
      IcedDrinkSwitcherResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _present();
  }

  @override
  void didUpdateWidget(IcedDrinkSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _touching = false;
    _pointer = null;
    _released = null;
    _origin = now;
    _present();
  }

  @override
  void onTick(double now, double dt) => _present();

  void _compute(IcedDrinkFrame out) {
    final preview = widget.previewTime;
    if (preview != null) {
      final t = _M.mod(preview, _M.loop);
      return out.set(widget.autoPlay ? _M.index(t) : 0, t);
    }
    if (reducedMotion) return out.set(0, 0);
    var clock = _M.mod(now - _origin, _M.loop);
    if (_touching) return out.set(_manual, clock);
    final released = _released;
    if (released != null) {
      final since = math.max(0.0, now - released);
      if (since < _M.snap) {
        return out.set(
          _snapFrom + (_snapTo - _snapFrom) * _M.ease(since / _M.snap),
          clock,
        );
      }
      if (since <= _M.snap + _M.hold) return out.set(_snapTo, clock);
      // The loop's origin moves after the snap and the hold, keeping the chosen drink.
      clock = _M.mod(
        _M.mod(_snapTo, 3) * _M.stop + since - _M.snap - _M.hold,
        _M.loop,
      );
    }
    out.set(widget.autoPlay ? _M.index(clock) : 0, clock);
  }

  void _present() {
    _compute(_frame);
    _repaint.value++;
    final shown = _M.mod((_frame.index + .5).floorToDouble(), 3).toInt();
    if (shown != _shown) {
      _shown = shown;
      if (mounted) setState(() {});
    }
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || reducedMotion || _pointer != null) {
      return;
    }
    if (e.localPosition.dy >= _cardTop) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _compute(_frame);
    _origin = now - _frame.clock;
    _grabbed = _manual = _frame.index;
    _lastStep = (_frame.index + .5).floorToDouble();
    _touching = true;
    _activated = false;
    _released = null;
    _present();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final move = e.localPosition - _down;
    if (!_activated) {
      if (move.distance < 4) return;
      _activated = true;
    }
    _manual = _grabbed - move.dx / _M.swipe;
    final step = (_manual + .5).floorToDouble();
    if (step != _lastStep) {
      _lastStep = step;
      HapticFeedback.lightImpact();
    }
    _present();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (!_touching) return;
    _touching = false;
    _activated = false;
    _snapFrom = _manual;
    _snapTo = (_manual + .5).floorToDouble();
    _released = now;
    _present();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drink = _M.drinks[_shown];
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _painter.safeTop = MediaQuery.paddingOf(context).top;
        _cardTop = size.height * .64;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _painter)),
              Positioned(
                left: 0,
                top: 0,
                width: size.width,
                height: _cardTop,
                child: Semantics(
                  label: 'Drinks. Swipe to change.',
                  value: '${drink.name}, ${drink.price}',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 24,
                top: _cardTop + 170,
                width: size.width - 48,
                height: 56,
                child: Semantics(
                  button: true,
                  label: widget.action,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

const _ink = 0x1C1410, _grey = 0x7A6F68;

class _IcedDrinkPainter extends CustomPainter {
  _IcedDrinkPainter(this.state) : super(repaint: state._repaint);
  final _IcedDrinkSwitcherState state;
  double safeTop = 0;

  final _fill = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  static final _brand = typeStyle(22, rgb(_ink), family: _black, kerning: -.5);
  static final _badge = typeStyle(13, rgb(0xFFFFFF), family: _black);
  static final _words = [
    for (final d in _M.drinks)
      typeStyle(64, rgb(d.deep), family: _black, kerning: -2),
  ];
  static final _names = typeStyle(24, rgb(_ink), family: _semi, kerning: -.4);
  static final _prices = [
    for (final d in _M.drinks) typeStyle(20, rgb(d.deep), family: _black),
  ];
  // iOS tracks its system font by size (15 pt -0.23, 14 pt -0.15).
  static final _line = typeStyle(15, rgb(_grey), kerning: -.23);
  static final _note = typeStyle(14, rgb(_grey), kerning: -.15);
  static final _size = typeStyle(15, rgb(_ink), family: _semi);
  static final _sizeOn = typeStyle(15, rgb(0xFFFFFF), family: _semi);
  static final _action = typeStyle(17, rgb(0xFFFFFF), family: _semi);

  static double _ascent(TextPainter p) =>
      p.computeDistanceToActualBaseline(TextBaseline.alphabetic);

  @override
  void paint(Canvas canvas, Size size) {
    final f = state._frame, w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      _fill..color = _M.mixed(f.index, deep: false),
    );

    // Heading: the brand and the bag count.
    final brand = textPainter(state.widget.brand, _brand);
    final hy = safeTop + 8 + 17;
    brand.paint(canvas, Offset(24, hy - brand.height / 2));
    _fill.color = rgb(_ink);
    canvas.drawCircle(Offset(w - 24 - 17, hy), 17, _fill);
    final badge = textPainter('2', _badge);
    badge.paint(
      canvas,
      Offset(w - 41 - badge.width / 2, hy - badge.height / 2),
    );

    // The words behind the glasses.
    for (var j = 0; j < 3; j++) {
      final r = _M.offset(j, f.index);
      final opacity = 1 - _M.smooth(r.abs() / .6);
      if (opacity <= 0) continue;
      final word = textPainter(_M.drinks[j].word, _words[j]);
      final at = Offset(
        w / 2 + r * 120 - word.width / 2,
        h * .27 - word.height / 2,
      );
      paintGroup(canvas, at & word.size, opacity, () => word.paint(canvas, at));
    }

    final centre = Offset(w / 2, h * .4);
    if (IcedDrinkSwitcherResources.ready) {
      _bits(canvas, f, centre, front: false);
      _glasses(canvas, f, centre);
      _bits(canvas, f, centre, front: true);
    }
    _card(canvas, size, f);
  }

  void _bits(
    Canvas canvas,
    IcedDrinkFrame f,
    Offset centre, {
    required bool front,
  }) {
    final sprites = IcedDrinkSwitcherResources.sprites;
    final drift = f.clock / _M.loop * math.pi * 4;
    for (var j = 0; j < 3; j++) {
      final r = _M.offset(j, f.index);
      final fade = 1 - 1.5 * r.abs();
      if (fade <= 0) continue;
      final image = sprites[j];
      final src = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      _image.color = Color.fromRGBO(0, 0, 0, fade * (front ? 1 : .85));
      final spread = 1 + 1.2 * r.abs();
      for (final bit in _M.bits) {
        if ((bit.depth > .5) != front) continue;
        final d = math.sin(drift + bit.phase);
        final s = bit.size * (front ? 1.15 : .8);
        canvas
          ..save()
          ..translate(
            centre.dx + bit.dx * spread + r * 200,
            centre.dy + bit.dy * spread + 8 * d,
          )
          ..rotate((bit.turn + 10 * d) * math.pi / 180)
          ..drawImageRect(
            image,
            src,
            Rect.fromLTWH(-s / 2, -s / 2, s, s),
            _image,
          )
          ..restore();
      }
    }
  }

  void _glasses(Canvas canvas, IcedDrinkFrame f, Offset centre) {
    final glasses = IcedDrinkSwitcherResources.glasses;
    final bob = 6 * math.sin(f.clock / _M.loop * math.pi * 6);
    for (var j = 0; j < 3; j++) {
      final r = _M.offset(j, f.index);
      final fade = 1 - r.abs();
      if (fade <= 0) continue;
      final image = glasses[j];
      final scale = 1 - .25 * r.abs();
      _image.color = Color.fromRGBO(0, 0, 0, fade);
      canvas
        ..save()
        ..translate(centre.dx + r * 360, centre.dy + bob)
        ..rotate(-14 * r * math.pi / 180)
        ..scale(scale)
        ..drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          const Rect.fromLTWH(-170, -170, 340, 340),
          _image,
        )
        ..restore();
    }
  }

  void _card(Canvas canvas, Size size, IcedDrinkFrame f) {
    final w = size.width, top = size.height * .64;
    _fill.color = rgb(0xFFFFFF);
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        0,
        top,
        w,
        size.height,
        topLeft: const Radius.circular(32),
        topRight: const Radius.circular(32),
      ),
      _fill,
    );

    // Name, price and line of each drink, crossing over with a small drop.
    for (var j = 0; j < 3; j++) {
      final r = _M.offset(j, f.index);
      final opacity = 1 - _M.smooth(r.abs() / .45);
      if (opacity <= 0) continue;
      final d = _M.drinks[j];
      final name = textPainter(d.name, _names);
      final price = textPainter(d.price, _prices[j]);
      final line = textPainter(d.line, _line);
      final y0 = top + 24 + r.abs() * 14;
      final ascent = math.max(_ascent(name), _ascent(price));
      final descent = math.max(
        name.height - _ascent(name),
        price.height - _ascent(price),
      );
      final lineTop = y0 + ascent + descent + 6;
      paintGroup(canvas, Rect.fromLTWH(0, y0 - 4, w, 80), opacity, () {
        paintBaseline(canvas, name, 24, y0 + ascent);
        paintBaseline(canvas, price, w - 24, y0 + ascent, anchor: 1);
        line.paint(canvas, Offset(24, lineTop + 10 - line.height / 2));
      });
    }

    // Sizes: M is chosen.
    final row = top + 24 + 76 + 8, cy = row + 22;
    const labels = ['S', 'M', 'L'];
    for (var i = 0; i < 3; i++) {
      final cx = 24 + i * 52 + 22.0, on = i == 1;
      if (on) {
        _fill.color = rgb(_ink);
        canvas.drawCircle(Offset(cx, cy), 22, _fill);
      }
      _ring.color = rgb(on ? _ink : 0xE4DDD7);
      canvas.drawCircle(Offset(cx, cy), 22 - .75, _ring);
      final label = textPainter(labels[i], on ? _sizeOn : _size);
      label.paint(canvas, Offset(cx - label.width / 2, cy - label.height / 2));
    }
    final note = textPainter('16 oz · less ice', _note);
    note.paint(canvas, Offset(24 + 3 * 52 + 6, cy - note.height / 2));

    // The button follows the drink's deep colour.
    final button = RRect.fromLTRBR(
      24,
      row + 44 + 18,
      w - 24,
      row + 44 + 18 + 56,
      const Radius.circular(28),
    );
    canvas.drawRRect(button, _fill..color = _M.mixed(f.index, deep: true));
    final action = textPainter(state.widget.action, _action);
    action.paint(
      canvas,
      Offset(w / 2 - action.width / 2, button.center.dy - action.height / 2),
    );
  }

  @override
  bool shouldRepaint(_IcedDrinkPainter old) => false;
}
