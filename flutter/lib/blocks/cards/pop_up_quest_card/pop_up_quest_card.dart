import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = PopUpQuestCardMotion;

/// A kids' adventure app: a list of quest cards whose illustrations are layers of paper. Tap a card
/// and its picture grows into a pop-up book that stands up, layer by layer, above a sheet of the
/// quest's activities. Drag sideways to look around the scene, drag down (or Back) to fold it shut.
class PopUpQuestCard extends StatefulWidget {
  const PopUpQuestCard({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [PopUpQuestCardMotion.loop]).
  final double? previewTime;

  @override
  State<PopUpQuestCard> createState() => _PopUpQuestCardState();
}

void _haptic(int kind) =>
    kind == 0 ? HapticFeedback.lightImpact() : HapticFeedback.selectionClick();

class _PopUpQuestCardState extends State<PopUpQuestCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final clock = PopUpQuestClock(_haptic);
  final art = PopUpQuestArt();
  final _preview = PopUpQuestPose();
  final _repaint = ValueNotifier(0);
  PopUpQuestLayout? layout;
  bool _open = false;

  int? _pointer;
  int _pressTarget = -1;
  Rect _pressRect = Rect.zero;
  double _pressBeganAt = 0, _releaseAt = -1;
  bool _panning = false;
  Offset _start = Offset.zero;
  VelocityTracker? _velocity;

  @override
  void initState() {
    super.initState();
    if (!PopUpQuestResources.ready) {
      PopUpQuestResources.load().then((_) {
        if (mounted) setState(() {});
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    art.drop();
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      clock.moving(widget.autoPlay, reducedMotion);

  @override
  void onTick(double now, double dt) {
    clock.step(dt, widget.autoPlay, reducedMotion);
    if (_releaseAt >= 0 && clock.now >= _releaseAt) {
      _releaseAt = -1;
      clock.pressed = -1;
    }
    _repaint.value++;
    final open = clock.pose.o > .5;
    if (open != _open) setState(() => _open = open);
  }

  @override
  void didUpdateWidget(PopUpQuestCard old) {
    super.didUpdateWidget(old);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    art.dispose();
    _repaint.dispose();
    super.dispose();
  }

  PopUpQuestPose get pose {
    final t = widget.previewTime;
    return t == null ? clock.pose : _M.at(t, _preview);
  }

  int get active => widget.previewTime == null ? clock.active : 0;

  void _activatePress(int target) {
    _releaseAt = -1;
    _pressBeganAt = clock.now;
    clock.pressed = target;
    wake();
  }

  /// The pressed look stays at least 130 ms, as React Native's Pressability keeps it.
  void _deactivatePress() {
    _releaseAt = clock.now + math.max(0, .13 - (clock.now - _pressBeganAt));
    wake();
  }

  bool _panAllowed(PopUpQuestLayout l, Offset p) =>
      clock.pose.o > .5 &&
      _pressTarget != 4 &&
      p.dy < math.min(l.heroH, l.sheetY(clock.pose.o)) &&
      !Rect.fromLTWH(16, l.top + 6, 44, 44).contains(p);

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null ||
        widget.previewTime != null ||
        _pointer != null ||
        !PopUpQuestResources.ready)
      return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _panning = false;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _pressTarget = -1;
    final p = e.localPosition;
    void press(int target, Rect r, [double scale = 1]) {
      if (!r.contains(p)) return;
      _pressTarget = target;
      _pressRect = Rect.fromLTWH(
        r.left - 20 * scale,
        r.top - 20 * scale,
        r.width + 40 * scale,
        r.height + 50 * scale,
      );
      _activatePress(target);
    }

    final o = clock.pose.o;
    if (o > .5) {
      final shift = (1 - _M.smooth(.25, 1, o)) * (l.h - l.sheetTop + 40);
      press(4, Rect.fromLTWH(16, l.top + 6, 44, 44));
      press(5, Rect.fromLTWH(20, l.h - l.bottom - 68 + shift, l.w - 108, 56));
      press(6, Rect.fromLTWH(l.w - 76, l.h - l.bottom - 68 + shift, 56, 56));
    } else {
      final scale = 1 - .04 * _M.smooth(0, .55, o);
      for (var i = 0; i < 4; i++) {
        final c = l.card(i);
        press(
          i,
          Rect.fromLTWH(
            l.w / 2 + (c.left - l.w / 2) * scale,
            l.h / 2 + (c.top - l.h / 2) * scale,
            c.width * scale,
            c.height * scale,
          ),
          scale,
        );
      }
    }
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final translation = e.localPosition - _start;
    if (!_panning && translation.distance >= 8 && _panAllowed(l, _start)) {
      _panning = true;
      // The pan takes the touch over: no press, no tap.
      if (_pressTarget >= 0) _deactivatePress();
      _pressTarget = -1;
      clock.panBegan(translation, l.heroH);
      wake();
      return;
    }
    if (_panning) {
      clock.panChanged(translation, l.heroH);
      wake();
      return;
    }
    if (_pressTarget < 0) return;
    if (_pressRect.contains(e.localPosition)) {
      if (clock.pressed != _pressTarget) _activatePress(_pressTarget);
    } else if (clock.pressed == _pressTarget) {
      _deactivatePress();
    }
  }

  void _up(PointerEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _pointer = null;
    if (_panning) {
      _panning = false;
      clock.panEnded(
        _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero,
        l.heroH,
      );
    } else {
      final target = _pressTarget;
      final valid = e is PointerUpEvent && _pressRect.contains(e.localPosition);
      if (target >= 0) _deactivatePress();
      if (valid && target >= 0 && target < 4) clock.open(target);
      if (valid && target == 4) clock.close();
    }
    _pressTarget = -1;
    _velocity = null;
    wake();
  }

  void _openQuest(int i) {
    if (widget.previewTime != null) return;
    clock.open(i);
    wake();
  }

  void _close() {
    if (widget.previewTime != null) return;
    clock.close();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return ColoredBox(
      color: const Color(0xFFFBF8F3),
      child: LayoutBuilder(
        builder: (context, box) {
          final next = PopUpQuestLayout(
            box.maxWidth,
            box.maxHeight,
            media.padding.top,
            media.padding.bottom,
          );
          final l = layout != null && layout!.same(next)
              ? layout!
              : (layout = next);
          final quests = PopUpQuestResources.quests;
          Widget node(
            Rect r,
            String label, {
            bool button = false,
            bool header = false,
            VoidCallback? onTap,
          }) => Positioned.fromRect(
            rect: r,
            child: Semantics(
              container: true,
              button: button,
              header: header,
              label: label,
              onTap: onTap,
              child: const SizedBox.expand(),
            ),
          );
          final nodes = <Widget>[];
          if (quests.isNotEmpty) {
            if (!_open) {
              nodes.addAll([
                node(Rect.fromLTWH(20, l.top + 8, 200, 20), 'Hi, Mia & Theo'),
                node(
                  Rect.fromLTWH(20, l.top + 30, 240, 36),
                  'Where to next?',
                  header: true,
                ),
                node(Rect.fromLTWH(l.w - 64, l.top + 12, 44, 44), 'Profile'),
                node(
                  Rect.fromLTWH(16, l.top + 74, l.w - 32, 50),
                  'Search next adventure',
                ),
                node(
                  Rect.fromLTWH(20, l.top + 140, l.w - 40, 28),
                  'Recommended for you!',
                  header: true,
                ),
                for (var i = 0; i < quests.length; i++)
                  node(
                    l.card(i),
                    '${quests[i].title}, ${quests[i].price}',
                    button: true,
                    onTap: () => _openQuest(i),
                  ),
              ]);
            } else {
              final q = quests[active];
              final (cats, sub, acts) = art.sheetPositions();
              nodes.addAll([
                node(
                  Rect.fromLTWH(0, 0, l.w, l.heroH),
                  '${q.title} pop-up scene. Drag sideways to look around, drag down to close',
                ),
                node(
                  Rect.fromLTWH(16, l.top + 6, 44, 44),
                  'Back to quests',
                  button: true,
                  onTap: _close,
                ),
                node(
                  Rect.fromLTWH(20, l.sheetTop + 29, l.w - 40, 40),
                  '${q.title}!',
                  header: true,
                ),
                for (var i = 0; i < q.cats.length; i++)
                  node(
                    Rect.fromLTWH(
                      20 + i * (l.w - 112) / 3,
                      l.sheetTop + cats,
                      72,
                      74,
                    ),
                    q.cats[i][1],
                  ),
                node(
                  Rect.fromLTWH(20, l.sheetTop + sub, l.w - 40, 26),
                  'Activities:',
                  header: true,
                ),
                for (var i = 0; i < q.acts.length; i++)
                  node(
                    Rect.fromLTWH(
                      20,
                      l.sheetTop + acts + 8 + i * 72,
                      l.w - 40,
                      64,
                    ),
                    '${q.acts[i]['title']}, ${q.acts[i]['sub']}',
                  ),
                node(
                  Rect.fromLTWH(20, l.h - l.bottom - 68, l.w - 108, 56),
                  'Book ${q.title}',
                  button: true,
                  onTap: () {},
                ),
                node(
                  Rect.fromLTWH(l.w - 76, l.h - l.bottom - 68, 56, 56),
                  'Pick dates',
                  button: true,
                  onTap: () {},
                ),
              ]);
            }
          }
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _Painter(this, _repaint)),
                ),
                ...nodes,
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final _PopUpQuestCardState s;

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final preview = s.widget.previewTime != null;
    canvas.clipRect(Offset.zero & size);
    s.art.paint(
      canvas,
      l,
      s.pose,
      s.active,
      preview ? -1 : s.clock.pressed,
      s.reducedMotion && !preview,
    );
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
