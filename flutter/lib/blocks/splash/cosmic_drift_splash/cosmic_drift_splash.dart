import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = CosmicMotion;

/// The launch of Orrery, an invented calm web browser: a fly-through of glossy planets that
/// recedes into a starfield, then a white dot swells into the mark and the end card comes back.
///
/// Port of Swift's `CosmicDriftSplash` (11 s loop, drawn at the screen's own size). A horizontal
/// drag scrubs the film (a screen width is 5 s), a vertical one steers the vanishing point, a tap
/// skips to the end card; 2 s after the finger lifts the film runs to the nearest rest over 0.8 s
/// and the loop restarts. Reduced motion: the end card, still.
class CosmicDriftSplash extends StatefulWidget {
  const CosmicDriftSplash({super.key, this.autoPlay = true, this.previewTime});

  static const loop = CosmicMotion.loop;

  final bool autoPlay;
  final double? previewTime;

  @override
  State<CosmicDriftSplash> createState() => CosmicDriftSplashState();
}

class CosmicDriftSplashState extends State<CosmicDriftSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _CosmicPainter(this, _frame);

  double _epoch = 0;
  bool _touching = false;
  double _heldTime = 0, _scrubFrom = 0;
  Offset _steer = Offset.zero, _downAt = Offset.zero;
  double? _releasedAt;
  double _width = 393;

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  /// The film time to draw.
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return math.max(0.0, preview) % _M.loop;
    if (reducedMotion) return _M.restTime;
    if (_touching) return _heldTime;
    final release = _releasedAt;
    if (release != null) {
      return _M.released(
        _heldTime,
        math.max(0, now - release),
        widget.autoPlay,
      );
    }
    return widget.autoPlay ? math.max(0.0, now - _epoch) % _M.loop : 0;
  }

  /// Where the finger moved the vanishing point.
  Offset get steer {
    if (!_interactive) return Offset.zero;
    if (_touching) return _steer;
    final release = _releasedAt;
    if (release == null) return Offset.zero;
    return _steer * _M.steerLeft(math.max(0, now - release));
  }

  @override
  bool get moving =>
      _interactive &&
      (widget.autoPlay ||
          _touching ||
          (_releasedAt != null && now - _releasedAt! < _M.hold + _M.settle));

  @override
  void initState() {
    super.initState();
    if (!CosmicDriftSplashResources.ready) {
      CosmicDriftSplashResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  void onTick(double now, double dt) {
    final release = _releasedAt;
    if (release != null &&
        widget.autoPlay &&
        now - release >= _M.hold + _M.settle) {
      // The run back has ended: the loop goes on from 0.
      _epoch = release + _M.hold + _M.settle;
      _releasedAt = null;
      _steer = Offset.zero;
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touching = false;
    _releasedAt = null;
    _steer = Offset.zero;
    _frame.value++;
  }

  @override
  void didUpdateWidget(CosmicDriftSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  void _down(PointerDownEvent e) {
    if (!_interactive || _touching) return;
    final current = time;
    _scrubFrom = current < 9.2 ? current : 0;
    _heldTime = current;
    _touching = true;
    _downAt = e.localPosition;
    _steer = Offset.zero;
    _releasedAt = null;
    HapticFeedback.lightImpact();
    wake();
    _frame.value++;
  }

  void _move(PointerMoveEvent e) {
    if (!_interactive || !_touching) return;
    final d = e.localPosition - _downAt;
    _heldTime = (_scrubFrom + d.dx / math.max(1, _width) * _M.scrubSpan).clamp(
      0.0,
      _M.loop - .01,
    );
    _steer = Offset(
      (d.dx * .15).clamp(-60.0, 60.0),
      (d.dy * .4).clamp(-140.0, 140.0),
    );
    _frame.value++;
  }

  void _up(PointerEvent e) {
    if (!_interactive || !_touching) return;
    final d = e.localPosition - _downAt;
    if (d.dx.abs() < 8 && d.dy.abs() < 8) {
      _heldTime = _M.skipTo;
      _steer = Offset.zero;
      HapticFeedback.selectionClick();
    }
    _touching = false;
    _releasedAt = now;
    wake();
    _frame.value++;
  }

  /// The accessibility action "Replay splash".
  void replay() {
    if (!_interactive) return;
    _touching = false;
    _releasedAt = null;
    _steer = Offset.zero;
    _epoch = now;
    wake();
    _frame.value++;
  }

  @override
  void dispose() {
    _painter.drop();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _painter.insets = MediaQuery.viewPaddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        return Semantics(
          container: true,
          identifier: 'cosmic-drift-splash',
          label:
              'Orrery. A quieter way to explore the web. Get started. '
              'Drag to fly through the planets, tap to skip.',
          customSemanticsActions: _interactive
              ? {const CustomSemanticsAction(label: 'Replay splash'): replay}
              : null,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: RepaintBoundary(
              child: CustomPaint(size: Size.infinite, painter: _painter),
            ),
          ),
        );
      },
    );
  }
}

/// One projected sphere of the fly-through, reused from frame to frame.
class _Projected {
  double x = 0, y = 0, radius = 0, depth = 0, alpha = 0, blur = 0;
  double angle = 0, distance = 0;
  int palette = 0;
}

class _CosmicPainter extends CustomPainter {
  _CosmicPainter(this.state, Listenable frame) : super(repaint: frame);
  final CosmicDriftSplashState state;
  EdgeInsets insets = EdgeInsets.zero;

  static const _graphite = [.075, .094, .102];
  static const _night = [.012, .016, .018];
  static const _ink = Color.fromRGBO(241, 242, 239, 1); // 0.945, 0.949, 0.937
  static const _white = Color.fromRGBO(245, 245, 242, 1); // 0.96, 0.96, 0.95

  final _fill = Paint();
  final _glow = Paint();
  Size? _glowSize;
  final _starPaths = List.generate(16, (_) => Path());
  final _dotPaths = List.generate(6, (_) => Path());
  final _halos = Path();
  final _items = List.generate(56, (_) => _Projected());
  final _order = <_Projected>[];
  final _trail = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _sprite = Paint()..filterQuality = FilterQuality.medium;
  final _orbit = [Path(), Path()];
  final _blob = Path();
  final _markStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = CosmicArt.stroke
    ..color = _white;
  final _markFill = Paint()..color = _white;
  final _cross = Path();
  final _crossPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.7
    ..color = const Color.fromRGBO(255, 255, 255, .75);
  Paint? _sheen;
  Rect? _sheenRect;

  void drop() {}

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = state.time;
    final w = size.width, h = size.height;
    final lit = _M.card(t, 1.4, 2.0, 7.5, 8.2);
    _fill.color = Color.fromRGBO(
      (_mix(_night[0], _graphite[0], lit) * 255).round(),
      (_mix(_night[1], _graphite[1], lit) * 255).round(),
      (_mix(_night[2], _graphite[2], lit) * 255).round(),
      1,
    );
    canvas.drawRect(Offset.zero & size, _fill);
    // A soft pool of light behind the mark on the end card.
    if (lit > .01) {
      if (_glowSize != size) {
        _glowSize = size;
        _glow.shader = ui.Gradient.radial(Offset(w / 2, h * .42), w * .9, [
          const Color(0xFFFFFFFF),
          const Color(0x00FFFFFF),
        ]);
      }
      _glow.color = Color.fromRGBO(0, 0, 0, .035 * lit);
      canvas.drawOval(
        Rect.fromCircle(center: Offset(w / 2, h * .42), radius: w * .9),
        _glow,
      );
    }
    _drawStars(canvas, w, h, t, .42 + .58 * (1 - lit));
    _drawField(canvas, w, h, t, state.steer);
    _drawMark(canvas, w, h, t);
    _drawCard(canvas, w, h, t);
  }

  static double _mix(double a, double b, double k) => a + (b - a) * k;

  void _drawStars(
    Canvas canvas,
    double w,
    double h,
    double t,
    double visibility,
  ) {
    // Stars are bucketed by brightness so a frame fills sixteen paths, not 260.
    for (final p in _starPaths) {
      p.reset();
    }
    for (final s in CosmicArt.stars) {
      var b = s.brightness;
      if (s.twinkles) {
        b *= .55 + .45 * math.sin(2 * math.pi * s.rate * t / _M.loop + s.phase);
      }
      final k = math.min(7, math.max(0, (b * 8).toInt()));
      _starPaths[s.blue ? 8 + k : k].addOval(
        Rect.fromCircle(center: Offset(s.u * w, s.v * h), radius: s.size),
      );
    }
    for (var k = 0; k < 8; k++) {
      final a = (k + .5) / 8 * visibility;
      canvas
        ..drawPath(
          _starPaths[k],
          _fill..color = Color.fromRGBO(237, 242, 255, a),
        )
        ..drawPath(
          _starPaths[8 + k],
          _fill..color = Color.fromRGBO(158, 189, 255, a),
        );
    }
  }

  static double _blurLevel(double blur) {
    const levels = CosmicArt.blurLevels;
    for (var i = 0; i < levels.length - 1; i++) {
      if (blur <= levels[i + 1]) {
        return i + (blur - levels[i]) / (levels[i + 1] - levels[i]);
      }
    }
    return (levels.length - 1).toDouble();
  }

  void _drawField(Canvas canvas, double w, double h, double t, Offset steer) {
    final sprites = CosmicDriftSplashResources.sprites;
    if (t <= 1.85 || t >= 5.75 || sprites == null) return;
    final show =
        _M.smoothstep(_M.seg(t, 1.9, 2.6)) *
        (1 - _M.smoothstep(_M.seg(t, 5.05, 5.7)));
    final cam = _M.camera(t), e = _M.recede(t), phi = _M.roll(t);
    final spin = (_M.roll(t + .01) - phi) / .01;
    final centring = _M.easeInOut(_M.seg(t, 4.0, 5.4));
    final vx = w / 2 + w * .10 * (1 - centring) + steer.dx;
    final vy = h / 2 - h * .08 * (1 - centring) + steer.dy;
    final f = .85 * w;

    _order.clear();
    for (var i = 0; i < CosmicArt.spheres.length; i++) {
      final s = CosmicArt.spheres[i];
      final d0 = s.z - cam + 1.2;
      if (d0 < .25) continue; // passed the camera: it never comes back
      final d = d0 * (1 + 6 * e) + 6 * e;
      if (d < .25 || d > 16) continue;
      final a = s.angle + phi;
      final x = vx + f * s.distance * math.cos(a) / d;
      final y = vy + f * s.distance * math.sin(a) / d;
      final r = f * s.radius / d;
      final reach = r * CosmicArt.spriteSpan / 2;
      if (x + reach < 0 || x - reach > w || y + reach < 0 || y - reach > h) {
        continue;
      }
      final fog = 1 - CosmicArt.smoothstep(6, 14, d);
      final near = CosmicArt.smoothstep(.25, .7, d0);
      const focus = 2.2;
      var blur = d < focus ? .12 * (focus / d - 1) : .05 * (d / focus - 1);
      blur = math.min(.17, blur + .06 * e);
      _order.add(
        _items[i]
          ..x = x
          ..y = y
          ..radius = r
          ..depth = d
          ..alpha = show * fog * near
          ..blur = blur
          ..palette = s.palette
          ..angle = math.atan2(y - vy, x - vx)
          ..distance = math.sqrt((x - vx) * (x - vx) + (y - vy) * (y - vy)),
      );
    }
    _order.sort(_byDepth);

    // Arc trails while the field spirals away.
    if (e > .02) {
      final sweep = math.min(1.6, spin * .35);
      for (final p in _order) {
        if (p.distance <= p.radius) continue;
        final pal = CosmicArt.palettes[p.palette];
        _trail
          ..color = rgb(pal.base, .18 * p.alpha * math.min(1, e * 3))
          ..strokeWidth = math.max(1, math.min(p.radius * .9, 10));
        canvas.drawArc(
          Rect.fromCircle(center: Offset(vx, vy), radius: p.distance),
          p.angle - sweep,
          sweep,
          false,
          _trail,
        );
      }
    }

    for (final p in _order) {
      if (p.alpha <= .005) continue;
      final level = _blurLevel(p.blur);
      final lo = level.toInt();
      final hi = math.min(CosmicArt.blurLevels.length - 1, lo + 1);
      final k = level - lo;
      final half = p.radius * CosmicArt.spriteSpan;
      final rect = Rect.fromLTRB(
        p.x - half,
        p.y - half,
        p.x + half,
        p.y + half,
      );
      final image = sprites[p.palette][lo];
      final src = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      _sprite.color = Color.fromRGBO(0, 0, 0, p.alpha.clamp(0.0, 1.0));
      canvas.drawImageRect(image, src, rect, _sprite);
      if (k > .01 && hi != lo) {
        _sprite.color = Color.fromRGBO(0, 0, 0, (p.alpha * k).clamp(0.0, 1.0));
        canvas.drawImageRect(sprites[p.palette][hi], src, rect, _sprite);
      }
    }

    // Dust glints: bucketed by brightness, with a faint halo on the brightest.
    for (final p in _dotPaths) {
      p.reset();
    }
    _halos.reset();
    final cs = math.cos(phi), sn = math.sin(phi);
    for (final s in CosmicArt.specks) {
      final d0 = s.z - cam + 1.2;
      if (d0 < .3) continue;
      final d = d0 * (1 + 6 * e) + 6 * e;
      if (d < .3 || d > 16) continue;
      final rx = s.x * cs - s.y * sn, ry = s.x * sn + s.y * cs;
      final x = vx + f * rx / d, y = vy + f * ry / d;
      if (x < -4 || x > w + 4 || y < -4 || y > h + 4) continue;
      final tw = math
          .pow(
            .5 + .5 * math.sin(2 * math.pi * s.rate * t / _M.loop + s.phase),
            3,
          )
          .toDouble();
      final a =
          (.35 + .65 * tw) *
          (1 - CosmicArt.smoothstep(6, 14, d)) *
          CosmicArt.smoothstep(.3, .8, d0);
      final r = math.min(2.6, math.max(.5, f * .009 * s.size / d));
      final k = math.min(5, (a * 6).toInt());
      _dotPaths[k].addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
      if (a > .8) {
        _halos.addOval(Rect.fromCircle(center: Offset(x, y), radius: r * 3));
      }
    }
    canvas.drawPath(
      _halos,
      _fill..color = Color.fromRGBO(255, 255, 255, .12 * show),
    );
    for (var k = 0; k < 6; k++) {
      canvas.drawPath(
        _dotPaths[k],
        _fill..color = Color.fromRGBO(255, 255, 255, (k + .5) / 6 * show),
      );
    }
  }

  static int _byDepth(_Projected a, _Projected b) => b.depth.compareTo(a.depth);

  void _drawMark(Canvas canvas, double w, double h, double t) {
    const unit = .92; // points per mark unit: a 92 pt mark
    final rise = _M.card(t, 1.05, 1.6, 7.9, 8.6);
    final cy = _M.mix(h * .5, h * .405, rise);
    final planet = Offset(
      w / 2 + CosmicArt.visualOffset.dx * unit,
      cy + CosmicArt.visualOffset.dy * unit,
    );

    var scale = 1.0, alpha = 1.0, turn = 0.0;
    var blob = 0.0, wobble = 0.0;
    var orbitOuter = 1.0, orbitInner = 1.0, moon = 1.0;
    if (t < 5.7) {
      if (t > 2.1) return;
      scale = 1 + 3 * _M.easeIn(_M.seg(t, 1.6, 2.1));
      alpha = 1 - _M.seg(t, 1.75, 2.1);
    } else {
      final dot = _M.easeOut(_M.seg(t, 5.7, 5.85)) * 5;
      final swell = _M.easeOutBack(_M.seg(t, 5.85, 6.35), 1.2);
      final shrink = _M.easeInOut(_M.seg(t, 6.35, 6.95));
      const full = 44.0;
      blob = t < 5.85
          ? dot
          : _M.mix(
              _M.mix(5, full, swell),
              CosmicArt.planetRadius * unit,
              shrink,
            );
      wobble = .07 * math.sin(math.pi * _M.seg(t, 5.85, 6.7));
      orbitOuter = _M.easeOut(_M.seg(t, 6.38, 6.90));
      orbitInner = _M.easeOut(_M.seg(t, 6.50, 7.00));
      moon = _M.easeOutBack(_M.seg(t, 6.85, 7.15), 2.2);
      turn = -.35 * (1 - _M.easeOut(_M.seg(t, 6.35, 7.2)));
    }
    if (alpha <= .002) return;

    final reach = 60 * unit * scale;
    paintGroup(canvas, Rect.fromCircle(center: planet, radius: reach), alpha, () {
      canvas
        ..save()
        ..translate(planet.dx, planet.dy)
        ..scale(scale)
        ..rotate(turn)
        ..save()
        ..scale(unit);
      CosmicArt.orbitPath(_orbit[0], CosmicArt.orbits[1], orbitOuter);
      CosmicArt.orbitPath(_orbit[1], CosmicArt.orbits[0], orbitInner);
      canvas
        ..drawPath(_orbit[0], _markStroke)
        ..drawPath(_orbit[1], _markStroke);
      if (moon > .001) {
        final a = CosmicArt.moonAngle * math.pi / 180;
        final r = CosmicArt.moonRadius * moon;
        final rad = CosmicArt.orbits[1].$1;
        canvas.drawCircle(
          Offset(rad * math.cos(a), rad * math.sin(a)),
          math.max(0, r),
          _markFill,
        );
      }
      if (t < 5.7) {
        canvas.drawCircle(Offset.zero, CosmicArt.planetRadius, _markFill);
      }
      canvas.restore();
      if (t >= 5.7 && blob > .01) {
        // The blob: a circle whose radius wobbles in three and five lobes while it swells.
        _blob.reset();
        for (var i = 0; i <= 64; i++) {
          final a = i / 64 * 2 * math.pi;
          final rr =
              blob *
              (1 +
                  wobble *
                      (.6 * math.sin(3 * a + 9 * t) +
                          .4 * math.sin(5 * a - 7 * t)));
          if (i == 0) {
            _blob.moveTo(rr * math.cos(a), rr * math.sin(a));
          } else {
            _blob.lineTo(rr * math.cos(a), rr * math.sin(a));
          }
        }
        _blob.close();
        canvas.drawPath(_blob, _markFill);
      }
      canvas.restore();
    });
  }

  void _drawCard(Canvas canvas, double w, double h, double t) {
    final word = _M.card(
      t,
      1.0,
      1.45,
      8.1,
      8.9,
      out: _M.easeIn,
      back: _M.easeOut,
    );
    final tag = _M.card(
      t,
      1.0,
      1.4,
      8.4,
      9.1,
      out: _M.easeIn,
      back: _M.easeOut,
    );
    final cta = _M.card(
      t,
      1.0,
      1.35,
      8.5,
      9.2,
      out: _M.easeIn,
      back: _M.easeOut,
    );
    final close = _M.card(
      t,
      1.0,
      1.3,
      8.7,
      9.2,
      out: _M.easeIn,
      back: _M.easeOut,
    );
    final markY = h * .405;

    if (word > .002) {
      final text = textPainter(
        'orrery',
        typeStyle(46, _ink, kerning: .5, family: CosmicArt.font),
      );
      final c = Offset(w / 2, markY + 76);
      final s = 1 + .06 * (1 - word);
      final blur = 14 * (1 - word);
      paintGroup(
        canvas,
        Rect.fromCenter(
          center: c,
          width: text.width * s,
          height: text.height * s,
        ),
        word,
        () {
          canvas
            ..save()
            ..translate(c.dx, c.dy)
            ..scale(s);
          text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
          canvas.restore();
        },
        blur: blur > .2 ? blur : 0,
      );
    }
    if (tag > .002) {
      final text = textPainter(
        'A quieter way to explore the web.',
        typeStyle(
          15,
          const Color.fromRGBO(140, 150, 153, 1),
          family: CosmicArt.font,
        ),
      );
      final c = Offset(w / 2, markY + 120 + 6 * (1 - tag));
      final blur = 6 * (1 - tag);
      paintGroup(
        canvas,
        Rect.fromCenter(center: c, width: text.width, height: text.height),
        tag,
        () => text.paint(canvas, c - Offset(text.width / 2, text.height / 2)),
        blur: blur > .2 ? blur : 0,
      );
    }
    if (cta > .002) {
      const height = 54.0, side = 24.0;
      final y = h - math.max(insets.bottom, 16) - 10 - height + 10 * (1 - cta);
      final rect = Rect.fromLTWH(side, y, w - side * 2, height);
      paintGroup(canvas, rect, cta, () {
        // The pill comes up from a dim teal to its full colour.
        _fill.color = Color.fromRGBO(
          (_mix(.11, .149, cta) * 255).round(),
          (_mix(.29, .651, cta) * 255).round(),
          (_mix(.31, .718, cta) * 255).round(),
          1,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(height / 2)),
          _fill,
        );
        if (_sheenRect != rect) {
          _sheenRect = rect;
          _sheen = Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, rect.top),
              Offset(0, rect.center.dy),
              [const Color(0x24FFFFFF), const Color(0x00FFFFFF)],
            );
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            rect.deflate(1),
            const Radius.circular(height / 2 - 1),
          ),
          _sheen!,
        );
        final label = textPainter(
          'Get started',
          typeStyle(
            17,
            const Color.fromRGBO(8, 26, 28, 1),
            weight: FontWeight.w600,
          ),
        );
        label.paint(
          canvas,
          rect.center - Offset(label.width / 2, label.height / 2),
        );
      });
    }
    if (close > .002) {
      const r = 17.0, s = 5.5;
      final center = Offset(w - 20 - r, insets.top + 10 + r);
      paintGroup(
        canvas,
        Rect.fromCircle(center: center, radius: r + 2),
        close,
        () {
          canvas.drawCircle(
            center,
            r,
            _fill..color = const Color.fromRGBO(255, 255, 255, .07),
          );
          _cross
            ..reset()
            ..moveTo(center.dx - s, center.dy - s)
            ..lineTo(center.dx + s, center.dy + s)
            ..moveTo(center.dx + s, center.dy - s)
            ..lineTo(center.dx - s, center.dy + s);
          canvas.drawPath(_cross, _crossPaint);
        },
      );
    }
  }

  @override
  bool shouldRepaint(_CosmicPainter old) => false;
}
