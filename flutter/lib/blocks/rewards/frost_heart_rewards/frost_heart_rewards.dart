import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'gem.dart';
import 'motion.dart';
import 'page.dart';

typedef _M = FrostHeartRewardsMotion;
typedef _T = FhrTheme;

/// The artwork, the cut gem's planes, the two shaders and the page's rays, loaded once.
abstract final class FrostHeartRewardsResources {
  static const _dir = 'lib/blocks/rewards/frost_heart_rewards';
  static ui.FragmentProgram? gemProgram, causticProgram;
  static ui.Image? bear, hug, heart, paw, frontPaw, rays;
  static FrostHeartRewardsGem? gem;
  static Future<void>? _loading;
  static bool get ready => rays != null;
  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name.webp');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }

  static Future<void> _load() async {
    gemProgram = await ui.FragmentProgram.fromAsset('$_dir/gem.frag');
    causticProgram = await ui.FragmentProgram.fromAsset('$_dir/caustic.frag');
    bear = await _image('bear');
    hug = await _image('bear-hug');
    heart = await _image('heart');
    paw = await _image('paw');
    frontPaw = await _image('front-paw');
    gem = FrostHeartRewardsGem(
      await rootBundle.loadString('$_dir/assets/atelier-gem.json'),
    );
    final r = FrostHeartRewardsPage.rays(1.5);
    final buffer = await ui.ImmutableBuffer.fromUint8List(
      Uint8List.fromList(r.pixels),
    );
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: r.w,
      height: r.h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    rays = (await codec.getNextFrame()).image;
  }
}

/// A loyalty screen of the invented brand lumi: a pink jelly bear hugs a frosted glass heart above
/// the points. Claimed daily UPs fly up as pearls; at the level's points the frost is breathed on
/// and laser-cut into a brilliant, the pieces part and lock back, the bear turns amethyst and the
/// metal level tag flips to Level 4. Rest a finger on the heart to breathe on the frost, hold to
/// polish, drag to turn the gem, tap the bear for a jelly bounce, tap a chip to claim it.
class FrostHeartRewards extends StatefulWidget {
  const FrostHeartRewards({super.key, this.autoPlay = false, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [FrostHeartRewardsMotion.loop]).
  final double? previewTime;

  @override
  State<FrostHeartRewards> createState() => _FrostHeartRewardsState();
}

class _FrostHeartRewardsState extends State<FrostHeartRewards>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late FrostHeartRewardsDriver driver = _driver();
  late final _painter = _FhrPainter(this, _repaint);
  int? _pointer;
  Offset _down = Offset.zero;
  bool _hero = false;
  int _chip = -1;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);
  double topInset = 0;

  bool get previewing => widget.previewTime != null;

  FrostHeartRewardsDriver _driver() {
    final d = FrostHeartRewardsDriver(widget.autoPlay, reducedMotion);
    d.cue = (name) {
      if (name == 'snap' || name == 'level' || name == 'cutComplete') {
        HapticFeedback.mediumImpact();
      } else if (name == 'impact' || name.startsWith('claim')) {
        HapticFeedback.lightImpact();
      }
    };
    return d;
  }

  double get scale => (context.size?.width ?? 402) / 402;
  double get offsetY => math.max(0, topInset - 70 * scale);

  @override
  void initState() {
    super.initState();
    if (!FrostHeartRewardsResources.ready) {
      FrostHeartRewardsResources.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(FrostHeartRewards old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) driver = _driver();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reduced = reduced;
    driver.computeScene();
    _repaint.value++;
  }

  @override
  bool get moving => !previewing && driver.running;

  @override
  void onTick(double now, double dt) {
    driver.step(math.min(dt, .05));
    _repaint.value++;
  }

  Offset _design(Offset p) => Offset(p.dx / scale, (p.dy - offsetY) / scale);

  void _pointerDown(PointerDownEvent e) {
    if (previewing || _pointer != null || !FrostHeartRewardsResources.ready)
      return;
    final p = _design(e.localPosition);
    _hero = p.dx >= 44 && p.dx <= 369 && p.dy >= 130 && p.dy <= 389;
    _chip = -1;
    for (var i = 0; i < 7; i++) {
      final b = _T.chips[i].body;
      if (p.dx >= b.x &&
          p.dx <= b.x + b.w &&
          p.dy >= b.y - 4 &&
          p.dy <= b.y + 40)
        _chip = i;
    }
    if (!_hero && _chip < 2) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    if (_hero) driver.down(p.dx, p.dy);
    wake();
    _repaint.value++;
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    if (_hero) {
      final p = _design(e.localPosition);
      final d = (e.localPosition - _down) / scale;
      driver.move(p.dx, p.dy, d.dx, d.dy);
      _repaint.value++;
    }
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final cancelled = e is! PointerUpEvent;
    if (_hero) {
      driver.up(
        cancelled ? 0 : _velocity.getVelocity().pixelsPerSecond.dx / scale,
        cancelled,
      );
    } else if (!cancelled && (e.localPosition - _down).distance / scale < 12) {
      driver.claim(_chip - 2);
    }
    wake();
    _repaint.value++;
    setState(() {});
  }

  void _act(void Function() action) {
    action();
    wake();
    _repaint.value++;
    setState(() {});
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    topInset = MediaQuery.paddingOf(context).top;
    final preview = widget.previewTime;
    if (preview != null) driver.preview(preview);
    final s = driver.scene;
    final balance = s.balance.round();
    return ColoredBox(
      color: const Color(_T.background),
      child: LayoutBuilder(
        builder: (context, box) {
          final k = box.maxWidth / 402;
          final oy = math.max(0.0, topInset - 70 * k);
          Widget place(double x, double y, double w, double h, Widget child) =>
              Positioned(
                left: x * k,
                top: y * k + oy,
                width: w * k,
                height: h * k,
                child: child,
              );
          return Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerUp,
                onPointerCancel: _pointerUp,
                child: CustomPaint(painter: _painter, size: Size.infinite),
              ),
              place(
                160,
                75,
                90,
                22,
                Semantics(
                  header: true,
                  label: 'my lumi',
                  child: const SizedBox.expand(),
                ),
              ),
              place(
                95,
                225,
                208,
                142,
                Semantics(
                  image: true,
                  label:
                      'Frosted crystal heart. Rest a finger to breathe through the frost; hold to polish; drag to turn the gem.',
                  customSemanticsActions: previewing
                      ? null
                      : {
                          const CustomSemanticsAction(
                            label: 'Reveal the next level',
                          ): () =>
                              _act(driver.reveal),
                        },
                  child: const SizedBox.expand(),
                ),
              ),
              place(
                95,
                147,
                160,
                76,
                Semantics(
                  image: true,
                  label: 'Pink jelly bear. Tap for a jelly bounce.',
                  customSemanticsActions: previewing
                      ? null
                      : {
                          const CustomSemanticsAction(
                            label: 'Bounce the bear',
                          ): () =>
                              _act(driver.bounceBear),
                        },
                  child: const SizedBox.expand(),
                ),
              ),
              place(
                17,
                402,
                170,
                44,
                Semantics(
                  liveRegion: true,
                  label:
                      '${balance ~/ 1000},${(balance % 1000).toString().padLeft(3, '0')} points. Level ${s.level}.',
                  child: const SizedBox.expand(),
                ),
              ),
              place(
                16,
                479,
                170,
                16,
                Semantics(
                  header: true,
                  label: 'UPs every day!',
                  child: const SizedBox.expand(),
                ),
              ),
              for (var i = 0; i < 7; i++)
                place(
                  _T.chips[i].body.x,
                  _T.chips[i].body.y - 4,
                  _T.chips[i].body.w,
                  44,
                  Semantics(
                    container: true,
                    button: i >= 2,
                    enabled: i >= 2 ? !driver.claimed(i) : null,
                    label: i < 2
                        ? '${_T.chips[i].value} UPs, already claimed'
                        : 'Claim ${_T.chips[i].value} UPs',
                    onTap: i < 2 || previewing || driver.claimed(i)
                        ? null
                        : () => _act(() => driver.claim(i - 2)),
                    child: const SizedBox.expand(),
                  ),
                ),
              place(
                15,
                647,
                373,
                127,
                Semantics(
                  label:
                      "All. Deals. Pharmacy. Beauty. Discover more at lumi: sportswear essentials. Plus 200 UPs. See what's in our latest collection and choose a new favourite. 2 hours 58 minutes.",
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

class _FhrPainter extends CustomPainter {
  _FhrPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _FrostHeartRewardsState s;

  final type = FhrType();
  late final page = FrostHeartRewardsPage(type);
  ui.Picture? _page;

  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _fill = Paint();
  final _add = Paint()..blendMode = BlendMode.plus;
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _mask = Paint()..blendMode = BlendMode.dstIn;
  final _layer = Paint();
  final _xf = Float32List(36 * 4);
  final _ages = List<double>.filled(7, 0),
      _restAges = List<double>.filled(7, 0);
  ui.FragmentShader? _gem, _caustic;

  static final _filters = <List<double>, ColorFilter>{};
  static ColorFilter _filter(List<double> m) =>
      _filters[m] ??= _T.colorFilter(m);
  static final _levels = <List<double>, List<double>>{};
  static List<double> _level(List<double> m) =>
      _levels[m] ??= _T.compose(_T.amethyst, m);

  static Color _argb(double a, double r, double g, double b) => Color.fromARGB(
    (a.clamp(0.0, 1.0) * 255).round(),
    (r.clamp(0.0, 1.0) * 255).round(),
    (g.clamp(0.0, 1.0) * 255).round(),
    (b.clamp(0.0, 1.0) * 255).round(),
  );

  static final _pearl = ui.Gradient.radial(
    Offset.zero,
    1,
    [
      for (var k = 0; k < 6; k++)
        _argb(math.exp(-math.pow(k / 5, 2) * 4.8), 1, .91, .95),
    ],
    [for (var k = 0; k < 6; k++) k / 5],
  );
  static final _soft = ui.Gradient.radial(
    Offset.zero,
    1,
    [
      for (var k = 0; k < 6; k++)
        _argb(math.exp(-math.pow(k / 5, 2) * 3.2), 1, 1, 1),
    ],
    [for (var k = 0; k < 6; k++) k / 5],
  );
  static ui.Gradient _oval(int rgb, double core) => ui.Gradient.radial(
    Offset.zero,
    1,
    [Color(0xFF000000 | rgb), Color(0xD9000000 | rgb), Color(rgb)],
    [0, core, 1],
  );
  static final _lamp = _oval(0xEBC9DD, .69), _mist = _oval(0xB8BED4, .6);
  static final _floors = <(double, double), ui.Gradient>{};
  static ui.Gradient _floor(
    double y,
    double fade,
  ) => _floors[(y, fade)] ??= ui.Gradient.linear(
    Offset(0, y),
    Offset(0, y + fade),
    [for (var k = 0; k < 6; k++) _argb(1 - _M.smooth(0, 1, k / 5), 1, 1, 1)],
    [for (var k = 0; k < 6; k++) k / 5],
  );
  static final _vignette = ui.Gradient.radial(
    Offset.zero,
    245 * 1.08,
    [
      for (var k = 0; k < 6; k++)
        _argb(_M.smooth(.28, 1.08, 1.08 * k / 5) * .25, 0, 0, 0),
    ],
    [for (var k = 0; k < 6; k++) k / 5],
  );
  static final _warm = ui.Gradient.linear(
    const Offset(0, 78),
    const Offset(0, 442),
    [
      const Color(0x00000000),
      _argb(.055, 1, .955, .865),
      _argb(.055, 1, .955, .865),
      const Color(0x00000000),
    ],
    [0, (142 - 78) / (442 - 78), (300 - 78) / (442 - 78), 1],
  );
  static final _bandEdges = ui.Gradient.linear(
    const Offset(0, 96),
    const Offset(0, 486),
    const [
      Color(0x00FFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0x00FFFFFF),
    ],
    [0, 34 / 390, 299 / 390, 1],
  );
  static final _cones = [
    for (final k in [.52, 1.0])
      Path()
        ..moveTo(174 - (28 + 2 * .47) * k, 78)
        ..lineTo(174 + (28 + 2 * .47) * k, 78)
        ..lineTo(174 + (28 + 366 * .47) * k, 442)
        ..lineTo(174 - (28 + 366 * .47) * k, 442)
        ..close(),
  ];
  static final _wink = fhrPath('M193 183 Q200 189 207 182');
  static final _badge = fhrPath(_T.badge);
  static final _badgeBaseline = fhrPath(
    _T.badgeBaseline,
  ).computeMetrics().first;
  static final _badgeHighlight = fhrPath(
    _T.badgeHighlight,
  ).computeMetrics().first;
  static final _pawClip = Path()
    ..addOval(
      Rect.fromCircle(center: const Offset(286.5, 208.5), radius: 21.5),
    );

  // The slab's fixed shaders.
  static const _slab = _T.slab;
  static final _slabBase = ui.Gradient.linear(
    Offset(_slab.cx, _slab.y),
    Offset(_slab.cx, _slab.y + _slab.h + 6),
    const [Color(0xFFF9B9ED), Color(0xFFDE2DC7), Color(0xFF76196F)],
    const [0, .5, 1],
  );
  static final _slabFace = ui.Gradient.linear(
    Offset(_slab.cx, _slab.y),
    Offset(_slab.cx, _slab.y + _slab.h),
    [
      for (var k = 0; k < 5; k++)
        () {
          final v = math.pow(k / 4, .9).toDouble();
          return _argb(
            1,
            _M.mix(1, .68, v),
            _M.mix(.085, .025, v),
            _M.mix(.84, .62, v),
          );
        }(),
    ],
    [for (var k = 0; k < 5; k++) k / 4],
  );
  static final _slabRim = ui.Gradient.linear(
    Offset(_slab.cx, _slab.y),
    Offset(_slab.cx, _slab.y + _slab.h),
    [
      _argb(.6, .94, .78, .91),
      _argb(.45, .94, .78, .91),
      _argb(.1, .94, .78, .91),
    ],
    [0, .3, .62],
  );
  static final _slabShine = ui.Gradient.linear(
    const Offset(0, 248),
    const Offset(0, 276),
    [
      const Color(0x00000000),
      _argb(1, .13, .075, .115),
      const Color(0x00000000),
    ],
    [0, .5, 1],
  );
  static final _slabShape = RRect.fromRectAndRadius(
    _slab.rect,
    const Radius.circular(38),
  );

  late final _lumi = () {
    TextPainter make(Paint? fg, Color? color) => TextPainter(
      text: TextSpan(
        text: 'lumi',
        style: FhrType.style(
          const FhrFont(47, 3, 0),
          0xFFFFFFFF,
        ).copyWith(color: fg == null ? color : null, foreground: fg),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final shade = make(null, const Color(0xCC6F256D));
    final base = shade.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final tx = _slab.cx - shade.width / 2, ty = _slab.y + _slab.h * .7;
    final top = make(
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, base - 36 + .5),
          Offset(0, base + 1 + .5),
          const [Color(0xFFFFFFFF), Color(0xFFFDF3FF), Color(0xFFD6BDD8)],
          [0, .55, 1],
        ),
      null,
    );
    return (shade, make(null, const Color(0xFFB77AAD)), top, tx, ty - base);
  }();

  // Level tag glyphs, laid one by one along the badge's curve.
  final _glyphs = <(String, int), (TextPainter, double)>{};

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      _fill..color = const Color(_T.background),
    );
    if (!FrostHeartRewardsResources.ready) return;
    final d = s.driver;
    final sc = d.scene;
    final scale = size.width / 402;
    final reduced = s.reducedMotion;
    final dpr =
        ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3;
    canvas.save();
    canvas.translate(0, s.offsetY);
    canvas.scale(scale);
    final rays = FrostHeartRewardsResources.rays!;
    canvas.drawImageRect(
      rays,
      Rect.fromLTWH(0, 0, rays.width.toDouble(), rays.height.toDouble()),
      const Rect.fromLTWH(0, 0, 402, 540),
      _image,
    );
    final keep = 1 - sc.reset;
    final tiltX = d.tiltX, tiltY = d.tiltY;
    final hx = tiltX * keep, hy = tiltY * keep;
    final open = _M.clamp(sc.display) * keep;
    final hue = sc.hue * keep;
    final jelly = reduced ? 0.0 : d.jelly * keep;
    canvas.save();
    canvas.translate(hx, hy);
    _heroBack(canvas, sc, open, hue, jelly, keep, reduced);
    canvas.restore();
    _crystal(canvas, d, sc, scale * dpr, keep, tiltX, tiltY, reduced);
    canvas.save();
    canvas.translate(hx, hy);
    _heroFront(canvas, sc, open, hue, keep, reduced);
    canvas.restore();
    _sprite(
      canvas,
      FrostHeartRewardsResources.frontPaw!,
      _T.frontPaw,
      _T.pawMatrix,
      hue,
      reduced,
    );
    _slabDraw(canvas, sc, keep);
    final light = sc.spotlight * keep;
    if (light > 0) _spotlight(canvas, light);
    _tag(canvas, sc, keep, light, hue, reduced);
    canvas.drawPicture(_page ??= page.record());
    // The counters: the live scene and, during the return, the resting one fading in over it.
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(0, 380, 402, 568));
    for (var i = 0; i < 7; i++) {
      _ages[i] = d.chipAge(i, sc, true);
    }
    page.drawState(canvas, sc, _ages, reduced, 1 - sc.reset);
    if (sc.reset > 0) {
      final rest = d.restScene;
      for (var i = 0; i < 7; i++) {
        _restAges[i] = d.chipAge(i, rest, false);
      }
      page.drawState(canvas, rest, _restAges, reduced, sc.reset);
    }
    canvas.restore();
    canvas.restore();
  }

  // ----- Sprites: colour matrices composed, never nested; masks applied inside one layer. -----

  static Rect _bounds((double, double, double, double, double) sp) {
    final (x, y, w, h, rot) = sp;
    final a = rot * math.pi / 180;
    final cs = math.cos(a).abs(), sn = math.sin(a).abs();
    final bw = w * cs + h * sn + 24, bh = w * sn + h * cs + 24;
    return Rect.fromCenter(
      center: Offset(x + w / 2, y + h / 2),
      width: bw,
      height: bh,
    );
  }

  void _drawSprite(
    Canvas c,
    ui.Image img,
    (double, double, double, double, double) sp,
    List<double> m, [
    double alpha = 1,
  ]) {
    final (x, y, w, h, rot) = sp;
    _image
      ..colorFilter = _filter(m)
      ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0));
    c.save();
    c.translate(x + w / 2, y + h / 2);
    c.rotate(rot * math.pi / 180);
    c.translate(-(x + w / 2), -(y + h / 2));
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(x, y, w, h),
      _image,
    );
    c.restore();
    _image
      ..colorFilter = null
      ..color = const Color(0xFF000000);
  }

  /// The level colour arrives as a soft front growing out of the gem.
  void _sprite(
    Canvas c,
    ui.Image img,
    (double, double, double, double, double) sp,
    List<double> m,
    double hue,
    bool reduced,
  ) {
    final lvl = _level(m);
    if (reduced) {
      _drawSprite(c, img, sp, m);
      if (hue > 0) _drawSprite(c, img, sp, lvl, hue);
    } else if (hue >= 1) {
      _drawSprite(c, img, sp, lvl);
    } else if (hue <= 0) {
      _drawSprite(c, img, sp, m);
    } else {
      _drawSprite(c, img, sp, m);
      final radius = _M.mix(-24, 230, hue), outer = radius + 18;
      if (outer <= 0) return;
      final b = _bounds(sp);
      c.saveLayer(b, _layer..color = const Color(0xFF000000));
      _drawSprite(c, img, sp, lvl);
      final inner = math.max(0.0, radius - 18);
      _mask.shader = ui.Gradient.radial(
        const Offset(175, 278),
        outer,
        [
          for (var k = 0; k < 6; k++)
            _argb(
              1 -
                  _M.smooth(
                    radius - 18,
                    radius + 18,
                    _M.mix(inner, outer, k / 5),
                  ),
              1,
              1,
              1,
            ),
        ],
        [for (var k = 0; k < 6; k++) _M.mix(inner, outer, k / 5) / outer],
      );
      c.drawRect(b, _mask);
      _mask.shader = null;
      c.restore();
    }
  }

  void _floorMask(Canvas c, Rect b, double y, double fade) {
    _mask.shader = _floor(y, fade);
    c.drawRect(b, _mask);
    _mask.shader = null;
  }

  void _heroBack(
    Canvas c,
    FrostHeartScene s,
    double open,
    double hue,
    double jelly,
    double keep,
    bool reduced,
  ) {
    if (open > 0) _ellipse(c, 177, 282, 141, 111, _lamp, .15 * open);
    c.save();
    c.translate(175, 245);
    c.scale(1 - .03 * jelly, 1 + .015 * jelly);
    c.translate(-175, -245);
    final b = _bounds(_T.bear);
    if (open < 1) {
      c.saveLayer(b, _layer..color = Color.fromRGBO(0, 0, 0, 1 - open));
      _sprite(
        c,
        FrostHeartRewardsResources.bear!,
        _T.bear,
        _T.bearMatrix,
        hue,
        reduced,
      );
      _floorMask(c, b, 292, 40);
      c.restore();
    }
    if (open > 0) {
      c.saveLayer(b, _layer..color = Color.fromRGBO(0, 0, 0, open));
      _sprite(
        c,
        FrostHeartRewardsResources.hug!,
        _T.bear,
        _T.bearMatrix,
        hue,
        reduced,
      );
      _floorMask(c, b, 310, 40);
      c.restore();
    }
    final wink = jelly.abs() * keep;
    if (wink > .01) {
      _line
        ..shader = null
        ..color = const Color(0xFF6E3B73).withValues(alpha: math.min(1, wink))
        ..strokeWidth = 2.6;
      c.drawPath(_wink, _line);
    }
    c.restore();
    // The original frost raster is the heart's skin until the last facet has cleared.
    final frostHalo = 1 - _M.ease(_M.seg(s.t, 3.8, 3.9));
    final heartAlpha = math.max(frostHalo, s.reset);
    if (heartAlpha > 0) {
      const hb = Rect.fromLTRB(35, 160, 330, 405);
      c.saveLayer(
        hb,
        _layer..color = Color.fromRGBO(0, 0, 0, heartAlpha.clamp(0.0, 1.0)),
      );
      _drawSprite(c, FrostHeartRewardsResources.heart!, _T.heart, _T.identity);
      _floorMask(c, hb, 306, 62);
      c.restore();
    }
    final progress = _M.clamp((s.balance - 1650) / 75);
    final progressAlpha =
        .2 *
        progress *
        math.sin(math.min(1, progress * 3) * math.pi / 2) *
        (1 - s.cut) *
        keep;
    if (progressAlpha > .001) {
      _line
        ..shader = null
        ..color = const Color(0xFFE3E1F7).withValues(alpha: progressAlpha)
        ..strokeWidth = .75;
      c.drawArc(
        const Rect.fromLTRB(49, 175, 301, 381),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        _line,
      );
    }
  }

  void _heroFront(
    Canvas c,
    FrostHeartScene s,
    double open,
    double hue,
    double keep,
    bool reduced,
  ) {
    if (open < 1) {
      c.save();
      c.translate(257, 217);
      c.rotate(open * .13);
      c.translate(-257, -217);
      c.clipPath(_pawClip);
      c.saveLayer(
        _bounds(_T.raisedPaw),
        _layer..color = Color.fromRGBO(0, 0, 0, 1 - open),
      );
      _sprite(
        c,
        FrostHeartRewardsResources.paw!,
        _T.raisedPaw,
        _T.identity,
        hue,
        reduced,
      );
      c.restore();
      c.restore();
    }
    final mist = .62 * (1 - s.cut * keep);
    if (mist > .001) _ellipse(c, 182, 348.5, 111, 47.5, _mist, mist);
    final gem = s.gem * keep;
    if (gem > 0 && !reduced) {
      final sh = _caustic ??= FrostHeartRewardsResources.causticProgram!
          .fragmentShader();
      sh
        ..setFloat(0, s.t)
        ..setFloat(1, gem)
        ..setFloat(2, open)
        ..setFloat(3, s.polish * keep);
      _add.shader = sh;
      c.drawRect(const Rect.fromLTRB(42, 285, 328, 393), _add);
      _add.shader = null;
    }
  }

  /// A soft oval: a radial gradient stretched to the ellipse.
  void _ellipse(
    Canvas c,
    double cx,
    double cy,
    double rx,
    double ry,
    ui.Gradient shader,
    double alpha,
  ) {
    c.save();
    c.translate(cx, cy);
    c.scale(rx, ry);
    _fill
      ..shader = shader
      ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0));
    c.drawCircle(Offset.zero, 1, _fill);
    _fill
      ..shader = null
      ..color = const Color(0xFF000000);
    c.restore();
  }

  // ----- The crystal: the ray-traced gem, then pearls, caustic spots, core rays and flares. -----

  void _crystal(
    Canvas c,
    FrostHeartRewardsDriver d,
    FrostHeartScene s,
    double pixels,
    double keep,
    double tiltX,
    double tiltY,
    bool reduced,
  ) {
    final pitch = tiltY / 8 * .25;
    final yaw = _M.clamp(d.ring + tiltX / 8 * .18, -.61, .61);
    final visible =
        keep > 0 && (s.t >= 2.1 || s.breath > .0001 || (reduced && s.gem > 0));
    final gem = FrostHeartRewardsResources.gem!;
    if (visible) {
      final sh = _gem ??= _gemShader(gem);
      gem.transforms(pitch, yaw, s.t, s.display, _xf);
      for (var i = 0; i < 144; i++) {
        sh.setFloat(740 + i, _xf[i]);
      }
      final completion = reduced
          ? 0.0
          : (1 - math.pow(1 - _M.seg(s.t, 3.8, 3.92), 3)) *
                math.pow(1 - _M.seg(s.t, 3.92, 4.22), 3) *
                .30;
      final assembled = _M.assembled(s.t, s.display);
      const u = 884;
      for (final (i, v) in [
        s.t,
        s.gem,
        s.display,
        s.spotlight,
        s.reset,
        s.polish,
        s.hue,
        reduced ? 1.0 : 0.0,
        pitch,
        yaw,
        tiltX,
        tiltY,
        s.polishX,
        s.breath,
        s.breathX,
        s.breathY,
        s.core,
        assembled ? 1.0 : 0.0,
        pixels,
        completion.toDouble(),
      ].indexed) {
        sh.setFloat(u + i, v);
      }
      _fill.shader = sh;
      c.drawRect(const Rect.fromLTRB(20, 143, 333, 403), _fill);
      _fill.shader = null;
    }
    if (reduced) return;
    _pearls(c, s, d, keep);
    final gemLight = s.gem * keep;
    if (gemLight <= 0) return;
    _causticSpots(c, gem, pitch, yaw, gemLight * s.spotlight);
    _coreRays(c, gem, s, keep);
    _flares(c, s, pitch, yaw, keep, tiltX, tiltY);
  }

  /// The gem's fixed inputs: the sampled page and sprites (with their rects) and the planes.
  ui.FragmentShader _gemShader(FrostHeartRewardsGem gem) {
    final r = FrostHeartRewardsResources.gemProgram!.fragmentShader();
    var i = 0;
    void put(double v) => r.setFloat(i++, v);
    for (final v in const [0.0, 0.0, 402.0, 540.0]) {
      put(v);
    }
    for (final sp in [_T.bear, _T.bear, _T.heart]) {
      put(sp.$1);
      put(sp.$2);
      put(sp.$3);
      put(sp.$4);
    }
    for (final list in [gem.ext, gem.rad, gem.grp]) {
      for (final v in list) {
        put(v);
      }
    }
    assert(i == 740);
    r
      ..setImageSampler(
        0,
        FrostHeartRewardsResources.rays!,
        filterQuality: FilterQuality.low,
      )
      ..setImageSampler(
        1,
        FrostHeartRewardsResources.bear!,
        filterQuality: FilterQuality.low,
      )
      ..setImageSampler(
        2,
        FrostHeartRewardsResources.hug!,
        filterQuality: FilterQuality.low,
      )
      ..setImageSampler(
        3,
        FrostHeartRewardsResources.heart!,
        filterQuality: FilterQuality.low,
      );
    return r;
  }

  /// Claim pearls rise from a chip to the heart along a quadratic arc, with an eight-step tail.
  void _pearls(
    Canvas c,
    FrostHeartScene s,
    FrostHeartRewardsDriver d,
    double keep,
  ) {
    _fill.shader = _pearl;
    for (var i = 0; i < 5; i++) {
      final age = d.pearlAge(i, s);
      if (age <= 0 || age >= .65) continue;
      final u = _M.inOutCubic(_M.seg(age, 0, .65));
      final sx = 147.5 + i * 54, sy = 511.0, cx = sx - 25, cy = 350.0;
      for (var tail = 0; tail < 8; tail++) {
        final q = math.max(0.0, u - tail * .006);
        final x = (1 - q) * (1 - q) * sx + 2 * (1 - q) * q * cx + q * q * 175;
        final y = (1 - q) * (1 - q) * sy + 2 * (1 - q) * q * cy + q * q * 278;
        final extent = (3.8 - tail * .35) * 1.6;
        final alpha =
            math.pow(1 - tail / 8, 1.6) *
            _M.smooth(0, .04, age) *
            (1 - _M.smooth(.6, .65, age)) *
            keep;
        _fill.color = Color.fromRGBO(0, 0, 0, alpha.toDouble().clamp(0.0, 1.0));
        c.save();
        c.translate(x, y);
        c.scale(extent);
        c.drawCircle(Offset.zero, 1, _fill);
        c.restore();
      }
    }
    _fill
      ..shader = null
      ..color = const Color(0xFF000000);
  }

  final _ray = FhrV3(), _n = FhrV3(), _w = FhrV3();

  /// Refracts [_ray] through normal [_n] into [_w]; false on total internal reflection.
  bool _refract(double eta) {
    final dd = _ray.dot(_n);
    final k = 1 - eta * eta * (1 - dd * dd);
    if (k < 0) return false;
    final f = eta * dd + math.sqrt(k);
    _w.set(
      _ray.x * eta - _n.x * f,
      _ray.y * eta - _n.y * f,
      _ray.z * eta - _n.z * f,
    );
    return true;
  }

  /// Twelve dispersed focus spots on the table under the gem, red and blue split per crown facet.
  void _causticSpots(
    Canvas c,
    FrostHeartRewardsGem gem,
    double pitch,
    double yaw,
    double alpha,
  ) {
    if (alpha <= .001) return;
    for (var j = 0; j < 12; j++) {
      _ray.set(.12, -.8, -.6).normalize();
      final st = gem.stars[j];
      _n.set(st.x, st.y, st.z).rotX(pitch).rotY(yaw).normalize();
      if (!_refract(1 / 2.405)) continue;
      final redX = _w.x, redZ = _w.z;
      final blueX = _refract(1 / 2.446) ? _w.x : redX;
      final x = 184 + redX * 70, y = 353 + redZ * 17;
      final k = .05 * alpha;
      _glow(c, x, y, 22, 4.6, .86 * k, .6 * k, .45 * k);
      _glow(c, x + (blueX - redX) * 130, y, 22, 4.6, .45 * k, .6 * k, 1 * k);
    }
  }

  /// A soft additive light: the shared white falloff tinted (and dimmed) by a colour filter.
  void _glow(
    Canvas c,
    double x,
    double y,
    double sx,
    double sy,
    double r,
    double g,
    double b,
  ) {
    _add
      ..shader = _soft
      ..colorFilter = ColorFilter.mode(_argb(1, r, g, b), BlendMode.modulate);
    c.save();
    c.translate(x, y);
    c.scale(sx, sy);
    c.drawCircle(Offset.zero, 1, _add);
    c.restore();
    _add
      ..colorFilter = null
      ..shader = null;
  }

  /// During the cut, light escapes through each finished cut: a short streak out of its portal.
  void _coreRays(
    Canvas c,
    FrostHeartRewardsGem gem,
    FrostHeartScene s,
    double keep,
  ) {
    final window = _M.smooth(2.4, 2.5, s.t) * (1 - _M.smooth(3.8, 3.94, s.t));
    if (window <= 0 || s.core <= 0) return;
    const cx = 185.0, cy = 289.0;
    for (var k = 0; k < 12; k++) {
      final (px, py) = gem.portals[k];
      final gate = _M.out(_M.seg(s.t, 2.48 + k * .105, 2.60 + k * .105));
      final strength = gate * s.core * window * .29 * keep * 2.2;
      if (strength <= .002 || py > 360) continue;
      final len = math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
      final dx = (px - cx) / len, dy = (py - cy) / len;
      final ox = cx + (px - cx) * .88, oy = cy + (py - cy) * .88;
      final p0 = Offset(ox - dx * 4, oy - dy * 4),
          p1 = Offset(ox + dx * 27, oy + dy * 27);
      final a = strength.clamp(0.0, 1.0);
      _line
        ..color = const Color(0xFF000000)
        ..strokeWidth = 1.1
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(
          p0,
          p1,
          [
            const Color(0x00000000),
            _argb(a, 1, .88, .93),
            _argb(a * .37, 1, .88, .93),
            _argb(a * .2, 1, .88, .93),
            const Color(0x00000000),
          ],
          const [0, 5 / 31, 16 / 31, 23 / 31, 1],
        );
      c.drawLine(p0, p1, _line);
      _line
        ..blendMode = BlendMode.srcOver
        ..shader = null;
    }
  }

  static const _anchors = [
    (.60, .54, -.12),
    (-.58, .52, -.12),
    (.88, .12, -.10),
  ];

  /// Three cross-shaped glints: the hold's crown pins, and slower twinkles once the gem is whole.
  void _flares(
    Canvas c,
    FrostHeartScene s,
    double pitch,
    double yaw,
    double keep,
    double tiltX,
    double tiltY,
  ) {
    final hold = _M.smooth(7.4, 7.65, s.t) * (1 - _M.smooth(8.65, 8.9, s.t));
    final quiet = _M.mix(.22, 1, _M.smooth(6.4, 6.65, s.t));
    final open = _M.clamp(s.display);
    for (var k = 0; k < 3; k++) {
      final age = s.t - 7.4;
      final (ax, ay, az) = _anchors[k];
      double z;
      if (hold > 0) {
        _w.set(
          ax + .045 * math.sin(age * 2.2 + k * 1.7),
          ay + .025 * math.sin(age * 1.9 + k * 2),
          az,
        );
        final sn = math.sin(age * 2.4 + k * 1.2);
        z = (.55 + .40 * sn * sn) * hold;
      } else {
        _w.set(ax, ay, az);
        final tw = .5 + .5 * math.sin(s.t * 2.3 + k * 2.1);
        z = .85 * tw * tw * _M.smooth(3.9, 4.3, s.t) * (1 - open);
      }
      final gate = z * s.gem * keep * quiet;
      if (gate <= .01) continue;
      _w.rotX(pitch).rotY(yaw);
      final x = 175 + _w.x * 105 + tiltX * keep,
          y = 278 - _w.y * 105 + tiltY * keep;
      if (_occluded(x, y, open)) continue;
      final a = gate.clamp(0.0, 1.0);
      _glow(c, x, y, 9, 9, .5 * a, .5 * a, .55 * a);
      _glow(c, x, y, 13, .7, a, a, a);
      _glow(c, x, y, .7, 13, a, a, a);
    }
  }

  static bool _occluded(double x, double y, double open) {
    final dx = x - 187.5, dy = y - 291.0;
    final cr = math.cos(-.36), sr = math.sin(-.36);
    final vx = (dx * cr + dy * sr).abs() - 33.5,
        vy = (-dx * sr + dy * cr).abs() - 3;
    final mx = math.max(vx, 0.0), my = math.max(vy, 0.0);
    final sdf =
        math.sqrt(mx * mx + my * my) + math.min(math.max(vx, vy), 0.0) - 38;
    final px = x - 286.5, py = y - 208.5;
    return sdf < 2 || (open < .5 && math.sqrt(px * px + py * py) < 23);
  }

  // ----- The plaque, the jeweller's lamp and the level tag. -----

  void _slabDraw(Canvas c, FrostHeartScene s, double keep) {
    const b = _slab;
    c.save();
    c.translate(b.cx, b.cy);
    c.rotate(_T.slabRotation);
    c.translate(-b.cx, -b.cy);
    _fill.shader = _slabBase;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(b.x, b.y + 5, b.w, b.h),
        const Radius.circular(39),
      ),
      _fill,
    );
    _fill.shader = _slabFace;
    c.drawRRect(_slabShape, _fill);
    _fill.shader = null;
    c.save();
    c.clipRRect(_slabShape);
    // Bright rim, strongest along the top edge.
    _line
      ..color = const Color(0xFF000000)
      ..strokeWidth = 2.2
      ..shader = _slabRim
      ..blendMode = BlendMode.plus;
    c.drawRRect(_slabShape.deflate(1.7), _line);
    _line
      ..blendMode = BlendMode.srcOver
      ..shader = null;
    // A slanted shine across the upper third.
    _add.shader = _slabShine;
    c.save();
    c.transform(
      Float64List.fromList([1, -.12, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
    );
    c.translate(0, b.cx * .12);
    c.drawRect(Rect.fromLTRB(b.x, 240, b.x + b.w, 285), _add);
    c.restore();
    final sweep = s.spotlight * keep * .32 + s.polish * keep * .44;
    if (sweep > .002) {
      final sx = b.cx + math.sin(s.t * .6283185) * 68;
      _add.shader = ui.Gradient.linear(
        Offset(sx - 26, 0),
        Offset(sx + 26, 0),
        [
          const Color(0x00000000),
          _argb(1, .21 * sweep, .15 * sweep, .19 * sweep),
          const Color(0x00000000),
        ],
        const [0, .5, 1],
      );
      c.drawRect(b.rect, _add);
    }
    _add.shader = null;
    if (s.core > 0)
      _glow(
        c,
        187.5,
        291,
        78,
        43,
        .15 * s.core * keep,
        .11 * s.core * keep,
        .13 * s.core * keep,
      );
    c.restore();
    // "lumi", pressed into the plaque.
    final (shade, mid, top, tx, ty) = _lumi;
    shade.paint(c, Offset(tx + .8, ty + 2));
    mid.paint(c, Offset(tx, ty + .8));
    top.paint(c, Offset(tx - .4, ty - .5));
    c.restore();
  }

  /// A 25 % edge vignette and a warm cone from above, inside the hero's band.
  void _spotlight(Canvas c, double light) {
    const band = Rect.fromLTRB(0, 96, 402, 486);
    c.saveLayer(band, _layer..color = const Color(0xFF000000));
    _fill
      ..shader = _vignette
      ..color = Color.fromRGBO(0, 0, 0, light.clamp(0.0, 1.0));
    c.save();
    c.translate(175, 270);
    c.scale(205 / 245, 1);
    c.drawRect(const Rect.fromLTRB(-600, -600, 600, 600), _fill);
    c.restore();
    _fill.shader = _warm;
    for (final cone in _cones) {
      c.drawPath(cone, _fill);
    }
    _fill
      ..shader = null
      ..color = const Color(0xFF000000);
    _mask.shader = _bandEdges;
    c.drawRect(band, _mask);
    _mask.shader = null;
    c.restore();
  }

  /// Purple satin turning to brushed platinum under the lamp, flipped on X.
  void _tag(
    Canvas c,
    FrostHeartScene s,
    double keep,
    double light,
    double hue,
    bool reduced,
  ) {
    final tagBlend = s.flip >= .5 ? 1.0 : 0.0;
    final first = reduced ? 1 - hue : (1 - tagBlend) * keep + s.reset;
    final next = reduced ? hue : tagBlend * keep;
    final platinum = next;
    final angle = s.flip * 180;
    final folded = angle > 90 ? angle - 180 : angle;
    final cx = _T.tagView.cx, cy = _T.tagView.cy;
    c.save();
    if (!reduced && folded != 0) {
      final m = Matrix4.identity()
        ..setEntry(3, 2, 1 / 700)
        ..rotateX(-folded * (1 - s.reset) * math.pi / 180);
      c.translate(cx, cy);
      c.transform(m.storage);
      c.translate(-cx, -cy);
    }
    const n = 13;
    final colors = <Color>[
      for (var k = 0; k < n; k++)
        () {
          final v = k / (n - 1);
          final pr = v < .5
              ? _M.mix(.761, .631, v / .5)
              : _M.mix(.631, .690, (v - .5) * 2);
          final pg = v < .5
              ? _M.mix(.408, .286, v / .5)
              : _M.mix(.286, .294, (v - .5) * 2);
          final pb = v < .5
              ? _M.mix(.953, .890, v / .5)
              : _M.mix(.890, .894, (v - .5) * 2);
          final band = .5 + .5 * math.cos(v * 12 - .7);
          final edge = math.pow((2 * v - 1).abs(), 6).toDouble();
          final mr = _M.mix(
            _M.mix(.25, .65, band),
            _M.mix(.77, .99, band) + .045 * edge,
            platinum,
          );
          final mg = _M.mix(
            _M.mix(.31, .72, band),
            _M.mix(.80, .98, band) + .022 * edge,
            platinum,
          );
          final mb = _M.mix(
            _M.mix(.41, .81, band),
            _M.mix(.84, .95, band) - .018 * edge,
            platinum,
          );
          return _argb(
            1,
            _M.mix(pr, mr, light),
            _M.mix(pg, mg, light),
            _M.mix(pb, mb, light),
          );
        }(),
    ];
    _line
      ..color = const Color(0xFF000000)
      ..strokeWidth = 29
      ..shader = ui.Gradient.linear(
        const Offset(295, 144),
        const Offset(362, 230),
        colors,
        [for (var k = 0; k < n; k++) k / (n - 1)],
      );
    c.drawPath(_badge, _line);
    // One key light sweeps the metal as it turns.
    final sweep = light * .22 * (.35 + s.polish * keep * .5);
    if (sweep > .002) {
      final sx = _M.mix(282, 371, _M.clamp((s.t - 6.65) / .6));
      _line
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(
          Offset(sx - 16, 0),
          Offset(sx + 16, 0),
          [
            const Color(0x00000000),
            _argb(1, sweep, sweep * 1.09, sweep * 1.23),
            const Color(0x00000000),
          ],
          const [0, .5, 1],
        );
      c.drawPath(_badge, _line);
      _line.blendMode = BlendMode.srcOver;
    }
    _line.shader = null;
    _label(c, 'Level 3', _badgeBaseline, 0xFFFFFFFF, first * (1 - light));
    _label(c, 'Level 4', _badgeBaseline, 0xFFFFFFFF, next * (1 - light));
    _label(c, 'Level 3', _badgeHighlight, 0xFFB9C8DE, first * light);
    _label(c, 'Level 4', _badgeHighlight, 0xFFFFFFFF, next * light);
    _label(c, 'Level 3', _badgeBaseline, 0xFF263143, first * light);
    _label(c, 'Level 4', _badgeBaseline, 0xFF53535B, next * light);
    c.restore();
  }

  /// Glyph by glyph along [metric], baseline on the curve (drawTextOnPath).
  void _label(
    Canvas c,
    String text,
    ui.PathMetric metric,
    int color,
    double alpha,
  ) {
    if (alpha <= .001) return;
    final layered = alpha < .999;
    if (layered) {
      c.saveLayer(
        const Rect.fromLTRB(270, 130, 380, 250),
        _layer..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0)),
      );
    }
    var at = 0.0;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final (p, base) = _glyphs[(ch, color)] ??= () {
        final g = TextPainter(
          text: TextSpan(text: ch, style: FhrType.style(_T.level, color)),
          textDirection: TextDirection.ltr,
        )..layout();
        return (g, g.computeDistanceToActualBaseline(TextBaseline.alphabetic));
      }();
      final advance = p.width - _T.level.tracking;
      final tangent = metric.getTangentForOffset(
        math.min(metric.length, at + advance / 2),
      );
      if (tangent == null) break;
      c.save();
      c.translate(tangent.position.dx, tangent.position.dy);
      c.rotate(-tangent.angle);
      p.paint(c, Offset(-advance / 2, -base));
      c.restore();
      at += p.width;
    }
    if (layered) c.restore();
  }

  @override
  bool shouldRepaint(_FhrPainter old) => false;
}
