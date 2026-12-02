import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';

typedef _M = WindChimeTonesMotion;

/// The room's shader, loaded once.
abstract final class WindChimeTonesResources {
  static ui.FragmentProgram? room;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    room = await ui.FragmentProgram.fromAsset(
      'lib/blocks/pickers/wind_chime_tones/room.frag',
    );
  }();
}

/// A speaker's page in an invented smart-home app: a round fabric speaker on a brass stand, three tool
/// cards and a player. Play starts a piece of wind chimes: every chime pushes the cone out, lifts the
/// light and sends a ring across the screen, and each card jumps as the ring reaches it. Power dulls
/// the speaker and stops the piece.
///
/// [autoPlay] is a 10 s loop (play, the chimes, pause) from rest to rest. A touch on play or power
/// takes over; 2 s after the last one, once paused and the rings have gone, the loop restarts.
/// Reduce Motion: no loop, the cards stay still and the rings are fainter.
/// This port is silent: the source's synthesised chimes are not played.
class WindChimeTones extends StatefulWidget {
  const WindChimeTones({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<WindChimeTones> createState() => _WindChimeTonesState();
}

/// Buttons: 0 back, 1 more, 2 power, 3-5 tools, 6 previous, 7 play, 8 next.
const _buttons = 9;

class _WindChimeTonesState extends State<WindChimeTones>
    with SingleTickerProviderStateMixin, EngineClock {
  late WindChimeTonesClock clock;
  WindChimeTonesFrame frame = WindChimeTonesFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  WindChimeTonesLayout layout = WindChimeTonesLayout(402, 874, 62, 34);

  /// Each button's press, 0...1 (PressScale's 150 ms), and which one the finger holds.
  final press = Float64List(_buttons);
  int _held = -1, _pointer = -1;
  bool _inside = false;

  bool get _preview => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    WindChimeTonesResources.load().then((_) {
      if (mounted) _repaint.value++;
    });
    clock = WindChimeTonesClock(_auto);
    _present();
  }

  @override
  bool get moving =>
      !_preview &&
      (_auto || clock.running || press.any((p) => p > 0) || _held >= 0);

  @override
  void onReducedMotion(bool reduced) {
    clock.configure(_auto);
    _present();
  }

  @override
  void didUpdateWidget(WindChimeTones old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) clock.configure(_auto);
    if (old.previewTime != widget.previewTime) _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    if (_preview) return;
    clock.step(dt, _auto);
    for (var i = 0; i < _buttons; i++) {
      final target = i == _held && _inside ? 1.0 : 0.0;
      press[i] = target > press[i]
          ? math.min(1, press[i] + dt / .15)
          : math.max(0, press[i] - dt / .15);
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      frame = _M.pinned(preview % _M.loop);
    } else {
      frame = clock.frame;
      for (; clock.selectionEvents > 0; clock.selectionEvents--) {
        HapticFeedback.selectionClick();
      }
      for (; clock.mediumEvents > 0; clock.mediumEvents--) {
        HapticFeedback.mediumImpact();
      }
    }
    _repaint.value++;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  // MARK: buttons

  /// Each button's untransformed rect (before its card's ride).
  Rect buttonRect(int i) {
    final l = layout;
    switch (i) {
      case 0:
        return Rect.fromCenter(
          center: Offset(45 * l.sx, l.y(103)),
          width: 44,
          height: 44,
        );
      case 1:
        return Rect.fromCenter(
          center: Offset(356 * l.sx, l.y(104)),
          width: 44,
          height: 44,
        );
      case 2:
        return Rect.fromCenter(
          center: Offset(317 * l.sx, l.y(292)),
          width: 64,
          height: 64,
        );
      case 3 || 4 || 5:
        return Rect.fromLTWH(l.toolX(i - 3), l.y(510), 94 * l.sx, 90 * l.k);
      default:
        final x = const [108.0, 203, 290][i - 6] * l.sx;
        return Rect.fromCenter(
          center: Offset(x, l.y(776)),
          width: 48,
          height: 48,
        );
    }
  }

  int _hit(Offset p) {
    for (var i = 0; i < _buttons; i++) {
      if (buttonRect(i).contains(p)) return i;
    }
    return -1;
  }

  void _down(PointerDownEvent e) {
    if (_preview || _pointer >= 0) return;
    final i = _hit(e.localPosition);
    if (i < 0) return;
    _pointer = e.pointer;
    _held = i;
    _inside = true;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _inside = buttonRect(_held).inflate(16).contains(e.localPosition);
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    final i = _held;
    _pointer = -1;
    _held = -1;
    if (!cancelled && buttonRect(i).inflate(16).contains(e.localPosition)) {
      _trigger(i);
    }
    wake();
  }

  void _trigger(int i) {
    if (i == 2) clock.togglePower();
    if (i == 7) clock.togglePlay();
    setState(() {});
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        layout = WindChimeTonesLayout(
          box.maxWidth,
          box.maxHeight,
          insets.top,
          insets.bottom,
        );
        const labels = [
          'Back',
          'More',
          'Power',
          'AirPlay',
          'EQ',
          'Add to pair',
          'Previous',
          'Play',
          'Next',
        ];
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: (e) => _up(e, cancelled: true),
                child: CustomPaint(painter: _painter),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: layout.y(90) - 10,
              height: 20,
              child: Semantics(header: true, label: 'Halden Audio'),
            ),
            for (var i = 0; i < _buttons; i++)
              Positioned.fromRect(
                rect: buttonRect(i),
                child: Semantics(
                  button: true,
                  toggled: i == 2 ? clock.isOn : null,
                  label: i == 7
                      ? (frame.playing ? 'Pause' : 'Play')
                      : labels[i],
                  value: i == 2 ? (clock.isOn ? 'On' : 'Off') : null,
                  onTap: () => _trigger(i),
                ),
              ),
          ],
        );
      },
    );
  }
}

// MARK: icons

/// SVG's absolute M/L/H/V/A/Z, as Swift's `path(_:)`.
Path _svg(String d) {
  final tokens = RegExp(
    r'[A-Za-z]|[-+]?(?:[0-9]*\.)?[0-9]+',
  ).allMatches(d).map((m) => m.group(0)!).toList();
  final p = Path();
  var x = 0.0, y = 0.0, ox = 0.0, oy = 0.0, i = 0, command = 'M';
  double number() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Za-z]').hasMatch(tokens[i])) command = tokens[i++];
    switch (command) {
      case 'M':
        x = number();
        y = number();
        p.moveTo(x, y);
        ox = x;
        oy = y;
        command = 'L';
      case 'L':
        x = number();
        y = number();
        p.lineTo(x, y);
      case 'H':
        x = number();
        p.lineTo(x, y);
      case 'V':
        y = number();
        p.lineTo(x, y);
      case 'Z':
        p.close();
        x = ox;
        y = oy;
      case 'A':
        final rx = number(), ry = number();
        number();
        final large = number() != 0, sweep = number() != 0;
        x = number();
        y = number();
        p.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          largeArc: large,
          clockwise: sweep,
        );
    }
  }
  return p;
}

class _Mark {
  const _Mark(
    this.path, {
    this.stroke = 0,
    this.color = const Color(0xFFFFFFFF),
  });
  final Path path;
  final double stroke;
  final Color color;
}

class _Icon {
  const _Icon(this.width, this.height, this.marks);
  final double width, height;
  final List<_Mark> marks;
}

Path _oval(double x, double y, double w, double h) =>
    Path()..addOval(Rect.fromLTWH(x, y, w, h));
Path _round(double x, double y, double w, double h, double r) =>
    Path()..addRRect(RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r)));

const _soft = Color(0xFFC9C9CC);

final _back = _Icon(10, 16, [
  _Mark(_svg('M8 1.5 L1.8 8 L8 14.5'), stroke: 1.9),
]);
final _more = _Icon(4, 16, [
  _Mark(_oval(.2, 1.2, 3.6, 3.6)),
  _Mark(_oval(.2, 11.2, 3.6, 3.6)),
]);
final _power = _Icon(22, 22, [
  _Mark(_svg('M11 2.5 V10.5 M6.2 5.3 A7.5 7.5 0 1 0 15.8 5.3'), stroke: 2),
]);
final _tools = [
  _Icon(22, 20, [
    _Mark(_round(1.5, 1.5, 19, 13, 2), stroke: 1.6),
    _Mark(_svg('M11 11 L16 18.5 H6 Z')),
  ]),
  _Icon(24, 20, [
    for (var i = 0; i < 6; i++)
      _Mark(
        _svg(
          'M${2 + i * 4} ${10 - const [3, 6, 9, 5, 7, 2][i]} '
          'V${10 + const [3, 6, 9, 5, 7, 2][i]}',
        ),
        stroke: 1.8,
      ),
  ]),
  _Icon(20, 20, [
    _Mark(
      _svg(
        'M8.5 11.5 L11.5 8.5 M7 8 L5 10 A3.5 3.5 0 0 0 10 15 L12 13 '
        'M13 12 L15 10 A3.5 3.5 0 0 0 10 5 L8 7',
      ),
      stroke: 1.7,
    ),
  ]),
];
final _speaker = _Icon(30, 30, [
  _Mark(_svg('M4 11 H9 L16 5 V25 L9 19 H4 Z'), color: _soft),
  _Mark(
    _svg('M20 10 A6 6 0 0 1 20 20 M23 7 A10 10 0 0 1 23 23'),
    stroke: 1.8,
    color: _soft,
  ),
]);
final _previous = _Icon(30, 22, [
  _Mark(_svg('M14 2 L3 11 L14 20 Z M27 2 L16 11 L27 20 Z')),
]);
final _next = _Icon(30, 22, [
  _Mark(_svg('M3 2 L14 11 L3 20 Z M16 2 L27 11 L16 20 Z')),
]);
final _play = _Icon(24, 30, [_Mark(_svg('M3 2 L22 15 L3 28 Z'))]);
final _pause = _Icon(24, 28, [
  _Mark(_round(3, 2, 6, 24, 1.5)),
  _Mark(_round(15, 2, 6, 24, 1.5)),
]);

// MARK: painting

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _WindChimeTonesState state;

  static const _card = Color(0xFF3A3A3B);
  static const _red = Color(0xFFF0453A);
  static const _white = Color(0xFFFFFFFF);
  static const _title = TextStyle(
    fontFamily: 'WindChimeTonesInterSemiBold',
    fontSize: 14.5,
    color: _white,
  );
  static const _toolText = TextStyle(
    fontFamily: 'WindChimeTonesInterMedium',
    fontSize: 11.5,
    color: _white,
  );
  static const _track = TextStyle(
    fontFamily: 'WindChimeTonesInterRegular',
    fontSize: 13,
    color: Color(0x52FFFFFF),
  );
  static const _toolNames = ['AirPlay', 'EQ', 'Add to pair'];
  static final _press = Cubic(.23, 1, .32, 1);

  final _texts = <String, TextPainter>{};
  double _trackWidth = -1;
  bool _watching = false;

  TextPainter _text(String s, TextStyle style) => _texts[s] ??= TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  void _fontsChanged() {
    for (final p in _texts.values) {
      p.dispose();
    }
    _texts.clear();
  }

  ui.FragmentShader? _room;
  final _rings = Float64List(16);
  final _pose = WindChimeTonesPose();
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _shadow = Paint()
    ..color = const Color(0x59000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  final _layer = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    }
    final s = state, l = s.layout, f = s.frame;
    final reduced = s.reducedMotion;
    _drawRoom(canvas, size, l, f, reduced);

    _drawButtonIcon(canvas, 0, _back);
    _drawButtonIcon(canvas, 1, _more);
    for (final (text, y) in [('Halden Audio', 90.0), ('Speaker', 117.0)]) {
      final p = _text(text, _title);
      p.paint(canvas, Offset((l.w - p.width) / 2, l.y(y) - 10 + 1 / 3));
    }

    // Power.
    f.ride(l.powerBody, reduced, _pose);
    _ride(canvas, s.buttonRect(2), () {
      final r = s.buttonRect(2);
      _pressed(canvas, 2, r, () {
        canvas
          ..drawCircle(r.center.translate(0, 6), 32, _shadow)
          ..drawCircle(
            r.center,
            32,
            _fill..color = s.clock.isOn ? _white : const Color(0xFF5A5A5C),
          );
        _icon(canvas, _power, r.center, s.clock.isOn ? _red : _white);
      });
    });

    // The tool cards.
    for (var i = 0; i < 3; i++) {
      final r = s.buttonRect(3 + i);
      f.ride(l.toolBody(i), reduced, _pose);
      _ride(canvas, r, () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(16)),
          _fill..color = _card,
        );
        _pressed(canvas, 3 + i, r, () {
          final icon = _tools[i];
          final label = _text(_toolNames[i], _toolText);
          final h = icon.height + 12 + label.height;
          final top = r.top + (r.height - h) / 2;
          _icon(canvas, icon, Offset(r.center.dx, top + icon.height / 2));
          label.paint(
            canvas,
            Offset(
              r.center.dx - label.width / 2,
              top + icon.height + 12 + 1 / 3,
            ),
          );
        });
      });
    }

    // The player.
    final card = Rect.fromLTWH(37 * l.sx, l.y(625), 327 * l.sx, 195 * l.k);
    f.ride(l.playerBody, reduced, _pose);
    _ride(canvas, card, () => _drawPlayer(canvas, card, l, f));

    // The finger the loop shows on play and pause.
    if (f.finger > 0) {
      final c = Offset(203 * l.sx, l.y(776));
      final k = 1 - .12 * f.press;
      canvas
        ..drawCircle(
          c,
          22 * k,
          _fill..color = _white.withValues(alpha: .1 * f.finger),
        )
        ..drawCircle(
          c,
          (22 - .75) * k,
          _stroke
            ..color = _white.withValues(alpha: .6 * f.finger)
            ..strokeWidth = 1.5 * k,
        );
    }
  }

  void _drawRoom(
    Canvas canvas,
    Size size,
    WindChimeTonesLayout l,
    WindChimeTonesFrame f,
    bool reduced,
  ) {
    final program = WindChimeTonesResources.room;
    if (program == null) {
      canvas.drawRect(
        Offset.zero & size,
        _fill..color = const Color(0xFF2A2A2B),
      );
      return;
    }
    final sh = _room ??= program.fragmentShader();
    _M.ringsAt(f.music, f.cut, f.laps, _rings);
    if (reduced) {
      for (var i = 1; i < 16; i += 2) {
        _rings[i] *= .4;
      }
    }
    sh
      ..setFloat(0, f.time)
      ..setFloat(1, l.cx)
      ..setFloat(2, l.cy)
      ..setFloat(3, l.radius)
      ..setFloat(4, f.kick)
      ..setFloat(5, f.power)
      ..setFloat(6, f.glow)
      ..setFloat(7, 0);
    for (var i = 0; i < 16; i++) {
      sh.setFloat(8 + i, _rings[i]);
    }
    _fill
      ..shader = sh
      ..color = _white;
    canvas.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;
  }

  void _drawPlayer(
    Canvas canvas,
    Rect card,
    WindChimeTonesLayout l,
    WindChimeTonesFrame f,
  ) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(card, const Radius.circular(20)),
      _fill..color = _card,
    );
    _icon(canvas, _speaker, Offset(83 * l.sx, l.y(676)));
    final now = _text('Now playing', _title);
    now.paint(canvas, Offset(128 * l.sx, l.y(664) - 10 + 1 / 3));
    final width = 200 * l.sx;
    if (width != _trackWidth) {
      _texts.remove('track')?.dispose();
      _trackWidth = width;
    }
    final track = _texts['track'] ??= TextPainter(
      text: const TextSpan(
        text: 'Harbour Chimes – Tones at Dusk',
        style: _track,
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width);
    track.paint(canvas, Offset(128 * l.sx, l.y(694) - 9));
    final bar = Rect.fromLTWH(63 * l.sx, l.y(724), (338 - 63) * l.sx, 2);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(bar, const Radius.circular(1)))
      ..drawRect(bar, _fill..color = const Color(0x2EFFFFFF))
      ..drawRect(
        Rect.fromLTWH(bar.left, bar.top, bar.width * f.progress, 2),
        _fill..color = const Color(0xFFE6E6E8),
      )
      ..restore();
    _drawButtonIcon(canvas, 6, _previous);
    _drawButtonIcon(canvas, 7, f.playing ? _pause : _play);
    _drawButtonIcon(canvas, 8, _next);
  }

  void _drawButtonIcon(Canvas canvas, int i, _Icon icon) {
    final r = state.buttonRect(i);
    _pressed(canvas, i, r, () => _icon(canvas, icon, r.center));
  }

  /// PressScale: 0.96 while held (opacity 0.72 under Reduce Motion).
  void _pressed(Canvas canvas, int i, Rect r, VoidCallback draw) {
    final k = _press.transform(state.press[i].clamp(0.0, 1.0));
    if (k <= 0) {
      draw();
      return;
    }
    if (state.reducedMotion) {
      canvas.saveLayer(
        r.inflate(12),
        _layer..color = _white.withValues(alpha: 1 - .28 * k),
      );
      draw();
      canvas.restore();
      return;
    }
    final scale = 1 - .04 * k;
    canvas
      ..save()
      ..translate(r.center.dx, r.center.dy)
      ..scale(scale)
      ..translate(-r.center.dx, -r.center.dy);
    draw();
    canvas.restore();
  }

  /// A card's ride (RN's T · R · S about its centre), from [_pose].
  void _ride(Canvas canvas, Rect r, VoidCallback draw) {
    final p = _pose;
    if (p.x == 0 &&
        p.y == 0 &&
        p.rotation == 0 &&
        p.scaleX == 1 &&
        p.scaleY == 1) {
      draw();
      return;
    }
    canvas
      ..save()
      ..translate(r.center.dx + p.x, r.center.dy + p.y)
      ..rotate(p.rotation)
      ..scale(p.scaleX, p.scaleY)
      ..translate(-r.center.dx, -r.center.dy);
    draw();
    canvas.restore();
  }

  void _icon(Canvas canvas, _Icon icon, Offset center, [Color? tint]) {
    canvas
      ..save()
      ..translate(center.dx - icon.width / 2, center.dy - icon.height / 2);
    for (final m in icon.marks) {
      if (m.stroke > 0) {
        canvas.drawPath(
          m.path,
          _stroke
            ..color = tint ?? m.color
            ..strokeWidth = m.stroke,
        );
      } else {
        canvas.drawPath(m.path, _fill..color = tint ?? m.color);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
