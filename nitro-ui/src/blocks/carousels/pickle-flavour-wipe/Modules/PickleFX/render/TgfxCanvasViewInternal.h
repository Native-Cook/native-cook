// Subclass interface of TgfxCanvasView. C++ only; never exposed to Swift.
#import "TgfxCanvasView.h"

#include <cmath>
#include <memory>

#include <initializer_list>
#include <string>
#include <vector>

#include "tgfx/core/Canvas.h"
#include "tgfx/core/Color.h"
#include "tgfx/core/Shader.h"
#include "tgfx/core/Paint.h"

@interface TgfxCanvasView ()

/// Seconds since the view first drew.
@property(nonatomic, readonly) float time;

/// Advances the simulation by `dt` seconds. Return NO once nothing moves; the link
/// then pauses after drawing this frame.
- (BOOL)step:(float)dt;

/// Draws one frame in points; the canvas is already scaled to the screen.
- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size;

@end

namespace tgfxview {

inline float approach(float current, float target, float rate, float dt) {
  return target + (current - target) * std::exp(-rate * dt);
}

inline tgfx::Color mix(tgfx::Color a, tgfx::Color b, float t, float alpha) {
  return tgfx::Color{a.red + (b.red - a.red) * t, a.green + (b.green - a.green) * t,
                     a.blue + (b.blue - a.blue) * t, alpha};
}

inline tgfx::Color withAlpha(tgfx::Color c, float alpha) {
  return tgfx::Color{c.red, c.green, c.blue, alpha};
}

/// Parses `#RRGGBB` or `#RRGGBBAA`; returns `fallback` for anything else.
tgfx::Color parse(NSString *hex, tgfx::Color fallback);

/// A critically-damped-ish spring step for one scalar.
inline void spring(float &value, float &speed, float target, float stiffness, float damping, float dt) {
  speed += (stiffness * (target - value) - damping * speed) * dt;
  value += speed * dt;
}

/// A GPU fragment program (GLSL ES body that returns a premultiplied vec4; reads
/// `fragCoord` in local drawing coordinates). Helpers go in `preamble` and are listed in
/// `names` so tgfx can mangle them per program. Compiled once per source, then cached.
inline std::shared_ptr<tgfx::Shader> program(const std::string &body,
                                             std::vector<tgfx::RuntimeShaderUniform> uniforms,
                                             const std::string &preamble = {},
                                             std::vector<std::string> names = {},
                                             std::vector<std::shared_ptr<tgfx::Shader>> children = {}) {
  return tgfx::Shader::MakeRuntimeShader(body, std::move(uniforms), preamble, std::move(names),
                                         std::move(children));
}

inline tgfx::RuntimeShaderUniform uniform(const char *name, std::initializer_list<float> values) {
  return tgfx::RuntimeShaderUniform{name, std::vector<float>(values)};
}

inline tgfx::RuntimeShaderUniform uniform(const char *name, tgfx::Color c) {
  return tgfx::RuntimeShaderUniform{name, {c.red, c.green, c.blue, c.alpha}};
}

/// Value noise and fbm shared by the programs (GLSL ES, constant loop bounds).
inline const std::string &noisePreamble() {
  static const std::string source = R"(
float nhash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = nhash(i);
  float b = nhash(i + vec2(1.0, 0.0));
  float c = nhash(i + vec2(0.0, 1.0));
  float d = nhash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * vnoise(p);
    p = p * 2.03 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}
)";
  return source;
}

inline std::vector<std::string> noiseNames() {
  return {"nhash", "vnoise", "fbm"};
}


/**
 * Erases what was drawn within `width` of the view's edges along a smooth ramp, so particles
 * and glows fade out before the canvas bounds instead of being cut by them. Call last.
 */
inline void fadeEdges(tgfx::Canvas *canvas, float w, float h, float width) {
  if (width <= 0.f || w <= 2.f * width || h <= 2.f * width) return;
  tgfx::Paint paint;
  paint.setBlendMode(tgfx::BlendMode::DstOut);
  const std::vector<tgfx::Color> ramp = {tgfx::Color{0.f, 0.f, 0.f, 1.f}, tgfx::Color{0.f, 0.f, 0.f, 0.f}};
  const std::vector<float> stops = {0.f, 1.f};
  auto edge = [&](float x0, float y0, float x1, float y1, tgfx::Rect rect) {
    paint.setShader(tgfx::Shader::MakeLinearGradient(tgfx::Point::Make(x0, y0), tgfx::Point::Make(x1, y1), ramp, stops));
    canvas->drawRect(rect, paint);
  };
  edge(0.f, 0.f, 0.f, width, tgfx::Rect::MakeXYWH(0.f, 0.f, w, width));
  edge(0.f, h, 0.f, h - width, tgfx::Rect::MakeXYWH(0.f, h - width, w, width));
  edge(0.f, 0.f, width, 0.f, tgfx::Rect::MakeXYWH(0.f, 0.f, width, h));
  edge(w, 0.f, w - width, 0.f, tgfx::Rect::MakeXYWH(w - width, 0.f, width, h));
}

}  // namespace tgfxview
