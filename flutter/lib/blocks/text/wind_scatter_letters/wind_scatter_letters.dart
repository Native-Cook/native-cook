import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = WindScatterLettersMotion;
typedef _A = WindScatterLettersArt;

/// Wind Scatter Letters: the hero of an autumn weather edition. The headline "Let it drift" blows
/// apart like leaves in a gust and settles back (9 s loop); every third glyph sits further back,
/// smaller and softened, and leaves lie on the ridge and cross the sky with the gust.
///
/// A swipe is a gust in that direction at that speed: glyphs and leaves near the finger scatter
/// most, soft springs bring them home, and 2 s after the wind stops they settle firmly and the loop
/// starts over. Reduced motion: the headline rests; a swipe still blows it.
class WindScatterLetters extends StatefulWidget {
  const WindScatterLetters({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [WindScatterLettersMotion.loop]).
  final double? previewTime;

  @override
  State<WindScatterLetters> createState() => WindScatterLettersState();
}

class WindScatterLettersState extends State<WindScatterLetters>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  WindScatterLettersLayout? layout;
  ui.Picture? _sky;
  Size _skySize = Size.zero;

  /// The loop time; 0 = autoplay (or rest), 1 = the touch simulation.
  double clock = 0;
  int mode = 0;
  WindScatterLettersSim? sim;
  final wind = WindScatterLettersWind();
  double _idleFor = 0;
  bool dragging = false, _ticked = false;
  VelocityTracker? _tracker;

  /// Every body's pose now and at the two trail moments, and how strong the air is (0 … 1).
  final poses = <List<WindScatterLettersPose>>[[], [], []];
  double air = 0;

  bool get _previewing => widget.previewTime != null;
  bool get auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving => !_previewing && (auto || mode == 1);

  @override
  void onTick(double now, double dt) {
    if (mode == 0) {
      if (auto) {
        clock = (clock + dt) % _M.loop;
        if (_M.loop - clock < 1e-9) clock = 0;
      }
    } else {
      final s = sim, l = layout;
      if (s != null && l != null) {
        final step = EngineClock.liveStep(dt);
        if (!wind.on) _idleFor += step;
        final settle = _idleFor > _M.idle;
        final steps = step > 1 / 90 ? 2 : 1;
        for (var k = 0; k < steps; k++) {
          s.step(l.homes, wind, step / steps, settle);
        }
        if (settle && s.energy < .4) {
          clock = 0;
          mode = 0;
          sim = null;
        }
      }
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    clock = 0;
    _repaint.value++;
  }

  /// Fills [poses] and [air] for the frame about to be painted.
  void updatePoses() {
    final l = layout;
    if (l == null) return;
    final n = l.homes.length;
    for (final list in poses) {
      while (list.length < n) {
        list.add(WindScatterLettersPose());
      }
    }
    final s = sim;
    if (_previewing || mode == 0 || s == null) {
      final t = _previewing ? widget.previewTime! % _M.loop : clock;
      final playing = _previewing || auto;
      for (var k = 0; k < 3; k++) {
        for (var i = 0; i < n; i++) {
          if (playing) {
            _M.autoOffset(
              math.max(0, t - _M.trailLag[k]),
              i,
              l.homes[i],
              l.w,
              l.h,
              poses[k][i],
            );
          } else {
            poses[k][i].set(0, 0, 0, 1);
          }
        }
      }
      air = playing ? _M.gustAt(t) : 0;
      return;
    }
    for (var i = 0; i < n; i++) {
      final d = _M.depthOf(i);
      double sc(double x, double y) =>
          1 + d * math.min(1, math.sqrt(x * x + y * y) / 220);
      poses[0][i].set(s.x[i], s.y[i], s.r[i], sc(s.x[i], s.y[i]));
      poses[1][i].set(s.px0[i], s.py0[i], s.r[i], sc(s.px0[i], s.py0[i]));
      poses[2][i].set(s.px1[i], s.py1[i], s.r[i], sc(s.px1[i], s.py1[i]));
    }
    var v = 0.0;
    for (var i = 0; i < l.glyphs; i++) {
      v = math.max(v, math.sqrt(s.vx[i] * s.vx[i] + s.vy[i] * s.vy[i]));
    }
    air = math.min(1, v / 600);
  }

  /// The loop time the streaks and flying leaves follow, or null when they are off.
  double? get airTime {
    if (_previewing) return widget.previewTime! % _M.loop;
    return mode == 0 && auto ? clock : null;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    layout?.dispose();
    layout = null;
    sim = null;
    mode = 0;
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(WindScatterLetters oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    layout?.dispose();
    _sky?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  WindScatterLettersLayout _layout(Size size, double top) {
    final l = layout;
    if (l != null &&
        l.w == size.width &&
        l.h == size.height &&
        l.insetTop == top)
      return l;
    l?.dispose();
    sim = null;
    mode = 0;
    return layout = WindScatterLettersLayout(size.width, size.height, top);
  }

  ui.Picture sky(Size size) {
    final s = _sky;
    if (s != null && _skySize == size) return s;
    s?.dispose();
    _skySize = size;
    return _sky = _A.background(size.width, size.height);
  }

  // MARK: Touch: a swipe is a gust

  void _takeOver() {
    final l = layout;
    if (l == null) return;
    if (mode == 0) {
      final n = l.homes.length;
      final s = WindScatterLettersSim(n);
      final o = WindScatterLettersPose();
      for (var i = 0; i < n; i++) {
        if (auto) {
          _M.autoOffset(clock, i, l.homes[i], l.w, l.h, o);
        } else {
          o.set(0, 0, 0, 1);
        }
        s.x[i] = s.px0[i] = s.px1[i] = o.x;
        s.y[i] = s.py0[i] = s.py1[i] = o.y;
        s.r[i] = o.r;
      }
      sim = s;
      mode = 1;
    }
    _idleFor = 0;
  }

  void _down(PointerDownEvent e) {
    if (_previewing || dragging || layout == null) return;
    dragging = true;
    _takeOver();
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    wind
      ..fx = e.localPosition.dx
      ..fy = e.localPosition.dy
      ..fvx = 0
      ..fvy = 0
      ..on = true;
    _ticked = false;
    wake();
  }

  void _move(PointerMoveEvent e) {
    final tracker = _tracker;
    if (!dragging || tracker == null) return;
    tracker.addPosition(e.timeStamp, e.localPosition);
    final v = tracker.getVelocity().pixelsPerSecond;
    wind
      ..fx = e.localPosition.dx
      ..fy = e.localPosition.dy
      ..fvx = v.dx
      ..fvy = v.dy
      ..on = true;
    _idleFor = 0;
    if (!_ticked && v.distance > 1400) {
      _ticked = true;
      HapticFeedback.lightImpact();
    }
  }

  void _up(PointerEvent e) {
    if (!dragging) return;
    wind
      ..on = false
      ..fvx = 0
      ..fvy = 0;
    _idleFor = 0;
    dragging = false;
    _tracker = null;
  }

  // MARK: Views

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0x25202A),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final l = _layout(size, safe.top);
          final w = size.width, h = size.height;
          return Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _SkyPainter(this, size)),
                ),
              ),
              Positioned.fill(
                child: Semantics(
                  container: true,
                  header: true,
                  label:
                      'Let it drift. Swipe across the headline to blow the letters away.',
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _down,
                    onPointerMove: _move,
                    onPointerUp: _up,
                    onPointerCancel: _up,
                    child: CustomPaint(painter: _ScenePainter(this, _repaint)),
                  ),
                ),
              ),
              Positioned(
                left: 24,
                top: safe.top + 24,
                width: math.max(0, w - 48),
                child: IgnorePointer(child: _masthead()),
              ),
              Positioned(
                left: 24,
                top: l.b2 + 34,
                width: math.max(0, w - 48),
                child: IgnorePointer(child: _deck(l.b2 + 34 + 292 <= h * .78)),
              ),
              Positioned(
                left: 24,
                top: h - safe.bottom - 20 - 52,
                width: math.max(0, w - 48),
                height: 52,
                child: _cta(),
              ),
            ],
          );
        },
      ),
    );
  }

  static TextStyle _style(
    double size,
    Color color,
    FontWeight weight, {
    double kerning = 0,
    bool tabular = false,
  }) => typeStyle(
    size,
    color,
    weight: weight,
    kerning: kerning,
    tabular: tabular,
  );

  Widget _text(String s, TextStyle style, {int? maxLines}) => Text(
    s,
    style: style,
    maxLines: maxLines,
    softWrap: maxLines != 1,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    textScaler: TextScaler.noScaling,
  );

  Widget _masthead() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Flexible(
        child: _text(
          'AUTUMN EDITION',
          _style(11, _A.ember, FontWeight.w700, kerning: 3),
          maxLines: 1,
        ),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: _text(
          'No. 14 · Sat 25 Oct',
          _style(
            12,
            _A.rgba(244, 231, 212, .55),
            FontWeight.w500,
            tabular: true,
          ),
          maxLines: 1,
        ),
      ),
    ],
  );

  Widget _deck(bool showHourly) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      _text(
        'Gusts up to 48 km/h from the west. Leaves down by noon, clear skies by four.',
        typeStyle(17, _A.creamSoft, lineHeight: 24, kerning: -.43),
      ),
      const SizedBox(height: 20),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _stat('Wind', '32', 'km/h W')),
          const SizedBox(width: 8),
          Expanded(child: _stat('Gusts', '48', 'km/h')),
          const SizedBox(width: 8),
          Expanded(child: _stat('Feels', '9°', 'at 15:00')),
        ],
      ),
      if (showHourly) ...[const SizedBox(height: 20), _hourly()],
    ],
  );

  Widget _stat(String label, String value, String unit) => DecoratedBox(
    decoration: ShapeDecoration(
      color: _A.rgba(255, 236, 214, .06),
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _A.rgba(255, 236, 214, .16), width: 1 / 3),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _text(
            label.toUpperCase(),
            _style(
              10,
              _A.rgba(244, 231, 212, .5),
              FontWeight.w700,
              kerning: 1.4,
            ),
          ),
          const SizedBox(height: 2),
          _text(value, _style(22, _A.cream, FontWeight.w600, tabular: true)),
          const SizedBox(height: 2),
          _text(
            unit,
            _style(12, _A.rgba(244, 231, 212, .55), FontWeight.w500),
            maxLines: 1,
          ),
        ],
      ),
    ),
  );

  static const _hours = [
    ('12:00', 24),
    ('13:00', 31),
    ('14:00', 40),
    ('15:00', 48),
    ('16:00', 37),
    ('17:00', 22),
  ];

  /// Gusts over the afternoon: one bar per hour, the peak in ember.
  Widget _hourly() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _text(
        'GUSTS THIS AFTERNOON',
        _style(10, _A.rgba(244, 231, 212, .5), FontWeight.w700, kerning: 1.4),
      ),
      const SizedBox(height: 10),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (at, kmh) in _hours)
            SizedBox(
              width: 44,
              child: Column(
                children: [
                  _text(
                    '$kmh',
                    _style(
                      12,
                      _A.rgba(244, 231, 212, .8),
                      FontWeight.w600,
                      tabular: true,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 6,
                    height: 6 + (kmh / 48) * 26,
                    decoration: BoxDecoration(
                      color: kmh == 48 ? _A.ember : _A.rgba(244, 231, 212, .32),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _text(
                    at,
                    _style(
                      11,
                      _A.rgba(244, 231, 212, .45),
                      FontWeight.w500,
                      tabular: true,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );

  Widget _cta() {
    final ink = rgb(0x3A2418);
    return Semantics(
      button: true,
      label: 'Read the forecast',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [rgb(0xF7EAD6), rgb(0xEFD8B8), rgb(0xE2C196)],
            stops: const [0, .5, 1],
          ),
          shadows: const [
            BoxShadow(
              color: Color(0x66000000),
              offset: Offset(0, 1),
              blurRadius: .9,
            ),
            BoxShadow(
              color: Color(0x59000000),
              offset: Offset(0, 12),
              blurRadius: 13,
            ),
          ],
        ),
        child: CustomPaint(
          foregroundPainter: _CtaRimPainter(),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(
                size: const Size(17, 17),
                painter: _WindIconPainter(ink),
              ),
              const SizedBox(width: 8),
              _text(
                'Read the forecast',
                _style(17, ink, FontWeight.w600, kerning: -.43),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WindIconPainter extends CustomPainter {
  _WindIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      _A.windIcon(canvas, Offset.zero, color);

  @override
  bool shouldRepaint(_WindIconPainter old) => old.color != color;
}

/// The capsule's 1 pt top rim: white 70 % fading out over the top 12 %.
class _CtaRimPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height * .12),
          [const Color(0xB3FFFFFF), const Color(0x00FFFFFF)],
        ),
    );
  }

  @override
  bool shouldRepaint(_CtaRimPainter old) => false;
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.state, this.size);
  final WindScatterLettersState state;
  final Size size;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPicture(state.sky(size));

  @override
  bool shouldRepaint(_SkyPainter old) => old.size != size;
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.state, Listenable repaint) : super(repaint: repaint);
  final WindScatterLettersState state;

  static final _streak = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeCap = StrokeCap.round;
  static final _layer = Paint();
  static final _fill = Paint();
  static final _rib = Paint()
    ..style = PaintingStyle.stroke
    ..color = const Color.fromRGBO(60, 24, 12, .55);
  static final _leafItems = Float64List(14 * 5);
  static final _flying = Float64List(5);

  void _glyphs(
    Canvas canvas,
    WindScatterLettersLayout l,
    List<WindScatterLettersPose> poses,
    int pick,
  ) {
    for (var i = 0; i < l.glyphs; i++) {
      final far = _M.depthOf(i) < 0;
      if (pick == 0 && !far || pick == 1 && far) continue;
      final p = poses[i];
      final home = l.homes[i];
      final painter = pick == 0 ? l.far[i] : l.near[i];
      canvas
        ..save()
        ..translate(home.x + p.x, home.y + p.y)
        ..rotate(p.r)
        ..scale(p.s)
        ..translate(-l.px[i], -l.py);
      painter.paint(canvas, Offset(0, -l.ascents[i]));
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    state.updatePoses();
    final poses = state.poses;
    if (poses[0].length < l.homes.length) return;
    final air = state.air;
    final airTime = state.airTime;

    // Wind streaks.
    if (air > .001 && airTime != null) {
      for (var i = 0; i < l.streaks.length; i++) {
        final travel = _M.streakTravel(airTime, i);
        final head = math.min(1.0, travel);
        final start = (travel - .32).clamp(0.0, 1.0);
        if (head <= start) continue;
        final metric = l.streaks[i];
        _streak.color = Color.fromRGBO(
          255,
          228,
          196,
          .32 * air * (.5 + .5 * _M.hash(i + 3.0)),
        );
        canvas.drawPath(
          metric.extractPath(start * metric.length, head * metric.length),
          _streak,
        );
      }
    }
    // Two motion trails, the far glyphs (softened) and the near ones.
    if (air > .001) {
      canvas.saveLayer(
        null,
        _layer..color = Color.fromRGBO(255, 255, 255, .09 * air),
      );
      _glyphs(canvas, l, poses[2], 2);
      canvas
        ..restore()
        ..saveLayer(
          null,
          _layer..color = Color.fromRGBO(255, 255, 255, .2 * air),
        );
      _glyphs(canvas, l, poses[1], 2);
      canvas.restore();
    }
    var bounds = Rect.zero;
    var any = false;
    for (var i = 0; i < l.glyphs; i++) {
      if (_M.depthOf(i) >= 0) continue;
      final p = poses[0][i];
      final r = Rect.fromCircle(
        center: Offset(l.homes[i].x + p.x, l.homes[i].y + p.y),
        radius: l.size * .75 * p.s,
      );
      bounds = any ? bounds.expandToInclude(r) : r;
      any = true;
    }
    if (any) {
      final blur = .3 + 2.2 * air;
      final box = bounds.inflate(12);
      canvas
        ..save()
        ..clipRect(box)
        ..saveLayer(
          box,
          Paint()
            ..color = const Color.fromRGBO(255, 255, 255, .82)
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.decal,
            ),
        );
      _glyphs(canvas, l, poses[0], 0);
      canvas
        ..restore()
        ..restore();
    }
    _glyphs(canvas, l, poses[0], 1);

    // Leaves: the ground ones, then the ones crossing the sky.
    var count = 0;
    for (var j = 0; j < _M.groundLeaves; j++) {
      final i = l.glyphs + j;
      final home = l.homes[i];
      final p = poses[0][i];
      final rest = (_M.hash(j * 2.3 + 40) - .5) * 1.2 + (j.isOdd ? math.pi : 0);
      _leafItems
        ..[count * 5] = home.x + p.x
        ..[count * 5 + 1] = home.y + p.y
        ..[count * 5 + 2] = rest + p.r * 1.6
        ..[count * 5 + 3] = math.cos(p.r * 2.2)
        ..[count * 5 + 4] = .9 + .3 * _M.hash(j + 50.0);
      count++;
    }
    if (airTime != null) {
      for (var j = 0; j < _M.flyingLeaves; j++) {
        if (_M.flyingLeaf(airTime, j, l.w, l.h, _flying)) {
          for (var f = 0; f < 5; f++) {
            _leafItems[count * 5 + f] = _flying[f];
          }
        } else {
          _leafItems[count * 5] = -200;
        }
        count++;
      }
    }
    for (var pass = 0; pass < 4; pass++) {
      if (pass < 3) _fill.color = _A.leaves[pass];
      for (var j = 0; j < count; j++) {
        if (pass < 3 && j % 3 != pass) continue;
        final x = _leafItems[j * 5];
        if (x < -100) continue;
        final flip = _leafItems[j * 5 + 3], sc = _leafItems[j * 5 + 4];
        canvas
          ..save()
          ..translate(x, _leafItems[j * 5 + 1])
          ..rotate(_leafItems[j * 5 + 2])
          ..scale(flip * sc, sc);
        if (pass < 3) {
          canvas.drawPath(_A.blade, _fill);
        } else {
          canvas.drawPath(_A.rib, _rib..strokeWidth = .8 / sc);
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.state != state;
}
