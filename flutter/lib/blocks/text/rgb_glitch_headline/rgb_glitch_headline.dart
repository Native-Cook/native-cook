import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = RgbGlitchHeadlineMotion;

const _back = 0x050506;
const _lift = 0x111116;
const _red = 0xff2a55;
const _cyan = 0x00f0ff;

/// A still, light geometric headline hit by bursts of signal interference: bands knocked sideways,
/// a red and a cyan copy split apart (together they make white again), sometimes a shear, a band
/// whose white layer drops out and thin noise lines, stepped every 40 ms from a seeded hash. A tap
/// fires a burst; dragging tears the band under the finger sideways and letting go snaps it back.
/// 2 s after the last touch the loop starts over.
class RgbGlitchHeadline extends StatefulWidget {
  const RgbGlitchHeadline({
    super.key,
    this.lines = const ['NOTHING', 'IS', 'STATIC'],
    this.channel = 'CH 07',
    this.programme = 'Night broadcast',
    this.live = 'Live',
    this.subtitle = 'Season two airs Friday at midnight.',
    this.action = 'Remind me',
    this.hint = 'Tap to interfere · drag to tear',
    this.autoPlay = true,
    this.onAction,
    this.previewTime,
  });

  final List<String> lines;
  final String channel;
  final String programme;
  final String live;
  final String subtitle;
  final String action;
  final String hint;

  /// Plays the interference by itself, every [loop] seconds round.
  final bool autoPlay;
  final VoidCallback? onAction;

  /// Freezes the loop at one moment (taken `% loop`): tests and stills.
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<RgbGlitchHeadline> createState() => RgbGlitchHeadlineState();
}

TextStyle _jost(double size, Color color) => TextStyle(
  fontFamily: rgbGlitchHeadlineFamily,
  fontSize: size,
  color: color,
  letterSpacing: _M.tracking * size,
  fontFeatures: const [
    ui.FontFeature.disable('kern'),
    ui.FontFeature.disable('liga'),
  ],
);

TextStyle _mono(double size, Color color, FontWeight weight, double tracking) =>
    typeStyle(
      size,
      color,
      weight: weight,
      kerning: tracking,
      family: '.AppleSystemUIFontMonospaced',
    ).copyWith(fontFamilyFallback: ['Menlo', systemFamily(size)]);

class RgbGlitchHeadlineState extends State<RgbGlitchHeadline>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _glitch = RgbGlitchHeadlineFrame();
  RgbGlitchHeadlineBlock? _block;
  String? _blockKey;
  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;

  // The clock and the finger, as Swift's view state.
  double _loopStart = 0;
  (double, double, double, int)? _shot; // (start, duration, amount, seed)
  (double, double, double)? _tear; // (y, dx, start)
  bool _held = false;
  int _touches = 0;
  bool _dragging = false;
  int _tick = 0;
  Offset _down = Offset.zero;
  double? _settleAt;

  bool get _previewing => widget.previewTime != null;

  /// The headline's place on the current screen (null before the first layout).
  RgbGlitchHeadlineBlock? get block => _block;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _blockKey = null;
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(RgbGlitchHeadline old) {
    super.didUpdateWidget(old);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  bool get moving {
    if (_previewing || reducedMotion) return false;
    return widget.autoPlay ||
        _shot != null ||
        _tear != null ||
        _dragging ||
        _settleAt != null;
  }

  @override
  void onTick(double now, double dt) {
    final settle = _settleAt;
    if (settle != null && now >= settle && !_dragging) {
      // 2 s after the last touch the loop starts over from its clean frame.
      _settleAt = null;
      _shot = null;
      _held = false;
      _loopStart = now;
    }
    _frame.value++;
  }

  /// The glitch of this moment, or null when the headline is clean.
  RgbGlitchHeadlineFrame? glitch() {
    final b = _block;
    if (b == null || reducedMotion) return null;
    final t = widget.previewTime;
    if (t != null) return _loopFrame(t % _M.loop, b);
    final tear = _tear;
    if (tear != null) {
      final step = ((now - tear.$3) / _M.step).floor();
      _glitch.make(101, step, _M.jam, b);
      final half = b.capHeight * .28;
      _glitch.addBand(tear.$1 - half, tear.$1 + half, tear.$2);
      final split = math.min(tear.$2.abs() * .12, b.capHeight * .2);
      final s = math.max(_glitch.split.abs(), split);
      _glitch.split = tear.$2 < 0 ? -s : s;
      return _glitch;
    }
    final shot = _shot;
    if (shot != null) {
      final e = now - shot.$1;
      if (e >= 0 && e < shot.$2) return _burstFrame(shot.$4, e, shot.$3, b);
    }
    if (!widget.autoPlay || _held) return null;
    return _loopFrame((now - _loopStart) % _M.loop, b);
  }

  RgbGlitchHeadlineFrame? _loopFrame(double e, RgbGlitchHeadlineBlock b) {
    for (final burst in _M.bursts) {
      if (e >= burst.start && e < burst.start + burst.duration) {
        return _burstFrame(burst.seed, e - burst.start, burst.amount, b);
      }
    }
    return null;
  }

  RgbGlitchHeadlineFrame _burstFrame(
    int seed,
    double e,
    double amount,
    RgbGlitchHeadlineBlock b,
  ) {
    final step = (e / _M.step).floor();
    final strength =
        amount * (.55 + .45 * RgbGlitchHeadlineFrame.random(seed * 977 + step));
    _glitch.make(seed, step, strength, b);
    return _glitch;
  }

  /// The LIVE dot's pulse, 0...1.
  double get pulse {
    if (reducedMotion) return 1;
    final t = widget.previewTime ?? now - _loopStart;
    return .5 + .5 * math.cos(2 * math.pi * t / _M.pulse);
  }

  void _pointerDown(PointerDownEvent e) {
    if (_previewing) return;
    _dragging = true;
    _held = true;
    _touches++;
    _settleAt = null;
    _down = e.position;
    HapticFeedback.lightImpact();
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_dragging || reducedMotion) return;
    final d = e.position - _down;
    if (d.distance <= 6 && _tear == null) return;
    final limit = _size.width * .4;
    final dx = (d.dx * .9).clamp(-limit, limit);
    final y = e.localPosition.dy;
    final tear = _tear;
    _tear = tear == null ? (y, dx, now) : (y, dx, tear.$3);
    final notch = (dx / 40).truncate();
    if (notch != _tick) {
      _tick = notch;
      HapticFeedback.selectionClick();
    }
    _frame.value++;
  }

  void _pointerUp(PointerEvent e) {
    if (!_dragging) return;
    _dragging = false;
    _touches++;
    _tick = 0;
    _settleAt = now + _M.idle;
    if (!reducedMotion) {
      final released = _tear != null;
      _tear = null;
      _shot = (
        now,
        released ? _M.release : _M.tap,
        released ? _M.releaseAmount : _M.tapAmount,
        300 + _touches,
      );
      HapticFeedback.heavyImpact();
    }
    wake();
  }

  void _layout() {
    final key = '${widget.lines.join('\u0001')}|$_size';
    if (_blockKey == key && _block != null) return;
    _blockKey = key;
    // Each line at 100 pt with its tracking, less the tracking after its last letter.
    var widest = 1.0;
    for (final line in widget.lines) {
      widest = math.max(widest, _lineWidth(line, 100));
    }
    final size = math.min((_size.width - 48) / widest * 100, _M.maxSize);
    final cap = _M.capHeight * size;
    final step = size * _M.leading;
    final height = cap + step * math.max(0, widget.lines.length - 1);
    final centreY = _size.height * _M.centre;
    final top = centreY - height / 2;
    _block = RgbGlitchHeadlineBlock(
      size: size,
      top: top,
      bottom: top + height,
      capHeight: cap,
      centreX: _size.width / 2,
      centreY: centreY,
    );
  }

  static double _lineWidth(String line, double size) => math.max(
    textPainter(line, _jost(size, const Color(0xFFFFFFFF))).width -
        _M.tracking * size,
    1,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _size = constraints.biggest;
      _insets = MediaQuery.paddingOf(context);
      _layout();
      final b = _block!;
      final buttonTop = _buttonTop(b);
      return Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: _pointerUp,
              onPointerCancel: _pointerUp,
              child: Semantics(
                header: true,
                label: widget.lines
                    .map((l) => l[0] + l.substring(1).toLowerCase())
                    .join(' '),
                hint: 'Tap to interfere, drag to tear.',
                child: CustomPaint(painter: _GlitchPainter(this, _frame)),
              ),
            ),
          ),
          Positioned(
            left: (_size.width - 168) / 2,
            top: buttonTop,
            width: 168,
            height: 48,
            child: Semantics(
              button: true,
              label: widget.action,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final callback = widget.onAction;
                  if (callback != null) scheduleMicrotask(callback);
                },
              ),
            ),
          ),
        ],
      );
    },
  );

  TextPainter _subtitle() => textPainter(
    widget.subtitle,
    typeStyle(15, rgb(0xFFFFFF, .6)),
    width: _size.width - 64,
    align: TextAlign.center,
    maxLines: 2,
  );

  double _buttonTop(RgbGlitchHeadlineBlock b) =>
      b.bottom + b.capHeight * .5 + 28 + _subtitle().height + 24;
}

class _GlitchPainter extends CustomPainter {
  _GlitchPainter(this.state, ValueNotifier<int> frame) : super(repaint: frame);
  final RgbGlitchHeadlineState state;

  static final _shear = Float64List(16)
    ..[0] = 1
    ..[5] = 1
    ..[10] = 1
    ..[15] = 1;
  static final _plus = Paint()..blendMode = BlendMode.plus;

  /// The headline in one colour, each line centred, baselines a leading apart.
  static void _headline(
    Canvas canvas,
    RgbGlitchHeadlineState s,
    RgbGlitchHeadlineBlock b,
    Color colour,
  ) {
    final lines = s.widget.lines;
    final step = b.size * _M.leading;
    for (var i = 0; i < lines.length; i++) {
      final p = textPainter(lines[i], _jost(b.size, colour));
      final width = p.width - _M.tracking * b.size;
      paintBaseline(
        canvas,
        p,
        (s._size.width - width) / 2,
        b.top + b.capHeight + step * i,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final b = state._block;
    if (b == null) return;
    final full = Offset.zero & size;
    canvas.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(b.centreX, b.centreY),
          size.height * .7,
          [rgb(_lift), rgb(_back)],
        ),
    );

    final cap = b.capHeight;
    final top = b.top - cap * .5;
    final bottom = b.bottom + cap * .5;
    final frame = state.glitch();
    if (frame != null) {
      frame.strips(top, bottom);
      // The red and cyan copies add up (plus lighter), then the white one on top.
      for (var layer = 0; layer < 3; layer++) {
        final additive = layer < 2;
        final colour = rgb(layer == 0 ? _red : (layer == 1 ? _cyan : 0xFFFFFF));
        final shift = layer == 0
            ? frame.split
            : (layer == 1 ? -frame.split : 0.0);
        if (additive) canvas.saveLayer(full, _plus);
        for (var i = 0; i < frame.stripCount; i++) {
          if (frame.stripHidden[i] && !additive) continue;
          canvas.save();
          canvas.clipRect(
            Rect.fromLTRB(0, frame.stripY0[i], size.width, frame.stripY1[i]),
          );
          canvas.translate(frame.stripDx[i] + frame.jolt + shift, 0);
          if (frame.shear != 0) {
            _shear
              ..[4] = -frame.shear
              ..[12] = frame.shear * b.centreY;
            canvas.transform(_shear);
          }
          _headline(canvas, state, b, colour);
          canvas.restore();
        }
        if (additive) canvas.restore();
      }
      for (var j = 0; j < frame.noiseCount; j++) {
        final y = frame.noiseY[j];
        final a = frame.noiseAlpha[j];
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, 1),
          Paint()..color = rgb(0xFFFFFF, a),
        );
        canvas.drawRect(
          Rect.fromLTWH(0, y + 2, size.width, 1),
          Paint()..color = rgb(_cyan, a * .6),
        );
      }
    } else {
      _headline(canvas, state, b, rgb(0xFFFFFF));
    }

    // Scan lines over the headline: a 1 pt dark line every 4 pt.
    final scan = Paint()..color = rgb(_back, .2);
    for (var y = top; y < bottom; y += 4) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), scan);
    }

    _chrome(canvas, size, b);
  }

  void _chrome(Canvas canvas, Size size, RgbGlitchHeadlineBlock b) {
    final w = size.width;
    final widget = state.widget;
    final insets = state._insets;

    // The top row: channel and programme on the left, the pulsing LIVE dot on the right.
    final rowTop = insets.top + 16;
    void centred(TextPainter p, double x) =>
        p.paint(canvas, Offset(x, rowTop + (20 - p.height) / 2));
    final channel = textPainter(
      widget.channel.toUpperCase(),
      _mono(12, rgb(0xFFFFFF, .75), FontWeight.w600, 2),
    );
    centred(channel, 24);
    final live = textPainter(
      widget.live.toUpperCase(),
      _mono(12, rgb(_red), FontWeight.w600, 2),
    );
    final liveX = w - 24 - live.width;
    centred(live, liveX);
    final dotX = liveX - 10 - 7;
    canvas.drawCircle(
      Offset(dotX + 3.5, rowTop + 10),
      3.5,
      Paint()..color = rgb(_red, .35 + .65 * state.pulse),
    );
    final programmeX = 24 + channel.width + 10;
    final room = math.max(0.0, dotX - 12 - programmeX);
    final programme = textPainter(
      widget.programme.toUpperCase(),
      _mono(12, rgb(0xFFFFFF, .38), FontWeight.w400, 2),
      maxLines: 1,
    );
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(programmeX, rowTop - 4, room, 28));
    centred(programme, programmeX);
    canvas.restore();

    // The subtitle and the outlined button under the headline.
    final subTop = b.bottom + b.capHeight * .5 + 28;
    final sub = state._subtitle();
    sub.paint(canvas, Offset(32, subTop));
    final buttonTop = state._buttonTop(b);
    final button = Rect.fromLTWH((w - 168) / 2, buttonTop, 168, 48);
    canvas.drawRRect(
      RRect.fromRectAndRadius(button.deflate(.5), const Radius.circular(23.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .4),
    );
    final label = textPainter(
      widget.action,
      typeStyle(15, rgb(0xFFFFFF), weight: FontWeight.w500, kerning: .4),
    );
    label.paint(
      canvas,
      Offset(
        button.center.dx - label.width / 2,
        button.center.dy - label.height / 2,
      ),
    );

    // The hint at the bottom.
    final hint = textPainter(
      widget.hint.toUpperCase(),
      _mono(11, rgb(0xFFFFFF, .34), FontWeight.w500, 1.6),
    );
    final hintTop = size.height - math.max(insets.bottom, 16.0) - 24 - 14;
    final scale = math.min(1.0, math.max(.8, w / hint.width));
    canvas.save();
    canvas.translate(w / 2, hintTop + hint.height / 2);
    canvas.scale(scale);
    hint.paint(canvas, Offset(-hint.width / 2, -hint.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlitchPainter old) => old.state != state;
}
