import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = SpirographDrawMetrics;
typedef _G = SpirographDrawModel;

/// The paper shader, loaded once.
abstract final class SpirographDrawResources {
  static ui.FragmentProgram? paper;
  static Future<void>? _loading;
  static bool get ready => paper != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    paper = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/spirograph_draw/paper.frag',
    );
  }
}

/// A spirograph on a pad of drawing paper: a clear plastic ring with inward teeth and a tinted gear
/// inside it. Dragging round the ring rolls the gear and its pen draws a hypotrochoid in real ink
/// while the rest of the pattern shows faintly in pencil; a release keeps it rolling until friction
/// stops it. Below, the gear, the pen hole and the ink are picked from three rows (a tap on the paper
/// also moves the pen to the next hole); Clear tears the sheet off. Autoplay draws two layered
/// patterns, tears the sheet off and starts again every 16 s; a touch pauses it for 4 s, as in Swift.
/// Under Reduce Motion the coach arrow is held still at its full sweep.
class SpirographDraw extends StatefulWidget {
  const SpirographDraw({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [SpirographDrawModel.loop]).
  final double? previewTime;

  @override
  State<SpirographDraw> createState() => SpirographDrawState();
}

class SpirographDrawState extends State<SpirographDraw>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late SpirographDrawEngine engine = SpirographDrawEngine(
    autoPlay: widget.autoPlay,
    reducedMotion: false,
  );
  SpirographDrawEngine? _preview;
  (double, double)? _previewKey;
  final frame = SpirographDrawFrame();
  ui.FragmentShader? _paper;
  double _dpr = 3;
  SpirographDrawLayout? layout;
  (int, int, int) _shown = (_G.startGear, _G.startHole, _G.startInk);
  VelocityTracker? _velocity;

  /// The engine drawn: the live one, or a fresh one stepped to `previewTime`.
  SpirographDrawEngine get shown {
    final t = widget.previewTime;
    if (t == null) return engine;
    final tt = t % _G.loop;
    final key = (tt, _dpr);
    var p = _preview;
    if (p == null || key != _previewKey) {
      p?.dispose();
      p = SpirographDrawEngine(autoPlay: true, reducedMotion: false)
        ..ink.scale = _dpr;
      final n = (tt / _M.tick).round();
      for (var i = 0; i < n; i++) {
        p.step();
      }
      _preview = p;
      _previewKey = key;
    }
    return p;
  }

  @override
  void initState() {
    super.initState();
    if (SpirographDrawResources.ready) {
      _paper = SpirographDrawResources.paper!.fragmentShader();
    } else {
      SpirographDrawResources.load().then((_) {
        if (!mounted) return;
        _paper = SpirographDrawResources.paper!.fragmentShader();
        _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void onReducedMotion(bool reduced) {
    engine.dispose();
    engine = SpirographDrawEngine(
      autoPlay: widget.autoPlay && !reduced,
      reducedMotion: reduced,
    );
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SpirographDraw oldWidget) {
    super.didUpdateWidget(oldWidget);
    engine.setAuto(widget.autoPlay && !reducedMotion);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _paper?.dispose();
    engine.dispose();
    _preview?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving => widget.previewTime == null && engine.moving;

  @override
  void onTick(double now, double dt) {
    engine.frame(dt, _dpr);
    if (engine.completedByHand) {
      engine.completedByHand = false;
      HapticFeedback.heavyImpact();
    }
    _syncShown();
    _repaint.value++;
  }

  void _syncShown() {
    final e = engine;
    final next = (e.gear, e.holeTarget, e.inkIndex);
    if (next != _shown) setState(() => _shown = next);
  }

  // MARK: touch

  double _stamp(PointerEvent e) => e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    final l = layout;
    if (widget.previewTime != null || l == null) return;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _startOnPaper = l.onPaper(e.localPosition);
    engine.touchChanged(l.relative(e.localPosition), _startOnPaper, _stamp(e));
    wake();
  }

  bool _startOnPaper = false;

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (widget.previewTime != null || l == null) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    engine.touchChanged(l.relative(e.localPosition), _startOnPaper, _stamp(e));
    wake();
  }

  void _up(PointerUpEvent e) {
    final l = layout;
    if (widget.previewTime != null || l == null) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
    _velocity = null;
    if (engine.touchEnded(l.relative(e.localPosition), v, _stamp(e)))
      HapticFeedback.selectionClick();
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    if (widget.previewTime != null) return;
    _velocity = null;
    engine.touchCancel();
    wake();
  }

  void _pick(
    void Function() action, {
    bool changed = true,
    void Function()? haptic,
  }) {
    if (widget.previewTime != null) return;
    action();
    if (changed) haptic?.call();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    _dpr = media.devicePixelRatio;
    final insets = media.padding;
    final preview = widget.previewTime != null ? shown : null;
    final (gear, hole, ink) = preview == null
        ? _shown
        : (preview.gear, preview.holeTarget, preview.inkIndex);
    return ColoredBox(
      color: rgb(_M.desk),
      child: LayoutBuilder(
        builder: (context, box) {
          final l = SpirographDrawLayout(
            box.biggest,
            EdgeInsetsLike(insets.top, insets.bottom),
          );
          layout = l;
          return Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label:
                      'Spirograph. Drag round the ring to roll the gear and draw; tap the paper to move the pen to the next hole.',
                  button: true,
                  container: true,
                  onTap: () => _pick(engine.nextHole),
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _down,
                    onPointerMove: _move,
                    onPointerUp: _up,
                    onPointerCancel: _cancel,
                    child: CustomPaint(
                      painter: _Painter(this, _repaint),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: insets.top + 8,
                child: _Header(
                  gear: gear,
                  hole: hole,
                  onClear: () =>
                      _pick(engine.clear, haptic: HapticFeedback.mediumImpact),
                ),
              ),
              Positioned(
                left: _M.margin,
                right: _M.margin,
                bottom: insets.bottom + 10,
                child: _Controls(
                  gear: gear,
                  hole: hole,
                  ink: ink,
                  onGear: (i) => _pick(
                    () => engine.pickGear(i),
                    changed: i != engine.gear,
                    haptic: HapticFeedback.lightImpact,
                  ),
                  onHole: (i) => _pick(
                    () => engine.pickHole(i),
                    changed: i != engine.holeTarget,
                    haptic: HapticFeedback.selectionClick,
                  ),
                  onInk: (i) => _pick(
                    () => engine.pickInk(i),
                    changed: i != engine.inkIndex,
                    haptic: HapticFeedback.selectionClick,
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

// MARK: type

TextStyle _avenir(
  String ps,
  FontWeight w,
  double size,
  Color color, {
  double kerning = 0,
  bool tabular = false,
}) => TextStyle(
  fontFamily: ps,
  fontFamilyFallback: const ['Avenir Next', 'CupertinoSystemText'],
  fontWeight: w,
  fontSize: size,
  color: color,
  letterSpacing: kerning,
  fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
);

// MARK: controls

class _Header extends StatelessWidget {
  const _Header({
    required this.gear,
    required this.hole,
    required this.onClear,
  });
  final int gear, hole;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final teeth = _G.gearTeeth[gear];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: IgnorePointer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Spirograph',
                    textScaler: TextScaler.noScaling,
                    style: _avenir(
                      'AvenirNext-Bold',
                      FontWeight.w700,
                      28,
                      rgb(_M.text),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$teeth-tooth gear · hole ${hole + 1} · ${_G.petals(teeth)} loops',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    textScaler: TextScaler.noScaling,
                    style: _avenir(
                      'AvenirNext-Medium',
                      FontWeight.w500,
                      14,
                      rgb(_M.muted),
                      tabular: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: 'Clear the sheet',
            button: true,
            excludeSemantics: true,
            child: _Press(
              onTap: onClear,
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: const Color(0x1AFFFFFF),
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: const Color(0x2EFFFFFF),
                      width: 1 / 3,
                    ),
                  ),
                ),
                child: Text(
                  'Clear',
                  textScaler: TextScaler.noScaling,
                  style: _avenir(
                    'AvenirNext-DemiBold',
                    FontWeight.w600,
                    15,
                    rgb(_M.text),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.gear,
    required this.hole,
    required this.ink,
    required this.onGear,
    required this.onHole,
    required this.onInk,
  });
  final int gear, hole, ink;
  final ValueChanged<int> onGear, onHole, onInk;

  static Widget _option(
    bool selected,
    Color fill,
    Widget child, {
    double height = 36,
  }) => Container(
    height: height,
    alignment: Alignment.center,
    decoration: ShapeDecoration(
      color: fill,
      shape: RoundedSuperellipseBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        side: selected
            ? const BorderSide(color: Color(0x4DFFFFFF))
            : BorderSide.none,
      ),
    ),
    child: child,
  );

  Widget _row(String label, List<Widget> items) => Container(
    height: 48,
    decoration: const BoxDecoration(
      border: Border(
        top: BorderSide(color: Color(0x1AFFFFFF), width: 1 / 3),
      ),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 56,
          child: IgnorePointer(
            child: Text(
              label,
              textScaler: TextScaler.noScaling,
              style: _avenir(
                'AvenirNext-DemiBold',
                FontWeight.w600,
                12,
                rgb(_M.muted),
                kerning: 1.4,
              ),
            ),
          ),
        ),
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: items[i]),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final digit = (bool selected) => _avenir(
      'AvenirNext-DemiBold',
      FontWeight.w600,
      15,
      selected ? rgb(0xFFFFFF) : rgb(_M.muted),
      tabular: true,
    );
    final inkColor = rgb(_G.inkColor[ink]);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: _M.hintH,
          child: Align(
            alignment: Alignment.topCenter,
            child: IgnorePointer(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Drag around the ring to draw · Tap the paper for the next hole',
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: _avenir(
                    'AvenirNext-Medium',
                    FontWeight.w500,
                    13,
                    rgb(_M.muted),
                  ),
                ),
              ),
            ),
          ),
        ),
        _row('GEAR', [
          for (var i = 0; i < _G.gearTeeth.length; i++)
            _button(
              '${_G.gearTeeth[i]} tooth gear',
              i == gear,
              () => onGear(i),
              _option(
                i == gear,
                i == gear ? const Color(0x26FFFFFF) : const Color(0x0FFFFFFF),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(24, 24),
                      painter: _GearGlyph(i),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${_G.gearTeeth[i]}',
                      textScaler: TextScaler.noScaling,
                      style: digit(i == gear),
                    ),
                  ],
                ),
              ),
            ),
        ]),
        _row('HOLE', [
          for (var i = 0; i < _G.holes.length; i++)
            _button(
              'Pen hole ${i + 1}',
              i == hole,
              () => onHole(i),
              _option(
                i == hole,
                i == hole ? inkColor : const Color(0x0FFFFFFF),
                Text(
                  '${i + 1}',
                  textScaler: TextScaler.noScaling,
                  style: digit(i == hole),
                ),
              ),
            ),
        ]),
        _row('INK', [
          for (var i = 0; i < _G.inkColor.length; i++)
            _button(
              '${_G.inkName[i]} ink',
              i == ink,
              () => onInk(i),
              SizedBox(
                height: 40,
                child: Center(
                  child: CustomPaint(
                    size: const Size(34, 34),
                    painter: _InkSwatch(i, i == ink),
                  ),
                ),
              ),
            ),
        ]),
      ],
    );
  }

  static Widget _button(
    String label,
    bool selected,
    VoidCallback onTap,
    Widget child,
  ) => Semantics(
    label: label,
    button: true,
    selected: selected,
    excludeSemantics: true,
    child: _Press(onTap: onTap, child: child),
  );
}

/// Pressed: a little dimmer and smaller, like the React Native Pressable.
class _Press extends StatefulWidget {
  const _Press({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  void _set(bool v) {
    if (v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    onTap: widget.onTap,
    child: Opacity(
      opacity: _down ? .75 : 1,
      child: Transform.scale(scale: _down ? .97 : 1, child: widget.child),
    ),
  );
}

class _GearGlyph extends CustomPainter {
  _GearGlyph(this.index);
  final int index;

  static final _paths = <int, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final path = _paths[index] ??= () {
      final pts = _G.toothOutline(
        8 + index * 2,
        5.4 + index * 1.25,
        1,
        depth: 2.2,
      );
      return Path()
        ..addPolygon([for (final p in pts) p + const Offset(12, 12)], true);
    }();
    final tint = _G.gearTint[index];
    canvas
      ..drawPath(path, Paint()..color = rgb(tint, .75))
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = rgb(tint),
      )
      ..drawCircle(const Offset(12, 12), 1.6, Paint()..color = rgb(_M.desk));
  }

  @override
  bool shouldRepaint(_GearGlyph old) => old.index != index;
}

class _InkSwatch extends CustomPainter {
  _InkSwatch(this.index, this.selected);
  final int index;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas
      ..drawCircle(c, 12, Paint()..color = rgb(_G.inkColor[index]))
      ..drawCircle(
        c,
        12 - .75,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0x66FFFFFF),
      );
    if (selected) {
      canvas.drawCircle(
        c,
        17 - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = rgb(_M.text),
      );
    }
  }

  @override
  bool shouldRepaint(_InkSwatch old) =>
      old.index != index || old.selected != selected;
}

// MARK: scene

/// The ring, its ticks and the gears' outlines (with their holes cut), built once.
abstract final class _Parts {
  static final ring = () {
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..addPolygon(_G.toothOutline(_G.ringTeeth, _G.ringR, -1), true)
      ..addOval(
        Rect.fromCircle(center: Offset.zero, radius: _G.ringR + _G.ringBody),
      );
    return p;
  }();

  static final ringShadow = ring.shift(const Offset(1.5, 4));

  static final ticks = () {
    final p = Path();
    for (var k = 0; k < _G.ringTeeth; k++) {
      final a = k / _G.ringTeeth * 2 * math.pi;
      final long = k % 8 == 0;
      final r0 = _G.ringR + _G.ringBody - (long ? 11 : 7);
      const r1 = _G.ringR + _G.ringBody - 4;
      p
        ..moveTo(r0 * math.cos(a), r0 * math.sin(a))
        ..lineTo(r1 * math.cos(a), r1 * math.sin(a));
    }
    return p;
  }();

  static final gears = [
    for (final teeth in _G.gearTeeth)
      () {
        final radius = _G.gearRadius(teeth);
        final p = Path()
          ..fillType = PathFillType.evenOdd
          ..addPolygon(_G.toothOutline(teeth, radius, 1), true);
        for (var k = 0; k < _G.holes.length; k++) {
          final d = _G.holeD(k.toDouble(), radius);
          final psi = _G.holePsi(k.toDouble());
          p.addOval(
            Rect.fromCircle(
              center: Offset(d * math.cos(psi), d * math.sin(psi)),
              radius: 3.3,
            ),
          );
        }
        p.addOval(Rect.fromCircle(center: Offset.zero, radius: 5));
        return p;
      }(),
  ];
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final SpirographDrawState s;

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _ghost = Path();
  final _arc = Path();
  final _live = Path();

  static Color _darker(int hex, double amount, double alpha) {
    final k = 1 - amount;
    return Color.from(
      alpha: alpha.clamp(0.0, 1.0),
      red: ((hex >> 16) & 255) / 255 * k,
      green: ((hex >> 8) & 255) / 255 * k,
      blue: (hex & 255) / 255 * k,
    );
  }

  static Color _rgba(int r, int g, int b, double a) =>
      Color.fromRGBO(r, g, b, a);

  static const _opaque = Color(0xFF000000);

  static MaskFilter _blur(double r) => MaskFilter.blur(BlurStyle.normal, r);

  void _strokePath(Canvas c, Path path, Color color, double width) {
    _stroke
      ..color = color
      ..strokeWidth = width
      ..shader = null;
    c.drawPath(path, _stroke);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null || l.side <= 0) return;
    final e = s.shown;
    final f = s.frame;
    e.fill(f);
    final cx = l.center.dx, cy = l.center.dy;
    final px = l.paper.left, py = l.paper.top;
    final side = l.side;

    // The desk: dark, a little lighter under the pad.
    _fill
      ..maskFilter = null
      ..color = _opaque
      ..shader = ui.Gradient.radial(
        l.center,
        math.max(size.width, size.height) * .75,
        [rgb(0x303136), rgb(0x232428), rgb(0x18191c)],
        [0, .55, 1],
      );
    canvas.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;

    // The pad: two sheets' edges under the top one, and its shadow on the desk.
    final sheet = RSuperellipse.fromRectAndRadius(
      l.paper,
      const Radius.circular(5),
    );
    _fill
      ..color = const Color(0x80000000)
      ..maskFilter = _blur(16);
    canvas.drawRSuperellipse(sheet.shift(const Offset(0, 12)), _fill);
    _fill
      ..maskFilter = null
      ..color = rgb(0xC9C3B6);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(px + 1, py + 5, side - 2, side),
        const Radius.circular(5),
      ),
      _fill,
    );
    _fill.color = rgb(0xE1DBCE);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(px + .5, py + 2.5, side - 1, side),
        const Radius.circular(5),
      ),
      _fill,
    );

    final w = f.tear;
    if (w < 0) {
      _sheet(canvas, sheet, e.ink, l);
    } else {
      // A fresh sheet waits under the one being torn off.
      _paperFill(canvas, sheet);
      if (e.reducedMotion) {
        paintGroup(
          canvas,
          l.paper.inflate(2),
          1 - w,
          () => _sheet(canvas, sheet, e.ink, l),
        );
      } else {
        final k = _M.easeInOut(w);
        canvas
          ..save()
          ..translate(-k * (side + 90), k * 46)
          ..translate(cx, py)
          ..rotate(_M.sheetTurn * k * math.pi / 180)
          ..translate(-cx, -py);
        final lift = .28 * math.sin(math.pi * math.min(1, w * 1.6));
        _fill
          ..color = Color.fromRGBO(0, 0, 0, lift.clamp(0.0, 1.0))
          ..maskFilter = _blur(12);
        canvas.drawRSuperellipse(sheet.shift(const Offset(4, 10)), _fill);
        _fill.maskFilter = null;
        _sheet(canvas, sheet, e.ink, l);
        canvas.restore();
      }
    }

    canvas
      ..save()
      ..translate(cx, cy)
      ..scale(l.scale);

    // The whole pattern the pen is on, faint in pencil: it morphs as the hole or the gear changes.
    final g = f.gear;
    final sw = _M.easeInOut(f.swap);
    final radius =
        _G.gearRadius(_G.gearTeeth[f.gearFrom]) * (1 - sw) +
        _G.gearRadius(_G.gearTeeth[g]) * sw;
    final d = _G.holeD(f.hole, radius);
    final psi = _G.holePsi(f.hole);
    if (f.ghost > .01) {
      final turns = _G.turns(_G.gearTeeth[g]);
      final steps = turns * _M.ghostStepsPerTurn;
      final rate = _G.spinRate(radius);
      _ghost.reset();
      for (var k = 0; k <= steps; k++) {
        final dd = k / steps * turns * 2 * math.pi;
        final x = _G.penX(f.phi + dd, f.spin + dd * rate, radius, d, psi);
        final y = _G.penY(f.phi + dd, f.spin + dd * rate, radius, d, psi);
        if (k == 0) {
          _ghost.moveTo(x, y);
        } else {
          _ghost.lineTo(x, y);
        }
      }
      _strokePath(canvas, _ghost, rgb(0x4a4740, .2 * f.ghost), .7);
    }

    _ring(canvas);

    // The coach: an arrow sweeping round the ring ahead of the gear, while nothing is drawn yet.
    if (f.coach > .01) {
      final reach = _G.ringR - radius;
      const rho = _G.ringR - 15;
      final cosStart =
          (rho * rho + reach * reach - radius * radius) /
          math.max(1, 2 * rho * reach);
      final start = f.phi + math.acos(cosStart.clamp(-1.0, 1.0)) + .14;
      final local = f.coachPhase;
      final grow = _M.easeOut(local / 1.1);
      final fade = local > 1.6 ? 1 - (local - 1.6) / .4 : 1.0;
      final sweep = math.max(.02, _M.coachSweep * grow);
      final end = start + sweep;
      _arc.reset();
      const segments = 32;
      for (var i = 0; i <= segments; i++) {
        final a = start + sweep * i / segments;
        if (i == 0) {
          _arc.moveTo(rho * math.cos(a), rho * math.sin(a));
        } else {
          _arc.lineTo(rho * math.cos(a), rho * math.sin(a));
        }
      }
      final tx = -math.sin(end), ty = math.cos(end);
      final hx = rho * math.cos(end), hy = rho * math.sin(end);
      for (final s2 in const [-1.0, 1.0]) {
        final ax = -tx * .86 + s2 * -ty * .5;
        final ay = -ty * .86 + s2 * tx * .5;
        _arc
          ..moveTo(hx, hy)
          ..lineTo(hx + ax * 8, hy + ay * 8);
      }
      _strokePath(
        canvas,
        _arc,
        rgb(0x2b2a30, .5 * f.coach * math.max(0, fade)),
        2.2,
      );
    }

    // The gear over the ink: while it changes, the old one fades out as the new one grows in.
    final from = f.gearFrom;
    final swapping = sw < 1 && from != g;
    if (swapping) _gear(canvas, from, f, 1 - sw, 1 - .08 * sw);
    _gear(canvas, g, f, swapping ? sw : 1, swapping ? .92 + .08 * sw : 1);
    canvas.restore();
  }

  void _paperFill(Canvas canvas, RSuperellipse sheet) {
    final shader = s._paper;
    // Opaque colour: a paint's alpha also fades its shader.
    _fill.color = rgb(0xF6F2E8);
    if (shader != null) _fill.shader = shader;
    _fill.maskFilter = null;
    canvas.drawRSuperellipse(sheet, _fill);
    _fill.shader = null;
  }

  /// The top sheet of the pad with its ink, multiplied onto the paper like real ink.
  void _sheet(
    Canvas canvas,
    RSuperellipse sheet,
    SpirographDrawInk ink,
    SpirographDrawLayout l,
  ) {
    _paperFill(canvas, sheet);
    canvas
      ..save()
      ..clipRSuperellipse(sheet)
      ..translate(l.center.dx, l.center.dy)
      ..scale(l.scale);
    const b = _G.bounds;
    const rect = Rect.fromLTRB(-b, -b, b, b);
    canvas.saveLayer(rect, Paint()..blendMode = BlendMode.multiply);
    final flat = ink.flat;
    if (flat != null) {
      canvas.drawImageRect(
        flat,
        Rect.fromLTWH(0, 0, flat.width.toDouble(), flat.height.toDouble()),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    for (final c in ink.chunks) {
      _strokePath(canvas, c.path, rgb(_G.inkColor[c.ink]), _M.inkWidth);
    }
    if (ink.live.length >= 2) {
      _strokePath(
        canvas,
        SpirographDrawInk.polyline(ink.live, _live),
        rgb(_G.inkColor[ink.ink]),
        _M.inkWidth,
      );
    }
    canvas
      ..restore()
      ..restore();
  }

  static final _ringGradient = ui.Gradient.linear(
    const Offset(-_G.bounds, -_G.bounds),
    const Offset(_G.bounds, _G.bounds),
    [
      _rgba(226, 236, 244, .62),
      _rgba(196, 212, 226, .4),
      _rgba(214, 226, 238, .55),
    ],
    [0, .55, 1],
  );

  static final _label = _avenir(
    'AvenirNext-DemiBold',
    FontWeight.w600,
    9,
    _rgba(46, 60, 76, .62),
  );

  /// The clear plastic ring with its printed ticks and size.
  void _ring(Canvas c) {
    _fill
      ..color = rgb(0x1a1408, .2)
      ..maskFilter = _blur(3.5);
    c.drawPath(_Parts.ringShadow, _fill);
    _fill
      ..maskFilter = null
      ..color = _opaque
      ..shader = _ringGradient;
    c.drawPath(_Parts.ring, _fill);
    _fill.shader = null;
    _stroke
      ..color = _rgba(58, 76, 96, .5)
      ..strokeWidth = .9
      ..strokeCap = StrokeCap.butt;
    c.drawPath(_Parts.ring, _stroke);
    _stroke.strokeCap = StrokeCap.round;
    _stroke
      ..color = const Color(0xBFFFFFFF)
      ..strokeWidth = 1.2;
    c.drawCircle(Offset.zero, _G.ringR + _G.ringBody - 1.4, _stroke);
    _strokePath(c, _Parts.ticks, rgb(0x2e3c4c, .5), .7);
    paintBaseline(
      c,
      textPainter('${_G.ringTeeth}', _label),
      0,
      -(_G.ringR + _G.ringBody * .5) + 3.5,
      anchor: .5,
    );
  }

  /// One gear at its place on the ring, turned by `spin`, faded by [alpha], scaled by [scale].
  void _gear(
    Canvas c,
    int index,
    SpirographDrawFrame f,
    double alpha,
    double scale,
  ) {
    if (alpha <= .01) return;
    final tint = _G.gearTint[index];
    final radius = _G.gearRadius(_G.gearTeeth[index]);
    final reach = _G.ringR - radius;
    final spin = f.spin;
    final outline = _Parts.gears[index];
    c
      ..save()
      ..translate(reach * math.cos(f.phi), reach * math.sin(f.phi))
      ..scale(scale);
    // A soft shadow on the paper, cast down and to the right whatever the gear's turn.
    c
      ..save()
      ..translate(1.2, 3)
      ..rotate(spin);
    _fill
      ..color = rgb(0x1a1408, .2 * alpha)
      ..maskFilter = _blur(2.6);
    c
      ..drawPath(outline, _fill)
      ..restore();
    _fill.maskFilter = null;

    c
      ..save()
      ..rotate(spin);
    _fill.color = rgb(tint, .5 * alpha);
    c.drawPath(outline, _fill);
    final lx = -math.cos(spin + math.pi / 4) * radius;
    final ly = math.sin(spin + math.pi / 4) * radius;
    _fill
      ..color = _opaque
      ..shader = ui.Gradient.linear(Offset(lx, -ly), Offset(-lx, ly), [
        Color.fromRGBO(255, 255, 255, .3 * alpha),
        const Color(0x00FFFFFF),
      ]);
    c.drawPath(outline, _fill);
    _fill.shader = null;
    _stroke
      ..color = _darker(tint, .35, .85 * alpha)
      ..strokeWidth = .9
      ..strokeCap = StrokeCap.butt;
    c
      ..drawPath(outline, _stroke)
      ..restore();
    _stroke.strokeCap = StrokeCap.round;

    // The pen standing in its hole: a round barrel end in its ink, lit from the upper left.
    final d = _G.holeD(f.hole, radius);
    final psi = _G.holePsi(f.hole);
    final p = Offset(d * math.cos(psi + spin), d * math.sin(psi + spin));
    final inkHex = _G.inkColor[f.ink];
    _fill
      ..color = Color.fromRGBO(0, 0, 0, .28 * alpha)
      ..maskFilter = _blur(2.2);
    c.drawCircle(p + const Offset(1.4, 2.4), 5.6, _fill);
    _fill
      ..maskFilter = null
      ..color = _opaque
      ..shader = ui.Gradient.radial(
        p - const Offset(1.8, 1.8),
        7,
        [
          Color.fromRGBO(255, 255, 255, .55 * alpha),
          rgb(inkHex, alpha),
          _darker(inkHex, .45, alpha),
        ],
        [0, .45, 1],
      );
    c.drawCircle(p, 5.6, _fill);
    _fill.shader = null;
    _stroke
      ..color = _darker(inkHex, .6, .9 * alpha)
      ..strokeWidth = .8;
    c
      ..drawCircle(p, 5.6, _stroke)
      ..restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
