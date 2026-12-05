#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Transparent Metal view drawn with Tencent tgfx: stage beams, dust, a seat
/// spotlight, light rings and confetti. Every value set here is a target; the
/// view eases toward it on its own display link, so callers never animate.
@interface StageFXCanvasView : UIView

@property(nonatomic) CGFloat lights;
@property(nonatomic) CGFloat originX;
@property(nonatomic) CGFloat originY;
@property(nonatomic) CGFloat reach;
@property(nonatomic) CGFloat aimX;
@property(nonatomic) CGFloat aimY;
@property(nonatomic) CGFloat aim;

- (void)pulseAtX:(CGFloat)x y:(CGFloat)y NS_SWIFT_NAME(pulse(x:y:));
- (void)burstAtX:(CGFloat)x y:(CGFloat)y NS_SWIFT_NAME(burst(x:y:));

@end

NS_ASSUME_NONNULL_END
