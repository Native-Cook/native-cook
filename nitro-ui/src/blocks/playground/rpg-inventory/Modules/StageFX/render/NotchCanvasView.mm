#import "NotchCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <algorithm>

#include "tgfx/core/ImageFilter.h"
#include "tgfx/core/Paint.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/Point.h"
#include "tgfx/core/Shader.h"

using namespace tgfxview;

namespace {

// Walks along the edge from left to right and back out of a tab with concave shoulders
// and slightly slanted sides. `sign` is +1 for a tab below the edge, -1 for above.
void tab(tgfx::Path &path, float cx, float width, float depth, float edge, float sign, float round = 9.f) {
  float half = width / 2.f;
  if (half < 1.f || depth < 0.5f) return;
  float shoulder = std::min(14.f, depth * 0.85f);
  float slant = std::min(depth * 0.32f, half * 0.3f);
  float corner = std::min({round, depth * 0.45f, half * 0.4f});
  float ax = cx - half, tx = ax + slant, ty = edge + sign * depth;
  float f = std::min(0.45f, shoulder / depth);
  float px = ax + slant * f, py = edge + sign * depth * f;
  float qx = tx - slant * corner / depth, qy = ty - sign * corner;
  path.lineTo(ax - shoulder, edge);
  path.quadTo(ax, edge, px, py);
  path.lineTo(qx, qy);
  path.quadTo(tx, ty, tx + corner, ty);
  path.lineTo(2.f * cx - tx - corner, ty);
  path.quadTo(2.f * cx - tx, ty, 2.f * cx - qx, qy);
  path.lineTo(2.f * cx - px, py);
  path.quadTo(2.f * cx - ax, edge, 2.f * cx - ax + shoulder, edge);
}

void corner(tgfx::Path &path, float x0, float y0, float cx, float cy, float x1, float y1) {
  // A continuous-curvature-ish corner: the control points sit 55% toward the corner.
  path.cubicTo(x0 + (cx - x0) * 0.55f, y0 + (cy - y0) * 0.55f, x1 + (cx - x1) * 0.55f, y1 + (cy - y1) * 0.55f, x1,
               y1);
}

}  // namespace

@implementation NotchCanvasView {
  float _width, _depth, _cx, _widthSpeed, _depthSpeed, _cxSpeed;
  tgfx::Color _tintNow, _tintTarget, _top, _bottom, _strokeColor;
  BOOL _primed;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    _notchWidth = 150;
    _notchDepth = 30;
    _tabCenter = -1;
    _edge = 20;
    _radius = 22;
    _glow = 0.6;
    _tintNow = _tintTarget = tgfx::Color{0.18f, 0.66f, 1.f, 1.f};
    _top = tgfx::Color{0.06f, 0.14f, 0.21f, 1.f};
    _bottom = tgfx::Color{0.035f, 0.09f, 0.14f, 1.f};
    _strokeColor = tgfx::Color{0.2f, 0.42f, 0.56f, 0.55f};
    _tint = @"#2EA8FF";
    _fillTop = @"";
    _fillBottom = @"";
    _stroke = @"";
  }
  return self;
}

- (void)setNotchWidth:(CGFloat)v {
  _notchWidth = v;
  if (!_primed) _width = (float)v;
  [self wake];
}
- (void)setNotchDepth:(CGFloat)v {
  _notchDepth = v;
  if (!_primed) _depth = (float)v;
  [self wake];
}
- (void)setTabCenter:(CGFloat)v {
  _tabCenter = v;
  if (!_primed) _cx = (float)v;
  [self wake];
}
- (void)setEdge:(CGFloat)v {
  _edge = v;
  [self wake];
}
- (void)setRadius:(CGFloat)v {
  _radius = v;
  [self wake];
}
- (void)setGlow:(CGFloat)v {
  _glow = v;
  [self wake];
}
- (void)setShape:(NSInteger)v {
  _shape = v;
  [self wake];
}
- (void)setShimmer:(BOOL)v {
  _shimmer = v;
  [self wake];
}
- (void)setTint:(NSString *)tint {
  _tint = [tint copy];
  _tintTarget = parse(tint, _tintTarget);
  if (!_primed) _tintNow = _tintTarget;
  [self wake];
}
- (void)setFillTop:(NSString *)v {
  _fillTop = [v copy];
  _top = parse(v, _top);
  [self wake];
}
- (void)setFillBottom:(NSString *)v {
  _fillBottom = [v copy];
  _bottom = parse(v, _bottom);
  [self wake];
}
- (void)setStroke:(NSString *)v {
  _stroke = [v copy];
  _strokeColor = parse(v, _strokeColor);
  [self wake];
}

- (float)targetCenter {
  return _tabCenter < 0 ? (float)self.bounds.size.width / 2.f : (float)_tabCenter;
}

- (BOOL)step:(float)dt {
  if (!_primed) {
    _cx = [self targetCenter];
    _primed = YES;
  }
  // Slightly underdamped, so the tab overshoots a touch like a liquid lip.
  spring(_width, _widthSpeed, (float)_notchWidth, 260.f, 25.f, dt);
  spring(_depth, _depthSpeed, (float)_notchDepth, 260.f, 25.f, dt);
  spring(_cx, _cxSpeed, [self targetCenter], 220.f, 24.f, dt);
  float k = 1.f - std::exp(-6.f * dt);
  _tintNow.red += (_tintTarget.red - _tintNow.red) * k;
  _tintNow.green += (_tintTarget.green - _tintNow.green) * k;
  _tintNow.blue += (_tintTarget.blue - _tintNow.blue) * k;
  float motion = std::fabs(_widthSpeed) + std::fabs(_depthSpeed) + std::fabs(_cxSpeed) +
                 std::fabs(_width - (float)_notchWidth) + std::fabs(_depth - (float)_notchDepth) +
                 std::fabs(_cx - [self targetCenter]);
  float tint = std::fabs(_tintNow.red - _tintTarget.red) + std::fabs(_tintNow.green - _tintTarget.green) +
               std::fabs(_tintNow.blue - _tintTarget.blue);
  if (motion < 0.02f) {
    _width = (float)_notchWidth;
    _depth = (float)_notchDepth;
    _cx = [self targetCenter];
  }
  return (_shimmer && !UIAccessibilityIsReduceMotionEnabled()) || motion >= 0.02f || tint > 0.003f;
}

- (std::shared_ptr<tgfx::Shader>)edgeLight:(float)y width:(float)w {
  // Light is brightest at the tab and fades along the edge.
  float sweep = _shimmer && !UIAccessibilityIsReduceMotionEnabled()
                    ? std::sin(self.time * 0.7f) * std::max(_width, 60.f) * 0.4f
                    : 0.f;
  float radius = std::max(_width * 1.25f, 110.f);
  return tgfx::Shader::MakeRadialGradient(
      tgfx::Point::Make(_cx + sweep, y), radius,
      {mix(_tintNow, tgfx::Color::White(), 0.55f, 1.f), withAlpha(_tintNow, 0.75f), withAlpha(_tintNow, 0.f)},
      {0.f, 0.45f, 1.f});
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  float w = (float)size.width, h = (float)size.height, edge = (float)_edge;
  if (_shape == 0) {
    tgfx::Path line;
    line.moveTo(-4.f, edge);
    // A bar is a hanging bowl: its corners take the view radius.
    tab(line, _cx, _width, _depth, edge, 1.f, (float)_radius);
    line.lineTo(w + 4.f, edge);
    tgfx::Path body = line;
    body.lineTo(w + 4.f, -4.f);
    body.lineTo(-4.f, -4.f);
    body.close();
    tgfx::Paint fill;
    fill.setShader(tgfx::Shader::MakeLinearGradient(tgfx::Point::Make(0.f, 0.f),
                                                    tgfx::Point::Make(0.f, edge + _depth),
                                                    {withAlpha(_top, 0.f), withAlpha(_top, _top.alpha), _bottom},
                                                    {0.f, 0.5f, 1.f}));
    canvas->drawPath(body, fill);
    [self strokeLine:line canvas:canvas lightY:edge + _depth width:w];
    return;
  }

  float i = 0.75f, L = i, R = w - i, T = edge, B = h - i;
  float r = std::min({(float)_radius, (R - L) / 2.f, (B - T) / 2.f});
  float cx = std::clamp(_cx, L + r + _width / 2.f + 14.f, R - r - _width / 2.f - 14.f);
  if (R - L < 2.f * r + _width + 28.f) cx = w / 2.f;
  float saved = _cx;
  _cx = cx;
  tgfx::Path path;
  path.moveTo(L, B - r);
  path.lineTo(L, T + r);
  corner(path, L, T + r, L, T, L + r, T);
  tab(path, cx, _width, _depth, T, -1.f);
  path.lineTo(R - r, T);
  corner(path, R - r, T, R, T, R, T + r);
  path.lineTo(R, B - r);
  corner(path, R, B - r, R, B, R - r, B);
  path.lineTo(L + r, B);
  corner(path, L + r, B, L, B, L, B - r);
  path.close();

  tgfx::Paint fill;
  fill.setShader(tgfx::Shader::MakeLinearGradient(tgfx::Point::Make(0.f, T - _depth), tgfx::Point::Make(0.f, B),
                                                  {_top, _bottom}, {0.f, 1.f}));
  canvas->drawPath(path, fill);
  [self strokeLine:path canvas:canvas lightY:T - _depth * 0.5f width:w];
  _cx = saved;
}

- (void)strokeLine:(const tgfx::Path &)path canvas:(tgfx::Canvas *)canvas lightY:(float)y width:(float)w {
  tgfx::Paint base;
  base.setStyle(tgfx::PaintStyle::Stroke);
  base.setStrokeWidth(1.f);
  base.setColor(_strokeColor);
  canvas->drawPath(path, base);
  auto light = [self edgeLight:y width:w];
  if (_glow > 0.01) {
    tgfx::Paint glow;
    glow.setStyle(tgfx::PaintStyle::Stroke);
    glow.setStrokeWidth(5.f);
    glow.setShader(light);
    glow.setBlendMode(tgfx::BlendMode::PlusLighter);
    glow.setImageFilter(tgfx::ImageFilter::Blur(6.f, 6.f));
    glow.setAlpha((float)_glow * 0.8f);
    canvas->drawPath(path, glow);
  }
  tgfx::Paint stroke;
  stroke.setStyle(tgfx::PaintStyle::Stroke);
  stroke.setStrokeWidth(1.3f);
  stroke.setShader(light);
  // A quiet surface (low glow) keeps only a whisper of the lit edge.
  stroke.setAlpha(std::clamp((float)_glow * 2.2f, 0.f, 1.f));
  canvas->drawPath(path, stroke);
}

@end
