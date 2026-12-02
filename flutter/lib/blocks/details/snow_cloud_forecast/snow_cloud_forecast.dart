import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

/// The cloud artwork, loaded once.
abstract final class ScfCloud {
  static ui.Image? image;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    final data = await rootBundle.load(
      'lib/blocks/details/snow_cloud_forecast/assets/cloud.webp',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    image = (await codec.getNextFrame()).image;
    codec.dispose();
  }();
}

class _Flake {
  _Flake(int i) {
    double hash(double n) {
      final x = math.sin((i + 1) * 91.345 + n * 47.853) * 43758.5453;
      return x - x.floorToDouble();
    }

    size = 3.5 + 5 * hash(3);
    phase = hash(1);
    dx = (hash(2) - .5) * 260;
    sway = 5 + 10 * hash(4);
    threshold = .05 + .9 * hash(5);
    spin = (hash(6) - .5) * 4;
    for (var k = 0; k < 6; k++) {
      final a = k * math.pi / 3, ca = math.cos(a), sa = math.sin(a);
      path
        ..moveTo(0, 0)
        ..lineTo(ca * size, sa * size);
      final bx = ca * size * .6, by = sa * size * .6, b = size * .32;
      for (final d in const [-.7, .7]) {
        path
          ..moveTo(bx, by)
          ..lineTo(bx + math.cos(a + d) * b, by + math.sin(a + d) * b);
      }
    }
  }

  late final double phase, dx, size, sway, threshold, spin;
  final path = Path();
}

class _Interaction {
  _Interaction(this.start, this.origin, this.breath);
  final double start, origin, breath;
  final times = <double>[], xs = <double>[];
  double? released;
}

/// Where the cloud is and how hard it snows at one moment.
class ScfField {
  double origin = 0, x = 0, intensity = 0, breath = 0, tau = 0, bob = 0;
}

/// A night-blue sky with a cloud that breathes and snows over a big hairline reading and an
/// hourly forecast. Drag anywhere to carry the cloud and let it snow where you hold it.
class SnowCloudForecast extends StatefulWidget {
  const SnowCloudForecast({
    super.key,
    this.city = 'Northfield',
    this.other = 'Halden',
    this.temperature = '−8°',
    this.range = '↑ 2°   ↓ −11°',
    this.summary = 'Snow is on its way',
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = 8.0;

  final String city, other, temperature, range, summary;

  /// Breathes and snows on an eight second loop.
  final bool autoPlay;

  /// Freezes the loop at this many seconds (`% loop`).
  final double? previewTime;

  @override
  State<SnowCloudForecast> createState() => SnowCloudForecastState();
}

class SnowCloudForecastState extends State<SnowCloudForecast>
    with SingleTickerProviderStateMixin, EngineClock {
  static const cloudSize = 320.0,
      fall = 2.0,
      drop = 380.0,
      historyRate = 30.0,
      hold = 2.0,
      returnDuration = .8;
  static final flakes = List.generate(72, _Flake.new);

  final _repaint = ValueNotifier(0);
  final interactions = <_Interaction>[];
  final _scratch = ScfField();
  final shown = ScfField();
  int? _pointer;
  double _centre = 0;

  static double _clamp(double x) => math.min(1, math.max(0, x));
  static double _segment(double t, double a, double b) =>
      _clamp((t - a) / (b - a));
  static double _smooth(double x) {
    final u = _clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double _cubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double intensityAt(double t) =>
      _smooth(_segment(t, 1.2, 2)) * (1 - _smooth(_segment(t, 4, 4.8)));
  static double breathAt(double t) {
    final x = _segment(t, .8, 1.4);
    if (x <= 0 || x >= 1)
      return .02 *
          _smooth(_segment(t, 1.4, 1.6)) *
          (1 - _smooth(_segment(t, 4.8, 6)));
    return .04 * math.sin(x * math.pi) + .02 * _smooth(x);
  }

  bool get _previewing => widget.previewTime != null;

  /// The block's time: a frozen frame reads a loop later, so the snow of the loop before is there.
  double get time => _previewing
      ? SnowCloudForecast.loop + widget.previewTime! % SnowCloudForecast.loop
      : now;

  @override
  bool get moving {
    if (_previewing || reducedMotion) return false;
    if (widget.autoPlay) return true;
    if (interactions.isEmpty) return false;
    final released = interactions.last.released;
    return released == null || now < released + hold + returnDuration + fall;
  }

  @override
  void initState() {
    super.initState();
    if (ScfCloud.image == null) {
      ScfCloud.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void onTick(double now, double dt) => _repaint.value++;

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) _finish();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SnowCloudForecast oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  /// Writes the field at [at] into [out]. Past moments read the touches as they were then.
  ScfField field(double at, ScfField out) {
    out
      ..origin = 0
      ..x = _centre
      ..intensity = 0
      ..breath = 0
      ..tau = 0
      ..bob = 0;
    if (reducedMotion && !_previewing) return out;
    var manual = false;
    _Interaction? interaction;
    for (var i = interactions.length - 1; i >= 0; i--) {
      if (interactions[i].start <= at) {
        interaction = interactions[i];
        break;
      }
    }
    if (interaction != null && !_previewing) {
      out.origin = interaction.origin;
      final released = interaction.released;
      if (released != null && at >= released + hold + returnDuration) {
        out.origin = released + hold + returnDuration;
      } else {
        manual = true;
        out.breath = interaction.breath;
        var x = _centre;
        for (var i = interaction.times.length - 1; i >= 0; i--) {
          if (interaction.times[i] <= at) {
            x = interaction.xs[i];
            break;
          }
        }
        if (released != null && at >= released) {
          final since = at - released;
          final k = _cubic(_clamp((since - hold) / returnDuration));
          x += (_centre - x) * k;
          out.intensity = 1 - _smooth(since / .6);
        } else {
          out.intensity = 1;
        }
        out.x = x;
      }
    }
    final tau = math.max(0.0, at - out.origin) % SnowCloudForecast.loop;
    if (!manual && widget.autoPlay) {
      out
        ..intensity = intensityAt(tau)
        ..breath = breathAt(tau);
    }
    out
      ..tau = tau
      ..bob = math.sin(tau / SnowCloudForecast.loop * math.pi * 2) * 4;
    return out;
  }

  /// The last [flake]'s place, alpha and turn.
  double flakeX = 0, flakeY = 0, flakeAlpha = 0, flakeRotation = 0;

  /// Places flake [i] at [at]; false when it is not shown.
  bool flake(int i, double at, double tau, double top) {
    flakeAlpha = 0;
    final f = flakes[i];
    final q = tau / fall + f.phase;
    final p = q - q.floorToDouble();
    final born = at - p * fall;
    if (born < 0) return false;
    final sample = (born * historyRate).floorToDouble() / historyRate;
    final e = field(sample, _scratch);
    if (e.intensity < f.threshold) return false;
    flakeAlpha =
        _smooth(p / .1) *
        (1 - _smooth((p - .75) / .25)) *
        _clamp((e.intensity - f.threshold) * 6);
    flakeX =
        e.x +
        f.dx * (.55 + .45 * p) +
        math.sin(p * math.pi * 2.6 + f.phase * 6.28) * f.sway;
    flakeY = top + p * drop;
    flakeRotation = p * f.spin;
    return flakeAlpha > .01;
  }

  void _touch(Offset p) {
    if (reducedMotion || _previewing) return;
    final at = now;
    final x = math.min(_centre + 110, math.max(_centre - 110, p.dx));
    if (interactions.isEmpty || interactions.last.released != null) {
      final current = field(at, ScfField());
      interactions.add(
        _Interaction(at, current.origin, current.breath)
          ..times.add(at)
          ..xs.add(x),
      );
      // Only the last few touches can still have snow in the air.
      if (interactions.length > 4) interactions.removeAt(0);
      HapticFeedback.lightImpact();
    } else {
      final last = interactions.last
        ..times.add(at)
        ..xs.add(x);
      while (last.times.length > 2 && last.times[1] < at - 3) {
        last.times.removeAt(0);
        last.xs.removeAt(0);
      }
    }
    _repaint.value++;
    wake();
  }

  void _finish() {
    if (interactions.isEmpty || interactions.last.released != null) return;
    interactions.last.released = now;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _centre = size.width / 2;
        return Semantics(
          container: true,
          label: '${widget.city}, ${widget.temperature}, ${widget.summary}',
          hint: 'Drag to carry the snow cloud',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              if (_pointer != null) return;
              _pointer = e.pointer;
              _touch(e.localPosition);
            },
            onPointerMove: (e) {
              if (e.pointer == _pointer) _touch(e.localPosition);
            },
            onPointerUp: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              _finish();
            },
            onPointerCancel: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              _finish();
            },
            child: CustomPaint(
              size: size,
              painter: _Painter(this, padding),
              isComplex: true,
            ),
          ),
        );
      },
    );
  }
}

// MARK: drawing

final _skyTop = rgb(0x060914), _skyBottom = rgb(0x1B2547), _dim = rgb(0x8D8F98);
final _flake = rgb(0xDCEBFF), _cloudMark = rgb(0x5B5E68);
const _white = Color(0xFFFFFFFF);
const _hours = [
  ('Now', '−8°', true),
  ('15', '−8°', true),
  ('16', '−9°', true),
  ('17', '−9°', false),
  ('18', '−10°', false),
  ('19', '−11°', true),
  ('20', '−11°', false),
];

class _Painter extends CustomPainter {
  _Painter(this.state, this.padding) : super(repaint: state._repaint);
  final SnowCloudForecastState state;
  final EdgeInsets padding;

  static ui.Picture? _back;
  static Object? _backKey;
  static final _paint = Paint()..filterQuality = FilterQuality.medium;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final cloudTop = padding.top + 20;
    final snowTop = cloudTop + SnowCloudForecastState.cloudSize * .66;
    final key = (
      size,
      padding,
      state.widget.city,
      state.widget.temperature,
      state.widget.summary,
      state.widget.range,
    );
    if (_back == null || _backKey != key) {
      final recorder = ui.PictureRecorder();
      _drawBack(Canvas(recorder), size, snowTop);
      _back = recorder.endRecording();
      _backKey = key;
    }
    canvas.drawPicture(_back!);

    final at = state.time;
    final f = state.field(at, state.shown);
    final reduced = state.reducedMotion && !state._previewing;
    if (!reduced) {
      for (var i = 0; i < SnowCloudForecastState.flakes.length; i++) {
        if (!state.flake(i, at, f.tau, snowTop)) continue;
        final flake = SnowCloudForecastState.flakes[i];
        canvas
          ..save()
          ..translate(state.flakeX, state.flakeY)
          ..rotate(state.flakeRotation)
          ..drawPath(
            flake.path,
            _stroke
              ..strokeWidth = math.max(1, flake.size * .22)
              ..color = _flake.withValues(alpha: state.flakeAlpha * .95),
          )
          ..restore();
      }
    }
    final cloud = ScfCloud.image;
    if (cloud != null) {
      const c = SnowCloudForecastState.cloudSize;
      canvas
        ..save()
        ..translate(f.x, cloudTop + c / 2 + f.bob)
        ..scale(1 + f.breath)
        ..drawImageRect(
          cloud,
          Rect.fromLTWH(0, 0, cloud.width.toDouble(), cloud.height.toDouble()),
          const Rect.fromLTWH(-c / 2, -c / 2, c, c),
          _paint..color = _white,
        )
        ..restore();
    }
    // City names over the cloud, then the hourly card over everything.
    final city = textPainter(
      state.widget.city,
      typeStyle(17, _white, weight: FontWeight.w700),
    );
    final other = textPainter(
      state.widget.other,
      typeStyle(17, _dim, weight: FontWeight.w500),
    );
    final left = (w - city.width - 22 - other.width) / 2;
    final top = padding.top + 10 + (24 - city.height) / 2;
    city.paint(canvas, Offset(left, top));
    other.paint(canvas, Offset(left + city.width + 22, top));
    _hoursCard(canvas, size);
  }

  void _drawBack(Canvas canvas, Size size, double snowTop) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
          _skyTop,
          _skyBottom,
        ]),
    );
    final top = snowTop + 60;
    final temp = textPainter(
      state.widget.temperature,
      typeStyle(150, _white, weight: FontWeight.w200, kerning: -8),
    );
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(18, top, size.width - 48, 156));
    // TextKit with a 156 pt row shorter than the font sets the baseline 156 minus the descent down.
    paintBaseline(canvas, temp, 18, top + 156 - 150 * .2373);
    canvas.restore();
    paintBaseline(
      canvas,
      textPainter(
        state.widget.range,
        typeStyle(16, _white, weight: FontWeight.w600),
      ),
      24,
      top + 152 + 22 - 16 * .2373 - (22 - 16 * 1.1934) / 2,
    );
    paintBaseline(
      canvas,
      textPainter(
        state.widget.summary,
        typeStyle(30, _white, weight: FontWeight.w300, kerning: -.5),
      ),
      24,
      top + 178 + 36 - 30 * .2373 - (36 - 30 * 1.1934) / 2,
    );
  }

  void _hoursCard(Canvas canvas, Size size) {
    final header = textPainter(
      'Snow from 14:00 · 4 cm by evening',
      typeStyle(13, _dim, weight: FontWeight.w600),
    );
    const column = 87.0;
    final inner = header.height + 10 + 1 / 3 + 8 + column;
    final h = inner + 30;
    final w = size.width - 28;
    final card = Rect.fromLTWH(14, size.height - padding.bottom - 14 - h, w, h);
    final shape = RRect.fromRectAndRadius(card, const Radius.circular(26));
    canvas
      ..drawRRect(shape, _paint..color = rgb(0xFFFFFF, .07))
      ..drawRRect(
        shape.deflate(.5),
        _stroke
          ..strokeWidth = 1
          ..color = rgb(0xFFFFFF, .10),
      );
    final x0 = card.left + 15, y0 = card.top + 15, iw = w - 30;
    header.paint(canvas, Offset(x0 + 4, y0));
    var y = y0 + header.height + 10;
    canvas.drawRect(
      Rect.fromLTWH(x0, y, iw, 1 / 3),
      _paint..color = rgb(0xFFFFFF, .12),
    );
    y += 1 / 3 + 8;
    final gap = (iw - 46 * _hours.length) / (_hours.length - 1);
    for (var i = 0; i < _hours.length; i++) {
      final (time, temp, snow) = _hours[i];
      final cx = x0 + 23 + i * (46 + gap);
      if (i == 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - 23, y, 46, column),
            const Radius.circular(23),
          ),
          _paint..color = rgb(0xFFFFFF, .12),
        );
      }
      final t = textPainter(
        time,
        typeStyle(13, i == 0 ? _white : _dim, weight: FontWeight.w500),
      );
      t.paint(canvas, Offset(cx - t.width / 2, y + 10 + (16 - t.height) / 2));
      final c = Offset(cx, y + 10 + 16 + 10 + 7);
      if (snow) {
        canvas.drawCircle(
          c,
          6,
          _stroke
            ..strokeWidth = 2
            ..color = _flake,
        );
      } else {
        canvas.drawCircle(c, 7, _paint..color = _cloudMark);
      }
      final d = textPainter(
        temp,
        typeStyle(14, _white, weight: FontWeight.w500),
      );
      d.paint(canvas, Offset(cx - d.width / 2, y + 60 + (17 - d.height) / 2));
    }
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.state != state || old.padding != padding;
}
