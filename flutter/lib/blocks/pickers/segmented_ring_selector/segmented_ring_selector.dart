import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

typedef _K = SegmentedRingSelectorMetrics;
typedef _P = SegmentedRingSelectorPalette;

/// Two concentric wheels around a white disc, with one fixed index at 12 o'clock. The inner, grey ring
/// carries the items as glyphs; the one under the index sits in a coloured wedge with its name in
/// white. The outer ring is a band of small blocks, the options of that item: the block under the
/// index stands taller in its own colour, and the disc names it. Dragging either ring turns it, and it
/// snaps on a spring; when the item changes, the outer blocks fan shut towards 12 and open again.
///
/// [autoPlay] steps the rings through an 8 s script (two options on, the next item, one option on, and
/// back). A touch takes the rings over; a tap brings the item or block under it to the index. 2 s after
/// the last touch both rings turn home and the loop starts again. Reduce Motion: no loop, rings jump.
class SegmentedRingSelector extends StatefulWidget {
  const SegmentedRingSelector({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSelect,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the item's index and its option's index when a finger (or the return home) sends
  /// either ring to a new place.
  final void Function(int item, int option)? onSelect;

  static const double loop = _K.loop;

  @override
  State<SegmentedRingSelector> createState() => SegmentedRingSelectorState();
}

class SegmentedRingSelectorState extends State<SegmentedRingSelector>
    with SingleTickerProviderStateMixin, EngineClock {
  static const _items = SegmentedRingSelectorItem.samples;
  final _film = SegmentedRingModel(_items.length);
  final _live = SegmentedRingModel(_items.length);
  final _repaint = ValueNotifier(0);
  late final _painter = _RingPainter(this, _repaint);

  /// Loop time while the film plays.
  double _t = 0;
  bool _owned = false;
  double _lastTouch = -100;

  /// The return home after a touch: 0 waiting, 1 menu sent home, 2 option sent home.
  int _homing = 0;

  int? _pointer;
  bool _menuZone = false, _dragged = false;
  double _angle = 0, _turned = 0, _dragFrom = 0;
  VelocityTracker? _tracker;
  String _said = '';

  bool get _auto => widget.autoPlay && !reducedMotion;
  bool get _filming => widget.previewTime != null || !_owned && _auto;

  /// The model on screen and the time its tracks are read at.
  SegmentedRingModel get shown => _filming ? _film : _live;
  double get clock => _filming ? (widget.previewTime ?? _t) % _K.loop : now;
  bool get owned => _owned;

  @override
  void initState() {
    super.initState();
    _live.reset(0, 0);
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto && !_owned ||
          _pointer != null ||
          _owned && (_auto || _live.moving(now)));

  @override
  void onReducedMotion(bool reduced) {
    if (reduced && !_owned) _live.reset(0, 0);
    if (!reduced && !_owned) _t = 0;
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (_auto && !_owned) {
      _t = (_t + dt) % _K.loop;
      if (_K.loop - _t < 1e-9) _t = 0;
    } else if (_owned) {
      if (_live.step(now) > 0) HapticFeedback.selectionClick();
      if (_auto && _pointer == null) _resume(now);
    }
    _present();
  }

  /// Quiet for 2 s: turn both rings back to the resting choice, then start the film over.
  void _resume(double now) {
    final quiet = now - _lastTouch;
    if (_homing == 0 && quiet >= _K.resumeAfter) {
      _homing = 1;
      _live.felt = false;
      _select(
        menu: true,
        position: segmentedRingNearest(0, _live.menuTick, _items.length),
      );
    } else if (_homing == 1 && quiet >= _K.resumeAfter + _K.homeTime) {
      _homing = 2;
      _select(
        menu: false,
        position: segmentedRingNearest(
          0,
          _live.valueTick,
          _items[0].options.length,
        ),
      );
    } else if (_homing == 2 && quiet >= _K.resumeAfter + 2 * _K.homeTime) {
      _homing = 0;
      _owned = false;
      _t = 0;
    }
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      segmentedRingFilm(_film, preview % _K.loop);
    } else if (_auto && !_owned) {
      segmentedRingFilm(_film, _t);
    }
    final m = shown;
    final said =
        '${_items[m.item].label}: ${_items[m.item].options[m.option].name}';
    if (said != _said) {
      _said = said;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SegmentedRingSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _select({
    required bool menu,
    required int position,
    double velocity = 0,
  }) {
    final jump = reducedMotion;
    if (menu) {
      _live.selectItem(position, now, velocity: velocity, jump: jump);
    } else {
      _live.selectOption(position, now, velocity: velocity, jump: jump);
    }
    if (jump) _live.step(now);
    final onSelect = widget.onSelect;
    if (onSelect != null) {
      final item = menu
          ? segmentedRingWrap(position, _items.length)
          : _live.item;
      final option = segmentedRingWrap(
        menu ? _live.chosen[item] : position,
        _items[item].options.length,
      );
      scheduleMicrotask(() => onSelect(item, option));
    }
  }

  /// A touch: the film hands its state over at this moment, and the wait before it resumes starts again.
  void _touch() {
    if (!_owned) {
      if (_auto) _live.copy(_film, now - _t);
      _owned = true;
    }
    _homing = 0;
    _lastTouch = now;
  }

  static const _c = Offset(_K.size / 2, _K.size / 2);

  /// A point's angle around the centre in degrees: 0 at 12 o'clock, growing clockwise, −180…180.
  static double _bearing(Offset p) =>
      math.atan2(p.dx - _c.dx, _c.dy - p.dy) * 180 / math.pi;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final reach = (e.localPosition - _c).distance;
    if (reach <= _K.discRadius || reach > _K.size / 2) return;
    _pointer = e.pointer;
    _touch();
    _menuZone = reach <= _K.ringOuter + 3;
    _dragged = false;
    _live.felt = true;
    _angle = _bearing(e.localPosition);
    _turned = 0;
    final track = _menuZone ? _live.menu : _live.value;
    _dragFrom = track.value(now);
    track.set(_dragFrom);
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final angle = _bearing(e.localPosition);
    _turned += segmentedRingWrapped(angle - _angle, 360);
    _angle = angle;
    _lastTouch = now;
    if (!_dragged && _turned.abs() <= _K.tapSlop) return;
    _dragged = true;
    if (_menuZone) {
      _live.menu.set(_dragFrom - _turned / _K.itemStep);
    } else {
      _live.value.set(_dragFrom - _turned / _K.blockStep);
    }
    if (_live.step(now) > 0) HapticFeedback.selectionClick();
    _present();
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _touch();
    final step = _menuZone ? _K.itemStep : _K.blockStep;
    final position = (_menuZone ? _live.menu : _live.value).value(now);
    var target = segmentedRingRound(position);
    var speed = 0.0;
    if (_dragged) {
      // Degrees a second around the centre, from the finger's speed across its radius.
      final v = e is PointerUpEvent
          ? (_tracker?.getVelocity().pixelsPerSecond ?? Offset.zero)
          : Offset.zero;
      final arm = e.localPosition - _c;
      final reach = math.max(40.0, arm.distance);
      final spin =
          (arm.dx * v.dy - arm.dy * v.dx) / (reach * reach) * 180 / math.pi;
      speed = -spin / step;
      target = segmentedRingRound(position + speed * _K.coast);
    } else {
      // A tap brings the item or the block under it to the index.
      target = segmentedRingRound(position + _bearing(e.localPosition) / step);
    }
    _select(menu: _menuZone, position: target, velocity: speed);
    _tracker = null;
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final m = shown;
    final item = _items[m.item];
    return Semantics(
      container: true,
      label: 'Car setup ring',
      value: '${item.label}, ${item.options[m.option].name}',
      hint:
          'Drag the inner ring to pick a setting and the outer ring to pick its option.',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: SizedBox(
          width: _K.size,
          height: _K.size,
          child: CustomPaint(painter: _painter),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.s, Listenable repaint) : super(repaint: repaint);

  final SegmentedRingSelectorState s;
  static const _items = SegmentedRingSelectorItem.samples;

  final _icons = SegmentedRingIcons(rgb(_P.slate));
  final _path = Path();
  final _fill = Paint();
  final _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _K.ringOuter - _K.discRadius
    ..color = rgb(_P.ring);
  final _white = Paint()..color = const Color(0xFFFFFFFF);
  final _layer = Paint();
  late final _wedgeShade = Paint()
    ..shader = ui.Gradient.linear(
      _point(0, _K.ringOuter),
      _point(0, _K.discRadius),
      const [Color(0x00000000), Color(0x14000000)],
    );
  late final _discShadow = Paint()
    ..shader = ui.Gradient.radial(
      const Offset(_K.size / 2, _K.size / 2 + 6),
      _K.discRadius + 24,
      const [Color(0x33000000), Color(0x33000000), Color(0x00000000)],
      const [0, .72, 1],
    );

  static final _labelStyle = typeStyle(
    14,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w700,
  );
  static final _nameStyle = typeStyle(
    22,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w300,
    kerning: .4,
  );
  static final _tierStyle = typeStyle(
    12,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w700,
    kerning: .8,
  );

  /// A point `radius` from the centre at `angle` degrees, 0 at 12 o'clock and growing clockwise.
  static Offset _point(double angle, double radius) {
    final turn = angle * math.pi / 180;
    return Offset(
      _K.size / 2 + radius * math.sin(turn),
      _K.size / 2 - radius * math.cos(turn),
    );
  }

  /// The piece of a ring between two angles and two radii, into [_path].
  void _sector(double from, double to, double inner, double outer) {
    final steps = math.max(2, ((to - from) / 2).ceil());
    for (var n = 0; n <= steps; n++) {
      final at = _point(segmentedRingMix(from, to, n / steps), outer);
      if (n == 0) {
        _path.moveTo(at.dx, at.dy);
      } else {
        _path.lineTo(at.dx, at.dy);
      }
    }
    for (var n = 0; n <= steps; n++) {
      final at = _point(segmentedRingMix(to, from, n / steps), inner);
      _path.lineTo(at.dx, at.dy);
    }
    _path.close();
  }

  static double _channel(int c, int shift) => ((c >> shift) & 0xff).toDouble();

  static Color _blend(int a, int b, double t, [double alpha = 1]) =>
      Color.fromRGBO(
        segmentedRingMix(_channel(a, 16), _channel(b, 16), t).round(),
        segmentedRingMix(_channel(a, 8), _channel(b, 8), t).round(),
        segmentedRingMix(_channel(a, 0), _channel(b, 0), t).round(),
        alpha,
      );

  /// The colour a tenth darker, for the foot of a block.
  static int _shade(int c) =>
      ((_channel(c, 16) * .9).toInt() << 16) |
      ((_channel(c, 8) * .9).toInt() << 8) |
      (_channel(c, 0) * .9).toInt();

  SegmentedRingSelectorOption _otherOption(SegmentedRingModel m, double off) {
    final i = segmentedRingWrap(m.item + (off < 0 ? -1 : 1), _items.length);
    final options = _items[i].options;
    return options[segmentedRingWrap(m.chosen[i], options.length)];
  }

  /// The wedge's colour: the chosen option's, cross-fading with the next option's as the outer ring
  /// turns and with the next item's as the menu ring does.
  Color _accent(SegmentedRingModel m, double menu, double value) {
    final options = _items[m.item].options;
    final k = value.floor();
    final part = segmentedRingSmooth(value - k);
    final off = menu - segmentedRingRound(menu);
    final other = _otherOption(m, off).accent;
    final a = options[segmentedRingWrap(k, options.length)].accent;
    final b = options[segmentedRingWrap(k + 1, options.length)].accent;
    int channel(int shift) {
      final own = segmentedRingMix(
        _channel(a, shift),
        _channel(b, shift),
        part,
      );
      return segmentedRingMix(own, _channel(other, shift), off.abs()).round();
    }

    return Color.fromARGB(255, channel(16), channel(8), channel(0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.shown, at = s.clock;
    final menu = m.menu.value(at), value = m.value.value(at);
    final options = _items[m.item].options;
    final off = menu - segmentedRingRound(menu);
    // The blocks fan shut towards 12 as the menu leaves an item, and open again as it reaches the next.
    final fan = segmentedRingSmooth(segmentedRingClamp01(1 - 2.5 * off.abs()));
    final other = _otherOption(m, off);

    final first = value.floor() - _K.blocksAside;
    for (var pass = 0; pass < 2; pass++) {
      for (var j = first; j <= first + _K.blocksAside * 2 + 1; j++) {
        final d = j - value;
        // The block under the index stands taller, a little wider, in its own colour.
        final lit = segmentedRingClamp01(1.5 - 2 * d.abs());
        if ((lit > 0) != (pass == 1)) continue;
        // Blocks nearer the index open first.
        final open = segmentedRingClamp01(
          (fan - _K.fanStagger * d.abs()) /
              (1 - _K.fanStagger * _K.blocksAside),
        );
        final angle = d * _K.blockStep * (lit >= 1 ? 1 : open);
        final fade =
            segmentedRingClamp01(
              (_K.fadeEnd - d.abs() * _K.blockStep) /
                  (_K.fadeEnd - _K.fadeStart),
            ) *
            math.max(open, lit);
        if (fade <= 0) continue;
        final half = segmentedRingMix(_K.blockHalf, _K.litHalf, lit);
        final outer = segmentedRingMix(_K.bandOuter, _K.litOuter, lit);
        _path.reset();
        _sector(angle - half, angle + half, _K.bandInner, outer);
        _fill
          ..shader = null
          ..color = rgb(
            _P.band,
            (j.abs() % 2 == 0 ? .7 : .45) * fade * (1 - lit),
          );
        canvas.drawPath(_path, _fill);
        if (lit > 0) {
          final swatch = options[segmentedRingWrap(j, options.length)].swatch;
          _fill
            ..color = const Color(0xFFFFFFFF)
            ..shader = ui.Gradient.linear(
              _point(angle, outer),
              _point(angle, _K.bandInner),
              [
                _blend(swatch, other.swatch, off.abs(), lit),
                _blend(_shade(swatch), _shade(other.swatch), off.abs(), lit),
              ],
            );
          canvas.drawPath(_path, _fill);
          _fill.shader = null;
        }
      }
    }

    const centre = Offset(_K.size / 2, _K.size / 2);
    canvas.drawCircle(centre, (_K.discRadius + _K.ringOuter) / 2, _ringPaint);

    final tone = _accent(m, menu, value);
    _path.reset();
    _sector(-_K.wedgeHalf, _K.wedgeHalf, _K.discRadius - 1, _K.ringOuter);
    final a = _point(-_K.tabHalf, _K.ringOuter - .5),
        b = _point(0, _K.ringOuter + _K.tabRise),
        c = _point(_K.tabHalf, _K.ringOuter - .5);
    _path
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..close();
    _fill.color = tone;
    canvas
      ..drawPath(_path, _fill)
      // A little darker towards the disc.
      ..drawPath(_path, _wedgeShade)
      ..drawCircle(
        const Offset(_K.size / 2, _K.size / 2 + 6),
        _K.discRadius + 24,
        _discShadow,
      )
      ..drawCircle(centre, _K.discRadius, _white);

    // The glyphs; under the index the glyph gives way to the item's name in white.
    for (var i = 0; i < _items.length; i++) {
      final d = segmentedRingWrapped(i - menu, _items.length.toDouble());
      final p = _point(d * _K.itemStep, _K.itemRadius);
      final named = segmentedRingClamp01(1 - d.abs() * 2.2);
      _icons.draw(canvas, _items[i].glyph, p, 1 - named);
      if (named > .001) {
        final label = textPainter(_items[i].label, _labelStyle);
        _text(
          canvas,
          label,
          p - Offset(label.width / 2, label.height / 2),
          const Color(0xFFFFFFFF),
          named,
        );
      }
    }

    // The option's name and the small line under it, on the disc. Between two options one leaves
    // upwards as the next arrives from below; half-way between two items the disc is empty.
    final k = value.floor();
    final part = value - k;
    final seen = segmentedRingClamp01(1 - 2.5 * off.abs());
    for (var side = 0; side < 2; side++) {
      final option = options[segmentedRingWrap(k + side, options.length)];
      final shown = side == 0
          ? segmentedRingClamp01(1 - 2 * part)
          : segmentedRingClamp01(2 * part - 1);
      final opacity = shown * seen;
      if (opacity <= .001) continue;
      final slide = side == 0
          ? -_K.nameSlide * math.min(1, 2 * part)
          : _K.nameSlide * math.min(1, 2 - 2 * part);
      final name = textPainter(option.name, _nameStyle);
      final tier = textPainter(option.tier, _tierStyle);
      final top = _K.size / 2 + 2 + slide - (name.height + 5 + tier.height) / 2;
      _text(
        canvas,
        name,
        Offset(_K.size / 2 - name.width / 2, top),
        rgb(_P.slate),
        opacity,
      );
      _text(
        canvas,
        tier,
        Offset(_K.size / 2 - tier.width / 2, top + name.height + 5),
        tone,
        opacity,
      );
    }
  }

  /// White text inked with [color] at [opacity]: one cached painter whatever the colour.
  void _text(
    Canvas canvas,
    TextPainter painter,
    Offset at,
    Color color,
    double opacity,
  ) {
    _layer.colorFilter = ui.ColorFilter.mode(
      color.withValues(alpha: opacity),
      BlendMode.srcIn,
    );
    canvas.saveLayer((at & painter.size).inflate(2), _layer);
    painter.paint(canvas, at);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.s != s;
}
