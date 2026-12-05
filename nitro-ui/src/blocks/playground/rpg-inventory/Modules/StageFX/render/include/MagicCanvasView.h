#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// Magic light drawn with tgfx: a bloom with slow god rays, twinkling sparkles and
/// motes drifting up. `intensity` is a target; at zero with no particles left it idles.
@interface MagicCanvasView : TgfxCanvasView

@property(nonatomic) CGFloat intensity;
@property(nonatomic, copy) NSString *tint;
/// Source of the light as fractions of the view's size.
@property(nonatomic) CGFloat originX;
@property(nonatomic) CGFloat originY;
/// Reach of the bloom in points.
@property(nonatomic) CGFloat reach;
/// Strength of the god rays, 0–1.
@property(nonatomic) CGFloat rays;
/// Rate of twinkling sparkles around the origin, as a multiple of the default.
@property(nonatomic) CGFloat sparkle;
/// Ambient dust drifting through the whole view, 0–1. Independent of `intensity`.
@property(nonatomic) CGFloat dust;

/// Throws a ring of sparkles out of the origin.
- (void)burst;
/// Throws sparkles and a shockwave ring out of a point, in points.
- (void)burstAtX:(CGFloat)x y:(CGFloat)y power:(CGFloat)power NS_SWIFT_NAME(burst(x:y:power:));

@end

NS_ASSUME_NONNULL_END
