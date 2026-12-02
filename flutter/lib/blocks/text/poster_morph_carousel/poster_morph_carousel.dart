import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = PosterMorphCarouselMotion;
typedef _Art = PosterMorphCarouselArtwork;

const _stage = 0x141416;

/// Kiln 26's five conference posters on a dark wall. Every 1.6 s the next poster slides up over the
/// current one in six vertical slats, each a moment after the one to its left, while the counter
/// under it rolls to the next number. A sideways drag scrubs through the posters (260 pt each);
/// letting go snaps to the nearest, holds it for 2 s and carries on from there.
class PosterMorphCarousel extends StatefulWidget {
  const PosterMorphCarousel({
    super.key,
    this.brand = 'Kiln 26',
    this.action = 'Get your ticket',
    this.autoPlay = true,
    this.previewTime,
  });

  final String brand;
  final String action;

  /// Changes poster every 1.6 s, on a loop of [loop] s.
  final bool autoPlay;

  /// Freezes the loop at one moment (taken `% loop`): tests and stills.
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<PosterMorphCarousel> createState() => PosterMorphCarouselState();
}

/// The screen's rects, from its size and insets.
class _Layout {
  _Layout(this.size, this.insets)
    : width = size.width - 40,
      height = ((size.width - 40) * 1.325).roundToDouble() {
    y = size.height * .48 - height / 2;
  }

  final Size size;
  final EdgeInsets insets;
  final double width;
  final double height;
  late final double y;

  double get buttonTop => size.height - insets.bottom - 72;
}

class PosterMorphCarouselState extends State<PosterMorphCarousel>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  _Layout? _layout;
  List<ui.Picture>? _posters;
  (double, double)? _postersKey;

  // The clock of the loop and the finger, as Swift's view state.
  double _origin = 0;
  bool _touching = false;
  bool _panActive = false;
  bool _manual = false;
  double _grabbed = 0;
  double _dragIndex = 0;
  double _from = 0;
  double _snapTo = 0;
  double? _released;
  double _lastStep = 0;
  Offset _start = Offset.zero;
  double? _pausedAt;
  double _frozenIndex = 0;
  int _shownPoster = 0;

  bool get _previewing => widget.previewTime != null;

  /// The poster index of this moment (fractional while a change runs).
  double get index {
    final t = widget.previewTime;
    if (t != null) return reducedMotion ? 0 : _M.index(_M.modulo(t, _M.loop));
    if (_pausedAt != null) return _frozenIndex;
    if (_touching) return _dragIndex;
    final released = _released;
    if (_manual && released != null) {
      final since = math.max(0.0, now - released);
      if (since < _M.snap)
        return _from + (_snapTo - _from) * _M.easeInOut(since / _M.snap);
      if (since <= _M.snap + _M.hold || !widget.autoPlay) return _snapTo;
      final elapsed = since - _M.snap - _M.hold + _M.modulo(_snapTo) * _M.stop;
      return _M.index(_M.modulo(elapsed, _M.loop));
    }
    if (!widget.autoPlay) return _snapTo;
    return _M.index(_M.modulo(math.max(0, now - _origin), _M.loop));
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _Art.clear();
    _dropPosters();
    _frame.value++;
  }

  void _dropPosters() {
    for (final p in _posters ?? const <ui.Picture>[]) {
      p.dispose();
    }
    _posters = null;
    _postersKey = null;
  }

  @override
  void didUpdateWidget(PosterMorphCarousel old) {
    super.didUpdateWidget(old);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _dropPosters();
    _frame.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      if (_touching) _finalizeTouch();
      if (_pausedAt == null) {
        _frozenIndex = index;
        _pausedAt = now;
      }
    } else if (_pausedAt != null) {
      final duration = now - _pausedAt!;
      _origin += duration;
      if (_released != null) _released = _released! + duration;
      _pausedAt = null;
    }
    _frame.value++;
  }

  @override
  bool get moving {
    if (_previewing || _pausedAt != null) return false;
    if (widget.autoPlay || _touching) return true;
    final released = _released;
    return _manual && released != null && now - released < _M.snap + _M.hold;
  }

  @override
  void onTick(double now, double dt) {
    final released = _released;
    if (_manual &&
        !_touching &&
        released != null &&
        now - released >= _M.snap + _M.hold) {
      // Carry on from the poster that was chosen.
      _origin = released + _M.snap + _M.hold - _M.modulo(_snapTo) * _M.stop;
      _manual = false;
    }
    _frame.value++;
    final shown = _M.modulo(_M.step(index)).toInt();
    if (shown != _shownPoster) setState(() => _shownPoster = shown);
  }

  void _down(PointerDownEvent e) {
    final l = _layout;
    if (_previewing || reducedMotion || l == null) return;
    final p = e.localPosition;
    // The footer (the button) is outside the drag area.
    if (!(p.dy < l.buttonTop || p.dx < 20 || p.dx > l.size.width - 20)) return;
    final current = index;
    _touching = true;
    _panActive = false;
    _manual = true;
    _grabbed = current;
    _dragIndex = current;
    _lastStep = _M.step(current);
    _start = p;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!_touching) return;
    final d = e.localPosition - _start;
    if (d.distance >= 4) _panActive = true;
    if (!_panActive) return;
    final next = _grabbed - d.dx / _M.per;
    _dragIndex = next;
    if (_M.step(next) != _lastStep) {
      _lastStep = _M.step(next);
      HapticFeedback.selectionClick();
    }
    _frame.value++;
  }

  void _up(PointerEvent e) {
    if (!_touching) return;
    _finalizeTouch();
    wake();
  }

  void _finalizeTouch() {
    _touching = false;
    _panActive = false;
    _from = _dragIndex;
    _snapTo = _M.step(_dragIndex);
    _released = now;
  }

  List<ui.Picture> _postersFor(_Layout l) {
    final key = (l.width, l.height);
    if (_postersKey != key || _posters == null) {
      _dropPosters();
      _postersKey = key;
      _posters = _Art.posters(l.width, l.height);
    }
    return _posters!;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final insets = MediaQuery.paddingOf(context);
      final l = _layout;
      if (l == null || l.size != size || l.insets != insets)
        _layout = _Layout(size, insets);
      final layout = _layout!;
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                label: 'Conference posters. Swipe to change poster.',
                value: 'Poster ${_shownPoster + 1} of 5',
                child: CustomPaint(painter: _PosterPainter(this, _frame)),
              ),
            ),
            Positioned(
              left: 20,
              top: size.height - insets.bottom - 14 - 58,
              width: layout.width,
              height: 58,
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

class _PosterPainter extends CustomPainter {
  _PosterPainter(this.state, ValueNotifier<int> frame) : super(repaint: frame);
  final PosterMorphCarouselState state;

  static TextStyle _archivo(double size, Color color) => TextStyle(
    fontFamily: posterMorphCarouselFamily,
    fontSize: size,
    color: color,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final l = state._layout;
    if (l == null) return;
    final w = l.width;
    final h = l.height;
    final y = l.y;
    canvas.drawRect(Offset.zero & size, Paint()..color = rgb(_stage));

    final index = state.index;
    final posters = state._postersFor(l);
    final base = index.floorToDouble();
    final current = _M.modulo(base).toInt();
    final next = (current + 1) % _M.count;
    final fraction = index - base;

    // The shadow under the poster: a blurred rounded rect, lower and narrower.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(30, y + 24, w - 20, h),
        const Radius.circular(18),
      ),
      Paint()
        ..color = rgb(0, .5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.save();
    canvas.translate(20, y);
    canvas.drawPicture(posters[current]);
    if (fraction > 0) {
      final sw = w / _M.slats;
      for (var slat = 0; slat < _M.slats; slat++) {
        final p = _M.slat(slat, fraction);
        if (p <= 0) continue;
        canvas.save();
        // Clip before moving: each poster keeps its own corners.
        canvas.clipRect(Rect.fromLTWH(slat * sw - .5, 0, sw + 1, h));
        canvas.translate(0, (1 - p) * h);
        canvas.drawPicture(posters[next]);
        canvas.restore();
      }
    }
    canvas.restore();

    // The row under the poster: the place and dates, and the rolling counter.
    final rowTop = y + h + 14;
    final place = textPainter(
      'Lisbon · 12–16 May 2026',
      typeStyle(13, rgb(0xFFFFFF, .6), weight: FontWeight.w600),
    );
    place.paint(canvas, Offset(20, rowTop + (20 - place.height) / 2));
    final of = textPainter(' / 05', _archivo(14, rgb(0xFFFFFF, .45)));
    final ofX = 20 + w - of.width;
    of.paint(canvas, Offset(ofX, rowTop + (20 - of.height) / 2));
    var column = 0.0;
    for (var row = 0; row < 5; row++) {
      column = math.max(
        column,
        textPainter('0${row + 1}', _archivo(14, rgb(0xFFFFFF))).width,
      );
    }
    final colX = ofX - column;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(colX, rowTop, column, 20));
    final roll = -20 * _M.modulo(index);
    for (var row = 0; row < 6; row++) {
      final top = rowTop + roll + row * 20;
      if (top > rowTop + 20 || top < rowTop - 20) continue;
      final digits = textPainter(
        '0${row % 5 + 1}',
        _archivo(14, rgb(0xFFFFFF)),
      );
      digits.paint(
        canvas,
        Offset(
          colX + (column - digits.width) / 2,
          top + (20 - digits.height) / 2,
        ),
      );
    }
    canvas.restore();

    // The header: the brand and "Poster wall".
    final headTop = l.insets.top + 8;
    final brand = textPainter(state.widget.brand, _archivo(18, rgb(0xFFFFFF)));
    brand.paint(canvas, Offset(20, headTop + (34 - brand.height) / 2));
    final wall = textPainter(
      'Poster wall',
      typeStyle(14, rgb(0xFFFFFF, .55), weight: FontWeight.w600),
    );
    wall.paint(
      canvas,
      Offset(20 + w - wall.width, headTop + (34 - wall.height) / 2),
    );

    // The line above the poster, centred in its width.
    final line = textPainter(
      'Five posters for five days of making',
      typeStyle(13, rgb(0xFFFFFF, .6), weight: FontWeight.w600),
    );
    line.paint(canvas, Offset(20 + (w - line.width) / 2, y - 30));

    // The ticket button.
    final buttonTop = size.height - l.insets.bottom - 14 - 58;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(20, buttonTop, w, 58),
        const Radius.circular(29),
      ),
      Paint()..color = rgb(0xFFFFFF),
    );
    final action = textPainter(state.widget.action, _archivo(15, rgb(_stage)));
    action.paint(
      canvas,
      Offset(20 + (w - action.width) / 2, buttonTop + (58 - action.height) / 2),
    );
  }

  @override
  bool shouldRepaint(_PosterPainter old) => old.state != state;
}
