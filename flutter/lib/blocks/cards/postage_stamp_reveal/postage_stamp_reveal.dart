import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PostageStampMotion;

/// A place shown as a postage stamp on a panel of coloured paper, its name in huge capitals behind
/// the stamp. A horizontal swipe slides the next illustration into the stamp while the paper and the
/// name change with it; a tap opens the place: the stamp grows until its illustration fills the
/// panel, the perforated border leaving through the edges, and the name comes forward over the scene.
/// With [autoPlay]: next place, open, close, next, next on an 8.4 s loop.
class PostageStampReveal extends StatefulWidget {
  PostageStampReveal({
    super.key,
    List<PostageStampPlace>? places,
    this.autoPlay = true,
    this.previewTime,
    this.labels = const ['INDEX', 'ALL', 'ABOUT'],
    this.emblem = 'B',
    this.closeLabel = 'CLOSE',
    this.onSelect,
    this.onOpen,
    this.onClose,
  }) : places = places ?? postageStampPlaces;

  static const loop = _M.loop;

  final List<PostageStampPlace> places;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;
  final List<String> labels;
  final String emblem, closeLabel;

  /// Called with the index of the place a swipe lands on, or that was opened or closed.
  final ValueChanged<int>? onSelect, onOpen, onClose;

  @override
  State<PostageStampReveal> createState() => _PostageStampRevealState();
}

class _PostageStampRevealState extends State<PostageStampReveal>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _pos = PostageStampTrack(), _open = PostageStampTrack();
  late final _painter = _Painter(this, _frame);

  /// Loop mode: the clock time the running loop started and the next script step.
  double? _loopStart;
  int _step = 0;

  /// After a touch: when the block walks home, and when the loop starts again.
  double? _idleAt, _restartAt;

  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _dragging = false;
  double _dragFrom = 0;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  // The frame's values.
  double pos = 0, open = 0;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;
  int get _n => widget.places.length;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_loopStart != null ||
          _idleAt != null ||
          _restartAt != null ||
          _pos.busy ||
          _open.busy ||
          _pointer != null);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  void _sync() {
    _idleAt = _restartAt = null;
    _loopStart = null;
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      _M.replay(_pos, _open, 0, t);
      pos = _pos.at(t);
      open = _open.at(t);
    } else {
      _pos.set(0);
      _open.set(0);
      pos = open = 0;
      if (_auto) {
        _loopStart = now;
        _step = 0;
      }
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _sync();

  @override
  void didUpdateWidget(PostageStampReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime ||
        oldWidget.autoPlay != widget.autoPlay) {
      _sync();
      wake();
    }
  }

  @override
  void onTick(double now, double dt) {
    final start = _loopStart;
    if (start != null) {
      var s = start;
      while (true) {
        if (_step < _M.script.length && s + _M.script[_step].$1 <= now) {
          _M.fire(_pos, _open, s + _M.script[_step].$1, _M.script[_step].$2);
          _step++;
        } else if (_step >= _M.script.length && now >= s + _M.loop) {
          // The same place under a smaller number, so the counter never grows.
          _pos.set(0);
          _open.set(0);
          s += _M.loop;
          _step = 0;
        } else {
          break;
        }
      }
      _loopStart = s;
    }
    final idle = _idleAt;
    if (idle != null && now >= idle) {
      _idleAt = null;
      if (!_dragging) {
        if (_open.target > .5) _toggle(idle);
        _slide(idle, (_pos.target / _n).roundToDouble() * _n);
        _restartAt = idle + _M.settle;
      }
    }
    final restart = _restartAt;
    if (restart != null && now >= restart) {
      _restartAt = null;
      _pos.set(0);
      _open.set(0);
      _loopStart = restart;
      _step = 0;
      onTick(now, 0);
      return;
    }
    _pos.prune(now);
    _open.prune(now);
    pos = _pos.at(now);
    open = _open.at(now);
    _frame.value++;
  }

  int _index(double p) => ((p.round() % _n) + _n) % _n;

  void _touched() {
    _loopStart = null;
    _restartAt = null;
    _idleAt = _auto ? now + _M.idle : null;
  }

  void _slide(
    double at,
    double target, {
    double velocity = 0,
    bool report = false,
  }) {
    final distance = target - _pos.target;
    if (reducedMotion) {
      _pos.timing(at, target);
    } else {
      _pos.spring(
        at,
        target,
        _M.slideStiffness,
        _M.slideDamping,
        velocity: distance.abs() > .001 ? velocity / distance : 0,
      );
    }
    if (report) {
      HapticFeedback.selectionClick();
      widget.onSelect?.call(_index(target));
    }
  }

  void _toggle(double at, {bool report = false}) {
    final opening = _open.target < .5;
    if (reducedMotion) {
      _open.timing(at, opening ? 1 : 0);
    } else {
      _open.spring(at, opening ? 1 : 0, _M.openStiffness, _M.openDamping);
    }
    if (report)
      (opening ? widget.onOpen : widget.onClose)?.call(_index(_pos.target));
  }

  void _tap() {
    _touched();
    HapticFeedback.lightImpact();
    _toggle(now, report: true);
    wake();
  }

  void _adjust(int direction) {
    if (widget.previewTime != null) return;
    _touched();
    _slide(now, _pos.target.roundToDouble() + direction, report: true);
    wake();
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _dragging = false;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final dx = e.localPosition.dx - _downAt.dx;
    if (!_dragging) {
      if ((e.localPosition - _downAt).distance < 8 || _open.target >= .5)
        return;
      _dragging = true;
      _dragFrom = _pos.target;
      _touched();
    }
    _pos.set(_dragFrom - dx / _M.dragSpan);
    pos = _pos.target;
    _frame.value++;
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (!_dragging) {
      if ((e.localPosition - _downAt).distance < 8) _tap();
      return;
    }
    _dragging = false;
    _touched();
    final v = _velocity.getVelocity().pixelsPerSecond.dx;
    final translation = e.localPosition.dx - _downAt.dx;
    // A swipe moves one place at most, however far it is thrown.
    final thrown = _dragFrom - (translation + v * .25) / _M.dragSpan;
    final from = _dragFrom.roundToDouble();
    final target = math.min(
      from + 1,
      math.max(from - 1, thrown.roundToDouble()),
    );
    _slide(now, target, velocity: -v / _M.dragSpan, report: target != from);
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_dragging) {
      _dragging = false;
      _touched();
      _slide(now, _dragFrom.roundToDouble());
    }
    wake();
  }

  String get _label {
    if (widget.places.isEmpty) return '';
    final place = widget.places[_index(_pos.target)];
    return '${place.top} ${place.bottom}, ${place.region}';
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = _index(_pos.target);
    String name(int i) => widget.places[(i % _n + _n) % _n].top;
    return Center(
      child: Semantics(
        container: true,
        button: true,
        label: _label,
        hint: 'Swipe to change place, tap to open it',
        value: name(index),
        increasedValue: name(index + 1),
        decreasedValue: name(index - 1),
        onTap: widget.previewTime == null ? _tap : null,
        onIncrease: () => _adjust(1),
        onDecrease: () => _adjust(-1),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _cancel,
          child: CustomPaint(
            size: const Size(_M.width, _M.height),
            painter: _painter,
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable frame) : super(repaint: frame);
  final _PostageStampRevealState s;

  static final _fill = Paint();
  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _M.shadowBlur);
  static final _miniShadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _M.miniShadowBlur);
  static final _trail = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5.5;
  static final _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3
    ..color = const Color(0xFFFFFFFF);

  List<PostageStampPlace> get places => s.widget.places;
  bool get reduced => s.reducedMotion;
  double get pos => s.pos;
  double get open => s.open;
  double get o => clamp01(open);
  double get travel => reduced ? 0 : 1;
  double get scale =>
      reduced ? (open > .5 ? _M.openScale : 1) : 1 + (_M.openScale - 1) * open;

  /// 1 at rest on a place, 0 halfway between two.
  double get settled {
    final d = math.min(1.0, (pos - pos.roundToDouble()).abs() * 2);
    return 1 - d * d * (3 - 2 * d);
  }

  double rel(int i) {
    final n = places.length.toDouble();
    var r = (i - pos).remainder(n);
    if (r < -n / 2) {
      r += n;
    } else if (r >= n / 2) {
      r -= n;
    }
    return r;
  }

  PostageStampPlace place(int offset) {
    final n = places.length;
    return places[((pos.round() + offset) % n + n) % n];
  }

  static Color _alpha(Color c, double a) =>
      c.withValues(alpha: c.a * (clamp01(a) * 50).round() / 50);

  @override
  void paint(Canvas canvas, Size size) {
    if (places.isEmpty) return;
    const panel = Rect.fromLTWH(0, 0, _M.width, _M.height);
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(panel, const Radius.circular(_M.radius)),
      );
    _back(canvas);
    final near = place(0);

    for (var i = 0; i < places.length; i++) {
      final p = places[i], r = rel(i);
      final a = reduced ? math.max(0.0, 1 - r.abs()) : 1.0;
      if (a <= 0) continue;
      _word(
        canvas,
        p.top,
        _alpha(p.ink, a),
        _M.width / 2 + r * _M.titleShift * travel,
        _M.titleTop,
      );
      _word(
        canvas,
        p.bottom,
        _alpha(p.ink, a),
        _M.width / 2 + r * _M.titleShift * _M.titleStagger * travel,
        _M.titleBottom,
      );
    }

    _stamp(canvas);

    // What is printed on the stamp: it grows with it and is gone before the border is.
    const centre = Offset(_M.width / 2, _M.height / 2);
    paintGroup(canvas, panel, math.max(0, 1 - o * 3), () {
      paintAbout(canvas, centre, scale: scale, () {
        const w = _M.window;
        final country = textPainter(
          near.country,
          typeStyle(
            11,
            const Color(0xFFFFFFFF),
            weight: FontWeight.w800,
            kerning: .4,
          ),
        );
        country.paint(
          canvas,
          Offset(w.left + 9, w.top + 9 + 7 - country.height / 2),
        );
        final box = Rect.fromCenter(
          center: Offset(w.right - 9 - 7.5, w.top + 9 + 7.5),
          width: 15,
          height: 15,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            box.deflate(.65),
            const Radius.circular(2.5 - .65),
          ),
          _border,
        );
        final emblem = textPainter(
          s.widget.emblem,
          typeStyle(10, const Color(0xFFFFFFFF), weight: FontWeight.w800),
        );
        emblem.paint(
          canvas,
          box.center - Offset(emblem.width / 2, emblem.height / 2),
        );
        for (var i = 0; i < places.length; i++) {
          final a = math.max(0.0, 1 - rel(i).abs() * 2);
          if (a <= 0) continue;
          final region = textPainter(
            places[i].region,
            typeStyle(
              10,
              _alpha(places[i].regionInk, a),
              weight: FontWeight.w800,
              kerning: .6,
            ),
          );
          region.paint(
            canvas,
            Offset(w.left + 9, w.bottom - 10 - 6.5 - region.height / 2),
          );
        }
      });
    });

    // The name again, in front of the scene once the place is open.
    final front = clamp01((o - .15) / .35);
    if (front > 0) {
      final ink = _alpha(near.ink, front);
      _word(
        canvas,
        near.top,
        ink,
        _M.width / 2,
        _M.titleTop + (_M.openTitleTop - _M.titleTop) * open * travel,
      );
      _word(
        canvas,
        near.bottom,
        ink,
        _M.width / 2,
        _M.titleBottom + (_M.openTitleBottom - _M.titleBottom) * open * travel,
      );
    }

    final close = clamp01((o - .6) / .4);
    if (close > 0) {
      final c = Offset(_M.width / 2, _M.height - 50 + (1 - open) * 10 * travel);
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: 62, height: 24),
        const Radius.circular(12),
      );
      canvas.drawRRect(pill, _fill..color = _alpha(_M.cream, close));
      final label = textPainter(
        s.widget.closeLabel,
        typeStyle(
          8,
          _alpha(rgb(0x2c2a26), close),
          weight: FontWeight.w800,
          kerning: .8,
        ),
      );
      label.paint(canvas, c - Offset(label.width / 2, label.height / 2));
    }

    final small = typeStyle(
      7.5,
      rgb(0xffffff, .92),
      weight: FontWeight.w800,
      kerning: .5,
    );
    final labels = s.widget.labels;
    final left = textPainter(labels.isNotEmpty ? labels[0] : '', small);
    left.paint(canvas, Offset(14, 16 - left.height / 2));
    canvas.drawCircle(
      Offset(14 + left.width + 4 + 2, 16),
      2,
      _fill..color = const Color(0xFFFFFFFF),
    );
    final right = textPainter(labels.length > 2 ? labels[2] : '', small);
    right.paint(
      canvas,
      Offset(_M.width - 14 - right.width, 16 - right.height / 2),
    );
    final middle = textPainter(labels.length > 1 ? labels[1] : '', small);
    middle.paint(
      canvas,
      Offset(_M.width / 2 - middle.width / 2, 16 - middle.height / 2),
    );

    final shown = settled;
    if (shown > 0) {
      final caption = textPainter(
        near.caption,
        typeStyle(
          6.5,
          _alpha(rgb(0xffffff, .92), shown),
          weight: FontWeight.w700,
          kerning: .4,
        ),
        maxLines: 1,
      );
      caption.paint(
        canvas,
        Offset(
          _M.width / 2 - caption.width / 2,
          _M.height - 15 - caption.height / 2,
        ),
      );
    }
    canvas.restore();
  }

  void _word(Canvas canvas, String text, Color color, double x, double y) {
    final p = textPainter(
      text,
      typeStyle(
        _M.titleSize,
        color,
        weight: FontWeight.w900,
        kerning: -1.5,
        lineHeight: _M.titleLine,
      ),
    );
    p.paint(canvas, Offset(x - p.width / 2, y - p.height / 2));
  }

  /// The paper, the dotted trail and the two corner stamps: everything behind the name.
  void _back(Canvas canvas) {
    final n = places.length;
    final base = pos.floor();
    final mix = pos - base;
    final from = places[(base % n + n) % n],
        to = places[((base + 1) % n + n) % n];
    const panel = Rect.fromLTWH(0, 0, _M.width, _M.height);
    canvas
      ..drawRect(panel, _fill..color = from.paper)
      ..drawRect(
        panel,
        _fill..color = to.paper.withValues(alpha: clamp01(mix)),
      );

    final shown = settled * (1 - o);
    if (shown > .001) {
      canvas
        ..save()
        ..translate((pos.roundToDouble() - pos) * 30 * travel, 0)
        ..drawPath(
          _M.trailDashes,
          _trail..color = _M.trail.withValues(alpha: shown),
        )
        ..restore();
    }

    final away = (1 - shown) * travel;
    final miniAlpha = reduced ? shown : 1.0;
    _mini(
      canvas,
      place(-1),
      Offset(
        _M.miniTopLeft.dx - away * _M.miniTravel.width,
        _M.miniTopLeft.dy - away * _M.miniTravel.height,
      ),
      miniAlpha,
    );
    _mini(
      canvas,
      place(1),
      Offset(
        _M.miniBottomRight.dx + away * _M.miniTravel.width,
        _M.miniBottomRight.dy + away * _M.miniTravel.height,
      ),
      miniAlpha,
    );
  }

  void _mini(Canvas canvas, PostageStampPlace place, Offset at, double alpha) {
    if (alpha <= .001) return;
    final rect = Offset.zero & _M.mini;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..drawRect(
        rect.shift(_M.miniShadow),
        _miniShadow..color = Color.fromRGBO(0, 0, 0, .26 * alpha),
      )
      ..save()
      ..clipRect(rect)
      ..drawPath(_M.miniEdge, _fill..color = _M.cream.withValues(alpha: alpha))
      ..restore()
      ..clipRect(rect.deflate(_M.miniBorder))
      ..drawRect(rect, _fill..color = place.sky.withValues(alpha: alpha))
      ..drawPath(
        _M.miniGround,
        _fill..color = place.ground.withValues(alpha: alpha),
      )
      ..restore();
  }

  /// The stamp: shadow, perforated paper and the illustrations sliding through its window.
  void _stamp(Canvas canvas) {
    const centre = Offset(_M.width / 2, _M.height / 2);
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(scale)
      ..translate(-centre.dx, -centre.dy);
    final shade = .3 * (1 - o);
    if (shade > .001)
      canvas.drawRect(
        _M.stamp.shift(_M.shadow),
        _shadow..color = Color.fromRGBO(0, 0, 0, shade),
      );
    canvas
      ..save()
      ..clipRect(_M.stamp)
      ..drawPath(_M.edge, _fill..color = _M.cream)
      ..restore()
      ..save()
      ..clipRect(_M.window);
    final frame = Offset.zero & _M.window.size;
    for (var i = 0; i < places.length; i++) {
      final r = rel(i);
      if (r.abs() >= 1) continue;
      final p = places[i];
      final a = reduced ? 1 - r.abs() : 1.0;
      canvas
        ..save()
        ..translate(
          _M.window.left + r * _M.window.width * travel,
          _M.window.top,
        )
        ..clipRect(frame)
        ..drawRect(frame, _fill..color = p.sky.withValues(alpha: a));
      for (final layer in p.layers) {
        final z = 1 + open * layer.depth * _M.openZoom * travel;
        canvas
          ..save()
          ..translate(
            -r * (1 - layer.depth) * _M.slideLag * travel,
            open * (layer.depth - .5) * _M.openLift * travel,
          )
          ..translate(_M.pivot.dx, _M.pivot.dy)
          ..scale(z)
          ..translate(-_M.pivot.dx, -_M.pivot.dy)
          ..drawPath(
            layer.shape,
            _fill..color = layer.color.withValues(alpha: a),
          )
          ..restore();
      }
      canvas.restore();
    }
    canvas
      ..restore()
      ..restore();

    // Paper grain over the whole panel, the same specks every frame.
    final (light, dark) = _M.grain;
    canvas
      ..drawPath(light, _fill..color = const Color.fromRGBO(255, 255, 255, .07))
      ..drawPath(dark, _fill..color = const Color.fromRGBO(0, 0, 0, .06));
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
