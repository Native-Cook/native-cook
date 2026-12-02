import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = StormCloudWeatherMotion;

const _regular = 'StormCloudWeatherInterRegular';
const _semibold = 'StormCloudWeatherInterSemiBold';
const _outfit = 'StormCloudWeatherOutfitMedium';

/// The shader program and the three hour cards' small clay scenes, baked once.
abstract final class StormCloudWeatherResources {
  static ui.FragmentProgram? program;
  static final hours = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => program != null && hours.length == 3;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final p = program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/details/storm_cloud_weather/scene.frag',
    );
    final f = StormCloudWeatherFrame();
    for (var i = 0; i < 3; i++) {
      const k = 3.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(k);
      final shader = p.fragmentShader();
      f
        ..from = i
        ..to = i
        ..m = 1
        ..blend();
      setSceneUniforms(
        shader,
        const Offset(28, 30),
        21,
        -0.2,
        0.6,
        f.weather,
        0,
      );
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 56, 56),
        Paint()..shader = shader,
      );
      final picture = recorder.endRecording();
      hours.add(await picture.toImage((56 * k).round(), (56 * k).round()));
      picture.dispose();
      shader.dispose();
    }
  }
}

void setSceneUniforms(
  ui.FragmentShader s,
  Offset c,
  double scale,
  double yaw,
  double time,
  StormCloudWeatherWeather w,
  double flash,
) {
  s
    ..setFloat(0, c.dx)
    ..setFloat(1, c.dy)
    ..setFloat(2, scale)
    ..setFloat(3, yaw)
    ..setFloat(4, time)
    ..setFloat(5, w.r)
    ..setFloat(6, w.g)
    ..setFloat(7, w.b)
    ..setFloat(8, w.moon)
    ..setFloat(9, w.sun)
    ..setFloat(10, w.bolt)
    ..setFloat(11, w.rain)
    ..setFloat(12, flash)
    ..setFloat(13, w.puff);
}

/// A dark weather screen for one city: a clay cloud, ray-marched, that morphs between a night storm
/// with a crescent moon, a lightning bolt and falling drops, a grey shower cloud and a sunny cloud. The
/// stats count over, the sky warms with the sun. Three hour cards pick the weather; dragging the cloud
/// turns the camera about it and springs back.
class StormCloudWeather extends StatefulWidget {
  const StormCloudWeather({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onPick,
  });

  /// Plays the storm, the showers and the sun in turn (9 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [StormCloudWeatherMotion.loop]).
  final double? previewTime;
  final ValueChanged<int>? onPick;

  @override
  State<StormCloudWeather> createState() => StormCloudWeatherState();
}

class StormCloudWeatherState extends State<StormCloudWeather>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final clock = StormCloudWeatherClock();
  final frame = StormCloudWeatherFrame();
  late final _painter = _StormCloudWeatherPainter(this, _repaint);
  ui.FragmentShader? shader;

  /// The safe area, read in build for the painter.
  EdgeInsets insets = EdgeInsets.zero;
  int _shownTo = 0;
  int? _pressed;
  int? _pointer;
  Offset _down = Offset.zero;
  bool _panning = false, _activated = false;
  VelocityTracker? _velocity;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    if (StormCloudWeatherResources.ready) {
      shader = StormCloudWeatherResources.program!.fragmentShader();
    } else {
      StormCloudWeatherResources.load().then((_) {
        if (!mounted) return;
        shader = StormCloudWeatherResources.program!.fragmentShader();
        _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _sample(0);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    shader?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(StormCloudWeather oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sample(0);
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _sample(0);
    wake();
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || !clock.still);

  void _sample(double dt) {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.at(preview % _M.loop, frame, reducedMotion);
    } else {
      clock.sample(dt, auto: _auto, reduced: reducedMotion, f: frame);
    }
    frame.blend();
    _repaint.value++;
    if (frame.to != _shownTo) {
      _shownTo = frame.to;
      scheduleMicrotask(() {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void onTick(double now, double dt) => _sample(dt);

  _StormLayout get _layout {
    final size = (context.findRenderObject()! as RenderBox).size;
    return _StormLayout(size, insets);
  }

  void pick(int i) {
    if (clock.pick(i, reduced: reducedMotion)) {
      HapticFeedback.selectionClick();
      widget.onPick?.call(i);
    }
    wake();
  }

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null || widget.previewTime != null) return;
    final l = _layout;
    final p = event.localPosition;
    _pointer = event.pointer;
    _down = p;
    _panning = false;
    _pressed = null;
    if (l.scene.contains(p)) {
      _panning = true;
      _activated = false;
      _velocity = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, p);
      clock.began();
    } else {
      for (var i = 0; i < 3; i++) {
        if (l.hour(i, frame.to == i).contains(p)) _pressed = i;
      }
    }
    _repaint.value++;
    wake();
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final p = event.localPosition;
    if (_panning) {
      _velocity?.addPosition(event.timeStamp, p);
      if ((p - _down).distance >= 4) _activated = true;
      if (_activated) clock.changed(p.dx - _down.dx);
      wake();
    } else if (_pressed != null &&
        !_layout
            .hour(_pressed!, frame.to == _pressed)
            .inflate(20)
            .contains(p)) {
      _pressed = null;
      _repaint.value++;
    }
  }

  void _pointerUp(PointerEvent event, {bool cancelled = false}) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_panning) {
      _panning = false;
      final v = _activated
          ? (_velocity?.getVelocity().pixelsPerSecond.dx ?? 0)
          : 0.0;
      clock.ended(v);
      _velocity = null;
    } else if (_pressed != null) {
      final i = _pressed!;
      _pressed = null;
      if (!cancelled) pick(i);
    }
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = this.insets = MediaQuery.paddingOf(context);
    final copy = _M.copy[frame.to];
    return ColoredBox(
      color: rgb(0x0d1b28),
      child: LayoutBuilder(
        builder: (context, box) {
          final l = _StormLayout(box.biggest, insets);
          return Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Porto, Portugal weather',
                  hint:
                      'Pick an hour to see its weather; drag the cloud to turn it',
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _pointerDown,
                    onPointerMove: _pointerMove,
                    onPointerUp: _pointerUp,
                    onPointerCancel: (e) => _pointerUp(e, cancelled: true),
                    child: CustomPaint(painter: _painter, size: Size.infinite),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: l.scene,
                child: Semantics(
                  container: true,
                  image: true,
                  label: '${copy.sky}, ${copy.temp} degrees',
                  child: const SizedBox.expand(),
                ),
              ),
              for (var i = 0; i < 3; i++)
                Positioned.fromRect(
                  rect: l.hour(i, frame.to == i),
                  child: Semantics(
                    container: true,
                    button: true,
                    selected: frame.to == i,
                    label:
                        '${_M.copy[i].label}, ${_M.copy[i].temp} degrees, ${_M.copy[i].sky}',
                    onTap: () => pick(i),
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The page's rects (Swift's `StormCloudWeatherPage`).
class _StormLayout {
  _StormLayout(this.size, EdgeInsets insets)
    : top = insets.top,
      bottom = insets.bottom;
  final Size size;
  final double top, bottom;

  double get sy => top + 78;
  double get panelY => sy + 430;
  Rect get scene => Rect.fromLTWH(0, sy, size.width, 350);
  double get cardWidth => (size.width - 68) / 3;
  double get rowY => panelY + 57;
  Rect hour(int i, bool selected) => Rect.fromLTWH(
    24 + i * (cardWidth + 10),
    rowY + (selected ? -6 : 0),
    cardWidth,
    104,
  );
  Rect get tabs =>
      Rect.fromLTWH(20, size.height - bottom - 66, size.width - 40, 60);
}

final List<Path> _tabPaths = () {
  final home = Path()
    ..moveTo(4, 11)
    ..lineTo(12, 4)
    ..lineTo(20, 11)
    ..lineTo(20, 19)
    ..arcTo(const Rect.fromLTWH(18, 18, 2, 2), 0, math.pi / 2, false)
    ..lineTo(15, 20)
    ..lineTo(15, 14)
    ..lineTo(9, 14)
    ..lineTo(9, 20)
    ..lineTo(5, 20)
    ..arcTo(const Rect.fromLTWH(4, 18, 2, 2), math.pi / 2, math.pi / 2, false)
    ..close();
  // SVG `a r r 0 1 0 .01 0` from (x, y): a whole circle below its start.
  void ring(Path p, double x, double y, double r) =>
      p.addOval(Rect.fromCircle(center: Offset(x + .005, y + r), radius: r));
  final search = Path();
  ring(search, 11, 4, 7);
  search
    ..moveTo(16, 16)
    ..lineTo(20.5, 20.5);
  final person = Path();
  ring(person, 12, 12, 4);
  person
    ..moveTo(4.5, 20.5)
    ..cubicTo(5.7, 16.9, 8.5, 15, 12, 15)
    ..cubicTo(15.5, 15, 18.3, 16.9, 19.5, 20.5);
  final settings = Path();
  ring(settings, 12, 9, 3);
  const rays = [
    [12.0, 2.5, 12.0, 5.5],
    [12.0, 18.5, 12.0, 21.5],
    [2.5, 12.0, 5.5, 12.0],
    [18.5, 12.0, 21.5, 12.0],
    [5.3, 5.3, 7.4, 7.4],
    [16.6, 16.6, 18.7, 18.7],
    [5.3, 18.7, 7.4, 16.6],
    [16.6, 7.4, 18.7, 5.3],
  ];
  for (final r in rays) {
    settings
      ..moveTo(r[0], r[1])
      ..lineTo(r[2], r[3]);
  }
  return [home, search, person, settings];
}();

class _StormCloudWeatherPainter extends CustomPainter {
  _StormCloudWeatherPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final StormCloudWeatherState state;

  final _fill = Paint();
  final _bank = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30);
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _layer = Paint();
  static final _panel = Path();

  static const _white = Color(0xFFFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.frame;
    final w = size.width;
    final l = _StormLayout(size, state.insets);
    canvas.clipRect(Offset.zero & size);
    _paintSky(canvas, size, f);
    if (f.to == 0 && f.flash > 0) {
      _fill.color = rgb(0xdbe6ff, .08 * f.flash);
      canvas.drawRect(Offset.zero & size, _fill);
    }

    // Title.
    final title = textPainter(
      'Porto, Portugal',
      typeStyle(27, _white, family: _outfit),
    );
    title.paint(canvas, Offset((w - title.width) / 2, l.top + 14));
    final sub = textPainter(
      'Today 31 Oct, 2026 · ${_M.copy[f.to].sky}',
      typeStyle(14, rgb(0xFFFFFF, .75), family: _regular),
    );
    sub.paint(
      canvas,
      Offset((w - sub.width) / 2, l.top + 14 + title.height + 6),
    );

    // The clay scene.
    final shader = state.shader;
    if (shader != null) {
      setSceneUniforms(
        shader,
        Offset(w / 2, 350 * .47),
        math.min(128, w * .32),
        f.yaw,
        f.time,
        f.weather,
        f.to == 0 ? f.flash : 0,
      );
      _fill
        ..color = _white
        ..shader = shader;
      canvas
        ..save()
        ..translate(0, l.sy)
        ..drawRect(Rect.fromLTWH(0, 0, w, 350), _fill)
        ..restore();
      _fill.shader = null;
    }

    // Stats.
    final stats = [
      ('Wind', '${f.number((c) => c.wind)}km/h'),
      ('Temp', '${f.number((c) => c.temp)}°'),
      ('Humidity', '${f.number((c) => c.humidity)}%'),
    ];
    for (var i = 0; i < 3; i++) {
      final x = i == 0 ? 30 + 45.0 : (i == 1 ? w / 2 : w - 75);
      final label = textPainter(
        stats[i].$1,
        typeStyle(15, rgb(0xFFFFFF, .72), family: _regular),
      );
      final value = textPainter(
        stats[i].$2,
        typeStyle(25, _white, family: _semibold, tabular: true),
      );
      label.paint(canvas, Offset(x - label.width / 2, l.sy + 344));
      value.paint(
        canvas,
        Offset(x - value.width / 2, l.sy + 344 + label.height + 4),
      );
    }

    // The panel.
    _panel
      ..reset()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, l.panelY, w, math.max(0, size.height - l.panelY)),
          topLeft: const Radius.circular(34),
          topRight: const Radius.circular(34),
        ),
      );
    _fill.color = rgb(0x0a1621);
    canvas.drawPath(_panel, _fill);
    final today = textPainter(
      'Today',
      typeStyle(17, _white, family: _semibold),
    );
    final next = textPainter(
      'Next Week ⌄',
      typeStyle(14, rgb(0xFFFFFF, .5), family: _regular),
    );
    final head = math.max(today.height, next.height);
    today.paint(canvas, Offset(24, l.panelY + 20 + (head - today.height) / 2));
    next.paint(
      canvas,
      Offset(w - 24 - next.width, l.panelY + 20 + (head - next.height) / 2),
    );
    for (var i = 0; i < 3; i++) {
      _paintHour(canvas, l, i, f.to == i);
    }

    // The tab bar.
    final tabs = l.tabs;
    _fill.color = rgb(0x13263a);
    canvas.drawRRect(
      RRect.fromRectAndRadius(tabs, const Radius.circular(24)),
      _fill,
    );
    _stroke.strokeWidth = 1.9;
    for (var i = 0; i < 4; i++) {
      _stroke.color = rgb(0xFFFFFF, i == 0 ? 1 : .45);
      canvas
        ..save()
        ..translate(tabs.left + tabs.width / 4 * (i + .5) - 14, tabs.top + 16)
        ..scale(26 / 24)
        ..drawPath(_tabPaths[i], _stroke)
        ..restore();
    }
  }

  void _paintSky(Canvas canvas, Size size, StormCloudWeatherFrame f) {
    final k = f.weather;
    final sun = k.sun, rain = k.rain * (1 - k.bolt);
    Color color(List<double> a, List<double> b, List<double> c) {
      int ch(int i) =>
          (_M.mix(_M.mix(a[i], b[i], rain), c[i], sun) * 255).round();
      return Color.fromARGB(255, ch(0), ch(1), ch(2));
    }

    final top = color(const [.05, .1, .16], const [.14, .2, .27], const [
      .16,
      .3,
      .48,
    ]);
    final bot = color(const [.03, .06, .1], const [.06, .1, .15], const [
      .05,
      .11,
      .2,
    ]);
    final bounds = Offset.zero & size;
    _fill
      ..color = _white
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 700), [
        top,
        bot,
      ]);
    canvas.drawRect(bounds, _fill);
    if (sun > .01) {
      _fill
        ..color = Color.fromRGBO(255, 255, 255, sun)
        ..shader = ui.Gradient.radial(
          Offset(size.width * .75, 150),
          size.width * .8,
          [rgb(0xffaa50, .42), rgb(0xff8c3c, 0)],
        );
      canvas.drawRect(bounds, _fill);
    }
    _fill.shader = null;
    final density = _M.mix(1, .35, sun);
    for (var i = 0; i < 5; i++) {
      final p = i * .27 + f.phase / 9 * (.6 + i * .1);
      final x = (p - p.floorToDouble()) * (size.width + 300) - 150;
      _bank.color = rgb(i.isOdd ? 0x8fa6c4 : 0x5f7591, .13 * density);
      canvas.drawOval(
        Rect.fromLTWH(x - 130, 120 + i * 70 - 30, 260, 60),
        _bank,
      );
    }
  }

  void _paintHour(Canvas canvas, _StormLayout l, int i, bool selected) {
    final cp = _M.copy[i];
    final pressed = state._pressed == i;
    final cw = l.cardWidth;
    final r = Rect.fromLTWH(
      24 + i * (cw + 10),
      l.rowY + (selected && !pressed ? -6 : 0),
      cw,
      104,
    );
    canvas
      ..save()
      ..translate(r.left, r.top);
    if (pressed) {
      canvas
        ..translate(cw / 2, 52)
        ..scale(.97)
        ..translate(-cw / 2, -52);
    }
    final layered = !selected;
    if (layered) {
      _layer.color = const Color.fromRGBO(255, 255, 255, .82);
      canvas.saveLayer(Rect.fromLTWH(-2, -2, cw + 4, 108), _layer);
    }
    final card = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, cw, 104),
      const Radius.circular(18),
    );
    _fill.color = rgb(selected ? 0xf5a21f : 0xe8861a);
    canvas.drawRRect(card, _fill);
    final pad = selected ? 14.0 : 12.0;
    final label = textPainter(
      cp.label,
      typeStyle(15, _white, family: _regular),
    );
    final temp = textPainter(
      '${cp.temp}°',
      typeStyle(24, _white, family: _semibold),
    );
    final tempTop = 104 - pad - temp.height;
    temp.paint(canvas, Offset(pad, tempTop));
    label.paint(canvas, Offset(pad, tempTop - label.height));
    final images = StormCloudWeatherResources.hours;
    if (images.length == 3) {
      final img = images[i];
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(cw - 62 - (selected ? 2 : 0), selected ? 8 : 6, 56, 56),
        _image,
      );
    }
    if (selected) {
      _stroke
        ..strokeWidth = 2
        ..color = rgb(0xFFFFFF, .75);
      canvas.drawRRect(card.deflate(1), _stroke);
    }
    if (layered) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StormCloudWeatherPainter oldDelegate) => false;
}
