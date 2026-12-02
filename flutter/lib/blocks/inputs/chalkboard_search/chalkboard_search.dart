import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

export 'art.dart' show ChalkboardSearchResources;

typedef _M = ChalkboardSearchMotion;

/// A café app's menu search on a chalkboard. The query is chalked onto the board as you type,
/// glyph by glyph, revealed by the pen with dust falling from under the stroke; the matching menu
/// lines are chalked in below. A swipe across the board is a felt eraser that wipes the chalk and
/// leaves a haze. Autoplay writes "lemon tart", chalks three lines and wipes the board every 9 s;
/// the real (invisible) text field follows the chalked query without taking focus.
class ChalkboardSearch extends StatefulWidget {
  const ChalkboardSearch({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [ChalkboardSearchMotion.loop]).
  final double? previewTime;

  @override
  State<ChalkboardSearch> createState() => ChalkboardSearchState();
}

class _Lines {
  _Lines(this.query, this.sugs);
  final ChalkLine query;
  final List<ChalkLine> sugs;
}

class ChalkboardSearchState extends State<ChalkboardSearch>
    with SingleTickerProviderStateMixin, EngineClock {
  static const _idle = 2.0, _returnLen = .65, _phText = 'search the menu…';

  final _repaint = ValueNotifier(0);
  final _static = ValueNotifier(0);
  final field = TextEditingController();
  final focus = FocusNode();
  final board = ChalkboardSearchBoard();
  ChalkType type = ChalkType();

  ChalkGeo? geo;
  _Lines? _auto, _user;
  ChalkLine? placeholder;
  Float64List? trail;
  ui.Picture? boardPicture, eraserPicture;

  /// The block's own clock (Swift's `now`), the loop clock, and 0 autoplay / 1 user / 2 return.
  double wall = 0, clock = 0;
  int mode = 0;
  double _lastTouch = 0, _returnAt = 0;
  String query = '';
  List<double> _births = [];
  final _sugAt = <double>[-9, -9, -9];
  final _pen = ChalkboardSearchTween(0), _ph = ChalkboardSearchTween(1);
  final _haze = ChalkboardSearchTween(0), _eraserOn = ChalkboardSearchTween(0);
  final _fade = ChalkboardSearchTween(1);
  double _ex = 0, _ey = 0, _er = 0;
  final _erase = <Offset>[];
  String _sugKey = '';
  int _erasing = 0;
  Offset _dragStart = Offset.zero, _lastDrag = Offset.zero;
  Duration _lastDragAt = Duration.zero;
  bool _applying = false;

  bool get _auto0 => widget.autoPlay && !reducedMotion;
  bool get previewing => widget.previewTime != null;

  @override
  void initState() {
    super.initState();
    field.addListener(_fieldChanged);
    focus.addListener(_focusChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (!ChalkboardSearchResources.ready) {
      ChalkboardSearchResources.load().then((_) {
        if (!mounted) return;
        _rebuild();
        wake();
      });
    }
  }

  void _fontsChanged() {
    type.dispose();
    type = ChalkType();
    _rebuild();
  }

  /// Lines, placeholder, trail and the static board for the current size and fonts.
  void _rebuild() {
    final g = geo;
    if (g == null || !ChalkboardSearchResources.ready) return;
    _auto = _makeLines(_M.query, _M.autoSuggestions);
    _user = _makeLines(query, _M.suggest(query));
    placeholder = ChalkLine(_phText, ChalkFont.ph, g.qx, g.qy - 2, 41, type);
    trail = trailSamples(g);
    boardPicture?.dispose();
    boardPicture = recordBoard(g, type);
    eraserPicture ??= recordEraser();
    if (mode == 0) _pen.set(g.qx);
    _static.value++;
    _repaint.value++;
  }

  _Lines _makeLines(String q, List<String> sugs) {
    final g = geo!;
    final query = ChalkLine(q, ChalkFont.query, g.qx, g.qy, 21, type);
    final lines = <ChalkLine>[];
    for (var j = 0; j < sugs.length; j++) {
      lines.add(
        ChalkLine(
          sugs[j],
          ChalkFont.sug,
          g.sx + 16,
          g.sy[j],
          30 + j * 7.0,
          type,
        )..bullet = Offset(g.sx + 4, g.sy[j] - 7),
      );
    }
    return _Lines(query, lines);
  }

  _Lines? get lines => mode == 0 ? _auto : _user;
  double get layerOpacity => mode == 0 ? 1 : _fade.value(wall);

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    field.dispose();
    focus.dispose();
    type.dispose();
    boardPicture?.dispose();
    eraserPicture?.dispose();
    _repaint.dispose();
    _static.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChalkboardSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) clock = 0;
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    clock = 0;
    _repaint.value++;
  }

  @override
  bool get moving => !previewing && (geo == null || _auto0 || mode != 0);

  @override
  void onTick(double now, double dt) {
    final step = math.min(math.max(dt, 0.0), .064);
    if (step > 0) _step(step);
    _syncField();
    _repaint.value++;
  }

  void _step(double dt) {
    final n = wall += dt;
    if (mode == 0) {
      if (_auto0) clock = (clock + dt) % _M.loop;
    } else if (mode == 1) {
      if (!focus.hasFocus &&
          _eraserOn.value(n) == 0 &&
          _eraserOn.settled(n) &&
          n - _lastTouch > _idle) {
        mode = 2;
        _returnAt = n;
        _fade.animate(0, .6, n);
      }
    } else if (n - _returnAt > _returnLen) {
      _haze.set(0);
      _erase.clear();
      _births = [];
      clock = 0;
      mode = 0;
      _fade.set(1);
      query = '';
      if (geo != null) {
        _user = _makeLines('', const []);
        _pen.set(geo!.qx);
      }
      focus.unfocus();
    }
  }

  /// The field holds what the board shows: the loop's chalked query in autoplay (set without
  /// focusing it), the user's text otherwise.
  void _syncField() {
    final text = mode == 0 ? (_auto0 ? _M.typed(clock) : '') : query;
    if (field.text == text) return;
    _applying = true;
    field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _applying = false;
  }

  /// The board drawn this frame (Swift's `currentBoard`).
  void _currentBoard() {
    final g = geo;
    if (g == null) return;
    final preview = widget.previewTime;
    if (preview != null || mode == 0) {
      final q = _auto?.query;
      if (preview != null && widget.autoPlay && !reducedMotion) {
        _M.autoBoard(
          preview % _M.loop,
          q?.lefts ?? const [],
          q?.rights ?? const [],
          board,
        );
      } else if (preview == null && _auto0) {
        _M.autoBoard(clock, q?.lefts ?? const [], q?.rights ?? const [], board);
      } else {
        board.rest(g.qx);
      }
      return;
    }
    final n = wall;
    board
      ..pen = _pen.value(n)
      ..trail = 1
      ..eraserOn = _eraserOn.value(n)
      ..haze = _haze.value(n)
      ..placeholder = _ph.value(n);
    for (var j = 0; j < 3; j++) {
      board.sug[j] = reducedMotion
          ? 1.0
          : _M.easeInOutSine(_M.seg(n, _sugAt[j], _sugAt[j] + _M.sugLen));
    }
  }

  /// The loop time the dust and the board are drawn at.
  double get boardTime => widget.previewTime != null
      ? widget.previewTime! % _M.loop
      : (mode == 0 ? clock : wall);

  // MARK: user

  void _enterUser({required bool fromSwipe}) {
    _lastTouch = wall;
    if (mode == 1) return;
    var q = '';
    var shown = false;
    if (mode == 0 && _auto0) {
      final t = clock;
      if (t < 7.2) {
        var n = 0;
        for (var i = 0; i < _M.query.length; i++) {
          if (_M.glyphAt(i) + _M.qStep <= t) n = i + 1;
        }
        q = _M.query.substring(0, n).trimRight();
        shown = t > 4.5;
      }
    }
    query = q;
    final sugs = _M.suggest(q);
    if (geo != null) {
      _user = _makeLines(q, sugs);
      _pen.set(q.isEmpty ? geo!.qx : _user!.query.end + 4);
    }
    _births = List.filled(q.length, -9);
    for (var j = 0; j < 3; j++) {
      _sugAt[j] = shown ? -9 : wall + j * .15;
    }
    _ph.set(q.isEmpty ? 1 : 0);
    if (!fromSwipe) _erase.clear();
    _sugKey = sugs.join('|');
    _fade.set(1);
    mode = 1;
  }

  void _applyLines() {
    final g = geo;
    if (g == null) return;
    final sugs = _M.suggest(query);
    _user = _makeLines(query, sugs);
    final q = _user!.query;
    final end = q.lefts.isEmpty ? g.qx : q.end + 4;
    if (reducedMotion) {
      _pen.set(end);
    } else {
      _pen.animate(end, .18, wall);
    }
    final key = sugs.join('|');
    if (key != _sugKey) {
      _sugKey = key;
      for (var j = 0; j < 3; j++) {
        _sugAt[j] = wall + .05 + j * .15;
      }
    }
  }

  void _focusChanged() {
    if (previewing) return;
    if (focus.hasFocus) {
      _enterUser(fromSwipe: false);
    } else {
      _lastTouch = wall;
    }
    wake();
  }

  void _fieldChanged() {
    if (_applying || previewing) return;
    final v = field.text;
    if (v == query) return;
    if (mode != 1) _enterUser(fromSwipe: false);
    final n = wall;
    final next = <double>[];
    var fresh = 0;
    for (var i = 0; i < v.length; i++) {
      if (i < query.length && query[i] == v[i] && i < _births.length) {
        next.add(_births[i]);
      } else {
        next.add(n + fresh * .06);
        fresh++;
      }
    }
    _births = next;
    _erase.clear();
    _ph.animate(v.isEmpty ? 1 : 0, .2, n);
    _lastTouch = n;
    query = v;
    _applyLines();
    wake();
  }

  void _pointerDown(PointerDownEvent e) {
    if (previewing) return;
    _erasing = 0;
    _dragStart = e.localPosition;
  }

  void _pointerMove(PointerMoveEvent e) {
    if (previewing) return;
    final p = e.localPosition;
    if (_erasing == 0) {
      if ((p.dx - _dragStart.dx).abs() >= 12) {
        _erasing = 1;
        _enterUser(fromSwipe: true);
        _erase
          ..clear()
          ..add(p);
        _ex = p.dx;
        _ey = p.dy;
        _er = 0;
        _eraserOn.animate(1, .12, wall);
        _haze.set(1);
        _lastDrag = p;
        _lastDragAt = e.timeStamp;
        wake();
      }
      return;
    }
    if (_erasing != 1) return;
    _erase.add(p);
    var vx = 0.0;
    final dt = (e.timeStamp - _lastDragAt).inMicroseconds / 1e6;
    if (dt > 0) vx = (p.dx - _lastDrag.dx) / dt;
    _lastDrag = p;
    _lastDragAt = e.timeStamp;
    _ex = p.dx;
    _ey = p.dy;
    _er = (vx / 4000).clamp(-.25, .25);
    _lastTouch = wall;
    _repaint.value++;
  }

  void _pointerUp(PointerEvent e) {
    final was = _erasing;
    _erasing = 0;
    if (was != 1) return;
    query = '';
    _births = [];
    _ph.animate(1, .5, wall);
    _applyLines();
    _eraserOn.animate(0, .2, wall);
    _haze.animate(0, reducedMotion ? .3 : 1.8, wall);
    _lastTouch = wall;
    focus.unfocus();
    _syncField();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0xECE3D3),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final g = ChalkGeo(
            size.width,
            size.height,
            insets.top,
            insets.bottom,
          );
          if (!g.same(geo)) {
            geo = g;
            _rebuild();
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
          final gg = geo!;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _BoardPainter(this, _static)),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                width: gg.w,
                height: gg.canvasH,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _pointerDown,
                  onPointerMove: _pointerMove,
                  onPointerUp: _pointerUp,
                  onPointerCancel: _pointerUp,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Semantics(
                          label: 'Corner Café menu chalkboard',
                          hint:
                              'Tap the search line to search the menu; swipe across the board to wipe it',
                          child: CustomPaint(
                            painter: _LivePainter(this, _repaint),
                          ),
                        ),
                      ),
                      Positioned(
                        left: gg.slateX + 16,
                        top: gg.qy - 40,
                        width: math.max(0, gg.slateW - 32),
                        height: 52,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: previewing ? null : focus.requestFocus,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Semantics(
                              label: 'Search the menu',
                              textField: true,
                              child: EditableText(
                                controller: field,
                                focusNode: focus,
                                maxLines: 1,
                                style: typeStyle(22, const Color(0x00000000)),
                                cursorColor: const Color(0x00000000),
                                backgroundCursorColor: const Color(0x00000000),
                                selectionColor: const Color(0x00000000),
                                autocorrect: false,
                                enableSuggestions: false,
                                textInputAction: TextInputAction.search,
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(22),
                                ],
                                onSubmitted: (_) => focus.unfocus(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final ChalkboardSearchState s;

  @override
  void paint(Canvas canvas, Size size) {
    final p = s.boardPicture;
    if (p != null) canvas.drawPicture(p);
  }

  @override
  bool shouldRepaint(_BoardPainter oldDelegate) => false;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.s, Listenable repaint) : super(repaint: repaint);
  final ChalkboardSearchState s;
  final _path = Path();
  final _fill = Paint();
  final _hazeStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 66
    ..color = const Color.fromRGBO(222, 228, 220, .16);
  final _cut = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 60
    ..blendMode = BlendMode.dstOut;
  final _dust = Paint()..color = const Color.fromRGBO(236, 238, 230, .62);
  final _clips = <(ChalkLine, Rect, double)>[];
  final _blur3 = Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 3,
      sigmaY: 3,
      tileMode: TileMode.decal,
    );
  final _hazeLayer = Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 10,
      sigmaY: 10,
      tileMode: TileMode.decal,
    );

  @override
  void paint(Canvas canvas, Size size) {
    final g = s.geo;
    final lines = s.lines;
    final ph = s.placeholder;
    if (g == null ||
        lines == null ||
        ph == null ||
        !ChalkboardSearchResources.ready)
      return;
    s._currentBoard();
    final b = s.board;
    final type = s.type;
    final bounds = Offset.zero & size;
    final userErase = s.mode != 0 && s.widget.previewTime == null;
    final hasErase = userErase ? s._erase.isNotEmpty : s.trail != null;
    if (hasErase && b.trail > 0) _erasePath(b.trail, userErase);

    // The eraser's haze, under the chalk.
    if (b.haze > .001 && b.trail > 0 && hasErase) {
      _hazeLayer.color = Color.fromRGBO(255, 255, 255, b.haze.clamp(0, 1));
      canvas
        ..saveLayer(bounds, _hazeLayer)
        ..drawPath(_path, _hazeStroke)
        ..restore();
    }

    // The placeholder, rubbed away while a query is written. As in Swift, whose `drawChalk` sets
    // the context's opacity back to 1, only its haze fades; the chalk shows whole while it is on.
    final phA = b.placeholder * .34;
    if (phA > .001) {
      paintGroup(canvas, bounds, phA, () {
        drawHazes(canvas, type, bounds, [ph]);
      });
      type.drawChalk(canvas, ph, 41);
    }

    // The live chalk, cut out by the eraser.
    _clips.clear();
    final qw = b.pen - g.qx + 30;
    if (qw > 0)
      _clips.add((
        lines.query,
        Rect.fromLTWH(g.qx - 30, g.qy - 46, qw, 70),
        21,
      ));
    for (var j = 0; j < lines.sugs.length; j++) {
      final line = lines.sugs[j];
      final wj = (line.end - g.sx + 20) * b.sug[j];
      if (wj > 0)
        _clips.add((
          line,
          Rect.fromLTWH(g.sx - 10, g.sy[j] - 30, wj, 44),
          30 + j * 7.0,
        ));
    }
    final opacity = s.layerOpacity;
    if (opacity > .001 && (_clips.isNotEmpty || b.trail > 0)) {
      canvas.saveLayer(
        bounds,
        _fill..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0, 1)),
      );
      if (_clips.isNotEmpty) {
        canvas.saveLayer(bounds, _blur3);
        for (final (line, rect, _) in _clips) {
          canvas
            ..save()
            ..clipRect(rect);
          type.drawHaze(canvas, line);
          canvas.restore();
        }
        canvas.restore();
        for (final (line, rect, seed) in _clips) {
          canvas
            ..save()
            ..clipRect(rect);
          type.drawChalk(canvas, line, seed);
          canvas.restore();
        }
      }
      if (b.trail > 0 && hasErase) canvas.drawPath(_path, _cut);
      canvas.restore();
    }

    _paintDust(canvas, g, lines.query);

    final eraser = s.eraserPicture;
    if (b.eraserOn > .001 && eraser != null) {
      double x, y, r;
      if (userErase) {
        x = s._ex;
        y = s._ey;
        r = s._er;
      } else {
        final t = s.trail!;
        final k = math.min(120, (b.trail * 120).round());
        x = t[k * 3];
        y = t[k * 3 + 1];
        r = .12 * math.sin(t[k * 3 + 2]);
      }
      paintGroup(
        canvas,
        Rect.fromLTWH(x - 70, y - 70, 140, 140),
        b.eraserOn,
        () {
          canvas
            ..save()
            ..translate(x, y)
            ..rotate(r)
            ..drawPicture(eraser)
            ..restore();
        },
      );
    }
  }

  void _erasePath(double f, bool user) {
    if (!user) {
      trailPath(s.trail!, f, _path);
      return;
    }
    final pts = s._erase;
    _path
      ..reset()
      ..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      _path.lineTo(pts[i].dx, pts[i].dy);
    }
    if (pts.length == 1) _path.lineTo(pts.first.dx + .1, pts.first.dy);
  }

  /// Chalk dust: eight grains from under each glyph while it is written.
  void _paintDust(Canvas canvas, ChalkGeo g, ChalkLine q) {
    if (s.reducedMotion) return;
    final t = s.boardTime;
    final user = s.mode != 0 && s.widget.previewTime == null;
    for (var i = 0; i < q.lefts.length; i++) {
      if (q.spaces[i]) continue;
      final birth = !user
          ? _M.glyphAt(i)
          : (i < s._births.length ? s._births[i] : -9.0);
      for (var k = 0; k < _M.dustPerGlyph; k++) {
        final h1 = _M.hash(i * 17 + k * 3.7);
        final h2 = _M.hash(i * 29 + k * 5.3 + 1);
        final tau = t - (birth + (_M.qStep * k) / _M.dustPerGlyph);
        if (tau < 0 || tau > _M.dustLife) continue;
        final x =
            q.lefts[i] + (q.rights[i] - q.lefts[i]) * h1 + (h2 - .5) * 22 * tau;
        final y = g.qy + 3 + 160 * (.5 + h2) * tau * tau;
        final r = (.6 + .9 * h2) * (1 - tau / _M.dustLife);
        canvas.drawCircle(Offset(x, y), r, _dust);
      }
    }
  }

  @override
  bool shouldRepaint(_LivePainter oldDelegate) => false;
}
