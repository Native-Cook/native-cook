import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = YearPhotoCounterMotion;
typedef _F = YearPhotoCounterFont;

/// The four bundled prints, decoded once.
abstract final class YearPhotoCounterResources {
  static final List<ui.Image?> photos = [null, null, null, null];
  static Future<void>? _loading;

  static bool get ready => photos.every((p) => p != null);

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (var k = 0; k < 4; k++) {
      final data = await rootBundle.load(
        'lib/blocks/text/year_photo_counter/assets/year-${_M.eras[k].year}.jpg',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      photos[k] = (await codec.getNextFrame()).image;
    }
  }
}

/// An exhibition guide: a four-digit year rolls digit by digit while the old print flies off to
/// the left and the next one drops onto the table, the room's colour, caption and timeline
/// following. Swiping sideways scrubs the eras (240 pt per stop); a release snaps to the nearest,
/// holds 2 s and the loop carries on from there.
class YearPhotoCounter extends StatefulWidget {
  const YearPhotoCounter({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the 8.8 s loop by itself.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<YearPhotoCounter> createState() => YearPhotoCounterState();
}

class YearPhotoCounterState extends State<YearPhotoCounter>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);

  /// The autoplay clock, 0 <= loopTime < loop.
  double loopTime = 0;

  /// True from a touch until the snapped era has been held and the loop takes over again.
  bool manual = false;
  bool _touching = false, _panActive = false;
  double _grabbed = 0, _dragged = 0, _snapFrom = 0, _snapTo = 0;
  double? _releasedAt;
  int _lastStep = 0;
  Offset _downAt = Offset.zero;

  bool get _previewing => widget.previewTime != null;

  @override
  bool get moving {
    if (_previewing || reducedMotion) return false;
    if (!manual) return widget.autoPlay;
    final released = _releasedAt;
    if (_touching || released == null) return false;
    return widget.autoPlay || now - released < _M.snap;
  }

  /// The era position drawn now: whole numbers rest on an era, fractions are mid-change.
  double get index {
    if (reducedMotion) return 0;
    final preview = widget.previewTime;
    if (preview != null) return _M.index(preview % _M.loop);
    if (manual) {
      final released = _releasedAt;
      if (_touching || released == null) return _dragged;
      final since = math.max(0.0, now - released);
      if (since < _M.snap) {
        return _snapFrom + (_snapTo - _snapFrom) * _M.ease(since / _M.snap);
      }
      return _snapTo;
    }
    return widget.autoPlay ? _M.index(loopTime) : 0;
  }

  /// The era shown (nearest whole index), for semantics and tests.
  int get era => _M.wrap((index + .5).floor());

  @override
  void initState() {
    super.initState();
    if (!YearPhotoCounterResources.ready) {
      YearPhotoCounterResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(YearPhotoCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void onTick(double now, double dt) {
    final released = _releasedAt;
    if (manual) {
      if (!_touching && released != null && widget.autoPlay) {
        final since = now - released;
        if (since >= _M.snap + _M.hold) {
          // Rebase the loop onto the snapped era, as the source does after its snap and hold.
          loopTime = _M.mod(
            _M.wrap(_snapTo.round()) * _M.stop + since - _M.snap - _M.hold,
            _M.loop,
          );
          manual = false;
          _releasedAt = null;
        }
      }
    } else if (widget.autoPlay) {
      loopTime = (loopTime + dt) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
    }
    _repaint.value++;
  }

  void _down(PointerDownEvent e) {
    if (_previewing || reducedMotion || _touching) return;
    final current = index;
    _grabbed = current;
    _dragged = current;
    _lastStep = (current + .5).floor();
    _touching = true;
    manual = true;
    _panActive = false;
    _releasedAt = null;
    _downAt = e.position;
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    if (!_touching) return;
    final d = e.position - _downAt;
    if (!_panActive && d.distance >= 4) _panActive = true;
    if (!_panActive) return;
    _dragged = _grabbed - d.dx / _M.per;
    final step = (_dragged + .5).floor();
    if (step != _lastStep) {
      _lastStep = step;
      HapticFeedback.selectionClick();
    }
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (!_touching) return;
    _touching = false;
    _snapFrom = _dragged;
    _snapTo = (_dragged + .5).floorToDouble();
    _releasedAt = now;
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: ValueListenableBuilder(
        valueListenable: _repaint,
        builder: (context, _, child) {
          final e = _M.eras[era];
          return Semantics(
            label: 'Carry On. Room 3. ${e.year}. ${e.title}.',
            hint: 'Swipe to change year.',
            child: child,
          );
        },
        child: CustomPaint(
          painter: _Painter(this, insets, _repaint),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.insets, Listenable repaint)
    : super(repaint: repaint);
  final YearPhotoCounterState state;
  final EdgeInsets insets;

  static final _fill = Paint();
  static final _photo = Paint()..filterQuality = FilterQuality.medium;
  static final _shadow = Paint()
    ..color = rgb(0x000000, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);

  static double _q(double a) => (a.clamp(0.0, 1.0) * 50).round() / 50;

  static TextStyle _display(double size) =>
      typeStyle(size, rgb(_M.ink), family: _F.display);

  static TextStyle _mono(double size, double opacity, {double? lineHeight}) =>
      typeStyle(
        size,
        rgb(_M.ink, opacity),
        family: _F.mono,
        lineHeight: lineHeight,
      );

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final index = state.index;
    final base = index.floor();
    final fraction = index - base;
    final a = _M.wrap(base), b = _M.wrap(base + 1);
    final eased = _M.ease(fraction);
    canvas.drawRect(
      Offset.zero & size,
      _fill
        ..color = rgb(
          _M.mix(_M.eras[a].background, _M.eras[b].background, eased),
        ),
    );

    final brand = textPainter('Carry On', _display(16));
    brand.paint(canvas, Offset(24, insets.top + 8 + (34 - brand.height) / 2));
    final meta = textPainter('Room 3 · 1905 – 2021', _mono(12, .6));
    meta.paint(
      canvas,
      Offset(w - 24 - meta.width, insets.top + 8 + (34 - meta.height) / 2),
    );

    // The year: each digit rolls forward in its own 80 x 110 window.
    for (var i = 0; i < 4; i++) {
      final old = _M.digit(_M.eras[a].year, i);
      final next = _M.digit(_M.eras[b].year, i);
      final steps = next >= old ? next - old : next + 10 - old;
      final local = _M.clamp((fraction * .8 - .08 * i) / .5);
      final pos = old + steps * _M.ease(local);
      final column = Rect.fromLTWH((w - 320) / 2 + i * 80, h * .13, 80, 110);
      canvas
        ..save()
        ..clipRect(column);
      final row = pos.floor();
      for (var r = row; r <= math.min(row + 1, 19); r++) {
        final digit = textPainter('${r % 10}', _display(92));
        digit.paint(
          canvas,
          Offset(
            column.left + (80 - digit.width) / 2,
            column.top + (r - pos) * 110 + (110 - digit.height) / 2,
          ),
        );
      }
      canvas.restore();
    }

    // Outgoing print below the incoming one.
    final outgoing = math.pow(_M.clamp(fraction * .8 / .45), 3).toDouble();
    _print(
      canvas,
      size,
      a,
      opacity: 1 - _M.clamp((outgoing - .7) / .3),
      x: -420 * outgoing,
      y: 0,
      rotation: _M.eras[a].tilt - 24 * outgoing,
      scale: 1,
    );
    final incoming = _M.clamp((fraction * .8 - .25) / .55);
    final landed = _M.back(incoming);
    _print(
      canvas,
      size,
      b,
      opacity: _M.clamp(incoming * 4),
      x: 0,
      y: -160 * (1 - landed),
      rotation: _M.eras[b].tilt + 14 * (1 - landed),
      scale: 1.15 - .15 * landed,
    );

    // Captions cross-fade, rising 8 pt into place.
    for (var k = 0; k < 4; k++) {
      var distance = _M.mod((index - k).abs(), 4);
      distance = math.min(distance, 4 - distance);
      final opacity = 1 - _M.clamp(distance / .5);
      if (opacity <= 0) continue;
      final title = textPainter(_M.eras[k].title, _display(18));
      final text = textPainter(
        _M.eras[k].text,
        _mono(13, .72, lineHeight: 19),
        width: w - 64,
        align: TextAlign.center,
      );
      final top = h * .5 + 168 + 8 * (1 - opacity);
      paintGroup(
        canvas,
        Rect.fromLTWH(0, top, w, title.height + 6 + text.height),
        opacity,
        () {
          title.paint(canvas, Offset((w - title.width) / 2, top));
          text.paint(canvas, Offset(32, top + title.height + 6));
        },
      );
    }

    // The timeline: track, ticks, years and the marker sliding between them.
    final labels = [
      for (final e in _M.eras) textPainter('${e.year}', _mono(12, .7)),
    ];
    final trackTop = h - insets.bottom - 18 - labels[0].height - 8 - 18;
    final trackWidth = w - 64;
    canvas.drawRect(
      Rect.fromLTWH(32, trackTop + 8, trackWidth, 2),
      _fill..color = rgb(_M.ink, .25),
    );
    var total = 0.0;
    for (final l in labels) {
      total += l.width;
    }
    final gap = (trackWidth + 28 - total) / 3;
    for (var k = 0; k < 4; k++) {
      final x = 32 + k / 3 * trackWidth;
      canvas.drawRect(
        Rect.fromLTWH(x - 1, trackTop + 4, 2, 10),
        _fill..color = rgb(_M.ink, .45),
      );
      labels[k].paint(
        canvas,
        Offset(18 + k * (labels[k].width + gap), trackTop + 26),
      );
    }
    final marker = a + (b - a) * eased;
    canvas.drawCircle(
      Offset(32 + marker / 3 * trackWidth, trackTop + 9),
      7,
      _fill..color = rgb(_M.ink),
    );
  }

  void _print(
    Canvas canvas,
    Size size,
    int k, {
    required double opacity,
    required double x,
    required double y,
    required double rotation,
    required double scale,
  }) {
    if (opacity <= 0) return;
    canvas
      ..save()
      ..translate(size.width / 2 + x, size.height * .5 - 9 + y)
      ..rotate(rotation * math.pi / 180)
      ..scale(scale);
    const paper = Rect.fromLTWH(-126, -156, 252, 312);
    // Swift sets the opacity on a context copy: the shadow layer (paper and its shadow), the
    // photo and the caption each fade on their own, not as one group.
    paintGroup(canvas, paper.inflate(40), opacity, () {
      canvas
        ..drawRect(paper.shift(const Offset(0, 8)), _shadow)
        ..drawRect(paper, _fill..color = rgb(_M.paper));
    });
    {
      final image = YearPhotoCounterResources.photos[k];
      if (image != null) {
        // Aspect-fill the inner box: 10 pt borders and a 30 pt bottom margin.
        const target = Rect.fromLTWH(-116, -146, 232, 272);
        final iw = image.width.toDouble(), ih = image.height.toDouble();
        final ratio = math.max(target.width / iw, target.height / ih);
        final dst = Rect.fromCenter(
          center: target.center,
          width: iw * ratio,
          height: ih * ratio,
        );
        canvas
          ..save()
          ..clipRect(target)
          ..drawImageRect(
            image,
            Offset.zero & Size(iw, ih),
            dst,
            _photo..color = rgb(0xFFFFFF, opacity),
          )
          ..restore();
      }
      final e = _M.eras[k];
      final caption = textPainter(
        'No. ${'${k + 1}'.padLeft(2, '0')} · ${e.year}',
        _mono(10, _q(.6 * opacity)),
      );
      caption.paint(canvas, Offset(-114, 156 - 9 - caption.height));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.state != state || old.insets != insets;
}
