import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GlassPlaylistFolderMotion;

const _dir = 'lib/blocks/cards/glass_playlist_folder';
const _bg = 0x050806;
const _bake = 3.6;
const _coverBox = Rect.fromLTWH(-90, -100, 180, 200);

/// The four album covers, decoded once and baked with their frame, shadow and sheen.
abstract final class GlassPlaylistFolderResources {
  static List<ui.Image>? covers;
  static Future<void>? _loading;
  static bool get ready => covers != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    final out = <ui.Image>[];
    for (var i = 1; i <= 4; i++) {
      final data = await rootBundle.load('$_dir/assets/cover-$i.webp');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final photo = (await codec.getNextFrame()).image;
      out.add(_bakeCover(photo));
      photo.dispose();
    }
    covers = out;
  }

  static ui.Image _bakeCover(ui.Image photo) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)
      ..scale(_bake)
      ..translate(-_coverBox.left, -_coverBox.top);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-54, -64, 112, 140),
        const Radius.circular(12),
      ),
      Paint()
        ..color = rgb(0x000000, .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-56, -70, 112, 140),
        const Radius.circular(12),
      ),
      Paint()..color = rgb(0x0d0f10),
    );
    final face = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-52, -66, 104, 132),
      const Radius.circular(9),
    );
    c.save();
    c.clipRRect(face);
    c.drawImageRect(
      photo,
      Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
      const Rect.fromLTWH(-66, -66, 132, 132),
      Paint()..filterQuality = FilterQuality.medium,
    );
    c.restore();
    c.save();
    c.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-52, -66, 104, 70),
        const Radius.circular(9),
      ),
    );
    c.drawRect(
      const Rect.fromLTWH(-52, -66, 104, 70),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, -70), Offset.zero, [
          rgb(0xFFFFFF, .22),
          rgb(0xFFFFFF, 0),
        ]),
    );
    c.restore();
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (_coverBox.width * _bake).round(),
      (_coverBox.height * _bake).round(),
    );
    picture.dispose();
    return image;
  }
}

/// A Library screen with a glass playlist folder in perspective: a cursor clicks it, the frosted
/// front swings open on its hinge, four covers rise and fan out on staggered springs, the second
/// one comes forward, and the folder closes. Drag the folder up or down to open or close it, tap
/// it to toggle, tap a raised cover to bring it forward. Sounds of the Swift build are left out.
class GlassPlaylistFolder extends StatefulWidget {
  const GlassPlaylistFolder({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Shows the settled pose at this loop time (seconds).
  final double? previewTime;

  @override
  State<GlassPlaylistFolder> createState() => _GlassPlaylistFolderState();
}

class _GlassPlaylistFolderState extends State<GlassPlaylistFolder>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = GlassPlaylistFolderFrame();
  final pressSpring = GlassPlaylistFolderPress();
  final _repaint = ValueNotifier(0);
  late final _painter = _GlassPlaylistFolderPainter(this, _repaint);
  Size size = Size.zero;
  double top = 0, bottom = 0;
  double clockNow = 0, _last = -10, drag = -1;
  int? _pointer;
  bool _onPlay = false;
  double _pressBegan = 0;
  Offset _start = Offset.zero;
  VelocityTracker? _tracker;

  @override
  void initState() {
    super.initState();
    _reset();
    if (!GlassPlaylistFolderResources.ready) {
      GlassPlaylistFolderResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  void _reset() {
    final p = widget.previewTime;
    if (p != null) {
      _M.at(p, frame);
    } else {
      frame
        ..t = 0
        ..dragging = false
        ..press = 0;
      frame.s.settle(reducedMotion ? 1 : 0);
    }
    pressSpring.set(0);
    clockNow = 0;
    _last = -10;
    drag = -1;
  }

  @override
  void didUpdateWidget(GlassPlaylistFolder old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime) {
      _reset();
      _repaint.value++;
    }
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _repaint.value++;
  }

  bool get _auto => widget.autoPlay && widget.previewTime == null;

  @override
  bool get moving =>
      widget.previewTime == null &&
      ((_auto && !reducedMotion) ||
          drag >= 0 ||
          clockNow - _last < 2 ||
          frame.s.moving ||
          pressSpring.inFlight);

  @override
  void onTick(double now, double raw) {
    final f = frame, dt = math.min(raw, .05);
    clockNow += dt;
    if (!reducedMotion) {
      final touched = drag >= 0 || clockNow - _last < 2;
      if (_auto && !touched) {
        f.t += math.min(raw, .5);
        if (f.t >= _M.loop) f.t -= _M.loop;
        f.s.setTarget(f.t >= 2 && f.t < 5.35 ? 1 : 0, clockNow);
        f.s.liftTarget = f.t >= 3.4 && f.t < 4.7 ? 1 : 0;
        f.s.hovered = 1;
      }
      if (drag >= 0) {
        f.s.open = drag;
        f.s.ov = 0;
      }
      f.s.step(dt, clockNow);
    }
    pressSpring.step(clockNow);
    f.press = pressSpring.value;
    f.dragging = drag >= 0;
    _repaint.value++;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  double get cx => size.width / 2;
  double get cy => top + 318;

  Rect get playRect => _painter.playRect;

  void _playBegin() {
    _pressBegan = clockNow;
    if (reducedMotion) {
      pressSpring.set(1);
    } else {
      pressSpring.to(1, .15, 1, clockNow);
    }
    frame.press = pressSpring.value;
    _changed();
  }

  void _playEnd(bool success) {
    if (reducedMotion) {
      pressSpring.set(0);
    } else {
      pressSpring.to(0, .32, .7, clockNow);
    }
    frame.press = pressSpring.value;
    if (success && clockNow - _pressBegan <= 2) HapticFeedback.mediumImpact();
    _changed();
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition;
    if (playRect.contains(p)) {
      _pointer = e.pointer;
      _onPlay = true;
      _start = p;
      _playBegin();
      return;
    }
    if (reducedMotion) return;
    if ((p.dx - cx).abs() > 170 || (p.dy - cy).abs() > 200) return;
    _pointer = e.pointer;
    _onPlay = false;
    _start = p;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
    drag = frame.s.open;
    _last = clockNow;
    _changed();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition;
    if (_onPlay) {
      if ((p - _start).distance > 10 || !playRect.contains(p)) {
        _pointer = null;
        _playEnd(false);
      }
      return;
    }
    _tracker?.addPosition(e.timeStamp, e.position);
    drag = _M.clamp(frame.s.target - (p.dy - _start.dy) / 160);
    _last = clockNow;
    _changed();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    if (_onPlay) {
      _playEnd(e is PointerUpEvent && playRect.contains(p));
      return;
    }
    if (drag < 0) return;
    final amount = drag;
    drag = -1;
    _last = clockNow;
    final s = frame.s;
    final d = p - _start;
    if (e is PointerUpEvent && d.distance <= 10) {
      if (s.target == 1 && p.dy < cy - 60) {
        s.hovered = ((p.dx - (cx - 120)) / 60).floor().clamp(0, 3);
        s.liftTarget = s.liftTarget == 1 ? 0 : 1;
        HapticFeedback.selectionClick();
        _changed();
        return;
      }
      s.liftTarget = 0;
      s.setTarget(s.target == 1 ? 0 : 1, clockNow);
    } else {
      final vy = _tracker?.getVelocity().pixelsPerSecond.dy ?? 0;
      s.ov = -vy / 160;
      s.open = amount;
      s.liftTarget = 0;
      s.setTarget(amount > .4 || vy < -500 ? 1 : 0, clockNow);
    }
    _tracker = null;
    HapticFeedback.lightImpact();
    _changed();
  }

  void _changed() {
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    top = media.padding.top;
    bottom = media.padding.bottom;
    return ColoredBox(
      color: rgb(_bg),
      child: LayoutBuilder(
        builder: (context, box) {
          size = box.biggest;
          final play = _painter.layoutPlay(this);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: ClipRect(child: CustomPaint(painter: _painter)),
                  ),
                ),
                Positioned(
                  left: 20,
                  top: top + 12,
                  child: Semantics(
                    header: true,
                    label: 'Library',
                    child: const SizedBox(width: 120, height: 36),
                  ),
                ),
                Positioned.fromRect(
                  rect: play,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: 'Play',
                    hint: 'Late Night Drive, 96 songs',
                    onTap: () {
                      if (widget.previewTime != null) return;
                      _playBegin();
                      _playEnd(true);
                    },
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

class _GlassPlaylistFolderPainter extends CustomPainter {
  _GlassPlaylistFolderPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final _GlassPlaylistFolderState state;

  Rect playRect = Rect.zero;
  final _base = Matrix4.identity();
  final _m = Matrix4.identity();
  final _inv = Matrix4.identity();
  static final _persp = Matrix4.identity()..setEntry(3, 2, -1 / 760);
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _glow = Paint();
  final _frost = Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 14,
      sigmaY: 14,
      tileMode: TileMode.decal,
    );
  final _cursorGlow = Paint()
    ..color = rgb(0x3dff7a, .4)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  Object? _glowKey;

  static const _flapRect = Rect.fromLTWH(-134, -38, 268, 140);
  static final _flap = RRect.fromRectAndRadius(
    _flapRect,
    const Radius.circular(22),
  );
  static final _backPath = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-128, -84, 256, 184),
        const Radius.circular(20),
      ),
    )
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-128, -102, 100, 40),
        const Radius.circular(14),
      ),
    );
  static final _backFill = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(0, -102),
      const Offset(0, 100),
      [rgb(0x2f9a4a, .92), rgb(0x16602b, .92), rgb(0x0b3a19, .92)],
      const [0, .5, 1],
    );
  static final _backStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..color = rgb(0xaaffbe, .35);
  static final _tint = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(66 - 200, 162 - 200),
      const Offset(226.8 - 200, 302 - 200),
      [rgb(0x6eeb87, .42), rgb(0x28aa50, .5), rgb(0x146e32, .62)],
      const [0, .5, 1],
    );
  static final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..shader = ui.Gradient.linear(
      const Offset(0, -38),
      const Offset(0, 102),
      [rgb(0xdcffe1, .75), rgb(0x78e696, .25), rgb(0xa0ffb4, .5)],
      const [0, .5, 1],
    );
  static final _bandColors = [
    rgb(0xFFFFFF, 0),
    rgb(0xe6ffeb, .28),
    rgb(0xFFFFFF, 0),
  ];
  static const _bandStops = [0.0, .5, 1.0];
  final _band = Paint();
  static final _cursorPath = Path()
    ..moveTo(0, 0)
    ..lineTo(56, 26)
    ..quadraticBezierTo(60, 28, 56, 31)
    ..lineTo(31, 38)
    ..lineTo(22, 62)
    ..quadraticBezierTo(19, 66, 17, 61)
    ..close();
  static final _cursorFill = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(50, 60),
      [rgb(0xb6ffc8), rgb(0x43d96c), rgb(0x1b8d3c)],
      const [0, .5, 1],
    );
  static final _cursorStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..color = rgb(0xe6ffec, .7);

  static const _fan = [
    [-54.0, -70.0, -12.0, -18.0],
    [-18.0, -24.0, -4.0, -6.0],
    [18.0, 24.0, 4.0, 7.0],
    [52.0, 70.0, 11.0, 19.0],
  ];

  static double _lh(double size) => size * 1.1934;

  static TextStyle _sys(
    double size,
    Color color, {
    FontWeight weight = FontWeight.w400,
    double tracking = 0,
  }) => typeStyle(size, color, weight: weight, kerning: tracking);

  static final _playLabel = _sys(16, rgb(0x04170a), weight: FontWeight.w700);

  /// Lays out the Play button (and the text block above it) for the current size.
  Rect layoutPlay(_GlassPlaylistFolderState s) {
    final label = textPainter('▶  Play all', _playLabel);
    final bottom = s.size.height - s.bottom - 28;
    return playRect = Rect.fromLTWH(24, bottom - 50, label.width + 52, 50);
  }

  void _setBase(_GlassPlaylistFolderState s) {
    _base
      ..setIdentity()
      ..translateByDouble(s.cx, s.cy, 0, 1)
      ..multiply(_persp)
      ..rotateY(-20 * math.pi / 180)
      ..rotateX(12 * math.pi / 180)
      ..scaleByDouble(1.14, 1.14, 1, 1);
  }

  void _setFlap(double open) {
    _m
      ..setFrom(_base)
      ..translateByDouble(0, 102, 8, 1)
      ..rotateX(-open * 50 * math.pi / 180)
      ..translateByDouble(0, -102, 0, 1);
  }

  void _background(Canvas canvas, Size size, GlassPlaylistFolderFrame f) {
    final s = state;
    _fill.color = rgb(_bg);
    canvas.drawRect(Offset.zero & size, _fill);
    final gk = (s.cx, s.top);
    if (_glowKey != gk) {
      _glow.shader = ui.Gradient.radial(
        Offset(s.cx, s.top + 198),
        320,
        [rgb(0x28aa46, .62), rgb(0x145a28, .25), rgb(0x05140a, 0)],
        const [0, .45, 1],
      );
      _glowKey = gk;
    }
    _glow.color = Color.fromRGBO(0, 0, 0, .75 + .25 * _M.clamp(f.s.open));
    canvas.drawRect(Offset.zero & size, _glow);

    // The folder's back panel, 16 pt behind.
    _m
      ..setFrom(_base)
      ..translateByDouble(0, 0, -16, 1);
    canvas.save();
    canvas.transform(_m.storage);
    canvas.drawPath(_backPath, _backFill);
    canvas.drawPath(_backPath, _backStroke);
    canvas.restore();

    final covers = GlassPlaylistFolderResources.covers;
    if (covers == null) return;
    for (var i = 0; i < 4; i++) {
      final fan = _fan[i];
      final k = f.s.covers[i];
      final lift = f.s.hovered == i ? f.s.lift : 0.0;
      final bob =
          math.sin(2 * math.pi * 2 * f.t / 8 + i * 1.3) * 2.5 * _M.clamp(k);
      final sc = 1 + lift * .06;
      _m
        ..setFrom(_base)
        ..translateByDouble(0, 0, -9 + i * 2 + lift * 40, 1)
        ..translateByDouble(
          _M.mix(fan[0], fan[1], k),
          _M.mix(-32, -116, k) + bob - lift * 16,
          0,
          1,
        )
        ..rotateZ(_M.mix(fan[2], fan[3], k) * math.pi / 180)
        ..scaleByDouble(sc, sc, 1, 1);
      canvas.save();
      canvas.transform(_m.storage);
      final img = covers[i];
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        _coverBox,
        _image,
      );
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = state, f = s.frame;
    _setBase(s);
    _background(canvas, size, f);

    // The frosted front: the backdrop unprojected to the flap's plane, blurred there, clipped.
    _setFlap(f.s.open);
    _inv.copyInverse(_m);
    canvas.save();
    canvas.transform(_m.storage);
    canvas.clipRRect(_flap);
    canvas.saveLayer(_flapRect.inflate(44), _frost);
    canvas.transform(_inv.storage);
    _background(canvas, size, f);
    canvas.restore();
    canvas.restore();

    // Tint, the light band, the rim and the mark, on the flap.
    _setFlap(f.s.open);
    canvas.save();
    canvas.transform(_m.storage);
    canvas.drawRRect(_flap, _tint);
    final by = _M.mix(-78, 102, _M.clamp(f.s.open));
    _band.shader = ui.Gradient.linear(
      Offset(-134, by),
      Offset(-64, by + 120),
      _bandColors,
      _bandStops,
    );
    canvas.drawRRect(_flap, _band);
    canvas.drawRRect(_flap, _rim);
    _fill.color = rgb(0x0f3b1d);
    canvas.drawCircle(const Offset(-100, 66), 15, _fill);
    _stroke
      ..color = rgb(0x7df59b)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 3; k++) {
      final r = 4.0 + k * 4;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(-104, 66), radius: r),
        -50 * math.pi / 180,
        100 * math.pi / 180,
        false,
        _stroke,
      );
    }
    canvas.restore();

    // The cursor and its click ripple.
    final (x, y, press) = glassPlaylistFolderCursor(f.t, s.cx, s.cy);
    if (!f.dragging) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(1 - press * .16);
      canvas.rotate(-8 * math.pi / 180);
      canvas.drawPath(_cursorPath, _cursorGlow);
      canvas.drawPath(_cursorPath, _cursorFill);
      canvas.drawPath(_cursorPath, _cursorStroke);
      canvas.restore();
    }
    final rp = _M.seg(f.t, 2, 2.45);
    if (rp > 0 && rp < 1) {
      _stroke
        ..strokeWidth = 1.6
        ..color = rgb(0x8dffb0, .7 * (1 - rp));
      canvas.drawCircle(Offset(s.cx + 40, s.cy + 50), 8 + rp * 34, _stroke);
    }

    _text(canvas, size, f);
  }

  void _text(Canvas canvas, Size size, GlassPlaylistFolderFrame f) {
    final s = state;
    // Header row, first baselines aligned.
    final library = textPainter(
      'Library',
      _sys(30, const Color(0xFFFFFFFF), weight: FontWeight.w700, tracking: -.6),
    );
    final base = s.top + 12 + 30 * .952;
    paintBaseline(canvas, library, 20, base);
    paintBaseline(
      canvas,
      textPainter(
        'Folders',
        _sys(15, rgb(0xc8ffd7, .6), weight: FontWeight.w500),
      ),
      size.width - 20,
      base,
      anchor: 1,
    );

    // The folder's text block and Play, dimmed and nudged as it opens.
    final open = _M.clamp(f.s.open);
    final play = layoutPlay(s);
    final dy = open * 6;
    final y3 = play.top - 20 - _lh(15);
    final y2 = y3 - 4 - _lh(30);
    final y1 = y2 - 6 - _lh(12);
    paintGroup(
      canvas,
      Rect.fromLTRB(0, y1 - 8, size.width, play.bottom + 16),
      1 - open * .15,
      () {
        canvas.save();
        canvas.translate(0, dy);
        void line(TextPainter p, double y, double h) =>
            p.paint(canvas, Offset(24, y + (h - p.height) / 2));
        line(
          textPainter(
            'FOLDER · 4 PLAYLISTS',
            _sys(12, rgb(0x96ffb4, .7), weight: FontWeight.w600, tracking: 1.6),
          ),
          y1,
          _lh(12),
        );
        line(
          textPainter(
            'Late Night Drive',
            _sys(
              30,
              const Color(0xFFFFFFFF),
              weight: FontWeight.w700,
              tracking: -.6,
            ),
          ),
          y2,
          _lh(30),
        );
        line(
          textPainter(
            '96 songs · 5 h 12 min · updated today',
            _sys(15, rgb(0xFFFFFF, .55)),
          ),
          y3,
          _lh(15),
        );
        final c = play.center;
        canvas.translate(c.dx, c.dy);
        canvas.scale(1 - f.press * .04);
        canvas.translate(-c.dx, -c.dy);
        _fill.color = rgb(0x4ce07a);
        canvas.drawRRect(
          RRect.fromRectAndRadius(play, const Radius.circular(25)),
          _fill,
        );
        final label = textPainter('▶  Play all', _playLabel);
        label.paint(canvas, c - Offset(label.width / 2, label.height / 2));
        canvas.restore();
      },
    );
  }

  @override
  bool shouldRepaint(_GlassPlaylistFolderPainter old) => false;
}
