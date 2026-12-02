import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind, VelocityTracker;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';
import 'painter.dart';

typedef _M = MorphBubbleColumnMetrics;

const _dir = 'lib/blocks/pickers/morph_bubble_column';

/// The bundled photos (Swift fetches the same Unsplash crops at run time).
class MorphBubbleColumnResources {
  static final List<ui.Image?> photos = List.filled(5, null);
  static ui.Image? avatar;
  static Future<void>? _loading;

  static bool get ready => avatar != null && photos.every((p) => p != null);

  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name.webp');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static Future<void> _load() async {
    // One by one: `Future.wait` over asset loads breaks under flutter test.
    for (var i = 0; i < photos.length; i++) {
      photos[i] = await _image('site$i');
    }
    avatar = await _image('avatar');
  }
}

/// A full-screen field-survey page: white, edge to edge, holding a column of round photo bubbles, one per
/// site, each with its name beside it. The selected site is a big rounded square; drag along the column to
/// move the selection and the bubbles morph between circle and square as it passes. Tap the selected site
/// to grow it into the whole card, where a heading types itself, a target ring locks on and a big pixel
/// reading counts up; the slider zooms into the photo, and dragging down puts it back.
///
/// [autoPlay]: an 18 s film walks the selection down two sites, opens the third, zooms in and out, closes
/// it and walks back. A touch takes over; 4 s later (8 s when a photo was opened) the film resumes from
/// rest, as in Swift. Reduce Motion: no film, the selection jumps and the photo only fades.
class MorphBubbleColumn extends StatefulWidget {
  const MorphBubbleColumn({
    super.key,
    this.sites = MorphBubbleColumnSite.samples,
    this.greeting = 'HI MARA',
    this.date = const ['THURSDAY', '15', 'OCT'],
    this.clock = '9:PM',
    this.autoPlay = true,
    this.previewTime,
    this.onOpen,
  });

  final List<MorphBubbleColumnSite> sites;
  final String greeting;
  final List<String> date;

  /// The clock in pixels: digits, ":", "P" and "M".
  final String clock;
  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with a site's index when a finger opens it.
  final ValueChanged<int>? onOpen;

  static const double loop = MorphBubbleColumnMetrics.loop;

  @override
  State<MorphBubbleColumn> createState() => MorphBubbleColumnState();
}

class MorphBubbleColumnState extends State<MorphBubbleColumn>
    with SingleTickerProviderStateMixin, EngineClock {
  late MorphBubbleColumnEngine engine;
  final _repaint = ValueNotifier(0);
  late final MorphBubbleColumnPainter _painter;
  final _stage = MorphBubbleColumnStage();

  // previewTime: a fresh engine replayed at 60 Hz, cached by time and size.
  MorphBubbleColumnEngine? _preview;
  double? _previewKey;

  int? _pointer;
  VelocityTracker? _tracker;

  /// The engine on screen (the preview's when frozen).
  MorphBubbleColumnEngine get shown => _preview ?? engine;

  @override
  void initState() {
    super.initState();
    engine = _newEngine();
    _painter = MorphBubbleColumnPainter(this, _repaint);
    if (MorphBubbleColumnResources.ready) {
      _painter.photosAt = -1e9;
    } else {
      MorphBubbleColumnResources.load().then((_) {
        if (!mounted) return;
        _painter.photosAt = engine.elapsed;
        _repaint.value++;
        wake();
      });
    }
  }

  MorphBubbleColumnEngine _newEngine() {
    final e = MorphBubbleColumnEngine(widget.sites.length);
    e.onOpened = (index, user) {
      if (!user) return;
      HapticFeedback.lightImpact();
      widget.onOpen?.call(index);
    };
    e.onCloseByHand = HapticFeedback.lightImpact;
    e.onTick = HapticFeedback.selectionClick;
    return e;
  }

  @override
  void didChangeDependencies() {
    // Configured before the clock wakes (EngineClock reads `moving`).
    engine.configure(
      _stage,
      autoPlay: widget.autoPlay,
      reduced: MediaQuery.disableAnimationsOf(context),
    );
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(MorphBubbleColumn old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime) _previewKey = null;
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null && (_pointer != null || !engine.still);

  @override
  void onReducedMotion(bool reduced) {
    engine.configure(_stage, autoPlay: widget.autoPlay, reduced: reduced);
  }

  @override
  void onTick(double now, double dt) {
    // A suspended app does not fire the whole script at once; a long frame is walked in 60 Hz steps.
    var left = dt > .25 ? 1 / 60 : dt;
    while (left > 1e-9) {
      final step = math.min(left, 1 / 60);
      engine.advance(step);
      left -= step;
    }
    _repaint.value++;
  }

  void _configure(BoxConstraints c, EdgeInsets padding) {
    final w = c.maxWidth, h = c.maxHeight;
    if (!_stage.same(w, h, padding.top, padding.bottom)) {
      _stage
        ..width = w
        ..height = h
        ..top = padding.top
        ..bottom = padding.bottom;
      _previewKey = null;
    }
    engine.configure(_stage, autoPlay: widget.autoPlay, reduced: reducedMotion);
    if (engine.elapsed == 0) engine.layoutBoxes();
    final preview = widget.previewTime;
    if (preview == null) {
      _preview = null;
    } else if (_previewKey != preview) {
      _previewKey = preview;
      final e = MorphBubbleColumnEngine(widget.sites.length)
        ..configure(_stage, autoPlay: true, reduced: false);
      // One silent loop first (the entrance), then the film up to t, all at 60 Hz.
      final steps = (_M.loop * 60).round() + ((preview % _M.loop) * 60).round();
      for (var i = 0; i < (_M.loop * 60).round(); i++) {
        e.advance(1 / 60);
      }
      e.clock = 0; // rebased: the summed sixtieths miss 18 by a few ulps
      for (var i = (_M.loop * 60).round(); i < steps; i++) {
        e.advance(1 / 60);
      }
      _preview = e;
    }
  }

  double _seconds(Duration d) => d.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _tracker = VelocityTracker.withKind(PointerDeviceKind.touch)
      ..addPosition(e.timeStamp, e.localPosition);
    engine.touchDown(
      e.localPosition.dx,
      e.localPosition.dy,
      _seconds(e.timeStamp),
    );
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    engine.touchMove(e.localPosition.dx, e.localPosition.dy);
    engine.layoutBoxes();
    _repaint.value++;
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final v = _tracker?.getVelocity().pixelsPerSecond.dy ?? 0;
    _tracker = null;
    engine.touchUp(
      e.localPosition.dx,
      e.localPosition.dy,
      _seconds(e.timeStamp),
      v,
    );
    engine.layoutBoxes();
    _repaint.value++;
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _tracker = null;
    engine.touchCancel();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Semantics(
      label: 'Survey sites in a column of photo bubbles',
      hint:
          'Drag to move the selection; tap the selected site to open it; drag down to close it.',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _cancel,
        child: LayoutBuilder(
          builder: (context, c) {
            _configure(c, padding);
            return CustomPaint(size: c.biggest, painter: _painter);
          },
        ),
      ),
    );
  }
}
