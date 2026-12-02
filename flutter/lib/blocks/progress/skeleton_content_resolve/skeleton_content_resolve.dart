import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'data.dart';
import 'icons.dart';
import 'motion.dart';

typedef _M = ScrMotion;
typedef _D = ScrData;

/// A podcast home whose loading state turns into its content instead of being swapped for it.
/// Pull down to refresh: every line becomes a bar with one band of light crossing all of them; then,
/// top to bottom, each bar stretches to the exact width of the text it stood for, the text fades in
/// inside it and the bar dissolves, while the covers open through a soft radial wipe.
class SkeletonContentResolve extends StatefulWidget {
  const SkeletonContentResolve({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = ScrMotion.loop;

  /// Plays the 10 s film: two pulls, each loading the other feed.
  final bool autoPlay;

  /// Freezes the film at this many seconds (`% loop`).
  final double? previewTime;

  @override
  State<SkeletonContentResolve> createState() => SkeletonContentResolveState();
}

/// The source's clock compares event times with -1 ("never"): its seconds start here, not at 0.
const _epoch = 100.0;

class SkeletonContentResolveState extends State<SkeletonContentResolve>
    with SingleTickerProviderStateMixin, EngineClock {
  final clock = ScrClock();
  final frame = ScrFrame();
  final _repaint = ValueNotifier(0);
  int _landings = 0;

  // The pull: idle, waiting (the finger is down, no direction yet), pulling, failed (sideways).
  int _phase = 0;
  int? _pointer;
  Offset _down = Offset.zero;
  Rect _listRect = Rect.zero;

  bool get _previewing => widget.previewTime != null;
  bool get _film => widget.autoPlay && !reducedMotion;
  double get _clockNow => now + _epoch;
  bool get _live => clock.holding || _clockNow - clock.lastTouch <= 4.5;

  @override
  bool get moving => !_previewing && (_film || _live);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  void _sync() {
    final t = widget.previewTime;
    if (t != null) {
      frame.film(t % _M.loop);
      return;
    }
    clock.film = _film;
    clock.frame(_clockNow, frame);
    if (clock.landings != _landings) {
      _landings = clock.landings;
      HapticFeedback.lightImpact();
    }
  }

  @override
  void onTick(double now, double dt) {
    _sync();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _sync();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SkeletonContentResolve oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _touched() {
    _sync();
    _repaint.value++;
    wake();
  }

  void _pointerDown(PointerDownEvent e) {
    if (_previewing || _pointer != null || !_listRect.contains(e.localPosition))
      return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _phase = 1;
    clock.take(_clockNow);
    _touched();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _down;
    if (_phase == 1) {
      if (d.dx.abs() > 24) {
        _phase = 3;
      } else if (d.dy >= 8) {
        _phase = 2;
        clock.startPull();
      }
    }
    if (_phase == 2 && clock.pull(d.dy, _clockNow))
      HapticFeedback.selectionClick();
    _touched();
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    clock.endPull(_clockNow);
    _phase = 0;
    _touched();
  }

  void _refresh() {
    clock.refresh(_clockNow);
    _touched();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = ScrLayout(constraints.biggest, padding);
        _listRect = Rect.fromLTWH(
          layout.left,
          layout.listTop,
          layout.contentW,
          math.max(0, layout.listH),
        );
        return Semantics(
          container: true,
          label: 'Listen now, a podcast home',
          hint: 'Pull the episodes down to refresh',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerUp,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Painter(this, layout),
                    isComplex: true,
                  ),
                ),
                Positioned.fromRect(
                  rect: _listRect,
                  child: Semantics(
                    container: true,
                    label: 'Episodes',
                    customSemanticsActions: {
                      const CustomSemanticsAction(label: 'Refresh'): _refresh,
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The source's `Layout` for one screen size and safe area.
class ScrLayout {
  ScrLayout(this.screen, EdgeInsets insets) {
    final compact = screen.height < 740;
    contentW = math.min(screen.width, 480);
    left = (screen.width - contentW) / 2;
    w = contentW - side * 2;
    top = insets.top + (compact ? 2 : 6);
    headerH = compact ? 52 : 60;
    gap = compact ? 10 : 14;
    final bottomInset = math.max(insets.bottom, 6.0);
    tabH = 49 + bottomInset;
    miniH = compact ? 54 : 60;
    miniBottom = tabH + 8;
    listTop = top + headerH + gap;
    listH = screen.height - listTop - miniBottom - miniH - (compact ? 6 : 10);
    featuredH = compact ? 148 : 160;
    sectionGap = compact ? 12 : 18;
    sectionH = compact ? 26 : 28;
    rowH = math.min(
      84.0,
      math.max(
        56.0,
        ((listH - 4 - featuredH - sectionGap - sectionH - 4) / 4)
            .floorToDouble(),
      ),
    );
    coverSize = math.min(60, rowH - 18);
    bigCover = featuredH - 28;
    ghostY = listTop + featuredH * .55;
    titleSize = compact ? 28 : 32;
    featuredTitle = compact ? 18 : 19;
    span = contentW + _M.slant * listH;
  }

  static const side = 16.0;
  final Size screen;
  late final double contentW,
      left,
      w,
      top,
      headerH,
      gap,
      tabH,
      miniH,
      miniBottom,
      listTop,
      listH;
  late final double featuredH,
      sectionGap,
      sectionH,
      rowH,
      coverSize,
      bigCover,
      ghostY,
      titleSize;
  late final double featuredTitle, span;

  @override
  bool operator ==(Object other) =>
      other is ScrLayout &&
      other.screen == screen &&
      other.top == top &&
      other.tabH == tabH;

  @override
  int get hashCode => Object.hash(screen, top, tabH);
}

// MARK: drawing

final _page = rgb(0x15120f);
final _card = rgb(0x211c17);
final _raised = rgb(0x2a231c);
final _ink = rgb(0xf5ede1);
final _mute = rgb(0xa3978a);
final _faint = rgb(0x6f665c);
final _ember = rgb(0xf0803c);
final _hair = rgb(0xf5e8d6, .09);
final _barColor = rgb(0xf5e8d6, .11);
final _shine = rgb(0xfff0de, .22);
final _shineClear = rgb(0xfff0de, 0);
final _block = rgb(0x2e2821);

TextStyle _style(
  double size,
  Color color, {
  FontWeight? weight,
  double kerning = 0,
  bool tabular = false,
}) =>
    typeStyle(size, color, weight: weight, kerning: kerning, tabular: tabular);

final _sMute14 = _style(14, _mute, weight: FontWeight.w500);
final _sAvatar = _style(
  13,
  rgb(0xfff6e8),
  weight: FontWeight.w700,
  kerning: .2,
);
final _sEyebrow = _style(13, _ember, weight: FontWeight.w600);
final _sMeta = _style(13, _mute, tabular: true);
final _sPlay = _style(14, _page, weight: FontWeight.w600);
final _sUpNext = _style(20, _ink, weight: FontWeight.w700, kerning: -.3);
final _sSeeAll = _style(15, _ember, weight: FontWeight.w500);
final _sRowTitle = _style(16, _ink, weight: FontWeight.w600, kerning: -.2);
final _sDay = _style(13, _faint, weight: FontWeight.w500);
final _sMiniTitle = _style(15, _ink, weight: FontWeight.w600, kerning: -.2);
final _sMiniSub = _style(12.5, _mute, tabular: true);
final _sTab = _style(10, _faint, weight: FontWeight.w500);
final _sTabOn = _style(10, _ember, weight: FontWeight.w500);

class _Painter extends CustomPainter {
  _Painter(this.state, this.layout) : super(repaint: state._repaint);

  final SkeletonContentResolveState state;
  final ScrLayout layout;

  static ui.Picture? _chrome;
  static ScrLayout? _chromeLayout;
  static bool _watching = false;

  static final _paint = Paint();
  static final _shadow = Paint();
  static final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  static final _band = Paint();
  static final _mask = Paint()..blendMode = BlendMode.dstIn;
  static final _matrix = Float64List(16);
  static final _bandShader = ui.Gradient.linear(
    const Offset(-_M.band / 2, 0),
    const Offset(_M.band / 2, 0),
    [_shineClear, _shine, _shineClear],
    [0, .5, 1],
  );

  /// Text in a frame of [height] whose top is [top], left at [x] (or right at [x] with [right]).
  static Rect _textBox(
    TextPainter p,
    double x,
    double top,
    double height, {
    bool right = false,
  }) => Rect.fromLTWH(right ? x - p.width : x, top, p.width, height);

  static void _text(Canvas canvas, TextPainter p, Rect box) =>
      p.paint(canvas, Offset(box.left, box.top + (box.height - p.height) / 2));

  @override
  void paint(Canvas canvas, Size size) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(() => _chrome = null);
    }
    final l = layout;
    final f = state.frame;
    canvas.drawRect(Offset.zero & size, _paint..color = _page);
    canvas
      ..save()
      ..translate(l.left, 0);

    // The list, its spinner and the pull.
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, l.listTop, l.contentW, math.max(0, l.listH)));
    _spinner(canvas, Offset(l.contentW / 2, l.listTop + 12 + 14), f);
    canvas
      ..save()
      ..translate(0, l.listTop + f.offset);
    _list(canvas, f);
    canvas
      ..restore()
      ..restore();

    if (_chromeLayout != l || _chrome == null) {
      _chrome?.dispose();
      final recorder = ui.PictureRecorder();
      _drawChrome(Canvas(recorder), l);
      _chrome = recorder.endRecording();
      _chromeLayout = l;
    }
    canvas.drawPicture(_chrome!);

    // The ghost finger of the film.
    if (f.ghost > 0) {
      final c = Offset(l.screen.width / 2 - l.left, l.ghostY + f.fingerDy);
      final a = f.ghost * .9;
      canvas
        ..drawCircle(
          c,
          23,
          _paint..color = Color.fromRGBO(255, 255, 255, .22 * a),
        )
        ..drawCircle(
          c,
          23 - .75,
          _ring..color = Color.fromRGBO(255, 255, 255, .6 * a),
        );
    }
    canvas.restore();
  }

  void _spinner(Canvas canvas, Offset c, ScrFrame f) {
    final spinning = f.sinceHide >= 0 && f.sinceShow < _M.spinFade;
    final double alpha;
    if (spinning) {
      alpha = f.sinceShow < 0 ? 1 : 1 - _M.seg(f.sinceShow, 0, _M.spinFade);
    } else {
      alpha = f.reveal > 0 ? 1 : 0;
    }
    if (alpha <= 0) return;
    final scale = .8 + .2 * alpha;
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(scale);
    final tick = RRect.fromLTRBR(
      -1.25,
      -12,
      1.25,
      -5,
      const Radius.circular(1.25),
    );
    for (var i = 0; i < _M.ticks; i++) {
      final a = spinning
          ? _M.tickSpinning(i, f.sinceHide)
          : _M.tickArming(i, f.reveal);
      if (a > 0)
        canvas.drawRRect(
          tick,
          _paint..color = _ink.withValues(alpha: a * alpha),
        );
      canvas.rotate(2 * math.pi / _M.ticks);
    }
    canvas.restore();
  }

  double _k(double order, ScrFrame f) =>
      _M.kAt(order, f.sinceHide, f.sinceShow);

  void _list(Canvas canvas, ScrFrame f) {
    final l = layout;
    final feed = _D.feeds[f.data];
    const side = ScrLayout.side;
    final listHeight =
        4 + l.featuredH + l.sectionGap + l.sectionH + 4 + 4 * l.rowH;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, l.contentW, listHeight),
      _paint..color = _page,
    );

    // The featured card.
    final card = RSuperellipse.fromRectAndRadius(
      Rect.fromLTWH(side, 4, l.contentW - side * 2, l.featuredH),
      const Radius.circular(24),
    );
    _raisedShape(canvas, card, _card, .07, [(.4, 1.0, 1.0), (.3, 14.0, 14.0)]);
    final inner = Rect.fromLTWH(
      side + 14,
      4 + 14,
      l.contentW - side * 2 - 28,
      l.bigCover,
    );
    _cover(
      canvas,
      Rect.fromLTWH(inner.left, inner.top, l.bigCover, l.bigCover),
      16,
      feed.cover,
      _k(0, f),
      f,
    );
    final x = inner.left + l.bigCover + 14;
    final maxW = inner.right - x;
    final titleStyle = _style(
      l.featuredTitle,
      _ink,
      weight: FontWeight.w700,
      kerning: -.3,
    );
    final eyebrow = textPainter(feed.eyebrow, _sEyebrow, maxLines: 1);
    final t1 = textPainter(feed.title[0], titleStyle, maxLines: 1);
    final t2 = textPainter(feed.title[1], titleStyle, maxLines: 1);
    final meta = textPainter(
      '${feed.show} · ${feed.minutes} min',
      _sMeta,
      maxLines: 1,
    );
    var y = inner.top;
    _line(
      canvas,
      f,
      .5,
      _D.eyebrowBar,
      10,
      _textBox(eyebrow, x, y, 16),
      eyebrow,
    );
    y += 16 + 3;
    final lineH = l.featuredTitle + 4;
    _line(canvas, f, 1, _D.titleABar, 15, _textBox(t1, x, y, lineH), t1);
    y += lineH + 3;
    _line(canvas, f, 1.5, _D.titleBBar, 15, _textBox(t2, x, y, lineH), t2);
    y += lineH + 3;
    _line(canvas, f, 2.2, _D.metaBar, 10, _textBox(meta, x, y, 17), meta);
    final play = textPainter('Play', _sPlay);
    final playW = math.min(maxW, 14 + 9.5 + 6 + play.width + 14);
    final playBox = Rect.fromLTWH(x, inner.bottom - 30, playW, 30);
    _line(
      canvas,
      f,
      3,
      _D.playBar,
      30,
      playBox,
      null,
      radius: 15,
      playLabel: play,
    );

    // Up next.
    final sectionTop = 4 + l.featuredH + l.sectionGap;
    final upNext = textPainter('Up next', _sUpNext);
    _text(canvas, upNext, _textBox(upNext, side, sectionTop, l.sectionH));
    final seeAll = textPainter('See all', _sSeeAll);
    _text(
      canvas,
      seeAll,
      _textBox(seeAll, l.contentW - side, sectionTop, l.sectionH, right: true),
    );

    // The rows.
    var rowTop = sectionTop + l.sectionH + 4;
    for (var r = 0; r < feed.episodes.length; r++) {
      final e = feed.episodes[r];
      final order = 4 + r * 2.0;
      final coverRect = Rect.fromLTWH(
        side,
        rowTop + (l.rowH - l.coverSize) / 2,
        l.coverSize,
        l.coverSize,
      );
      _cover(canvas, coverRect, 12, e.cover, _k(order, f), f);
      final tx = side + l.coverSize + 12;
      final day = textPainter(e.day, _sDay);
      final dayBox = _textBox(
        day,
        l.contentW - side,
        rowTop + (l.rowH - 17) / 2,
        17,
        right: true,
      );
      final textW = dayBox.left - 10 - tx;
      final title = textPainter(e.title, _sRowTitle, maxLines: 1);
      final titleP = title.width > textW
          ? textPainter(e.title, _sRowTitle, maxLines: 1, width: textW)
          : title;
      final metaP = textPainter(
        '${e.show} · ${e.minutes} min',
        _sMeta,
        maxLines: 1,
      );
      final textTop = rowTop + (l.rowH - 41) / 2;
      _line(
        canvas,
        f,
        order + .5,
        _D.rowTitleBars[r],
        12,
        _textBox(titleP, tx, textTop, 21),
        titleP,
      );
      _line(
        canvas,
        f,
        order + 1,
        _D.rowMetaBars[r],
        9,
        _textBox(metaP, tx, textTop + 24, 17),
        metaP,
      );
      _line(canvas, f, order + .5, _D.dayBar, 9, dayBox, day, trailing: true);
      if (r < feed.episodes.length - 1) {
        canvas.drawRect(
          Rect.fromLTWH(
            tx,
            rowTop + l.rowH - 1 / 3,
            l.contentW - side - tx,
            1 / 3,
          ),
          _paint..color = _hair,
        );
      }
      rowTop += l.rowH;
    }
  }

  /// One line of content and its bar: [box] is the content's frame in list coordinates.
  void _line(
    Canvas canvas,
    ScrFrame f,
    double order,
    double placeholder,
    double barHeight,
    Rect box,
    TextPainter? text, {
    double? radius,
    bool trailing = false,
    TextPainter? playLabel,
  }) {
    final k = _k(order, f);
    if (k < 1) {
      final contentW = box.width > 0 ? box.width : placeholder;
      final width = math.max(
        barHeight,
        placeholder + (contentW - placeholder) * _M.barMorph(k),
      );
      final barLeft = trailing ? box.left + contentW - width : box.left;
      final bar = Rect.fromLTWH(
        barLeft,
        box.center.dy - barHeight / 2,
        width,
        barHeight,
      );
      final shape = RRect.fromRectAndRadius(
        bar,
        Radius.circular(radius ?? barHeight / 2),
      );
      final bloom = _M.barBloom(k);
      paintGroup(canvas, bar.inflate(barHeight), _M.barAlpha(k), () {
        canvas
          ..save()
          ..translate(0, bar.center.dy)
          ..scale(1, bloom)
          ..translate(0, -bar.center.dy)
          ..drawRRect(shape, _paint..color = _barColor);
        final shimmer = _M.shimmerAlpha(k, f.sinceHide);
        if (shimmer > 0) {
          final bandLeft =
              _M.shimmerX(f.sinceHide, layout.span) -
              _M.slant * box.center.dy -
              _M.band / 2;
          canvas
            ..clipRRect(shape)
            ..translate(bandLeft + _M.band / 2, 0)
            ..drawRect(
              Rect.fromLTWH(-_M.band / 2, bar.top, _M.band, bar.height),
              _band
                ..shader = _bandShader
                ..color = Color.fromRGBO(0, 0, 0, shimmer),
            );
        }
        canvas.restore();
      });
    }
    final alpha = _M.contentAlpha(k);
    if (alpha <= .001) return;
    paintGroup(canvas, box.inflate(2), alpha, () {
      if (playLabel != null) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(15)),
          _paint..color = _ink,
        );
        scrPlay(canvas, Offset(box.left + 14 + 4.75, box.center.dy), _page);
        _text(
          canvas,
          playLabel,
          _textBox(playLabel, box.left + 14 + 9.5 + 6, box.top, box.height),
        );
      } else if (text != null) {
        _text(canvas, text, box);
      }
    });
  }

  /// A drawn cover under a placeholder that carries the same band and opens with a soft radial wipe.
  void _cover(
    Canvas canvas,
    Rect rect,
    double radius,
    ScrCover spec,
    double k,
    ScrFrame f,
  ) {
    final s = rect.width;
    canvas
      ..save()
      ..clipRSuperellipse(
        RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
      )
      ..drawRect(rect, _paint..color = _block);
    final p = _M.wipe(k) * (1 + _M.wipeSoft);
    if (p > 0) {
      final open = _M.clamp01(p - _M.wipeSoft);
      canvas
        ..save()
        ..translate(rect.left, rect.top);
      if (open * .75 >= .7072) {
        canvas.drawPicture(scrCoverArt(spec, s));
      } else {
        final local = Rect.fromLTWH(0, 0, s, s);
        canvas
          ..saveLayer(local, Paint())
          ..drawPicture(scrCoverArt(spec, s))
          ..drawRect(
            local,
            _mask
              ..shader = ui.Gradient.radial(
                Offset(s / 2, s / 2),
                s * .75,
                const [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0x00FFFFFF),
                  Color(0x00FFFFFF),
                ],
                [0, open, math.max(open + 1e-4, _M.clamp01(p)), 1],
              ),
          )
          ..restore();
      }
      canvas.restore();
    }
    final shimmer = _M.shimmerAlpha(k, f.sinceHide);
    if (shimmer > 0) {
      // The band's shear, in the cover's own coordinates (origin = its place in the list).
      _matrix
        ..fillRange(0, 16, 0)
        ..[0] = 1
        ..[4] = -math.tan(_M.slant)
        ..[5] = 1
        ..[10] = 1
        ..[12] =
            _M.shimmerX(f.sinceHide, layout.span) -
            _M.slant * rect.top -
            rect.left
        ..[15] = 1;
      canvas
        ..translate(rect.left, rect.top)
        ..transform(_matrix)
        ..drawRect(
          Rect.fromLTWH(-_M.band / 2, 0, _M.band, s),
          _band
            ..shader = _bandShader
            ..color = Color.fromRGBO(0, 0, 0, shimmer),
        );
    }
    canvas.restore();
  }

  /// A filled shape with SwiftUI's inner top light and drop shadows `(opacity, radius, y)`.
  static void _raisedShape(
    Canvas canvas,
    RSuperellipse shape,
    Color fill,
    double light,
    List<(double, double, double)> shadows,
  ) {
    final path = Path()..addRSuperellipse(shape);
    for (final (opacity, r, dy) in shadows) {
      canvas.drawPath(
        path.shift(Offset(0, dy)),
        _shadow
          ..color = Color.fromRGBO(0, 0, 0, opacity)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r / 2),
      );
    }
    canvas
      ..drawPath(path, _paint..color = fill)
      ..save()
      ..clipPath(path)
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addPath(path, Offset.zero)
          ..addPath(path, const Offset(0, 1)),
        _paint..color = rgb(0xfff0dc, light),
      )
      ..restore();
  }

  /// Header, mini player and tab bar: nothing in them moves.
  static void _drawChrome(Canvas canvas, ScrLayout l) {
    const side = ScrLayout.side;
    // Header.
    final headerTop = l.top + l.headerH - (18 + l.titleSize + 5);
    final evening = textPainter('Tuesday evening', _sMute14);
    _text(canvas, evening, _textBox(evening, side, headerTop, 18));
    final title = textPainter(
      'Listen now',
      _style(l.titleSize, _ink, weight: FontWeight.w700, kerning: -.5),
    );
    _text(
      canvas,
      title,
      _textBox(title, side, headerTop + 18, l.titleSize + 5),
    );
    final avatar = Rect.fromLTWH(
      l.contentW - side - 36,
      l.top + l.headerH - 3 - 36,
      36,
      36,
    );
    canvas.drawOval(
      avatar,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(avatar.left + 3.6, avatar.top),
          Offset(avatar.left + 32.4, avatar.bottom),
          [rgb(0xf3a25c), rgb(0xd9653a), rgb(0x8a3a3f)],
          [0, .5, 1],
        ),
    );
    final mr = textPainter('MR', _sAvatar);
    mr.paint(canvas, avatar.center - Offset(mr.width / 2, mr.height / 2));

    // Mini player.
    final mini = Rect.fromLTWH(
      side,
      l.screen.height - l.miniBottom - l.miniH,
      l.w,
      l.miniH,
    );
    final shape = RSuperellipse.fromRectAndRadius(
      mini,
      const Radius.circular(18),
    );
    _raisedShape(canvas, shape, _raised, .08, [
      (.4, 2.0, 2.0),
      (.38, 15.0, 16.0),
    ]);
    canvas
      ..save()
      ..clipRSuperellipse(shape)
      ..drawRect(
        Rect.fromLTWH(mini.left, mini.bottom - 2, mini.width, 2),
        Paint()..color = rgb(0xf5e8d6, .08),
      )
      ..drawRect(
        Rect.fromLTWH(mini.left, mini.bottom - 2, mini.width * .38, 2),
        Paint()..color = _ember,
      )
      ..restore();
    final art = l.miniH - 16;
    final artRect = Rect.fromLTWH(mini.left + 8, mini.top + 8, art, art);
    canvas
      ..save()
      ..clipRSuperellipse(
        RSuperellipse.fromRectAndRadius(artRect, const Radius.circular(10)),
      )
      ..translate(artRect.left, artRect.top)
      ..drawPicture(scrCoverArt(_D.nowPlaying, art))
      ..restore();
    final tx = artRect.right + 10;
    final textW = mini.right - 8 - 24 - 10 - tx;
    final a = textPainter(
      'Night Swim Radio',
      _sMiniTitle,
      maxLines: 1,
      width: textW,
    );
    final b = textPainter(
      'Low Tide Hours · 12:08 left',
      _sMiniSub,
      maxLines: 1,
      width: textW,
    );
    final top = mini.center.dy - (a.height + 1 + b.height) / 2;
    a.paint(canvas, Offset(tx, top));
    b.paint(canvas, Offset(tx, top + a.height + 1));
    scrPause(canvas, Offset(mini.right - 8 - 12, mini.center.dy), _ink);

    // Tab bar.
    final tabTop = l.screen.height - l.tabH;
    canvas
      ..drawRect(
        Rect.fromLTWH(0, tabTop, l.contentW, l.tabH),
        Paint()..color = rgb(0x191511),
      )
      ..drawRect(
        Rect.fromLTWH(0, tabTop, l.contentW, 1 / 3),
        Paint()..color = _hair,
      );
    const labels = ['Home', 'Search', 'Library', 'Downloads'];
    final colW = l.contentW / labels.length;
    for (var i = 0; i < labels.length; i++) {
      final cx = colW * (i + .5);
      scrTab(canvas, i, Offset(cx, tabTop + 7 + 11), i == 0 ? _ember : _faint);
      final label = textPainter(labels[i], i == 0 ? _sTabOn : _sTab);
      label.paint(canvas, Offset(cx - label.width / 2, tabTop + 7 + 22 + 3));
    }
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.layout != layout || old.state != state;
}
