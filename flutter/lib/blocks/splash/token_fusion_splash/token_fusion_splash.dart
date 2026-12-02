import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _dir = 'lib/blocks/splash/token_fusion_splash';

/// The shader and the 7 x 128 SDF glyph atlas, loaded once (tests await [load] in `runAsync`).
abstract final class TokenFusionResources {
  static ui.FragmentProgram? program;
  static ui.Image? atlas;
  static Future<void>? _loading;
  static bool get ready => program != null && atlas != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      '$_dir/token_fusion_splash.frag',
    );
    final data = await rootBundle.load('$_dir/assets/glyph-atlas.png');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    atlas = frame.image;
  }
}

/// Swift's TokenFusionSplashGeometry: the 402 x 874 design fitted into the safe area.
class TokenFusionGeometry {
  const TokenFusionGeometry(this.width, this.height, this.top, this.bottom);

  final double width, height, top, bottom;
  double get scale => math.min(width / 402, (height - top - bottom) / 550);
  double get cy => math.max(
    top + 200 * scale,
    math.min(height * 400 / 874, height - bottom - 200 * scale),
  );
  double get offsetX => width / 2 - 201 * scale;
  double get offsetY => cy - 400 * scale;
  Offset point(Offset p) =>
      Offset((p.dx - offsetX) / scale, (p.dy - offsetY) / scale);
  Offset screen(double x, double y) =>
      Offset(x * scale + offsetX, y * scale + offsetY);
  double get minX => (12 + 22 * scale - offsetX) / scale;
  double get maxX => (width - 12 - 22 * scale - offsetX) / scale;
  double get minY => (top + 12 + 22 * scale - offsetY) / scale;
  double get maxY => (height - bottom - 12 - 22 * scale - offsetY) / scale;
}

/// Token Fusion Splash — a violet brand orb gathers, swallows four tokens one by one (a neck of gel
/// reaches out, the token's glyph shrinks in, its colour stirs through the body), then floods the
/// screen; the K is cut out and fills white, "korra" rises under it, the flood recedes and the
/// tokens return. A 7.5 s loop, one fragment shader as in Swift.
///
/// Touch: drag a token into the core (several fingers, each its own token), or hold and pull the
/// core itself; 2 s after the last touch the scene eases back and the loop restarts. Without
/// `autoPlay` the scene waits for the finger and floods by itself after [idleMs]. Reduced motion:
/// the rest frame; a tap on a token merges it with a short fade.
class TokenFusionSplash extends StatefulWidget {
  const TokenFusionSplash({
    super.key,
    this.autoPlay = true,
    this.idleMs = 5000,
    this.previewTime,
    this.onMerge,
    this.onRelease,
    this.onComplete,
  });

  final bool autoPlay;

  /// Without autoplay: the quiet time after which the body floods by itself (null: never).
  final double? idleMs;

  /// Freezes the loop at this time (taken `% loop`); for tests and stills.
  final double? previewTime;

  final void Function(String id, List<String> merged)? onMerge;
  final void Function(String id)? onRelease;
  final VoidCallback? onComplete;

  static const loop = TokenFusionMotion.loop;

  @override
  State<TokenFusionSplash> createState() => TokenFusionSplashState();
}

class TokenFusionSplashState extends State<TokenFusionSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  late final _painter = _TokenFusionPainter(this);

  static final _rest = TokenFusionMotion.sceneAt(0, TokenFusionScene());

  late TokenFusionLive live = TokenFusionLive(_rest);
  TokenFusionScene current = TokenFusionScene(), lagOne = TokenFusionScene();
  TokenFusionScene lagTwo = TokenFusionScene();
  TokenFusionScene _next = TokenFusionScene(),
      _resumeScene = TokenFusionScene();
  final _ahead = TokenFusionScene();

  /// The loop's clock while it plays, 0...[TokenFusionSplash.loop].
  double time = 0;

  /// The loop plays (false once a finger or an action owns the scene).
  bool playing = true;
  bool complete = false;
  double _resumeStart = -1, _lastHaptic = -1e9;
  double _fadeFrom = 1;
  double? _fadeAt;
  int _fadeIndex = -1, _pendingMerge = 0;
  bool _fadeApplied = false;
  TokenFusionGeometry? _geometry;

  bool get _previewing => widget.previewTime != null;

  /// The shader's opacity (Swift's 80 ms out / 160 ms in fade of a reduced-motion merge).
  double get opacity {
    final start = _fadeAt;
    if (start == null) return 1;
    final t = now - start;
    double ease(double t) {
      final p = TokenFusionMotion.clamp(t);
      return p < 0.5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
    }

    return t < 0.08
        ? _fadeFrom * (1 - ease(t / 0.08))
        : ease((t - 0.08) / 0.16);
  }

  @override
  bool get moving {
    if (_previewing) return false;
    if (reducedMotion) return _fadeAt != null;
    return !complete;
  }

  @override
  void initState() {
    super.initState();
    _reset();
    _syncPreview();
    if (!TokenFusionResources.ready) {
      TokenFusionResources.load().then((_) {
        if (mounted) frame.value++;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  void _reset() {
    live = TokenFusionLive(_rest);
    current.copy(_rest);
    lagOne.copy(_rest);
    lagTwo.copy(_rest);
    playing = widget.autoPlay;
    time = 0;
    complete = false;
    _resumeStart = -1;
    _fadeAt = null;
    _pendingMerge = 0;
  }

  void _syncPreview() {
    final t = widget.previewTime;
    if (t == null) return;
    TokenFusionMotion.sceneAt(t, current);
    TokenFusionMotion.sceneAt(
      math.max(0, t % TokenFusionMotion.loop - 2 / 60),
      lagTwo,
    );
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    frame.value++;
  }

  @override
  void didUpdateWidget(TokenFusionSplash old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        (old.previewTime != null) != (widget.previewTime != null)) {
      _reset();
    }
    _syncPreview();
    frame.value++;
    wake();
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    if (_previewing) return;
    if (reducedMotion) {
      final start = _fadeAt;
      if (start != null) {
        if (now - start >= 0.08) _applyReduced();
        if (now - start >= 0.24) _fadeAt = null;
      }
      frame.value++;
      return;
    }
    if (complete) return;
    const loop = TokenFusionMotion.loop;
    if (playing) {
      // The loop adds the raw frame time; the lag is the same loop two frames back.
      time = (time + dt) % loop;
      TokenFusionMotion.sceneAt(time, current);
      TokenFusionMotion.sceneAt(time - 1 / 60, lagOne);
      TokenFusionMotion.sceneAt(time - 2 / 60, lagTwo);
      frame.value++;
      return;
    }
    final step = EngineClock.liveStep(dt);
    live.step(step);
    _applyCommand();
    final idle = widget.idleMs;
    if (!live.held &&
        idle != null &&
        !widget.autoPlay &&
        live.now - live.lastTouch >= idle / 1000) {
      live.flood = math.max(live.flood, 0.001);
    }
    final next = live.scene(_next);
    if (!live.held && widget.autoPlay && live.now - live.lastTouch > 2) {
      if (_resumeStart < 0) {
        _resumeStart = live.now;
        _resumeScene.copy(next);
      }
      final p = TokenFusionMotion.seg(live.now - _resumeStart, 0, 0.6);
      TokenFusionMotion.blend(_resumeScene, _rest, p, next);
      if (p >= 1) {
        time = 0;
        playing = true;
        live = TokenFusionLive(_rest);
        _resumeStart = -1;
      }
    }
    final finished = live.flood > 0.995 && !live.completed;
    if (finished) {
      if (!widget.autoPlay) complete = true;
      live.completed = true;
    }
    _dispatch(finished);
    final old = lagTwo;
    lagTwo = lagOne;
    lagOne = current;
    current = next;
    _next = old;
    frame.value++;
  }

  // MARK: touch

  final _pointers = <int>{};

  void _down(PointerDownEvent e) {
    final g = _geometry;
    if (g == null || _previewing) return;
    final local = e.localPosition;
    if (local.dx < 20 || local.dy >= g.height - g.bottom) return;
    final p = g.point(local);
    if (reducedMotion) {
      _pointers.add(e.pointer);
      return;
    }
    final source = current;
    TokenFusionLive m;
    if (playing) {
      m = TokenFusionLive(
        source,
        TokenFusionMotion.sceneAt(time + 1 / 120, _ahead),
      );
    } else {
      m = live;
    }
    if (!m.grab(e.pointer, p.dx, p.dy)) return;
    _pointers.add(e.pointer);
    playing = false;
    _resumeStart = -1;
    live = m;
    live.scene(current);
    frame.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    final g = _geometry;
    if (g == null || !_pointers.contains(e.pointer) || reducedMotion) return;
    final p = g.point(e.localPosition);
    live.move(e.pointer, p.dx, p.dy, g.minX, g.maxX, g.minY, g.maxY);
    live.scene(current);
    frame.value++;
  }

  void _up(PointerEvent e, {required bool cancel}) {
    final g = _geometry;
    if (!_pointers.remove(e.pointer) || g == null) return;
    if (reducedMotion) {
      if (cancel) return;
      final p = g.point(e.localPosition);
      for (var i = 0; i < current.coins.length; i++) {
        final c = current.coins[i];
        if (c.r > 1 && TokenFusionMotion.hypot(c.x - p.dx, c.y - p.dy) < 30) {
          _reducedAction(i);
          break;
        }
      }
      return;
    }
    live.release(e.pointer, cancel: cancel);
    frame.value++;
    wake();
  }

  // MARK: actions (semantics and reduced motion)

  /// Swift's activate: -1 finishes at once, a token merges.
  void activateToken(int i) {
    if (_previewing) return;
    if (i < 0) {
      _skip();
    } else if (reducedMotion) {
      _reducedAction(i);
    } else {
      if (playing) {
        live = TokenFusionLive(
          current,
          TokenFusionMotion.sceneAt(time + 1 / 120, _ahead),
        );
      }
      complete = false;
      live.lastTouch = live.now;
      playing = false;
      _resumeStart = -1;
      _pendingMerge |= 1 << i;
    }
    frame.value++;
    wake();
  }

  void _applyCommand() {
    for (var i = 0; i < live.coins.length; i++) {
      if (_pendingMerge & (1 << i) != 0) live.capture(i);
    }
    _pendingMerge = 0;
  }

  void _skip() {
    live
      ..flood = 1
      ..completed = true;
    live.scene(current, reduced: true);
    complete = true;
    widget.onComplete?.call();
  }

  void _reducedAction(int i) {
    _fadeFrom = opacity;
    _fadeAt = now;
    _fadeIndex = i;
    _fadeApplied = false;
    wake();
  }

  void _applyReduced() {
    if (_fadeApplied) return;
    _fadeApplied = true;
    if (_fadeIndex >= 0) {
      final c = live.coins[_fadeIndex];
      c
        ..state = 4
        ..r = 0;
      live
        ..mergedMask |= 1 << _fadeIndex
        ..mergeEvents |= 1 << _fadeIndex
        ..cue = 3;
      _dispatch(false);
    }
    if (_fadeIndex < 0 || live.coins.every((c) => c.state == 4)) {
      live.flood = 1;
      complete = true;
      _haptic(5);
      widget.onComplete?.call();
    }
    live.scene(current, reduced: true);
  }

  void _dispatch(bool finished) {
    final ids = TokenFusionMotion.ids;
    for (var i = 0; i < live.coins.length; i++) {
      if (live.mergeEvents & (1 << i) != 0) {
        final merged = [
          for (var k = 0; k < ids.length; k++)
            if (live.mergedMask & (1 << k) != 0) ids[k],
        ];
        widget.onMerge?.call(ids[i], merged);
      }
      if (live.releaseEvents & (1 << i) != 0) widget.onRelease?.call(ids[i]);
    }
    if (live.cue != 0 || finished) _haptic(finished ? 5 : live.cue);
    if (finished) widget.onComplete?.call();
    live
      ..mergeEvents = 0
      ..releaseEvents = 0
      ..cue = 0;
  }

  void _haptic(int cue) {
    if (now - _lastHaptic < 0.06) return;
    _lastHaptic = now;
    switch (cue) {
      case 1:
      case 2:
        HapticFeedback.lightImpact();
      case 4:
        HapticFeedback.heavyImpact();
      default:
        HapticFeedback.mediumImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final g = _geometry = TokenFusionGeometry(
          box.maxWidth,
          box.maxHeight,
          padding.top,
          padding.bottom,
        );
        Widget button(
          int i,
          Offset at,
          double side,
          String label,
          String hint,
        ) => Positioned(
          left: at.dx - side / 2,
          top: at.dy - side / 2,
          width: side,
          height: side,
          child: Semantics(
            button: true,
            label: label,
            hint: hint,
            onTap: () => activateToken(i),
            child: const SizedBox.expand(),
          ),
        );
        return Semantics(
          container: true,
          label: TokenFusionMotion.label,
          hint: TokenFusionMotion.hint,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: (e) => _up(e, cancel: false),
            onPointerCancel: (e) => _up(e, cancel: true),
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _painter, size: Size.infinite),
                  ),
                ),
                button(
                  -1,
                  g.screen(201, 400),
                  120,
                  'Korra core. Drag to collect tokens.',
                  'Activate to finish linking accounts',
                ),
                for (var i = 0; i < TokenFusionMotion.count; i++)
                  button(
                    i,
                    g.screen(_rest.coins[i].x, _rest.coins[i].y),
                    48,
                    'Add ${TokenFusionMotion.labels[i]}',
                    'Drag toward the core, or activate to merge',
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TokenFusionPainter extends CustomPainter {
  _TokenFusionPainter(this.state) : super(repaint: state.frame);

  final TokenFusionSplashState state;
  ui.FragmentShader? _shader;
  final _fill = Paint();
  final _layer = Paint();

  static const _word = TextStyle(
    fontFamily: 'TokenFusionSplashOutfitRegular',
    fontSize: 30,
    letterSpacing: -0.6,
    color: Color(0xFFFDFBFF),
  );

  static void _rgb(ui.FragmentShader s, int i, int hex) {
    s
      ..setFloat(i, (hex >> 16 & 255) / 255)
      ..setFloat(i + 1, (hex >> 8 & 255) / 255)
      ..setFloat(i + 2, (hex & 255) / 255);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = TokenFusionGeometry(
      size.width,
      size.height,
      state._geometry?.top ?? 0,
      state._geometry?.bottom ?? 0,
    );
    canvas.drawRect(
      Offset.zero & size,
      _fill..color = const Color(0xFF000000 | TokenFusionMotion.page),
    );
    final s = state.current, lag = state.lagTwo;
    final program = TokenFusionResources.program;
    final atlas = TokenFusionResources.atlas;
    if (program != null && atlas != null) {
      final shader = _shader ??= program.fragmentShader()
        ..setImageSampler(0, atlas, filterQuality: FilterQuality.low);
      shader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, g.scale)
        ..setFloat(3, g.offsetX)
        ..setFloat(4, g.offsetY)
        ..setFloat(5, s.x)
        ..setFloat(6, s.y)
        ..setFloat(7, s.r)
        ..setFloat(8, s.sphere);
      for (var i = 0; i < 6; i++) {
        final has = i < s.coins.length;
        final c = has ? s.coins[i] : null, l = has ? lag.coins[i] : null;
        shader
          ..setFloat(9 + 4 * i, c?.x ?? 0)
          ..setFloat(10 + 4 * i, c?.y ?? 0)
          ..setFloat(11 + 4 * i, c?.r ?? 0)
          ..setFloat(12 + 4 * i, c?.reach ?? 0)
          ..setFloat(33 + 4 * i, l?.x ?? 0)
          ..setFloat(34 + 4 * i, l?.y ?? 0)
          ..setFloat(35 + 4 * i, l?.r ?? 0)
          ..setFloat(36 + 4 * i, l?.reach ?? 0);
        if (has) {
          _rgb(shader, 57 + 4 * i, TokenFusionMotion.coinColors[i]);
        } else {
          _rgb(shader, 57 + 4 * i, 0);
        }
        shader
          ..setFloat(60 + 4 * i, c?.dye ?? 0)
          ..setFloat(81 + 4 * i, c?.lean ?? 0)
          ..setFloat(82 + 4 * i, 0)
          ..setFloat(83 + 4 * i, 0)
          ..setFloat(84 + 4 * i, 0);
      }
      shader
        ..setFloat(105, s.stretch)
        ..setFloat(106, s.axis)
        ..setFloat(107, s.flood)
        ..setFloat(108, 0.025)
        ..setFloat(109, s.mark)
        ..setFloat(110, s.markSize)
        ..setFloat(111, s.cut)
        ..setFloat(112, s.ringScale);
      _rgb(shader, 113, TokenFusionMotion.base);
      _rgb(shader, 116, TokenFusionMotion.shade);
      _rgb(shader, 119, TokenFusionMotion.hot);
      _rgb(shader, 122, TokenFusionMotion.page);
      _rgb(shader, 125, TokenFusionMotion.ringColor);
      _rgb(shader, 128, TokenFusionMotion.ink);
      shader.setFloat(131, s.coins.length.toDouble());
      final alpha = state.opacity.clamp(0.0, 1.0);
      canvas.drawRect(
        Offset.zero & size,
        _fill
          ..color = Color.fromRGBO(255, 255, 255, alpha)
          ..shader = shader,
      );
      _fill.shader = null;
    }
    if (s.word > 0) {
      final word = textPainter('korra', _word);
      final x = size.width / 2 - word.width * g.scale / 2;
      final y = g.offsetY + s.wordY * g.scale;
      final w = s.word.clamp(0.0, 1.0);
      if (w < 1) {
        canvas.saveLayer(
          Rect.fromLTWH(x - 8, y - 8, word.width * g.scale + 16, 60 * g.scale),
          _layer..color = Color.fromRGBO(0, 0, 0, w),
        );
      } else {
        canvas.save();
      }
      canvas
        ..translate(x, y)
        ..scale(g.scale);
      word.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TokenFusionPainter old) => false;
}
