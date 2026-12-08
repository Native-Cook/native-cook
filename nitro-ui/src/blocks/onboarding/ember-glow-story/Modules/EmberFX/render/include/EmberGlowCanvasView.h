#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// The story's glow, drawn with tgfx. Every pose comes from JavaScript once a frame; the view
/// draws the frame it is given and then waits for the next one.
@interface EmberGlowCanvasView : TgfxCanvasView

/// Colour `index`: a tint from `stops[0]` of the height down to the bottom edge and below, and a
/// hot spot of radii `rx`, `ry` (colours from its middle to its rim at `hotStops`).
- (void)setGlow:(NSInteger)index
           tint:(NSArray<NSString *> *)tint
          stops:(NSArray<NSNumber *> *)stops
            hot:(NSArray<NSString *> *)hot
       hotStops:(NSArray<NSNumber *> *)hotStops
             rx:(CGFloat)rx
             ry:(CGFloat)ry;

/// The extra spot drawn over every colour.
- (void)setSpotHot:(NSArray<NSString *> *)hot hotStops:(NSArray<NSNumber *> *)hotStops rx:(CGFloat)rx ry:(CGFloat)ry;

/// One frame: per colour `opacity, lift, stretch, light, x`, then the spot's `opacity, x, y`.
- (void)setPose:(const double *)values count:(NSInteger)count;

@end

NS_ASSUME_NONNULL_END
