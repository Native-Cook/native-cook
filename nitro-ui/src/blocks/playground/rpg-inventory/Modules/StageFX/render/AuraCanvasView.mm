#import "AuraCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <algorithm>
#include <string>

#include "tgfx/core/Paint.h"
#include "tgfx/core/Rect.h"
#include "tgfx/core/Shader.h"

using namespace tgfxview;

namespace {

// Shared uniforms: uSize (w, h, pixel), uTime, uI (intensity, flare), uA/uB colours,
// uRadius, uParams (period, seed, 0, 0). Every program returns premultiplied colour.

const char *kHelpers = R"(
float roundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r, r);
  return length(max(q, vec2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}
float ringLine(float d, float w, float px) {
  return 1.0 - smoothstep(w, w + px * 1.5, abs(d));
}
float wrapAngle(float a) {
  return mod(a + 3.14159265, 6.2831853) - 3.14159265;
}
)";

// Haze: domain-warped mist drifting inside a rounded surface, two-toned, with faint
// streaks of light. It fades out before the edges so it reads as depth, not a texture.
const char *kHaze = R"(
highp vec2 pos = fragCoord;
vec2 size = uSize.xy;
float d = roundBox(pos - size * 0.5, size * 0.5, uRadius);
float inside = 1.0 - smoothstep(-uSize.z, uSize.z, d);
float fade = smoothstep(0.0, 30.0, -d);
vec2 uv = pos / 92.0 + vec2(uParams.y * 7.0, 0.0);
float t = uTime * 0.07;
vec2 w = vec2(fbm(uv + vec2(t, -t * 0.6)), fbm(uv * 1.3 + vec2(-t * 0.8, t * 0.5) + vec2(4.0, 1.3)));
float n = fbm(uv * 1.6 + w * 1.9 + vec2(t * 0.5, 0.0));
float mist = smoothstep(0.36, 0.86, n);
float streak = smoothstep(0.58, 0.95, fbm(vec2(uv.x * 0.5 - t * 1.4, uv.y * 3.2)));
vec3 col = mix(uA.rgb, uB.rgb, smoothstep(0.3, 0.85, w.x));
float a = clamp((mist * 0.8 + streak * 0.35) * fade * inside * uI.x * (1.0 + uI.y * 0.8), 0.0, 1.0);
return vec4(col * a, a);
)";

// Sheen: a soft diagonal band of light crossing the surface every `period` seconds, and a
// lit inner rim along the top edge, like glass catching a lamp.
const char *kSheen = R"(
highp vec2 pos = fragCoord;
vec2 size = uSize.xy;
float d = roundBox(pos - size * 0.5, size * 0.5, uRadius);
float inside = 1.0 - smoothstep(-uSize.z, uSize.z, d);
float phase = fract(uTime / max(uParams.x, 0.5) + uParams.y);
float travel = phase * 1.9 - 0.45;
float sx = travel * (size.x + size.y) - size.y * 0.5;
float bx = (pos.x + (pos.y - size.y * 0.5) * 0.7 - sx) / max(size.x * 0.085, 6.0);
float band = exp(-bx * bx);
float core = exp(-bx * bx * 9.0);
float rim = ringLine(d + 1.0, 0.45, uSize.z) * (1.0 - smoothstep(0.0, size.y * 0.75, pos.y));
float glowRim = exp(-max(-d, 0.0) / 4.0) * (1.0 - smoothstep(0.0, size.y, pos.y)) * 0.25;
float a = clamp((band * 0.22 + core * 0.18) * (1.0 + uI.y * 2.0) + rim * 0.55 + glowRim, 0.0, 1.0) * inside * uI.x;
vec3 col = mix(uA.rgb, vec3(1.0), 0.6);
return vec4(col * a, a);
)";

// Glow: a breathing, flickering halo, for the light an item gives off.
const char *kGlow = R"(
highp vec2 pos = fragCoord;
vec2 size = uSize.xy;
vec2 c = (pos - size * 0.5) / (min(size.x, size.y) * 0.5);
float r = length(c);
float breath = 0.8 + 0.2 * sin(uTime * 1.5 + uParams.y * 6.2831853);
float flick = 0.86 + 0.28 * fbm(c * 2.2 + vec2(uTime * 0.35, -uTime * 0.27) + vec2(uParams.y * 9.0, 0.0));
float g = exp(-r * r * 2.4) * breath * flick;
g *= 1.0 - smoothstep(0.78, 1.0, r);
vec3 col = mix(uB.rgb, uA.rgb, smoothstep(0.0, 0.6, r));
float a = clamp(g * uI.x * (1.0 + uI.y * 1.2), 0.0, 1.0);
return vec4(col * a, a);
)";

// Seal: a magic circle that hums. Rings, a band of runes turning one way and a ring of
// ticks the other, a hexagram, and a comet of light circling the rim.
const char *kSeal = R"(
highp vec2 pos = fragCoord;
vec2 size = uSize.xy;
float R = min(size.x, size.y) * 0.5;
vec2 q = (pos - size * 0.5) / R;
float r = length(q);
float ang = atan(q.y, q.x);
float px = uSize.z / R;
float t = uTime;
float swell = 1.0 + uI.y * 0.04;
r /= swell;

float lines = 0.0;
lines += ringLine(r - 0.95, 0.006, px);
lines += ringLine(r - 0.875, 0.004, px) * 0.8;
lines += ringLine(r - 0.64, 0.005, px);
lines += ringLine(r - 0.56, 0.003, px) * 0.7;
lines += ringLine(r - 0.2, 0.004, px) * 0.8;

// Ticks between the outer rings, turning clockwise.
float a1 = (ang + t * 0.12) / 6.2831853 * 90.0;
float tick = 1.0 - smoothstep(0.12, 0.12 + px * 30.0, abs(fract(a1) - 0.5));
float tickBand = step(0.885, r) * step(r, 0.94);
float major = step(0.5, fract(a1 / 5.0 + 0.1)) ;
lines += tick * tickBand * mix(0.45, 0.9, major);

// Runes: dashes of random length in the middle band, turning the other way.
float a2 = (ang - t * 0.07) / 6.2831853 * 28.0;
float cell = floor(a2);
float f = fract(a2);
float h1 = nhash(vec2(cell, 3.1));
float h2 = nhash(vec2(cell, 7.7));
float rr = (r - 0.66) / 0.19;
float glyphA = step(0.12, f) * step(f, 0.88) * (1.0 - smoothstep(0.06, 0.06 + px * 6.0, abs(rr - 0.3 - h1 * 0.4)));
float glyphB = (1.0 - smoothstep(0.04, 0.04 + px * 30.0, abs(f - 0.2 - h2 * 0.6))) * step(0.15, rr) * step(rr, 0.85);
float glyphs = clamp(glyphA * step(0.3, h2) + glyphB * step(0.45, h1), 0.0, 1.0) * step(0.0, rr) * step(rr, 1.0);
lines += glyphs * 0.75;

// Hexagram: two triangles inscribed in the inner ring, turning slowly.
float rot = t * 0.05;
float hex = 0.0;
for (int k = 0; k < 6; k++) {
  float th = rot + float(k) * 1.0471976;
  float dl = dot(q / swell, vec2(cos(th), sin(th))) - 0.32;
  hex += ringLine(dl, 0.0035, px);
}
lines += hex * step(r, 0.64) * 0.85;

// A comet of light circling the rim, and a slow pulse travelling outward.
float da = wrapAngle(ang - t * 0.9);
float comet = exp(-da * da / 0.18) * exp(-(r - 0.915) * (r - 0.915) / 0.0012);
float trail = exp(-max(-da, 0.0) * 2.2) * step(da, 0.0) * exp(-(r - 0.915) * (r - 0.915) / 0.0006) * 0.4;
float wave = fract(t * 0.18);
float pulse = exp(-(r - wave) * (r - wave) / 0.004) * (1.0 - wave) * 0.35;

float breath = 0.75 + 0.25 * sin(t * 1.3);
float glow = exp(-abs(r - 0.64) / 0.05) * 0.18 + exp(-abs(r - 0.95) / 0.04) * 0.14;
float energy = clamp(lines, 0.0, 1.0) * breath * (1.0 + uI.y) + (comet + trail) * 0.9 + pulse + glow * breath;
energy *= 1.0 - smoothstep(0.97, 1.0, r);
float a = clamp(energy * uI.x, 0.0, 1.0);
vec3 col = mix(uA.rgb, uB.rgb, smoothstep(0.2, 0.95, r));
col = mix(col, vec3(1.0), clamp(comet * 0.7 + lines * 0.25, 0.0, 1.0));
return vec4(col * a, a);
)";

}  // namespace

@implementation AuraCanvasView {
  float _now, _flare, _clock;
  tgfx::Color _a, _b;
  BOOL _primed;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.maxFrameRate = 60;
    _tint = @"#2EA8FF";
    _tintEnd = @"";
    _a = _b = parse(_tint, tgfx::Color::White());
    _intensity = 1;
    _speed = 1;
    _period = 3.5;
    _active = YES;
  }
  return self;
}

- (void)setMode:(NSInteger)mode {
  _mode = mode;
  [self wake];
}
- (void)setTint:(NSString *)v {
  _tint = [v copy];
  _a = parse(v, _a);
  if (_tintEnd.length == 0) _b = _a;
  [self wake];
}
- (void)setTintEnd:(NSString *)v {
  _tintEnd = [v copy];
  _b = v.length > 0 ? parse(v, _a) : _a;
  [self wake];
}
- (void)setIntensity:(CGFloat)v {
  _intensity = v;
  if (!_primed) _now = (float)v;
  [self wake];
}
- (void)setRadius:(CGFloat)v {
  _radius = v;
  [self wake];
}
- (void)setSpeed:(CGFloat)v {
  _speed = v;
  [self wake];
}
- (void)setPeriod:(CGFloat)v {
  _period = v;
  [self wake];
}
- (void)setSeed:(CGFloat)v {
  _seed = v;
  [self wake];
}
- (void)setActive:(BOOL)v {
  _active = v;
  [self wake];
}
- (void)flare {
  _flare = 1.f;
  [self wake];
}

- (BOOL)step:(float)dt {
  _primed = YES;
  BOOL calm = UIAccessibilityIsReduceMotionEnabled();
  _now = approach(_now, (float)_intensity, 4.f, dt);
  _flare = approach(_flare, 0.f, 2.4f, dt);
  // The effect keeps its own clock, so pausing it never makes it jump.
  if (_active && !calm) _clock += dt * (float)_speed;
  return (_active && !calm && _now > 0.003f) || std::fabs(_now - (float)_intensity) > 0.002f || _flare > 0.01f;
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  if (_now < 0.003f) return;
  float w = (float)size.width, h = (float)size.height;
  static const std::string preamble = std::string(kHelpers) + noisePreamble();
  static const std::vector<std::string> names = [] {
    auto n = noiseNames();
    n.insert(n.end(), {"roundBox", "ringLine", "wrapAngle"});
    return n;
  }();
  static const std::string bodies[] = {kHaze, kSheen, kGlow, kSeal};
  int mode = (int)std::clamp<NSInteger>(_mode, 0, 3);
  float scale = (float)UIScreen.mainScreen.scale;
  auto shader = program(bodies[mode],
                        {
                            uniform("uSize", {w, h, 1.f / std::max(scale, 1.f)}),
                            uniform("uTime", {_clock}),
                            uniform("uI", {_now, _flare}),
                            uniform("uA", _a),
                            uniform("uB", _b),
                            uniform("uRadius", {std::min((float)_radius, std::min(w, h) / 2.f)}),
                            uniform("uParams", {(float)_period, (float)_seed, 0.f, 0.f}),
                        },
                        preamble, names);
  if (!shader) return;
  tgfx::Paint paint;
  paint.setShader(shader);
  // Light adds; haze is a veil.
  if (mode != 0) paint.setBlendMode(tgfx::BlendMode::PlusLighter);
  canvas->drawRect(tgfx::Rect::MakeWH(w, h), paint);
}

@end
