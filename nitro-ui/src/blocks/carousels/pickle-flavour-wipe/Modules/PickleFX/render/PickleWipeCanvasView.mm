#import "PickleWipeCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <algorithm>
#include <array>
#include <cstdint>

#include "tgfx/core/Font.h"
#include "tgfx/core/Image.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/PictureRecorder.h"
#include "tgfx/core/Rect.h"
#include "tgfx/core/SamplingOptions.h"
#include "tgfx/platform/apple/CTTypeface.h"

namespace {

constexpr double WIDTH = 393;
constexpr double LOOP = 10;
constexpr int PAGES = 4;
constexpr double JAR_H = 272;
constexpr double TRIO_H = 140;
constexpr double TRIO_GAP = 118;
constexpr uint32_t CREAM = 0xfff4e0;
constexpr uint32_t GOLD = 0xffc93c;
constexpr uint32_t LEAF_LIGHT = 0x6bbf4a;
constexpr uint32_t LEAF_DARK = 0x2e7a2c;
constexpr uint32_t WHITE = 0xffffff;
constexpr uint32_t BLACK = 0x000000;
constexpr double PI = 3.14159265358979323846;

static double clamp(double v, double lo, double hi) {
  return std::min(std::max(v, lo), hi);
}

static double seg(double t, double a, double b) {
  return clamp((t - a) / (b - a), 0, 1);
}

static double easeOutCubic(double x) {
  return 1 - std::pow(1 - x, 3);
}

static double springDecay(double tau, double damping, double response) {
  if (tau <= 0) return 1;
  const double w = (2 * PI) / response;
  const double wd = w * std::sqrt(1 - damping * damping);
  return std::exp(-damping * w * tau) *
         (std::cos(wd * tau) + ((damping * w) / wd) * std::sin(wd * tau));
}

static double springStep(double tau, double damping, double response) {
  return tau <= 0 ? 0 : 1 - springDecay(tau, damping, response);
}

static double hash(double x) {
  const double s = std::sin(x * 12.9898 + 78.233) * 43758.5453;
  return s - std::floor(s);
}

static double wave(double t, double k, double phase) {
  return std::sin((2 * PI * k * t) / LOOP + phase);
}

static double jarIn(double age) {
  return springStep(age - 0.22, 0.62, 0.6);
}

static double ingredientIn(double age, int i) {
  return springStep(age - 0.45 - 0.07 * i, 0.55, 0.5);
}

static double titleIn(double age) {
  return springStep(age - 0.5, 0.75, 0.45);
}

static double titleSpeed(double age) {
  return (titleIn(age) - titleIn(age - 1.0 / 60)) * 60;
}

static double copyIn(double age) {
  return easeOutCubic(seg(age, 0.85, 1.2));
}

static double trioJarIn(double age, int j) {
  return springStep(age - 0.22 - 0.09 * j, 0.62, 0.6);
}

struct Scene {
  int from = 0;
  double fromAge = 4;
  int to = 0;
  double toAge = 4;
  double reveal = 0;
  double dir = 1;
  double fade = -1;
};

struct Item {
  int food;
  double x, y, w, turn;
  bool flip = false;
};

struct Leaf {
  double x, y, len, turn;
};

struct Page {
  const char *title, *subtitle, *line, *price, *weight, *cta;
  uint32_t top, mid, low, cut;
  int jar;
  const char *pickle;
  std::vector<Item> items;
  std::vector<Leaf> leaves;
};

const std::array<Page, PAGES> PAGE_LIST = {{
    {"Mango", "Mixed Pickle", "Green mango, carrot & lime in mustard oil", "$6.90",
     "350 g jar", "Add to basket", 0x8a3bc4, 0x6e22a8, 0x4e1588, 0xd2a6f5, 0,
     "MIXED PICKLE", {{0, -118, 40, 172, -18}, {1, 124, 72, 146, 8}},
     {{-150, -46, 34, -38}, {146, -30, 30, 42}, {-46, 150, 28, 196}}},
    {"Lime", "Chilli Pickle", "Sun-cured lime & green chilli, nice and sharp", "$6.50",
     "350 g jar", "Add to basket", 0xea3b4c, 0xd21f35, 0xa3112b, 0xffb0b8, 1,
     "CHILLI PICKLE", {{1, -122, 66, 154, -10}, {0, 120, 38, 164, 18, true}},
     {{-146, -40, 32, -30}, {150, -44, 34, 50}, {58, 152, 26, 160}}},
    {"Garlic", "Whole Clove Pickle", "Slow-pickled cloves with red chilli & fennel", "$7.20",
     "350 g jar", "Add to basket", 0x5daae8, 0x3d8fd6, 0x2869b3, 0xbfe2ff, 2,
     "GARLIC PICKLE", {{2, -120, 68, 156, -8}, {2, 128, 88, 108, 20, true}},
     {{-148, -36, 30, -42}, {144, -26, 32, 36}, {-60, 152, 26, 200}}},
    {"Trio", "Tasting Box", "Order your favourites now!", "$18.50", "3 × 350 g",
     "Add the box", 0x35a36b, 0x1f8050, 0x125f3a, 0xa5ebc4, -1, "",
     {{0, -112, 156, 150, -22}, {1, 18, 178, 100, 12}, {2, 132, 156, 100, -10}},
     {{-156, -120, 30, -30}, {158, -108, 28, 60}, {-40, 96, 24, 170}}},
}};

struct Layout {
  double height = 0, top = 0, barY = 0, titleY = 0, jarY = 0;
  double ctaTop = 0, lineY = 0, dotsY = 0;
};

static Layout makeLayout(double height, double top, double bottom) {
  const double ctaTop = height - bottom - 16 - 56;
  return {height, top, top + 26, top + 150, top + 366, ctaTop, ctaTop - 64, ctaTop - 30};
}

static tgfx::Color skColor(uint32_t hex, double alpha = 1) {
  return {((hex >> 16) & 0xff) / 255.f, ((hex >> 8) & 0xff) / 255.f,
          (hex & 0xff) / 255.f, (float)clamp(alpha, 0, 1)};
}

// Convert at the API boundary; integer overloads would truncate design coordinates.
static tgfx::Point point(double x, double y) {
  return tgfx::Point::Make((float)x, (float)y);
}

static tgfx::Rect rect(double x, double y, double w, double h) {
  return tgfx::Rect::MakeXYWH((float)x, (float)y, (float)w, (float)h);
}

static tgfx::Paint freshPaint() {
  tgfx::Paint paint;
  paint.setAntiAlias(true);
  return paint;
}

struct Fonts {
  tgfx::Font title, mark, labelMark, labelSerif, labelSmall, sub, line, lineBold, price, weight, cta;
};

static tgfx::Font sans(double size, UIFontWeight weight) {
  UIFont *font = [UIFont systemFontOfSize:size weight:weight];
  return tgfx::Font(tgfx::CTTypeface::MakeFromCTFont((__bridge CTFontRef)font), (float)size);
}

static Fonts makeFonts() {
  UIFont *heavyFont = [UIFont fontWithName:@"AvenirNext-Heavy" size:92];
  UIFont *serifFont = [UIFont fontWithName:@"Georgia-BoldItalic" size:23];
  auto heavy = tgfx::CTTypeface::MakeFromCTFont((__bridge CTFontRef)heavyFont);
  auto serif = tgfx::CTTypeface::MakeFromCTFont((__bridge CTFontRef)serifFont);
  return {tgfx::Font(heavy, 92), tgfx::Font(heavy, 24), tgfx::Font(heavy, 13),
          tgfx::Font(serif, 23), sans(6.5, UIFontWeightBold), sans(15, UIFontWeightSemibold),
          sans(15, UIFontWeightMedium), sans(21, UIFontWeightBold), sans(26, UIFontWeightBold),
          sans(12, UIFontWeightMedium), sans(16, UIFontWeightSemibold)};
}

static std::vector<tgfx::GlyphID> glyphs(const tgfx::Font &font, const char *s) {
  NSString *text = [NSString stringWithUTF8String:s];
  std::vector<tgfx::GlyphID> ids;
  ids.reserve(text.length);
  for (NSUInteger i = 0; i < text.length; i++) {
    ids.push_back(font.getGlyphID((tgfx::Unichar)[text characterAtIndex:i]));
  }
  return ids;
}

static double textWidth(const tgfx::Font &font, const char *s, double tracking) {
  const auto ids = glyphs(font, s);
  double total = 0;
  for (size_t i = 0; i < ids.size(); i++) {
    total += font.getAdvance(ids[i]) + (i < ids.size() - 1 ? tracking : 0);
  }
  return total;
}

static void drawText(tgfx::Canvas *c, const tgfx::Font &font, const char *s, double x,
                     double cy, uint32_t hex, double alpha, double tracking, double align) {
  auto paint = freshPaint();
  paint.setColor(skColor(hex, alpha));
  const auto ids = glyphs(font, s);
  double total = 0;
  for (size_t i = 0; i < ids.size(); i++) {
    total += font.getAdvance(ids[i]) + (i < ids.size() - 1 ? tracking : 0);
  }
  const auto m = font.getMetrics();
  const double baseline = cy - ((double)m.ascent + m.descent) / 2;
  double pen = x - total * align;
  std::vector<tgfx::Point> positions;
  positions.reserve(ids.size());
  for (auto id : ids) {
    positions.push_back(point(pen, baseline));
    pen += font.getAdvance(id) + tracking;
  }
  c->drawGlyphs(ids.data(), positions.data(), ids.size(), font, paint);
}

static void drawImage(tgfx::Canvas *c, const std::shared_ptr<tgfx::Image> &img, double x,
                      double y, double w, double h, double alpha) {
  auto paint = freshPaint();
  paint.setAlpha((float)alpha);
  c->drawImageRect(img, rect(0, 0, img->width(), img->height()), rect(x, y, w, h),
                   tgfx::SamplingOptions(tgfx::FilterMode::Linear, tgfx::MipmapMode::Linear), &paint);
}

struct JarArt {
  std::shared_ptr<tgfx::Picture> picture;
  double aspect = 0;
};

static JarArt makeJar(const std::shared_ptr<tgfx::Image> &jar, int index, const Fonts &fonts) {
  const double aspect = (double)jar->width() / jar->height();
  const double h = JAR_H;
  const double w = h * aspect;
  // tgfx records intrinsic bounds instead of accepting a Skia recording cull rect.
  tgfx::PictureRecorder recorder;
  auto *c = recorder.beginRecording();
  drawImage(c, jar, 0, 0, w, h, 1);
  const auto &page = PAGE_LIST[index];
  const double labelCentre[] = {0.597, 0.558, 0.625};
  const double cx = w / 2;
  const double cy = h * labelCentre[index];
  drawText(c, fonts.labelMark, "jarful", cx, cy - 23, CREAM, 1, 0, 0.5);
  auto rule = freshPaint();
  rule.setStyle(tgfx::PaintStyle::Stroke);
  rule.setStrokeWidth(0.8);
  rule.setColor(skColor(GOLD, 0.9));
  c->drawLine(cx - 16, cy - 12, cx + 16, cy - 12, rule);
  drawText(c, fonts.labelSerif, page.title, cx, cy + 5, CREAM, 1, 0, 0.5);
  drawText(c, fonts.labelSmall, page.pickle, cx, cy + 25, GOLD, 1, 1.6, 0.5);
  return {recorder.finishRecordingAsPicture(), aspect};
}

static std::shared_ptr<tgfx::Picture> makePattern() {
  tgfx::PictureRecorder recorder;
  auto *c = recorder.beginRecording();
  tgfx::Path leafPath;
  leafPath.moveTo(-15, 0);
  leafPath.quadTo(0, -13, 15, 0);
  leafPath.quadTo(0, 13, -15, 0);
  leafPath.close();
  tgfx::Path arc;
  arc.addArc(rect(-14, -14, 28, 28), (-2.2 * 180) / PI, (1.7 * 180) / PI);
  const double step = 58;
  for (int row = 0; row < 18; row++) {
    for (int col = 0; col < 8; col++) {
      const double seed = row * 31 + col * 7 + 0.5;
      const double x = col * step + (row % 2 == 0 ? 0 : step / 2) + (hash(seed) - 0.5) * 22;
      const double y = row * step + (hash(seed + 1.3) - 0.5) * 22;
      const double turn = hash(seed + 2.1) * 360;
      const bool light = hash(seed + 3.7) > 0.62;
      auto p = freshPaint();
      p.setColor(light ? skColor(WHITE, 0.07) : skColor(BLACK, 0.085));
      c->save();
      c->translate(x, y);
      c->rotate(turn, 0, 0);
      if (hash(seed + 5.9) > 0.5) {
        c->drawPath(leafPath, p);
      } else {
        p.setStyle(tgfx::PaintStyle::Stroke);
        p.setStrokeWidth(8);
        p.setLineCap(tgfx::LineCap::Round);
        c->drawPath(arc, p);
      }
      c->restore();
    }
  }
  return recorder.finishRecordingAsPicture();
}

static std::array<std::shared_ptr<tgfx::Picture>, PAGES> makeBackdrops(const Layout &l) {
  std::array<std::shared_ptr<tgfx::Picture>, PAGES> out;
  for (int i = 0; i < PAGES; i++) {
    const auto &page = PAGE_LIST[i];
    tgfx::PictureRecorder recorder;
    auto *c = recorder.beginRecording();
    auto p = freshPaint();
    p.setShader(tgfx::Shader::MakeLinearGradient(
        point(0, 0), point(0, l.height),
        {skColor(page.top), skColor(page.mid), skColor(page.low)}, {0, 0.46, 1}));
    c->drawRect(rect(-2, -2, WIDTH + 4, l.height + 4), p);
    out[i] = recorder.finishRecordingAsPicture();
  }
  return out;
}

static std::array<std::shared_ptr<tgfx::Picture>, PAGES> makeCtas(const Layout &l, const Fonts &fonts) {
  std::array<std::shared_ptr<tgfx::Picture>, PAGES> out;
  for (int i = 0; i < PAGES; i++) {
    const auto &page = PAGE_LIST[i];
    tgfx::PictureRecorder recorder;
    auto *c = recorder.beginRecording();
    drawText(c, fonts.price, page.price, 24, l.ctaTop + 19, WHITE, 1, 0, 0);
    drawText(c, fonts.weight, page.weight, 24, l.ctaTop + 43, CREAM, 0.72, 0, 0);
    auto p = freshPaint();
    p.setColor(skColor(BLACK, 0.14));
    c->drawRoundRect(rect(179, l.ctaTop + 3, 190, 56), 28, 28, p);
    p = freshPaint();
    p.setColor(skColor(CREAM));
    c->drawRoundRect(rect(179, l.ctaTop, 190, 56), 28, 28, p);
    drawText(c, fonts.cta, page.cta, 274, l.ctaTop + 28, page.low, 1, 0, 0.5);
    out[i] = recorder.finishRecordingAsPicture();
  }
  return out;
}

struct Art {
  std::array<JarArt, 3> jars;
  std::array<std::shared_ptr<tgfx::Image>, 3> foods;
  std::shared_ptr<tgfx::Picture> pattern;
  std::array<std::shared_ptr<tgfx::Picture>, PAGES> backdrops, ctas;
  Fonts fonts;
};

static void drawShadow(tgfx::Canvas *c, double x, double y, double w, double h, double alpha) {
  if (alpha <= 0.005) return;
  c->save();
  c->translate(x, y);
  c->scale(1, h / w);
  auto p = freshPaint();
  p.setShader(tgfx::Shader::MakeRadialGradient(
      point(0, 0), w / 2, {skColor(BLACK, alpha), skColor(BLACK, 0)}, {0, 1}));
  c->drawCircle(0, 0, w / 2, p);
  c->restore();
}

static void drawItem(tgfx::Canvas *c, const Art &art, const Item &it, int i, double jx,
                     double jy, double age, double a) {
  const double v = ingredientIn(age, i);
  if (v <= 0.001) return;
  const auto &img = art.foods[it.food];
  if (!img) return;
  const double h = (it.w * img->height()) / img->width();
  const double x = jx + it.x * v;
  const double y = jy + it.y * v + 5 * wave(a, 5, 1.3 + i * 2.1);
  const double turn = it.turn - 30 * (1 - v) + 3 * wave(a, 4, i * 1.7);
  const double scale = 0.2 + 0.8 * v;
  c->save();
  c->translate(x, y);
  c->rotate(turn, 0, 0);
  c->scale(it.flip ? -scale : scale, scale);
  drawImage(c, img, -it.w / 2, -h / 2, it.w, h, clamp(v * 3, 0, 1));
  c->restore();
}

static void drawLeaf(tgfx::Canvas *c, const Leaf &lf, int i, double jx, double jy,
                     double age, double a) {
  const double v = ingredientIn(age, i + 2);
  if (v <= 0.001) return;
  const double alpha = clamp(v * 3, 0, 1);
  c->save();
  c->translate(jx + lf.x * v, jy + lf.y * v + 6 * wave(a, 5, 2.4 + i * 1.9));
  c->rotate(lf.turn + 40 * (1 - v) + 8 * wave(a, 3, i * 2.3), 0, 0);
  const double s = lf.len * (0.3 + 0.7 * v);
  tgfx::Path path;
  path.moveTo(-s / 2, 0);
  path.quadTo(-s * 0.05, -s * 0.46, s / 2, 0);
  path.quadTo(s * 0.05, s * 0.4, -s / 2, 0);
  path.close();
  auto p = freshPaint();
  p.setShader(tgfx::Shader::MakeLinearGradient(
      point(0, -s * 0.25), point(0, s * 0.2),
      {skColor(LEAF_LIGHT), skColor(LEAF_DARK)}, {0, 1}));
  p.setAlpha(alpha);
  c->drawPath(path, p);
  tgfx::Path rib;
  rib.moveTo(-s * 0.45, 0);
  rib.quadTo(0, -s * 0.08, s * 0.42, -s * 0.02);
  auto rp = freshPaint();
  rp.setStyle(tgfx::PaintStyle::Stroke);
  rp.setStrokeWidth(0.9);
  rp.setColor(skColor(0x1f5a1e, 0.55 * alpha));
  c->drawPath(rib, rp);
  c->restore();
}

static void drawTitle(tgfx::Canvas *c, const Layout &l, const Fonts &fonts,
                      const Page &page, double age) {
  const double v = titleIn(age);
  const double width = textWidth(fonts.title, page.title, 0);
  const double fit = std::min(1.0, 330 / std::max(width, 1.0));
  const double speed = titleSpeed(age) * 300;
  c->save();
  c->translate(196 - 300 * (1 - v), l.titleY);
  c->rotate(-7, 0, 0);
  c->save();
  c->scale(fit, fit);
  drawText(c, fonts.title, page.title, 0, 4, BLACK, 0.16 * clamp(v * 2, 0, 1), 0, 0.5);
  if (speed > 40) {
    const double ghosts[] = {0.32, 0.2, 0.12, 0.06};
    for (int k = 1; k <= 4; k++) {
      drawText(c, fonts.title, page.title, (-speed * 0.011 * k) / fit, 0, WHITE,
               ghosts[k - 1] * clamp(speed / 600, 0, 1), 0, 0.5);
    }
  }
  drawText(c, fonts.title, page.title, 0, 0, WHITE, 1, 0, 0.5);
  c->restore();
  const double copy = copyIn(age);
  if (copy > 0.001) {
    drawText(c, fonts.sub, page.subtitle, (width * fit) / 2 - 4,
             60 * fit + 8 * (1 - copy), CREAM, 0.92 * copy, 0, 1);
  }
  c->restore();
}

static void drawLine(tgfx::Canvas *c, const Layout &l, const Fonts &fonts,
                     const Page &page, double age) {
  const double copy = copyIn(age);
  if (copy <= 0.001) return;
  const double y = l.lineY + 10 * (1 - copy);
  if (page.jar < 0) {
    const char *a = "Order your ";
    const char *b = "favourites";
    const char *e = " now!";
    const double wa = textWidth(fonts.lineBold, a, 0);
    const double wb = textWidth(fonts.lineBold, b, 0);
    const double we = textWidth(fonts.lineBold, e, 0);
    double x = 196 - (wa + wb + we) / 2;
    drawText(c, fonts.lineBold, a, x, y, WHITE, copy, 0, 0);
    x += wa;
    drawText(c, fonts.lineBold, b, x, y, GOLD, copy, 0, 0);
    x += wb;
    drawText(c, fonts.lineBold, e, x, y, WHITE, copy, 0, 0);
  } else {
    drawText(c, fonts.line, page.line, 196, y, CREAM, 0.88 * copy, 0, 0.5);
  }
}

static void drawPage(tgfx::Canvas *c, const Layout &l, const Art &art, int index,
                     double age, double push, double bgPush, double a, double alpha) {
  if (alpha <= 0.001) return;
  const auto &page = PAGE_LIST[index];
  const bool layered = alpha < 0.999;
  if (layered) c->saveLayerAlpha(alpha);
  c->drawPicture(art.backdrops[index]);
  c->save();
  c->translate(-24 + bgPush, 0);
  c->drawPicture(art.pattern);
  c->restore();
  const double gx = 196 + push;
  const double gy = l.jarY - 10;
  auto glow = freshPaint();
  glow.setShader(tgfx::Shader::MakeRadialGradient(
      point(gx, gy), 230, {skColor(WHITE, 0.17), skColor(WHITE, 0)}, {0, 1}));
  c->drawCircle(gx, gy, 230, glow);

  c->save();
  c->translate(push, 0);
  const double jx = 196;
  const double jy = l.jarY;
  if (page.jar >= 0) {
    for (size_t i = 0; i < page.items.size(); i++) {
      drawItem(c, art, page.items[i], (int)i, jx, jy, age, a);
    }
    const auto &jar = art.jars[page.jar];
    if (jar.picture) {
      const double v = jarIn(age);
      const double dy = 300 * (1 - v) + 3 * wave(a, 5, 0.4);
      const double turn = -6 + 20 * (1 - v) + 0.8 * wave(a, 4, 1.1);
      const double scale = 0.9 + 0.1 * v;
      const double w = JAR_H * jar.aspect;
      drawShadow(c, jx + 10, jy + JAR_H * 0.43 + dy, 230, 66, 0.3 * clamp(v, 0, 1));
      c->save();
      c->translate(jx, jy + dy);
      c->rotate(turn, 0, 0);
      c->scale(scale, scale);
      c->translate(-w / 2, -JAR_H / 2);
      c->drawPicture(jar.picture);
      c->restore();
    }
  } else {
    for (size_t i = 0; i < page.items.size(); i++) {
      drawItem(c, art, page.items[i], (int)i, jx, jy, age, a);
    }
    const int order[] = {0, 2, 1};
    const int jarOf[] = {2, 1, 0};
    for (int n = 0; n < 3; n++) {
      const int j = order[n];
      const auto &jar = art.jars[jarOf[j]];
      if (!jar.picture) continue;
      const double v = trioJarIn(age, j);
      const double dx = (j - 1) * TRIO_GAP;
      const double dy = 260 * (1 - v) + 2.5 * wave(a, 5, j * 0.9);
      const double turn = (j - 1) * 4 + 16 * (1 - v);
      const double w = TRIO_H * jar.aspect;
      drawShadow(c, jx + dx + 6, jy - 14 + TRIO_H * 0.44 + dy,
                 140, 40, 0.28 * clamp(v, 0, 1));
      c->save();
      c->translate(jx + dx, jy - 14 + dy);
      c->rotate(turn, 0, 0);
      const double s = TRIO_H / JAR_H;
      c->scale(s, s);
      c->translate(-w / s / 2, -JAR_H / 2);
      c->drawPicture(jar.picture);
      c->restore();
    }
  }
  for (size_t i = 0; i < page.leaves.size(); i++) {
    drawLeaf(c, page.leaves[i], (int)i, jx, jy, age, a);
  }
  drawTitle(c, l, art.fonts, page, age);
  drawLine(c, l, art.fonts, page, age);
  c->drawPicture(art.ctas[index]);
  c->restore();
  if (layered) c->restore();
}

struct Edge {
  double topX, topY, bottomX, bottomY, nx, ny;
  tgfx::Path region;
};

static Edge edgeOf(const Layout &l, double r, double dir) {
  const double w = WIDTH;
  const double h = l.height;
  const double s = h / 2 / std::tan((64 * PI) / 180);
  const double travel = w + 2 * s + 48;
  const double ex = dir > 0 ? w + s + 24 - r * travel : -s - 24 + r * travel;
  const double topX = ex + s;
  const double topY = -2;
  const double bottomX = ex - s;
  const double bottomY = h + 2;
  const double len = std::hypot(2 * s, h);
  tgfx::Path b;
  if (dir > 0) {
    const double right = std::max(w, topX) + 60;
    b.moveTo(topX, topY);
    b.lineTo(right, topY);
    b.lineTo(right, bottomY);
    b.lineTo(bottomX, bottomY);
  } else {
    const double left = std::min(0.0, bottomX) - 60;
    b.moveTo(left, topY);
    b.lineTo(topX, topY);
    b.lineTo(bottomX, bottomY);
    b.lineTo(left, bottomY);
  }
  b.close();
  return {topX, topY, bottomX, bottomY, h / len, (2 * s) / len, b};
}

static void drawScene(tgfx::Canvas *c, const Layout &l, const Art &art,
                      const Scene &scene, double a) {
  const double r = scene.reveal;
  if (scene.fade >= 0) {
    drawPage(c, l, art, scene.from, scene.fromAge, 0, 0, a, 1);
    drawPage(c, l, art, scene.to, scene.toAge, 0, 0, a, scene.fade);
    return;
  }
  if (scene.from == scene.to || r <= 0) {
    drawPage(c, l, art, scene.from, scene.fromAge, 0, 0, a, 1);
    return;
  }
  const double dir = scene.dir;
  const double cr = clamp(r, 0, 1.2);
  drawPage(c, l, art, scene.from, scene.fromAge, -36 * dir * cr, -14 * dir * cr, a, 1);
  const auto e = edgeOf(l, r, dir);
  const double nx = e.nx * -dir;
  const double ny = e.ny * -dir;
  tgfx::Path shadow;
  shadow.moveTo(e.topX, e.topY);
  shadow.lineTo(e.bottomX, e.bottomY);
  shadow.lineTo(e.bottomX + nx * 30, e.bottomY + ny * 30);
  shadow.lineTo(e.topX + nx * 30, e.topY + ny * 30);
  shadow.close();
  const double midX = (e.topX + e.bottomX) / 2;
  const double midY = (e.topY + e.bottomY) / 2;
  auto p = freshPaint();
  p.setShader(tgfx::Shader::MakeLinearGradient(
      point(midX, midY), point(midX + nx * 30, midY + ny * 30),
      {skColor(BLACK, 0.26), skColor(BLACK, 0)}, {0, 1}));
  c->drawPath(shadow, p);

  c->save();
  c->clipPath(e.region, true);
  const double rest = 1 - clamp(r, 0, 1);
  drawPage(c, l, art, scene.to, scene.toAge, 24 * dir * rest, 14 * dir * rest, a, 1);
  p = freshPaint();
  p.setShader(tgfx::Shader::MakeLinearGradient(
      point(midX, midY), point(midX - nx * 46, midY - ny * 46),
      {skColor(WHITE, 0.16), skColor(WHITE, 0)}, {0, 1}));
  c->drawPath(e.region, p);
  c->restore();

  p = freshPaint();
  p.setStyle(tgfx::PaintStyle::Stroke);
  p.setStrokeWidth(3.2);
  p.setColor(skColor(PAGE_LIST[scene.to].cut));
  c->drawLine(e.topX, e.topY, e.bottomX, e.bottomY, p);
  p.setStrokeWidth(1);
  p.setColor(skColor(WHITE, 0.75));
  c->drawLine(e.topX, e.topY, e.bottomX, e.bottomY, p);
}

static std::shared_ptr<tgfx::Picture> makeBar(const Layout &l, const Fonts &fonts) {
  tgfx::PictureRecorder recorder;
  auto *c = recorder.beginRecording();
  const double y = l.barY;
  auto p = freshPaint();
  p.setColor(skColor(WHITE));
  for (int i = 0; i < 3; i++) {
    const double w = i == 1 ? 12 : 18;
    c->drawRoundRect(rect(24, y - 6.5 + i * 5.5, w, 2.2), 1.1, 1.1, p);
  }
  const double markW = textWidth(fonts.mark, "jarful", 0);
  drawText(c, fonts.mark, "jarful", 196 - 5, y, WHITE, 1, 0, 0.5);
  p = freshPaint();
  p.setColor(skColor(GOLD));
  c->drawCircle(196 - 5 + markW / 2 + 3 + 3.5, y + 6.5, 3.5, p);
  const double bx = 349;
  p = freshPaint();
  p.setColor(skColor(WHITE, 0.16));
  c->drawCircle(bx, y, 20, p);
  tgfx::Path bag;
  bag.addRoundRect(rect(bx - 7.5, y - 4, 15, 12.5), 2.5, 2.5);
  bag.moveTo(bx - 4, y - 4);
  bag.cubicTo(bx - 4, y - 10.5, bx + 4, y - 10.5, bx + 4, y - 4);
  p = freshPaint();
  p.setStyle(tgfx::PaintStyle::Stroke);
  p.setStrokeWidth(1.7);
  p.setLineCap(tgfx::LineCap::Round);
  p.setLineJoin(tgfx::LineJoin::Round);
  p.setColor(skColor(WHITE));
  c->drawPath(bag, p);
  return recorder.finishRecordingAsPicture();
}

static void drawDots(tgfx::Canvas *c, const Layout &l, const Scene &scene) {
  const double r = scene.fade >= 0 ? scene.fade : clamp(scene.reveal, 0, 1);
  const double gap = 16;
  const double wide = 22;
  const double total = (PAGES - 1) * gap + wide;
  double x = 196 - total / 2;
  for (int i = 0; i < PAGES; i++) {
    const double share = (i == scene.from ? 1 - r : 0) + (i == scene.to ? r : 0);
    const double w = 8 + (wide - 8) * share;
    auto p = freshPaint();
    p.setColor(skColor(WHITE, 0.4 + 0.55 * share));
    c->drawRoundRect(rect(x, l.dotsY - 4, w, 8), 4, 4, p);
    x += w + gap - 8;
  }
}

}  // namespace

@implementation PickleWipeCanvasView {
  Art _art;
  Layout _layout;
  Scene _scene;
  std::shared_ptr<tgfx::Picture> _bar;
  double _ambient;
  double _insetTop;
  double _insetBottom;
  CGSize _cachedSize;
  BOOL _layoutDirty;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.maxFrameRate = 120;
    _art.fonts = makeFonts();
    _art.pattern = makePattern();
    _layoutDirty = YES;
  }
  return self;
}

- (void)setJarPaths:(NSArray<NSString *> *)jars foodPaths:(NSArray<NSString *> *)foods {
  for (NSUInteger i = 0; i < 3; i++) {
    auto jar = i < jars.count && jars[i].length > 0
        ? tgfx::Image::MakeFromFile(jars[i].UTF8String) : nullptr;
    _art.jars[i] = jar ? makeJar(jar, (int)i, _art.fonts) : JarArt{};
    _art.foods[i] = i < foods.count && foods[i].length > 0
        ? tgfx::Image::MakeFromFile(foods[i].UTF8String) : nullptr;
  }
  [self wake];
}

- (void)setInsetsTop:(double)top bottom:(double)bottom {
  if (_insetTop != top || _insetBottom != bottom) _layoutDirty = YES;
  _insetTop = top;
  _insetBottom = bottom;
  [self wake];
}

- (void)setScene:(const double *)values count:(NSInteger)count {
  if (values == nullptr || count < 8) return;
  for (NSInteger i = 0; i < 8; i++) {
    if (!std::isfinite(values[i])) return;
  }
  if (values[0] < 0 || values[0] >= PAGES || values[0] != std::floor(values[0]) ||
      values[2] < 0 || values[2] >= PAGES || values[2] != std::floor(values[2])) return;
  _scene = {(int)values[0], values[1], (int)values[2], values[3], values[4], values[5], values[6]};
  _ambient = values[7];
  [self wake];
}

- (BOOL)step:(float)dt {
  return NO;
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  if (size.width <= 0 || size.height <= 0) return;
  const double k = size.width / WIDTH;
  if (_layoutDirty || !CGSizeEqualToSize(size, _cachedSize)) {
    _layout = makeLayout(size.height / k, _insetTop / k, _insetBottom / k);
    _art.backdrops = makeBackdrops(_layout);
    _art.ctas = makeCtas(_layout, _art.fonts);
    _bar = makeBar(_layout, _art.fonts);
    _cachedSize = size;
    _layoutDirty = NO;
  }
  canvas->save();
  canvas->scale(k, k);
  drawScene(canvas, _layout, _art, _scene, _ambient);
  canvas->drawPicture(_bar);
  drawDots(canvas, _layout, _scene);
  canvas->restore();
}

@end
