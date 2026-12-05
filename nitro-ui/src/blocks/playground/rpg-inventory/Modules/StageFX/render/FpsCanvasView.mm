#import "FpsCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#include <algorithm>
#include <array>

#include "tgfx/core/Paint.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/Rect.h"
#include "tgfx/core/Shader.h"

using namespace tgfxview;

namespace {
constexpr int kSamples = 96;
constexpr float kGraphWidth = 34.f;
}  // namespace

@implementation FpsCanvasView {
  UILabel *_value;
  UILabel *_unit;
  UILabel *_detail;
  CFTimeInterval _lastStamp, _windowStart, _labelClock;
  int _windowFrames;
  float _fps, _shown, _worst, _windowWorst, _refresh;
  // Instant frame rate of each of the last frames, newest last.
  std::array<float, kSamples> _history;
  int _head;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    _refresh = (float)std::max<NSInteger>(UIScreen.mainScreen.maximumFramesPerSecond, 60);
    self.maxFrameRate = (NSInteger)_refresh;
    _history.fill(_refresh);
    _fps = _shown = _refresh;
    _value = [self label:[UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightBold]];
    _unit = [self label:[UIFont systemFontOfSize:7.5 weight:UIFontWeightHeavy]];
    _unit.text = @"FPS";
    _detail = [self label:[UIFont monospacedDigitSystemFontOfSize:8.5 weight:UIFontWeightSemibold]];
    _detail.textColor = [UIColor colorWithWhite:1 alpha:0.55];
    self.isAccessibilityElement = YES;
  }
  return self;
}

- (UILabel *)label:(UIFont *)font {
  UILabel *label = [UILabel new];
  label.font = font;
  label.textColor = UIColor.whiteColor;
  [self addSubview:label];
  return label;
}

- (void)setJsFps:(CGFloat)jsFps {
  _jsFps = jsFps;
}

// Green while the display is fed every refresh, amber when frames drop, red when it stutters.
- (UIColor *)statusColor:(float)fps {
  float r = fps / _refresh;
  if (r >= 0.9f) return [UIColor colorWithRed:0.24 green:1 blue:0.63 alpha:1];
  if (r >= 0.6f) return [UIColor colorWithRed:1 green:0.77 blue:0.28 alpha:1];
  return [UIColor colorWithRed:1 green:0.3 blue:0.42 alpha:1];
}

- (void)layoutSubviews {
  [super layoutSubviews];
  // One line: the rate, its unit, the JS rate, then the sparkline on the right.
  CGFloat h = self.bounds.size.height;
  [_value sizeToFit];
  [_unit sizeToFit];
  [_detail sizeToFit];
  CGFloat x = 9;
  _value.frame = CGRectMake(x, (h - _value.bounds.size.height) / 2, _value.bounds.size.width, _value.bounds.size.height);
  x = CGRectGetMaxX(_value.frame) + 2;
  CGFloat base = CGRectGetMaxY(_value.frame) - 3;
  _unit.frame = CGRectMake(x, base - _unit.bounds.size.height, _unit.bounds.size.width, _unit.bounds.size.height);
  x = CGRectGetMaxX(_unit.frame) + 6;
  _detail.frame = CGRectMake(x, base - _detail.bounds.size.height + 0.5, _detail.bounds.size.width,
                             _detail.bounds.size.height);
}

- (BOOL)step:(float)dt {
  // Measure from the link's own clock: `dt` is clamped for simulation, a stall must show.
  CFTimeInterval now = CACurrentMediaTime();
  if (_lastStamp > 0) {
    float delta = (float)(now - _lastStamp);
    _history[_head] = std::min(_refresh, 1.f / std::max(delta, 1e-4f));
    _head = (_head + 1) % kSamples;
    _windowFrames++;
    _windowWorst = std::max(_windowWorst, delta);
    // A hitch is anything that misses more than two refreshes: log it for profiling.
#ifndef NDEBUG
    if (delta > 2.5f / _refresh) NSLog(@"[FPS] hitch %.1f ms", delta * 1000.f);
#endif
  } else {
    _windowStart = now;
  }
  _lastStamp = now;
  if (now - _windowStart >= 0.5) {
    _fps = std::min(_refresh, (float)(_windowFrames / (now - _windowStart)));
    _worst = _windowWorst;
    _windowFrames = 0;
    _windowWorst = 0;
    _windowStart = now;
  }
  // The number glides rather than flickers between readings.
  _shown = approach(_shown, _fps, 10.f, dt);
  _labelClock -= dt;
  if (_labelClock <= 0) {
    _labelClock = 0.12;
    int fps = (int)std::lround(_shown);
    _value.text = [NSString stringWithFormat:@"%d", fps];
    _value.textColor = [self statusColor:_shown];
    _detail.text = _jsFps > 0 ? [NSString stringWithFormat:@"JS %d", (int)std::lround(_jsFps)] : @"";
    self.accessibilityLabel = [NSString stringWithFormat:@"%d frames per second, worst frame %.1f ms", fps,
                                                        _worst * 1000.f];
    [self setNeedsLayout];
  }
  return YES;
}

- (void)drawInCanvas:(tgfx::Canvas *)canvas size:(CGSize)size {
  float w = (float)size.width, h = (float)size.height;
  float radius = h / 2.f;
  UIColor *ui = [self statusColor:_shown];
  CGFloat cr = 0, cg = 0, cb = 0, ca = 0;
  [ui getRed:&cr green:&cg blue:&cb alpha:&ca];
  tgfx::Color status{(float)cr, (float)cg, (float)cb, 1.f};

  // Smoked glass pill with a hairline in the status colour.
  tgfx::Paint body;
  body.setShader(tgfx::Shader::MakeLinearGradient(tgfx::Point::Make(0.f, 0.f), tgfx::Point::Make(0.f, h),
                                                  {tgfx::Color{0.05f, 0.11f, 0.16f, 0.86f},
                                                   tgfx::Color{0.02f, 0.06f, 0.1f, 0.86f}},
                                                  {0.f, 1.f}));
  auto pill = tgfx::Rect::MakeXYWH(0.5f, 0.5f, w - 1.f, h - 1.f);
  canvas->drawRoundRect(pill, radius, radius, body);
  tgfx::Paint line;
  line.setStyle(tgfx::PaintStyle::Stroke);
  line.setStrokeWidth(1.f);
  line.setColor(withAlpha(status, 0.32f));
  canvas->drawRoundRect(pill, radius, radius, line);

  // Sparkline: the last frames, newest at the right; full height is the display's refresh.
  float gx = w - kGraphWidth - 10.f, gy = 5.f, gh = h - 10.f;
  tgfx::Path curve, area;
  for (int i = 0; i < kSamples; i++) {
    float f = _history[(_head + i) % kSamples] / _refresh;
    float x = gx + kGraphWidth * (float)i / (kSamples - 1);
    float y = gy + gh * (1.f - std::clamp(f, 0.f, 1.f));
    if (i == 0) {
      curve.moveTo(x, y);
      area.moveTo(x, gy + gh);
      area.lineTo(x, y);
    } else {
      curve.lineTo(x, y);
      area.lineTo(x, y);
    }
  }
  area.lineTo(gx + kGraphWidth, gy + gh);
  area.close();
  tgfx::Paint fill;
  fill.setShader(tgfx::Shader::MakeLinearGradient(tgfx::Point::Make(0.f, gy), tgfx::Point::Make(0.f, gy + gh),
                                                  {withAlpha(status, 0.34f), withAlpha(status, 0.f)}, {0.f, 1.f}));
  canvas->drawPath(area, fill);
  // The 60 fps guide on a 120 Hz display.
  if (_refresh > 90.f) {
    tgfx::Paint guide;
    guide.setColor(tgfx::Color{1.f, 1.f, 1.f, 0.1f});
    canvas->drawRect(tgfx::Rect::MakeXYWH(gx, gy + gh * 0.5f, kGraphWidth, 0.6f), guide);
  }
  tgfx::Paint stroke;
  stroke.setStyle(tgfx::PaintStyle::Stroke);
  stroke.setStrokeWidth(1.3f);
  stroke.setLineJoin(tgfx::LineJoin::Round);
  stroke.setColor(withAlpha(status, 0.95f));
  canvas->drawPath(curve, stroke);
  // A live dot on the newest sample.
  float last = _history[(_head + kSamples - 1) % kSamples] / _refresh;
  float dy = gy + gh * (1.f - std::clamp(last, 0.f, 1.f));
  tgfx::Paint dot;
  dot.setBlendMode(tgfx::BlendMode::PlusLighter);
  dot.setShader(tgfx::Shader::MakeRadialGradient(tgfx::Point::Make(gx + kGraphWidth, dy), 5.f,
                                                 {withAlpha(status, 0.9f), withAlpha(status, 0.f)}, {0.f, 1.f}));
  canvas->drawCircle(gx + kGraphWidth, dy, 5.f, dot);
  tgfx::Paint pin;
  pin.setColor(tgfx::Color::White());
  canvas->drawCircle(gx + kGraphWidth, dy, 1.4f, pin);
}

@end
