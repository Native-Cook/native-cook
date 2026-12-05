#import "TgfxCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// A potion bottle drawn with Tencent tgfx. The glass and cork come from a Blender
/// render; the liquid inside is simulated and drawn live: a sloshing surface, rising
/// bubbles, an inner glow and the light it casts around the bottle.
/// Values set here are targets; the view eases toward them on its own display link.
@interface PotionCanvasView : TgfxCanvasView

/// Registers the two aligned bottle images for a kind once for every view.
/// Geometry is in normalized image coordinates with y pointing down.
+ (void)registerKind:(NSString *)kind
               glass:(NSData *)glass
                mask:(NSData *)mask
                left:(CGFloat)left
               right:(CGFloat)right
                full:(CGFloat)full
               empty:(CGFloat)empty NS_SWIFT_NAME(register(kind:glass:mask:left:right:full:empty:));
+ (BOOL)hasKind:(NSString *)kind NS_SWIFT_NAME(has(kind:));

@property(nonatomic, copy) NSString *kind;
@property(nonatomic) CGFloat level;
@property(nonatomic) CGFloat glow;
/// Horizontal speed of the bottle in points per second; its change tilts the liquid.
@property(nonatomic) CGFloat velocity;
/// Idle waves and bubbles. Off freezes the liquid once it settles, which costs nothing.
@property(nonatomic) BOOL animating;
/// A soft coloured aura filling the view behind the bottle, 0–1.
@property(nonatomic) CGFloat aura;
/// `#RRGGBB` at the surface and at the base of the liquid.
@property(nonatomic, copy) NSString *tint;
@property(nonatomic, copy) NSString *tintBase;

/// Kicks the liquid sideways; positive pushes the surface down on the right.
- (void)slosh:(CGFloat)force NS_SWIFT_NAME(slosh(_:));

@end

NS_ASSUME_NONNULL_END
