import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FriendRadarMapMotion;

const _pixel = 'FriendRadarMapPixelifySans700';
const _monoMedium = 'FriendRadarMapJetBrainsMonoMedium';
const _monoBold = 'FriendRadarMapJetBrainsMonoBold';
const _noKern = [
  ui.FontFeature.disable('kern'),
  ui.FontFeature.disable('liga'),
  ui.FontFeature.disable('calt'),
];

/// A dark city map of where three friends are: the camera glides to each in turn, the friend's
/// pixel portrait rises on a glowing card and the name decodes in pixel type. Swipe or tap a pin to
/// switch friends; press and hold the pill to order a ride. Sound cues of the native versions are
/// not played here (no audio in this app); their haptics are.
class FriendRadarMap extends StatefulWidget {
  const FriendRadarMap({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [FriendRadarMapMotion.loop]).
  final double? previewTime;

  @override
  State<FriendRadarMap> createState() => _FriendRadarMapState();
}

class _FriendRadarMapState extends State<FriendRadarMap>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = FriendRadarMapFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _FriendRadarMapPainter(this, _repaint);
  double top = 0, bottom = 0;
  Size _size = Size.zero;
  int _label = 0;

  // FriendRadarMapClock.
  bool running = false, holding = false;
  double _clock = 0, _last = -10, _doneAt = -10;
  int? _pointer;
  Offset _start = Offset.zero;
  Duration _startStamp = Duration.zero;
  double _maxX = 0, _maxDistance = 0;
  bool _button = false, _buttonFinal = false;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _sync();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.drop();
    _repaint.value++;
  }

  void _sync() {
    final t = widget.previewTime;
    if (t != null) {
      frame
        ..at(t)
        ..fill = 0
        ..burst = -10;
    }
  }

  @override
  void didUpdateWidget(FriendRadarMap old) {
    super.didUpdateWidget(old);
    _sync();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  bool get moving => widget.previewTime == null && (_auto || running);

  @override
  void onTick(double now, double dt) {
    final wall = math.min(.5, dt);
    _clock += wall;
    final scripted = _auto && !holding && _clock - _last >= 2;
    if (scripted) {
      frame.at((frame.time + wall) % _M.loop);
    } else {
      frame.since += wall;
    }
    final step = math.min(wall, .05);
    if (holding && frame.fill < 1) {
      frame.fill = math.min(1, frame.fill + step / 1.1);
      if (frame.fill >= 1) {
        _doneAt = _clock;
        HapticFeedback.heavyImpact();
      }
    } else if (!holding && frame.fill < 1) {
      frame.fill = math.max(0, frame.fill - step * 3);
    }
    if (frame.fill >= 1 && _clock - _doneAt > 2.6) frame.fill = 0;
    frame.burst = _clock - _doneAt;
    if (running &&
        !holding &&
        frame.fill == 0 &&
        frame.since > 1.3 &&
        _clock - _last > 2 &&
        !_auto) {
      running = false;
    }
    if (frame.labelIndex != _label) {
      scheduleMicrotask(() {
        if (mounted) setState(() => _label = frame.labelIndex);
      });
    }
    _repaint.value++;
  }

  void _go(int direction) {
    frame
      ..prev = frame.cur
      ..cur = (frame.cur + direction + 3) % 3
      ..since = 0;
    _last = _clock;
    running = true;
    HapticFeedback.selectionClick();
    wake();
  }

  bool _inButton(Offset p) =>
      p.dx >= 20 &&
      p.dx <= _size.width - 20 &&
      p.dy >= _size.height - bottom - 86 &&
      p.dy <= _size.height - bottom - 22;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _startStamp = e.timeStamp;
    _maxX = 0;
    _maxDistance = 0;
    _buttonFinal = false;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    _button = _inButton(e.localPosition);
    if (_button && frame.fill < 1) {
      holding = true;
      _last = _clock;
      running = true;
      HapticFeedback.lightImpact();
      wake();
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _start;
    _maxX = math.max(_maxX, d.dx.abs());
    _maxDistance = math.max(_maxDistance, d.distance);
    if (_button &&
        !_buttonFinal &&
        (_maxDistance > 40 || !_inButton(e.localPosition))) {
      holding = false;
      _last = _clock;
      _buttonFinal = true;
    }
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    if (_button) {
      holding = false;
      if (!_buttonFinal) _last = _clock;
      wake();
      return;
    }
    final d = e.localPosition - _start;
    if (_maxX > 14) {
      final vx = _velocity.getVelocity().pixelsPerSecond.dx;
      if (d.dx.abs() > 40 || vx.abs() > 500) _go(d.dx < 0 ? 1 : -1);
      return;
    }
    if (_maxDistance > 10 ||
        (e.timeStamp - _startStamp).inMicroseconds > 500000) {
      return;
    }
    final selected = _M.friends[frame.cur];
    for (var i = 0; i < 3; i++) {
      if (i == frame.cur) continue;
      final f = _M.friends[i];
      final x = _size.width / 2 + f.x - selected.x;
      final y = top + _size.height * .3 + f.y - selected.y - 34;
      if ((e.localPosition.dx - x).abs() < 36 &&
          (e.localPosition.dy - y).abs() < 36) {
        _go((i - frame.cur + 3) % 3 == 1 ? 1 : -1);
        return;
      }
    }
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_button) {
      holding = false;
      _last = _clock;
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.drop();
    _repaint.dispose();
    super.dispose();
  }

  String _lower(int i) =>
      '${_M.friends[i].name.toLowerCase()} ${_M.friends[i].street.toLowerCase()}';

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    top = padding.top;
    bottom = padding.bottom;
    final ordered = frame.fill >= 1;
    final label = frame.labelIndex;
    return ColoredBox(
      color: rgb(0x0b0b0d),
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _cancel,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Semantics(
                    label: _lower(label),
                    value: 'Friend ${label + 1} of 3',
                    increasedValue: 'Friend ${(label + 1) % 3 + 1} of 3',
                    decreasedValue: 'Friend ${(label + 2) % 3 + 1} of 3',
                    onIncrease: () {
                      if (widget.previewTime == null) _go(1);
                    },
                    onDecrease: () {
                      if (widget.previewTime == null) _go(-1);
                    },
                    child: CustomPaint(painter: _painter),
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: bottom + 22,
                  height: 64,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: ordered
                        ? 'Ride on the way'
                        : 'Order a ride to ${_M.friends[label].name.toLowerCase()} for 5 dollars, hold to confirm',
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FriendRadarMapPainter extends CustomPainter {
  _FriendRadarMapPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _FriendRadarMapState s;

  ui.Picture? _map;
  static final _faces = <ui.Image>[];
  final _trapezoids = [
    for (final f in _M.friends)
      Path()
        ..moveTo(-75 - 150 * f.skew * .2, -52)
        ..lineTo(75 - 150 * f.skew * .2, -52 - 104 * f.skew * .25)
        ..lineTo(150 * .38 + 150 * f.skew * .15, 52)
        ..lineTo(-150 * .38 + 150 * f.skew * .15, 52 + 104 * f.skew * .2)
        ..close(),
  ];
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28);
  final _image = Paint()..filterQuality = FilterQuality.low;
  final _halo = Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 14,
      sigmaY: 14,
      tileMode: TileMode.decal,
    );
  static final _outlinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 8
    ..strokeJoin = StrokeJoin.miter
    ..color = rgb(0x050505);
  static final _nameFill = _nameStyle(rgb(0xffffff));
  static final _nameHalo = _nameStyle(rgb(0xffffff, .55));
  static final _nameOutline = TextStyle(
    fontFamily: _pixel,
    fontSize: 64,
    foreground: _outlinePaint,
    fontFeatures: _noKern,
  );
  static TextStyle _nameStyle(Color c) => TextStyle(
    fontFamily: _pixel,
    fontSize: 64,
    color: c,
    fontFeatures: _noKern,
  );
  final _nameWidths = <String, double>{};
  Shader? _fade;
  final _fadePaint = Paint();
  Size _fadeSize = Size.zero;

  void drop() {
    _map?.dispose();
    _map = null;
    _nameWidths.clear();
  }

  ui.Picture _bakeMap() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 1100, 1500),
      Paint()..color = rgb(0x101012),
    );
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void stroke(Path path, double width, int color) => c.drawPath(
      path,
      p
        ..strokeWidth = width
        ..color = rgb(color),
    );
    final r = _M.random;
    c.save();
    c.translate(550, 750);
    c.rotate(18 * math.pi / 180);
    for (var i = -9; i <= 9; i++) {
      final d = i.toDouble(), x = d * 92 + (r(d) - .5) * 30;
      final path = Path()
        ..moveTo(x, -1100)
        ..cubicTo(
          x + 40 * (r(d + 3) - .5),
          -300,
          x - 40 * (r(d + 7) - .5),
          300,
          x + 20,
          1100,
        );
      stroke(path, i % 4 == 0 ? 8 : 3, i % 4 == 0 ? 0x38383f : 0x26262b);
    }
    for (var j = -12; j <= 12; j++) {
      final d = j.toDouble(), y = d * 86 + (r(d + 40) - .5) * 26;
      final path = Path()
        ..moveTo(-1000, y)
        ..cubicTo(
          -300,
          y + 30 * (r(d + 50) - .5),
          300,
          y - 30 * (r(d + 60) - .5),
          1000,
          y + 10,
        );
      stroke(path, j % 5 == 0 ? 8 : 3, j % 5 == 0 ? 0x38383f : 0x26262b);
    }
    c.restore();
    stroke(
      Path()
        ..moveTo(-50, 300)
        ..cubicTo(400, 520, 700, 760, 1150, 1300),
      10,
      0x3d3d45,
    );
    stroke(
      Path()
        ..moveTo(1150, 200)
        ..cubicTo(800, 600, 500, 900, -50, 1250),
      10,
      0x3d3d45,
    );
    stroke(
      Path()..addOval(const Rect.fromLTWH(200, 420, 720, 720)),
      6,
      0x2f2f36,
    );
    const names = [
      ('Berson St', 380.0, 610.0, 18.0),
      ('Kiln Ave', 700.0, 820.0, -42.0),
      ('Pier Rd', 250.0, 1120.0, 18.0),
      ('Mill Ln', 820.0, 420.0, 18.0),
      ('Ring Rd', 220.0, 700.0, -70.0),
      ('Dock St', 600.0, 1240.0, 18.0),
    ];
    final style = TextStyle(
      fontFamily: _monoMedium,
      fontSize: 11,
      color: rgb(0x5a5a62),
      fontFeatures: _noKern,
    );
    for (final (n, x, y, angle) in names) {
      c.save();
      c.translate(x, y);
      c.rotate(angle * math.pi / 180);
      paintBaseline(c, textPainter(n, style), 0, 0);
      c.restore();
    }
    return recorder.endRecording();
  }

  static double _sm(double a, double b, double x) {
    final k = _M.clamp((x - a) / (b - a));
    return k * k * (3 - 2 * k);
  }

  static double _ell(
    double u,
    double v,
    double cx,
    double cy,
    double rx,
    double ry,
  ) {
    final a = (u - cx) / rx, b = (v - cy) / ry;
    return a * a + b * b;
  }

  /// The 46 x 40 dithered portrait of friend [index], baked once at 3 px per point.
  static ui.Image _bakeFace(int index) {
    const bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(3);
    final p = Paint()..isAntiAlias = false;
    for (var y = 0; y < 40; y++) {
      for (var x = 0; x < 46; x++) {
        final u = (x + .5) / 46 - .5, v = (y + .5) / 40;
        var l = .12 + .22 * (1 - v);
        if (_ell(u, v, 0, 1.08, .47, .34) < 1) l = .26 + .28 * _sm(.3, -.3, u);
        if (u.abs() < .075 && v > .6 && v < .84) {
          l = .5 - .25 * _sm(-.02, .07, u);
        }
        final face = _ell(u, v, 0, .42, .19, .25);
        if (face < 1) {
          l = .92 - .55 * _sm(-.12, .2, u) - .12 * _sm(.45, .65, v);
          if (_ell(u, v, .025, .5, .025, .04) < 1) l -= .25;
          if ((v - .575).abs() < .012 && u.abs() < .055) l = .22;
          if (index == 0) {
            if (_ell(u, v, -.075, .41, .07, .04) < 1 ||
                _ell(u, v, .075, .41, .07, .04) < 1 ||
                ((v - .4).abs() < .01 && u.abs() < .03)) {
              l = .03;
            }
            if (_ell(u, v, -.095, .4, .015, .012) < 1) l = .95;
          } else {
            if (_ell(u, v, -.072, .41, .026, .018) < 1 ||
                _ell(u, v, .072, .41, .026, .018) < 1) {
              l = .06;
            }
            if ((v - .36).abs() < .01 && ((u.abs() - .075).abs() < .04)) {
              l = .15;
            }
          }
        }
        final crown =
            _ell(u, v, 0, .36, .22, .3) < 1 && v < .3 - .06 * math.cos(u * 9);
        if (index == 0 &&
            (crown ||
                (u.abs() > .15 &&
                    u.abs() < .25 &&
                    v > .2 &&
                    v < .6 &&
                    face > .75))) {
          l = .07 + .25 * _sm(.18, .12, (u + .06).abs()) * (v < .3 ? 1 : 0);
        }
        if (index == 1 && _ell(u, v, 0, .36, .21, .28) < 1 && v < .24) l = .1;
        if (index == 2 &&
            (_ell(u, v, 0, .1, .085, .07) < 1 ||
                (_ell(u, v, 0, .36, .21, .28) < 1 && v < .26))) {
          l = .09 + .2 * _sm(0, -.1, u);
        }
        final q = l * 2 + bayer[(y % 4) * 4 + x % 4] / 16 - .5;
        p.color = rgb(
          q < .5
              ? 0x0a1c08
              : q < 1.5
              ? 0x4f9a2e
              : 0xd9ff9e,
        );
        c.drawRect(Rect.fromLTWH(x * 3.0, y * 3.0, 3.35, 3.35), p);
      }
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(414, 360);
    picture.dispose();
    return image;
  }

  void _face(Canvas canvas, int i, Rect dst) {
    final img = _faces[i];
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      dst,
      _image,
    );
  }

  double _nameWidth(String name) =>
      _nameWidths[name] ??= textPainter(name, _nameFill).width;

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.frame;
    final reduced = s.reducedMotion;
    if (_faces.isEmpty) {
      for (var i = 0; i < 3; i++) {
        _faces.add(_bakeFace(i));
      }
    }
    final map = _map ??= _bakeMap();
    final w = size.width, h = size.height, top = s.top, bottom = s.bottom;
    final fx = w / 2, fy = top + h * .3;
    final a = _M.friends[f.prev], b = _M.friends[f.cur];
    final k = reduced ? 1.0 : _M.ease(f.since / .9);
    final camX = _M.mix(a.x, b.x, k), camY = _M.mix(a.y, b.y, k);
    final zoom = reduced
        ? 1.0
        : 1 - .22 * math.sin(math.pi * _M.clamp(f.since / .9));
    canvas.save();
    canvas.translate(fx, fy);
    canvas.scale(zoom);
    canvas.translate(-camX, -camY);
    canvas.drawPicture(map);
    canvas.restore();
    Offset point(int i) {
      final fr = _M.friends[i];
      return Offset(fx + (fr.x - camX) * zoom, fy + (fr.y - camY) * zoom);
    }

    final white = rgb(0xffffff);
    for (var i = 0; i < 3; i++) {
      if (i == f.cur && f.since > .35) continue;
      if (i == f.prev && f.prev != f.cur && f.since < .3 && !reduced) continue;
      final p = point(i);
      canvas.drawCircle(p, 4, _fill..color = white);
      canvas.drawLine(
        p,
        Offset(p.dx + 10, p.dy - 22),
        _stroke
          ..color = white
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.miter,
      );
      canvas.drawRect(Rect.fromLTWH(p.dx + .5, p.dy - 47.5, 31, 27), _fill);
      _face(canvas, i, Rect.fromLTWH(p.dx + 2, p.dy - 46, 28, 24));
    }
    final gOut = reduced || f.prev == f.cur
        ? 0.0
        : 1 - math.pow(_M.clamp(f.since / .3), 2).toDouble();
    final gIn = reduced ? 1.0 : _M.back((f.since - .35) / .55);
    final pulse =
        .55 * (.75 + .25 * math.sin(2 * math.pi * 3 * f.time / _M.loop));
    for (var pass = 0; pass < 2; pass++) {
      final who = pass == 0 ? f.prev : f.cur, g = pass == 0 ? gOut : gIn;
      if (g <= .01 || (pass == 0 && f.prev == f.cur)) continue;
      final p = point(who), sc = _M.mix(.2, 1, g), path = _trapezoids[who];
      canvas.save();
      canvas.translate(p.dx, p.dy - 40 * g);
      canvas.scale(sc);
      canvas.drawPath(path, _glow..color = rgb(0x8dff5a, pulse));
      canvas.save();
      canvas.clipPath(path);
      _face(canvas, who, const Rect.fromLTWH(-85, -66, 170, 132));
      canvas.restore();
      canvas.drawPath(
        path,
        _stroke
          ..color = rgb(0x0a0a0a)
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    final (name, decoded) = f.decoded(reduced);
    final width = _nameWidth(name), fit = math.min(1.0, (w - 40) / width);
    canvas.save();
    canvas.translate(w / 2 - width * fit / 2, h - bottom - 228);
    canvas.scale(fit);
    final halo = textPainter(decoded, _nameHalo);
    final ascent = halo.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final bounds = Rect.fromLTWH(
      -40,
      -ascent - 40,
      width + 80,
      halo.height + 80,
    );
    canvas.saveLayer(bounds, _halo);
    halo.paint(canvas, Offset(0, -ascent));
    canvas.restore();
    textPainter(decoded, _nameOutline).paint(canvas, Offset(0, -ascent));
    textPainter(decoded, _nameFill).paint(canvas, Offset(0, -ascent));
    canvas.restore();

    if (!reduced && f.fill >= 1 && f.burst >= 0 && f.burst < 1.4) {
      final since = f.burst, ox = 52.0, oy = h - bottom - 54;
      for (var i = 0; i < 40; i++) {
        final d = i.toDouble();
        final angle = -math.pi / 2 + (_M.hash(d * 3.1) - .3) * 1.9;
        final v = 260 + _M.hash(d * 7.7) * 420;
        final x = ox + math.cos(angle) * v * since;
        final y = oy + math.sin(angle) * v * since + 700 * since * since;
        final sz = (4 + i % 3 * 2).toDouble();
        _fill.color = rgb(
          i % 3 == 0
              ? 0x8dff5a
              : i % 3 == 1
              ? 0xd63ce0
              : 0xffffff,
          1 - _M.clamp((since - .8) / .6),
        );
        canvas.drawRect(
          Rect.fromLTWH(
            (x / 3).roundToDouble() * 3,
            (y / 3).roundToDouble() * 3,
            sz,
            sz,
          ),
          _fill,
        );
      }
    }

    if (_fade == null || _fadeSize != size) {
      _fadeSize = size;
      _fade = ui.Gradient.linear(
        Offset(0, h - 330),
        Offset(0, h),
        [rgb(0x0b0b0d, 0), rgb(0x0b0b0d, .85), rgb(0x0b0b0d)],
        [0, .45, 1],
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, h - 330, w, 330),
      _fadePaint..shader = _fade,
    );
    _controls(canvas, size, f, reduced);
  }

  static final _street = TextStyle(
    fontFamily: _monoBold,
    fontSize: 14,
    letterSpacing: .6,
    color: rgb(0xffffff),
  );
  static final _sooner = TextStyle(
    fontFamily: _monoMedium,
    fontSize: 11,
    letterSpacing: .6,
    color: rgb(0xffffff, .6),
  );
  static final _order = TextStyle(
    fontFamily: _monoBold,
    fontSize: 13,
    letterSpacing: .5,
    color: rgb(0xffffff),
  );
  static final _knob = TextStyle(
    fontFamily: _monoBold,
    fontSize: 28,
    height: 32 / 28,
    color: rgb(0x0b0b0d),
  );

  /// FriendRadarMapControls: the street lines and the hold-to-order pill.
  void _controls(
    Canvas canvas,
    Size size,
    FriendRadarMapFrame f,
    bool reduced,
  ) {
    final w = size.width, h = size.height, bottom = s.bottom;
    final fr = _M.friends[f.labelIndex];
    final opacity = reduced
        ? 1.0
        : (f.since < .3 && f.prev != f.cur
              ? 1 - _M.clamp(f.since / .25)
              : _M.clamp((f.since - .5) / .4));
    if (opacity > 0) {
      final street = textPainter(fr.street, _street);
      final sooner = textPainter(fr.sooner, _sooner);
      final total = street.height + 4 + sooner.height;
      final y0 = h - bottom - 120 - total + (1 - opacity) * 6;
      paintGroup(canvas, Rect.fromLTWH(0, y0 - 4, w, total + 8), opacity, () {
        street.paint(canvas, Offset((w - street.width) / 2 - .3, y0));
        sooner.paint(
          canvas,
          Offset((w - sooner.width) / 2, y0 + street.height + 4),
        );
      });
    }

    final ordered = f.fill >= 1;
    final pill = Rect.fromLTWH(20, h - bottom - 86, w - 40, 64);
    final shape = RRect.fromRectAndRadius(pill, const Radius.circular(32));
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(pill, _fill..color = rgb(0x1b1b1f));
    final inner = pill.deflate(1);
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.top, inner.width * f.fill, inner.height),
      _fill..color = rgb(0xc932d4),
    );
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(.5),
      _stroke
        ..color = rgb(0xffffff, .08)
        ..strokeWidth = 1,
    );
    final knob = Offset(pill.left + 1 + 6 + 26, pill.center.dy);
    canvas.drawCircle(knob, 26, _fill..color = rgb(0xd63ce0));
    canvas.drawCircle(
      knob,
      25,
      _stroke
        ..color = rgb(0x0b0b0d)
        ..strokeWidth = 2,
    );
    final mark = textPainter(ordered ? '✓' : '›', _knob);
    mark.paint(
      canvas,
      knob - Offset(mark.width / 2 + .3, mark.height / 2 + 2.5),
    );
    final l1 = textPainter(ordered ? 'RIDE ON' : 'HOLD TO ORDER', _order);
    final l2 = textPainter(ordered ? 'THE WAY' : 'A RIDE FOR \$5', _order);
    final right = pill.right - 1 - 24;
    final ty = pill.center.dy - (l1.height + l2.height) / 2;
    l1.paint(canvas, Offset(right - l1.width, ty));
    l2.paint(canvas, Offset(right - l2.width, ty + l1.height));
  }

  @override
  bool shouldRepaint(_FriendRadarMapPainter old) => false;
}
