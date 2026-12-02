import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'cards.dart';
import 'motion.dart';

export 'cards.dart' show SwipeDownDeckCard;

typedef _M = SwipeDownDeckModel;

/// Where things sit on a screen of [width] × [height] with the safe area's [top] and [bottom].
class SwipeDownDeckLayout {
  SwipeDownDeckLayout(this.width, this.height, this.top, double bottom) {
    cardW = width - _M.margin * 2;
    cardTop = top + _M.header + _M.chipsGap + _M.chipHeight + _M.cardGap;
    trayTop = height - math.max(bottom, 16) - _M.trayHeight;
    cardH = math.min(cardW * _M.cardRatio, trayTop - _M.trayGap - cardTop);
    pitch = cardW + _M.margin - _M.peek;
  }

  final double width, height, top;
  late final double cardW, cardH, cardTop, trayTop, pitch;

  Rect get menu => Rect.fromLTWH(width - 4 - 44, top, 44, 44);
  double get chipsTop => top + _M.header + _M.chipsGap;
}

const _background = 0x121212,
    _chipFill = 0x222222,
    _chipInk = 0x8a8a8a,
    _chipOnFill = 0xededed;
const _chipOnInk = 0x111111,
    _countFill = 0x2a2a2a,
    _trayFill = 0x1b1b1b,
    _pocketFill = 0x232323;
const _hintInk = 0xe5e5e5;

/// A card browser with a deck at the bottom: swipe sideways to browse, swipe a card down to put it in
/// the deck. The card shrinks and tilts as it is pulled, the tray lifts and glows in its colour, and on
/// release the card drops into the tray as the front of a stack while the next one springs in.
class SwipeDownDeck extends StatefulWidget {
  const SwipeDownDeck({
    super.key,
    this.cards = SwipeDownDeckCard.samples,
    this.title = 'Available Cards',
    this.chips = const ['All', 'New', 'Protocols', 'Supplements', 'Diets'],
    this.hint = 'Swipe the card down to add to your deck',
    this.deckLabel = 'My Deck',
    this.autoPlay = false,
    this.previewTime,
    this.onAdd,
    this.onSelect,
    this.onMenu,
  });

  final List<SwipeDownDeckCard> cards;
  final String title;

  /// The filter chips; the first one shows every card, the others match a card's `filters`.
  final List<String> chips;
  final String hint;
  final String deckLabel;

  /// Stashes and browses cards by itself every 10 s, then empties the deck again.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [SwipeDownDeckModel.loop]).
  final double? previewTime;

  /// Called when a card is put in the deck.
  final ValueChanged<SwipeDownDeckCard>? onAdd;

  /// Called when another card comes to the front.
  final ValueChanged<SwipeDownDeckCard>? onSelect;
  final VoidCallback? onMenu;

  @override
  State<SwipeDownDeck> createState() => SwipeDownDeckState();
}

enum _Zone { none, menu, chips, cards }

class SwipeDownDeckState extends State<SwipeDownDeck>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _SwipeDownDeckPainter(this, _repaint);
  late SwipeDownDeckModel model = _fresh();
  SwipeDownDeckModel? _preview;
  (double, double)? _previewKey;
  EdgeInsets insets = EdgeInsets.zero;
  double chipScroll = 0;
  bool addPressed = false;

  int? _pointer;
  _Zone _zone = _Zone.none;
  bool _dragging = false;
  Offset _start = Offset.zero;
  double _scrollStart = 0;
  VelocityTracker? _tracker;
  int _focus = 0, _chip = 0, _stashed = 0;

  bool get _auto => widget.autoPlay && !reducedMotion;

  SwipeDownDeckModel _fresh() => SwipeDownDeckModel(
    cards: widget.cards,
    chips: widget.chips,
    autoPlay: widget.autoPlay && !reducedMotion,
  )..reduced = reducedMotion;

  /// The model to draw: the live one, or the loop replayed to [SwipeDownDeck.previewTime].
  SwipeDownDeckModel shown(double pitch) {
    final t = widget.previewTime;
    if (t == null) return model;
    final key = (t % _M.loop, pitch);
    if (_previewKey != key || _preview == null) {
      _previewKey = key;
      _preview = SwipeDownDeckModel(cards: widget.cards, chips: widget.chips)
        ..pitch = pitch
        ..advance(key.$1);
    }
    return _preview!;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SwipeDownDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.cards != widget.cards ||
        oldWidget.chips != widget.chips) {
      model = _fresh();
      _previewKey = null;
    }
    if (oldWidget.previewTime != widget.previewTime) _previewKey = null;
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model = _fresh();
    _previewKey = null;
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null && (_auto || model.busy || _pointer != null);

  @override
  void onTick(double now, double dt) {
    model.advance(dt);
    _flush();
  }

  void _flush() {
    for (final cue in model.cues) {
      switch (cue) {
        case SwipeDownDeckCue.press:
          HapticFeedback.mediumImpact();
        case SwipeDownDeckCue.land:
          HapticFeedback.lightImpact();
        case SwipeDownDeckCue.select:
          HapticFeedback.selectionClick();
      }
    }
    model.cues.clear();
    for (final id in model.added) {
      widget.onAdd?.call(widget.cards[id]);
    }
    model.added.clear();
    for (final id in model.selected) {
      widget.onSelect?.call(widget.cards[id]);
    }
    model.selected.clear();
    _repaint.value++;
    if (_focus != model.focus ||
        _chip != model.chip ||
        _stashed != model.stashed.length) {
      _focus = model.focus;
      _chip = model.chip;
      _stashed = model.stashed.length;
      setState(() {});
    }
  }

  void _act(void Function() action) {
    if (widget.previewTime != null) return;
    action();
    _flush();
    wake();
  }

  SwipeDownDeckLayout get _layout {
    final size = (context.findRenderObject()! as RenderBox).size;
    return SwipeDownDeckLayout(
      size.width,
      size.height,
      insets.top,
      insets.bottom,
    );
  }

  /// The chips' left edges and widths, the search circle first.
  static List<(double, double)> chipFrames(List<String> chips, double scroll) {
    var x = 16 - scroll;
    final frames = <(double, double)>[(x, _M.chipHeight)];
    x += _M.chipHeight + 8;
    for (final chip in chips) {
      final w =
          textPainter(
            chip,
            typeStyle(13, rgb(_chipInk), weight: FontWeight.w600),
          ).width +
          28;
      frames.add((x, w));
      x += w + 8;
    }
    return frames;
  }

  double _chipsMax(double width) {
    final frames = chipFrames(widget.chips, 0);
    return math.max(0, frames.last.$1 + frames.last.$2 + 16 - width);
  }

  Rect _addRect(SwipeDownDeckLayout l) {
    final f = model.focus;
    if (f < 0 || !model.visible.contains(f)) return Rect.zero;
    final pose = SwipeDownDeckPose();
    model
      ..pitch = l.pitch
      ..pose(f, pose, l.width, l.cardH, l.cardTop, l.trayTop);
    final left = (l.width - l.cardW) / 2 + pose.x;
    return SwipeDownDeckFacePainter.addRect(
      l.cardW,
    ).shift(Offset(left, l.cardTop + pose.y)).inflate(6);
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final l = _layout;
    final p = e.localPosition;
    _pointer = e.pointer;
    _start = p;
    _dragging = false;
    _tracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    if (l.menu.contains(p)) {
      _zone = _Zone.menu;
    } else if (p.dy >= l.chipsTop && p.dy < l.chipsTop + _M.chipHeight) {
      _zone = _Zone.chips;
      _scrollStart = chipScroll;
    } else if (p.dy >= l.cardTop && p.dy < l.trayTop) {
      _zone = _Zone.cards;
      if (_addRect(l).contains(p)) {
        addPressed = true;
        _repaint.value++;
      }
    } else {
      _zone = _Zone.none;
    }
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition;
    _tracker?.addPosition(e.timeStamp, p);
    final t = p - _start;
    if (!_dragging && t.distance >= 8) {
      _dragging = true;
      addPressed = false;
      if (_zone == _Zone.cards)
        _act(() => model.dragBegan(t.dy.abs() > t.dx.abs()));
    }
    if (!_dragging) return;
    if (_zone == _Zone.cards) {
      _act(() => model.dragChanged(t.dx, t.dy));
    } else if (_zone == _Zone.chips) {
      chipScroll = (_scrollStart - t.dx).clamp(0.0, _chipsMax(_layout.width));
      _repaint.value++;
    }
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    final l = _layout;
    if (_zone == _Zone.cards) {
      if (_dragging) {
        final v = cancelled
            ? Offset.zero
            : _tracker!.getVelocity().pixelsPerSecond;
        _act(() => model.dragEnded(v.dx, v.dy));
      } else if (addPressed && !cancelled && _addRect(l).contains(p)) {
        _act(() => model.add(model.focus));
      }
    } else if (!_dragging && !cancelled) {
      if (_zone == _Zone.menu && l.menu.contains(p)) {
        _act(model.touched);
        widget.onMenu?.call();
      } else if (_zone == _Zone.chips) {
        final frames = chipFrames(widget.chips, chipScroll);
        for (var i = 1; i < frames.length; i++) {
          if (p.dx >= frames[i].$1 && p.dx < frames[i].$1 + frames[i].$2) {
            _act(() => model.selectChip(i - 1));
          }
        }
      }
    }
    addPressed = false;
    _dragging = false;
    _zone = _Zone.none;
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final m = model;
    final focus = m.focus >= 0 && m.focus < widget.cards.length
        ? widget.cards[m.focus]
        : null;
    return ColoredBox(
      color: rgb(_background),
      child: LayoutBuilder(
        builder: (context, box) {
          final l = SwipeDownDeckLayout(
            box.maxWidth,
            box.maxHeight,
            insets.top,
            insets.bottom,
          );
          final frames = chipFrames(widget.chips, chipScroll);
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: (e) => _up(e, cancelled: true),
                  child: CustomPaint(painter: _painter, size: Size.infinite),
                ),
              ),
              Positioned(
                left: 16,
                top: l.top,
                width: l.width - 64,
                height: _M.header,
                child: Semantics(
                  header: true,
                  label:
                      '${widget.title}, ${widget.cards.length - m.stashed.length}',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: l.menu,
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Menu',
                  onTap: () {
                    _act(model.touched);
                    widget.onMenu?.call();
                  },
                  child: const SizedBox.expand(),
                ),
              ),
              for (var i = 0; i < widget.chips.length; i++)
                if (frames[i + 1].$1 < l.width &&
                    frames[i + 1].$1 + frames[i + 1].$2 > 0)
                  Positioned(
                    left: frames[i + 1].$1,
                    top: l.chipsTop,
                    width: frames[i + 1].$2,
                    height: _M.chipHeight,
                    child: Semantics(
                      container: true,
                      button: true,
                      selected: m.chip == i,
                      label: widget.chips[i],
                      onTap: () => _act(() => model.selectChip(i)),
                      child: const SizedBox.expand(),
                    ),
                  ),
              if (focus != null && m.visible.contains(m.focus))
                Positioned(
                  left: (l.width - l.cardW) / 2,
                  top: l.cardTop,
                  width: l.cardW,
                  height: l.cardH,
                  child: Semantics(
                    container: true,
                    label:
                        '${focus.title}. ${focus.tags.join(', ')}. ${focus.description}',
                    hint: widget.hint,
                    onIncrease: () => _act(() => model.browse(1)),
                    onDecrease: () => _act(() => model.browse(-1)),
                    customSemanticsActions: {
                      CustomSemanticsAction(
                        label: 'Add ${focus.title} to the deck',
                      ): () =>
                          _act(() => model.add(model.focus)),
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              Positioned(
                left: 0,
                top: l.trayTop,
                width: l.width,
                height: _M.trayHeight,
                child: Semantics(
                  label: m.stashed.isEmpty
                      ? widget.hint
                      : '${widget.deckLabel}, ${m.landed}',
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SwipeDownDeckPainter extends CustomPainter {
  _SwipeDownDeckPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final SwipeDownDeckState state;

  final _face = SwipeDownDeckFacePainter();
  final _pose = SwipeDownDeckPose();
  final _fill = Paint();
  final _layer = Paint();
  final _tints = <(int, double, double), Shader>{};
  final _glows = <(int, double), Shader>{};
  final _order = <int>[];
  final _keys = <double>[];

  void _alpha(Canvas c, Rect? bounds, double a) {
    if (a >= .999) {
      c.save();
    } else {
      // Alpha through a colour matrix, not the layer paint's opacity: Impeller hands a
      // layer's opacity down to its children and fails validation on some of them.
      _layer.color = const Color(0xFF000000);
      _layer.colorFilter = ColorFilter.matrix(<double>[
        1, 0, 0, 0, 0, //
        0, 1, 0, 0, 0, //
        0, 0, 1, 0, 0, //
        0, 0, 0, a, 0,
      ]);
      c.saveLayer(bounds, _layer);
      _layer.colorFilter = null;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = canvas;
    final st = state;
    final w = st.widget;
    final l = SwipeDownDeckLayout(
      size.width,
      size.height,
      st.insets.top,
      st.insets.bottom,
    );
    final m = st.shown(l.pitch)..pitch = l.pitch;
    final now = m.now;
    final glow = m.glow();
    final lift = _M.lift * glow;
    final clear = m.clear();
    final tint = m.glowId >= 0 && m.glowId < w.cards.length
        ? w.cards[m.glowId].color
        : 0xffffff;
    final white = rgb(0xffffff);

    _fill
      ..shader = null
      ..color = rgb(_background);
    c.drawRect(Offset.zero & size, _fill);

    // The focused card's colour behind it.
    final ew = l.cardW * 1.6, eh = l.cardH * 1.24;
    final ex = l.width / 2 - l.cardW * .8,
        ey = l.cardTop + l.cardH * .42 - l.cardH * .62;
    for (var i = 0; i < w.cards.length; i++) {
      final a = m.tints[i].value(now);
      if (a <= .001) continue;
      final color = w.cards[i].color;
      _fill
        ..color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0))
        ..shader = _tints[(color, ew, eh)] ??= RadialGradient(
          colors: [rgb(color, .42), rgb(color, 0)],
        ).createShader(Rect.fromLTWH(0, 0, ew, eh));
      c
        ..save()
        ..translate(ex, ey)
        ..drawOval(Rect.fromLTWH(0, 0, ew, eh), _fill)
        ..restore();
      _fill.shader = null;
    }

    // Header.
    final title = textPainter(
      w.title,
      typeStyle(20, white, weight: FontWeight.w500),
      maxLines: 1,
    );
    final hy = l.top + _M.header / 2;
    title.paint(c, Offset(16, hy - title.height / 2));
    final count = textPainter(
      '${w.cards.length - m.stashed.length}',
      typeStyle(12, rgb(0xdadada), weight: FontWeight.w600, tabular: true),
    );
    final cw = math.max(30.0, count.width + 16);
    final cx = 16 + title.width + 8;
    _fill.color = rgb(_countFill);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx, hy - 11, cw, 22),
        const Radius.circular(11),
      ),
      _fill,
    );
    count.paint(c, Offset(cx + (cw - count.width) / 2, hy - count.height / 2));
    _face.icon(
      c,
      SwipeDownDeckIcons.menu,
      l.menu.center - const Offset(9, 9),
      18,
      rgb(0xffffff, .8),
      1.7,
    );

    // Chips.
    final frames = SwipeDownDeckState.chipFrames(w.chips, st.chipScroll);
    final ct = l.chipsTop;
    c
      ..save()
      ..clipRect(Rect.fromLTWH(0, ct - 2, l.width, _M.chipHeight + 4));
    _fill.color = rgb(_chipFill);
    c.drawCircle(Offset(frames[0].$1 + 16, ct + 16), 16, _fill);
    _face.icon(
      c,
      SwipeDownDeckIcons.search,
      Offset(frames[0].$1 + 8.5, ct + 8.5),
      15,
      rgb(_chipInk),
      1.7 * 15 / 16,
    );
    for (var i = 0; i < w.chips.length; i++) {
      final on = m.chipOn[i].value(now).clamp(0.0, 1.0);
      final (x, cwid) = frames[i + 1];
      _fill.color = Color.lerp(rgb(_chipFill), rgb(_chipOnFill), on)!;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, ct, cwid, 32),
          const Radius.circular(16),
        ),
        _fill,
      );
      final label = textPainter(
        w.chips[i],
        typeStyle(13, rgb(_chipInk), weight: FontWeight.w600),
      );
      _layer
        ..color = const Color(0xFF000000)
        ..colorFilter = ColorFilter.mode(
          Color.lerp(rgb(_chipInk), rgb(_chipOnInk), on)!,
          BlendMode.srcIn,
        );
      c.saveLayer(Rect.fromLTWH(x, ct, cwid, 32), _layer);
      _layer.colorFilter = null;
      label.paint(c, Offset(x + 14, ct + (32 - label.height) / 2));
      c.restore();
    }
    c.restore();

    // The tray's glow.
    if (glow > .001) {
      _fill
        ..color = Color.fromRGBO(0, 0, 0, glow.clamp(0.0, 1.0))
        ..shader = _glows[(tint, l.trayTop)] ??=
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [rgb(tint, 0), rgb(tint, .5)],
            ).createShader(
              Rect.fromLTWH(
                0,
                l.trayTop - _M.glowHeight,
                l.width,
                _M.glowHeight,
              ),
            );
      c.drawRect(
        Rect.fromLTWH(0, l.trayTop - _M.glowHeight, l.width, _M.glowHeight),
        _fill,
      );
      _fill.shader = null;
    }

    // The tray.
    final ty = l.trayTop - lift;
    _fill.color = rgb(_trayFill);
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndCorners(
        Rect.fromLTWH(0, ty, l.width, _M.trayHeight + 200),
        topLeft: const Radius.circular(28),
        topRight: const Radius.circular(28),
      ),
      _fill,
    );
    if (glow > .001) {
      _fill.color = rgb(tint, glow);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(28, ty, l.width - 56, 1.5),
          const Radius.circular(.75),
        ),
        _fill,
      );
    }
    final pocket = m.pocket.value(now).clamp(0.0, 1.0);
    if (pocket > .001) {
      final r = Rect.fromLTWH(12, ty + 12, l.width - 24, _M.trayHeight - 24);
      _alpha(c, r.inflate(2), pocket);
      final shape = RSuperellipse.fromRectAndRadius(
        r,
        const Radius.circular(22),
      );
      _fill.color = rgb(_pocketFill);
      c.drawRSuperellipse(shape, _fill);
      _fill
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xffffff, .08);
      c.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          r.deflate(.5),
          const Radius.circular(21.5),
        ),
        _fill,
      );
      _fill.style = PaintingStyle.fill;
      final hint = textPainter(
        w.hint,
        typeStyle(12, rgb(_hintInk)),
        maxLines: 1,
      );
      final top = r.top + (r.height - (30 + 8 + hint.height)) / 2;
      _fill.color = rgb(0x333333);
      c.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          Rect.fromLTWH(r.center.dx - 15, top, 30, 30),
          const Radius.circular(9),
        ),
        _fill,
      );
      _face.icon(
        c,
        SwipeDownDeckIcons.tray,
        Offset(r.center.dx - 8, top + 7),
        16,
        rgb(_hintInk),
        1.5,
      );
      hint.paint(c, Offset(r.center.dx - hint.width / 2, top + 38));
      c.restore();
    }

    // The cards, by depth: the carousel, the deck in the order it was filled, the focused card on top.
    _order.clear();
    _keys.clear();
    for (var i = 0; i < w.cards.length; i++) {
      final order = m.stashed.indexOf(i);
      final z = order >= 0 ? 20.0 + order : (m.focus == i ? 40.0 : 10.0);
      var k = _order.length;
      while (k > 0 && _keys[k - 1] > z) {
        k--;
      }
      _order.insert(k, i);
      _keys.insert(k, z);
    }
    for (final i in _order) {
      m.pose(i, _pose, l.width, l.cardH, l.cardTop, l.trayTop);
      if (_pose.o <= .001) continue;
      final centre = Offset(
        (l.width - l.cardW) / 2 + _pose.x + l.cardW / 2,
        l.cardTop + _pose.y + l.cardH / 2,
      );
      if (centre.dx + l.cardW < 0 || centre.dx - l.cardW > l.width) continue;
      c
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate(_pose.r * math.pi / 180)
        ..scale(_pose.s)
        ..translate(-l.cardW / 2, -l.cardH / 2);
      _alpha(c, Rect.fromLTWH(-40, -20, l.cardW + 80, l.cardH + 80), _pose.o);
      _face
        ..shadow(c, l.cardW, l.cardH)
        ..face(
          c,
          w.cards[i],
          l.cardW,
          l.cardH,
          pressed: st.addPressed && i == m.focus,
        );
      c
        ..restore()
        ..restore();
    }

    // The pill gives way to a card falling into the deck and comes back with the new count.
    final pillA =
        m.pill.value(now) *
        (1 - (clear / _M.clearFor).clamp(0.0, 1.0)) *
        (1 - m.pulse());
    if (pillA > .001) {
      final label = textPainter(
        '${w.deckLabel} · ${m.landed}',
        typeStyle(12, white, weight: FontWeight.w600, tabular: true),
      );
      final pw = 12 + 12 + 6 + label.width + 12;
      final py = l.trayTop + _M.deckTop + _M.pillY - lift;
      final r = Rect.fromLTWH((l.width - pw) / 2, py, pw, 28);
      _alpha(c, r.inflate(2), pillA.clamp(0.0, 1.0));
      _fill.color = rgb(0, .32);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(14)), _fill);
      _face.icon(
        c,
        SwipeDownDeckIcons.up,
        Offset(r.left + 12, py + 8),
        12,
        white,
        1.6,
      );
      label.paint(c, Offset(r.left + 30, py + (28 - label.height) / 2));
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_SwipeDownDeckPainter oldDelegate) => false;
}
