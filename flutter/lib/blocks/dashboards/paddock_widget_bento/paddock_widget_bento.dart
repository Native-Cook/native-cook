import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'controller.dart';
import 'dock.dart';
import 'motion.dart';
import 'pages.dart';
import 'scene.dart';
import 'theme.dart';

typedef _T = PwbTheme;
typedef _M = PwbMotion;

/// A racing dashboard laid out as a bento of colour stickers under a glass dock. A nine-second loop:
/// at 0.55 s every tile is flung off its side and the pit crew slams them back (launched springs,
/// stretched by speed, a colour smear behind each); from 2.45 s the "exclusive widgets" sticker peels
/// from its corner, flutters and slaps back; from 4.75 s the yellow quick card lifts and moves to the
/// top while its neighbours jiggle and join with gooey bridges, then returns. Pull the feed past its
/// top for a pit stop, drag the sticker's corner, hold a quick card for 320 ms to rearrange them, tap
/// a tile for its sheet, tap a dock tab for its page.
///
/// Differs from Swift: SF Symbols are drawn as paths; iOS 26 Liquid Glass (refraction) is a light
/// blur with a tint and rim; the sheets and tab pages are plain widgets in the same layout (no system
/// search field, toggles or segmented control).
class PaddockWidgetBento extends StatefulWidget {
  const PaddockWidgetBento({super.key, this.autoPlay = true, this.previewTime});

  static const loop = PwbMotion.loop;

  /// Whether the nine-second demo plays.
  final bool autoPlay;

  /// Freezes the demo at one loop time (taken `% loop`): tests and stills.
  final double? previewTime;

  @override
  State<PaddockWidgetBento> createState() => PaddockWidgetBentoState();
}

/// The bento's long press: only inside the quick cards' touch surface.
class _HoldRecognizer extends LongPressGestureRecognizer {
  _HoldRecognizer(this.allowed)
    : super(duration: const Duration(milliseconds: 320));
  final bool Function(Offset local) allowed;
  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      allowed(event.localPosition) && super.isPointerAllowed(event);
}

/// The tiles' taps: everywhere except the quick cards and the sticker's corner.
class _TileTapRecognizer extends TapGestureRecognizer {
  _TileTapRecognizer(this.allowed);
  final bool Function(Offset local) allowed;
  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      allowed(event.localPosition) && super.isPointerAllowed(event);
}

/// The sticker's corner: claims its finger at once (the feed does not scroll from there), a pan after
/// 10 points, else a tap.
class _PeelRecognizer extends OneSequenceGestureRecognizer {
  _PeelRecognizer(this.allowed);
  final bool Function(Offset local) allowed;
  void Function()? onBegan, onEnded, onTap;
  void Function(Offset translation)? onChanged;
  Offset _start = Offset.zero;
  bool _began = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      allowed(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _start = event.position;
    _began = false;
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      final d = event.position - _start;
      if (!_began && d.distance > 10) {
        _began = true;
        onBegan?.call();
      }
      if (_began) onChanged?.call(d);
    } else if (event is PointerUpEvent) {
      if (_began) {
        onEnded?.call();
      } else {
        onTap?.call();
      }
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      if (_began) onEnded?.call();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'peel';
}

class PaddockWidgetBentoState extends State<PaddockWidgetBento>
    with SingleTickerProviderStateMixin, EngineClock {
  final controller = PwbController();
  final look = PwbLook();
  final _frame = ValueNotifier(0);
  late final _painter = PwbScenePainter(look, _frame);
  final dock = PwbDockMotion();
  final pages = PwbPagesState();
  final _scroll = ScrollController();
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  PwbTab tab = PwbTab.home;
  PwbDestination? destination;
  bool guideVisible = true;
  bool _feedAtTop = true;
  double _scale = 1;

  // Touch-driven effects: the pull-to-refresh pit stop and the finger on the sticker.
  double? _livePitStart;
  bool _pullFromTop = false;
  bool peelHeld = false;
  double _peelDistance = 0, _peelAngle = _M.peelAngle;
  double? _peelReleaseStart;
  double _peelReleaseTotal = 0;
  double? _slapHapticAt;

  // The finger on a quick card.
  int? _cardPointer;
  int _cardId = -1;
  double _cardDownAt = 0;

  // The pressed tile (button style: 0.97 in 100 ms, back in 180 ms).
  int _pressTile = -1;
  double _pressAt = -10, _releaseAt = -10, _releaseFrom = 1;
  bool _pressed = false;

  bool _voiceOver = false;
  bool get _previewing => widget.previewTime != null;

  @override
  void initState() {
    super.initState();
    controller.appear(autoPlay: widget.autoPlay, quiet: false, now: 0);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (!PaddockWidgetBentoResources.ready) {
      PaddockWidgetBentoResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    _fill(now);
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  void _fontsChanged() {
    PwbScenePainter.fontsChanged();
    _frame.value++;
  }

  @override
  void didChangeDependencies() {
    // Quiet (Reduce Motion or VoiceOver) is set before EngineClock wakes, so the first frame rests.
    _voiceOver = MediaQuery.accessibleNavigationOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    controller.setQuiet(reduced || _voiceOver, now);
    dock.quiet = reduced;
    super.didChangeDependencies();
    _fill(now);
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    controller.setQuiet(reduced || _voiceOver, now);
    dock.quiet = reduced;
  }

  @override
  void didUpdateWidget(PaddockWidgetBento old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay)
      controller.setAutoPlay(widget.autoPlay, now);
    _fill(now);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.dispose();
    _scroll.dispose();
    _frame.dispose();
    super.dispose();
  }

  // MARK: clock

  @override
  bool get moving {
    if (_previewing) return false;
    final t = now;
    return controller.demoRuns ||
        controller.hasTransition ||
        controller.isDragging ||
        controller.hasPendingPress ||
        (controller.restartAt != null &&
            controller.isVisible &&
            !controller.isQuiet) ||
        (controller.isEditing && !reducedMotion) ||
        _livePitStart != null ||
        peelHeld ||
        _peelReleaseStart != null ||
        _slapHapticAt != null ||
        _pressed ||
        t - _releaseAt < .2 ||
        dock.moving(t);
  }

  @override
  void onTick(double now, double dt) {
    final slap = _slapHapticAt;
    if (slap != null && now >= slap) {
      _slapHapticAt = null;
      HapticFeedback.mediumImpact();
    }
    _cleanup(now);
    _fill(now);
    _frame.value++;
  }

  void _cleanup(double t) {
    final pit = _livePitStart;
    if (pit != null && t >= pit + _M.pitDuration) _livePitStart = null;
    final release = _peelReleaseStart;
    if (release != null && t >= release + _peelReleaseTotal) {
      _peelReleaseStart = null;
      _peelDistance = 0;
    }
  }

  /// Fills [look] for the frame at [t].
  void _fill(double t) {
    final f = look.frame;
    final preview = widget.previewTime;
    final peel = look.peel;
    if (preview != null) {
      final lt = preview % _M.loop;
      _M.sample(lt, controller.order, f);
    } else {
      controller.frame(t, f);
    }
    final loopTime = f.loopTime;
    final live = _livePitStart;
    look.pit = live != null && t - live < _M.pitDuration
        ? t - live
        : (loopTime >= 0 ? loopTime - _M.pitLoopStart : -1);
    if (preview == null && peelHeld) {
      peel.set(_peelDistance, _peelAngle, -1);
    } else if (preview == null &&
        _peelReleaseStart != null &&
        t - _peelReleaseStart! < _peelReleaseTotal) {
      final since = t - _peelReleaseStart!;
      if (reducedMotion) {
        peel.set(_peelDistance * (1 - _M.clamp(since / .2)), _peelAngle, -1);
      } else {
        _M.peelRelease(_peelDistance, _peelAngle, since, peel);
      }
    } else if (preview == null &&
        _peelReleaseStart == null &&
        _peelDistance > .5) {
      peel.set(_peelDistance, _peelAngle, -1);
    } else if (loopTime >= 0) {
      _M.peelDemo(loopTime, peel);
    } else {
      peel.set(0, _M.peelAngle, -1);
    }
    _M.withHint(peel);
    look
      ..jiggleTime = loopTime >= 0 ? loopTime : t
      ..reduced = reducedMotion
      ..guideVisible = guideVisible
      ..editing = controller.isEditing && preview == null
      ..pinned = pages.pinned;
    for (var i = 0; i < PwbTile.count; i++) {
      look.press[i] = 1;
    }
    if (_pressTile >= 0) look.press[_pressTile] = _pressValue(t);
    look.donePress = _pressTile == -2 ? _pressValue(t) : 1;
  }

  double _pressValue(double t) {
    if (_pressed) return 1 - .03 * ease(easeOutStrong, (t - _pressAt) / .10);
    return _releaseFrom +
        (1 - _releaseFrom) * ease(easeOutStrong, (t - _releaseAt) / .18);
  }

  void _press(int tile) {
    _pressTile = tile;
    _pressed = true;
    _pressAt = now;
    wake();
  }

  void _release() {
    if (!_pressed) return;
    _releaseFrom = _pressValue(now);
    _pressed = false;
    _releaseAt = now;
    wake();
  }

  void _wakeAndPaint() {
    _fill(now);
    _frame.value++;
    wake();
  }

  // MARK: hit testing (reference points)

  Offset _ref(Offset local) => local / _scale;

  bool _inCards(Offset local) =>
      !_previewing && _T.touchSurface.contains(_ref(local));

  static final _peelRect = _T.peelSpot.shift(_T.hero.topLeft);

  bool _inPeel(Offset local) => !_previewing && _peelRect.contains(_ref(local));

  bool _tapAllowed(Offset local) =>
      !_previewing && !_inCards(local) && !_inPeel(local);

  /// The tile under [p] (reference points), -2 for Done, -3 for the guide's close button, -1 none.
  int _tileAt(Offset p) {
    if (controller.isEditing) {
      final done = Rect.fromCenter(
        center: const Offset(_T.doneCenterX, _T.doneCenterY),
        width: _T.doneWidth,
        height: _T.doneHeight / _scale,
      );
      if (done.contains(p)) return -2;
    }
    if (guideVisible) {
      final close = Offset(
        _T.guide.right - _T.guideCloseInset - _T.closeSize / 2,
        _T.guide.top + _T.closeCenterY,
      );
      if ((p - close).dx.abs() <= 22 / _scale &&
          (p - close).dy.abs() <= 22 / _scale)
        return -3;
    }
    const rects = [
      _T.pitcast,
      _T.stats,
      _T.glossary,
      _T.education,
      _T.hero,
      _T.guide,
      _T.banner,
    ];
    const tiles = [
      PwbTile.pitcast,
      PwbTile.stats,
      PwbTile.glossary,
      PwbTile.education,
      PwbTile.hero,
      PwbTile.guide,
      PwbTile.banner,
    ];
    for (var i = 0; i < rects.length; i++) {
      if (tiles[i] == PwbTile.guide && !guideVisible) continue;
      if (rects[i].contains(p)) return tiles[i];
    }
    return -1;
  }

  void _tileAction(int tile) {
    switch (tile) {
      case -2:
        doneEditing();
      case -3:
        setState(() => guideVisible = false);
        _wakeAndPaint();
      case PwbTile.pitcast:
        present(PwbDestination.pitcast);
      case PwbTile.stats:
        present(PwbDestination.stats);
      case PwbTile.glossary:
        present(PwbDestination.glossary);
      case PwbTile.education:
        present(PwbDestination.education);
      case PwbTile.hero || PwbTile.banner:
        present(PwbDestination.widgetStudio);
      case PwbTile.guide:
        present(PwbDestination.guide);
    }
  }

  // MARK: quick cards

  int _nearestCard(double y) {
    final f = look.frame;
    var best = -1;
    var distance = double.infinity;
    for (var id = 0; id < 3; id++) {
      final d = (f.cardY[id] - y).abs();
      if (d < distance) {
        distance = d;
        best = id;
      }
    }
    return distance <= _T.pickRadius ? best : -1;
  }

  /// A touch's y as a card-top coordinate: the controller compares it with the slots' tops.
  double _cardY(Offset local) => _ref(local).dy - _T.quick.height / 2;

  void _cardDown(PointerDownEvent e) {
    if (!_inCards(e.localPosition) || tab != PwbTab.home) return;
    controller.frame(now, look.frame);
    final y = _cardY(e.localPosition);
    final id = _nearestCard(y);
    if (id < 0) return;
    if (_cardPointer != null && _cardPointer != e.pointer) {
      controller.beginPress(id, y, e.pointer, now);
      _cardPointer = null;
      _wakeAndPaint();
      return;
    }
    _cardPointer = e.pointer;
    _cardId = id;
    _cardDownAt = now;
    controller.beginPress(id, y, e.pointer, now);
    _wakeAndPaint();
  }

  void _cardUp(PointerUpEvent e) {
    if (_cardPointer != e.pointer || controller.isDragging) return;
    final id = _cardId;
    final editing = controller.isEditing;
    controller.endDrag(e.pointer, now);
    _cardPointer = null;
    _wakeAndPaint();
    if (!editing)
      present(
        id == PwbCard.laps
            ? PwbDestination.laps
            : (id == PwbCard.reflex
                  ? PwbDestination.reflex
                  : PwbDestination.homeCards),
      );
  }

  void _cardCancel([int? pointer]) {
    if (_cardPointer == null || (pointer != null && pointer != _cardPointer))
      return;
    controller.cancelDrag(now);
    _cardPointer = null;
    _wakeAndPaint();
  }

  void _holdStart(LongPressStartDetails d) {
    final owner = _cardPointer;
    if (owner == null) return;
    controller.beginDrag(
      _cardId,
      _cardY(d.localPosition),
      owner,
      math.max(now, _cardDownAt + _M.longPress),
    );
    if (controller.isDragging) HapticFeedback.lightImpact();
    _wakeAndPaint();
  }

  void _holdMove(LongPressMoveUpdateDetails d) {
    final owner = _cardPointer;
    if (owner == null || !controller.isDragging) return;
    if (controller.updateDrag(_cardY(d.localPosition), owner, now))
      HapticFeedback.selectionClick();
    _wakeAndPaint();
  }

  void _holdEnd(LongPressEndDetails d) {
    final owner = _cardPointer;
    if (owner == null) return;
    if (controller.endDrag(owner, now)) HapticFeedback.lightImpact();
    _cardPointer = null;
    _wakeAndPaint();
  }

  void doneEditing() {
    controller.done(now);
    setState(() {});
    _wakeAndPaint();
  }

  void move(int id, int offset) {
    if (!controller.isEditing) controller.setEditing(true, now);
    if (controller.move(id, offset, now)) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        '${_T.cardNames[id]} moved',
        TextDirection.ltr,
      );
    }
    setState(() {});
    _wakeAndPaint();
  }

  void _restoreOrder() {
    controller
      ..done(now)
      ..order = [0, 1, 2]
      ..restartAt = widget.autoPlay ? now + 2 : null;
    setState(() {});
    _wakeAndPaint();
  }

  // MARK: sticker

  void _peelBegan() {
    _peelReleaseStart = null;
    peelHeld = true;
    controller.holdDemo(now + 30);
    setState(() {});
    _wakeAndPaint();
  }

  void _peelMoved(Offset translation) {
    final d = translation / _scale;
    _peelDistance = math.min(_M.touchMaxDistance, d.distance);
    _peelAngle = math.atan2(d.dy, d.dx) * 180 / math.pi;
    _wakeAndPaint();
  }

  /// Letting go drops the corner back (accelerating), then it slaps: a press, a shake and a medium impact.
  void _peelEnded() {
    if (!peelHeld) return;
    peelHeld = false;
    _peelReleaseStart = now;
    if (reducedMotion) {
      _peelReleaseTotal = .2;
      controller.holdDemo(now + .2);
    } else {
      _peelReleaseTotal = _M.release + _M.slapEnd;
      controller.holdDemo(now + _peelReleaseTotal);
      _slapHapticAt = now + _M.release;
    }
    setState(() {});
    _wakeAndPaint();
  }

  // MARK: feed, pull, tabs, sheets

  void _syncVisible() => controller.setVisible(
    tab == PwbTab.home && _feedAtTop && destination == null,
    now,
  );

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    final pixels = n.metrics.pixels;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _pullFromTop = tab == PwbTab.home && pixels <= 4 * _scale && !peelHeld;
      if (_cardPointer != null && !controller.isDragging) _cardCancel();
    }
    if (tab == PwbTab.home) {
      final top = pixels <= 4 * _scale;
      if (top != _feedAtTop) {
        _feedAtTop = top;
        _syncVisible();
        _wakeAndPaint();
      }
    }
    return false;
  }

  void _feedPointerUp(PointerUpEvent e) {
    if (!_pullFromTop) return;
    _pullFromTop = false;
    final pulled = _scroll.hasClients
        ? math.max(0.0, -_scroll.position.pixels)
        : 0.0;
    final velocity = _velocity.getVelocity().pixelsPerSecond.dy;
    final far = pulled >= _M.pullTrigger * _scale;
    final flick =
        velocity >= _M.pullFlick * _scale &&
        pulled >= _M.pullTrigger * _M.pullFlickShare * _scale;
    if (reducedMotion || !(far || flick) || _livePitStart != null) return;
    _livePitStart = now;
    controller.holdDemo(now + _M.pitDuration);
    HapticFeedback.lightImpact();
    _wakeAndPaint();
  }

  void present(PwbDestination value) {
    controller
      ..cancelDrag(now)
      ..setVisible(false, now);
    setState(() => destination = value);
    _wakeAndPaint();
  }

  void dismissSheet() {
    setState(() => destination = null);
    _syncVisible();
    _wakeAndPaint();
  }

  void selectTab(PwbTab next) {
    if (tab == next) return;
    HapticFeedback.selectionClick();
    _cardPointer = null;
    if (controller.isEditing) controller.done(now);
    dock.select(next.index, now);
    setState(() {
      tab = next;
      _feedAtTop = true;
    });
    _syncVisible();
    _wakeAndPaint();
  }

  late final _arrange = PwbArrangeActions(
    order: () => controller.order,
    editing: () => controller.isEditing,
    move: move,
    toggleArrange: () {
      controller.setEditing(!controller.isEditing, now);
      setState(() {});
      _wakeAndPaint();
    },
    restoreOrder: _restoreOrder,
    restoreGuide: () => setState(() => guideVisible = true),
  );

  // MARK: build

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final insets = media.padding;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final height = box.maxHeight.isFinite
            ? box.maxHeight
            : media.size.height;
        _scale = width / _T.referenceWidth;
        final s = _scale;
        final contentHeight =
            math.max(
              _T.contentMinHeight,
              _T.contentHeight + pages.pinned.length * _T.pinnedPitch,
            ) *
            s;
        final feed = tab == PwbTab.home
            ? _home(width, contentHeight, s)
            : Padding(
                padding: EdgeInsets.only(top: insets.top),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: _T.contentMinHeight * s,
                  ),
                  child: PwbSecondaryPage(
                    tab: tab,
                    scale: s,
                    state: pages,
                    arrange: _arrange,
                  ),
                ),
              );
        return Semantics(
          container: true,
          label: 'Paddock widget bento',
          hint:
              'Pull down to rebuild the bento; hold a quick card to rearrange',
          child: ColoredBox(
            color: const Color(0xFF000000),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Listener(
                    onPointerDown: (e) =>
                        _velocity.addPosition(e.timeStamp, e.position),
                    onPointerMove: (e) =>
                        _velocity.addPosition(e.timeStamp, e.position),
                    onPointerUp: _feedPointerUp,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: SingleChildScrollView(
                        key: ValueKey(tab),
                        controller: _scroll,
                        physics: peelHeld
                            ? const NeverScrollableScrollPhysics()
                            : const BouncingScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                        child: Column(
                          children: [
                            SizedBox(width: width, child: feed),
                            SizedBox(
                              height: _T.bottomClearance * s + insets.bottom,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: (width - _T.dockWidth * s) / 2,
                  bottom: _T.dockBottom * s,
                  child: PwbDock(
                    scale: s,
                    motion: dock,
                    clock: () => now,
                    repaint: _frame,
                    onSelect: selectTab,
                  ),
                ),
                if (destination != null) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: dismissSheet,
                      child: ColoredBox(color: rgb(0x000000, .4)),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: insets.top + 10,
                    height: height - insets.top - 10,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(destination),
                      tween: Tween(begin: reducedMotion ? 0 : 1, end: 0),
                      duration: const Duration(milliseconds: 380),
                      curve: easeOutStrong,
                      builder: (context, v, child) => Transform.translate(
                        offset: Offset(0, v * (height - insets.top)),
                        child: child,
                      ),
                      child: PwbSheet(
                        destination: destination!,
                        state: pages,
                        arrange: _arrange,
                        onDone: dismissSheet,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _home(double width, double height, double s) {
    final gestures = <Type, GestureRecognizerFactory>{
      _HoldRecognizer: GestureRecognizerFactoryWithHandlers<_HoldRecognizer>(
        () => _HoldRecognizer(_inCards),
        (r) => r
          ..onLongPressStart = _holdStart
          ..onLongPressMoveUpdate = _holdMove
          ..onLongPressEnd = _holdEnd,
      ),
      _TileTapRecognizer:
          GestureRecognizerFactoryWithHandlers<_TileTapRecognizer>(
            () => _TileTapRecognizer(_tapAllowed),
            (r) => r
              ..onTapDown = (d) {
                final tile = _tileAt(_ref(d.localPosition));
                if (tile >= 0 || tile == -2) _press(tile);
              }
              ..onTapUp = (d) {
                _release();
                final tile = _tileAt(_ref(d.localPosition));
                if (tile != -1) _tileAction(tile);
              }
              ..onTapCancel = _release,
          ),
      _PeelRecognizer: GestureRecognizerFactoryWithHandlers<_PeelRecognizer>(
        () => _PeelRecognizer(_inPeel),
        (r) => r
          ..onBegan = _peelBegan
          ..onChanged = _peelMoved
          ..onEnded = _peelEnded
          ..onTap = () => present(PwbDestination.widgetStudio),
      ),
    };
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: Listener(
              onPointerDown: _cardDown,
              onPointerUp: _cardUp,
              onPointerCancel: (e) => _cardCancel(e.pointer),
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: gestures,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _painter,
                    size: Size(width, height),
                  ),
                ),
              ),
            ),
          ),
          ..._semantics(s),
        ],
      ),
    );
  }

  List<Widget> _semantics(double s) {
    Widget node(Rect r, String label, VoidCallback onTap, {String? hint}) =>
        Positioned(
          left: r.left * s,
          top: r.top * s,
          width: r.width * s,
          height: r.height * s,
          child: Semantics(
            button: true,
            label: label,
            hint: hint,
            onTap: onTap,
          ),
        );
    final f = look.frame;
    return [
      for (final id in PwbCard.all)
        node(
          Rect.fromLTWH(
            _T.quick.left,
            f.cardY[id],
            _T.quick.width,
            _T.quick.height,
          ),
          _T.cardLabels[id],
          () => present(
            id == PwbCard.laps
                ? PwbDestination.laps
                : (id == PwbCard.reflex
                      ? PwbDestination.reflex
                      : PwbDestination.homeCards),
          ),
          hint: 'Hold to rearrange the quick cards',
        ),
      node(_T.pitcast, _T.pitcastLabel, () => present(PwbDestination.pitcast)),
      node(_T.stats, _T.statsLabel, () => present(PwbDestination.stats)),
      node(
        _T.glossary,
        'Race glossary',
        () => present(PwbDestination.glossary),
      ),
      node(
        _T.education,
        'Race education',
        () => present(PwbDestination.education),
      ),
      node(_T.hero, _T.heroLabel, () => present(PwbDestination.widgetStudio)),
      if (guideVisible)
        node(
          _T.guide,
          '${_T.guideTitleText} ${_T.guideHelperText.join(' ')}',
          () => present(PwbDestination.guide),
        ),
      node(
        _T.banner,
        _T.bannerLabel,
        () => present(PwbDestination.widgetStudio),
      ),
      if (controller.isEditing)
        node(
          Rect.fromCenter(
            center: const Offset(_T.doneCenterX, _T.doneCenterY),
            width: _T.doneWidth,
            height: _T.doneHeight / s,
          ),
          'Done',
          doneEditing,
          hint: 'Finish arranging quick cards',
        ),
    ];
  }
}
