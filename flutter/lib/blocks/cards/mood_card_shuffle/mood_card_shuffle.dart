import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'engine.dart';
import 'motion.dart';
import 'painter.dart';
import 'places.dart';

export 'painter.dart' show MoodCardShuffleLayout;
export 'places.dart'
    show MoodCardShuffleMood, MoodCardShufflePlace, MoodCardShuffleResources;

/// A mood-based place finder: a deck of photo cards over a blurred copy of the front one. Swiping
/// turns the deck like a drum: the front card swings out to the side and tucks in behind while the
/// next one swings in and straightens up. The mood chips in the sheet below riffle the deck into a
/// pile and deal out another set of places. The deck and the backdrop are drawn from one engine
/// stepped once a frame; the cards are seen through a true perspective projection.
///
/// The photos are bundled (Unsplash, see [MoodCardShuffleMood.samples]); nothing loads from the
/// network. SF Symbols (magnifying glass, shuffle) are drawn as paths.
class MoodCardShuffle extends StatefulWidget {
  const MoodCardShuffle({
    super.key,
    this.moods = MoodCardShuffleMood.samples,
    this.title = 'Where do you feel\nlike going?',
    this.autoPlay = true,
    this.onMoodChange,
    this.previewTime,
  });

  final List<MoodCardShuffleMood> moods;
  final String title;

  /// Turns cards and changes the mood three times, on a loop of [loop] seconds.
  final bool autoPlay;

  /// Called with a mood's label when the deck is reshuffled to it.
  final ValueChanged<String>? onMoodChange;

  /// Freezes the loop at one moment (taken `% loop`): tests and stills.
  final double? previewTime;

  static const loop = MoodCardShuffleMetrics.loop;

  @override
  State<MoodCardShuffle> createState() => MoodCardShuffleState();
}

class MoodCardShuffleState extends State<MoodCardShuffle>
    with SingleTickerProviderStateMixin, EngineClock {
  late List<MoodCardShuffleMood> _moods = MoodCardShuffleMood.normalise(
    widget.moods,
  );
  late MoodCardShuffleEngine _engine = _fresh();
  final _frame = ValueNotifier(0);
  final _controls = ValueNotifier(0);

  MoodCardShuffleEngine? _film;
  (double, Size, EdgeInsets)? _filmKey;

  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;
  MoodCardShuffleLayout? _layout;
  MoodCardShuffleFaces? _faces;
  bool _chipsMoving = false;
  int _shownMood = 0;

  // The touch under way: 0 none, 1 deck, 2 chips, 3 "Go Unexpected".
  int? _pointer;
  int _target = 0;
  Offset _start = Offset.zero;
  VelocityTracker? _velocity;
  double _chipStartScroll = 0;
  bool _chipScrolling = false;
  int _pressedChip = -1;
  bool _pressedGo = false;

  /// The live engine (a preview draws a replayed one instead).
  MoodCardShuffleEngine get engine => _engine;
  bool get _previewing => widget.previewTime != null;

  /// Where the controls sit on the current screen.
  MoodCardShuffleLayout get layout => _currentLayout();

  MoodCardShuffleEngine _fresh() =>
      MoodCardShuffleEngine(_moods, random: math.Random())
        ..autoPlay = widget.autoPlay && widget.previewTime == null
        ..reduced = reducedMotion;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (!MoodCardShuffleResources.ready) {
      MoodCardShuffleResources.load().then((_) {
        if (!mounted) return;
        _dropFaces();
        _frame.value++;
      });
    }
  }

  void _fontsChanged() {
    _layout = null;
    _dropFaces();
    _filmKey = null;
    _frame.value++;
    _controls.value++;
  }

  void _dropFaces() {
    _faces?.dispose();
    _faces = null;
  }

  @override
  void didUpdateWidget(MoodCardShuffle old) {
    super.didUpdateWidget(old);
    if (old.moods != widget.moods) {
      _moods = MoodCardShuffleMood.normalise(widget.moods);
      _layout = null;
      _dropFaces();
      _engine = _fresh();
      _filmKey = null;
    } else if ((old.previewTime != null) != _previewing ||
        old.autoPlay != widget.autoPlay) {
      _engine = _fresh();
    }
    _frame.value++;
    _controls.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _engine.reduced = reduced;
    _frame.value++;
    _controls.value++;
  }

  @override
  bool get moving => !_previewing && _engine.busy;

  @override
  void onTick(double now, double dt) {
    if (_previewing) return;
    // A late frame counts as one frame; a long one is walked in steps of a frame so no beat of
    // the demo is stepped over.
    var left = dt > .25 ? 1 / 60 : dt;
    while (left > 1e-9) {
      final h = math.min(left, 1 / 60);
      _engine.step(h);
      left -= h;
    }
    _after();
  }

  /// After the engine moved: repaint, haptics, the mood announcement.
  void _after() {
    _frame.value++;
    final e = _engine;
    final chips = _pressedChip >= 0 || _pressedGo || e.chipsMoving;
    if (chips || _chipsMoving) _controls.value++;
    _chipsMoving = chips;
    if (_previewing) return;
    for (; e.lightHaptics > 0; e.lightHaptics--) {
      HapticFeedback.lightImpact();
    }
    for (; e.selectionHaptics > 0; e.selectionHaptics--) {
      HapticFeedback.selectionClick();
    }
    final announced = e.announced;
    if (announced != null) {
      e.announced = null;
      final label = _moods[announced].label;
      final callback = widget.onMoodChange;
      if (callback != null) scheduleMicrotask(() => callback(label));
    }
    if (e.chosen != _shownMood) setState(() => _shownMood = e.chosen);
  }

  MoodCardShuffleLayout _currentLayout() => _layout ??= MoodCardShuffleLayout(
    _size,
    _insets.top,
    _insets.bottom,
    [for (final m in _moods) m.label],
  );

  void _configure(MoodCardShuffleEngine e, MoodCardShuffleLayout l) {
    e
      ..stageW = _size.width
      ..deckMidY = l.deck.center.dy
      ..chipLayout(l.chipX, l.chipW, _size.width, l.chipContent);
  }

  MoodCardShuffleEngine _shown() {
    final preview = widget.previewTime;
    if (preview == null) return _engine..compose();
    final key = (preview % MoodCardShuffle.loop, _size, _insets);
    if (_filmKey != key || _film == null) {
      _filmKey = key;
      final l = _currentLayout();
      _film = MoodCardShuffleEngine.film(
        _moods,
        key.$1,
        stageW: _size.width,
        deckMidY: l.deck.center.dy,
        chipX: l.chipX,
        chipW: l.chipW,
        chipView: _size.width,
        chipContent: l.chipContent,
      )..reduced = reducedMotion;
    }
    return _film!;
  }

  MoodCardShuffleEngine _shownChips() => _previewing ? _shown() : _engine;

  MoodCardShuffleFaces? _currentFaces() {
    final (w, h) = _engine.cardSize;
    if (w <= 0) return null;
    final faces = _faces;
    if (faces != null &&
        faces.w == w &&
        faces.h == h &&
        faces.withPhotos == MoodCardShuffleResources.ready) {
      return faces;
    }
    faces?.dispose();
    return _faces = MoodCardShuffleFaces(
      _moods,
      w,
      h,
      MoodCardShuffleResources.ready,
    );
  }

  // MARK: touch

  void _changed() {
    _after();
    _controls.value++;
    wake();
  }

  double _seconds(Duration d) =>
      d.inMicroseconds / Duration.microsecondsPerSecond;

  int _chipAt(double x) {
    final l = _currentLayout();
    final content = x + _engine.chipScroll;
    for (var i = 0; i < l.chipX.length; i++) {
      if (content >= l.chipX[i] && content <= l.chipX[i] + l.chipW[i]) return i;
    }
    return -1;
  }

  void _down(PointerDownEvent event) {
    if (_previewing || _pointer != null) return;
    final l = _currentLayout();
    final p = event.localPosition;
    if (l.deck.contains(p)) {
      _target = 1;
      _velocity = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, p);
      _engine.touchChanged(0, 0, _seconds(event.timeStamp));
    } else if (l.chipsRow.contains(p)) {
      _target = 2;
      _chipStartScroll = _engine.chipScroll;
      _chipScrolling = false;
      _pressedChip = _chipAt(p.dx);
    } else if (l.row.contains(p)) {
      _target = 3;
      _pressedGo = true;
    } else {
      return;
    }
    _pointer = event.pointer;
    _start = p;
    _changed();
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final p = event.localPosition;
    final d = p - _start;
    switch (_target) {
      case 1:
        _velocity?.addPosition(event.timeStamp, p);
        _engine.touchChanged(d.dx, d.dy, _seconds(event.timeStamp));
      case 2:
        if (!_chipScrolling && d.dx.abs() > 10) {
          _chipScrolling = true;
          _pressedChip = -1;
        }
        if (_chipScrolling) _engine.scrollChips(_chipStartScroll - d.dx);
      case 3:
        if (_pressedGo && !_currentLayout().row.inflate(20).contains(p)) {
          _pressedGo = false;
        }
    }
    _changed();
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final lifted = event is PointerUpEvent;
    final p = event.localPosition;
    final d = p - _start;
    switch (_target) {
      case 1:
        if (lifted) {
          final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
          _engine.touchEnded(
            p.dx,
            p.dy,
            d.dx,
            d.dy,
            v.dx,
            _seconds(event.timeStamp),
          );
        } else {
          _engine.touchCancelled();
        }
      case 2:
        final chip = _pressedChip;
        _pressedChip = -1;
        if (lifted && !_chipScrolling && chip >= 0 && chip == _chipAt(p.dx)) {
          _engine
            ..touched()
            ..choose(chip, user: true);
        }
      case 3:
        final pressed = _pressedGo;
        _pressedGo = false;
        if (lifted && pressed) {
          _engine
            ..touched()
            ..surprise();
        }
    }
    _target = 0;
    _changed();
  }

  void _chooseFromSemantics(int index) {
    if (_previewing) return;
    _engine
      ..touched()
      ..choose(index, user: true);
    _changed();
  }

  void _advanceFromSemantics(double step) {
    if (_previewing) return;
    _engine.advance(step, byUser: true);
    _changed();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _dropFaces();
    _frame.dispose();
    _controls.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
    final title = widget.title.split('\n');
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size != _size || insets != _insets) {
          _size = size;
          _insets = insets;
          _layout = null;
        }
        final l = _currentLayout();
        _configure(_engine, l);
        final front = _shownChips().frontPlace;
        final mood = _moods[_shownChips().chosen].label;
        final labels = [for (final m in _moods) m.label];
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: MoodCardShuffleDeckPainter(
                            engine: _shown,
                            faces: _currentFaces,
                            dpr: dpr,
                            repaint: _frame,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: MoodCardShuffleControlsPainter(
                            engine: _shownChips,
                            layout: _currentLayout,
                            title: title,
                            labels: labels,
                            pressedChip: () => _pressedChip,
                            pressedGo: () => _pressedGo,
                            dpr: dpr,
                            repaint: _controls,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: l.titleTop,
              height: 72,
              child: Semantics(header: true, label: title.join(' ')),
            ),
            Positioned.fromRect(
              rect: l.deck,
              child: Semantics(
                label: '$mood places. Swipe to turn the deck.',
                value: front.name,
                increasedValue: 'Next place',
                decreasedValue: 'Previous place',
                onIncrease: () => _advanceFromSemantics(1),
                onDecrease: () => _advanceFromSemantics(-1),
              ),
            ),
            for (var i = 0; i < labels.length; i++)
              Positioned(
                left: l.chipX[i] - _shownChips().chipScroll,
                top: l.chipsTop,
                width: l.chipW[i],
                height: 44,
                child: Semantics(
                  button: true,
                  selected: i == _shownChips().chosen,
                  label: labels[i],
                  onTap: () => _chooseFromSemantics(i),
                ),
              ),
            Positioned.fromRect(
              rect: l.row,
              child: Semantics(
                button: true,
                label: 'Go Unexpected',
                hint: 'Let the deck pick a mood for you',
                onTap: () {
                  if (_previewing) return;
                  _engine
                    ..touched()
                    ..surprise();
                  _changed();
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
