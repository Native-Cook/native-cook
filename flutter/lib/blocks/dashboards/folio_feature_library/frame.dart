import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

/// Every animated number of one frame (FolioFeatureLibraryFrame.swift), evaluated at the engine's
/// clock. One instance, rewritten in place each frame.
class FflFrame {
  double time = 0, width = 393, height = 852, insetTop = 62, insetBottom = 34;
  bool reduced = false;

  // The app surface grows from the card.
  double appOpacity = 0, appTX = 0, appTY = 0, appSX = 1, appSY = 1;
  double appContentOpacity = 0, bridgeOpacity = 0, bridgeTX = 0;
  double bridgeTY = 0, bridgeScale = 1, detailOpacity = 1, detailTX = 0;
  double libraryTX = 0;

  // The library's header card contracts into a tile.
  double collapse = 0, headerWidth = 0, headerLeft = 0, headerHeight = 0;
  double headerTop = 0, headerRadius = 30, orbLeft = 0, orbTop = 0;
  double headerContentOpacity = 1, headerContentTY = 0, listShift = 0;

  // The loading placeholder's sweep and the loading lens.
  double shimmerX = -100, shimmerOpacity = .5;
  double shellOpacity = 1, greenOpacity = 0, iconOpacity = 0;
  double loaderTitleOpacity = 0;

  // The sheet and the notice.
  double sheetProgress = 0, noticeProgress = 0;

  void update(FflEngine e) {
    final t = e.clock, w = e.width, h = e.height;
    final r = e.reduced;
    time = t;
    width = w;
    height = h;
    insetTop = e.insetTop;
    insetBottom = e.insetBottom;
    reduced = r;

    final p = e.appProgress.value(t);
    final dp = e.detailProgress.value(t);
    final o = e.origin;
    final widthRatio = o.width / w, heightRatio = o.height / h;
    appOpacity = r ? p : interpolate(p, const [0, .025, 1], const [0, 1, 1]);
    appTX = r ? 0 : (o.left + o.width / 2 - w / 2) * (1 - p);
    appTY = r ? 0 : (o.top + o.height / 2 - h / 2) * (1 - p);
    appSX = r ? 1 : widthRatio + (1 - widthRatio) * p;
    appSY = r ? 1 : heightRatio + (1 - heightRatio) * p;
    appContentOpacity = r ? 1 : interpolate(p, const [.35, .75], const [0, 1]);
    bridgeOpacity = r
        ? 0
        : interpolate(p, const [0, .025, .18, .6, 1], const [0, 1, 1, 0, 0]);
    bridgeTX = (w / 2 - o.left - o.width / 2) * p;
    bridgeTY = (h / 2 - o.top - o.height / 2) * p;
    bridgeScale = 1 + p * .35;
    detailOpacity = r ? dp : 1;
    detailTX = r ? 0 : (1 - dp) * w;
    libraryTX = r ? 0 : -dp * w * .22;

    final headerValue = e.headerCollapse.value(t);
    final scrolled = clamp01(e.scrollY / 90);
    final value = headerValue > scrolled ? headerValue : scrolled;
    final k = r ? (value > .5 ? 1.0 : 0.0) : FflCurve.out.value(value);
    const tile = 76.0;
    final tileTop = e.insetTop - 6;
    final fullWidth = w - 20;
    final cardWidth = fullWidth + (tile - fullWidth) * k;
    collapse = value;
    headerWidth = cardWidth;
    headerLeft = (w - cardWidth) / 2;
    headerHeight = e.introHeight + (tile - e.introHeight) * k;
    headerTop = tileTop * k;
    headerRadius = 30 - 8 * k;
    orbLeft = (cardWidth - 60) / 2;
    orbTop = e.insetTop + 2 - tileTop * k;
    headerContentOpacity = 1 - clamp01(value * 2.6);
    headerContentTY = -14 * value;
    final shift = r
        ? (headerValue > .5 ? 1.0 : 0.0)
        : FflCurve.out.value(headerValue);
    listShift = -(e.introHeight - (tileTop + tile)) * shift;

    shimmerX = lerp(-100, 160, e.shimmerValue(t));
    shimmerOpacity = r ? 0 : .5;

    // The empty neutral lens turns green; the book then resolves in it.
    final seconds = e.loaderProgress(t) * 2.75;
    final bookAlpha = r
        ? 1.0
        : interpolate(
            seconds,
            const [1.4667, 1.5, 1.6, 1.75, 2],
            const [0, .1, .45, .85, 1],
          );
    final late = r || seconds >= 1.4;
    shellOpacity = late ? 0 : 1;
    greenOpacity = (r || seconds < 1.4) ? 0 : 1 - bookAlpha;
    iconOpacity = bookAlpha;
    loaderTitleOpacity = late ? 1 : 0;

    sheetProgress = e.sheet.value(t);
    noticeProgress = e.noticeFade.value(t);
  }
}
