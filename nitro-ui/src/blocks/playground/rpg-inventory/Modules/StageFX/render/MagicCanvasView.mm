#import "MagicCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <algorithm>
#include <random>
#include <vector>

#include "tgfx/core/ImageFilter.h"
#include "tgfx/core/Paint.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/Point.h"
#include "tgfx/core/Shader.h"

using namespace tgfxview;

namespace {
enum Kind { Mote, Star, Dust };
struct Spark {
  float x, y, vx, vy, life, age, size, spin;
  Kind kind;
};
struct Ring {
  float x, y, age, life, radius;
};
bool calm() {
  return UIAccessibilityIsReduceMotionEnabled();
}
}  // namespace

@implementation MagicCanvasView {
  float _now, _sparkClock, _moteClock, _dustClock;
  tgfx::Color _color, _target;
  BOOL _primed;
  std::vector<Spark> _sparks;
  std::vector<Ring> _rings;
  BOOL _seeded;
  std::mt19937 _random;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    _tint = @"#49C4FF";
    _color = _target = parse(_tint, tgfx::Color::White());
    _originX = 0.5;
    _originY = 0.3;
    _reach = 180;
    _rays = 1;
    _sparkle = 1;
    _random.seed((unsigned)arc4random());
  }
  return self;
}

- (void)setIntensity:(CGFloat)v {
  _intensity = v;
  [self wake];
}
- (void)setTint:(NSString *)v {
  _tint = [v copy];
  _target = parse(v, _target);
  if (!_primed) _color = _target;
  [self wake];
}
- (void)setOriginX:(CGFloat)v {
  _originX = v;
  [self wake];
}
- (void)setOriginY:(CGFloat)v {
  _originY = v;
  [self wake];
}
- (void)setReach:(CGFloat)v {
  _reach = v;
  [self wake];
}
- (void)setRays:(CGFloat)v {
  _rays = v;
  [self wake];
}
- (void)setSparkle:(CGFloat)v {
  _sparkle = v;
  [self wake];
}
- (void)setDust:(CGFloat)v {
  _dust = v;
  [self wake];
}

- (tgfx::Point)origin {
  return tgfx::Point::Make((float)(self.bounds.size.width * _originX), (float)(self.bounds.size.height * _originY));
}

- (void)burst {
  auto o = [self origin];
  [self burstAtX:o.x y:o.y power:1];
}

- (void)burstAtX:(CGFloat)x y:(CGFloat)y power:(CGFloat)power {
  if (calm()) return;
  std::uniform_real_distribution<float> unit(0.f, 1.f);
  float p = (float)power;
  int count = (int)(46.f * p);
  for (int i = 0; i < count; i++) {
    float a = unit(_random) * 6.2832f, v = (90.f + unit(_random) * 260.f) * (0.6f + 0.4f * p);
    _sparks.push_back({(float)x, (float)y, std::cos(a) * v, std::sin(a) * v, 0.7f + unit(_random) * 0.6f, 0.f,
                       2.5f + unit(_random) * 5.f, unit(_random) * 3.f, unit(_random) < 0.55f ? Star : Mote});
  }
  _rings.push_back({(float)x, (float)y, 0.f, 0.62f, 70.f * (0.5f + 0.5f * p)});
  _rings.push_back({(float)x, (float)y, -0.09f, 0.7f, 110.f * (0.5f + 0.5f * p)});
  [self wake];
}

- (BOOL)step:(float)dt {
  BOOL still = calm();
  _primed = YES;
  // The light changes colour like a lamp fading over, not a switch.
  float k = 1.f - std::exp(-5.f * dt);
  _color.red += (_target.red - _color.red) * k;
  _color.green += (_target.green - _color.green) * k;
  _color.blue += (_target.blue - _color.blue) * k;
  bool fading = std::fabs(_target.red - _color.red) + std::fabs(_target.green - _color.green) +
                    std::fabs(_target.blue - _color.blue) > 0.004f;
  _now = approach(_now, (float)_intensity, (float)_intensity > _now ? 3.6f : 5.f, dt);
  std::uniform_real_distribution<float> unit(0.f, 1.f);
  auto o = [self origin];
  float reach = (float)_reach;
  float w = (float)self.bounds.size.width, h = (float)self.bounds.size.height;
  if (!still && _now > 0.02f && _sparkle > 0.01) {
    _sparkClock -= dt * _now * (float)_sparkle;
    while (_sparkClock <= 0.f) {
      _sparkClock += 0.07f;
      // Stars ring the origin rather than fill it, so they never sit on the title there.
      float a = unit(_random) * 6.2832f, d = (0.7f + 0.3f * std::sqrt(unit(_random))) * reach * 0.85f;
      _sparks.push_back({o.x + std::cos(a) * d, o.y + std::sin(a) * d * 0.7f, 0.f, -6.f, 0.6f + unit(_random) * 0.9f,
                         0.f, 2.f + unit(_random) * 4.5f, unit(_random) * 3.f, Star});
    }
    _moteClock -= dt * _now * (float)_sparkle;
    while (_moteClock <= 0.f) {
      _moteClock += 0.12f;
      _sparks.push_back({o.x + (unit(_random) * 2.f - 1.f) * reach, o.y + reach * (0.2f + unit(_random) * 0.6f),
                         (unit(_random) * 2.f - 1.f) * 6.f, -(18.f + unit(_random) * 26.f), 1.8f + unit(_random) * 1.4f,
                         0.f, 1.f + unit(_random) * 1.6f, 0.f, Mote});
    }
  }
  if (!still && _dust > 0.01 && w > 1.f && h > 1.f) {
    // Seed a field on first show, so dust is already in the air instead of streaming in.
    if (!_seeded) {
      _seeded = YES;
      int n = (int)(w * h / 9000.f * (float)_dust);
      for (int i = 0; i < n; i++) {
        _sparks.push_back({unit(_random) * w, unit(_random) * h, (unit(_random) * 2.f - 1.f) * 5.f,
                           -(3.f + unit(_random) * 9.f), 4.f + unit(_random) * 5.f, unit(_random) * 3.f,
                           0.4f + unit(_random) * 0.85f, unit(_random) * 6.28f, Dust});
      }
    }
    _dustClock -= dt * (float)_dust * w * h / 400000.f;
    while (_dustClock <= 0.f) {
      _dustClock += 0.1f;
      _sparks.push_back({unit(_random) * w, unit(_random) * h, (unit(_random) * 2.f - 1.f) * 5.f,
                         -(3.f + unit(_random) * 9.f), 4.f + unit(_random) * 5.f, 0.f, 0.4f + unit(_random) * 0.85f,
                         unit(_random) * 6.28f, Dust});
    }
  }
  for (auto &s : _sparks) {
    s.age += dt;
    s.x += s.vx * dt;
    s.y += s.vy * dt;
    float drag = std::exp(-3.2f * dt);
    if (s.kind == Star && (std::fabs(s.vx) > 20.f || std::fabs(s.vy) > 20.f)) {
      s.vx *= drag;
      s.vy = s.vy * drag + 40.f * dt;
    }
  }
  _sparks.erase(std::remove_if(_sparks.begin(), _sparks.end(), [](const Spark &s) { return s.age >= s.life; }),
                _sparks.end());
  for (auto &r : _rings) r.age += dt;
  _rings.erase(std::remove_if(_rings.begin(), _rings.end(), [](const Ring &r) { return r.age >= r.life; }),
               _rings.end());
  if (still) return fading || std::fabs(_now - (float)_intensity) > 0.003f || !_sparks.empty() || !_rings.empty();
  return fading || _now > 0.005f || (float)_intensity > 0.f || _dust > 0.01 || !_sparks.empty() || !_rings.empty();
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  auto o = [self origin];
  float reach = (float)_reach, I = _now;
  float time = calm() ? 0.f : self.time;
  tgfx::Color white = tgfx::Color::White();
  if (I > 0.01f) {
    // Bloom.
    tgfx::Paint bloom;
    bloom.setBlendMode(tgfx::BlendMode::PlusLighter);
    bloom.setShader(tgfx::Shader::MakeRadialGradient(
        o, reach, {mix(_color, white, 0.6f, 0.7f * I), withAlpha(_color, 0.28f * I), withAlpha(_color, 0.f)},
        {0.f, 0.35f, 1.f}));
    canvas->drawCircle(o.x, o.y, reach, bloom);
    // God rays: thin wedges that breathe and turn slowly.
    tgfx::Paint ray;
    ray.setBlendMode(tgfx::BlendMode::PlusLighter);
    ray.setShader(tgfx::Shader::MakeRadialGradient(
        o, reach * 1.5f, {mix(_color, white, 0.7f, 0.5f * I), withAlpha(_color, 0.f)}, {0.f, 1.f}));
    ray.setImageFilter(tgfx::ImageFilter::Blur(4.f, 4.f));
    for (int i = 0; _rays > 0.01 && i < 12; i++) {
      float a = i * 0.5236f + time * 0.06f * (i % 2 ? 1.f : -1.f);
      float spread = 0.035f + 0.025f * std::sin(time * 0.9f + i * 1.7f);
      float len = reach * (1.0f + 0.4f * std::sin(time * 0.6f + i * 2.3f));
      tgfx::Path wedge;
      wedge.moveTo(o.x, o.y);
      wedge.lineTo(o.x + std::cos(a - spread) * len, o.y + std::sin(a - spread) * len);
      wedge.lineTo(o.x + std::cos(a + spread) * len, o.y + std::sin(a + spread) * len);
      wedge.close();
      ray.setAlpha((0.45f + 0.35f * std::sin(time * 1.3f + i * 0.9f)) * (float)_rays);
      canvas->drawPath(wedge, ray);
    }
  }
  for (const auto &r : _rings) {
    if (r.age < 0.f) continue;
    float t = r.age / r.life, e = 1.f - std::pow(1.f - t, 3.f);
    float radius = r.radius * e, fade = std::pow(1.f - t, 1.6f);
    if (t < 0.35f) {
      float f = 1.f - t / 0.35f;
      tgfx::Paint flash;
      flash.setBlendMode(tgfx::BlendMode::PlusLighter);
      flash.setShader(tgfx::Shader::MakeRadialGradient(
          tgfx::Point::Make(r.x, r.y), r.radius * 0.55f,
          {mix(_color, white, 0.7f, 0.85f * f), withAlpha(_color, 0.3f * f), withAlpha(_color, 0.f)}, {0.f, 0.4f, 1.f}));
      canvas->drawCircle(r.x, r.y, r.radius * 0.55f, flash);
    }
    tgfx::Paint glow;
    glow.setBlendMode(tgfx::BlendMode::PlusLighter);
    glow.setStyle(tgfx::PaintStyle::Stroke);
    glow.setStrokeWidth(10.f * (1.f - t) + 2.f);
    glow.setColor(withAlpha(_color, 0.55f * fade));
    glow.setImageFilter(tgfx::ImageFilter::Blur(6.f, 6.f));
    canvas->drawCircle(r.x, r.y, radius, glow);
    tgfx::Paint core;
    core.setBlendMode(tgfx::BlendMode::PlusLighter);
    core.setStyle(tgfx::PaintStyle::Stroke);
    core.setStrokeWidth(2.2f * (1.f - t) + 0.6f);
    core.setColor(mix(_color, white, 0.65f, 0.9f * fade));
    canvas->drawCircle(r.x, r.y, radius, core);
  }
  for (const auto &s : _sparks) {
    float t = s.age / s.life;
    float a = std::sin(t * (float)M_PI);
    tgfx::Paint paint;
    paint.setBlendMode(tgfx::BlendMode::PlusLighter);
    if (s.kind == Dust) {
      float twinkle = 0.55f + 0.45f * std::sin(time * 2.4f + s.spin * 3.f);
      tgfx::Paint soft;
      soft.setBlendMode(tgfx::BlendMode::PlusLighter);
      soft.setShader(tgfx::Shader::MakeRadialGradient(
          tgfx::Point::Make(s.x, s.y), s.size * 3.f,
          {mix(_color, white, 0.5f, 0.5f * a * twinkle), withAlpha(_color, 0.f)}, {0.f, 1.f}));
      canvas->drawCircle(s.x, s.y, s.size * 3.f, soft);
      continue;
    }
    if (s.kind == Mote) {
      paint.setColor(mix(_color, white, 0.6f, 0.7f * a));
      canvas->drawCircle(s.x, s.y, s.size, paint);
      continue;
    }
    // Ambient stars twinkle; burst stars streak while they fly and settle into twinkles.
    float twinkle = s.vx == 0.f ? 0.72f + 0.28f * std::sin(time * 17.f + s.spin * 7.f) : 1.f;
    a *= twinkle;
    float r = s.size * (0.4f + 0.6f * a);
    float speed = std::sqrt(s.vx * s.vx + s.vy * s.vy);
    if (speed > 60.f) {
      float trail = std::min(speed * 0.045f, 18.f);
      tgfx::Point head = tgfx::Point::Make(s.x, s.y),
                  tail = tgfx::Point::Make(s.x - s.vx / speed * trail, s.y - s.vy / speed * trail);
      tgfx::Paint streak;
      streak.setBlendMode(tgfx::BlendMode::PlusLighter);
      streak.setStyle(tgfx::PaintStyle::Stroke);
      streak.setLineCap(tgfx::LineCap::Round);
      streak.setStrokeWidth(r * 0.7f);
      streak.setShader(tgfx::Shader::MakeLinearGradient(tail, head, {withAlpha(_color, 0.f), mix(_color, white, 0.6f, 0.8f * a)},
                                                        {0.f, 1.f}));
      tgfx::Path path;
      path.moveTo(tail);
      path.lineTo(head);
      canvas->drawPath(path, streak);
    }
    tgfx::Paint halo;
    halo.setBlendMode(tgfx::BlendMode::PlusLighter);
    halo.setShader(tgfx::Shader::MakeRadialGradient(tgfx::Point::Make(s.x, s.y), r * 2.6f,
                                                    {withAlpha(_color, 0.45f * a), withAlpha(_color, 0.f)}, {0.f, 1.f}));
    canvas->drawCircle(s.x, s.y, r * 2.6f, halo);
    // A lens sparkle: long thin cross, short diagonal spikes, a white-hot core.
    auto spike = [&](float len, float thick) {
      tgfx::Path star;
      star.moveTo(s.x, s.y - len);
      star.quadTo(s.x, s.y, s.x + thick, s.y);
      star.quadTo(s.x, s.y, s.x, s.y + len);
      star.quadTo(s.x, s.y, s.x - thick, s.y);
      star.quadTo(s.x, s.y, s.x, s.y - len);
      star.close();
      return star;
    };
    canvas->save();
    canvas->translate(s.x, s.y);
    canvas->rotate(s.spin * 30.f + t * 50.f);
    canvas->translate(-s.x, -s.y);
    paint.setColor(mix(_color, white, 0.75f, a));
    canvas->drawPath(spike(r * 2.1f, r * 1.5f), paint);
    canvas->translate(s.x, s.y);
    canvas->rotate(45.f);
    canvas->translate(-s.x, -s.y);
    paint.setColor(mix(_color, white, 0.5f, 0.55f * a));
    canvas->drawPath(spike(r * 0.95f, r * 0.8f), paint);
    tgfx::Paint core;
    core.setBlendMode(tgfx::BlendMode::PlusLighter);
    core.setShader(tgfx::Shader::MakeRadialGradient(tgfx::Point::Make(s.x, s.y), r * 0.6f,
                                                    {tgfx::Color{1.f, 1.f, 1.f, a}, tgfx::Color{1.f, 1.f, 1.f, 0.f}}, {0.f, 1.f}));
    canvas->drawCircle(s.x, s.y, r * 0.6f, core);
    canvas->restore();
  }
  // A canvas smaller than the screen fades its content out before its own bounds, so a
  // star, the bloom or a ring never ends on a hard seam over the UI around it.
  CGSize screen = UIScreen.mainScreen.bounds.size;
  if (size.width < screen.width - 1.0 || size.height < screen.height - 1.0) {
    fadeEdges(canvas, (float)size.width, (float)size.height, 14.f);
  }
}

@end
