#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// One tgfx runtime shader filling the view: drifting haze, a sweeping sheen, a breathing
/// glow, or a slowly turning magic seal. `intensity` is a target the view eases toward.
@interface AuraCanvasView : TgfxCanvasView

/// 0 haze, 1 sheen, 2 glow, 3 seal.
@property(nonatomic) NSInteger mode;
@property(nonatomic, copy) NSString *tint;
@property(nonatomic, copy) NSString *tintEnd;
@property(nonatomic) CGFloat intensity;
@property(nonatomic) CGFloat radius;
@property(nonatomic) CGFloat speed;
@property(nonatomic) CGFloat period;
@property(nonatomic) CGFloat seed;
@property(nonatomic) BOOL active;

/// A brief surge of light.
- (void)flare;

@end

NS_ASSUME_NONNULL_END
