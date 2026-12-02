import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

/// A weather screen whose whole background is a living mesh gradient (one fragment shader, with rain
/// on the glass). The hour the hourly row is scrolled to drives the sky, the temperature, the
/// condition and the tiles, so scrubbing the row morphs the mesh through the day. The 16 s film only
/// moves the row. Drag the row (it snaps per hour with a selection tick) or tap an hour to take over;
/// 2 s after the last touch it scrolls back to Now in 1.1 s and the film starts again, while the drift
/// never resets. Under Reduce Motion the sky holds still and the film does not run; the row still
/// scrubs it.
class MeshGradientWeather extends StatefulWidget {
  const MeshGradientWeather({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the film (and the drift) at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = MgwMotion.loop;

  @override
  State<MeshGradientWeather> createState() => MeshGradientWeatherState();
}

/// The sky program.
abstract final class MeshGradientWeatherResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/details/mesh_gradient_weather/mesh_gradient_weather.frag',
    );
  }
}

enum _Mode { auto, manual, ret }

const _item = 62.0;
const _returnS = 1.1;
const _ink = Color(0xFF10142C);
const _textShadow = [
  Shadow(color: Color(0x3810142C), offset: Offset(0, 1), blurRadius: 7),
];
const _days = [
  ('Today', 'cloud.sun.rain', 11.0, 20.0),
  ('Fri', 'sun', 12.0, 22.0),
  ('Sat', 'sun', 13.0, 23.0),
  ('Sun', 'cloud', 12.0, 19.0),
  ('Mon', 'cloud.rain', 10.0, 17.0),
];
const _weekLo = 10.0, _weekHi = 23.0;
const _dayCol = 52.0, _numCol = 34.0;

TextStyle _style(
  double size,
  Color color, {
  FontWeight? weight,
  bool tabular = false,
  bool shadow = false,
}) {
  final s = typeStyle(size, color, weight: weight, tabular: tabular);
  return shadow ? s.copyWith(shadows: _textShadow) : s;
}

TextPainter _text(
  String text,
  double size,
  Color color, {
  FontWeight? weight,
  bool tabular = false,
  bool shadow = false,
}) => textPainter(
  text,
  _style(size, color, weight: weight, tabular: tabular, shadow: shadow),
);

/// Where everything sits for one screen size and safe area (the SwiftUI stack worked out once).
class MgwLayout {
  MgwLayout(this.width, this.height, this.top, this.bottom) {
    compact = height < 740;
    final contentW = math.min(width, 480.0);
    cardW = contentW - 32;
    left = (width - contentW) / 2 + 16;
    tempSize = compact ? 84 : 100;
    var y = top + (compact ? 12 : 24);
    locationY = y;
    y += _text(
      'My Location',
      13,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w600,
    ).height;
    portoY = y + 2;
    y =
        portoY +
        _text(
          'Porto',
          compact ? 28 : 34,
          const Color(0xFFFFFFFF),
          weight: FontWeight.w700,
        ).height;
    tempY = y;
    y += tempSize * 1.08;
    condY = y;
    y += compact ? 24 : 26;
    hiLoY = y + 2;
    y =
        hiLoY +
        _text(
          'H:20°  L:11°',
          17,
          const Color(0xFFFFFFFF),
          weight: FontWeight.w500,
          tabular: true,
        ).height;
    hourCard = Rect.fromLTWH(left, y + (compact ? 18 : 22), cardW, 41 + 108);
    row = Rect.fromLTWH(left, hourCard.top + 41, cardW, 108);
    pad = (cardW - _item) / 2;
    final tileW = (cardW - 12) / 2;
    noteW = tileW - 28;
    var tileH = 112.0;
    for (final note in const [
      'Bring a jacket after lunch.',
      'From the northwest.',
    ]) {
      final value = _text(
        '00 km/h',
        28,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
        tabular: true,
      ).height;
      final head = _text(
        'Wind',
        13,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
      ).height;
      tileH = math.max(
        tileH,
        14 + head + 8 + value + 4 + noteText(note).height + 14,
      );
    }
    rainTile = Rect.fromLTWH(left, hourCard.bottom + 12, tileW, tileH);
    windTile = Rect.fromLTWH(
      left + tileW + 12,
      hourCard.bottom + 12,
      tileW,
      tileH,
    );
    forecast = Rect.fromLTWH(
      left,
      rainTile.bottom + 12,
      cardW,
      41 + 33 * 5 + 4,
    );
    contentHeight = forecast.bottom + bottom + 16;
    track = cardW - 32 - _dayCol - 30 - _numCol * 2 - 8 * 4;
    final trackX = left + 16 + _dayCol + 8 + 30 + 8 + _numCol + 8;
    range = ui.Gradient.linear(
      Offset(trackX, 0),
      Offset(trackX + track, 0),
      _rangeColors,
      const [0, 1 / 3, 2 / 3, 1],
    );
    _canary = _canaryText();
  }

  static TextPainter _canaryText() =>
      _text('Porto', 34, const Color(0xFFFFFFFF), weight: FontWeight.w700);
  late final TextPainter _canary;

  /// True once the fonts changed after this layout measured its text.
  bool get stale => !identical(_canary, _canaryText());

  /// The forecast's range gradient, across the whole track.
  late final ui.Shader range;

  final double width, height, top, bottom;
  static const _rangeColors = [
    Color(0xFF8FD3E8),
    Color(0xFFB5E2B0),
    Color(0xFFF3D67F),
    Color(0xFFF2A862),
  ];
  late final bool compact;
  late final double cardW,
      left,
      tempSize,
      locationY,
      portoY,
      tempY,
      condY,
      hiLoY,
      pad,
      noteW,
      track,
      contentHeight;
  late final Rect hourCard, row, rainTile, windTile, forecast;

  TextPainter noteText(String note) => textPainter(
    note,
    _style(13, const Color(0xBFFFFFFF), weight: FontWeight.w500),
    width:
        _text(
              note,
              13,
              const Color(0xBFFFFFFF),
              weight: FontWeight.w500,
            ).width <=
            noteW
        ? null
        : noteW,
  );

  /// The left edge of hour [i] in the row when the row shows hour [h].
  double hourX(int i, double h) => row.left + pad - h * _item + i * _item;

  bool same(double w, double h, double t, double b) =>
      w == width && h == height && t == top && b == bottom;
}

class MeshGradientWeatherState extends State<MeshGradientWeather>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final _scroll = ScrollController();
  MgwLayout? _layout;
  _Mode mode = _Mode.auto;
  double _loopStart = 0, _retFrom = 0, _retAt = 0;
  double _from = 0, _to = 0, _animAt = -100, _animDuration = 0;
  bool _settle = false;
  double? _dragFrom;
  double _dragDx = 0;
  double _idleAt = -100;
  bool _idlePending = false;
  int _lastTick = -1;
  double _dpr = 3;

  /// The hour the row shows, its rain gate and the drift clock, as drawn now.
  double hour = 0, gate = 1, amb = 0;

  final offsets = List<double>.filled(32, 0);
  final lab = List<double>.filled(48, 0);
  ui.FragmentShader? _sky, _glass;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _repaint.value++);
    if (!MeshGradientWeatherResources.ready) {
      MeshGradientWeatherResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    mode = _film ? _Mode.auto : _Mode.manual;
    _pose();
  }

  @override
  void dispose() {
    _sky?.dispose();
    _glass?.dispose();
    _scroll.dispose();
    _repaint.dispose();
    super.dispose();
  }

  bool get _film => widget.autoPlay && !reducedMotion;

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (!reducedMotion) return true;
    return _dragFrom != null ||
        now < _idleAt + .05 ||
        now - _animAt < _animDuration;
  }

  @override
  void onReducedMotion(bool reduced) {
    mode = _film ? _Mode.auto : _Mode.manual;
    if (mode == _Mode.manual) _setFixed(hour);
    _loopStart = now;
    _pose();
  }

  @override
  void didUpdateWidget(MeshGradientWeather old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) {
      mode = _film ? _Mode.auto : _Mode.manual;
      if (mode == _Mode.manual) _setFixed(hour);
      _loopStart = now;
    }
    _pose();
    wake();
  }

  void _setFixed(double h) {
    _from = h;
    _to = h;
    _animAt = -100;
    _animDuration = 0;
  }

  @override
  void onTick(double now, double dt) {
    if (_idlePending && now >= _idleAt) {
      _idlePending = false;
      if (_film && mode == _Mode.manual && _dragFrom == null) {
        _retFrom = _state(now).$1;
        _retAt = now;
        mode = _Mode.ret;
      }
    }
    if (mode == _Mode.ret && now - _retAt >= _returnS) {
      _loopStart = _retAt + _returnS;
      mode = _Mode.auto;
    }
    _pose();
    if (mode == _Mode.manual) {
      final tick = hour.round();
      if (_lastTick >= 0 && tick != _lastTick) HapticFeedback.selectionClick();
      _lastTick = tick;
    } else {
      _lastTick = -1;
    }
  }

  (double, double) _state(double now) {
    if (mode == _Mode.ret) {
      final p = math.min(1.0, (now - _retAt) / _returnS);
      if (p < 1) return (_retFrom * (1 - MgwMotion.easeInOut(p)), 0);
    }
    if (mode == _Mode.auto || mode == _Mode.ret) {
      final start = mode == _Mode.ret ? _retAt + _returnS : _loopStart;
      final t = (now - start) % MgwMotion.loop;
      return (MgwMotion.filmHour(t), MgwMotion.filmRainGate(t));
    }
    if (_dragFrom != null)
      return ((_dragFrom! - _dragDx / _item).clamp(0.0, MgwMotion.lastHour), 1);
    final x = _animDuration <= 0
        ? 1.0
        : MgwMotion.clamp01((now - _animAt) / _animDuration);
    final f = _settle
        ? 1 - math.pow(1 - x, 3).toDouble()
        : MgwMotion.easeInOut(x);
    return (_from + (_to - _from) * f, 1);
  }

  void _pose() {
    final p = widget.previewTime;
    if (p != null) {
      final t = p % MgwMotion.loop;
      hour = MgwMotion.filmHour(t);
      gate = MgwMotion.filmRainGate(t);
      amb = reducedMotion ? 0 : t;
    } else {
      final st = _state(now);
      hour = st.$1;
      gate = st.$2;
      amb = reducedMotion ? 0 : now % MgwMotion.loop;
    }
    final rain = MgwMotion.rain(hour) * gate;
    MgwMotion.offsets(hour, amb, rain, offsets);
    MgwMotion.sky(hour, lab);
    _repaint.value++;
  }

  /// Stops the film (or a running return) where it is.
  void _pause() {
    if (mode != _Mode.manual) {
      _setFixed(_state(now).$1);
      mode = _Mode.manual;
      _lastTick = hour.round();
    }
  }

  void _touched([double settling = 0]) {
    _idleAt = now + 2 + settling;
    _idlePending = true;
    wake();
  }

  /// Scrolls the row to hour [i], as a tap on it does.
  void tapHour(int i) {
    if (widget.previewTime != null) return;
    final cur = _state(now).$1;
    _pause();
    final d = .3 + .03 * math.min((i - cur).abs(), 6);
    _from = cur;
    _to = i.toDouble();
    _animAt = now;
    _animDuration = d;
    _settle = false;
    _touched(d);
    _pose();
  }

  void _dragStart(DragStartDetails d) {
    if (widget.previewTime != null) return;
    final cur = _state(now).$1;
    _pause();
    _dragFrom = cur;
    _dragDx = 0;
    _touched();
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (_dragFrom == null) return;
    _dragDx += d.delta.dx;
    _touched();
    _pose();
  }

  void _dragEnd(DragEndDetails d) {
    final from = _dragFrom;
    if (from == null) return;
    final cur = (from - _dragDx / _item).clamp(0.0, MgwMotion.lastHour);
    _dragFrom = null;
    final projected = cur - (d.primaryVelocity ?? 0) / _item * .1;
    final target = projected.roundToDouble().clamp(0.0, MgwMotion.lastHour);
    final duration = .25 + .06 * math.min((target - cur).abs(), 4);
    _from = cur;
    _to = target;
    _animAt = now;
    _animDuration = duration;
    _settle = true;
    _touched(duration);
    _pose();
  }

  void _dragCancel() => _dragEnd(DragEndDetails(primaryVelocity: 0));

  void _tapRow(TapUpDetails d) {
    final l = _layout;
    if (l == null) return;
    final x = d.localPosition.dx + l.row.left;
    final i = ((x - l.hourX(0, hour)) / _item).floor();
    if (i >= 0 && i < MgwMotion.hours.length) tapHour(i);
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    _dpr = View.maybeOf(context)?.devicePixelRatio ?? 3;
    return ColoredBox(
      color: rgb(0x7C86C8),
      child: LayoutBuilder(
        builder: (context, box) {
          var l = _layout;
          if (l == null ||
              l.stale ||
              !l.same(box.maxWidth, box.maxHeight, pad.top, pad.bottom)) {
            l = _layout = MgwLayout(
              box.maxWidth,
              box.maxHeight,
              pad.top,
              pad.bottom,
            );
          }
          final layout = l;
          return Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _Painter(this))),
              Positioned.fill(
                child: SingleChildScrollView(
                  controller: _scroll,
                  physics: const BouncingScrollPhysics(),
                  child: SizedBox(
                    height: math.max(layout.contentHeight, layout.height),
                    child: Stack(
                      children: [
                        Positioned(
                          left: layout.left + 8,
                          top: layout.locationY,
                          width: 240,
                          height: layout.condY + 26 - layout.locationY,
                          child: Semantics(
                            label:
                                'My Location, Porto, ${MgwMotion.sample(MgwMotion.temps, hour).round()} degrees, '
                                '${_condition()}, high 20, low 11',
                          ),
                        ),
                        Positioned.fromRect(
                          rect: layout.row,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            dragStartBehavior: DragStartBehavior.down,
                            onHorizontalDragStart: _dragStart,
                            onHorizontalDragUpdate: _dragUpdate,
                            onHorizontalDragEnd: _dragEnd,
                            onHorizontalDragCancel: _dragCancel,
                            onTapUp: _tapRow,
                            child: Semantics(
                              label:
                                  'Hourly forecast, ${MgwMotion.hours[hour.round()].label}',
                              value:
                                  '${MgwMotion.hours[hour.round()].temp.round()} degrees',
                              increasedValue: _at > 0 || _at < _lastIndex
                                  ? _label(_at + 1)
                                  : null,
                              decreasedValue: _at > 0 || _at < _lastIndex
                                  ? _label(_at - 1)
                                  : null,
                              onIncrease: _at < _lastIndex
                                  ? () => tapHour(_at + 1)
                                  : null,
                              onDecrease: _at > 0
                                  ? () => tapHour(_at - 1)
                                  : null,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        Positioned.fromRect(
                          rect: layout.rainTile,
                          child: Semantics(
                            label:
                                'Chance of rain, ${MgwMotion.sample(MgwMotion.rainPct, hour).round()}%, Bring a jacket after lunch.',
                          ),
                        ),
                        Positioned.fromRect(
                          rect: layout.windTile,
                          child: Semantics(
                            label:
                                'Wind, ${MgwMotion.sample(MgwMotion.wind, hour).round()} km/h, From the northwest.',
                          ),
                        ),
                        Positioned.fromRect(
                          rect: layout.forecast,
                          child: Semantics(
                            label: [
                              '5-Day Forecast',
                              for (final d in _days)
                                '${d.$1}, low ${d.$3.round()}, high ${d.$4.round()}',
                            ].join('. '),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  int get _at => hour.round();
  static const _lastIndex = 17;
  String _label(int i) => MgwMotion.hours[i.clamp(0, _lastIndex)].label;

  String _condition() {
    var best = 0;
    for (var i = 1; i < MgwMotion.conditions.length; i++) {
      if (MgwMotion.condWeight(i, hour) > MgwMotion.condWeight(best, hour))
        best = i;
    }
    return MgwMotion.conditions[best];
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s) : super(repaint: s._repaint);
  final MeshGradientWeatherState s;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _multiply = Paint()
    ..color = const Color(0xFF6E6C7A)
    ..blendMode = BlendMode.multiply;
  static final _shaderPaint = Paint();

  void _uniforms(ui.FragmentShader sh, MgwLayout l, double rain) {
    var i = 0;
    sh
      ..setFloat(i++, l.width)
      ..setFloat(i++, l.height)
      ..setFloat(i++, rain)
      ..setFloat(i++, s.amb / MgwMotion.loop)
      ..setFloat(i++, s._dpr)
      ..setFloat(i++, 0)
      ..setFloat(i++, 0)
      ..setFloat(i++, 0);
    for (final v in s.offsets) {
      sh.setFloat(i++, v);
    }
    for (final v in s.lab) {
      sh.setFloat(i++, v);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    var l = s._layout;
    final program = MeshGradientWeatherResources.program;
    if (l == null) return;
    if (l.stale) l = s._layout = MgwLayout(l.width, l.height, l.top, l.bottom);
    final screen = Offset.zero & size;
    final rain = MgwMotion.rain(s.hour) * s.gate;
    if (program != null) {
      final sky = s._sky ??= program.fragmentShader();
      final glass = s._glass ??= program.fragmentShader();
      _uniforms(sky, l, rain);
      _uniforms(glass, l, 0);
      canvas.drawRect(screen, _shaderPaint..shader = sky);
      _shaderPaint.shader = glass;
    } else {
      canvas.drawRect(screen, _fill..color = rgb(0x7C86C8));
    }
    final scroll = s._scroll.hasClients ? s._scroll.offset : 0.0;
    canvas
      ..save()
      ..clipRect(screen)
      ..translate(0, -scroll);
    _header(canvas, l);
    _hourCard(canvas, l, program != null, scroll);
    _tiles(canvas, l, program != null, scroll);
    _forecast(canvas, l, program != null, scroll);
    canvas.restore();
  }

  /// Liquid Glass, dark and faintly tinted: the clean sky (no rain) under the card, dimmed, with a
  /// hairline rim. The glass shader is drawn in screen space, so the scroll offset is undone.
  void _glassCard(
    Canvas canvas,
    Rect r,
    double radius,
    bool shader,
    double scroll,
  ) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
    canvas
      ..save()
      ..clipRRect(rr);
    if (shader) {
      canvas
        ..save()
        ..translate(0, scroll)
        ..drawRect(r.shift(Offset(0, -scroll)), _shaderPaint)
        ..restore();
    }
    canvas
      ..drawRect(r, _multiply)
      ..restore();
    canvas.drawRRect(
      rr.deflate(.25),
      _stroke
        ..color = const Color(0x47FFFFFF)
        ..strokeWidth = 1 / s._dpr,
    );
  }

  void _header(Canvas canvas, MgwLayout l) {
    final x = l.left + 8;
    final loc = _text(
      'My Location',
      13,
      const Color(0xE0FFFFFF),
      weight: FontWeight.w600,
      shadow: true,
    );
    MgwIcons.paint(
      canvas,
      'location',
      Offset(x + 6.5, l.locationY + loc.height / 2),
      13,
      mono: const Color(0xE6FFFFFF),
    );
    loc.paint(canvas, Offset(x + 13 + 5, l.locationY));
    _text(
      'Porto',
      l.compact ? 28 : 34,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w700,
      shadow: true,
    ).paint(canvas, Offset(x, l.portoY));
    final temp = _text(
      '${MgwMotion.sample(MgwMotion.temps, s.hour).round()}°',
      l.tempSize,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w200,
      tabular: true,
      shadow: true,
    );
    temp.paint(
      canvas,
      Offset(
        x - l.tempSize * .05,
        l.tempY + (l.tempSize * 1.08 - temp.height) / 2,
      ),
    );
    for (var i = 0; i < MgwMotion.conditions.length; i++) {
      final w = MgwMotion.condWeight(i, s.hour);
      if (w <= 0) continue;
      final p = _text(
        MgwMotion.conditions[i],
        21,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
        shadow: true,
      );
      final at = Offset(x, l.condY + (1 - w) * 6);
      paintGroup(
        canvas,
        (at & p.size).inflate(12),
        w,
        () => p.paint(canvas, at),
      );
    }
    _text(
      'H:20°  L:11°',
      17,
      const Color(0xE0FFFFFF),
      weight: FontWeight.w500,
      tabular: true,
      shadow: true,
    ).paint(canvas, Offset(x, l.hiLoY));
  }

  void _cardHead(Canvas canvas, Rect card, String icon, String text) {
    final p = _text(text, 14, const Color(0xDBFFFFFF), weight: FontWeight.w500);
    final cy = card.top + 13 + 8.5;
    MgwIcons.paint(
      canvas,
      icon,
      Offset(card.left + 16 + 9, cy),
      17,
      mono: const Color(0xBFFFFFFF),
    );
    p.paint(canvas, Offset(card.left + 16 + 18 + 7, cy - p.height / 2));
    canvas.drawRect(
      Rect.fromLTWH(
        card.left + 16,
        card.top + 41 - 1 / s._dpr,
        card.width - 32,
        1 / s._dpr,
      ),
      _fill..color = const Color(0x4DFFFFFF),
    );
  }

  void _hourCard(Canvas canvas, MgwLayout l, bool shader, double scroll) {
    final card = l.hourCard;
    _glassCard(canvas, card, 26, shader, scroll);
    _cardHead(canvas, card, 'cloud.rain', 'Rain from 2 PM, clearing by 6 PM.');
    final row = l.row;
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndCorners(
          row,
          bottomLeft: const Radius.circular(26),
          bottomRight: const Radius.circular(26),
        ),
      );
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(row.left + l.pad + 3, row.top + 8, _item - 6, 92),
      const Radius.circular(28),
    );
    canvas.drawRRect(pill, _fill..color = const Color(0x29FFFFFF));
    canvas.drawRRect(
      pill.deflate(.5 / s._dpr),
      _stroke
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = 1 / s._dpr,
    );
    final label0 = _text(
      'Now',
      13,
      const Color(0xE6FFFFFF),
      weight: FontWeight.w600,
    );
    final temp0 = _text(
      '13°',
      18,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w600,
      tabular: true,
    );
    final stack = label0.height + 44 + temp0.height;
    final top = row.top + (108 - stack) / 2;
    final first = math.max(0, ((-l.pad + s.hour * _item) / _item).floor() - 1);
    final last = math.min(
      MgwMotion.hours.length - 1,
      first + (row.width / _item).ceil() + 2,
    );
    for (var i = first; i <= last; i++) {
      final hr = MgwMotion.hours[i];
      final cx = l.hourX(i, s.hour) + _item / 2;
      if (cx < row.left - _item || cx > row.right + _item) continue;
      final lp = _text(
        hr.label,
        13,
        const Color(0xE6FFFFFF),
        weight: FontWeight.w600,
      );
      lp.paint(canvas, Offset(cx - lp.width / 2, top));
      MgwIcons.paint(canvas, hr.symbol, Offset(cx, top + lp.height + 22), 26);
      final tp = _text(
        '${hr.temp.round()}°',
        18,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
        tabular: true,
      );
      tp.paint(canvas, Offset(cx - tp.width / 2, top + lp.height + 44));
    }
    canvas.restore();
  }

  void _tiles(Canvas canvas, MgwLayout l, bool shader, double scroll) {
    for (final (r, icon, title, value, note) in [
      (
        l.rainTile,
        'umbrella',
        'Chance of rain',
        '${MgwMotion.sample(MgwMotion.rainPct, s.hour).round()}%',
        'Bring a jacket after lunch.',
      ),
      (
        l.windTile,
        'wind',
        'Wind',
        '${MgwMotion.sample(MgwMotion.wind, s.hour).round()} km/h',
        'From the northwest.',
      ),
    ]) {
      _glassCard(canvas, r, 22, shader, scroll);
      final head = _text(
        title,
        13,
        const Color(0xBFFFFFFF),
        weight: FontWeight.w600,
      );
      MgwIcons.paint(
        canvas,
        icon,
        Offset(r.left + 14 + 8, r.top + 14 + head.height / 2),
        15,
        mono: const Color(0xB8FFFFFF),
      );
      head.paint(canvas, Offset(r.left + 14 + 16 + 6, r.top + 14));
      final v = _text(
        value,
        28,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
        tabular: true,
      );
      final vy = r.top + 14 + head.height + 8;
      v.paint(canvas, Offset(r.left + 14, vy));
      l.noteText(note).paint(canvas, Offset(r.left + 14, vy + v.height + 4));
    }
  }

  void _forecast(Canvas canvas, MgwLayout l, bool shader, double scroll) {
    final card = l.forecast;
    _glassCard(canvas, card, 22, shader, scroll);
    _cardHead(canvas, card, 'calendar', '5-Day Forecast');
    double tx(double v) => (v - _weekLo) / (_weekHi - _weekLo) * l.track;
    for (var i = 0; i < _days.length; i++) {
      final (day, icon, lo, hi) = _days[i];
      final top = card.top + 41 + i * 33;
      final cy = top + 16.5;
      if (i > 0) {
        canvas.drawRect(
          Rect.fromLTWH(card.left + 16, top, card.width - 32, 1 / s._dpr),
          _fill..color = const Color(0x2EFFFFFF),
        );
      }
      var x = card.left + 16;
      final d = _text(
        day,
        16,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
      );
      d.paint(canvas, Offset(x, cy - d.height / 2));
      x += _dayCol + 8;
      MgwIcons.paint(canvas, icon, Offset(x + 15, cy), 24);
      x += 30 + 8;
      final lp = _text(
        '${lo.round()}°',
        16,
        const Color(0x99FFFFFF),
        weight: FontWeight.w600,
        tabular: true,
      );
      lp.paint(canvas, Offset(x + _numCol - lp.width, cy - lp.height / 2));
      x += _numCol + 8;
      final track = Rect.fromLTWH(x, cy - 2.5, l.track, 5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(track, const Radius.circular(2.5)),
        _fill..color = rgb(0x10142C, .22),
      );
      final bar = Rect.fromLTRB(x + tx(lo), cy - 2.5, x + tx(hi), cy + 2.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, const Radius.circular(2.5)),
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = l.range,
      );
      _fill.shader = null;
      if (i == 0) {
        final c = Offset(x + tx(MgwMotion.sample(MgwMotion.temps, s.hour)), cy);
        canvas.drawCircle(c, 5, _fill..color = const Color(0xFFFFFFFF));
        canvas.drawCircle(
          c,
          4,
          _stroke
            ..color = _ink.withValues(alpha: .35)
            ..strokeWidth = 2,
        );
      }
      x += l.track + 8;
      final hp = _text(
        '${hi.round()}°',
        16,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w600,
        tabular: true,
      );
      hp.paint(canvas, Offset(x, cy - hp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
