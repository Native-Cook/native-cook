import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';
import 'pages.dart';

typedef _M = MorphingTitleMenuMotion;
typedef _T = MorphingTitleMenuMorph;
typedef _K = MorphingTitleMenuMetrics;

/// Morphing Title Menu — a podcast list whose page title is a menu. Tapping the big condensed title
/// springs a small popover out of it; picking the other list morphs the title letter by letter:
/// each old letter sinks, shrinks and blurs away while the new word's letter drops in from above,
/// sharpening as it lands, one slot after another from the left. The title's width follows, the
/// chevron with it, and the list underneath cross-fades. Autoplay opens and switches lists every
/// 3 s (loop 6 s); a touch takes over and 2 s after it the screen goes back to the first list and
/// the loop starts over. Reduced motion: no autoplay, and the morph and popover only fade.
class MorphingTitleMenu extends StatefulWidget {
  const MorphingTitleMenu({
    super.key,
    this.pages = MorphingTitleMenuPage.samples,
    this.autoPlay = true,
    this.searchLabel = 'Search',
    this.onSelect,
    this.previewTime,
  });

  final List<MorphingTitleMenuPage> pages;

  /// Opens the popover and switches lists by itself, every [MorphingTitleMenuMotion.loop] seconds.
  final bool autoPlay;
  final String searchLabel;

  /// Called with the page's index when a list is picked.
  final ValueChanged<int>? onSelect;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<MorphingTitleMenu> createState() => MorphingTitleMenuState();
}

class MorphingTitleMenuState extends State<MorphingTitleMenu>
    with SingleTickerProviderStateMixin, EngineClock {
  final repaint = ValueNotifier(0);
  late final model = MorphingTitleMenuModel(
    widget.pages.length,
    (a, b) =>
        math.max(widget.pages[a].title.length, widget.pages[b].title.length),
  );
  late final _painter = _Painter(this, repaint);

  /// Loop time, and the live clock (the loop's timeline carried on under a finger).
  double clock = 0, _live = 0;
  bool live = false;
  double _lastTouch = 0;
  double? _restartAt;
  EdgeInsets insets = EdgeInsets.zero;
  int _shownSelected = 0;
  bool _shownOpen = false;

  bool get _plays =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  /// The model's time this frame.
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    return live ? _live : (_plays ? clock : 0);
  }

  @override
  void initState() {
    super.initState();
    _sync();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.dropPictures();
    repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.dropPictures();
    repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MorphingTitleMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reduced = reduced;
    repaint.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (_plays && !live) return true;
    if (!live) return false;
    return model.hasTimers ||
        _live < model.busyUntil ||
        _restartAt != null ||
        (widget.autoPlay && !reducedMotion);
  }

  /// Brings the model to this frame's time (a replay of the loop, or the live model's timers).
  void _sync() {
    model.reduced = reducedMotion;
    if (widget.previewTime != null || !live) {
      if (_plays || widget.previewTime != null) {
        model.playLoop(time);
      } else if (!live) {
        model.advance(time);
      }
    } else {
      model.advance(_live);
    }
    _shownSelected = model.selected;
    _shownOpen = model.menuOpen;
  }

  /// Rebuilds the semantics overlay when the selection or the popover changed.
  void _updateSemantics() {
    if (_shownSelected != model.selected || _shownOpen != model.menuOpen) {
      _shownSelected = model.selected;
      _shownOpen = model.menuOpen;
      if (mounted) setState(() {});
    }
  }

  @override
  void onTick(double now, double dt) {
    if (live) {
      _live += dt;
      model.advance(_live);
      if (widget.autoPlay && !reducedMotion) {
        if (_restartAt == null && _live - _lastTouch >= _M.userHold) {
          _restartAt = model.scheduleReturn(_lastTouch + _M.userHold);
          model.advance(_live);
        }
        final restart = _restartAt;
        if (restart != null && _live >= restart) {
          live = false;
          _restartAt = null;
          clock = 0;
          model.playLoop(0);
        }
      }
    } else if (_plays) {
      clock = (clock + dt) % _M.loop;
      if (_M.loop - clock < 1e-9) clock = 0;
      model.playLoop(clock);
    }
    final pending = _pendingSelect;
    if (pending != null && model.selected == pending) {
      _pendingSelect = null;
      final cb = widget.onSelect;
      if (cb != null) scheduleMicrotask(() => cb(pending));
    }
    _updateSemantics();
    repaint.value++;
  }

  // MARK: touch

  /// A touch takes over from the loop at the frame on screen; the loop starts again 2 s later.
  void _touched() {
    if (!live) {
      _live = time;
      live = true;
    }
    _lastTouch = _live;
    _restartAt = null;
    model.cancelReturn();
  }

  void tapTitle() {
    if (widget.previewTime != null) return;
    _touched();
    if (model.menuOpen) {
      model.closeMenu(_live);
    } else {
      HapticFeedback.lightImpact();
      model.openMenu(_live);
    }
    _changed();
  }

  void pickRow(int i) {
    if (widget.previewTime != null || !model.menuOpen) return;
    _touched();
    HapticFeedback.lightImpact();
    model.pick(i, _live);
    // The callback fires when the pick commits; Swift calls onSelect from commit.
    _pendingSelect = i;
    _changed();
  }

  int? _pendingSelect;

  void dismiss() {
    if (widget.previewTime != null) return;
    _touched();
    model.closeMenu(_live);
    _changed();
  }

  void _changed() {
    wake();
    _updateSemantics();
    repaint.value++;
  }

  void _down(PointerDownEvent e) {
    final p = e.localPosition;
    final l = _painter.layout;
    if (l == null) return;
    if (model.menuOpen) {
      for (var i = 0; i < widget.pages.length; i++) {
        if (l.rowRect(i).contains(p)) {
          pickRow(i);
          return;
        }
      }
      if (l.titleRect(_painter.titleWidth(this)).contains(p)) {
        tapTitle();
        return;
      }
      dismiss();
      return;
    }
    if (l.titleRect(_painter.titleWidth(this)).contains(p)) tapTitle();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    if (!live) _sync();
    final pages = widget.pages;
    return ColoredBox(
      color: rgb(0xF8F6F8),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        child: CustomPaint(
          painter: _painter,
          size: Size.infinite,
          child: LayoutBuilder(
            builder: (context, box) {
              final l = _painter.layoutFor(box.biggest, insets);
              final title = l.titleRect(_painter.titleWidth(this));
              return Stack(
                children: [
                  Positioned.fromRect(
                    rect: title,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: pages[model.selected].title,
                      hint: 'Shows the lists',
                      onTap: tapTitle,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  if (model.menuOpen)
                    for (var i = 0; i < pages.length; i++)
                      Positioned.fromRect(
                        rect: l.rowRect(i),
                        child: Semantics(
                          container: true,
                          button: true,
                          selected: model.selected == i,
                          label: pages[i].label,
                          onTap: () => pickRow(i),
                          child: const SizedBox.expand(),
                        ),
                      ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Fixed positions of the screen.
class _Layout {
  _Layout(this.size, this.insets);
  final Size size;
  final EdgeInsets insets;

  double get headerY => insets.top + _K.headerTop;
  double get listTop => headerY + _K.titleBox + _K.subtitleTop;
  double get popTop => headerY + _K.titleBox + _K.menuGap;

  Rect titleRect(double width) => Rect.fromLTWH(
    _K.side,
    headerY,
    width + _K.chevronGap + _K.chevronSize,
    _K.titleBox,
  );
  Rect rowRect(int i) => Rect.fromLTWH(
    _K.menuX + _K.menuInset,
    popTop + _K.menuInset + i * _K.menuRow,
    _K.menuWidth - 2 * _K.menuInset,
    _K.menuRow,
  );
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final MorphingTitleMenuState s;
  _Layout? layout;
  final _pages = <ui.Picture?>[];
  double _pagesWidth = -1;
  ui.Picture? _chrome;
  Object? _chromeKey;
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _pose = Float64List(4);
  final _words = <String, _Word>{};

  static final _ink = rgb(0x0E0E10);
  static final _ink2 = rgb(0x2C2C2E);
  static final _mute = rgb(0x9C9AA0);
  static final _faint = rgb(0xB6B4B9);
  static final _chip = rgb(0xECEAED);
  static final _grey = rgb(0x6E6D72);

  static TextStyle titleStyle(Color color) =>
      TextStyle(fontFamily: _anton, fontSize: _K.titleSize, color: color);

  // iOS tracks its system font by size; Flutter does not.
  static TextStyle _sys(double size, Color color, FontWeight weight) {
    final track = switch (size) {
      13 => -.08,
      15 => -.23,
      16 => -.31,
      17 => -.43,
      18 => -.44,
      _ => 0.0,
    };
    return typeStyle(
      size,
      color,
      weight: weight,
      kerning: track,
      lineHeight: (size * 1.193).roundToDouble(),
    );
  }

  _Layout layoutFor(Size size, EdgeInsets insets) {
    final l = layout;
    if (l != null && l.size == size && l.insets == insets) return l;
    dropPictures();
    return layout = _Layout(size, insets);
  }

  void dropPictures() {
    for (final p in _pages) {
      p?.dispose();
    }
    _pages.clear();
    _pagesWidth = -1;
    _chrome?.dispose();
    _chrome = null;
    _words.clear();
  }

  _Word word(String text) => _words[text] ??= _Word(text);

  /// The title's width this frame (it follows the morph).
  double titleWidth(MorphingTitleMenuState s) {
    final m = s.model;
    final pages = s.widget.pages;
    if (m.morphFrom < 0) return word(pages[m.selected].title).width;
    final a = word(pages[m.morphFrom].title), b = word(pages[m.morphTo].title);
    final e = s.time - m.morphStart;
    final double t;
    if (m.reduced) {
      t = _T.clamp(e / _T.fade);
    } else {
      final total = _T.duration(math.max(a.length, b.length));
      t = _T.easeInOutCubic(_T.clamp((e - .08) / (total - .08)));
    }
    return a.width + (b.width - a.width) * t;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = layoutFor(size, s.insets);
    final m = s.model;
    final t = s.time;
    _lists(canvas, l, m, t);
    _header(canvas, l, m, t);
    _popover(canvas, l, m, t);
    _player(canvas, l);
  }

  // MARK: lists

  void _lists(Canvas canvas, _Layout l, MorphingTitleMenuModel m, double t) {
    final width = l.size.width - 2 * _K.side;
    if (_pagesWidth != width) {
      for (final p in _pages) {
        p?.dispose();
      }
      _pages
        ..clear()
        ..addAll(List.filled(s.widget.pages.length, null));
      _pagesWidth = width;
    }
    for (var i = 0; i < s.widget.pages.length; i++) {
      final on = m.pageOn[i].value(t).clamp(0.0, 1.0);
      if (on <= .001) continue;
      final pic = _pages[i] ??= _recordPage(s.widget.pages[i], width);
      final off = m.reduced ? 0.0 : 1 - on;
      final bounds = Rect.fromLTWH(
        0,
        l.listTop - 20,
        l.size.width,
        l.size.height - l.listTop,
      );
      canvas
        ..save()
        ..translate(0, 8 * off);
      paintGroup(canvas, bounds, on, blur: 6 * off, () {
        canvas
          ..save()
          ..translate(_K.side, l.listTop)
          ..drawPicture(pic)
          ..restore();
      });
      canvas.restore();
    }
  }

  ui.Picture _recordPage(MorphingTitleMenuPage page, double width) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final sub = textPainter(page.subtitle, _sys(17, _mute, FontWeight.w500));
    sub.paint(c, Offset.zero);
    var y = sub.height + _K.listTop;
    for (final e in page.episodes) {
      y = _episode(c, e, y, width) + _K.episodeGap;
    }
    return rec.endRecording();
  }

  /// One episode row from [top]; returns its bottom.
  double _episode(
    Canvas c,
    MorphingTitleMenuEpisode e,
    double top,
    double width,
  ) {
    final show = textPainter(e.show, _sys(13, _ink2, FontWeight.w600));
    final when = textPainter(e.when, _sys(13, _faint, FontWeight.w500));
    final rowH = math.max(20.0, show.height);
    final cy = top + rowH / 2;
    var x = 0.0;
    _art(c, Rect.fromLTWH(x, cy - 10, 20, 20), e.art, e.mark, 5);
    x += 27;
    show.paint(c, Offset(x, cy - show.height / 2));
    x += show.width + 7;
    when.paint(c, Offset(x, cy - when.height / 2));
    x += when.width + 7;
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(x, cy - 7.5, 15, 15),
        const Radius.circular(4),
      ),
      _fill..color = rgb(0xDDDBDF),
    );
    _icon(
      c,
      _Icon.check,
      Rect.fromLTWH(x + 2, cy - 5.5, 11, 11),
      const Color(0xFFFFFFFF),
    );
    var y = top + rowH + 9;
    final title = textPainter(
      e.title,
      _sys(18, _ink, FontWeight.w600),
      width: width,
      maxLines: 3,
    );
    title.paint(c, Offset(0, y));
    y += title.height;
    final progress = e.progress;
    if (progress != null) {
      y += 13;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, y, width, 3),
          const Radius.circular(1.5),
        ),
        _fill..color = rgb(0xE6E4E7),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, y, width * progress, 3),
          const Radius.circular(1.5),
        ),
        _fill..color = rgb(0x5E5D62),
      );
      y += 3;
    }
    y += 13;
    // The play chip, the archive button and the more button.
    final verb = textPainter(
      e.playing ? 'Pause' : 'Play',
      _sys(15, _ink, FontWeight.w600),
    );
    final length = textPainter(e.length, _sys(15, _mute, FontWeight.w500));
    final chipW = 14 + 15 + 7 + verb.width + 7 + length.width + 14;
    final mid = y + 18;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, y, chipW, 36),
        const Radius.circular(18),
      ),
      _fill..color = _chip,
    );
    _icon(
      c,
      e.playing ? _Icon.pause : _Icon.play,
      Rect.fromLTWH(14, mid - 7.5, 15, 15),
      _ink,
    );
    verb.paint(c, Offset(36, mid - verb.height / 2));
    length.paint(c, Offset(36 + verb.width + 7, mid - length.height / 2));
    x = chipW + 10;
    c.drawCircle(Offset(x + 18, mid), 18, _fill..color = _chip);
    _icon(c, _Icon.archive, Rect.fromLTWH(x + 9, mid - 9, 18, 18), _grey);
    x += 36 + 10;
    _icon(c, _Icon.dots, Rect.fromLTWH(x + 5, mid - 10, 20, 20), _faint);
    return y + 36;
  }

  /// A show's cover: a two-colour square with its initial.
  void _art(Canvas c, Rect r, List<int> colors, String mark, double radius) {
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(r, Radius.circular(radius)),
      Paint()
        ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, [
          rgb(colors[0]),
          rgb(colors[1]),
        ]),
    );
    final m = textPainter(
      mark,
      typeStyle(r.width * .46, rgb(0xFFFFFF, .92), weight: FontWeight.w800),
    );
    m.paint(c, r.center - Offset(m.width / 2, m.height / 2));
  }

  // MARK: header

  void _header(Canvas canvas, _Layout l, MorphingTitleMenuModel m, double t) {
    final pages = s.widget.pages;
    final width = titleWidth(s);
    final origin = Offset(_K.side, l.headerY + _K.baseline);
    const size = _K.titleSize;
    if (m.morphFrom < 0) {
      final w = word(pages[m.selected].title);
      _pose
        ..[0] = 0
        ..[1] = 1
        ..[2] = 0
        ..[3] = 1;
      for (var i = 0; i < w.length; i++) {
        _letter(canvas, w, i, origin);
      }
    } else {
      final a = word(pages[m.morphFrom].title),
          b = word(pages[m.morphTo].title);
      final e = t - m.morphStart;
      if (m.reduced) {
        final p = _T.clamp(e / _T.fade);
        for (final (w, o) in [(a, 1 - p), (b, p)]) {
          _pose
            ..[0] = 0
            ..[1] = 1
            ..[2] = 0
            ..[3] = o;
          for (var i = 0; i < w.length; i++) {
            _letter(canvas, w, i, origin);
          }
        }
      } else {
        for (var i = 0; i < math.max(a.length, b.length); i++) {
          final start = i * _T.stagger;
          if (i < a.length) {
            final p = _T.clamp((e - start) / _T.outDuration);
            if (p < 1) {
              _T.outPose(p, size, _pose);
              _letter(canvas, a, i, origin);
            }
          }
          if (i < b.length) {
            final q = _T.clamp((e - start - _T.inDelay) / _T.inDuration);
            if (q > 0) {
              _T.inPose(q, size, _pose);
              _letter(canvas, b, i, origin);
            }
          }
        }
      }
    }
    // The chevron follows the title's width.
    final cap = _K.capHeight;
    _icon(
      canvas,
      _Icon.chevrons,
      Rect.fromLTWH(
        _K.side + width + _K.chevronGap,
        l.headerY + _K.baseline - cap / 2 - _K.chevronSize / 2,
        _K.chevronSize,
        _K.chevronSize,
      ),
      rgb(0xA6A4A9),
    );
    _search(canvas, l);
  }

  /// One letter, moved, scaled about its centre (half its advance, half the cap height) and blurred.
  void _letter(Canvas canvas, _Word w, int i, Offset origin) {
    final dy = _pose[0], scale = _pose[1], blur = _pose[2], opacity = _pose[3];
    if (opacity <= .001) return;
    final half = w.advances[i] / 2;
    final cap = _K.capHeight;
    final cx = origin.dx + w.xs[i] + half;
    final cy = origin.dy - cap / 2 + dy;
    final painter = textPainter(w.text[i], titleStyle(_ink));
    final bounds = Rect.fromCenter(
      center: Offset(cx, cy),
      width: w.advances[i] * 1.6 + 20,
      height: _K.titleSize * 1.8,
    );
    paintGroup(canvas, bounds, opacity, blur: blur > .05 ? blur : 0, () {
      canvas
        ..save()
        ..translate(cx, cy)
        ..scale(scale)
        ..translate(-half, cap / 2);
      paintBaseline(canvas, painter, 0, 0);
      canvas.restore();
    });
  }

  void _search(Canvas canvas, _Layout l) {
    final label = textPainter(
      s.widget.searchLabel,
      _sys(17, _grey, FontWeight.w500),
    );
    final w = 18 + label.width + 8 + 19 + 18;
    final top = l.headerY + _K.baseline - _K.capHeight / 2 - 23;
    final r = Rect.fromLTWH(l.size.width - _K.side - w, top, w, 46);
    final cap = RRect.fromRectAndRadius(r, const Radius.circular(23));
    canvas.drawRRect(
      cap.shift(const Offset(0, 5)),
      _fill
        ..color = rgb(0x000000, .07)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      cap.shift(const Offset(0, .5)),
      _fill
        ..color = rgb(0x000000, .05)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    _fill.maskFilter = null;
    canvas.drawRRect(cap, _fill..color = rgb(0xFAF9FA));
    canvas.drawRRect(
      cap.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFFFFFFF),
    );
    label.paint(canvas, Offset(r.left + 18, r.center.dy - label.height / 2));
    _icon(
      canvas,
      _Icon.search,
      Rect.fromLTWH(r.left + 18 + label.width + 8, r.center.dy - 9.5, 19, 19),
      _grey,
    );
  }

  // MARK: popover

  void _popover(Canvas canvas, _Layout l, MorphingTitleMenuModel m, double t) {
    final p = m.menu.value(t);
    final reduced = m.reduced;
    final opacity = math.min(1.0, math.max(0.0, reduced ? p : p * 1.8));
    if (opacity <= .001) return;
    final scale = reduced ? 1.0 : .45 + .55 * p;
    final blur = reduced ? 0.0 : math.max(0.0, 1 - p) * 10;
    const h = 2 * _K.menuInset + 2 * _K.menuRow;
    final box = Rect.fromLTWH(_K.menuX, l.popTop, _K.menuWidth, h);
    final anchor = Offset(box.left + .12 * box.width, box.top);
    paintGroup(canvas, box.inflate(60), opacity, blur: blur, () {
      paintAbout(canvas, anchor, scale: scale, () {
        final card = RSuperellipse.fromRectAndRadius(
          box,
          const Radius.circular(_K.menuRadius),
        );
        canvas.drawRSuperellipse(
          card.shift(const Offset(0, 16)),
          _fill
            ..color = rgb(0x000000, .13)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 17),
        );
        canvas.drawRSuperellipse(
          card.shift(const Offset(0, 1)),
          _fill
            ..color = rgb(0x000000, .06)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
        );
        _fill.maskFilter = null;
        canvas.drawRSuperellipse(card, _fill..color = const Color(0xFFFFFFFF));
        // The highlight and its check travel together from row to row.
        final row = Rect.fromLTWH(
          box.left + _K.menuInset,
          box.top + _K.menuInset + m.highlight.value(t) * _K.menuRow,
          _K.menuWidth - 2 * _K.menuInset,
          _K.menuRow,
        );
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            row,
            const Radius.circular(_K.menuRadius - _K.menuInset),
          ),
          _fill..color = rgb(0xF0EEF1),
        );
        final c = Offset(row.right - 11 - 10.5, row.center.dy);
        canvas.drawCircle(c, 10.5, _fill..color = _ink);
        _icon(
          canvas,
          _Icon.check,
          Rect.fromCenter(center: c, width: 14, height: 14),
          const Color(0xFFFFFFFF),
        );
        for (var i = 0; i < s.widget.pages.length; i++) {
          final label = textPainter(
            s.widget.pages[i].label,
            _sys(16, _ink2, FontWeight.w500),
          );
          final r = l.rowRect(i);
          label.paint(
            canvas,
            Offset(r.left + 14, r.center.dy - label.height / 2),
          );
        }
      });
    });
  }

  // MARK: mini player

  void _player(Canvas canvas, _Layout l) {
    final key = (l.size, l.insets);
    if (_chrome == null || _chromeKey != key) {
      _chrome?.dispose();
      _chrome = _recordPlayer(l);
      _chromeKey = key;
    }
    canvas.drawPicture(_chrome!);
  }

  ui.Picture _recordPlayer(_Layout l) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final e = s.widget.pages[0].episodes[0];
    final r = Rect.fromLTWH(
      16,
      l.size.height - l.insets.bottom - 8 - 64,
      l.size.width - 32,
      64,
    );
    final cap = RRect.fromRectAndRadius(r, const Radius.circular(32));
    final shadow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);
    c.drawRRect(
      cap.shift(const Offset(0, 10)),
      shadow..color = rgb(0x000000, .10),
    );
    c.drawRRect(
      cap.shift(const Offset(0, .5)),
      Paint()
        ..color = rgb(0x000000, .05)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    c.drawRRect(cap, Paint()..color = const Color(0xFFFFFFFF));
    _art(
      c,
      Rect.fromLTWH(r.left + 10, r.center.dy - 22, 44, 44),
      e.art,
      e.mark,
      12,
    );
    final textX = r.left + 10 + 44 + 12;
    final pauseC = Offset(r.right - 11 - 21, r.center.dy);
    final textW = pauseC.dx - 21 - 8 - textX;
    final title = textPainter(
      e.title,
      _sys(15, _ink, FontWeight.w600),
      maxLines: 1,
    );
    final sub = textPainter(
      '${e.show} · ${e.length} left',
      _sys(13, _mute, FontWeight.w500),
      maxLines: 1,
    );
    final h = title.height + 2 + sub.height;
    var y = r.center.dy - h / 2;
    c
      ..save()
      ..clipRect(Rect.fromLTWH(textX, r.top, textW, r.height));
    title.paint(c, Offset(textX, y));
    y += title.height + 2;
    sub.paint(c, Offset(textX, y));
    c.restore();
    c.drawCircle(pauseC, 21, Paint()..color = _ink);
    _icon(
      c,
      _Icon.pause,
      Rect.fromCenter(center: pauseC, width: 16, height: 16),
      const Color(0xFFFFFFFF),
    );
    return rec.endRecording();
  }

  // MARK: icons

  /// The screen's icons, drawn in a 24-unit box as in every stack.
  void _icon(Canvas c, _Icon kind, Rect box, Color color) {
    final k = math.min(box.width, box.height) / 24;
    c
      ..save()
      ..translate(
        box.left + (box.width - 24 * k) / 2,
        box.top + (box.height - 24 * k) / 2,
      )
      ..scale(k);
    final fill = Paint()..color = color;
    void stroke(Path p, double w) => c.drawPath(
      p,
      _stroke
        ..color = color
        ..strokeWidth = w,
    );
    switch (kind) {
      case _Icon.chevrons:
        stroke(
          Path()
            ..moveTo(6.5, 9)
            ..lineTo(12, 3.5)
            ..lineTo(17.5, 9)
            ..moveTo(6.5, 15)
            ..lineTo(12, 20.5)
            ..lineTo(17.5, 15),
          2.4,
        );
      case _Icon.search:
        stroke(
          Path()
            ..addOval(const Rect.fromLTWH(4.25, 4.25, 12.5, 12.5))
            ..moveTo(15.3, 15.3)
            ..lineTo(20, 20),
          2.3,
        );
      case _Icon.check:
        stroke(
          Path()
            ..moveTo(6.5, 12.5)
            ..lineTo(10.2, 16)
            ..lineTo(17.5, 8.5),
          2.8,
        );
      case _Icon.pause:
        c
          ..drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(6, 4.5, 4, 15),
              const Radius.circular(1.3),
            ),
            fill,
          )
          ..drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(14, 4.5, 4, 15),
              const Radius.circular(1.3),
            ),
            fill,
          );
      case _Icon.play:
        final p = Path()
          ..moveTo(7, 4.8)
          ..lineTo(19.2, 12)
          ..lineTo(7, 19.2)
          ..close();
        c.drawPath(p, fill);
        stroke(p, 1.5);
      case _Icon.archive:
        stroke(
          Path()
            ..addRRect(
              RRect.fromRectAndRadius(
                const Rect.fromLTWH(3.5, 4.5, 17, 4.5),
                const Radius.circular(1.4),
              ),
            )
            ..moveTo(5, 9)
            ..lineTo(5, 18)
            ..quadraticBezierTo(5, 19.5, 6.5, 19.5)
            ..lineTo(17.5, 19.5)
            ..quadraticBezierTo(19, 19.5, 19, 18)
            ..lineTo(19, 9)
            ..moveTo(10, 12.8)
            ..lineTo(14, 12.8),
          1.8,
        );
      case _Icon.dots:
        for (final x in const [5.0, 12.0, 19.0]) {
          c.drawCircle(Offset(x, 12), 1.7, fill);
        }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}

enum _Icon { chevrons, search, check, pause, play, archive, dots }

/// Anton, bundled with the block (OFL, `assets/Anton-OFL.txt`).
const _anton = 'MorphingTitleMenuAntonRegular';

/// A title word's letters: each one's pen x and advance in the kerned word (CoreText's run
/// positions), and the word's width.
class _Word {
  _Word(this.text) {
    final p = TextPainter(
      text: TextSpan(
        text: text,
        style: _Painter.titleStyle(const Color(0xFF000000)),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    width = p.width;
    for (var i = 0; i < text.length; i++) {
      xs.add(p.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx);
    }
    for (var i = 0; i < text.length; i++) {
      advances.add((i + 1 < text.length ? xs[i + 1] : width) - xs[i]);
    }
    p.dispose();
  }

  final String text;
  late final double width;
  final xs = <double>[], advances = <double>[];
  int get length => text.length;
}
