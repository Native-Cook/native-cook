#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A transparent Metal-backed view that draws with Tencent tgfx on a display link.
/// Subclasses simulate in `step:` and draw in `drawInCanvas:size:`; the link pauses as
/// soon as nothing moves and resumes on `wake`.
@interface TgfxCanvasView : UIView

/// Resumes drawing. Call after changing anything the next frame depends on.
- (void)wake;

/// Caps the display link; 60 keeps many small views cheap, 120 suits a hero view.
@property(nonatomic) NSInteger maxFrameRate;

@end

NS_ASSUME_NONNULL_END
