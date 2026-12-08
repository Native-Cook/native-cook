#import "BallCanvasView.h"
#import "TgfxCanvasViewInternal.h"

#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>

#include <algorithm>
#include <map>
#include <set>
#include "tgfx/core/ImageFilter.h"
#include "tgfx/core/Path.h"
#include "tgfx/core/PictureRecorder.h"
#include "tgfx/core/Rect.h"
#include "tgfx/core/Stroke.h"

namespace {
using tgfx::Canvas;
using tgfx::Color;
using tgfx::Paint;
using tgfx::Path;
using tgfx::Point;
using tgfx::Rect;

float clamp(float x) { return std::clamp(x, 0.f, 1.f); }
float timing(float elapsed, float duration) {
  float p = clamp(elapsed / duration);
  return p < .5f ? 2.f * p * p : 1.f - std::pow(-2.f * p + 2.f, 2.f) / 2.f;
}
Color hex(NSString *value) { return tgfxview::parse(value, Color{0, 0, 0, 1}); }

struct Ball {
  Color shell[2];
  Color accent;
  Color button;
  std::string art;
  std::shared_ptr<tgfx::Picture> picture;
};

Paint solid(Color color) {
  Paint paint;
  paint.setColor(color);
  return paint;
}
Paint linear(Point a, Point b, std::vector<Color> colors, std::vector<float> stops = {}) {
  Paint paint;
  paint.setShader(tgfx::Shader::MakeLinearGradient(a, b, colors, stops));
  return paint;
}
void fillRect(Canvas *c, float x, float y, float w, float h, Color color) {
  c->drawRect(Rect::MakeXYWH(x, y, w, h), solid(color));
}
void strokePath(Canvas *c, const Path &path, Color color, float width) {
  Paint paint = solid(color);
  paint.setStyle(tgfx::PaintStyle::Stroke);
  paint.setStroke(tgfx::Stroke(width, tgfx::LineCap::Round, tgfx::LineJoin::Round));
  c->drawPath(path, paint);
}

/// PokeBallGraphic's 26-point miniature, including its original dome and reflection paths.
void drawBall(Canvas *c, const Ball &ball) {
  constexpr float s = 26.f;
  constexpr float m = s / 2;
  c->drawCircle(m, m, m - 2,
                linear(Point::Make(s * .25f, s * .12f), Point::Make(s * .82f, s),
                       {Color{1, 1, 1, 1}, Color{247 / 255.f, 247 / 255.f, 247 / 255.f, 1},
                        Color{200 / 255.f, 203 / 255.f, 208 / 255.f, 1}}));
  c->save();
  Path dome;
  dome.addOval(Rect::MakeXYWH(0.f, 0.f, s, s));
  c->clipPath(dome);
  c->clipRect(Rect::MakeXYWH(0.f, 0.f, s, m));
  c->drawRect(Rect::MakeXYWH(0.f, 0.f, s, m),
              linear(Point::Make(s * .22f, s * .08f), Point::Make(s * .82f, s * .58f),
                     {ball.shell[0], ball.shell[1]}));
  if (ball.art == "stripes") {
    float stripe = s * .11f;
    fillRect(c, s * .2f, 0, stripe, s, ball.accent);
    fillRect(c, s * .69f - stripe / 2, 0, stripe, s, ball.accent);
  } else if (ball.art == "wedge") {
    Path p;
    p.moveTo(0, s * .06f); p.lineTo(s * .36f, m); p.lineTo(0, m); p.close();
    p.moveTo(s, s * .06f); p.lineTo(s * .64f, m); p.lineTo(s, m); p.close();
    c->drawPath(p, solid(ball.accent));
  } else if (ball.art == "band") {
    fillRect(c, 0, s * (.26f - .0425f), s, s * .085f, ball.accent);
  } else if (ball.art == "emblem") {
    float w = s * .24f, h = s * .13f, cy = s * .26f;
    Path p;
    p.moveTo(m - w / 2, cy + h / 2); p.lineTo(m - w / 2, cy - h / 2);
    p.lineTo(m, cy + h * .22f); p.lineTo(m + w / 2, cy - h / 2);
    p.lineTo(m + w / 2, cy + h / 2);
    strokePath(c, p, ball.accent, s * .045f);
    c->drawCircle(m - s * .21f, cy, s * .034f, solid(ball.accent));
    c->drawCircle(m + s * .21f, cy, s * .034f, solid(ball.accent));
  } else if (ball.art == "crest") {
    Paint glow;
    glow.setShader(tgfx::Shader::MakeRadialGradient(
      Point::Make(m, s * .22f), s * .13f,
      {ball.accent, tgfxview::withAlpha(ball.accent, 0)}, {}));
    c->drawCircle(m, s * .25f, s * .1f, glow);
    Paint ring = solid(ball.accent);
    ring.setStyle(tgfx::PaintStyle::Stroke);
    ring.setStrokeWidth(s * .022f);
    c->drawCircle(m, s * .25f, s * .075f, ring);
  }
  c->restore();
  fillRect(c, 0, m - s * .115f / 2, s, s * .115f, Color{0, 0, 0, 1});
  Paint rim = solid(Color{1, 1, 1, .72f});
  rim.setStyle(tgfx::PaintStyle::Stroke);
  rim.setStrokeWidth(2);
  c->drawCircle(m, m, m - 2, rim);
  Path highlight;
  highlight.moveTo(s * .22f, s * .24f);
  highlight.cubicTo(s * .34f, s * .09f, s * .53f, s * .07f, s * .66f, s * .13f);
  strokePath(c, highlight, Color{1, 1, 1, .3f}, s * .028f);
}

// CoreText resolves precisely the same system black face as matchFont(System, 900).
// Cache outlines once; tgfx draws and Gaussian-blurs them without rasterising UIKit labels.
void appendCGPath(void *info, const CGPathElement *element) {
  auto &p = *static_cast<Path *>(info);
  const CGPoint *v = element->points;
  switch (element->type) {
    case kCGPathElementMoveToPoint: p.moveTo(v[0].x, -v[0].y); break;
    case kCGPathElementAddLineToPoint: p.lineTo(v[0].x, -v[0].y); break;
    case kCGPathElementAddQuadCurveToPoint:
      p.quadTo(v[0].x, -v[0].y, v[1].x, -v[1].y); break;
    case kCGPathElementAddCurveToPoint:
      p.cubicTo(v[0].x, -v[0].y, v[1].x, -v[1].y, v[2].x, -v[2].y); break;
    case kCGPathElementCloseSubpath: p.close(); break;
  }
}
struct Letter {
  Path path;
  float width = 0;
};
struct Glyph {
  uint32_t character = 0;
  std::string key;
  int index = 0;
  float x = 0, fromX = 0, targetX = 0;
  double glideStart = 0;
  float motion = 0, fromMotion = 0, velocity = 0, fromVelocity = 0;
  float fade = 0, fromFade = 0;
  double phaseStart = 0;
  bool exiting = false;
};

/// Evaluate from absolute time; a delayed frame never slows either the fade or spring.
void evaluate(Glyph &g, double now) {
  if (g.glideStart > 0) g.x = g.fromX + (g.targetX - g.fromX) * timing(now - g.glideStart, .32f);
  float t = std::max(0.f, (float)(now - g.phaseStart));
  if (g.exiting) {
    float f = timing(t, .24f);
    g.motion = g.fromMotion * (1 - f);
    g.fade = g.fromFade * (1 - f);
    g.velocity = 0;
  } else {
    // Reanimated's default physical spring: mass 4, stiffness 900, damping 120.
    float displacement = g.fromMotion - 1;
    float b = g.fromVelocity + 15 * displacement;
    float decay = std::exp(-15 * t);
    g.motion = 1 + (displacement + b * t) * decay;
    g.velocity = (b - 15 * (displacement + b * t)) * decay;
    g.fade = g.fromFade + (1 - g.fromFade) * timing(t, .26f);
  }
}

std::vector<uint32_t> characters(NSString *text) {
  NSData *bytes = [text dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  if (bytes.length == 0) return {};
  const auto *data = static_cast<const uint32_t *>(bytes.bytes);
  return std::vector<uint32_t>(data, data + bytes.length / sizeof(uint32_t));
}

}  // namespace

@implementation BallCanvasView {
  std::vector<Color> _palette;
  std::vector<Ball> _balls;
  NSArray<NSString *> *_fitTexts;
  NSString *_hero;
  NSString *_tail;
  NSString *_appliedHero;
  std::vector<double> _scene;
  std::vector<Glyph> _glyphs;
  std::map<uint32_t, Letter> _letters;
  std::map<uint32_t, Letter> _tailLetters;
  std::vector<uint32_t> _tailCharacters;
  CTFontRef _font;
  CTFontRef _tailFont;
  float _fontSize;
  float _wordSize;
  float _layoutWidth;
  float _typeScale;
  bool _reduced;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if (self = [super initWithFrame:frame]) {
    self.maxFrameRate = 120;
    _hero = @"";
    _tail = @"";
    _fitTexts = @[];
  }
  return self;
}

- (void)dealloc {
  if (_font) CFRelease(_font);
  if (_tailFont) CFRelease(_tailFont);
}

- (void)setScene:(const double *)values count:(NSInteger)count {
  if (values == nullptr || count <= 0) return;
  for (NSInteger i = 0; i < count; i++) if (!std::isfinite(values[i])) return;
  _scene.assign(values, values + count);
  [self wake];
}

- (void)setPalette:(NSArray<NSString *> *)colors {
  _palette.clear();
  for (NSString *value in colors) _palette.push_back(hex(value));
  [self wake];
}

- (void)setBalls:(NSArray<NSString *> *)data {
  _balls.clear();
  NSMutableArray<NSString *> *heroes = [NSMutableArray array];
  for (NSString *json in data) {
    id decoded = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                                               options:0 error:nil];
    if (![decoded isKindOfClass:NSDictionary.class]) continue;
    NSDictionary *value = decoded;
    NSArray *shell = value[@"shell"];
    if (![shell isKindOfClass:NSArray.class] || shell.count < 2) continue;
    Ball ball;
    ball.shell[0] = hex(shell[0]); ball.shell[1] = hex(shell[1]);
    ball.accent = hex(value[@"accent"] ?: @"#FFFFFF");
    ball.button = hex(value[@"button"] ?: @"#F2F5F8");
    NSString *art = value[@"art"] ?: @"solid";
    ball.art = art.UTF8String;
    tgfx::PictureRecorder recorder;
    drawBall(recorder.beginRecording(), ball);
    ball.picture = recorder.finishRecordingAsPicture();
    _balls.push_back(ball);
    if ([value[@"hero"] isKindOfClass:NSString.class]) [heroes addObject:value[@"hero"]];
  }
  _fitTexts = [heroes copy];
  _layoutWidth = 0;
  [self wake];
}

- (void)setWordmarkHero:(NSString *)hero tail:(NSString *)tail {
  _hero = [hero copy];
  _tail = [tail copy];
  _tailCharacters = characters(tail);
  [self wake];
}

- (float)advance:(uint32_t)character font:(CTFontRef)font {
  UniChar utf16[2];
  CFIndex count = 1;
  if (character > 0xffff) {
    uint32_t cp = character - 0x10000;
    utf16[0] = (UniChar)(0xd800 + (cp >> 10));
    utf16[1] = (UniChar)(0xdc00 + (cp & 0x3ff));
    count = 2;
  } else utf16[0] = (UniChar)character;
  CGGlyph glyphs[2] = {};
  CTFontGetGlyphsForCharacters(font, utf16, glyphs, count);
  CGSize widths[2] = {};
  CTFontGetAdvancesForGlyphs(font, kCTFontOrientationHorizontal, glyphs, widths, count);
  return widths[0].width;
}

- (Letter)letter:(uint32_t)character font:(CTFontRef)font {
  UniChar value = (UniChar)character;
  CGGlyph glyph = 0;
  CTFontGetGlyphsForCharacters(font, &value, &glyph, 1);
  Letter letter;
  letter.width = [self advance:character font:font];
  CGPathRef path = CTFontCreatePathForGlyph(font, glyph, nullptr);
  if (path) { CGPathApply(path, &letter.path, appendCGPath); CGPathRelease(path); }
  return letter;
}

- (void)prepareFontWidth:(float)w height:(float)h {
  float wordSize = std::min(82.f, w * .2f) * (h < 740 ? .88f : 1.f);
  float typeScale = std::min(1.6f, (float)([[UIFontMetrics defaultMetrics] scaledValueForValue:12] / 12));
  if (_layoutWidth == w && _wordSize == wordSize && _typeScale == typeScale && _font) return;
  _typeScale = typeScale;
  _layoutWidth = w;
  _wordSize = wordSize;
  UIFont *uiFont = [UIFont systemFontOfSize:wordSize weight:UIFontWeightBlack];
  CTFontRef probe = (__bridge CTFontRef)uiFont;
  float widest = 0;
  NSArray<NSString *> *fit = _fitTexts.count ? _fitTexts : @[_hero];
  for (NSString *text in fit) {
    float width = 0;
    auto chars = characters(text);
    for (auto character : chars) width += [self advance:character font:probe];
    width += -.037f * wordSize * chars.size();
    widest = std::max(widest, width);
  }
  _fontSize = widest > w - 14 ? std::floor(wordSize * (w - 14) / widest) : wordSize;
  if (_font) CFRelease(_font);
  if (_tailFont) CFRelease(_tailFont);
  _font = (CTFontRef)CFRetain((__bridge CTFontRef)[UIFont systemFontOfSize:_fontSize weight:UIFontWeightBlack]);
  _tailFont = (CTFontRef)CFRetain((__bridge CTFontRef)[UIFont systemFontOfSize:wordSize * _typeScale weight:UIFontWeightBlack]);
  _letters.clear();
  _tailLetters.clear();
  _glyphs.clear();
  _appliedHero = nil;
}

- (void)reconcile:(double)now {
  if ([_appliedHero isEqualToString:_hero]) return;
  for (auto &glyph : _glyphs) evaluate(glyph, now);
  std::map<uint32_t, int> occurrences;
  std::set<std::string> nextKeys;
  float x = 14;
  auto chars = characters(_hero);
  int index = 0;
  for (uint32_t character : chars) {
    std::string key = std::to_string(character) + "#" + std::to_string(occurrences[character]++);
    nextKeys.insert(key);
    if (_letters.find(character) == _letters.end()) _letters[character] = [self letter:character font:_font];
    auto found = std::find_if(_glyphs.begin(), _glyphs.end(), [&](const Glyph &g) { return g.key == key; });
    if (found == _glyphs.end()) {
      Glyph glyph;
      glyph.character = character; glyph.key = key; glyph.index = index;
      glyph.x = glyph.fromX = glyph.targetX = x;
      glyph.phaseStart = now + .11 + (_reduced ? 0 : index * .022);
      _glyphs.push_back(glyph);
    } else {
      Glyph &glyph = *found;
      glyph.index = index;
      if (glyph.targetX != x) {
        glyph.fromX = glyph.x; glyph.targetX = x; glyph.glideStart = now + .14;
      }
      if (glyph.exiting) {
        glyph.exiting = false;
        glyph.fromMotion = glyph.motion; glyph.fromFade = glyph.fade;
        glyph.fromVelocity = glyph.velocity;
        glyph.phaseStart = now + .11 + (_reduced ? 0 : index * .022);
      }
    }
    x += _letters[character].width - _fontSize * .037f;
    index++;
  }
  for (auto &glyph : _glyphs) {
    if (nextKeys.count(glyph.key) || glyph.exiting) continue;
    glyph.exiting = true;
    glyph.fromMotion = glyph.motion; glyph.fromFade = glyph.fade;
    glyph.phaseStart = now + (_reduced ? 0 : glyph.index * .022);
  }
  _appliedHero = [_hero copy];
}

- (void)drawInCanvas:(Canvas *)canvas size:(CGSize)size {
  const float w = size.width, h = size.height;
  if (w <= 0 || h <= 0) return;
  auto value = [&](size_t i, float fallback) { return _scene.size() > i ? (float)_scene[i] : fallback; };
  float offset = value(0, 0), drain = clamp(value(1, 0));
  _reduced = value(5, 0) > .5f;
  Color ink{6 / 255.f, 8 / 255.f, 12 / 255.f, 1};
  fillRect(canvas, 0, 0, w, h, ink);
  if (!_palette.empty()) {
    float position = std::fmod(std::fmod(offset, (float)_palette.size()) + _palette.size(), _palette.size());
    size_t a = (size_t)std::floor(position), b = (a + 1) % _palette.size();
    float t = position - a;
    auto blend = [&](float x, float y) { return std::pow(std::pow(x, 2.2f) * (1 - t) + std::pow(y, 2.2f) * t, 1 / 2.2f); };
    Color tint{blend(_palette[a].red, _palette[b].red), blend(_palette[a].green, _palette[b].green),
               blend(_palette[a].blue, _palette[b].blue), 1 - drain};
    fillRect(canvas, 0, 0, w, h, tint);
  }
  canvas->drawRect(tgfx::Rect::MakeXYWH(0.f, 0.f, w, h),
    linear(tgfx::Point::Make(0.f, 0.f), tgfx::Point::Make(0.f, h),
      {tgfxview::withAlpha(ink, .55f), tgfxview::withAlpha(ink, .05f), tgfxview::withAlpha(ink, .42f), ink, ink},
      {0, .32f, .74f, .92f, 1}));

  float opacity = clamp(value(6, 1));
  if (opacity <= 0) return;
  canvas->saveLayerAlpha(opacity);
  [self prepareFontWidth:w height:h];
  double now = CACurrentMediaTime();
  [self reconcile:now];
  float top = h * .47f - value(2, w * .82f) * .42f - _wordSize * 1.1f;
  float baseline = top + _wordSize * 1.34f / 2 + _fontSize * .34f;
  for (auto &glyph : _glyphs) {
    evaluate(glyph, now);
    // Reanimated's default animations also honor the system Reduce Motion setting.
    if (_reduced) {
      if (glyph.exiting) continue;
      glyph.x = glyph.targetX;
      glyph.motion = 1;
      glyph.fade = 1;
    }
    float fade = clamp(glyph.fade);
    if (fade <= .001f) continue;
    const Letter &letter = _letters[glyph.character];
    float away = 1 - glyph.motion;
    float scale = _reduced ? 1 : .7f + .3f * glyph.motion;
    float x = glyph.x + (_reduced ? 0 : glyph.exiting ? 8 * away : 0);
    float y = baseline + (_reduced ? 0 : (glyph.exiting ? -12 : 14) * away);
    canvas->save();
    canvas->translate(x, y);
    canvas->translate(letter.width / 2, -_fontSize * .34f);
    canvas->scale(scale, scale);
    canvas->translate(-letter.width / 2, _fontSize * .34f);
    Paint paint = solid(Color{1, 1, 1, fade});
    float blur = _reduced ? 0 : _fontSize * .11f * (1 - fade);
    if (blur > .01f) paint.setImageFilter(tgfx::ImageFilter::Blur(blur, blur));
    canvas->drawPath(letter.path, paint);
    canvas->restore();
  }
  _glyphs.erase(std::remove_if(_glyphs.begin(), _glyphs.end(), [&](const Glyph &g) {
    return g.exiting && (_reduced || now >= g.phaseStart + .24);
  }), _glyphs.end());

  // RN Text's explicit line height centres its system-font metrics in the line box.
  float tailBaseline = top + _wordSize * .9f + _wordSize * 1.02f * _typeScale / 2 +
    (CTFontGetAscent(_tailFont) - CTFontGetDescent(_tailFont)) / 2;
  float cursor = 14;
  for (uint32_t character : _tailCharacters) {
    if (_tailLetters.find(character) == _tailLetters.end()) {
      _tailLetters[character] = [self letter:character font:_tailFont];
    }
    const Letter &letter = _tailLetters[character];
    canvas->save(); canvas->translate(cursor, tailBaseline);
    canvas->drawPath(letter.path, solid(Color{1, 1, 1, .15f}));
    canvas->restore();
    cursor += letter.width - 3 * _typeScale;
  }

  float stripTop = value(3, h - 100), stripHeight = value(4, 36);
  for (size_t i = 0; i < _balls.size(); i++) {
    float slot = i - offset, total = _balls.size();
    slot = std::fmod(std::fmod(slot + total / 2, total) + total, total) - total / 2;
    float distance = std::abs(slot);
    if (distance >= 3) continue;
    float alpha = distance < 1 ? 1 - .58f * distance : .42f * (3 - distance) / 2;
    float scale = 1 + (36.f / 26.f - 1) * (1 - clamp(distance));
    canvas->saveLayerAlpha(alpha);
    canvas->translate(w / 2 + slot * 40, stripTop + stripHeight / 2);
    canvas->scale(scale, scale);
    canvas->translate(-13, -13);
    canvas->drawPicture(_balls[i].picture);
    canvas->restore();
  }
  canvas->restore();
}

@end
