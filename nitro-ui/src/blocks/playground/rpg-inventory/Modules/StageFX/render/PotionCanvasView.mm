#import "PotionCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <algorithm>
#include <random>
#include <string>
#include <unordered_map>
#include <vector>

#include "tgfx/core/Data.h"
#include "tgfx/core/Image.h"
#include "tgfx/core/ImageFilter.h"
#include "tgfx/core/Paint.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/Point.h"
#include "tgfx/core/Rect.h"
#include "tgfx/core/Shader.h"

using namespace tgfxview;

namespace {

constexpr int kColumns = 36;
constexpr float kImageWidth = 640.f;
constexpr float kImageHeight = 768.f;

struct Bottle {
  std::shared_ptr<tgfx::Image> glass;
  std::shared_ptr<tgfx::Image> mask;
  float left, right, full, empty;
  // Top of the cavity, found from the mask when the bottle is registered.
  float top = 0.f;
};

float cavityTop(NSData *data) {
  UIImage *image = [UIImage imageWithData:data];
  CGImageRef cg = image.CGImage;
  if (!cg) return 0.f;
  size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
  std::vector<uint8_t> pixels(w * h, 0);
  CGContextRef ctx = CGBitmapContextCreate(pixels.data(), w, h, 8, w, nullptr, (CGBitmapInfo)kCGImageAlphaOnly);
  if (!ctx) return 0.f;
  CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
  CGContextRelease(ctx);
  for (size_t y = 0; y < h; y++) {
    for (size_t x = 0; x < w; x++) {
      if (pixels[y * w + x] > 128) return (float)y / (float)h;
    }
  }
  return 0.f;
}

std::unordered_map<std::string, Bottle> &bottles() {
  static std::unordered_map<std::string, Bottle> registry;
  return registry;
}

struct Bubble {
  float x, y, speed, radius, phase, age;
};

struct Glint {
  float x, y, t;
};

std::shared_ptr<tgfx::Image> decode(NSData *data) {
  auto image = tgfx::Image::MakeFromEncoded(tgfx::Data::MakeWithCopy(data.bytes, data.length));
  // The 640x768 renders are drawn at a third of their size or less; without mipmaps the
  // thin glass highlights alias and crawl as the bottle moves.
  return image ? image->makeMipmapped(true) : nullptr;
}

// The liquid, shaded per pixel in image space (640x768). One program draws the body
// (uLens 0) and the far half of the surface seen from above (uLens 1). The cavity mask is
// child 0: its edges light up where the liquid meets the glass.
const char *kLiquid = R"(
highp vec2 pos = fragCoord;
float t = uTime;
vec3 top = uTop.rgb;
vec3 base = uBase.rgb;
vec3 white = vec3(1.0, 1.0, 1.0);
float span = uSurf.w;
float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float m = pos.y - ys;
vec2 uv = (pos - vec2(uSurf.x, ys)) / span;

if (uLens > 0.5) {
  float k = clamp(-m / max(span * 0.09, 1.0), 0.0, 1.0);
  vec3 lc = mix(mix(top, white, 0.3), mix(top, white, 0.52), k);
  float rip = vnoise(vec2(pos.x / 16.0 - t * 0.9, k * 4.0 + t * 0.4));
  lc += white * smoothstep(0.62, 0.92, rip) * 0.16;
  vec2 sp = (pos - vec2(uSurf.x - span * 0.16, ys - span * 0.055)) / vec2(span * 0.17, span * 0.028);
  lc = mix(lc, white, exp(-dot(sp, sp)) * 0.75);
  float lift = 1.0 - smoothstep(0.0, 0.2, k);
  lc = mix(lc, mix(top, white, 0.7), lift * 0.5);
  return vec4(lc, 1.0);
}

float depth = clamp((pos.y - ys) / max(uFloor.x - uSurf.y, 40.0), 0.0, 1.2);
// Saturated through: light comes from the tint itself, white only at the very top.
vec3 col = mix(top, base * 0.7, smoothstep(0.02, 1.0, depth));
// A violet sheen under the surface, as candy-coloured liquids catch the sky.
col = mix(col, mix(top, vec3(0.7, 0.3, 1.0), 0.4), exp(-max(m, 0.0) / 34.0) * 0.32);

// Slow swirls, domain-warped so they fold into each other like syrup.
vec2 sw = uv * 2.3 + vec2(0.0, uEnergy.y * 7.0);
vec2 warp = vec2(fbm(sw + vec2(t * 0.11, -t * 0.08)), fbm(sw + vec2(5.2, 1.3) - vec2(t * 0.09, -t * 0.12)));
float swirl = fbm(sw * 1.25 + warp * 2.4 + vec2(uEnergy.x * 0.6, t * 0.16));
col = mix(col, mix(top, white, 0.12), smoothstep(0.48, 0.86, swirl) * 0.4);
col *= 0.86 + 0.24 * smoothstep(0.2, 0.75, swirl);

// Caustics: a bright net of light that wanders, strongest just under the surface.
// Soft, broad patches rather than thin veins: at bottle size veins read as cracks.
vec2 cuv = uv * 2.8 + warp * 1.2;
float c1 = abs(vnoise(cuv + vec2(t * 0.45, t * 0.2)) - vnoise(cuv * 1.6 - vec2(t * 0.3, -t * 0.38)));
float caust = pow(1.0 - clamp(c1 * 1.7, 0.0, 1.0), 4.0);
col += mix(top, white, 0.25) * caust * (1.0 - smoothstep(0.0, 0.8, depth)) * (0.2 + uEnergy.x * 0.4);

// The heart of the potion glows.
vec2 cc = (pos - vec2(uSurf.x - span * 0.05, mix(ys, uFloor.x, 0.55))) / (span * 0.42);
float core = exp(-dot(cc, cc) * 1.5);
col += mix(top, white, 0.15) * core * 0.22 * uGlow;

// Meniscus: a bright band under the surface line, a soft shadow just below it.
col = mix(col, mix(top, white, 0.4), exp(-m * m / 50.0) * 0.34);
col *= 1.0 - 0.18 * exp(-(m - 16.0) * (m - 16.0) / 90.0);

// Round body: darker toward the sides, a lit rim where the liquid meets the glass.
float side = abs(pos.x - uSurf.x) / (span * 0.5);
col *= 1.0 - 0.32 * smoothstep(0.45, 1.05, side);
float e = 9.0;
float inner = min(min(TGFX_CHILD_0(pos - vec2(e, 0.0)).a, TGFX_CHILD_0(pos + vec2(e, 0.0)).a),
                  min(TGFX_CHILD_0(pos - vec2(0.0, e)).a, TGFX_CHILD_0(pos + vec2(0.0, e)).a));
float wall = 1.0 - inner;
col += mix(top, white, 0.25) * wall * 0.2;
// Light pooled in the bottom, refracted by the base of the bottle.
float pool = exp(-pow(abs(pos.y - uFloor.x + 26.0) / 22.0, 2.0)) * (1.0 - smoothstep(0.2, 0.8, side));
col += mix(top, white, 0.15) * pool * 0.26;
return vec4(col, 1.0);
)";

// Thick candy glass, drawn over the liquid and under the Blender glass: a lit inner rim
// found from the cavity mask (child 0), lavender glass above the liquid, a tall specular
// streak on the left that leans with the slosh, and a small window glint.
const char *kGlass = R"(
highp vec2 pos = fragCoord;
float c0 = TGFX_CHILD_0(pos).a;
if (c0 < 0.004) {
  return vec4(0.0, 0.0, 0.0, 0.0);
}
float s1 = 0.0;
float s2 = 0.0;
vec2 g = vec2(0.0, 0.0);
for (int i = 0; i < 8; i++) {
  float a = float(i) * 0.7853982;
  vec2 d = vec2(cos(a), sin(a));
  float n1 = TGFX_CHILD_0(pos + d * 6.0).a;
  float n2 = TGFX_CHILD_0(pos + d * 17.0).a;
  s1 += n1;
  s2 += n2;
  g += d * (1.0 - n2);
}
s1 = s1 / 8.0;
s2 = s2 / 8.0;
float rim = clamp((1.0 - s1) * 1.5 + (1.0 - s2) * 0.55, 0.0, 1.0);
vec2 nrm = g / max(length(g), 0.001);
vec3 lav = vec3(0.8, 0.78, 1.0);
vec3 cyan = vec3(0.78, 0.98, 1.0);
vec3 rimCol = mix(lav, cyan, smoothstep(-0.1, 0.9, nrm.y));
float rimLight = 0.55 + 0.45 * max(nrm.y, 0.0) + 0.25 * max(-nrm.x, 0.0);

float ys = uSurf.y + (pos.x - uSurf.x) * uSurf.z;
float above = smoothstep(-4.0, 10.0, ys - pos.y);
float span = uSurf.w;
float lean = uSurf.z * 40.0;
// A tall streak just inside the left wall.
float nearLeft = 1.0 - TGFX_CHILD_0(pos - vec2(span * 0.13 + lean, 0.0)).a;
float deepLeft = TGFX_CHILD_0(pos - vec2(span * 0.05, 0.0)).a;
float ty = (pos.y - uTopY) / max(uSurf.y - uTopY + span * 0.4, 40.0);
float streak = nearLeft * deepLeft * smoothstep(0.0, 0.2, ty) * (1.0 - smoothstep(0.55, 1.0, ty));
// A small soft window glint up and to the left.
vec2 wp = (pos - vec2(uSurf.x - span * 0.2 + lean, uTopY + span * 0.18)) / vec2(span * 0.08, span * 0.05);
float glint = exp(-dot(wp, wp));

float a = rim * rimLight * 0.42 + above * 0.07 + streak * 0.26 + glint * 0.5;
vec3 col = rimCol * rim * rimLight * 0.42 + lav * above * 0.07 + vec3(1.0) * (streak * 0.26 + glint * 0.5);
a = clamp(a, 0.0, 0.95) * c0;
return vec4(col * c0, a);
)";

// The light a potion gives off, in view space: a wide wash breathing with slow wisps, a
// hot bloom hugging the glass, refracted light thrown on the floor in front of the bottle
// with a wandering caustic, and a contact shadow under the base. Everything fades out
// before the view's edges, so a card border or a clip never shows a seam, and the output is
// dithered so the dark gradients never band.
const char *kAura = R"(
highp vec2 pos = fragCoord;
vec2 size = uSize.xy;
float t = uI.z;
float seed = uI.w;
float dEdge = min(min(pos.x, size.x - pos.x), min(pos.y, size.y - pos.y));
float edge = smoothstep(0.0, min(size.x, size.y) * 0.18, dEdge);
float breath = 0.9 + 0.1 * sin(t * 1.35 + seed * 6.2831853);

vec2 q = (pos - uBody.xy) / (uBody.zw * vec2(2.4, 2.1));
vec2 nuv = (pos - uBody.xy) / (uBody.z * 1.7) + vec2(seed * 5.0, t * 0.1);
float wisp = fbm(nuv * 1.3 + vec2(fbm(nuv * 0.8 - vec2(0.0, t * 0.07)), 0.0) * 1.2);
float wash = exp(-dot(q, q) * 2.1) * (0.7 + 0.55 * wisp) * breath;

vec2 b = (pos - uBody.xy) / (uBody.zw * 1.15);
float bloom = exp(-dot(b, b) * 1.7) * breath;

vec2 f = (pos - vec2(uFloor.x, uFloor.y + uFloor.z * 0.12)) / vec2(uFloor.z * 1.55, uFloor.z * 0.28);
float caustic = 0.7 + 0.6 * fbm(vec2(pos.x / 7.0 + t * 0.35, pos.y / 4.0 - t * 0.22) + seed * 3.0);
float pool = exp(-dot(f, f) * 1.9) * caustic;

vec2 sh = (pos - vec2(uFloor.x, uFloor.y - uFloor.z * 0.02)) / vec2(uFloor.z * 0.95, uFloor.z * 0.11);
float shadow = exp(-dot(sh, sh) * 2.2) * 0.42 * uI.y;

vec3 hot = mix(uTop.rgb, vec3(1.0), 0.2);
vec3 col = mix(uBase.rgb, hot, clamp(bloom * 1.1 + pool * 0.6, 0.0, 1.0));
float ga = clamp(wash * 0.56 * uI.x + bloom * 0.46 * uI.y + pool * 0.62 * uI.y, 0.0, 0.92) * edge;
float sa = shadow * edge * (1.0 - clamp(pool, 0.0, 1.0) * 0.6);
float a = ga + sa * (1.0 - ga);
float dither = (nhash(pos * 1.37 + vec2(fract(t * 7.0), 0.0)) - 0.5) / 255.0;
vec3 rgb = col * ga + vec3(dither) * step(0.004, ga);
return vec4(max(rgb, vec3(0.0)), a);
)";

struct Pop {
  float x, y, t, r;
};

}  // namespace

@implementation PotionCanvasView {
  tgfx::Color _top, _base;
  float _levelNow, _glowNow, _auraNow;
  // Surface tilt as a damped pendulum, plus a row of coupled springs for the ripples.
  float _tilt, _tiltSpeed, _lastVelocity;
  float _height[kColumns];
  float _speed[kColumns];
  std::vector<Bubble> _bubbles;
  std::vector<Glint> _glints;
  std::vector<Pop> _pops;
  float _bubbleClock, _glintClock;
  std::mt19937 _random;
  BOOL _primed;
}

+ (void)registerKind:(NSString *)kind
               glass:(NSData *)glass
                mask:(NSData *)mask
                left:(CGFloat)left
               right:(CGFloat)right
                full:(CGFloat)full
               empty:(CGFloat)empty {
  std::string key = kind.UTF8String;
  if (bottles().count(key)) return;
  Bottle bottle{decode(glass), decode(mask), (float)left, (float)right, (float)full, (float)empty, cavityTop(mask)};
  if (bottle.glass && bottle.mask) bottles()[key] = bottle;
}

+ (BOOL)hasKind:(NSString *)kind {
  return bottles().count(kind.UTF8String) > 0;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.maxFrameRate = 60;
    _kind = @"";
    _tint = @"#FF3366";
    _tintBase = @"";
    _top = _base = tgfx::Color{1.f, 0.2f, 0.4f, 1.f};
    _level = 0.6;
    _levelNow = 0.6f;
    _glow = 0.6;
    _glowNow = 0.6f;
    _animating = YES;
    std::fill(std::begin(_height), std::end(_height), 0.f);
    std::fill(std::begin(_speed), std::end(_speed), 0.f);
    _random.seed((unsigned)arc4random());
    _glintClock = 0.4f + (float)(arc4random_uniform(1000)) / 400.f;
  }
  return self;
}

#pragma mark - Targets

- (void)setKind:(NSString *)kind {
  _kind = [kind copy];
  [self wake];
}

- (void)setTint:(NSString *)tint {
  _tint = [tint copy];
  _top = parse(tint, _top);
  if (_tintBase.length == 0) _base = _top;
  [self wake];
}

- (void)setTintBase:(NSString *)tintBase {
  _tintBase = [tintBase copy];
  _base = tintBase.length > 0 ? parse(tintBase, _top) : _top;
  [self wake];
}

- (void)setLevel:(CGFloat)level {
  // A fresh view starts at its level instead of filling up from the default.
  if (!_primed) _levelNow = (float)level;
  _level = level;
  [self wake];
}

- (void)setGlow:(CGFloat)glow {
  if (!_primed) _glowNow = (float)glow;
  _glow = glow;
  [self wake];
}

- (void)setAura:(CGFloat)aura {
  if (!_primed) _auraNow = (float)aura;
  _aura = aura;
  [self wake];
}

- (void)setVelocity:(CGFloat)velocity {
  _velocity = velocity;
  [self wake];
}

- (void)setAnimating:(BOOL)animating {
  _animating = animating;
  [self wake];
}

- (void)slosh:(CGFloat)force {
  _tiltSpeed += (float)force;
  std::uniform_real_distribution<float> unit(-1.f, 1.f);
  // Kick a few long waves, not every column at random: noise across columns reads as
  // spikes, long waves read as liquid.
  float phase = unit(_random) * (float)M_PI;
  for (int i = 0; i < kColumns; i++) {
    float u = (float)i / (kColumns - 1);
    _speed[i] += (float)force * 46.f * (std::sin(u * (float)M_PI * 2.f + phase) * 0.7f +
                                        std::sin(u * (float)M_PI * 3.f - phase) * 0.3f);
  }
  [self wake];
}

#pragma mark - Simulation

- (BOOL)step:(float)dt {
  _primed = YES;
  _levelNow = approach(_levelNow, (float)_level, 3.2f, dt);
  _glowNow = approach(_glowNow, (float)_glow, 5.f, dt);
  _auraNow = approach(_auraNow, (float)_aura, 4.f, dt);

  // The liquid lags the bottle: acceleration to the right piles it up on the left.
  float velocity = (float)_velocity;
  float acceleration = std::clamp((velocity - _lastVelocity) / dt, -40000.f, 40000.f);
  _lastVelocity = velocity;
  const float omega = 2.f * (float)M_PI * 1.45f, damping = 0.11f;
  _tiltSpeed += (-omega * omega * _tilt - 2.f * damping * omega * _tiltSpeed + acceleration * 0.0021f) * dt;
  _tilt = std::clamp(_tilt + _tiltSpeed * dt, -0.62f, 0.62f);

  // Ripples: neighbours pull on each other; a fast tilt feeds the edges.
  float edgeKick = _tiltSpeed * 18.f * dt;
  _speed[0] -= edgeKick * 30.f;
  _speed[kColumns - 1] += edgeKick * 30.f;
  // The neighbour spring is stiff (ω up to 60 rad/s), so explicit steps must stay well
  // under 1/30 s or the surface blows up on a dropped frame: integrate in fixed substeps.
  float energy = std::fabs(_tilt) + std::fabs(_tiltSpeed) * 0.2f;
  int substeps = std::max(1, (int)std::ceil(dt / (1.f / 240.f)));
  float h = dt / (float)substeps;
  float next[kColumns];
  for (int step = 0; step < substeps; step++) {
    for (int i = 0; i < kColumns; i++) {
      float left = _height[std::max(i - 1, 0)], right = _height[std::min(i + 1, kColumns - 1)];
      float force = 900.f * (left + right - 2.f * _height[i]) - 26.f * _height[i] - 3.2f * _speed[i];
      _speed[i] += force * h;
      next[i] = std::clamp(_height[i] + _speed[i] * h, -60.f, 60.f);
    }
    std::copy(std::begin(next), std::end(next), std::begin(_height));
  }
  for (int i = 0; i < kColumns; i++) energy += std::fabs(_height[i]) * 0.05f + std::fabs(_speed[i]) * 0.01f;

  std::uniform_real_distribution<float> unit(0.f, 1.f);
  if (_animating) {
    _bubbleClock -= dt;
    if (_bubbleClock <= 0 && _bubbles.size() < 14) {
      _bubbleClock = 0.22f + unit(_random) * 0.5f;
      _bubbles.push_back({unit(_random) * 2.f - 1.f, 0.f, 50.f + unit(_random) * 70.f,
                          4.f + unit(_random) * 9.f, unit(_random) * 6.28f, 0.f});
    }
    _glintClock -= dt;
    if (_glintClock <= 0) {
      _glintClock = 2.2f + unit(_random) * 3.f;
      _glints.push_back({0.22f + unit(_random) * 0.3f, 0.2f + unit(_random) * 0.4f, 0.f});
    }
  }
  for (auto &bubble : _bubbles) {
    bubble.y += bubble.speed * dt;
    bubble.speed += 30.f * dt;
    bubble.age += dt;
  }
  for (auto &pop : _pops) pop.t += dt / 0.28f;
  _pops.erase(std::remove_if(_pops.begin(), _pops.end(), [](const Pop &p) { return p.t >= 1.f; }), _pops.end());
  for (auto &glint : _glints) glint.t += dt;
  _glints.erase(std::remove_if(_glints.begin(), _glints.end(), [](const Glint &g) { return g.t > 0.9f; }),
                _glints.end());

  bool easing = std::fabs(_levelNow - (float)_level) > 0.001f || std::fabs(_glowNow - (float)_glow) > 0.002f ||
                std::fabs(_auraNow - (float)_aura) > 0.002f;
  return _animating || easing || energy > 0.02f || !_bubbles.empty() || !_glints.empty() || !_pops.empty();
}

#pragma mark - Drawing

- (float)surfaceAt:(int)i base:(float)base left:(float)left width:(float)width center:(float)center {
  float x = left + width * (float)i / (kColumns - 1);
  float idle = _animating ? std::sin(self.time * 1.9f + i * 0.45f) * 2.2f + std::sin(self.time * 1.1f - i * 0.3f) * 1.6f
                          : 0.f;
  // DstIn only clears pixels under the mask image: keep the surface inside it.
  return std::clamp(base + (x - center) * std::tan(_tilt) + _height[i] + idle, 8.f, kImageHeight - 8.f);
}

- (void)drawLiquid:(tgfx::Canvas *)canvas bottle:(const Bottle &)bottle {
  float left = bottle.left * kImageWidth, right = bottle.right * kImageWidth;
  float span = right - left, center = (left + right) / 2.f;
  // Columns reach past the cavity so the clipped surface never shows an end.
  // DstIn only clears pixels under the mask image, so the columns must stay inside it.
  float x0 = std::max(left - span * 0.25f, 1.f);
  float width = std::min(right + span * 0.25f, kImageWidth - 1.f) - x0;
  float floorY = bottle.empty * kImageHeight;
  float base = (bottle.empty + (bottle.full - bottle.empty) * _levelNow) * kImageHeight;
  float depth = span * 0.09f;

  std::vector<tgfx::Point> front(kColumns);
  for (int i = 0; i < kColumns; i++) {
    front[i] = tgfx::Point::Make(x0 + width * (float)i / (kColumns - 1),
                                 [self surfaceAt:i base:base left:x0 width:width center:center]);
  }

  tgfx::Color white = tgfx::Color::White();
  tgfx::Color light = mix(_top, white, 0.42f, 1.f);
  float time = _animating && !UIAccessibilityIsReduceMotionEnabled() ? self.time : 0.f;
  float agitation = std::clamp(std::fabs(_tiltSpeed) * 0.5f + std::fabs(_tilt) * 1.5f, 0.f, 1.f);
  auto maskShader = tgfx::Shader::MakeImageShader(bottle.mask);
  auto liquid = [&](float lens) -> std::shared_ptr<tgfx::Shader> {
    if (!maskShader) return nullptr;
    static const std::string preamble = noisePreamble();
    static const std::vector<std::string> names = noiseNames();
    return program(kLiquid,
                   {
                       uniform("uTime", {time}),
                       uniform("uTop", _top),
                       uniform("uBase", _base),
                       uniform("uSurf", {center, base, std::tan(_tilt), span}),
                       uniform("uFloor", {floorY}),
                       uniform("uEnergy", {agitation, (float)(std::hash<std::string>{}(_kind.UTF8String ?: "") % 97) / 97.f}),
                       uniform("uGlow", {std::clamp(_glowNow + 0.35f, 0.f, 1.2f)}),
                       uniform("uLens", {lens}),
                   },
                   preamble, names, {maskShader});
  };

  tgfx::Paint layer;
  canvas->saveLayer(&layer);

  // Body.
  tgfx::Path body;
  body.moveTo(front[0]);
  for (int i = 1; i < kColumns; i++) body.lineTo(front[i]);
  body.lineTo(x0 + width, kImageHeight);
  body.lineTo(x0, kImageHeight);
  body.close();
  tgfx::Paint fill;
  auto bodyShader = liquid(0.f);
  fill.setShader(bodyShader);
  if (!bodyShader) {
    fill.setShader(tgfx::Shader::MakeLinearGradient(
        tgfx::Point::Make(0.f, base - depth), tgfx::Point::Make(0.f, floorY + 20.f),
        {mix(_top, white, 0.3f, 1.f), _top, mix(_base, _top, 0.15f, 1.f), mix(_base, tgfx::Color::Black(), 0.28f, 1.f)},
        {0.f, 0.3f, 0.7f, 1.f}));
  }
  canvas->drawPath(body, fill);

  // The far half of the surface, seen from slightly above: a lighter lens.
  tgfx::Path top;
  top.moveTo(front[0]);
  for (int i = 1; i < kColumns; i++) top.lineTo(front[i]);
  for (int i = kColumns - 1; i >= 0; i--) {
    float u = (float)i / (kColumns - 1) * 2.f - 1.f;
    float lift = depth * std::sqrt(std::max(0.f, 1.f - u * u * 0.45f));
    top.lineTo(front[i].x, front[i].y - lift);
  }
  top.close();
  tgfx::Paint lens;
  auto lensShader = liquid(1.f);
  if (lensShader) lens.setShader(lensShader);
  else lens.setColor(mix(_top, white, 0.34f, 0.95f));
  canvas->drawPath(top, lens);

  // Bubbles are born small, swell and sway more as they rise, and pop at the surface with
  // a ring and a dimple in the liquid.
  float depthSpan = std::max(floorY - base, 40.f);
  for (auto &bubble : _bubbles) {
    float rise = std::clamp(bubble.y / depthSpan, 0.f, 1.f);
    float r = bubble.radius * std::min(1.f, bubble.age / 0.2f) * (0.8f + 0.35f * rise);
    float bx = center + bubble.x * span * 0.3f + std::sin(self.time * 2.6f + bubble.phase) * (2.f + 7.f * rise);
    float by = floorY - bubble.y;
    float surface = base + (bx - center) * std::tan(_tilt);
    if (by < surface + r) {
      bubble.speed = -1.f;
      _pops.push_back({bx, surface + 2.f, 0.f, std::max(r, 3.f)});
      int column = (int)std::lround((bx - x0) / width * (kColumns - 1));
      if (column >= 0 && column < kColumns) _speed[column] -= 10.f + r * 2.2f;
      continue;
    }
    if (r < 0.5f) continue;
    // A clear bead: a soft rim, light refracted into its lower half, a soft specular pin.
    tgfx::Paint bead;
    bead.setBlendMode(tgfx::BlendMode::PlusLighter);
    bead.setShader(tgfx::Shader::MakeRadialGradient(
        tgfx::Point::Make(bx, by), r,
        {mix(_top, white, 0.6f, 0.04f), mix(_top, white, 0.6f, 0.1f), tgfx::Color{1.f, 1.f, 1.f, 0.42f},
         tgfx::Color{1.f, 1.f, 1.f, 0.f}},
        {0.f, 0.6f, 0.86f, 1.f}));
    canvas->drawCircle(bx, by, r, bead);
    tgfx::Paint under;
    under.setBlendMode(tgfx::BlendMode::PlusLighter);
    under.setShader(tgfx::Shader::MakeRadialGradient(tgfx::Point::Make(bx, by + r * 0.42f), r * 0.55f,
                                                     {mix(_top, white, 0.7f, 0.3f), mix(_top, white, 0.7f, 0.f)},
                                                     {0.f, 1.f}));
    canvas->drawCircle(bx, by + r * 0.42f, r * 0.55f, under);
    tgfx::Paint shine;
    shine.setBlendMode(tgfx::BlendMode::PlusLighter);
    tgfx::Point pin = tgfx::Point::Make(bx - r * 0.36f, by - r * 0.38f);
    shine.setShader(tgfx::Shader::MakeRadialGradient(pin, r * 0.34f,
                                                     {tgfx::Color{1.f, 1.f, 1.f, 0.95f}, tgfx::Color{1.f, 1.f, 1.f, 0.f}},
                                                     {0.f, 1.f}));
    canvas->drawCircle(pin.x, pin.y, r * 0.34f, shine);
  }
  _bubbles.erase(std::remove_if(_bubbles.begin(), _bubbles.end(), [](const Bubble &b) { return b.speed < 0; }),
                 _bubbles.end());
  for (const auto &pop : _pops) {
    float e = 1.f - (1.f - pop.t) * (1.f - pop.t);
    tgfx::Paint ring;
    ring.setBlendMode(tgfx::BlendMode::PlusLighter);
    ring.setStyle(tgfx::PaintStyle::Stroke);
    ring.setStrokeWidth(1.8f * (1.f - pop.t) + 0.5f);
    ring.setColor(mix(_top, white, 0.6f, 0.42f * (1.f - pop.t) * (1.f - pop.t)));
    canvas->save();
    canvas->translate(pop.x, pop.y);
    canvas->scale(1.f, 0.4f);
    canvas->drawCircle(0.f, 0.f, pop.r * (1.f + 2.2f * e), ring);
    canvas->restore();
  }

  // The front rim of the surface catches the light.
  tgfx::Path rim;
  rim.moveTo(front[0]);
  for (int i = 1; i < kColumns; i++) rim.lineTo(front[i]);
  tgfx::Paint rimPaint;
  rimPaint.setStyle(tgfx::PaintStyle::Stroke);
  rimPaint.setStrokeWidth(2.6f);
  rimPaint.setColor(mix(light, white, 0.55f, 0.8f));
  canvas->drawPath(rim, rimPaint);

  // Keep only what lies inside the bottle.
  tgfx::Paint clip;
  clip.setBlendMode(tgfx::BlendMode::DstIn);
  canvas->drawImageRect(bottle.mask, tgfx::Rect::MakeWH(kImageWidth, kImageHeight), {}, &clip);
  canvas->restore();

  // Thick glass over the liquid.
  if (maskShader) {
    static const std::vector<std::string> none;
    auto glass = program(kGlass,
                         {
                             uniform("uSurf", {center, base, std::tan(_tilt), span}),
                             uniform("uTopY", {bottle.top * kImageHeight}),
                         },
                         {}, none, {maskShader});
    if (glass) {
      tgfx::Paint paint;
      paint.setShader(glass);
      canvas->drawRect(tgfx::Rect::MakeXYWH(left - 20.f, bottle.top * kImageHeight - 20.f, span + 40.f,
                                            (bottle.empty - bottle.top) * kImageHeight + 60.f),
                       paint);
    }
  }
}

- (void)drawGlints:(tgfx::Canvas *)canvas bottle:(const Bottle &)bottle {
  float left = bottle.left * kImageWidth, span = (bottle.right - bottle.left) * kImageWidth;
  for (const auto &glint : _glints) {
    float life = glint.t / 0.9f;
    float s = std::sin(life * (float)M_PI);
    float size = 28.f * s;
    float x = left + glint.x * span, y = (bottle.full + (bottle.empty - bottle.full) * glint.y) * kImageHeight;
    tgfx::Path star;
    star.moveTo(x, y - size);
    star.quadTo(x, y, x + size * 0.3f, y);
    star.quadTo(x, y, x, y + size);
    star.quadTo(x, y, x - size * 0.3f, y);
    star.quadTo(x, y, x, y - size);
    star.close();
    tgfx::Paint paint;
    paint.setBlendMode(tgfx::BlendMode::PlusLighter);
    paint.setColor(tgfx::Color{1.f, 1.f, 1.f, 0.9f * s});
    canvas->save();
    canvas->translate(x, y);
    canvas->rotate(life * 40.f);
    canvas->translate(-x, -y);
    canvas->drawPath(star, paint);
    canvas->restore();
  }
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  auto found = bottles().find(_kind.UTF8String ?: "");
  if (found == bottles().end()) return;
  const Bottle &bottle = found->second;
  float w = (float)size.width, h = (float)size.height;
  // Leave a margin so the light fades out before the view's edge.
  float fit = std::min(w / kImageWidth, h / kImageHeight) * 0.9f;
  float ox = (w - kImageWidth * fit) / 2.f, oy = (h - kImageHeight * fit) / 2.f;
  if (_auraNow > 0.01f || _glowNow > 0.01f) [self drawAura:canvas bottle:bottle size:size fit:fit x:ox y:oy];
  canvas->translate(ox, oy);
  canvas->scale(fit, fit);
  [self drawLiquid:canvas bottle:bottle];
  canvas->drawImageRect(bottle.glass, tgfx::Rect::MakeWH(kImageWidth, kImageHeight), {}, nullptr);
  [self drawGlints:canvas bottle:bottle];
}

- (void)drawAura:(tgfx::Canvas *)canvas
          bottle:(const Bottle &)bottle
            size:(CGSize)size
             fit:(float)fit
               x:(float)ox
               y:(float)oy {
  float left = bottle.left * kImageWidth, right = bottle.right * kImageWidth;
  float cx = (left + right) / 2.f * fit + ox;
  float rx = (right - left) / 2.f * fit;
  float top = bottle.full * kImageHeight, bottom = bottle.empty * kImageHeight;
  float cy = (top + bottom) / 2.f * fit + oy;
  float ry = (bottom - top) / 2.f * fit;
  float floorY = (bottom + 18.f) * fit + oy;
  float time = _animating && !UIAccessibilityIsReduceMotionEnabled() ? self.time : 0.f;
  float seed = (float)(std::hash<std::string>{}(_kind.UTF8String ?: "") % 97) / 97.f;
  static const std::string preamble = noisePreamble();
  static const std::vector<std::string> names = noiseNames();
  float scale = (float)UIScreen.mainScreen.scale;
  auto shader = program(kAura,
                        {
                            uniform("uSize", {(float)size.width, (float)size.height, 1.f / std::max(scale, 1.f)}),
                            uniform("uBody", {cx, cy, std::max(rx, ry * 0.8f), std::max(ry, rx * 0.8f)}),
                            uniform("uFloor", {cx, floorY, rx}),
                            uniform("uI", {_auraNow, _glowNow, time, seed}),
                            uniform("uTop", _top),
                            uniform("uBase", mix(_top, _base, 0.5f, 1.f)),
                        },
                        preamble, names);
  if (!shader) return;
  tgfx::Paint paint;
  paint.setShader(shader);
  canvas->drawRect(tgfx::Rect::MakeWH((float)size.width, (float)size.height), paint);
}

@end
