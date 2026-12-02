import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'page.dart';

typedef _M = ScrollReadHighlightMotion;

/// The article: a section name for the nav bar, a head and its paragraphs.
class ScrollReadArticle {
  const ScrollReadArticle({
    required this.section,
    required this.title,
    required this.byline,
    required this.paragraphs,
  });
  final String section;
  final String title;
  final String byline;
  final List<String> paragraphs;
}

/// "Longhand": a long read whose words ink in as you scroll. The article is dim; a soft front moves word by word
/// under a reading line that runs from three lines into the body to the last line at the end of the scroll. One
/// scroll value drives the front, the amber progress line and the minutes left in the nav bar.
///
/// The scroll is a real scroll view: the 10 s loop drives its offset (three flicks down, a hold, an eased return);
/// a finger takes over, and 2 s after the scroll comes to rest it eases back to the top and the loop restarts.
/// Reduce Motion: the article fully inked, no loop.
class ScrollReadHighlight extends StatefulWidget {
  const ScrollReadHighlight({
    super.key,
    this.autoPlay = true,
    this.article = defaultArticle,
    this.previewTime,
  });

  final bool autoPlay;
  final ScrollReadArticle article;

  /// Freezes the loop at this time (seconds, taken modulo [ScrollReadHighlightMotion.loop]).
  final double? previewTime;

  static const defaultArticle = ScrollReadArticle(
    section: 'Longhand',
    title: 'The last ferry to Orrin',
    byline: 'Words by Tomas Vale',
    paragraphs: [
      'The boat leaves at ten past six, whether or not anyone is on it. Most evenings there are four of us: a nurse going home, two boys with a crate of bait, and whoever has misread the timetable and is now committed to an hour on the water.',
      'Nobody talks much on the way out. The engine takes up the room where a conversation would go, and the harbour lights slide behind the stern one at a time, until the only thing left to look at is the long grey line where the sea stops pretending to be flat.',
      'Ines has run this crossing for twenty-six years. She knows the channel by the colour of it, and she will tell you the sandbar moved in the winter of the big storm, as if it had packed a bag and left without saying where it was going.',
      'When the council proposed a bridge, she went to the meeting and said nothing at all. She sat in the second row with her coat on, listened to the engineers talk about journey times, and went back to work in the morning. The bridge was never funded.',
      'What a bridge would save is forty minutes. What it would cost is harder to put in a report. On the ferry you cannot be reached, and you cannot hurry, and for one hour a day the island is still far enough away to be somewhere you arrive.',
      'Halfway across, the nurse usually takes off her shoes. The boys stop arguing. The light goes the colour of weak tea, and for a little while everyone on board looks like someone who has remembered what they were going to say and decided it can wait.',
      'Then the jetty comes up out of the dusk, smaller than you expected, with one lamp and a dog that belongs to nobody. Ines cuts the engine early and lets the tide do the last of the work. The rope goes over, the boat settles, and we all step off without saying goodnight, because we will see each other tomorrow.',
    ],
  );

  @override
  State<ScrollReadHighlight> createState() => ScrollReadHighlightState();
}

final _background = rgb(0x15171B);
final _amber = rgb(0xE9B872);
const _side = 22.0, _maxWidth = 620.0, _nav = 48.0;

/// Everything that depends on the size: the measured article and the scroll range.
class ScrollReadGeometry {
  ScrollReadGeometry(this.size, EdgeInsets ins, ScrollReadArticle article) {
    final w = size.width, h = size.height;
    navHeight = ins.top + _nav;
    viewport = math.max(h - navHeight, 1);
    final column = math.min(w - _side * 2, _maxWidth);
    final left = (w - column) / 2;
    final bodySize = w >= 390 ? 20.0 : 18.0;
    final bodyLeading = w >= 390 ? 31.0 : 28.0;
    page = ScrollReadHighlightPage(
      titleText: article.title,
      bylineText: article.byline,
      paragraphs: article.paragraphs,
      x: left,
      width: column,
      bodySize: bodySize,
      bodyLeading: bodyLeading,
    );
    bottomInset = ins.bottom;
    contentHeight = page.height + ins.bottom;
    maxScroll = math.max(contentHeight - viewport, 1);
    // The reading line starts three lines into the body and reaches the last line exactly at the end of the scroll.
    readStart = page.firstBodyTop + bodyLeading * 3.4;
    readEnd = page.lastBottom + 2 - maxScroll;
    topFade = ui.Gradient.linear(
      Offset(0, navHeight),
      Offset(0, navHeight + 22),
      [
        _background,
        _background.withValues(alpha: .6),
        _background.withValues(alpha: 0),
      ],
      [0, .4, 1],
    );
    final fadeTop = h - 56 - ins.bottom;
    bottomFade = ui.Gradient.linear(
      Offset(0, fadeTop),
      Offset(0, h),
      [
        _background.withValues(alpha: 0),
        _background.withValues(alpha: .7),
        _background,
      ],
      [0, .6, 1],
    );
  }

  final Size size;
  late final double navHeight,
      viewport,
      contentHeight,
      maxScroll,
      readStart,
      readEnd,
      bottomInset;
  late final ScrollReadHighlightPage page;
  late final ui.Gradient topFade, bottomFade;

  void dispose() => page.dispose();
}

enum _Mode { auto, manual, back }

class ScrollReadHighlightState extends State<ScrollReadHighlight>
    with SingleTickerProviderStateMixin, EngineClock {
  final controller = ScrollController();
  final _frame = ValueNotifier(0);
  ScrollReadGeometry? _geo;
  (Size, double, double)? _geoKey;
  EdgeInsets insets = EdgeInsets.zero;

  _Mode _mode = _Mode.auto;
  double clock = 0;
  double _idle = 0, _returnFrom = 0, _returnClock = 0, _lastOffset = 0;
  int _pointers = 0;

  bool get previewing => widget.previewTime != null;
  bool get playing => widget.autoPlay && !reducedMotion && !previewing;

  /// The loop owns the scroll (no finger, not on the way back).
  bool get auto => _mode == _Mode.auto;

  ScrollReadGeometry? get geometry => _geo;

  ScrollReadGeometry geometryFor(Size size) {
    final key = (size, insets.top, insets.bottom);
    final cached = _geo;
    if (cached != null && _geoKey == key) return cached;
    cached?.dispose();
    _geoKey = key;
    return _geo = ScrollReadGeometry(size, insets, widget.article);
  }

  /// The scroll offset drawn this frame.
  double offsetOf(ScrollReadGeometry g) {
    final preview = widget.previewTime;
    if (preview != null) {
      return reducedMotion ? 0 : _M.scriptAt(preview % _M.loop) * g.maxScroll;
    }
    return controller.hasClients ? controller.offset : 0;
  }

  /// The loop time drawn (for the ghost finger).
  double get time => previewing ? widget.previewTime! % _M.loop : clock;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _geo?.dispose();
    _geo = null;
    _geoKey = null;
    _frame.value++;
  }

  void _reset() {
    clock = 0;
    _mode = _Mode.auto;
    if (controller.hasClients) controller.jumpTo(0);
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _frame.value++;
  }

  @override
  void didUpdateWidget(ScrollReadHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article != widget.article) _fontsChanged();
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _geo?.dispose();
    controller.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  bool get moving => playing;

  void _set(double y) {
    if (controller.hasClients && (controller.offset - y).abs() > 0.001)
      controller.jumpTo(y);
  }

  bool get _scrolling =>
      controller.hasClients && controller.position.isScrollingNotifier.value;

  @override
  void onTick(double now, double dt) {
    final g = _geo;
    if (g == null || !playing || dt <= 0) return;
    final live = math.min(dt, 0.048);
    final y = controller.hasClients ? controller.offset : 0.0;
    switch (_mode) {
      case _Mode.auto:
        var t = clock + (dt > .25 ? 1 / 60 : dt);
        if (t >= _M.loop) t -= _M.loop;
        clock = t;
        _set(_M.scriptAt(t) * g.maxScroll);
      case _Mode.manual:
        if (y != _lastOffset) _idle = 0;
        if (_pointers == 0 && !_scrolling) {
          _idle += live;
          if (_idle >= _M.resumeAfter) {
            _returnFrom = y;
            _returnClock = 0;
            _mode = _Mode.back;
          }
        }
      case _Mode.back:
        final k = math.min(_returnClock + live / _M.returnSeconds, 1.0);
        _returnClock = k;
        _set(_returnFrom * (1 - _M.easeInOutCubic(k)));
        if (k >= 1) {
          clock = 0;
          _mode = _Mode.auto;
        }
    }
    _lastOffset = controller.hasClients ? controller.offset : 0;
    _frame.value++;
  }

  // A finger resting on the page stops the script too, before it becomes a drag.
  void _down(PointerDownEvent e) {
    if (previewing) return;
    _pointers++;
    _mode = _Mode.manual;
    _idle = 0;
    _frame.value++;
    wake();
  }

  void _up(PointerEvent e) {
    if (previewing) return;
    _pointers = math.max(0, _pointers - 1);
    _idle = 0;
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final a = widget.article;
    return ColoredBox(
      color: _background,
      child: LayoutBuilder(
        builder: (context, box) {
          final g = geometryFor(box.biggest);
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _Painter(
                    this,
                    Listenable.merge([_frame, controller]),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: g.navHeight,
                bottom: 0,
                child: Semantics(
                  label: [a.title, a.byline, ...a.paragraphs].join('\n\n'),
                  child: Listener(
                    onPointerDown: _down,
                    onPointerUp: _up,
                    onPointerCancel: _up,
                    child: SingleChildScrollView(
                      controller: controller,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      child: SizedBox(
                        width: box.maxWidth,
                        height: g.contentHeight,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: g.navHeight,
                child: Semantics(
                  container: true,
                  header: true,
                  label: a.section,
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

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final ScrollReadHighlightState s;
  final _fill = Paint();
  final _layer = Paint();
  final _mask = Paint()..blendMode = BlendMode.dstIn;
  final _shaded = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  static final _section = typeStyle(
    17,
    readInk,
    weight: FontWeight.w700,
    kerning: -0.2,
  );
  static final _minutes = typeStyle(
    14,
    _amber,
    weight: FontWeight.w600,
    tabular: true,
  );
  static final _track = rgb(0xF1ECE2, .1);
  static final _ghostFill = rgb(0xF1ECE2, .2);
  static final _ghostRim = rgb(0xF1ECE2, .55);

  @override
  void paint(Canvas canvas, Size size) {
    final g = s.geometryFor(size);
    final page = g.page;
    final y = s.offsetOf(g);
    final allInked = s.reducedMotion;
    final double front;
    if (allInked) {
      front = page.wordCount + _M.fadeWords;
    } else {
      final share = math.min(math.max(y / g.maxScroll, 0.0), 1.0);
      final line = math.max(y, 0) + _M.mix(g.readStart, g.readEnd, share);
      // At the very end the last words are carried home, so a finished article is fully inked.
      front = page.frontAt(line) + _M.seg(share, 0.985, 1) * _M.fadeWords;
    }
    final wordsLeft = math.max(page.wordCount - front, 0.0);
    final minutes = wordsLeft < 0.5
        ? 0
        : math.max((wordsLeft / _M.wordsPerMinute).ceil(), 1);

    // The reader.
    final w = size.width;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, g.navHeight, w, g.viewport));
    canvas.translate(0, g.navHeight - y);
    _article(canvas, g, y, front, allInked);
    canvas.restore();
    canvas.drawRect(
      Rect.fromLTWH(0, g.navHeight, w, 22),
      _shaded..shader = g.topFade,
    );
    final fadeTop = size.height - 56 - g.bottomInset;
    canvas.drawRect(
      Rect.fromLTRB(0, math.max(fadeTop, g.navHeight), w, size.height),
      _shaded..shader = g.bottomFade,
    );

    // The nav bar.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, g.navHeight),
      _fill..color = _background,
    );
    final top = g.navHeight - _nav;
    final section = textPainter(s.widget.article.section, _section);
    section.paint(canvas, Offset(_side, top + (_nav - section.height) / 2));
    final left = textPainter(
      minutes == 0 ? 'Finished' : '$minutes min left',
      _minutes,
    );
    left.paint(
      canvas,
      Offset(w - _side - left.width, top + (_nav - left.height) / 2),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, g.navHeight - 2, w, 2),
      _fill..color = _track,
    );
    final progress = math.min(
      math.max(front / math.max(page.wordCount, 1), 0.0),
      1.0,
    );
    if (progress > 0)
      canvas.drawRect(
        Rect.fromLTWH(0, g.navHeight - 2, w * progress, 2),
        _fill..color = _amber,
      );

    // The ghost finger of the loop.
    final t = s.time;
    final shows =
        s.widget.autoPlay && !s.reducedMotion && (s.previewing || s.auto);
    final opacity = shows ? _M.ghostOpacityAt(t) : 0.0;
    if (opacity > 0.001) {
      final c = Offset(
        w - 84 + 22,
        size.height * 0.66 - _M.ghostTravelAt(t) * 120 + 22,
      );
      paintGroup(canvas, Rect.fromCircle(center: c, radius: 23), opacity, () {
        canvas.drawCircle(c, 22, _fill..color = _ghostFill);
        canvas.drawCircle(c, 21.5, _stroke..color = _ghostRim);
      });
    }
  }

  void _article(
    Canvas canvas,
    ScrollReadGeometry g,
    double offset,
    double front,
    bool allInked,
  ) {
    final page = g.page;
    if (offset < page.headHeight) {
      page.title.paint(canvas, Offset(page.x, page.titleY));
      page.byline.paint(canvas, Offset(page.x, page.bylineY));
      page.drawCover(canvas);
    }
    for (final block in page.blocks) {
      if (block.y + block.height < offset - 4 ||
          block.y > offset + g.viewport + 4)
        continue;
      final at = Offset(page.x, block.y);
      if (allInked || front >= block.last + _M.fadeWords) {
        block.ink.paint(canvas, at);
      } else if (front <= block.first) {
        block.dim.paint(canvas, at);
      } else {
        block.dim.paint(canvas, at);
        final bounds = Rect.fromLTWH(
          page.x - 4,
          block.y - 4,
          page.width + 8,
          block.height + 8,
        );
        canvas.saveLayer(bounds, _layer);
        block.ink.paint(canvas, at);
        canvas.saveLayer(bounds, _mask);
        for (var word = block.first; word <= block.last; word++) {
          final alpha = _M.wordInk(front, word);
          if (alpha <= 0) break;
          _fill.color = Color.fromRGBO(255, 255, 255, alpha);
          canvas.drawRect(
            Rect.fromLTWH(
              page.wordX[word] - 2,
              page.wordY[word] - 2,
              page.wordW[word] + 4,
              page.wordH[word] + 4,
            ),
            _fill,
          );
        }
        canvas.restore();
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
