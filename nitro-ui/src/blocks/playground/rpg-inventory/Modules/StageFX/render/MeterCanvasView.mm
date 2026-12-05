#import "MeterCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <algorithm>

#include "tgfx/core/Paint.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/Rect.h"
#include "tgfx/core/Shader.h"

using namespace tgfxview;

namespace {

// The bar is drawn inside the view, inset by this margin, so its halo and the sparks
// thrown off the leading edge have room to bleed out.
constexpr float kPad = 22.f;

// One fragment program draws the whole meter: the recessed track, the liquid-light fill
// with its travelling stripes, an energy current, a sheen, and the hot leading edge.
// Every edge is an analytic SDF, so the bar stays crisp at any size and value.
const char *kBody = R"(
highp vec2 pos = fragCoord;
vec2 size = uSize.xy;
float px = uSize.z;
vec2 p = pos - vec2(uPad, uPad);
vec2 bar = size - vec2(2.0 * uPad, 2.0 * uPad);
float h = bar.y;
float rTrack = h * 0.5;
float dTrack = roundBox(p - bar * 0.5, bar * 0.5, rTrack);

// Track: a recessed groove, darker under its top lip, a hairline catching light below.
float inTrack = 1.0 - smoothstep(-px, px, dTrack);
float lip = 1.0 - smoothstep(0.0, h * 0.55, p.y);
vec3 track = uTrack.rgb * (1.0 - 0.35 * lip);
track += vec3(0.05, 0.12, 0.18) * smoothstep(h * 0.4, h, p.y) * 0.35;
float rim = (1.0 - smoothstep(0.0, 1.2, abs(dTrack + 0.6))) * mix(0.18, 0.4, smoothstep(0.0, h, p.y));
vec3 col = track + vec3(0.25, 0.45, 0.6) * rim;
float alpha = inTrack;

// Fill.
float ins = uInset;
float fh = h - 2.0 * ins;
float fw = max(fh, (bar.x - 2.0 * ins) * uFill.x);
vec2 fc = vec2(ins + fw * 0.5, h * 0.5);
float dFill = roundBox(p - fc, vec2(fw * 0.5, fh * 0.5), fh * 0.5);
float inFill = (1.0 - smoothstep(-px, px, dFill)) * step(0.0005, uFill.x);
float u = (p.x - ins) / max(fw, 1.0);
float v = (p.y - ins) / max(fh, 1.0);

// Diagonal stripes that travel toward the leading edge, antialiased.
float period = uStripe.x;
float sx = (p.x + (fh - (p.y - ins)) * 0.9 - uTime * uStripe.y) / period;
float sf = fract(sx);
float aa = px * 1.5 / period;
float stripe = smoothstep(0.0, aa, sf) - smoothstep(0.5, 0.5 + aa, sf);

// A slow energy current: domain-warped noise drifting with the stripes.
vec2 q = vec2(p.x / 26.0 - uTime * 0.55, p.y / 9.0 + uTime * 0.12);
float warp = fbm(q + vec2(fbm(q * 0.7 + uTime * 0.2), 0.0));
float energy = smoothstep(0.35, 0.85, warp);

vec3 base = mix(uA.rgb, uB.rgb, stripe * 0.62);
base = mix(base, uB.rgb, energy * 0.22);
// Tube shading: a lit rim inside both edges, a glossy band on top.
float edge = 1.0 - smoothstep(0.0, 3.2, -dFill);
base += uB.rgb * edge * 0.45;
float gloss = (1.0 - smoothstep(0.05, 0.55, v)) * (1.0 - smoothstep(0.0, 0.18, v) * 0.35);
base = mix(base, vec3(1.0), gloss * 0.22);
// The leading edge burns brighter while the bar grows, and after a gain.
float head = smoothstep(fw - 34.0, fw + ins, p.x) ;
float heat = clamp(uFill.y * 0.6 + uFlash * 0.8 + 0.18 + 0.06 * sin(uTime * 2.6), 0.0, 1.2);
base = mix(base, vec3(0.86, 0.97, 1.0), head * head * heat * 0.55);
// The sheen: a soft diagonal band of light sweeping the fill.
float sweep = uGlint * (fw + 80.0) - 40.0;
float bx = (p.x + (p.y - h * 0.5) * 0.8 - sweep) / 13.0;
float band = exp(-bx * bx) * step(0.0, uGlint);
base = mix(base, vec3(1.0), band * 0.5);
base *= 1.0 + uFlash * 0.35;

col = mix(col, base, inFill);

// Halo: light spilling out around the fill and off its leading edge.
float glowD = max(dFill, 0.0);
float halo = exp(-glowD / 4.0) * (1.0 - inFill) * (0.2 + 0.5 * uFlash);
vec2 hp = (p - vec2(ins + fw - fh * 0.3, h * 0.5)) / vec2(fh * (1.0 + uFlash * 0.8), fh * (0.42 + uFlash * 0.3));
float hot = exp(-dot(hp, hp)) * heat * (1.0 - inFill) * 0.85;
// Everything outside the bar dies out before the view's edge, so no clipped seam shows.
float dView = min(min(pos.x, size.x - pos.x), min(pos.y, size.y - pos.y));
float fadeV = smoothstep(0.0, uPad * 0.85, dView);
halo *= fadeV;
hot *= fadeV;
vec3 glow = uB.rgb * halo + mix(uB.rgb, vec3(1.0), 0.55) * hot;
float ga = clamp(halo + hot, 0.0, 1.0) * step(0.0005, uFill.x);

vec3 outc = col * alpha + glow;
float outa = clamp(alpha + ga * (1.0 - alpha), 0.0, 1.0);
return vec4(outc, outa);
)";

const char *kPreamble = R"(
float roundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r, r);
  return length(max(q, vec2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
}
)";

struct Spark {
  float x, y, vx, vy, age, life, size;
};

}  // namespace

@implementation MeterCanvasView {
  float _now, _speed, _flash, _glintClock, _glint, _sparkClock;
  tgfx::Color _a, _b, _trackColor;
  BOOL _primed;
  std::vector<Spark> _sparks;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.maxFrameRate = 120;
    _tint = @"#0479D8";
    _tintEnd = @"#2AA6EC";
    _track = @"#071927";
    _a = parse(_tint, tgfx::Color::White());
    _b = parse(_tintEnd, tgfx::Color::White());
    _trackColor = parse(_track, tgfx::Color::Black());
    _glint = -1.f;
    _glintClock = 1.2f;
  }
  return self;
}

- (void)setValue:(CGFloat)value {
  _value = std::clamp(value, 0.0, 1.0);
  if (!_primed) _now = (float)_value;
  [self wake];
}
- (void)setTint:(NSString *)v {
  _tint = [v copy];
  _a = parse(v, _a);
  [self wake];
}
- (void)setTintEnd:(NSString *)v {
  _tintEnd = [v copy];
  _b = parse(v, _b);
  [self wake];
}
- (void)setTrack:(NSString *)v {
  _track = [v copy];
  _trackColor = parse(v, _trackColor);
  [self wake];
}
- (void)pulse {
  _flash = 1.f;
  _glint = 0.f;
  [self wake];
}

- (BOOL)step:(float)dt {
  _primed = YES;
  BOOL calm = UIAccessibilityIsReduceMotionEnabled();
  // A soft spring: about 0.7 s to settle, a whisper of overshoot, never a snap.
  spring(_now, _speed, (float)_value, 70.f, 15.5f, dt);
  _flash = approach(_flash, 0.f, 2.2f, dt);
  if (_glint >= 0.f) {
    _glint += dt / 1.25f;
    if (_glint > 1.f) _glint = -1.f;
  } else if (!calm) {
    _glintClock -= dt;
    if (_glintClock <= 0.f) {
      _glintClock = 3.4f;
      _glint = 0.f;
    }
  }
  // Sparks fly off the leading edge while it moves forward.
  float w = (float)self.bounds.size.width - 2.f * kPad, h = (float)self.bounds.size.height - 2.f * kPad;
  if (!calm && _speed > 0.04f && w > 0.f) {
    _sparkClock -= dt * std::min(_speed * 8.f, 3.f);
    while (_sparkClock <= 0.f) {
      _sparkClock += 0.035f;
      float ins = 3.f, fw = std::max(h - 2.f * ins, (w - 2.f * ins) * _now);
      float r1 = (float)arc4random_uniform(1000) / 1000.f, r2 = (float)arc4random_uniform(1000) / 1000.f;
      // Thrown ahead of the head and off its top and bottom, faster than the bar grows,
      // so the embers leave the fill instead of glittering inside it.
      _sparks.push_back({kPad + ins + fw + 1.f, kPad + ins + r1 * (h - 2.f * ins), 70.f + r2 * 130.f,
                         (r1 - 0.5f) * 170.f, 0.f, 0.28f + r2 * 0.3f, 0.8f + r1 * 1.2f});
    }
  }
  for (auto &s : _sparks) {
    s.age += dt;
    s.x += s.vx * dt;
    s.y += s.vy * dt;
    s.vx *= std::exp(-3.f * dt);
    s.vy = s.vy * std::exp(-3.f * dt) + 70.f * dt;
  }
  _sparks.erase(std::remove_if(_sparks.begin(), _sparks.end(), [](const Spark &s) { return s.age >= s.life; }),
                _sparks.end());
  // The stripes and the current always flow, unless motion is reduced.
  return !calm || std::fabs(_speed) > 0.001f || std::fabs(_now - (float)_value) > 0.001f || _flash > 0.01f ||
         _glint >= 0.f || !_sparks.empty();
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  float w = (float)size.width, h = (float)size.height;
  if (w < 2.f * kPad + 4.f || h < 2.f * kPad + 4.f) return;
  float scale = (float)UIScreen.mainScreen.scale;
  BOOL calm = UIAccessibilityIsReduceMotionEnabled();
  float time = calm ? 0.f : self.time;
  float growth = std::clamp(_speed * 2.5f, 0.f, 1.f);
  static const std::string body = kBody;
  static const std::string preamble = std::string(kPreamble) + noisePreamble();
  static const std::vector<std::string> names = [] {
    auto n = noiseNames();
    n.push_back("roundBox");
    return n;
  }();
  float inset = std::clamp((h - 2.f * kPad) * 0.14f, 2.f, 4.f);
  auto shader = program(body,
                        {
                            uniform("uSize", {w, h, 1.f / std::max(scale, 1.f)}),
                            uniform("uPad", {kPad}),
                            uniform("uInset", {inset}),
                            uniform("uFill", {std::clamp(_now, 0.f, 1.f), growth}),
                            uniform("uTime", {time}),
                            uniform("uFlash", {_flash}),
                            uniform("uGlint", {_glint}),
                            uniform("uStripe", {24.f, calm ? 0.f : 22.f}),
                            uniform("uA", _a),
                            uniform("uB", _b),
                            uniform("uTrack", _trackColor),
                        },
                        preamble, names);
  if (!shader) return;
  tgfx::Paint paint;
  paint.setShader(shader);
  canvas->drawRect(tgfx::Rect::MakeWH(w, h), paint);

  // Sparks are short streaks along their flight, hot white at the head, the bar's colour
  // in the tail: they read as embers thrown off the edge rather than dots.
  for (const auto &s : _sparks) {
    float t = s.age / s.life, a = std::sin(t * (float)M_PI) * (1.f - t * 0.4f);
    float speed = std::sqrt(s.vx * s.vx + s.vy * s.vy);
    float trail = std::clamp(speed * 0.06f, s.size, 14.f);
    float ux = speed > 0.01f ? s.vx / speed : 1.f, uy = speed > 0.01f ? s.vy / speed : 0.f;
    tgfx::Point head = tgfx::Point::Make(s.x, s.y), tail = tgfx::Point::Make(s.x - ux * trail, s.y - uy * trail);
    tgfx::Paint streak;
    streak.setBlendMode(tgfx::BlendMode::PlusLighter);
    streak.setStyle(tgfx::PaintStyle::Stroke);
    streak.setLineCap(tgfx::LineCap::Round);
    streak.setStrokeWidth(s.size * 0.9f);
    streak.setShader(tgfx::Shader::MakeLinearGradient(
        tail, head, {withAlpha(_b, 0.f), mix(_b, tgfx::Color::White(), 0.85f, 0.95f * a)}, {0.f, 1.f}));
    tgfx::Path path;
    path.moveTo(tail);
    path.lineTo(head);
    canvas->drawPath(path, streak);
    tgfx::Paint glow;
    glow.setBlendMode(tgfx::BlendMode::PlusLighter);
    glow.setShader(tgfx::Shader::MakeRadialGradient(head, s.size * 2.2f, {withAlpha(_b, 0.55f * a), withAlpha(_b, 0.f)},
                                                    {0.f, 1.f}));
    canvas->drawCircle(head.x, head.y, s.size * 2.2f, glow);
  }
  // Embers thrown past the padding fade out instead of being cut at the view's edge.
  fadeEdges(canvas, w, h, kPad - 2.f);
}

@end
