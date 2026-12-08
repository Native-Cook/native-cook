import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeEmberGlowView'

/**
 * The light rising from the bottom edge, drawn with tgfx: for each colour a tint that runs from
 * a line on the screen down to the bottom edge, and a hot spot half below the edge, plus one
 * extra spot (the amber streak). JavaScript computes every pose and sends it once a frame.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeEmberGlowView' } })
export declare class NativeEmberGlowView extends View {
  public constructor()

  /**
   * Describes colour `index`: the tint's colours (`#RRGGBBAA`) and where they sit on the screen
   * (0 top, 1 bottom), the hot spot's colours from its middle to its rim and where they sit
   * (0 middle, 1 rim), and the hot spot's radii.
   */
  setGlow(index: number, tint: string[], stops: number[], hot: string[], hotStops: number[], rx: number, ry: number): void
  /** Describes the extra spot, drawn over every colour. */
  setSpot(hot: string[], hotStops: number[], rx: number, ry: number): void
  /**
   * One frame: per colour `opacity, lift, stretch, light, x`, then the spot's `opacity, x, y`.
   * `lift` raises a colour, `stretch` scales it up from the bottom edge, `light` is its hot
   * spot's opacity and `x` the hot spot's middle. The spot's `y` is its middle from the top.
   */
  setPose(values: number[]): void
}
