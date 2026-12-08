#import "TgfxCanvasViewInternal.h"

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

#include <algorithm>

#include "tgfx/core/Surface.h"
#include "tgfx/gpu/Context.h"
#include "tgfx/gpu/Device.h"
#include "tgfx/gpu/metal/MetalDevice.h"
#include "tgfx/gpu/metal/MetalWindow.h"

namespace tgfxview {

tgfx::Color parse(NSString *hex, tgfx::Color fallback) {
  NSString *s = [hex stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"#"]];
  if (s.length != 6 && s.length != 8) return fallback;
  unsigned value = 0;
  if (![[NSScanner scannerWithString:s] scanHexInt:&value]) return fallback;
  float a = 1.f;
  if (s.length == 8) {
    a = (value & 0xFF) / 255.f;
    value >>= 8;
  }
  return tgfx::Color{((value >> 16) & 0xFF) / 255.f, ((value >> 8) & 0xFF) / 255.f, (value & 0xFF) / 255.f, a};
}

}  // namespace tgfxview

namespace {
// One GPU device for every tgfx view, so textures and pipelines are shared.
std::shared_ptr<tgfx::MetalDevice> sharedDevice() {
  static std::shared_ptr<tgfx::MetalDevice> device = tgfx::MetalDevice::Make();
  return device;
}
}  // namespace

@interface TgfxLinkProxy : NSObject
@property(nonatomic, weak) TgfxCanvasView *target;
@end

@interface TgfxCanvasView ()
- (void)tick:(CADisplayLink *)link;
@end

@implementation TgfxLinkProxy
- (void)tick:(CADisplayLink *)link {
  [self.target tick:link];
}
@end

@implementation TgfxCanvasView {
  std::shared_ptr<tgfx::MetalWindow> _window;
  std::shared_ptr<tgfx::Surface> _surface;
  CADisplayLink *_link;
  CFTimeInterval _last;
  float _scale;
}

+ (Class)layerClass {
  return [CAMetalLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.userInteractionEnabled = NO;
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.opaque = NO;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    // Stretch the last frame while UIKit animates the bounds; the next frame is exact.
    layer.contentsGravity = kCAGravityResize;
    _scale = 3;
    _maxFrameRate = 120;
  }
  return self;
}

- (void)dealloc {
  [_link invalidate];
}

- (void)setMaxFrameRate:(NSInteger)maxFrameRate {
  _maxFrameRate = maxFrameRate;
  if (_link != nil) {
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, (float)maxFrameRate, (float)maxFrameRate);
  }
}

- (void)didMoveToWindow {
  [super didMoveToWindow];
  if (self.window != nil) {
    if (_link == nil) {
      TgfxLinkProxy *proxy = [TgfxLinkProxy new];
      proxy.target = self;
      _link = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(tick:)];
      _link.preferredFrameRateRange =
          CAFrameRateRangeMake(30, (float)_maxFrameRate, (float)_maxFrameRate);
      [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    _last = 0;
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
  if (size.width < 1 || size.height < 1) return;
  CAMetalLayer *layer = (CAMetalLayer *)self.layer;
  layer.contentsScale = scale;
  CGSize drawable = CGSizeMake(std::round(size.width * scale), std::round(size.height * scale));
  if (!CGSizeEqualToSize(layer.drawableSize, drawable)) {
    layer.drawableSize = drawable;
    _surface = nullptr;
  }
  _scale = (float)scale;
  if (_window == nullptr) _window = tgfx::MetalWindow::MakeFrom(layer, sharedDevice());
  [self wake];
}

- (void)wake {
  if (_link != nil) _link.paused = NO;
}

- (BOOL)step:(float)dt {
  return NO;
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
}

- (void)tick:(CADisplayLink *)link {
  float dt = _last > 0 ? (float)(link.timestamp - _last) : 1.f / 60.f;
  _last = link.timestamp;
  dt = std::clamp(dt, 1.f / 240.f, 1.f / 24.f);
  _time += dt;
  BOOL more = [self step:dt];
  [self render];
  if (!more) {
    link.paused = YES;
    _last = 0;
  }
}

- (void)render {
  if (_window == nullptr) return;
  CGSize size = self.bounds.size;
  if (size.width < 1 || size.height < 1) return;
  auto device = _window->getDevice();
  if (device == nullptr) return;
  auto *context = device->lockContext();
  if (context == nullptr) return;
  if (_surface == nullptr) _surface = tgfx::Surface::MakeFrom(context, _window);
  if (_surface == nullptr) {
    device->unlock();
    return;
  }
  auto *canvas = _surface->getCanvas();
  canvas->clear();
  canvas->save();
  canvas->scale(_scale, _scale);
  [self drawInCanvas:canvas size:size];
  canvas->restore();
  auto recording = context->flush();
  if (recording != nullptr) context->submit(std::move(recording));
  device->unlock();
}

@end
