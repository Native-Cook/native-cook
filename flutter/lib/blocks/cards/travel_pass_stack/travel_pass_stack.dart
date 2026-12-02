import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart' show TravelPassStackMotion;

const _dir = 'lib/blocks/cards/travel_pass_stack';
typedef _M = TravelPassStackMotion;

/// One pass: its name, a wide photo (index into the bundled photos), the tint shown until the
/// photo is there, and a glyph as path data in a 20 × 20 box (absolute M, L, Q and Z).
class TravelPassStackItem {
  const TravelPassStackItem(this.name, this.photo, this.tint, this.glyph);
  final String name;
  final int photo;
  final Color tint;
  final String glyph;

  static const samples = [
    TravelPassStackItem(
      'Kestrel Heli Transfer',
      0,
      Color(0xFF7C7C7C),
      'M 4 4.5 L 16 4.5 M 10 4.5 L 10 7.5 M 7 7.5 L 12 7.5 Q 16.5 7.5 16.5 11.5 Q 16.5 14 14 14 L 9 14 Q 6 14 6 11 L 6 8.5 Q 6 7.5 7 7.5 Z M 6 10 L 2 9 M 2 7.5 L 2 10.5 M 8 16.5 L 15 16.5',
    ),
    TravelPassStackItem(
      'First Light Lounge',
      1,
      Color(0xFF978477),
      'M 6 9 L 6 6.5 Q 6 4.5 8 4.5 L 12 4.5 Q 14 4.5 14 6.5 L 14 9 M 4 9 Q 4 8 5 8 Q 6 8 6 9 L 6 11.5 L 14 11.5 L 14 9 Q 14 8 15 8 Q 16 8 16 9 L 16 14 L 4 14 Z M 6 14 L 6 16 M 14 14 L 14 16',
    ),
    TravelPassStackItem(
      'Northwind Charter',
      2,
      Color(0xFFADB3B8),
      'M 3 10 L 17 10 M 11.5 10 L 7.5 3.5 M 11.5 10 L 7.5 16.5 M 5 10 L 3.2 7 M 5 10 L 3.2 13',
    ),
    TravelPassStackItem(
      'Hollow Pine Cabins',
      3,
      Color(0xFF454732),
      'M 3 16 L 10 4 L 17 16 Z M 8.5 16 L 8.5 12.5 L 11.5 12.5 L 11.5 16',
    ),
    TravelPassStackItem(
      'Quiet Hours Spa',
      4,
      Color(0xFF80A7A0),
      'M 10 4 Q 13.5 8.5 10 14 Q 6.5 8.5 10 4 Z M 10 14 Q 4.5 14 3 8.5 Q 6 8.5 7.4 10 M 10 14 Q 15.5 14 17 8.5 Q 14 8.5 12.6 10 M 5 16.5 L 15 16.5',
    ),
    TravelPassStackItem(
      'Coastliner Rail',
      5,
      Color(0xFF7E726B),
      'M 5.5 3.5 L 14.5 3.5 Q 16 3.5 16 5 L 16 12.5 Q 16 14 14.5 14 L 5.5 14 Q 4 14 4 12.5 L 4 5 Q 4 3.5 5.5 3.5 Z M 4 8.5 L 16 8.5 M 7 11.2 L 7.1 11.2 M 13 11.2 L 12.9 11.2 M 6.5 14 L 5 17 M 13.5 14 L 15 17',
    ),
  ];
}

/// The passes' photos (bundled copies of the Unsplash crops Swift loads), loaded once.
abstract final class TravelPassStackPhotos {
  static final images = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => images.length == 6;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (var i = 0; i < 6; i++) {
      final data = await rootBundle.load('$_dir/assets/pass$i.jpg');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images.add((await codec.getNextFrame()).image);
    }
  }
}

/// A wallet of travel passes seen in perspective: wide photo cards overlap down a dusk panel, and
/// dragging scrolls them. Cards pushed past the top shrink, dim and blur as if they moved away,
/// new ones rise from under the bottom edge, and the gaps stretch with the speed of the finger.
/// Releasing snaps the stack to a card. With [autoPlay] it is dragged up two cards and back on a
/// 6.2 s loop.
class TravelPassStack extends StatefulWidget {
  const TravelPassStack({
    super.key,
    this.passes = TravelPassStackItem.samples,
    this.autoPlay = true,
    this.previewTime,
    this.skyTop = const Color(0xFF3E4063),
    this.skyBottom = const Color(0xFF7A7594),
    this.cardColor = const Color(0xFF3A3A40),
    this.textColor = const Color(0xFFFFFFFF),
    this.onSelect,
    this.onOpen,
  });

  /// The passes, first on top. Four fit at full size; the rest wait under the bottom edge.
  final List<TravelPassStackItem> passes;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;
  final Color skyTop, skyBottom, cardColor, textColor;

  /// Called with the index of the card the stack snaps to when a drag ends.
  final ValueChanged<int>? onSelect;

  /// Called with the index of a tapped card.
  final ValueChanged<int>? onOpen;

  @override
  State<TravelPassStack> createState() => TravelPassStackState();
}

class TravelPassStackState extends State<TravelPassStack>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final sim = TpsSimulation();
  final _still = TpsSimulation();
  double? _stillAt;

  int? _pointer;
  Offset _down = Offset.zero;
  double? _dragFrom;
  int _dragIndex = 0;

  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The furthest the stack scrolls: the last card then sits in the lowest full slot.
  double get limit => math.max(0, widget.passes.length - _M.slots).toDouble();

  /// The simulation on screen.
  TpsSimulation get shown {
    final preview = widget.previewTime;
    if (preview == null) return sim;
    final t = preview % _M.loop;
    if (_stillAt != t) {
      _stillAt = t;
      _still.replay(t, limit);
    }
    return _still;
  }

  @override
  bool get moving => !_previewing && (_auto || !sim.still);

  @override
  void initState() {
    super.initState();
    if (!TravelPassStackPhotos.ready) {
      TravelPassStackPhotos.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
    sim.sync(looping: widget.autoPlay);
  }

  void _bump() => _frame.value++;

  @override
  void onReducedMotion(bool reduced) =>
      sim.sync(looping: widget.autoPlay && !reduced);

  @override
  void didUpdateWidget(TravelPassStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) sim.sync(looping: _auto);
    _stillAt = null;
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final reduced = reducedMotion;
    if (sim.dragging) {
      sim.advance(math.min(dt, .064), limit, reduced: reduced);
    } else {
      var left = dt > .25 ? 1 / 60 : dt;
      while (left > 1e-9) {
        final step = math.min(left, 1 / 60);
        sim.advance(step, limit, reduced: reduced);
        left -= step;
      }
    }
    _frame.value++;
  }

  int _nearest(double scroll) => scroll.roundToDouble().clamp(0, limit).toInt();

  /// Past either end the stack follows the finger at a third of its speed.
  double _rubber(double scroll) {
    if (scroll < 0) return scroll * _M.rubber;
    if (scroll > limit) return limit + (scroll - limit) * _M.rubber;
    return scroll;
  }

  static final _panel = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.panelWidth, _M.panelHeight),
    const Radius.circular(_M.panelRadius),
  );

  void _onDown(PointerDownEvent event) {
    if (_previewing || _pointer != null) return;
    if (!_panel.contains(event.localPosition)) return;
    _pointer = event.pointer;
    _down = event.localPosition;
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final dy = event.localPosition.dy - _down.dy;
    if (_dragFrom == null) {
      if ((event.localPosition - _down).distance < 6) return;
      _dragFrom = sim.scroll;
      _dragIndex = _nearest(sim.scroll);
      sim
        ..dragging = true
        ..scripted = false
        ..seen = sim.scroll;
      wake();
    }
    sim.scroll = _rubber(_dragFrom! - dy / _M.step);
    final index = _nearest(sim.scroll);
    if (index != _dragIndex) {
      _dragIndex = index;
      HapticFeedback.selectionClick();
    }
    _frame.value++;
  }

  void _onUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_dragFrom != null) {
      _dragFrom = null;
      sim
        ..dragging = false
        ..target = _M.snapTarget(sim.scroll, sim.velocity, limit)
        ..hold = _M.userHold;
      widget.onSelect?.call(sim.target.toInt());
    } else if (event is PointerUpEvent) {
      final index = cardAt(event.localPosition);
      if (index != null) open(index);
    }
    _frame.value++;
    wake();
  }

  /// The topmost visible card under [p], or null.
  int? cardAt(Offset p) {
    final place = TpsPlacement();
    final shownSim = shown;
    for (var i = widget.passes.length - 1; i >= 0; i--) {
      place.set(i - shownSim.scroll, shownSim.stretch);
      if (place.opacity < .01) continue;
      final w = _M.cardWidth * place.scale, h = _M.cardHeight * place.scale;
      final rect = Rect.fromLTWH(_M.panelWidth / 2 - w / 2, place.top, w, h);
      if (rect.contains(p)) return i;
    }
    return null;
  }

  /// A tap on a card: the loop waits, and [TravelPassStack.onOpen] hears of it.
  void open(int index) {
    if (_previewing) return;
    sim.hold = _M.userHold;
    widget.onOpen?.call(index);
    _frame.value++;
    wake();
  }

  /// Moves the stack by whole cards, for assistive scrolling.
  void step(int cards) {
    if (_previewing) return;
    sim
      ..target = (sim.target + cards).clamp(0, limit)
      ..hold = _M.userHold;
    widget.onSelect?.call(sim.target.toInt());
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _onUp,
    onPointerCancel: _onUp,
    child: CustomPaint(
      size: const Size(_M.panelWidth, _M.panelHeight),
      painter: _Painter(this),
    ),
  );

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _frame.dispose();
    super.dispose();
  }
}

/// Parses the glyph's path data (absolute M, L, Q, Z separated by spaces).
Path _glyph(String data) {
  final path = Path();
  var command = '';
  final numbers = <double>[];
  for (final token in data.split(' ')) {
    final number = double.tryParse(token);
    if (number != null) {
      numbers.add(number);
    } else {
      command = token;
      numbers.clear();
    }
    if (command == 'M' && numbers.length == 2) {
      path.moveTo(numbers[0], numbers[1]);
      numbers.clear();
    } else if (command == 'L' && numbers.length == 2) {
      path.lineTo(numbers[0], numbers[1]);
      numbers.clear();
    } else if (command == 'Q' && numbers.length == 4) {
      path.quadraticBezierTo(numbers[0], numbers[1], numbers[2], numbers[3]);
      numbers.clear();
    } else if (command == 'Z' && numbers.isEmpty) {
      path.close();
    }
  }
  return path;
}

final _glyphs = <String, Path>{};

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._frame);
  final TravelPassStackState state;

  static final _fill = Paint();
  static final _layer = Paint();
  static final _shadow = Paint()
    ..color = rgb(0, _M.shadowOpacity)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _M.shadowRadius / 2);
  static final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = rgb(0xFFFFFF, .08);
  static final _glyphPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _M.glyphStroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _place = TpsPlacement();
  static final _card = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.cardWidth, _M.cardHeight),
    const Radius.circular(_M.cardRadius),
  );
  static final _window = RRect.fromRectAndRadius(
    const Rect.fromLTWH(
      _M.photoInset,
      _M.header,
      _M.photoWidth,
      _M.photoHeight,
    ),
    const Radius.circular(_M.photoRadius),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final w = state.widget;
    final sim = state.shown;
    canvas
      ..save()
      ..clipRRect(TravelPassStackState._panel);
    _fill.shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(0, _M.panelHeight),
      [w.skyTop, w.skyBottom],
    );
    canvas.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;

    final name = typeStyle(
      15.5,
      w.textColor,
      weight: FontWeight.w500,
      kerning: -.1,
    );
    for (var i = 0; i < w.passes.length; i++) {
      _place.set(i - sim.scroll, sim.stretch);
      if (_place.opacity <= .001 || _place.top > _M.panelHeight) continue;
      _cardAt(canvas, w, w.passes[i], name);
    }

    _fill.shader = ui.Gradient.linear(
      const Offset(0, _M.panelHeight - _M.hazeHeight),
      const Offset(0, _M.panelHeight),
      [
        w.skyBottom.withValues(alpha: 0),
        w.skyBottom.withValues(alpha: _M.hazeOpacity),
      ],
    );
    canvas.drawRect(
      const Rect.fromLTWH(
        0,
        _M.panelHeight - _M.hazeHeight,
        _M.panelWidth,
        _M.hazeHeight,
      ),
      _fill,
    );
    _fill.shader = null;
    canvas.restore();
  }

  void _cardAt(
    Canvas canvas,
    TravelPassStack w,
    TravelPassStackItem pass,
    TextStyle name,
  ) {
    final p = _place;
    canvas
      ..save()
      ..translate(_M.panelWidth / 2, p.top)
      ..scale(p.scale)
      ..translate(-_M.cardWidth / 2, 0);
    // `.compositingGroup().shadow().blur().opacity()`: one layer while faded or blurred.
    final layered = p.opacity < .999 || p.blur > .01;
    if (layered) {
      _layer
        ..color = Color.fromRGBO(255, 255, 255, p.opacity)
        ..imageFilter = p.blur > .01
            ? ui.ImageFilter.blur(
                sigmaX: p.blur,
                sigmaY: p.blur,
                tileMode: TileMode.decal,
              )
            : null;
      canvas.saveLayer(
        _card.outerRect.inflate(_M.shadowRadius * 2 + p.blur * 3),
        _layer,
      );
    }
    canvas.drawRRect(_card, _shadow);
    _fill.color = w.cardColor;
    canvas.drawRRect(_card, _fill);
    canvas.drawRRect(_card.deflate(.5), _rim);

    _glyphPaint.color = w.textColor;
    canvas
      ..save()
      ..translate(_M.glyphLeft, (_M.header - _M.glyph) / 2)
      ..drawPath(_glyphs[pass.glyph] ??= _glyph(pass.glyph), _glyphPaint)
      ..restore();
    final label = textPainter(
      pass.name,
      name,
      maxLines: 1,
      width: _M.cardWidth - _M.titleLeft - _M.photoInset,
    );
    label.paint(canvas, Offset(_M.titleLeft, (_M.header - label.height) / 2));

    canvas
      ..save()
      ..clipRRect(_window);
    _fill.color = pass.tint;
    canvas.drawRect(_window.outerRect, _fill);
    final images = TravelPassStackPhotos.images;
    if (pass.photo < images.length) {
      final image = images[pass.photo];
      final dst = Rect.fromLTWH(
        _M.photoInset,
        _M.header - _M.parallaxRoom + p.parallax,
        _M.photoWidth,
        _M.photoHeight + _M.parallaxRoom * 2,
      );
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final fill = math.max(dst.width / iw, dst.height / ih);
      final sw = dst.width / fill, sh = dst.height / fill;
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..filterQuality = FilterQuality.medium;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
        dst,
        _fill,
      );
    }
    canvas.restore();
    if (layered) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final w = state.widget;
    final sim = state.shown;
    final nodes = <CustomPainterSemantics>[
      CustomPainterSemantics(
        key: const ValueKey('panel'),
        rect: Offset.zero & size,
        properties: SemanticsProperties(
          label: 'Travel passes',
          hint: 'Swipe up or down to scroll the passes',
          textDirection: TextDirection.ltr,
          onScrollUp: () => state.step(1),
          onScrollDown: () => state.step(-1),
        ),
      ),
    ];
    final place = TpsPlacement();
    for (var i = 0; i < w.passes.length; i++) {
      place.set(i - sim.scroll.roundToDouble(), 0);
      if (place.opacity < .1 || place.top > _M.panelHeight) continue;
      final cw = _M.cardWidth * place.scale, ch = _M.cardHeight * place.scale;
      nodes.add(
        CustomPainterSemantics(
          key: ValueKey('pass$i'),
          rect: Rect.fromLTWH(
            _M.panelWidth / 2 - cw / 2,
            place.top,
            cw,
            math.min(ch, _M.panelHeight - place.top),
          ),
          properties: SemanticsProperties(
            label: w.passes[i].name,
            button: true,
            textDirection: TextDirection.ltr,
            onTap: () => state.open(i),
          ),
        ),
      );
    }
    return nodes;
  };

  @override
  bool shouldRebuildSemantics(_Painter old) => false;
}
