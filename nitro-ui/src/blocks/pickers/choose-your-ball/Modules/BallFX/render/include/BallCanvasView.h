#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// The picker ground, glyph wordmark and miniature ball index, rendered with tgfx.
@interface BallCanvasView : TgfxCanvasView
- (void)setScene:(const double *)values count:(NSInteger)count;
- (void)setWordmarkHero:(NSString *)hero tail:(NSString *)tail;
- (void)setPalette:(NSArray<NSString *> *)colors;
- (void)setBalls:(NSArray<NSString *> *)data;
@end

NS_ASSUME_NONNULL_END
