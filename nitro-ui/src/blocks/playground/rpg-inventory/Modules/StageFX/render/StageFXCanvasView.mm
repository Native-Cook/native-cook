#import "StageFXCanvasView.h"

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

#include <algorithm>
#include <cmath>
#include <memory>
#include <random>
#include <vector>

#include "tgfx/core/Canvas.h"
#include "tgfx/core/Color.h"
#include "tgfx/core/ImageFilter.h"
#include "tgfx/core/Paint.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/Point.h"
#include "tgfx/core/Rect.h"
#include "tgfx/core/Shader.h"
#include "tgfx/core/Surface.h"
#include "tgfx/gpu/Context.h"
#include "tgfx/gpu/Device.h"
#include "tgfx/gpu/metal/MetalWindow.h"

namespace {

constexpr float kPi = 3.14159265f;
constexpr int kBeams = 5;
constexpr int kMotes = 90;

struct Ring {
  float x, y, t;
};

struct Flash {
  float x, y, t;
};

struct Piece {
  float x, y, vx, vy, rotation, spin, flip, flipSpeed, life, width, height;
  tgfx::Color color;
};

struct Mote {
  float x, y, vx, vy, phase, size;
};

struct Beam {
  float angle, length, startHalf, endHalf;
  tgfx::Color color;
};

tgfx::Color rgb(uint32_t hex, float alpha) {
  return tgfx::Color{static_cast<float>((hex >> 16) & 0xFF) / 255.f,
                     static_cast<float>((hex >> 8) & 0xFF) / 255.f,
                     static_cast<float>(hex & 0xFF) / 255.f, alpha};
}

tgfx::Color withAlpha(tgfx::Color color, float alpha) {
  color.alpha = std::clamp(alpha, 0.f, 1.f);
  return color;
}

float mix(float a, float b, float t) {
  return a + (b - a) * t;
}

// Frame-rate independent exponential approach.
float approach(float current, float target, float rate, float dt) {
  return target + (current - target) * std::exp(-rate * dt);
}

}  // namespace

@interface StageFXLinkProxy : NSObject
@property(nonatomic, weak) StageFXCanvasView* target;
@end

@interface StageFXCanvasView ()
- (void)tick:(CADisplayLink*)link;
@end

@implementation StageFXLinkProxy
- (void)tick:(CADisplayLink*)link {
  [self.target tick:link];
}
@end

@implementation StageFXCanvasView {
  std::shared_ptr<tgfx::MetalWindow> _window;
  std::shared_ptr<tgfx::Surface> _surface;
  CADisplayLink* _link;
  CFTimeInterval _lastTimestamp;
  float _time;
  float _lightsNow;
  float _aimNow;
  float _aimXNow;
  float _aimYNow;
  float _scale;
  std::vector<Ring> _rings;
  std::vector<Flash> _flashes;
  std::vector<Piece> _pieces;
  std::vector<Mote> _motes;
  std::mt19937 _random;
  BOOL _presentedEmpty;
}

+ (Class)layerClass {
  return [CAMetalLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.userInteractionEnabled = NO;
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
    CAMetalLayer* layer = (CAMetalLayer*)self.layer;
    layer.opaque = NO;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.framebufferOnly = YES;
    _scale = 3;
    _reach = 300;
    _random.seed(13);
  }
  return self;
}

- (void)dealloc {
  [_link invalidate];
}

#pragma mark - Targets

- (void)setLights:(CGFloat)lights {
  _lights = lights;
  [self wake];
}

- (void)setAim:(CGFloat)aim {
  _aim = aim;
  [self wake];
}

- (void)setAimX:(CGFloat)aimX {
  _aimX = aimX;
  [self wake];
}

- (void)setAimY:(CGFloat)aimY {
  _aimY = aimY;
  [self wake];
}

- (void)pulseAtX:(CGFloat)x y:(CGFloat)y {
  _rings.push_back({static_cast<float>(x), static_cast<float>(y), 0.f});
  _rings.push_back({static_cast<float>(x), static_cast<float>(y), -0.16f});
  [self wake];
}

- (void)burstAtX:(CGFloat)x y:(CGFloat)y {
  static const uint32_t palette[] = {0xB56CFF, 0xFF5FD2, 0xFFD36B, 0xFFFFFF, 0x7A5CFF, 0x6BE4FF};
  std::uniform_real_distribution<float> unit(0.f, 1.f);
  for (int i = 0; i < 160; i++) {
    float angle = (-90.f + (unit(_random) * 2.f - 1.f) * 62.f) * kPi / 180.f;
    float speed = mix(520.f, 1250.f, unit(_random));
    Piece piece;
    piece.x = static_cast<float>(x) + (unit(_random) - 0.5f) * 40.f;
    piece.y = static_cast<float>(y);
    piece.vx = std::cos(angle) * speed;
    piece.vy = std::sin(angle) * speed;
    piece.rotation = unit(_random) * 2.f * kPi;
    piece.spin = (unit(_random) * 2.f - 1.f) * 9.f;
    piece.flip = unit(_random) * 2.f * kPi;
    piece.flipSpeed = mix(5.f, 15.f, unit(_random));
    piece.life = -unit(_random) * 0.12f;
    piece.width = mix(5.f, 8.5f, unit(_random));
    piece.height = mix(8.f, 14.f, unit(_random));
    piece.color = rgb(palette[i % 6], 1.f);
    _pieces.push_back(piece);
  }
  _flashes.push_back({static_cast<float>(x), static_cast<float>(y), 0.f});
  _rings.push_back({static_cast<float>(x), static_cast<float>(y), 0.f});
  [self wake];
}

#pragma mark - Lifecycle

- (void)didMoveToWindow {
  [super didMoveToWindow];
  if (self.window != nil) {
    if (_link == nil) {
      StageFXLinkProxy* proxy = [StageFXLinkProxy new];
      proxy.target = self;
      _link = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(tick:)];
      _link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
      [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    _lastTimestamp = 0;
    [self wake];
  } else {
    [_link invalidate];
    _link = nil;
  }
}

- (void)layoutSubviews {
  [super layoutSubviews];
  CGFloat scale = self.window.screen.scale ?: UIScreen.mainScreen.scale;
  CGSize size = self.bounds.size;
  if (size.width < 1 || size.height < 1) {
    return;
  }
  CAMetalLayer* layer = (CAMetalLayer*)self.layer;
  layer.contentsScale = scale;
  CGSize drawable = CGSizeMake(std::round(size.width * scale), std::round(size.height * scale));
  if (!CGSizeEqualToSize(layer.drawableSize, drawable)) {
    layer.drawableSize = drawable;
    _surface = nullptr;
  }
  _scale = static_cast<float>(scale);
  if (_window == nullptr) {
    _window = tgfx::MetalWindow::MakeFrom(layer);
  }
  [self wake];
}

- (void)wake {
  _presentedEmpty = NO;
  if (_link != nil) {
    _link.paused = NO;
  }
}

- (BOOL)isBusy {
  return _lights > 0.001 || _lightsNow > 0.002 || !_rings.empty() || !_flashes.empty() ||
         !_pieces.empty();
}

#pragma mark - Simulation

- (void)tick:(CADisplayLink*)link {
  float dt = _lastTimestamp > 0 ? static_cast<float>(link.timestamp - _lastTimestamp) : 1.f / 60.f;
  _lastTimestamp = link.timestamp;
  dt = std::clamp(dt, 0.f, 1.f / 30.f);
  _time += dt;

  // Lights warm up slowly and cut fast, so they never trail a camera move.
  float lightRate = _lights < _lightsNow ? 9.f : 2.6f;
  _lightsNow = approach(_lightsNow, static_cast<float>(_lights), lightRate, dt);
  if (_aimNow < 0.02f) {
    _aimXNow = static_cast<float>(_aimX);
    _aimYNow = static_cast<float>(_aimY);
  }
  _aimNow = approach(_aimNow, static_cast<float>(_aim), _aim < _aimNow ? 7.f : 3.4f, dt);
  _aimXNow = approach(_aimXNow, static_cast<float>(_aimX), 6.f, dt);
  _aimYNow = approach(_aimYNow, static_cast<float>(_aimY), 6.f, dt);

  for (auto& ring : _rings) ring.t += dt;
  _rings.erase(std::remove_if(_rings.begin(), _rings.end(), [](const Ring& r) { return r.t > 1.f; }),
               _rings.end());
  for (auto& flash : _flashes) flash.t += dt;
  _flashes.erase(std::remove_if(_flashes.begin(), _flashes.end(),
                                [](const Flash& f) { return f.t > 0.7f; }),
                 _flashes.end());
  float height = static_cast<float>(self.bounds.size.height);
  float drag = std::exp(-1.5f * dt);
  for (auto& piece : _pieces) {
    piece.life += dt;
    if (piece.life < 0) continue;
    piece.vy += 1500.f * dt;
    piece.vx *= drag;
    piece.vy *= drag;
    piece.x += piece.vx * dt;
    piece.y += piece.vy * dt;
    piece.rotation += piece.spin * dt;
    piece.flip += piece.flipSpeed * dt;
  }
  _pieces.erase(std::remove_if(_pieces.begin(), _pieces.end(),
                               [height](const Piece& p) {
                                 return p.life > 3.f || p.y > height + 60.f;
                               }),
                _pieces.end());

  if (![self isBusy]) {
    if (!_presentedEmpty) {
      [self render];
      _presentedEmpty = YES;
    }
    link.paused = YES;
    return;
  }
  [self render];
}

- (void)beams:(Beam*)beams {
  static const uint32_t colors[kBeams] = {0x9B5CFF, 0xFF6AD5, 0xF4ECFF, 0x7C7BFF, 0xD77BFF};
  float ox = static_cast<float>(_originX), oy = static_cast<float>(_originY);
  float dx = _aimXNow - ox, dy = std::max(_aimYNow - oy, 1.f);
  float aimAngle = std::atan2(dx, dy);
  float aimDistance = std::hypot(dx, dy);
  float reach = static_cast<float>(_reach);
  for (int i = 0; i < kBeams; i++) {
    float lane = static_cast<float>(i) - (kBeams - 1) / 2.f;
    float sweep = std::sin(_time * 0.55f + i * 1.7f) * 0.30f + std::sin(_time * 0.21f + i) * 0.12f;
    float free = lane * 0.34f + sweep;
    Beam& beam = beams[i];
    beam.angle = mix(free, aimAngle + lane * 0.028f, _aimNow);
    beam.length = mix(reach * (0.92f + 0.08f * std::sin(_time * 0.9f + i)), aimDistance + 6.f, _aimNow);
    beam.startHalf = 3.5f;
    beam.endHalf = mix(34.f + 9.f * std::sin(_time * 0.8f + i * 2.1f), 12.f, _aimNow);
    beam.color = rgb(colors[i], 1.f);
  }
}

#pragma mark - Drawing

- (void)drawBeams:(const Beam*)beams canvas:(tgfx::Canvas*)canvas widen:(float)widen alpha:(float)alpha {
  float ox = static_cast<float>(_originX), oy = static_cast<float>(_originY);
  for (int i = 0; i < kBeams; i++) {
    const Beam& beam = beams[i];
    float start = beam.startHalf * widen, end = beam.endHalf * widen, length = beam.length;
    tgfx::Path path;
    path.moveTo(-start, 0.f);
    path.lineTo(start, 0.f);
    path.lineTo(end, length);
    path.quadTo(0.f, length + end * 0.45f, -end, length);
    path.close();
    auto shader = tgfx::Shader::MakeLinearGradient(
        tgfx::Point::Make(0.f, 0.f), tgfx::Point::Make(0.f, length + end * 0.45f),
        {withAlpha(beam.color, alpha), withAlpha(beam.color, alpha * 0.38f),
         withAlpha(beam.color, 0)},
        {0.f, 0.55f, 1.f});
    tgfx::Paint paint;
    paint.setShader(shader);
    paint.setBlendMode(tgfx::BlendMode::PlusLighter);
    canvas->save();
    canvas->translate(ox, oy);
    canvas->rotate(-beam.angle * 180.f / kPi);
    canvas->drawPath(path, paint);
    canvas->restore();
  }
}

- (void)drawMotes:(const Beam*)beams canvas:(tgfx::Canvas*)canvas {
  float width = static_cast<float>(self.bounds.size.width);
  float ox = static_cast<float>(_originX), oy = static_cast<float>(_originY);
  float reach = static_cast<float>(_reach);
  if (_motes.empty()) {
    std::uniform_real_distribution<float> unit(0.f, 1.f);
    for (int i = 0; i < kMotes; i++) {
      _motes.push_back({unit(_random) * width, oy + unit(_random) * reach,
                        (unit(_random) - 0.5f) * 8.f, -mix(3.f, 12.f, unit(_random)),
                        unit(_random) * 6.28f, mix(0.6f, 1.7f, unit(_random))});
    }
  }
  tgfx::Paint paint;
  paint.setBlendMode(tgfx::BlendMode::PlusLighter);
  for (auto& mote : _motes) {
    mote.x += mote.vx / 60.f;
    mote.y += mote.vy / 60.f;
    if (mote.y < oy) mote.y += reach;
    if (mote.x < 0) mote.x += width;
    if (mote.x > width) mote.x -= width;
    float mx = mote.x - ox, my = mote.y - oy;
    float distance = std::hypot(mx, my);
    float angle = std::atan2(mx, std::max(my, 0.1f));
    float light = 0;
    for (int i = 0; i < kBeams; i++) {
      const Beam& beam = beams[i];
      if (distance > beam.length) continue;
      float along = distance / beam.length;
      float half = mix(beam.startHalf, beam.endHalf, along);
      float lateral = distance * std::sin(angle - beam.angle);
      float inside = std::exp(-(lateral * lateral) / (half * half) * 1.6f) * (1.f - along * 0.7f);
      light = std::max(light, inside);
    }
    float twinkle = 0.55f + 0.45f * std::sin(_time * 3.1f + mote.phase);
    float alpha = light * twinkle * _lightsNow;
    if (alpha < 0.02f) continue;
    paint.setColor(tgfx::Color{1.f, 0.96f, 1.f, std::min(alpha, 1.f)});
    canvas->drawCircle(mote.x, mote.y, mote.size, paint);
  }
}

- (void)drawSpot:(tgfx::Canvas*)canvas {
  if (_aimNow < 0.01f || _lightsNow < 0.01f) return;
  float strength = _aimNow * _lightsNow;
  float radius = 30.f + 3.5f * std::sin(_time * 4.2f);
  canvas->save();
  canvas->translate(_aimXNow, _aimYNow);
  canvas->scale(1.f, 0.66f);
  tgfx::Paint paint;
  paint.setBlendMode(tgfx::BlendMode::PlusLighter);
  paint.setShader(tgfx::Shader::MakeRadialGradient(
      tgfx::Point::Make(0.f, 0.f), radius,
      {tgfx::Color{1.f, 1.f, 1.f, 0.85f * strength}, rgb(0xC08BFF, 0.5f * strength),
       rgb(0x8A3CFF, 0.f)},
      {0.f, 0.42f, 1.f}));
  canvas->drawCircle(0.f, 0.f, radius, paint);
  canvas->restore();
}

- (void)drawRings:(tgfx::Canvas*)canvas {
  for (const auto& ring : _rings) {
    if (ring.t < 0) continue;
    float e = 1.f - std::pow(1.f - std::min(ring.t / 0.9f, 1.f), 3.f);
    float alpha = std::pow(std::max(1.f - ring.t / 0.9f, 0.f), 1.5f);
    tgfx::Paint paint;
    paint.setStyle(tgfx::PaintStyle::Stroke);
    paint.setStrokeWidth(mix(3.2f, 0.6f, e));
    paint.setColor(tgfx::Color{0.93f, 0.85f, 1.f, alpha * 0.95f});
    paint.setBlendMode(tgfx::BlendMode::PlusLighter);
    canvas->save();
    canvas->translate(ring.x, ring.y);
    canvas->scale(1.f, 0.8f);
    canvas->drawCircle(0.f, 0.f, mix(6.f, 74.f, e), paint);
    canvas->restore();
  }
  for (const auto& flash : _flashes) {
    float e = 1.f - std::pow(1.f - std::min(flash.t / 0.7f, 1.f), 3.f);
    float alpha = std::pow(std::max(1.f - flash.t / 0.7f, 0.f), 2.f);
    float radius = mix(40.f, 420.f, e);
    tgfx::Paint paint;
    paint.setBlendMode(tgfx::BlendMode::PlusLighter);
    paint.setShader(tgfx::Shader::MakeRadialGradient(
        tgfx::Point::Make(flash.x, flash.y), radius,
        {tgfx::Color{1.f, 1.f, 1.f, 0.7f * alpha}, rgb(0xB56CFF, 0.35f * alpha),
         rgb(0x7A2CFF, 0.f)},
        {0.f, 0.35f, 1.f}));
    canvas->drawCircle(flash.x, flash.y, radius, paint);
  }
}

- (void)drawPieces:(tgfx::Canvas*)canvas {
  tgfx::Paint paint;
  for (const auto& piece : _pieces) {
    if (piece.life < 0) continue;
    float fade = std::clamp((3.f - piece.life) / 0.6f, 0.f, 1.f);
    float face = std::cos(piece.flip);
    // The back of a flipping piece is a little darker, so the flutter reads as a turn.
    float shade = face >= 0 ? 1.f : 0.72f;
    paint.setColor(tgfx::Color{piece.color.red * shade, piece.color.green * shade,
                               piece.color.blue * shade, fade});
    canvas->save();
    canvas->translate(piece.x, piece.y);
    canvas->rotate(piece.rotation * 180.f / kPi);
    canvas->scale(std::max(std::abs(face), 0.08f), 1.f);
    canvas->drawRoundRect(tgfx::Rect::MakeXYWH(-piece.width / 2, -piece.height / 2, piece.width,
                                               piece.height),
                          1.2f, 1.2f, paint);
    canvas->restore();
  }
}

- (void)render {
  if (_window == nullptr) return;
  auto device = _window->getDevice();
  if (device == nullptr) return;
  auto* context = device->lockContext();
  if (context == nullptr) return;
  if (_surface == nullptr) {
    _surface = tgfx::Surface::MakeFrom(context, _window);
  }
  if (_surface == nullptr) {
    device->unlock();
    return;
  }
  auto* canvas = _surface->getCanvas();
  canvas->clear();
  canvas->save();
  canvas->scale(_scale, _scale);

  if (_lightsNow > 0.002f) {
    Beam beams[kBeams];
    [self beams:beams];
    // Haze: wide, soft cones.
    tgfx::Paint haze;
    haze.setImageFilter(tgfx::ImageFilter::Blur(22, 22));
    canvas->saveLayer(&haze);
    [self drawBeams:beams canvas:canvas widen:1.7f alpha:0.30f * _lightsNow];
    canvas->restore();
    // Beams: a soft body and a brighter core.
    tgfx::Paint body;
    body.setImageFilter(tgfx::ImageFilter::Blur(7, 7));
    canvas->saveLayer(&body);
    [self drawBeams:beams canvas:canvas widen:1.f alpha:0.55f * _lightsNow];
    [self drawBeams:beams canvas:canvas widen:0.3f alpha:0.6f * _lightsNow];
    canvas->restore();
    // The lamp itself.
    tgfx::Paint lamp;
    lamp.setBlendMode(tgfx::BlendMode::PlusLighter);
    float ox = static_cast<float>(_originX), oy = static_cast<float>(_originY);
    lamp.setShader(tgfx::Shader::MakeRadialGradient(
        tgfx::Point::Make(ox, oy), 46.f,
        {tgfx::Color{1.f, 1.f, 1.f, 0.75f * _lightsNow}, rgb(0xC48CFF, 0.3f * _lightsNow),
         rgb(0x7A2CFF, 0.f)},
        {0.f, 0.3f, 1.f}));
    canvas->drawCircle(ox, oy, 46.f, lamp);
    [self drawSpot:canvas];
    [self drawMotes:beams canvas:canvas];
  }
  [self drawRings:canvas];
  [self drawPieces:canvas];

  canvas->restore();
  auto recording = context->flush();
  if (recording != nullptr) {
    context->submit(std::move(recording));
  }
  device->unlock();
}

@end
