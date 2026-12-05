#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// The interface's signature shape, drawn with tgfx and lit along its edge.
///  - shape 0 ("bar"): a header whose bottom edge dips into a tab.
///  - shape 1 ("panel"): a rounded panel whose top edge rises into a tab.
/// Tab width, depth and centre are spring targets; the shape morphs toward them.
@interface NotchCanvasView : TgfxCanvasView

@property(nonatomic) NSInteger shape;
@property(nonatomic) CGFloat notchWidth;
@property(nonatomic) CGFloat notchDepth;
/// Horizontal centre of the tab in points; negative centres it in the view.
@property(nonatomic) CGFloat tabCenter;
/// y of the bar's edge (shape 0) or of the panel's top edge (shape 1).
@property(nonatomic) CGFloat edge;
@property(nonatomic) CGFloat radius;
/// Strength of the blurred light along the edge, 0–1.
@property(nonatomic) CGFloat glow;
/// A slow light that travels along the edge. Keeps the view drawing every frame.
@property(nonatomic) BOOL shimmer;
@property(nonatomic, copy) NSString *tint;
@property(nonatomic, copy) NSString *fillTop;
@property(nonatomic, copy) NSString *fillBottom;
@property(nonatomic, copy) NSString *stroke;

@end

NS_ASSUME_NONNULL_END
