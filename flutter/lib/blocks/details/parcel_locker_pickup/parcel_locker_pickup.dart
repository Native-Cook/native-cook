import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'driver.dart';
import 'motion.dart';

/// A parcel locker in a dark lobby: Open lights the code, the latch kicks and the door swings
/// out on its hinge while the compartment's tube light stutters on; tapping or dragging the
/// parcel flies it into a frosted receipt, the door slams and Done folds the receipt away.
/// The door can be dragged on its hinge while it is open. With [autoPlay] the whole pickup plays
/// on a 10-second loop. The source's sound cues are not played (no audio in this app).
class ParcelLockerPickup extends StatefulWidget {
  const ParcelLockerPickup({super.key, this.autoPlay = true, this.previewTime});

  static const loop = ParcelLockerPickupMotion.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<ParcelLockerPickup> createState() => ParcelLockerPickupState();
}

class ParcelLockerPickupState extends State<ParcelLockerPickup>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final driver = ParcelLockerPickupDriver();
  final _preview = ParcelLockerPickupPose();
  ParcelLockerPickupGeometry? _geometry;
  ParcelLockerPickupLabels? _labels;
  double _labelScale = -1;
  int? _pointer;
  bool _receipt = false;

  bool get _previewing => widget.previewTime != null;

  /// The layout and the labels of the last build (for tests and hit areas).
  ParcelLockerPickupGeometry? get geometry => _geometry;
  ParcelLockerPickupLabels? get labels => _labels;

  /// The pose shown on this frame.
  ParcelLockerPickupPose get pose {
    final preview = widget.previewTime;
    if (preview == null) return driver.pose;
    ParcelLockerPickupMotion.script(
      preview % ParcelLockerPickupMotion.loop,
      _preview,
    );
    return _preview;
  }

  double get _ledTime {
    final preview = widget.previewTime;
    return preview != null
        ? preview % ParcelLockerPickupMotion.loop
        : driver.ledTime;
  }

  @override
  bool get moving =>
      !_previewing &&
      !driver.sleeping &&
      !driver.settled &&
      (!reducedMotion || driver.busy);

  @override
  void initState() {
    super.initState();
    if (!ParcelLockerPickupResources.ready) {
      ParcelLockerPickupResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void onTick(double now, double dt) {
    driver.sample(dt, widget.autoPlay, reducedMotion);
    _playBuzzes();
    _frame.value++;
    _syncSemantics();
  }

  void _playBuzzes() {
    for (final buzz in driver.buzzes) {
      switch (buzz) {
        case ParcelLockerPickupBuzz.selection:
          HapticFeedback.selectionClick();
        case ParcelLockerPickupBuzz.medium:
          HapticFeedback.mediumImpact();
        case ParcelLockerPickupBuzz.heavy:
          HapticFeedback.heavyImpact();
        case ParcelLockerPickupBuzz.success:
          HapticFeedback.mediumImpact();
      }
    }
    driver.buzzes.clear();
  }

  /// The semantics follow the sheet's face.
  void _syncSemantics() {
    final receipt = pose.sheet > .5;
    if (receipt != _receipt) setState(() => _receipt = receipt);
  }

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  void didUpdateWidget(ParcelLockerPickup oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  void _after() {
    _frame.value++;
    _syncSemantics();
    wake();
  }

  void _pointerDown(PointerDownEvent event) {
    final g = _geometry, labels = _labels;
    if (_previewing || _pointer != null || g == null || labels == null) return;
    _pointer = event.pointer;
    driver.touchDown(event.localPosition, event.timeStamp, g, labels);
    _after();
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    driver.touchMove(event.localPosition);
    _after();
  }

  void _pointerUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    driver.touchUp(
      event.localPosition,
      event.timeStamp,
      cancelled: event is! PointerUpEvent,
    );
    _after();
  }

  /// The semantic actions: the door takes the parcel, the sheet's button opens or finishes.
  void openLocker() {
    if (_previewing) return;
    driver.open();
    _after();
  }

  void takeParcel() {
    if (_previewing) return;
    driver.interrupt();
    driver.take();
    _after();
  }

  void finish() {
    if (_previewing) return;
    driver.done();
    _after();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(17) / 17;
    if (scale != _labelScale) {
      _labelScale = scale;
      _labels = ParcelLockerPickupLabels(scale);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final old = _geometry;
        if (old == null ||
            old.width != size.width ||
            old.height != size.height ||
            old.top != safe.top ||
            old.bottom != safe.bottom) {
          _geometry = ParcelLockerPickupGeometry(
            size.width,
            size.height,
            safe.top,
            safe.bottom,
          );
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: CustomPaint(
            size: size,
            painter: _Painter(
              this,
              ParcelLockerPickupArt(_geometry!, _labels!),
              _receipt,
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.art, this.receipt) : super(repaint: state._frame);
  final ParcelLockerPickupState state;
  final ParcelLockerPickupArt art;
  final bool receipt;

  static final _frost = Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 18,
      sigmaY: 18,
      tileMode: TileMode.clamp,
    );

  @override
  void paint(Canvas canvas, Size size) {
    final pose = state.pose, time = state._ledTime;
    final g = art.g;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    art.scene(canvas, pose, time);
    // The frost samples every layer behind it, the moving door and the light included.
    final shape = RSuperellipse.fromRectAndRadius(
      g.sheet(pose.sheet),
      const Radius.circular(28),
    );
    canvas
      ..save()
      ..clipRSuperellipse(shape)
      ..saveLayer(shape.outerRect.inflate(54), _frost);
    art.scene(canvas, pose, time);
    canvas
      ..restore()
      ..restore();
    art.panel(canvas, shape);
    art.overlay(canvas, pose);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.art.g != art.g || old.art.labels != art.labels;

  @override
  bool shouldRebuildSemantics(_Painter old) =>
      shouldRepaint(old) || old.receipt != receipt;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final g = art.g, labels = art.labels;
    final rect = g.sheet(receipt ? 1 : 0);
    final eyebrowH = labels.size('eyebrow').height;
    final headingH = labels.size(receipt ? 'titleB' : 'titleA').height;
    final headingY = g.top + 14 + eyebrowH + 10;
    final buttonTop =
        rect.top + (receipt ? labels.receiptButtonTop : labels.pickupButtonTop);
    SemanticsProperties text(String label, {bool header = false}) =>
        SemanticsProperties(
          label: label,
          header: header,
          textDirection: TextDirection.ltr,
        );
    return [
      CustomPainterSemantics(
        rect: Rect.fromLTWH(24, g.top + 14, g.width - 48, eyebrowH),
        properties: text('NORTHWIND LOCKERS · LOBBY'),
      ),
      CustomPainterSemantics(
        rect: Rect.fromLTWH(24, headingY, g.width - 48, headingH),
        properties: text(
          receipt ? 'Enjoy your parcel' : 'Locker 14B',
          header: !receipt,
        ),
      ),
      CustomPainterSemantics(
        rect: Rect.fromLTWH(24, headingY + headingH + 4, g.width - 48, 20),
        properties: text(
          receipt
              ? 'Locker 14B is closed and free again'
              : 'Middle column, third row · blinking amber',
        ),
      ),
      CustomPainterSemantics(
        rect: g.door.inflate(20).inflateWidthBy(10),
        properties: SemanticsProperties(
          label: 'Locker 14B',
          hint: 'Once it is open, takes the parcel out',
          button: true,
          textDirection: TextDirection.ltr,
          onTap: state.takeParcel,
        ),
      ),
      if (!receipt)
        CustomPainterSemantics(
          rect: Rect.fromLTWH(38, rect.top + labels.pickupCodeTop, 246, 50),
          properties: text('Pickup code 4 8 1 7'),
        )
      else
        CustomPainterSemantics(
          rect: Rect.fromLTWH(38, rect.top, g.width - 76, 160),
          properties: text('Picked up at 6:42 PM. Locker 14B closed.'),
        ),
      CustomPainterSemantics(
        rect: Rect.fromLTWH(38, buttonTop, g.width - 76, receipt ? 50 : 52),
        properties: SemanticsProperties(
          label: receipt ? 'Done' : 'Open locker 14B',
          button: true,
          textDirection: TextDirection.ltr,
          onTap: receipt ? state.finish : state.openLocker,
        ),
      ),
    ];
  };
}

extension on Rect {
  Rect inflateWidthBy(double dx) =>
      Rect.fromLTRB(left - dx, top, right + dx, bottom);
}
