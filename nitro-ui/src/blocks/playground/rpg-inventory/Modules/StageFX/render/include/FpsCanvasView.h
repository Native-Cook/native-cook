#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// A performance HUD: the frame rate the main thread actually presents, measured on its
/// own display link, with a sparkline of the last two seconds drawn by tgfx. The JS
/// thread's rate is reported in from JavaScript through `jsFps`.
@interface FpsCanvasView : TgfxCanvasView

/// Frames per second measured on the JS thread; 0 hides the line.
@property(nonatomic) CGFloat jsFps;

@end

NS_ASSUME_NONNULL_END
