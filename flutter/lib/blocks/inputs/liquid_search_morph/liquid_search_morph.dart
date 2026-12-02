import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'model.dart';
import 'motion.dart';

typedef _M = LiquidSearchMorphMetrics;
typedef _C = LiquidSearchMorphCatalog;
typedef _Ink = LiquidSearchMorphInk;

/// The goo shader and the shop's photos, bundled (the Swift build fetches the same Unsplash crops
/// at run time).
abstract final class LiquidSearchMorphResources {
  static final photos = <String, ui.Image>{};
  static ui.FragmentProgram? goo;
  static bool ready = false;
  static Future<void>? _loading;

  static Future<void> load() {
    if (ready) return Future.value();
    return _loading ??= _load();
  }

  static Future<void> _load() async {
    goo = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/liquid_search_morph/goo.frag',
    );
    for (final piece in _C.pieces) {
      final data = await rootBundle.load(
        'lib/blocks/inputs/liquid_search_morph/assets/${piece.photo}.jpg',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      photos[piece.photo] = (await codec.getNextFrame()).image;
    }
    ready = true;
  }
}

/// A shop's home page with a small ink-black search pill. Tapping it pulls the pill up to the top
/// and across the screen like a drop of ink, over a page that blurs and sinks back; recent searches
/// pop in under it. Typing filters a grid of pieces live, the tiles flowing to their new places as
/// the matches change, and Cancel pours the bar back into the pill. Autoplay opens the search,
/// types "air" into the real field (unfocused, behind its own caret) and closes it every 8.6 s; a
/// touch on the pill, a chip, the field or Cancel takes over, and the loop starts again 4 s after
/// the search is closed. Port of the Swift build.
class LiquidSearchMorph extends StatefulWidget {
  const LiquidSearchMorph({
    super.key,
    this.autoPlay = true,
    this.script = 'air',
    this.onSearch,
    this.previewTime,
  });

  final bool autoPlay;

  /// The words autoplay types.
  final String script;
  final ValueChanged<String>? onSearch;

  /// Freezes the loop at this time (seconds, taken modulo [LiquidSearchMorphMetrics.loop]).
  final double? previewTime;

  @override
  State<LiquidSearchMorph> createState() => LiquidSearchMorphState();
}

enum _Hit { none, pill, cancel, clear, chip, row, tile }

class LiquidSearchMorphState extends State<LiquidSearchMorph>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  final field = TextEditingController();
  final focus = FocusNode();
  final results = ScrollController();
  late LiquidSearchMorphModel model = LiquidSearchMorphModel(
    autoPlay: widget.autoPlay,
    script: widget.script,
  );
  LiquidSearchMorphModel? _preview;
  double? _previewAt;
  bool _started = false, _applying = false;
  int _structure = 0;
  LsmLayout? layout;
  ui.Picture? _home;
  Object? _homeKey;

  // The finger on a control.
  int? _pointer;
  Offset _down = Offset.zero;
  _Hit _hit = _Hit.none;
  int _hitIndex = -1;
  bool _moved = false;

  /// The pressed chip, popular row or tile (piece index), -1 for none.
  int pressedChip = -1, pressedRow = -1, pressedTile = -1;

  bool get previewing => widget.previewTime != null;

  /// What the frame shows: the live model, or a fresh one advanced to the preview time.
  LiquidSearchMorphModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    final at = t % _M.loop;
    if (_preview == null || _previewAt != at) {
      final m =
          LiquidSearchMorphModel(
              autoPlay: widget.autoPlay && !reducedMotion,
              script: widget.script,
            )
            ..still = reducedMotion
            ..start()
            ..advance(at);
      _preview = m;
      _previewAt = at;
    }
    return _preview!;
  }

  @override
  void initState() {
    super.initState();
    field.addListener(_fieldChanged);
    focus.addListener(_focusChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (!LiquidSearchMorphResources.ready) {
      LiquidSearchMorphResources.load().then(
        (_) {
          if (!mounted) return;
          _dropHome();
          frame.value++;
        },
        onError: (Object e, StackTrace s) => FlutterError.reportError(
          FlutterErrorDetails(exception: e, stack: s),
        ),
      );
    }
  }

  @override
  void didChangeDependencies() {
    if (!_started) {
      _started = true;
      final reduced = MediaQuery.disableAnimationsOf(context);
      model
        ..still = reduced
        ..autoPlay = widget.autoPlay && !reduced
        ..start();
    }
    super.didChangeDependencies();
    _syncField();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.still = reduced;
    _preview = null;
    if (reduced) {
      model.stopAutoplay();
    } else if (widget.autoPlay) {
      model
        ..autoPlay = true
        ..start();
    }
    frame.value++;
  }

  @override
  void didUpdateWidget(LiquidSearchMorph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime) _preview = null;
    if (oldWidget.previewTime != null && widget.previewTime == null) {
      model =
          LiquidSearchMorphModel(
              autoPlay: widget.autoPlay && !reducedMotion,
              script: widget.script,
            )
            ..still = reducedMotion
            ..start();
    }
    _syncField();
    frame.value++;
    wake();
  }

  void _fontsChanged() {
    _dropHome();
    layout = null;
    if (mounted) setState(() {});
  }

  void _dropHome() {
    _home?.dispose();
    _home = null;
    _homeKey = null;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _home?.dispose();
    field.dispose();
    focus.dispose();
    results.dispose();
    frame.dispose();
    super.dispose();
  }

  @override
  bool get moving => !previewing && model.moving;

  @override
  void onTick(double now, double dt) {
    if (previewing) return;
    model.advance(dt > .25 ? 1 / 60 : dt);
    _afterModel();
  }

  /// Haptics, focus and callbacks the model asked for, the field and the widget tree kept in step.
  void _afterModel() {
    final m = model;
    if (m.haptics > 0) {
      m.haptics = 0;
      HapticFeedback.lightImpact();
    }
    if (m.wantUnfocus) {
      m.wantUnfocus = false;
      focus.unfocus();
    }
    if (m.wantFocus) {
      m.wantFocus = false;
      if (m.opened && !m.closing) focus.requestFocus();
    }
    if (m.searched.isNotEmpty) {
      final words = List.of(m.searched);
      m.searched.clear();
      for (final word in words) {
        widget.onSearch?.call(word);
      }
    }
    if (m.structure != _structure) {
      _structure = m.structure;
      if (mounted) setState(() {});
    }
    _syncField();
    frame.value++;
  }

  void _syncField() {
    final text = shown.query;
    if (field.text == text) return;
    _applying = true;
    field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _applying = false;
  }

  void _fieldChanged() {
    if (_applying || previewing) return;
    if (field.text == model.query) return;
    model.type(field.text);
    _afterModel();
    wake();
  }

  void _focusChanged() {
    if (previewing) return;
    model.focused = focus.hasFocus;
    if (focus.hasFocus) model.takeOver();
    _afterModel();
    wake();
  }

  // MARK: touch

  (_Hit, int) _hitTest(Offset p) {
    final l = layout;
    final m = model;
    if (l == null) return (_Hit.none, -1);
    if (!m.opened)
      return l.closed.contains(p) ? (_Hit.pill, 0) : (_Hit.none, -1);
    if (l.cancelRect(m.morph.value(m.clock), m.still).contains(p))
      return (_Hit.cancel, 0);
    if (m.query.isNotEmpty && l.clearRect.contains(p)) return (_Hit.clear, 0);
    final s = p - Offset(0, l.sheetTop);
    if (m.query.isEmpty && m.suggestAt >= 0) {
      for (var i = 0; i < l.chips.length; i++) {
        if (l.chips[i].contains(s)) return (_Hit.chip, i);
      }
      for (var i = 0; i < l.rows.length; i++) {
        if (l.rows[i].contains(s)) return (_Hit.row, i);
      }
    }
    if (m.query.isNotEmpty && s.dy >= 0) {
      final c = s + Offset(0, results.hasClients ? results.offset : 0);
      final top = l.gridTop(m.results.isEmpty);
      for (final tile in m.tiles.values) {
        if (tile.goneAt >= 0) continue;
        if (l.tileRect(tile.index, top).contains(c))
          return (_Hit.tile, tile.piece);
      }
    }
    return (_Hit.none, -1);
  }

  void _pointerDown(PointerDownEvent e) {
    if (previewing || _pointer != null) return;
    final (hit, index) = _hitTest(e.localPosition);
    if (hit == _Hit.none) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _hit = hit;
    _hitIndex = index;
    _moved = false;
    switch (hit) {
      case _Hit.pill:
        model.pressPill(true);
      case _Hit.chip:
        pressedChip = index;
      case _Hit.row:
        pressedRow = index;
      case _Hit.tile:
        pressedTile = index;
      default:
    }
    frame.value++;
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if ((e.localPosition - _down).distance >= 12 && !_moved) {
      _moved = true;
      pressedChip = pressedRow = pressedTile = -1;
      frame.value++;
    }
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final up = e is PointerUpEvent;
    final p = e.localPosition;
    final l = layout;
    final m = model;
    switch (_hit) {
      case _Hit.pill:
        m.pressPill(false);
        if (up && l != null && l.closed.contains(p)) {
          m.takeOver();
          m.openUp(byUser: true);
        }
      case _Hit.cancel:
        if (up && !_moved) {
          m.takeOver();
          m.close(byUser: true);
        }
      case _Hit.clear:
        if (up && !_moved) m.type('');
      case _Hit.chip:
        if (up && !_moved && pressedChip >= 0) m.type(_C.recent[_hitIndex]);
      case _Hit.row:
        if (up && !_moved && pressedRow >= 0)
          m.type(_C.popular[_hitIndex].split(' ').first);
      default:
    }
    pressedChip = pressedRow = pressedTile = -1;
    _hit = _Hit.none;
    _afterModel();
    wake();
  }

  void _semanticOpen() {
    model
      ..takeOver()
      ..openUp(byUser: true);
    _afterModel();
    wake();
  }

  void _semanticCancel() {
    model
      ..takeOver()
      ..close(byUser: true);
    _afterModel();
    wake();
  }

  void _semanticClear() {
    model.type('');
    _afterModel();
    wake();
  }

  /// The home page as one picture per layout, photos and fonts.
  ui.Picture homePicture(LsmLayout l) {
    final key = (l.size, l.top, l.bottom, LiquidSearchMorphResources.ready);
    if (_home == null || _homeKey != key) {
      _home?.dispose();
      final recorder = ui.PictureRecorder();
      paintHome(Canvas(recorder), l);
      _home = recorder.endRecording();
      _homeKey = key;
    }
    return _home!;
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final m = shown;
    return ColoredBox(
      color: _M.paper,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          var l = layout;
          if (l == null ||
              l.size != size ||
              l.top != insets.top ||
              l.bottom != insets.bottom) {
            l = layout = LsmLayout(size, insets.top, insets.bottom);
          }
          final fieldWidth = math.max(
            0.0,
            l.open.width - _M.iconInset - 20 - 10 - (m.query.isEmpty ? 0 : 25),
          );
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerUp,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  child: Semantics(
                    label: 'Atelier Nord shop',
                    hint: 'Tap the search pill to search 12 pieces',
                    child: CustomPaint(painter: _HomePainter(this, frame)),
                  ),
                ),
                if (m.opened) _sheet(l, m),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _OverlayPainter(this, frame)),
                  ),
                ),
                if (m.opened)
                  Positioned(
                    left: l.open.left + _M.iconInset + 20,
                    top: l.open.top,
                    width: fieldWidth,
                    height: l.open.height,
                    child: ValueListenableBuilder<int>(
                      valueListenable: frame,
                      builder: (context, _, child) {
                        final s = shown;
                        return Opacity(
                          opacity: clamp01(
                            (s.morph.value(s.clock) - .72) / .28,
                          ),
                          child: child,
                        );
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: previewing ? null : focus.requestFocus,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Semantics(
                            label: 'Search the shop',
                            textField: true,
                            child: EditableText(
                              controller: field,
                              focusNode: focus,
                              readOnly: previewing,
                              maxLines: 1,
                              style: LsmLayout.fieldStyle,
                              cursorColor: _M.cream,
                              backgroundCursorColor: _M.muted,
                              selectionColor: _M.cream.withValues(alpha: .3),
                              keyboardAppearance: Brightness.dark,
                              autocorrect: false,
                              enableSuggestions: false,
                              textCapitalization: TextCapitalization.none,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) => focus.unfocus(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!m.opened)
                  Positioned.fromRect(
                    rect: l.closed,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: 'Search ${_C.pieces.length} pieces',
                      onTap: previewing ? null : _semanticOpen,
                      child: const SizedBox.expand(),
                    ),
                  ),
                if (m.opened)
                  Positioned.fromRect(
                    rect: l.cancelRect(1, true),
                    child: Semantics(
                      container: true,
                      button: true,
                      label: 'Cancel',
                      onTap: previewing ? null : _semanticCancel,
                      child: const SizedBox.expand(),
                    ),
                  ),
                if (m.opened && m.query.isNotEmpty)
                  Positioned.fromRect(
                    rect: l.clearRect,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: 'Clear the search',
                      onTap: previewing ? null : _semanticClear,
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Under the bar: recent searches and the popular list, or the results.
  Widget _sheet(LsmLayout l, LiquidSearchMorphModel m) => Positioned(
    left: 0,
    top: l.sheetTop,
    width: l.size.width,
    height: math.max(0.0, l.size.height - l.sheetTop),
    child: ValueListenableBuilder<int>(
      valueListenable: frame,
      builder: (context, _, child) {
        final s = shown;
        final k = clamp01((s.morph.value(s.clock) - .5) / .5);
        return Transform.translate(
          offset: Offset(0, s.still ? 0 : (1 - k) * 18),
          child: Opacity(opacity: k, child: child),
        );
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _SuggestPainter(this, frame)),
          ),
          if (m.query.isNotEmpty)
            Positioned.fill(
              child: SingleChildScrollView(
                key: ValueKey(m.resultsGen),
                controller: results,
                physics: const BouncingScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: SizedBox(
                  width: l.size.width,
                  height: l.resultsHeight(m.results.length),
                  child: CustomPaint(painter: _ResultsPainter(this, frame)),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

// MARK: layout

/// Every rect of the screen for one size and safe area, in points (Swift's offsets and frames).
class LsmLayout {
  LsmLayout(this.size, this.top, this.bottom) {
    closed = Rect.fromLTWH(
      _M.side,
      top + _M.pillTop,
      _M.pillWidth,
      _M.pillHeight,
    );
    open = Rect.fromLTWH(
      16,
      top + 8,
      math.max(0, size.width - 32 - _M.cancelWidth),
      _M.barHeight,
    );
    tileWidth = math.max(0, (size.width - _M.side * 2 - _M.gridGap) / 2);
    sheetTop = open.bottom + 10;
    clearRect = Rect.fromCenter(
      center: Offset(
        open.left + _M.iconInset + 20 + math.max(0, open.width - 55) - 8.5,
        open.center.dy,
      ),
      width: 37,
      height: 37,
    );
    // The suggestions: RECENT, the chips flowing in rows, POPULAR and its rows.
    final label = textPainter('RECENT', labelStyle).height;
    var x = 0.0, y = 12 + label + 12;
    final width = size.width - _M.side * 2;
    for (final word in _C.recent) {
      final w = 14 + 13 + 6 + textPainter(word, chipStyle).width + 14;
      if (x > 0 && x + w > width) {
        x = 0;
        y += 36 + 8;
      }
      chips.add(Rect.fromLTWH(_M.side + x, y, w, 36));
      x += w + 8;
    }
    popularTop = y + 36 + 30;
    var rowTop = popularTop + label + 4;
    for (var i = 0; i < _C.popular.length; i++) {
      rows.add(Rect.fromLTWH(_M.side, rowTop, width, 52));
      rowTop += 52;
    }
    countHeight = textPainter('5 pieces', countStyle).height;
    tryHeight = textPainter(
      'Try a shape, a scent or a colour.',
      tryStyle,
    ).height;
  }

  final Size size;
  final double top, bottom;
  late final Rect closed, open, clearRect;
  late final double tileWidth, sheetTop, popularTop, countHeight, tryHeight;
  final chips = <Rect>[], rows = <Rect>[];

  double get canvasHeight => closed.bottom + 70;

  static final labelStyle = typeStyle(
    11,
    _M.muted,
    weight: FontWeight.w700,
    kerning: 1.6,
  );
  static final chipStyle = typeStyle(15, _M.ink, weight: FontWeight.w500);
  static final countStyle = typeStyle(13, _M.muted, weight: FontWeight.w600);
  static final tryStyle = typeStyle(17, _M.ink, weight: FontWeight.w500);
  static final fieldStyle = typeStyle(17, _M.cream, weight: FontWeight.w500);

  /// Cancel's rect at the morph [t] (it slides in 24 pt over the last 55 %).
  Rect cancelRect(double t, bool still) {
    final k = clamp01((t - .45) / .55);
    return Rect.fromLTWH(
      size.width - 16 - _M.cancelWidth + (still ? 0 : (1 - k) * 24),
      open.top,
      _M.cancelWidth,
      open.height,
    );
  }

  /// Where the grid starts in the results' scroll content.
  double gridTop(bool empty) => 12 + countHeight + 14 + (empty ? tryHeight : 0);

  Rect tileRect(int index, double gridTop) => Rect.fromLTWH(
    _M.side + (index % 2) * (tileWidth + _M.gridGap),
    gridTop + (index ~/ 2) * (_M.tileHeight + _M.rowGap),
    tileWidth,
    _M.tileHeight,
  );

  double resultsHeight(int count) {
    final rows = (count + 1) ~/ 2;
    final grid = rows == 0
        ? 0.0
        : rows * (_M.tileHeight + _M.rowGap) - _M.rowGap;
    return gridTop(count == 0) + grid + bottom + 40;
  }
}

// MARK: drawing

final _fill = Paint();
final _image = Paint()..filterQuality = FilterQuality.medium;
final _shadow = Paint();

Color _alpha(Color c, double a) =>
    c.withValues(alpha: (c.a * (a * 50).round() / 50).clamp(0.0, 1.0));

/// A photo cropped to fill [rect] over the sand placeholder, in a continuous rounded rect.
void _photo(Canvas canvas, String photo, Rect rect, double radius) {
  canvas
    ..save()
    ..clipRSuperellipse(
      RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
    );
  _fill.color = _M.sand;
  canvas.drawRect(rect, _fill);
  final image = LiquidSearchMorphResources.photos[photo];
  if (image != null) {
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final k = math.max(rect.width / iw, rect.height / ih);
    final sw = rect.width / k, sh = rect.height / k;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
      rect,
      _image,
    );
  }
  canvas.restore();
}

/// Text whose line box is centred on [cy] (SwiftUI's frame centring).
void _centred(Canvas canvas, TextPainter p, double x, double cy) =>
    p.paint(canvas, Offset(x, cy - p.height / 2));

/// The shop's home page (Swift's `LiquidSearchMorphHome`), recorded once per layout.
void paintHome(Canvas canvas, LsmLayout l) {
  final w = l.size.width, top = l.top;
  final pieces = _C.pieces;

  // ATELIER NORD and the bag.
  _centred(
    canvas,
    textPainter(
      'ATELIER NORD',
      typeStyle(13, _M.ink, weight: FontWeight.w800, kerning: 3.2),
    ),
    _M.side,
    top + 32,
  );
  final bag = Offset(w - _M.side - 20, top + 32);
  _shadow
    ..color = _M.ink.withValues(alpha: .08)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
  canvas.drawCircle(bag + const Offset(0, 2), 20, _shadow);
  _fill.color = _M.card;
  canvas.drawCircle(bag, 20, _fill);
  paintSymbol(canvas, LsmSymbol.bag, bag, 18, _M.ink, weight: .085);
  final badge = Offset(w - _M.side - 4 - 7.5, top + 12 + 4 + 7.5);
  _fill.color = _M.ink;
  canvas.drawCircle(badge, 7.5, _fill);
  final two = textPainter('2', typeStyle(9, _M.cream, weight: FontWeight.w700));
  two.paint(canvas, badge - Offset(two.width / 2, two.height / 2));

  // Two title lines 40 pt apart.
  final title = typeStyle(36, _M.ink, weight: FontWeight.w700, kerning: -1.2);
  _centred(
    canvas,
    textPainter('Walk soft,', title),
    _M.side,
    top + _M.titleTop + 20,
  );
  _centred(
    canvas,
    textPainter('smell of rain.', title),
    _M.side,
    top + _M.titleTop + 60,
  );

  // The hero.
  final hero = pieces[4];
  final heroRect = Rect.fromLTWH(
    _M.side,
    top + _M.heroTop,
    math.max(0, w - _M.side * 2),
    _M.heroHeight,
  );
  canvas
    ..save()
    ..clipRSuperellipse(
      RSuperellipse.fromRectAndRadius(heroRect, const Radius.circular(26)),
    );
  _photo(canvas, hero.photo, heroRect, 0);
  final shade = Rect.fromLTRB(
    heroRect.left,
    heroRect.bottom - _M.heroHeight * .55,
    heroRect.right,
    heroRect.bottom,
  );
  canvas.drawRect(
    shade,
    Paint()
      ..shader = ui.Gradient.linear(shade.topCenter, shade.bottomCenter, [
        const Color(0x00000000),
        const Color(0x80000000),
      ]),
  );
  final name = textPainter(
    hero.name,
    typeStyle(
      22,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w700,
      kerning: -.4,
    ),
  );
  final price = textPainter(
    hero.price,
    typeStyle(
      17,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w600,
      tabular: true,
    ),
  );
  final nameTop = heroRect.bottom - 16 - name.height;
  final baseline =
      nameTop + name.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  name.paint(canvas, Offset(heroRect.left + 18, nameTop));
  paintBaseline(canvas, price, heroRect.right - 18, baseline, anchor: 1);
  final week = textPainter(
    'NEW THIS WEEK',
    typeStyle(
      10.5,
      const Color(0xCCFFFFFF),
      weight: FontWeight.w700,
      kerning: 1.8,
    ),
  );
  week.paint(canvas, Offset(heroRect.left + 18, nameTop - 3 - week.height));
  canvas.restore();

  // Trending now.
  final trendRow = heroRect.bottom + 24;
  final trending = textPainter(
    'Trending now',
    typeStyle(19, _M.ink, weight: FontWeight.w700, kerning: -.3),
  );
  trending.paint(canvas, Offset(_M.side, trendRow));
  paintBaseline(
    canvas,
    textPainter('See all', typeStyle(14, _M.muted, weight: FontWeight.w500)),
    w - _M.side,
    trendRow +
        trending.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    anchor: 1,
  );
  final trendTop = heroRect.bottom + 60;
  canvas
    ..save()
    ..clipRect(
      Rect.fromLTRB(0, trendTop, w, math.max(trendTop, l.size.height)),
    );
  final nameStyle = typeStyle(
    15,
    _M.ink,
    weight: FontWeight.w600,
    kerning: -.2,
  );
  final priceStyle = typeStyle(13, _M.muted);
  for (var i = 0; i < 2; i++) {
    final piece = pieces[i == 0 ? 0 : 8];
    final x = _M.side + i * (l.tileWidth + _M.gridGap);
    _photo(
      canvas,
      piece.photo,
      Rect.fromLTWH(x, trendTop, l.tileWidth, 172),
      20,
    );
    final n = textPainter(
      piece.name,
      nameStyle,
      width: l.tileWidth,
      maxLines: 1,
    );
    n.paint(canvas, Offset(x, trendTop + 172 + 8));
    textPainter(
      piece.price,
      priceStyle,
    ).paint(canvas, Offset(x, trendTop + 180 + n.height));
  }
  canvas.restore();
}

/// The page under everything: the home page, sinking and frosting as the search opens, and the
/// paper veil over it.
class _HomePainter extends CustomPainter {
  _HomePainter(this.s, Listenable repaint) : super(repaint: repaint);
  final LiquidSearchMorphState s;
  final _veil = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final m = s.shown;
    final t = m.morph.value(m.clock);
    final sink = clamp01(t * 1.3);
    final veil = clamp01(t * 1.6);
    final picture = s.homePicture(l);
    final bounds = Offset.zero & size;
    paintAbout(
      canvas,
      bounds.center,
      () => paintGroup(
        canvas,
        bounds,
        1,
        () => canvas.drawPicture(picture),
        blur: veil > .001 ? _M.frost * veil : 0,
      ),
      scale: m.still ? 1 : 1 - _M.homeSink * sink,
    );
    if (veil > 0) {
      _veil.color = _M.paper.withValues(alpha: .66 * veil);
      canvas.drawRect(bounds, _veil);
    }
  }

  @override
  bool shouldRepaint(_HomePainter old) => false;
}

/// Recent searches and the popular list, popping in under the bar.
class _SuggestPainter extends CustomPainter {
  _SuggestPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final LiquidSearchMorphState s;
  final _chipShadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .75);
  final _hair = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final m = s.shown;
    final c = m.clock;
    final alpha = m.suggestAlpha(c);
    if (alpha <= 0) return;
    paintGroup(canvas, Offset.zero & size, alpha, () {
      final label = LsmLayout.labelStyle;
      textPainter('RECENT', label).paint(canvas, const Offset(_M.side, 12));
      for (var i = 0; i < l.chips.length; i++) {
        final r = l.chips[i];
        final (scale, dy, op) = m.pop(m.suggestAt, .22 + i * _M.chipStagger, c);
        _popped(canvas, r, scale, dy, op, () {
          _chipShadow.color = _M.ink.withValues(alpha: .08);
          final cap = RRect.fromRectAndRadius(r, const Radius.circular(18));
          canvas.drawRRect(cap.shift(const Offset(0, 1)), _chipShadow);
          _fill.color = s.pressedChip == i ? _M.chipPressed : _M.card;
          canvas.drawRRect(cap, _fill);
          paintSymbol(
            canvas,
            LsmSymbol.recent,
            Offset(r.left + 14 + 6.5, r.center.dy),
            13,
            _M.muted,
          );
          _centred(
            canvas,
            textPainter(_C.recent[i], LsmLayout.chipStyle),
            r.left + 14 + 13 + 6,
            r.center.dy,
          );
        });
      }
      textPainter(
        'POPULAR',
        label,
      ).paint(canvas, Offset(_M.side, l.popularTop));
      final number = typeStyle(
        13,
        _M.muted,
        weight: FontWeight.w600,
        tabular: true,
      );
      final name = typeStyle(17, _M.ink, weight: FontWeight.w500);
      _hair.color = _M.ink.withValues(alpha: .12);
      for (var i = 0; i < l.rows.length; i++) {
        final r = l.rows[i];
        final (scale, dy, op) = m.pop(m.suggestAt, .42 + i * _M.chipStagger, c);
        _popped(canvas, r, scale, dy, op, () {
          if (s.pressedRow == i) {
            _fill.color = _M.ink.withValues(alpha: .04);
            canvas.drawRect(r, _fill);
          }
          _centred(
            canvas,
            textPainter('0${i + 1}', number),
            r.left,
            r.center.dy,
          );
          _centred(
            canvas,
            textPainter(_C.popular[i], name),
            r.left + 22 + 14,
            r.center.dy,
          );
          paintSymbol(
            canvas,
            LsmSymbol.arrowUpLeft,
            Offset(r.right - 6.5, r.center.dy),
            13,
            _M.muted,
          );
          canvas.drawRect(
            Rect.fromLTWH(r.left, r.bottom - 1 / 3, r.width, 1 / 3),
            _hair,
          );
        });
      }
    });
  }

  @override
  bool shouldRepaint(_SuggestPainter old) => false;
}

/// SwiftUI's pop on one element: scale about its centre, a drop of [dy], a fade.
void _popped(
  Canvas canvas,
  Rect r,
  double scale,
  double dy,
  double opacity,
  void Function() draw,
) {
  if (opacity <= .001) return;
  canvas
    ..save()
    ..translate(0, dy);
  paintAbout(
    canvas,
    r.center,
    () => paintGroup(canvas, r.inflate(4), opacity, draw),
    scale: scale,
  );
  canvas.restore();
}

/// The results: a count line and the two-column grid of tiles.
class _ResultsPainter extends CustomPainter {
  _ResultsPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final LiquidSearchMorphState s;

  static final _name = typeStyle(
    15,
    _M.ink,
    weight: FontWeight.w600,
    kerning: -.2,
  );
  static final _kind = typeStyle(13, _M.muted);
  static final _price = typeStyle(
    13,
    _M.ink,
    weight: FontWeight.w600,
    tabular: true,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final m = s.shown;
    final c = m.clock;
    final q = m.query;
    if (q.isEmpty) return;
    final n = m.results.length;
    final count = n == 0
        ? 'Nothing for “$q”'
        : '$n ${n == 1 ? 'piece' : 'pieces'} for “$q”';
    textPainter(
      count,
      LsmLayout.countStyle,
    ).paint(canvas, const Offset(_M.side, 12));
    if (n == 0) {
      final a = m.emptyAlpha(c);
      if (a > 0) {
        textPainter(
          'Try a shape, a scent or a colour.',
          LsmLayout.tryStyle.copyWith(color: _alpha(_M.ink, a)),
        ).paint(canvas, Offset(_M.side, 12 + l.countHeight + 14));
      }
    }
    final top = l.gridTop(n == 0);
    for (final tile in m.tiles.values) {
      final (col, row) = m.tilePlace(tile, c);
      final rect = Rect.fromLTWH(
        _M.side + col * (l.tileWidth + _M.gridGap),
        top + row * (_M.tileHeight + _M.rowGap),
        l.tileWidth,
        _M.tileHeight,
      );
      final (scale, dy, _) = m.pop(tile.appearAt, tile.delay, c);
      final press = s.pressedTile == tile.piece ? .97 : 1.0;
      _popped(
        canvas,
        rect,
        scale * press,
        dy,
        m.tileAlpha(tile, c),
        () => _tile(canvas, tile.piece, rect, l.tileWidth),
      );
    }
  }

  void _tile(Canvas canvas, int index, Rect r, double width) {
    final piece = _C.pieces[index];
    _photo(
      canvas,
      piece.photo,
      Rect.fromLTWH(r.left, r.top, width, _M.tilePhoto),
      20,
    );
    final name = textPainter(piece.name, _name, width: width, maxLines: 1);
    final nameTop = r.top + _M.tilePhoto + 8 + 2 + 8;
    name.paint(canvas, Offset(r.left, nameTop));
    final price = textPainter(piece.price, _price);
    final rowTop = nameTop + name.height + 2;
    price.paint(canvas, Offset(r.right - price.width, rowTop));
    final kind = textPainter(
      piece.kind,
      _kind,
      width: math.max(1.0, width - price.width - 8),
      maxLines: 1,
    );
    kind.paint(
      canvas,
      Offset(r.left, rowTop + (price.height - kind.height) / 2),
    );
  }

  @override
  bool shouldRepaint(_ResultsPainter old) => false;
}

/// The ink pill through the goo, the magnifier and the pill's words riding it, the field's
/// placeholder, caret and clear button, and Cancel.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final LiquidSearchMorphState s;
  final _shape = LiquidSearchMorphShape();
  final _goo = Paint();
  ui.FragmentShader? _shader;

  static final _label = typeStyle(15, _M.cream, weight: FontWeight.w600);
  static final _placeholder = typeStyle(
    17,
    _M.cream.withValues(alpha: .45),
    weight: FontWeight.w500,
  );
  static final _cancel = typeStyle(17, _M.ink, weight: FontWeight.w600);

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final m = s.shown;
    final c = m.clock;
    final t = m.morph.value(c);
    final press = m.pillPress.value(c);
    final still = m.still;
    final p = _shape..set(t, l.closed, l.open, still);
    final inkAlpha = still ? (1 - 2 * t).abs() : 1.0;
    _pill(canvas, p, press, inkAlpha);

    if (inkAlpha > .001) {
      paintSymbol(
        canvas,
        LsmSymbol.magnifier,
        Offset(p.dropX, p.dropY),
        18,
        _alpha(_M.cream, inkAlpha),
        weight: .1,
      );
    }
    final labelAlpha = clamp01(1 - t * 5) * (1 - press * .2);
    if (labelAlpha > .001) {
      _centred(
        canvas,
        textPainter(
          'Search ${_C.pieces.length} pieces',
          _label.copyWith(color: _alpha(_M.cream, labelAlpha)),
        ),
        p.left + _M.iconInset + 20,
        (p.top + p.bottom) / 2,
      );
    }
    if (!m.opened) return;

    final fieldAlpha = clamp01((t - .72) / .28);
    final x = l.open.left + _M.iconInset + 20;
    final cy = l.open.center.dy;
    if (fieldAlpha > .001) {
      if (m.query.isEmpty) {
        _centred(
          canvas,
          textPainter(
            'Sneakers, scents, sizes',
            _placeholder.copyWith(color: _alpha(_M.cream, .45 * fieldAlpha)),
          ),
          x,
          cy,
        );
      } else {
        paintSymbol(
          canvas,
          LsmSymbol.clear,
          l.clearRect.center,
          17,
          _alpha(_M.cream, .55 * fieldAlpha),
        );
      }
      // Autoplay types behind its own blinking caret.
      if (m.playing && !m.focused) {
        final phase = c % 1;
        final blink = phase < .45
            ? 1.0
            : (phase < .55 ? 1 - (phase - .45) / .1 : 0.0);
        if (blink > 0) {
          final w = m.query.isEmpty
              ? 0.0
              : textPainter(m.query, LsmLayout.fieldStyle).width;
          _fill.color = _alpha(_M.cream, blink * fieldAlpha);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x + w + 1, cy - 10.5, 2, 21),
              const Radius.circular(1),
            ),
            _fill,
          );
        }
      }
    }

    final cancelK = clamp01((t - .45) / .55);
    if (cancelK > .001) {
      final r = l.cancelRect(t, still);
      final painter = textPainter(
        'Cancel',
        _cancel.copyWith(color: _alpha(_M.ink, cancelK)),
      );
      paintAbout(
        canvas,
        r.center,
        () => painter.paint(
          canvas,
          r.center - Offset(painter.width / 2, painter.height / 2),
        ),
        scale: 1 - m.cancelPress.value(c) * .08,
      );
    }
  }

  void _pill(
    Canvas canvas,
    LiquidSearchMorphShape p,
    double press,
    double alpha,
  ) {
    final program = LiquidSearchMorphResources.goo;
    if (program == null || alpha <= .001) return;
    final inset = _Ink.pressInset * press;
    final rect = Rect.fromLTRB(
      p.left + inset,
      p.top + inset,
      p.right - inset,
      p.bottom - inset,
    );
    if (rect.width <= 0 || rect.height <= 0) return;
    final shader = _shader ??= program.fragmentShader();
    final c = _M.ink;
    shader
      ..setFloat(0, rect.left)
      ..setFloat(1, rect.top)
      ..setFloat(2, rect.right)
      ..setFloat(3, rect.bottom)
      ..setFloat(4, p.dropX)
      ..setFloat(5, p.dropY)
      ..setFloat(6, _Ink.dropRadius)
      ..setFloat(7, p.tailX)
      ..setFloat(8, p.tailY)
      ..setFloat(9, _Ink.tailRadius)
      ..setFloat(10, _Ink.gooGain)
      ..setFloat(11, _Ink.gooCut)
      ..setFloat(12, c.r)
      ..setFloat(13, c.g)
      ..setFloat(14, c.b)
      ..setFloat(15, alpha);
    final bounds = rect
        .expandToInclude(
          Rect.fromCircle(
            center: Offset(p.dropX, p.dropY),
            radius: _Ink.dropRadius,
          ),
        )
        .expandToInclude(
          Rect.fromCircle(
            center: Offset(p.tailX, p.tailY),
            radius: _Ink.tailRadius,
          ),
        )
        .inflate(_Ink.gooBlur * 3 + 2);
    _goo
      ..color = const Color(0xFFFFFFFF)
      ..shader = shader;
    canvas.drawRect(bounds, _goo);
  }

  @override
  bool shouldRepaint(_OverlayPainter old) => false;
}
