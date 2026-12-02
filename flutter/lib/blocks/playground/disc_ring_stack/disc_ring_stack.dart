import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// Token Hall: a row of arcade tokens on a ledge that slides 24 pt/s; every 1.5 s one token pops up,
/// turns to face the viewer, wobbles and sinks back while its row in the footer fades in.
/// Dragging takes the row over, a tap pops the nearest token; 2 s after the last touch the film
/// resumes at the phase just after a pop (as in Swift, with no ease back).
class DiscRingStack extends StatefulWidget {
  const DiscRingStack({
    super.key,
    this.title = 'Your token wall',
    this.autoPlay = true,
    this.previewTime,
  });

  final String title;
  final bool autoPlay;

  /// Freezes the film at this loop time (`% loop`).
  final double? previewTime;

  static const double loop = DiscRingStackMotion.loop;

  @override
  State<DiscRingStack> createState() => DiscRingStackState();
}

class DiscRingStackState extends State<DiscRingStack>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  double origin = 0;
  bool manual = false;
  bool touching = false;
  double lastTouch = -10;
  double grabbed = 0;
  double userShift = 0;
  double userPop = -10;
  int userSlot = 0;
  DiscRingStackWall idleWall = DiscRingStackWall.rest;
  int touchVersion = 0;

  Offset? _down;
  Duration _downStamp = Duration.zero;
  bool _panning = false;

  DiscRingStackWall get wall {
    final preview = widget.previewTime;
    if (preview != null) return DiscRingStackMotion.wall(preview);
    if (reducedMotion) return DiscRingStackWall.rest;
    if (manual) {
      final (up, wobble) = DiscRingStackMotion.pop(now - userPop);
      return DiscRingStackWall(userShift, userSlot, up, wobble);
    }
    if (!widget.autoPlay) return idleWall;
    return DiscRingStackMotion.wall(now - origin);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || manual);

  @override
  void onTick(double now, double dt) {
    if (manual && !touching && touchVersion > 0) {
      final age = now - userPop;
      if (now - lastTouch > 2 && (age > 1.3 || age < 0)) {
        idleWall = DiscRingStackWall(userShift, userSlot, 0, 0);
        final shift = DiscRingStackMotion.modulo(userShift, 216);
        final phase = ((shift / 24) / 1.5).floor() * 1.5 + 1.31;
        origin = now - phase;
        userShift = 0;
        manual = false;
      }
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  void didUpdateWidget(DiscRingStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  void _takeOver() {
    if (!manual) {
      final current = wall;
      manual = true;
      userShift = current.shift;
      userSlot = current.slot;
      userPop = current.up > .001 ? now - .9 : -10;
    }
    lastTouch = now;
  }

  bool get _ignores => reducedMotion || widget.previewTime != null;

  void _onDown(PointerDownEvent e) {
    if (_ignores) return;
    _down = e.localPosition;
    _downStamp = e.timeStamp;
    _panning = false;
  }

  void _onMove(PointerMoveEvent e) {
    final down = _down;
    if (_ignores || down == null) return;
    final d = e.localPosition - down;
    if (!_panning && d.distance >= 6) {
      _takeOver();
      _panning = true;
      touching = true;
      grabbed = userShift;
      touchVersion++;
      wake();
    }
    if (_panning) {
      userShift = grabbed - d.dx;
      lastTouch = now;
      _frame.value++;
    }
  }

  void _onUp(PointerUpEvent e) {
    if (_ignores || _down == null) return;
    if (_panning) {
      touching = false;
      lastTouch = now;
      touchVersion++;
    } else if ((e.timeStamp - _downStamp).inMilliseconds <= 500) {
      popNearest();
    }
    _panning = false;
    _down = null;
  }

  void _onCancel(PointerCancelEvent e) {
    if (_panning) {
      touching = false;
      lastTouch = now;
      touchVersion++;
    }
    _panning = false;
    _down = null;
  }

  /// A tap: pops the token nearest the centre.
  void popNearest() {
    if (_ignores) return;
    _takeOver();
    userSlot = (userShift / DiscRingStackMotion.gap + .5).floor();
    userPop = now;
    HapticFeedback.lightImpact();
    touchVersion++;
    wake();
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Semantics(
      container: true,
      label: 'A row of arcade tokens. Drag to slide, tap to pop one.',
      onTap: popNearest,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onDown,
        onPointerMove: _onMove,
        onPointerUp: _onUp,
        onPointerCancel: _onCancel,
        child: ClipRect(
          child: CustomPaint(
            painter: _DiscRingStackPainter(this, padding, _frame),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _Token {
  const _Token(this.name, this.face, this.deep, this.count);
  final String name;
  final int face, deep, count;
}

const _tokens = [
  _Token('Star token', 0xFFB23F, 0xE8650F, 12),
  _Token('Bolt token', 0x5AA8FF, 0x1F4FD8, 7),
  _Token('Leaf token', 0x3FD58A, 0x0F8A4A, 21),
  _Token('Heart token', 0xFF6A6A, 0xC8202E, 4),
  _Token('Moon token', 0xA98BFF, 0x5B2BD8, 9),
  _Token('Crown token', 0xE8C27A, 0xA8762A, 2),
];

const _background = 0x07070A;

final List<Path> _icons = [
  for (final kind in ['star', 'bolt', 'leaf', 'heart', 'moon', 'crown'])
    _icon(kind),
];

Path _icon(String kind) {
  final p = Path();
  switch (kind) {
    case 'star':
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5;
        final r = i.isEven ? 1.0 : .45;
        i == 0
            ? p.moveTo(math.cos(a) * r, math.sin(a) * r)
            : p.lineTo(math.cos(a) * r, math.sin(a) * r);
      }
    case 'bolt':
      p.moveTo(.2, -1);
      for (final (x, y) in const [
        (-.55, .12),
        (-.02, .12),
        (-.25, 1.0),
        (.55, -.15),
        (.02, -.15),
      ]) {
        p.lineTo(x, y);
      }
    case 'leaf':
      p
        ..moveTo(-.7, .75)
        ..cubicTo(-.9, -.3, 0, -.95, .85, -.85)
        ..cubicTo(.95, 0, .3, .9, -.7, .75);
    case 'heart':
      p
        ..moveTo(0, .9)
        ..cubicTo(-1.1, .1, -.9, -.95, 0, -.45)
        ..cubicTo(.9, -.95, 1.1, .1, 0, .9);
    case 'moon':
      p
        ..moveTo(.2, -.95)
        ..cubicTo(-.75, -.85, -1, .35, -.35, .8)
        ..cubicTo(.15, 1.1, .75, .85, .95, .35)
        ..cubicTo(.3, .55, -.35, .05, .2, -.95);
    default:
      p.moveTo(-.9, .6);
      for (final (x, y) in const [
        (-.95, -.55),
        (-.45, -.05),
        (0.0, -.8),
        (.45, -.05),
        (.95, -.55),
        (.9, .6),
      ]) {
        p.lineTo(x, y);
      }
  }
  return p..close();
}

class _DiscRingStackPainter extends CustomPainter {
  _DiscRingStackPainter(this.state, this.safe, Listenable frame)
    : super(repaint: frame);
  final DiscRingStackState state;
  final EdgeInsets safe;

  static final _fill = Paint()..isAntiAlias = true;
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _seam = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = rgb(0x282A32, .35);
  static const _white = Color(0xFFFFFFFF);

  // Skia's reference interpolates RGB and alpha toward transparent black: 33 explicit stops.
  static final _spotColors = [
    for (var i = 0; i <= 32; i++)
      Color.from(
        alpha: .28 * (1 - i / 32),
        red: 120 / 255 * (1 - i / 32),
        green: 130 / 255 * (1 - i / 32),
        blue: 170 / 255 * (1 - i / 32),
      ),
  ];
  static final _spotStops = [for (var i = 0; i <= 32; i++) i / 32];

  static final _sideColors = [rgb(0x8D8F99), rgb(0x3C3E46), rgb(0xA7A9B3)];
  static final _rimColors = [
    rgb(0xF4F5F8),
    rgb(0x9EA1AC),
    rgb(0xE6E7EC),
    rgb(0x6E717C),
  ];
  static const _rimStops = [0.0, .4, .6, 1.0];
  static final _shineColors = [rgb(0xFFFFFF, .35), rgb(0xFFFFFF, 0)];

  // Gradients are per radius (the popped token grows) and per token: cached for scale 1.
  static final _faceCache = <int, ui.Gradient>{};
  static ui.Gradient? _side1, _rim1, _shine1;
  static double _side1Y = double.nan;

  void _token(
    Canvas canvas,
    int index,
    double x,
    double y,
    double yawDegrees,
    double scale,
  ) {
    final token = _tokens[index];
    final yaw = yawDegrees * math.pi / 180;
    final squeeze = math.max(.06, math.cos(yaw));
    final r = 64 * scale;
    final edge = 14 * scale * math.sin(yaw);
    final unit = scale == 1;

    // The side's gradient sits in the side's local space at (x, y ± r), as in the reference.
    canvas
      ..save()
      ..translate(x + edge, y)
      ..scale(squeeze, 1);
    final ui.Gradient side;
    if (unit && _side1 != null && _side1Y == y) {
      side = _side1!;
    } else {
      side = ui.Gradient.linear(
        Offset(x, y - r),
        Offset(x, y + r),
        _sideColors,
        const [0, .5, 1],
      );
      if (unit) {
        _side1 = side;
        _side1Y = y;
      }
    }
    _fill
      ..color = _white
      ..shader = side;
    canvas
      ..drawCircle(Offset.zero, r, _fill)
      ..restore();

    canvas
      ..save()
      ..translate(x, y)
      ..scale(squeeze, 1);
    _fill.shader = unit
        ? (_rim1 ??= ui.Gradient.linear(
            Offset(-r, -r),
            Offset(r, r),
            _rimColors,
            _rimStops,
          ))
        : ui.Gradient.linear(
            Offset(-r, -r),
            Offset(r, r),
            _rimColors,
            _rimStops,
          );
    canvas.drawCircle(Offset.zero, r, _fill);
    ui.Gradient face() => ui.Gradient.radial(
      Offset(-r * .3, -r * .35),
      r * 1.3,
      [rgb(token.face), rgb(token.deep)],
    );
    _fill.shader = unit ? (_faceCache[index] ??= face()) : face();
    canvas.drawCircle(Offset.zero, r * .82, _fill);
    _fill.shader = null;
    _stroke
      ..strokeWidth = 2
      ..color = rgb(0xFFFFFF, .35);
    canvas
      ..drawCircle(Offset.zero, r * .7, _stroke)
      ..save()
      ..scale(r * .38, r * .38);
    _fill.color = _white;
    canvas
      ..drawPath(_icons[index], _fill)
      ..restore();
    _fill.shader = unit
        ? (_shine1 ??= ui.Gradient.linear(
            Offset(0, -r),
            Offset.zero,
            _shineColors,
          ))
        : ui.Gradient.linear(Offset(0, -r), Offset.zero, _shineColors);
    canvas
      ..drawCircle(Offset.zero, r * .82, _fill)
      ..restore();
    _fill.shader = null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final wall = state.wall;
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_background));

    // The wall.
    final cx = w / 2;
    final top = h * .64;
    final baseY = top - 30;
    _fill
      ..color = _white
      ..shader = ui.Gradient.radial(
        Offset(cx, top - 60),
        w * .8,
        _spotColors,
        _spotStops,
      );
    canvas.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;
    final first = ((wall.shift - cx - 80) / 36).floor();
    final last = ((wall.shift + cx + 80) / 36).ceil();
    int? popped;
    for (var slot = last; slot >= first; slot--) {
      if (slot == wall.slot && wall.up > .001) {
        popped = slot;
        continue;
      }
      _token(
        canvas,
        DiscRingStackMotion.index(slot),
        cx + slot * 36 - wall.shift,
        baseY,
        66,
        1,
      );
    }
    _fill
      ..color = _white
      ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, top + 150), [
        rgb(0xB9BBC3),
        rgb(0x8A8D96),
      ]);
    canvas.drawRect(Rect.fromLTWH(0, top, w, 150), _fill);
    _fill.shader = null;
    for (var slot = first; slot <= last; slot++) {
      if (((slot % 2) + 2) % 2 != 0) continue;
      final x = cx + slot * 36 - wall.shift - 18;
      canvas.drawLine(Offset(x, top), Offset(x, top + 150), _seam);
    }
    canvas.drawRect(Rect.fromLTWH(0, top, w, 3), _fill..color = rgb(0xD9DBE2));
    if (popped != null) {
      final lift = math.max(0.0, wall.up);
      _token(
        canvas,
        DiscRingStackMotion.index(popped),
        cx + popped * 36 - wall.shift,
        baseY - 150 * wall.up,
        66 * (1 - math.min(1, lift)) + wall.wobble,
        1 + .3 * math.min(1.1, lift),
      );
    }

    _header(canvas, w);
    _footer(canvas, wall, w, h);
  }

  void _header(Canvas canvas, double w) {
    final x = 24.0, y = safe.top + 8;
    final hall = textPainter(
      'Token Hall',
      typeStyle(18, _white, weight: FontWeight.w800),
    );
    hall.paint(canvas, Offset(x, y + (34 - hall.height) / 2));
    final count = textPainter(
      '55 tokens',
      typeStyle(14, rgb(0xFFFFFF, .55), weight: FontWeight.w600),
    );
    count.paint(
      canvas,
      Offset(w - 24 - count.width, y + (34 - count.height) / 2),
    );
    final title = textPainter(
      state.widget.title,
      typeStyle(36, _white, weight: FontWeight.w900, kerning: -1),
      maxLines: 1,
    );
    title.paint(canvas, Offset(x, y + 50 + (40 - title.height) / 2 - 5 / 3));
    // iOS tracks 16 pt text by -0.31 pt (it wraps like the video only with it).
    // SwiftUI's first line is the font's own height (~19.1 pt); the next ones are 22 pt apart.
    final body = textPainter(
      'Every game you win drops one in. Something to watch forever.',
      typeStyle(16, rgb(0xFFFFFF, .6), lineHeight: 22, kerning: -.31),
      width: w - 48,
    );
    body.paint(canvas, Offset(x, y + 98 + 5 / 3 - (22 - 19.09) / 2));
  }

  void _footer(Canvas canvas, DiscRingStackWall wall, double w, double h) {
    final x = 20.0, y = h - safe.bottom - 14 - 126, width = w - 40;
    final k = DiscRingStackMotion.index(wall.slot);
    final on = DiscRingStackMotion.clamp(wall.up * 1.4);
    if (on > 0) {
      final token = _tokens[k];
      final row = Rect.fromLTWH(x, y + 10 * (1 - on), width, 56);
      paintGroup(canvas, row, on, () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(row, const Radius.circular(18)),
          _fill..color = rgb(0xFFFFFF, .08),
        );
        canvas.drawCircle(
          Offset(row.left + 16 + 11, row.center.dy),
          11,
          _fill..color = rgb(token.face),
        );
        final name = textPainter(
          token.name,
          typeStyle(17, _white, weight: FontWeight.w700),
        );
        name.paint(
          canvas,
          Offset(row.left + 16 + 22 + 12, row.center.dy - name.height / 2),
        );
        final n = textPainter(
          '× ${token.count}',
          typeStyle(17, rgb(0xFFFFFF, .7), weight: FontWeight.w800),
        );
        n.paint(
          canvas,
          Offset(row.right - 16 - n.width, row.center.dy - n.height / 2),
        );
      });
    }
    final button = Rect.fromLTWH(x, y + 68, width, 58);
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(29)),
      _fill..color = _white,
    );
    final label = textPainter(
      'Trade tokens',
      typeStyle(17, rgb(_background), weight: FontWeight.w700),
    );
    label.paint(
      canvas,
      button.center - Offset(label.width / 2, label.height / 2),
    );
  }

  @override
  bool shouldRepaint(_DiscRingStackPainter old) => old.safe != safe;
}
