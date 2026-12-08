#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

@interface PickleWipeCanvasView : TgfxCanvasView
/// Absolute PNG paths: jars mango, lime, garlic; foods carrot, lime, garlic.
- (void)setJarPaths:(NSArray<NSString *> *)jars foodPaths:(NSArray<NSString *> *)foods;
/// Insets in view points, before the 393-wide design scale.
- (void)setInsetsTop:(double)top bottom:(double)bottom;
/// [from, fromAge, to, toAge, reveal, dir, fade, ambient].
- (void)setScene:(const double *)values count:(NSInteger)count;
@end

NS_ASSUME_NONNULL_END
