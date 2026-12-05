#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// A progress bar drawn with tgfx: a glossy fill with travelling stripes, a glint that
/// sweeps across now and then, and a hot cap at the leading edge. `value` is a spring target.
@interface MeterCanvasView : TgfxCanvasView

@property(nonatomic) CGFloat value;
@property(nonatomic, copy) NSString *tint;
@property(nonatomic, copy) NSString *tintEnd;
@property(nonatomic, copy) NSString *track;

/// Flares the bar, for a gain.
- (void)pulse;

@end

NS_ASSUME_NONNULL_END
