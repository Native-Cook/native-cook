import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = DollhouseFloorsMotion;

const _ink = Color(0xFF2A2420),
    _muted = Color(0xFF7A706A),
    _line = Color(0xFFEADFCF);
const _regular = 'DollhouseFloorsInterRegular',
    _semi = 'DollhouseFloorsInterSemiBold';
const _bold = 'DollhouseFloorsInterBold', _icons = 'DollhouseFloorsIonicons';

TextStyle _style(
  String family,
  double size,
  Color color, [
  double tracking = 0,
]) => TextStyle(
  fontFamily: family,
  fontSize: size,
  color: color,
  letterSpacing: tracking,
  height: null,
);

/// A real-estate listing whose house is an isometric cut-away model. Dragging the model up pulls
/// its floors apart (the roof first, then the first floor), a tap on a floor or on a chip focuses
/// it and dims the others, and a drag down stacks them again. With [autoPlay] the 9 s loop opens
/// the house, looks at the ground floor and the first floor, and closes it; a touch takes over and
/// the loop comes back 3.5 s later if the house was left stacked.
class DollhouseFloors extends StatefulWidget {
  const DollhouseFloors({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.onBook,
  });

  static const loop = _M.loop;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds); touch is off.
  final double? previewTime;
  final VoidCallback? onBook;

  @override
  State<DollhouseFloors> createState() => _DollhouseFloorsState();
}

class _DollhouseFloorsState extends State<DollhouseFloors>
    with SingleTickerProviderStateMixin, EngineClock {
  final _driver = DollhouseFloorsDriver();
  final _frame = DollhouseFloorsFrame();
  final _repaint = ValueNotifier(0);
  DollhouseFloorsArt? _art;
  int _sel = -1;
  bool _open = false;

  // The model's touch: a press that becomes a vertical drag past 8 points.
  int? _pointer;
  Offset _start = Offset.zero;
  double _startTime = 0;
  bool _dragging = false;
  VelocityTracker? _tracker;
  Size _size = Size.zero;
  double _modelTop = 0;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving =>
      widget.previewTime == null &&
      ((_auto && _driver.canResumeAuto) || !_driver.settled);

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  void didUpdateWidget(DollhouseFloors oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _present();

  @override
  void onTick(double now, double dt) {
    _driver.step(math.min(dt, _M.maxWall), _auto, _frame);
    _present(stepped: true);
  }

  void _present({bool stepped = false}) {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.pinned(preview, _frame);
    } else if (!stepped) {
      _frame
        ..e = _driver.e
        ..sel = _driver.sel;
      for (var i = 0; i < 3; i++) {
        _frame.selK[i] = _driver.selK[i];
      }
    }
    _repaint.value++;
    final open = _frame.e > .5;
    if (open != _open || _frame.sel != _sel) {
      _open = open;
      _sel = _frame.sel;
      if (mounted) setState(() {});
    }
  }

  void _pick(int tag) {
    if (widget.previewTime != null) return;
    HapticFeedback.selectionClick();
    _driver.pick(tag);
    wake();
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _startTime = now;
    _dragging = false;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final dy = e.localPosition.dy - _start.dy;
    if (!_dragging && dy.abs() > 8) {
      _dragging = true;
      _driver.panStart();
    }
    if (_dragging) {
      _driver.pan(dy);
      _present();
      wake();
    }
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_dragging) {
      _dragging = false;
      _driver.panEnd(_tracker?.getVelocity().pixelsPerSecond.dy ?? 0);
      HapticFeedback.lightImpact();
    } else if (e is PointerUpEvent && now - _startTime <= .5) {
      if (_driver.tap(
        e.localPosition.dy + _modelTop,
        _size.width,
        _size.height,
      ))
        HapticFeedback.selectionClick();
    }
    wake();
  }

  static const _floorNames = [
    'Ground floor · 68 m²',
    'First floor · 54 m²',
    'Roof · 18 m²',
  ];
  static const _rooms = [
    'Living room, kitchen, half bath',
    '2 bedrooms, bath, study nook',
    'Slate roof, attic storage, solar ready',
  ];
  static final _kicker = _style(_semi, 12, const Color(0xFFB07A45), 1.1);
  static final _title = _style(_bold, 26, _ink);
  static final _meta = _style(_regular, 15, _muted);
  static final _infoTitle = _style(_semi, 16, _ink);
  static final _infoText = _style(_regular, 14, _muted);
  static final _chip = _style(_semi, 14, _ink);
  static final _price = _style(_bold, 22, _ink);
  static final _est = _style(_regular, 13, _muted);
  static final _cta = _style(_semi, 16, const Color(0xFFFFFFFF));
  static double _h(TextStyle s) => textPainter('Ag', s).height;
  static double _w(String t, TextStyle s) => textPainter(t, s).width;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final frozen = widget.previewTime != null;
    return ColoredBox(
      color: const Color(0xFFFBF6EE),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest, w = size.width, h = size.height;
          if (_art?.size != size) {
            _art?.dispose();
            _art = DollhouseFloorsArt(size);
          }
          _size = size;
          final top = pad.top,
              bottom = pad.bottom,
              base = (h * .63).roundToDouble();
          _modelTop = top + 150;
          final titleY = top + 62 + _h(_kicker) + 4;
          final widths = [
            for (final n in ['Roof', 'First', 'Ground'])
              _w(n, _chip).ceilToDouble() + 38,
            44.0,
          ];
          var x = (w - widths.reduce((a, b) => a + b) - 24) / 2;
          final chips = <Widget>[];
          for (var k = 0; k < 4; k++) {
            final tag = k == 3 ? -1 : 2 - k,
                name = const ['Roof', 'First', 'Ground', ''][k];
            final on = tag >= 0 && tag == _sel;
            chips.add(
              Positioned(
                left: x,
                top: h - bottom - 96 - 40,
                width: widths[k],
                height: 40,
                child: _Pressable(
                  onTap: frozen ? null : () => _pick(tag),
                  label: tag < 0
                      ? (_open ? 'Stack the floors' : 'Pull the floors apart')
                      : '$name floor',
                  selected: tag < 0 ? null : on,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: on ? _ink : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: on ? _ink : _line),
                    ),
                    child: Center(
                      child: tag < 0
                          ? Text(
                              String.fromCharCode(_open ? 62090 : 62384),
                              style: _style(_icons, 18, _ink),
                            )
                          : Text(
                              name,
                              style: on
                                  ? _chip.copyWith(
                                      color: const Color(0xFFFFFFFF),
                                    )
                                  : _chip,
                            ),
                    ),
                  ),
                ),
              ),
            );
            x += widths[k] + 8;
          }
          final by = h - bottom - 16 - 56, priceH = _h(_price) + 2 + _h(_est);
          final ctaWidth = _w('Book a viewing', _cta).ceilToDouble() + 52;
          return Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _Painter(
                      _repaint,
                      _art!,
                      _frame,
                      () => reducedMotion,
                    ),
                  ),
                ),
              ),
              for (final (left, icon, size, label) in [
                (16.0, 61993, 22.0, 'Back'),
                (w - 60, 62327, 21.0, 'Save home'),
              ])
                Positioned(
                  left: left,
                  top: top + 6,
                  width: 44,
                  height: 44,
                  child: Semantics(
                    button: true,
                    label: label,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFFFFF),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: ExcludeSemantics(
                          child: Text(
                            String.fromCharCode(icon),
                            style: _style(_icons, size, _ink),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 20,
                top: top + 62,
                child: Text('FOR SALE · OPEN HOUSE SAT', style: _kicker),
              ),
              Positioned(
                left: 20,
                top: titleY,
                child: Text('Maple Row Townhouse', style: _title),
              ),
              Positioned(
                left: 20,
                top: titleY + _h(_title) + 4,
                child: Text('3 bd · 2 ba · 122 m² · Built 2019', style: _meta),
              ),
              Positioned(
                left: 0,
                top: _modelTop,
                width: w,
                height: base - top - 130,
                child: Semantics(
                  label: _open
                      ? 'Floors pulled apart. Tap a floor to focus it, drag down to close'
                      : 'Cut-away model of the house. Drag up to see each floor',
                  onIncrease: frozen || _open ? null : () => _pick(-1),
                  onDecrease: frozen || !_open ? null : () => _pick(-1),
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _onDown,
                    onPointerMove: _onMove,
                    onPointerUp: _onUp,
                    onPointerCancel: _onUp,
                  ),
                ),
              ),
              Positioned(
                left: 20,
                width: w - 40,
                top: base + 40,
                child: IgnorePointer(
                  child: ValueListenableBuilder(
                    valueListenable: _repaint,
                    builder: (context, _, child) {
                      final v = _M.clamp((_frame.e - .6) / .4);
                      return Opacity(
                        opacity: v,
                        child: Transform.translate(
                          offset: Offset(0, (1 - v) * 10),
                          child: child,
                        ),
                      );
                    },
                    child: Column(
                      children: [
                        Text(
                          _sel >= 0
                              ? _floorNames[_sel]
                              : 'Tap a floor to look inside',
                          style: _infoTitle,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _sel >= 0
                              ? _rooms[_sel]
                              : '3 levels · 140 m² with the attic',
                          style: _infoText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ...chips,
              Positioned(
                left: 20,
                top: by + (56 - priceH) / 2,
                child: Text('\$684,000', style: _price),
              ),
              Positioned(
                left: 20,
                top: by + (56 - priceH) / 2 + _h(_price) + 2,
                child: Text('Est. \$3,210/mo', style: _est),
              ),
              Positioned(
                left: w - 20 - ctaWidth,
                top: by,
                width: ctaWidth,
                height: 56,
                child: _Pressable(
                  onTap: frozen ? null : () => widget.onBook?.call(),
                  label: 'Book a viewing',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _ink,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Center(child: Text('Book a viewing', style: _cta)),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _repaint.dispose();
    _art?.dispose();
    super.dispose();
  }
}

/// A button that shrinks to 96 % while held, as the native buttons do.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.child,
    required this.label,
    this.onTap,
    this.selected,
  });
  final Widget child;
  final String label;
  final VoidCallback? onTap;
  final bool? selected;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    selected: widget.selected,
    onTap: widget.onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: widget.onTap,
      child: Transform.scale(scale: _down ? .96 : 1, child: widget.child),
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.repaint, this.art, this.frame, this.reduced)
    : super(repaint: repaint);
  final ValueNotifier<int> repaint;
  final DollhouseFloorsArt art;
  final DollhouseFloorsFrame frame;
  final bool Function() reduced;

  @override
  void paint(Canvas canvas, Size size) => art.draw(canvas, frame, reduced());

  @override
  bool shouldRepaint(_Painter old) => old.art != art;
}
