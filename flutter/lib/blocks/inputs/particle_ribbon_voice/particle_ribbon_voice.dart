import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = PrvMotion;
typedef _T = PrvTheme;

/// The ribbon shader, loaded once.
abstract final class ParticleRibbonVoiceResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/particle_ribbon_voice/ribbon.frag',
    );
  }
}

/// Particle Ribbon Voice: a voice assistant's resting screen, two thin lines of type and one ribbon of light, a
/// sheet of particles that twists along its length. Edge-on stretches are knife-thin white lines, face-on
/// stretches open into bands of sparks. The user's voice sends twists from the left, the answer sends them back
/// from the right, thinking winds the sheet into a thread, and a finger can part the ribbon where it touches it.
/// Hold the screen to talk, let go and the ribbon thinks, then answers "Booked for 8 pm." word by word.
///
/// The 9 s loop: the press at 0.55, the voice 0.78-3.0, release and the thread until 4.4, the reply 4.4-6.55, a
/// finger parts the ribbon 6.6-7.4, the question returns at 7.1, rest from 8.2. A touch takes over; two seconds
/// after the last one the live frame blends back to the loop. Reduce Motion: no loop, no twists; a still band whose
/// width follows the level. The sounds of the native versions are not played (no audio plugin); the haptics are.
class ParticleRibbonVoice extends StatefulWidget {
  const ParticleRibbonVoice({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [PrvMotion.loop]).
  final double? previewTime;

  @override
  State<ParticleRibbonVoice> createState() => ParticleRibbonVoiceState();
}

class ParticleRibbonVoiceState extends State<ParticleRibbonVoice>
    with SingleTickerProviderStateMixin, EngineClock {
  late final PrvEngine engine = PrvEngine(
    autoPlay: widget.autoPlay,
    reduce: false,
  )..onCue = _cue;
  final _repaint = ValueNotifier(0);
  ui.FragmentShader? shader;
  double _shown = 0;
  final _ids = <int, int>{};
  int _nextId = 0;
  _Layout? layout;

  @override
  void initState() {
    super.initState();
    if (widget.previewTime != null) engine.preview(widget.previewTime!);
    if (ParticleRibbonVoiceResources.ready) {
      shader = ParticleRibbonVoiceResources.program!.fragmentShader();
    } else {
      ParticleRibbonVoiceResources.load().then((_) {
        if (!mounted) return;
        shader = ParticleRibbonVoiceResources.program!.fragmentShader();
        _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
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
  void didUpdateWidget(ParticleRibbonVoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay)
      engine.reset(autoPlay: widget.autoPlay, reduce: reducedMotion);
    final t = widget.previewTime;
    if (t != null) engine.preview(t);
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.reset(autoPlay: widget.autoPlay, reduce: reduced);
    final t = widget.previewTime;
    if (t != null) engine.preview(t);
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null && (engine.moving || _shown < .32);

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    _shown += dt;
    engine.step(dt);
    _repaint.value++;
  }

  /// The 320 ms fade-in of the type (in-out quadratic), 1 under Reduce Motion and in previews.
  double get textAlpha {
    if (reducedMotion || widget.previewTime != null) return 1;
    final t = (_shown / .32).clamp(0.0, 1.0);
    return t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
  }

  void _cue(PrvCue cue) {
    switch (cue) {
      case PrvCue.onset:
      case PrvCue.part:
        HapticFeedback.lightImpact();
      case PrvCue.release:
      case PrvCue.cross:
        HapticFeedback.selectionClick();
      case PrvCue.answer:
        HapticFeedback.mediumImpact();
    }
  }

  Offset _design(Offset p) {
    final l = layout!;
    return Offset(p.dx / l.s, (p.dy - l.y0) / l.s);
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || layout == null) return;
    final id = _nextId++;
    _ids[e.pointer] = id;
    final p = _design(e.localPosition);
    engine.down(id, p.dx, p.dy);
    wake();
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    final id = _ids[e.pointer];
    if (id == null || layout == null) return;
    final p = _design(e.localPosition);
    engine.move(id, p.dx, p.dy);
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    final id = _ids.remove(e.pointer);
    if (id != null) engine.up(id);
    if (_ids.isEmpty) _nextId = 0;
    wake();
    _repaint.value++;
  }

  void _toggle() {
    engine.toggle();
    wake();
    _repaint.value++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final m = engine.mode;
    return ColoredBox(
      color: rgb(_T.page),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final l = layout;
          if (l == null ||
              l.w != size.width ||
              l.h != size.height ||
              l.top != insets.top ||
              l.bottom != insets.bottom) {
            layout = _Layout(
              size.width,
              size.height,
              insets.top,
              insets.bottom,
            );
          }
          return Semantics(
            container: true,
            button: true,
            label:
                'Voice assistant. ${m == 0 ? 'Hey Mara, How can I help you?' : _T.states[m]}',
            value: _T.states[m],
            hint: 'Press and hold to talk. Drag along the ribbon to part it.',
            onTap: widget.previewTime == null ? _toggle : null,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(
                size: size,
                painter: _RibbonPainter(this, layout!, dpr, _repaint),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// RN's layout maps the centre group around y = 414 / 874; the control docks to the safe area (Swift's layout).
class _Layout {
  _Layout(this.w, this.h, this.top, this.bottom) : s = w / 402 {
    final y = h * 414 / 874 - 414 * s;
    y0 = y + math.max(0, top + 16 - (y + (376 - 88) * s));
  }

  final double w, h, top, bottom, s;
  late final double y0;

  double y(double design) => y0 + design * s;
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.state, this.l, this.dpr, Listenable repaint)
    : super(repaint: repaint);

  final ParticleRibbonVoiceState state;
  final _Layout l;
  final double dpr;

  static final _fill = Paint();
  static final _shaderPaint = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _xs = List<double>.filled(8, 0);
  static final _rows = List<int>.filled(8, 0);
  static final _widths = List<double>.filled(8, 0);

  static const _light = 'ParticleRibbonVoiceInterTightLight';
  static const _extraLight = 'ParticleRibbonVoiceInterTightExtraLight';

  static final Path _mic = Path()
    ..moveTo(12, 3.2)
    ..arcToPoint(
      const Offset(9, 6.2),
      radius: const Radius.circular(3),
      clockwise: false,
    )
    ..lineTo(9, 11.8)
    ..arcToPoint(
      const Offset(15, 11.8),
      radius: const Radius.circular(3),
      clockwise: false,
    )
    ..lineTo(15, 6.2)
    ..arcToPoint(
      const Offset(12, 3.2),
      radius: const Radius.circular(3),
      clockwise: false,
    )
    ..close()
    ..moveTo(5.8, 11.2)
    ..arcToPoint(
      const Offset(18.2, 11.2),
      radius: const Radius.circular(6.2),
      clockwise: false,
    )
    ..moveTo(12, 17.4)
    ..lineTo(12, 20.8);

  /// A colour with its alpha quantised to 1/50, so the shared text cache stays small.
  static Color _q(int hex, double alpha) =>
      rgb(hex, (alpha.clamp(0.0, 1.0) * 50).round() / 50);

  static TextStyle _style(
    double size,
    double line,
    double track,
    Color color, [
    String family = _light,
  ]) =>
      typeStyle(size, color, lineHeight: line, kerning: track, family: family);

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.engine;
    final s = l.s;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_T.page));

    // the ribbon strip
    final shader = state.shader;
    if (shader != null) {
      final stripH = 270 * s;
      final f = e.frame;
      var i = 0;
      void put(double v) => shader.setFloat(i++, v);
      void put4(List<double> a, int o) {
        put(a[o]);
        put(a[o + 1]);
        put(a[o + 2]);
        put(a[o + 3]);
      }

      put(l.w);
      put(stripH);
      put(s);
      put(_T.stripTop);
      put(f.phase);
      put(0);
      put(0);
      put(0);
      put4(f.line, 0);
      put4(f.sheet, 0);
      put4(f.twA, 0);
      put4(f.twB, 0);
      put4(f.think, 0);
      for (var k = 0; k < 8; k++) {
        put4(f.pul, k * 4);
      }
      put4(f.win, 0);
      put4(f.win, 4);
      put4(f.winB, 0);
      put4(f.winB, 4);
      put4(f.bump, 0);
      put4(f.bump, 4);
      put4(f.opt, 0);
      put(f.extra[0]);
      put(3 / 255);
      put(3 / 255);
      put(4 / 255);
      for (final c in _T.ramp) {
        put(c[0]);
        put(c[1]);
        put(c[2]);
        put(0);
      }
      canvas.save();
      canvas.translate(0, l.y(_T.stripTop));
      canvas.drawRect(
        Rect.fromLTWH(0, 0, l.w, stripH),
        _shaderPaint..shader = shader,
      );
      canvas.restore();
    }

    final alpha = state.textAlpha;
    if (alpha <= .002) return;
    _drawText(canvas, e, alpha);
    _drawControl(canvas, e, alpha);
  }

  void _drawText(Canvas canvas, PrvEngine e, double alpha) {
    final s = l.s, w = l.w, cap = e.cap;
    final fs = 35 * s, lh = 44 * s, track = -.024 * 35 * s;
    final greet = textPainter(
      _T.greetingText,
      _style(fs, lh, track, _q(_T.greeting, alpha), _extraLight),
      width: w - 32,
      align: TextAlign.center,
    );
    final idle0 = textPainter(
      _T.idle,
      _style(fs, lh, track, rgb(_T.ink)),
      width: w - 32,
      align: TextAlign.center,
    );
    final idleRows = math.max(1, (idle0.height / lh).round());
    final rowH = math.max(44 * s, lh * idleRows);
    final greetRows = math.max(1, (greet.height / lh).round());
    final greetTop = l.y(376) - rowH - lh * greetRows;
    greet.paint(canvas, Offset(16, greetTop));
    final bodyTop = l.y(376) - rowH;
    if (cap[0] > .002) {
      final p = textPainter(
        _T.idle,
        _style(fs, lh, track, _q(_T.ink, cap[0] * alpha)),
        width: w - 32,
        align: TextAlign.center,
      );
      p.paint(canvas, Offset(16, bodyTop + (1 - cap[0]) * 6 * s));
    }
    if (cap[1] > .002) {
      final p = textPainter(
        _T.listening,
        _style(fs, lh, track, _q(_T.ink, cap[1] * alpha)),
      );
      p.paint(
        canvas,
        Offset((w - p.width) / 2, bodyTop + (1 - cap[1]) * 6 * s),
      );
    }
    final dot = 6.4 * s;
    for (var i = 0; i < 3; i++) {
      final v = cap[2 + i];
      if (v <= .002) continue;
      canvas.drawCircle(
        Offset(
          w / 2 - 22.4 * s + i * 19.2 * s + dot / 2,
          bodyTop + (44 * s - dot) / 2 + s + dot / 2,
        ),
        dot / 2,
        _fill..color = rgb(_T.ink, v * alpha),
      );
    }
    // the reply, one word at a time: each takes the ribbon's colour beneath it for 240 ms
    final words = _T.reply;
    for (var i = 0; i < words.length; i++) {
      _widths[i] = textPainter(
        words[i],
        _style(fs, lh, track, rgb(_T.ink)),
      ).width;
    }
    _flow(words.length, .24 * 35 * s, w - 32);
    for (var i = 0; i < words.length; i++) {
      final v = cap[5 + i];
      if (v <= .002) continue;
      final wordX = (16 + _xs[i] + _widths[i] / 2) / s;
      final k = _M.tint * cap[12 + i];
      var hex = 0;
      for (var c = 0; c < 3; c++) {
        final ink = ((_T.ink >> (16 - 8 * c)) & 255) / 255;
        final ch =
            (255 * (ink + (_M.rampChannel(c, wordX / 402) - ink) * k) + .5)
                .floor()
                .clamp(0, 255);
        hex |= ch << (16 - 8 * c);
      }
      textPainter(
        words[i],
        _style(fs, lh, track, _q(hex, v * alpha)),
      ).paint(canvas, Offset(16 + _xs[i], bodyTop + _rows[i] * lh));
    }
    // the request as it is heard: a word arrives with each syllable, rising 4 pt into place
    final ah = 25 * s, as = 19 * s, at = -.01 * 19 * s;
    final ask = _T.ask;
    for (var i = 0; i < ask.length; i++) {
      _widths[i] = textPainter(
        ask[i],
        _style(as, ah, at, rgb(_T.greeting)),
      ).width;
    }
    _flow(ask.length, .26 * 19 * s, w - 32);
    for (var i = 0; i < ask.length; i++) {
      final v = e.ask[i];
      if (v <= .002) continue;
      textPainter(ask[i], _style(as, ah, at, _q(_T.greeting, v * alpha))).paint(
        canvas,
        Offset(16 + _xs[i], l.y(598) + _rows[i] * ah + (1 - v) * 4),
      );
    }
  }

  /// Centred rows of words within [width]: fills [_xs] and [_rows].
  void _flow(int n, double gap, double width) {
    var row = 0, start = 0;
    var used = 0.0;
    void close(int end) {
      var total = 0.0;
      for (var j = start; j < end; j++) {
        total += _widths[j] + (j > start ? gap : 0);
      }
      var x = (width - total) / 2;
      for (var j = start; j < end; j++) {
        _xs[j] = x;
        _rows[j] = row;
        x += _widths[j] + gap;
      }
    }

    for (var i = 0; i < n; i++) {
      final add = (i == start ? 0 : gap) + _widths[i];
      if (used + add > width && i > start) {
        close(i);
        row++;
        start = i;
        used = _widths[i];
      } else {
        used += add;
      }
    }
    close(n);
  }

  void _drawControl(Canvas canvas, PrvEngine e, double alpha) {
    final s = l.s, d = 60 * s, v = e.ask[_M.maxWords];
    final hintH = 15 * 1.3 * s;
    final bottom = math.max(l.bottom, 12) + 14 * s;
    final top = l.h - bottom - hintH - 14 * s - d;
    final hairline = 2 / dpr;
    canvas.save();
    canvas.translate(l.w / 2, top + d / 2);
    canvas.scale(1 - .05 * v);
    final halo = 1.16 + .05 * math.sin(2 * math.pi * e.clock / 1.1) * v;
    canvas.save();
    canvas.scale(halo);
    canvas.drawCircle(
      Offset.zero,
      d / 2 - hairline / 2,
      _stroke
        ..strokeWidth = hairline
        ..color = rgb(_T.ink, .45 * v * alpha),
    );
    canvas.restore();
    canvas.drawCircle(
      Offset.zero,
      d / 2 - hairline / 2,
      _stroke
        ..strokeWidth = hairline
        ..color = rgb(_T.ink, .22 * alpha),
    );
    if (v > .002)
      canvas.drawCircle(
        Offset.zero,
        d / 2,
        _fill..color = rgb(_T.ink, v * alpha),
      );
    canvas.scale(d * .4 / 24);
    canvas.translate(-12, -12);
    _stroke.strokeWidth = 1.4;
    canvas.drawPath(_mic, _stroke..color = rgb(_T.ink, (1 - v) * alpha));
    if (v > .002)
      canvas.drawPath(_mic, _stroke..color = rgb(_T.page, v * alpha));
    canvas.restore();

    final hintSize = 15 * s, hintTop = top + d + 14 * s;
    if (v < .998) {
      final p = textPainter(
        _T.hold,
        _style(hintSize, hintH, 0, _q(_T.greeting, (1 - v) * alpha)),
      );
      p.paint(canvas, Offset((l.w - p.width) / 2, hintTop));
    }
    if (v > .002) {
      final p = textPainter(
        _T.release,
        _style(hintSize, hintH, 0, _q(_T.greeting, v * alpha)),
      );
      p.paint(canvas, Offset((l.w - p.width) / 2, hintTop));
    }
  }

  @override
  bool shouldRepaint(_RibbonPainter old) => old.l != l || old.dpr != dpr;
}
