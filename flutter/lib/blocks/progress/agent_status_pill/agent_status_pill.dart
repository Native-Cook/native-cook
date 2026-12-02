import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = AgentStatusPillMotion;

/// The pill's material shader, loaded once.
abstract final class AgentStatusPillResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/progress/agent_status_pill/pill.frag',
    );
  }
}

/// Atlas, a trip assistant's chat: a glass pill whose living material and label cross-fade through
/// Thinking, Searching, Planning and Writing while the checklist under it ticks off each step. A tap
/// on the pill skips to the current step's fade and keeps playing (as in Swift).
class AgentStatusPill extends StatefulWidget {
  const AgentStatusPill({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the four steps in an 8.8 s loop; off, the first step holds still.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [AgentStatusPillMotion.loop]).
  final double? previewTime;

  @override
  State<AgentStatusPill> createState() => AgentStatusPillState();
}

class AgentStatusPillState extends State<AgentStatusPill>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  ui.FragmentShader? shader;
  double _clock = 0;
  EdgeInsets insets = EdgeInsets.zero;

  bool get _plays =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  /// The loop time drawn.
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    return _plays ? _clock : _M.rest;
  }

  @override
  void initState() {
    super.initState();
    if (AgentStatusPillResources.ready) {
      shader = AgentStatusPillResources.program!.fragmentShader();
    } else {
      AgentStatusPillResources.load().then((_) {
        if (!mounted) return;
        shader = AgentStatusPillResources.program!.fragmentShader();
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
  void didUpdateWidget(AgentStatusPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  bool get moving => _plays;

  @override
  void onTick(double now, double dt) {
    _clock = (_clock + dt) % _M.loop;
    if (_M.loop - _clock < 1e-9) _clock = 0;
    _repaint.value++;
  }

  /// Swift's `skipAhead`: jump to the current step's fade, with a light tap.
  void skipAhead() {
    if (!_plays) return;
    _clock = _M.skip(_clock);
    HapticFeedback.lightImpact();
    _repaint.value++;
  }

  Rect pillRect(Size size) {
    final y = size.height * .4 - _M.pillHeight / 2;
    return Rect.fromLTWH(
      (size.width - _M.pillWidth) / 2,
      y,
      _M.pillWidth,
      _M.pillHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0x15171A),
      child: LayoutBuilder(
        builder: (context, box) {
          final pill = pillRect(box.biggest);
          return Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Atlas trip assistant, working on your request',
                  hint: 'Tap the status pill to skip ahead',
                  child: CustomPaint(painter: _painter, size: Size.infinite),
                ),
              ),
              Positioned.fromRect(
                rect: pill,
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Agent status. Tap to skip ahead.',
                  onTap: skipAhead,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: skipAhead,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final AgentStatusPillState s;
  final _modes = Float64List(4);
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _bubble = Path();
  final _check = Path();
  final _arrow = Path();
  final _shaderPaint = Paint();
  final _rimPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  Shader? _rim;

  static final _labelStyle =
      typeStyle(
        22,
        rgb(0xFFFFFF),
        weight: FontWeight.w600,
        kerning: .35,
      ).copyWith(
        shadows: const [Shadow(color: Color(0x59000000), blurRadius: 4.33)],
      );

  static final _white = rgb(0xFFFFFF);
  static final _ink = rgb(0x15171A);

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.time;
    _M.modes(t, _modes);
    _chrome(canvas, size);
    final pill = s.pillRect(size);
    _pill(canvas, pill, t);
    _steps(canvas, Offset(40, pill.bottom + 34), t);
  }

  void _chrome(Canvas canvas, Size size) {
    final top = s.insets.top, bottom = s.insets.bottom;
    // Header: "Atlas" and "Trip assistant" centred in a 34 pt row.
    final atlas = textPainter(
      'Atlas',
      typeStyle(20, _white, weight: FontWeight.w800, kerning: .38),
    );
    atlas.paint(canvas, Offset(20, top + 8 + (34 - atlas.height) / 2));
    final trip = textPainter(
      'Trip assistant',
      typeStyle(14, rgb(0xFFFFFF, .5), weight: FontWeight.w600, kerning: -.15),
    );
    trip.paint(
      canvas,
      Offset(size.width - 20 - trip.width, top + 8 + (34 - trip.height) / 2),
    );

    // The user's bubble: 22 pt lines, 16/12 padding, the tail corner bottom right.
    final bubbleWidth = math.min(290.0, size.width - 40);
    final text = textPainter(
      'Plan me three slow days in Lisbon in May — good coffee, no rush.',
      typeStyle(16, _white, lineHeight: 22, kerning: -.31),
      width: bubbleWidth - 32,
    );
    final box = Rect.fromLTWH(
      size.width - 20 - bubbleWidth,
      top + 64,
      bubbleWidth,
      text.height + 24,
    );
    _bubble
      ..reset()
      ..addRRect(
        RRect.fromRectAndCorners(
          box,
          topLeft: const Radius.circular(22),
          topRight: const Radius.circular(22),
          bottomLeft: const Radius.circular(22),
          bottomRight: const Radius.circular(6),
        ),
      );
    canvas.drawPath(_bubble, _fill..color = rgb(0x2A2D33));
    text.paint(canvas, box.topLeft + const Offset(16, 12));

    // The follow-up field and its send button.
    final field = Rect.fromLTWH(
      16,
      size.height - bottom - 12 - 54,
      size.width - 32,
      54,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(field, const Radius.circular(27)),
      _fill..color = rgb(0x22252A),
    );
    final hint = textPainter(
      'Ask a follow-up…',
      typeStyle(16, rgb(0xFFFFFF, .45), kerning: -.31),
    );
    hint.paint(
      canvas,
      Offset(field.left + 20, field.center.dy - hint.height / 2),
    );
    final c = Offset(field.right - 6 - 21, field.center.dy);
    canvas.drawCircle(c, 21, _fill..color = _white);
    // "↑" in 20 pt heavy, drawn as a path.
    _arrow
      ..reset()
      ..moveTo(c.dx, c.dy + 7)
      ..lineTo(c.dx, c.dy - 7)
      ..moveTo(c.dx - 5.5, c.dy - 1.5)
      ..lineTo(c.dx, c.dy - 7)
      ..lineTo(c.dx + 5.5, c.dy - 1.5);
    canvas.drawPath(
      _arrow,
      _stroke
        ..color = _ink
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _pill(Canvas canvas, Rect r, double t) {
    final shader = s.shader;
    final capsule = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    if (shader != null) {
      shader
        ..setFloat(0, _M.pillWidth)
        ..setFloat(1, _M.pillHeight)
        ..setFloat(2, _modes[0])
        ..setFloat(3, _modes[1])
        ..setFloat(4, _modes[2])
        ..setFloat(5, _modes[3])
        ..setFloat(6, t / _M.loop * 2 * math.pi);
      canvas
        ..save()
        ..clipRRect(capsule)
        ..translate(r.left, r.top)
        ..drawRect(Offset.zero & r.size, _shaderPaint..shader = shader)
        ..restore();
    }
    // The rim: a 2 pt gradient stroke on the 298 × 82 rounded rect inside.
    final inner = r.deflate(1);
    _rim ??= ui.Gradient.linear(
      Offset(0, inner.top - 1),
      Offset(0, inner.top + 83),
      [rgb(0xFFFFFF, .85), rgb(0xFFFFFF, .15), rgb(0xFFFFFF, .6)],
      const [0, .5, 1],
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner, const Radius.circular(41)),
      _rimPaint..shader = _rim,
    );
    for (var i = 0; i < 4; i++) {
      final m = _modes[i];
      if (m <= .001) continue;
      final label = textPainter(_M.labels[i], _labelStyle);
      final o = Offset(
        r.center.dx - label.width / 2,
        r.center.dy - label.height / 2 + 6 * (1 - m),
      );
      paintGroup(canvas, (o & label.size).inflate(12), m, () {
        label.paint(canvas, o);
      });
    }
  }

  void _steps(Canvas canvas, Offset origin, double t) {
    final clear = _M.clear(t);
    final spin = _M.spin(t);
    for (var i = 0; i < 4; i++) {
      final y = origin.dy + i * 36;
      final c = Offset(origin.dx + 11, y + 11);
      final active = _M.active(i, t);
      // The spinner: a faint ring and a white quarter on top, turning.
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate(spin);
      final ring = Rect.fromCircle(center: Offset.zero, radius: 8);
      _stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter;
      canvas.drawOval(
        ring,
        _stroke..color = rgb(0xFFFFFF, .2 * (active ? 1 : .4)),
      );
      canvas.drawArc(
        ring,
        -.75 * math.pi,
        .5 * math.pi,
        false,
        _stroke..color = rgb(0xFFFFFF, active ? 1 : .4),
      );
      canvas.restore();
      if (_M.done(i, t) && clear < .999) {
        final a = 1 - clear;
        canvas.drawCircle(c, 11, _fill..color = rgb(0x3CCB7F, a));
        // "✓" in 13 pt black, drawn as a path.
        _check
          ..reset()
          ..moveTo(c.dx - 4.2, c.dy + .2)
          ..lineTo(c.dx - 1.3, c.dy + 3.2)
          ..lineTo(c.dx + 4.4, c.dy - 3.6);
        canvas.drawPath(
          _check,
          _stroke
            ..color = rgb(0x15171A, a)
            ..strokeWidth = 2.3
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      final row = textPainter(
        _M.rows[i],
        typeStyle(16, rgb(0xFFFFFF, _M.reached(i, t) ? 1 : .4), kerning: -.31),
      );
      row.paint(canvas, Offset(origin.dx + 34, y + 11 - row.height / 2));
    }
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
