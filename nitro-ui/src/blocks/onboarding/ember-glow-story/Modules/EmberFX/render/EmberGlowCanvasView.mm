#import "EmberGlowCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <vector>

#include "tgfx/core/Rect.h"

namespace {

// How far below the bottom edge a hot spot's middle sits, as a share of its vertical radius,
// and how far below the edge a tint runs on, so a surge leaves no gap under it.
constexpr float kHotBelow = 0.15f;
constexpr float kTintBelow = 80.f + 40.f;

struct Glow {
  std::vector<tgfx::Color> tint;
  std::vector<float> stops;
  std::vector<tgfx::Color> hot;
  std::vector<float> hotStops;
  float rx = 0.f;
  float ry = 0.f;
  bool ready = false;
};

std::vector<tgfx::Color> colors(NSArray<NSString *> *list) {
  std::vector<tgfx::Color> out;
  for (NSString *hex in list) out.push_back(tgfxview::parse(hex, tgfx::Color{0.f, 0.f, 0.f, 0.f}));
  return out;
}

std::vector<float> numbers(NSArray<NSNumber *> *list) {
  std::vector<float> out;
  for (NSNumber *n in list) out.push_back(n.floatValue);
  return out;
}

/// A hot spot: an ellipse of radii rx, ry around (x, y), lit by a radial falloff at `alpha`.
void drawSpot(tgfx::Canvas *canvas, const Glow &glow, float x, float y, float alpha) {
  if (alpha <= 0.f || glow.rx <= 0.f || glow.ry <= 0.f) return;
  canvas->save();
  canvas->translate(x, y);
  canvas->scale(1.f, glow.ry / glow.rx);
  tgfx::Paint paint;
  paint.setShader(tgfx::Shader::MakeRadialGradient(tgfx::Point::Make(0.f, 0.f), glow.rx, glow.hot, glow.hotStops));
  paint.setAlpha(std::min(1.f, alpha));
  canvas->drawCircle(0.f, 0.f, glow.rx, paint);
  canvas->restore();
}

}  // namespace

@implementation EmberGlowCanvasView {
  std::vector<Glow> _glows;
  Glow _spot;
  std::vector<double> _pose;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.maxFrameRate = 120;
  }
  return self;
}

- (void)setGlow:(NSInteger)index
           tint:(NSArray<NSString *> *)tint
          stops:(NSArray<NSNumber *> *)stops
            hot:(NSArray<NSString *> *)hot
       hotStops:(NSArray<NSNumber *> *)hotStops
             rx:(CGFloat)rx
             ry:(CGFloat)ry {
  if (index < 0) return;
  if ((NSInteger)_glows.size() <= index) _glows.resize(index + 1);
  Glow &glow = _glows[index];
  glow.tint = colors(tint);
  glow.stops = numbers(stops);
  glow.hot = colors(hot);
  glow.hotStops = numbers(hotStops);
  glow.rx = (float)rx;
  glow.ry = (float)ry;
  glow.ready = glow.tint.size() >= 2 && glow.tint.size() == glow.stops.size() && glow.hot.size() >= 2 &&
               glow.hot.size() == glow.hotStops.size();
  [self wake];
}

- (void)setSpotHot:(NSArray<NSString *> *)hot hotStops:(NSArray<NSNumber *> *)hotStops rx:(CGFloat)rx ry:(CGFloat)ry {
  _spot.hot = colors(hot);
  _spot.hotStops = numbers(hotStops);
  _spot.rx = (float)rx;
  _spot.ry = (float)ry;
  _spot.ready = _spot.hot.size() >= 2 && _spot.hot.size() == _spot.hotStops.size();
  [self wake];
}

- (void)setPose:(const double *)values count:(NSInteger)count {
  _pose.assign(values, values + count);
  [self wake];
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  const float w = (float)size.width;
  const float h = (float)size.height;
  const size_t count = _glows.size();
  if (_pose.size() < count * 5 + 3) return;

  for (size_t i = 0; i < count; i++) {
    const Glow &glow = _glows[i];
    const float opacity = (float)_pose[i * 5];
    if (!glow.ready || opacity <= 0.f) continue;
    const float lift = (float)_pose[i * 5 + 1];
    const float stretch = (float)_pose[i * 5 + 2];
    const float light = (float)_pose[i * 5 + 3];
    const float x = (float)_pose[i * 5 + 4];

    // The tint and its hot spot fade together, as one group.
    const bool layered = opacity < 1.f;
    if (layered) canvas->saveLayerAlpha(opacity);
    else canvas->save();
    // Stretched from the bottom edge, and lifted.
    canvas->translate(0.f, h);
    canvas->scale(1.f, stretch);
    canvas->translate(0.f, -h - lift);

    const float from = glow.stops[0] * h;
    std::vector<float> positions;
    for (float stop : glow.stops) positions.push_back((stop - glow.stops[0]) / (1.f - glow.stops[0]));
    tgfx::Paint tint;
    tint.setShader(tgfx::Shader::MakeLinearGradient(tgfx::Point::Make(0.f, from), tgfx::Point::Make(0.f, h), glow.tint, positions));
    canvas->drawRect(tgfx::Rect::MakeXYWH(0.f, from, w, h - from + kTintBelow), tint);

    drawSpot(canvas, glow, x, h + glow.ry * kHotBelow, light);
    canvas->restore();
  }

  if (_spot.ready) {
    const size_t s = count * 5;
    drawSpot(canvas, _spot, (float)_pose[s + 1], (float)_pose[s + 2], (float)_pose[s]);
  }
}

@end
