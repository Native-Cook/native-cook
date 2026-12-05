import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeStageFXView'

/**
 * A transparent GPU canvas drawn with Tencent tgfx (Metal). It renders stage
 * light beams, dust, seat spotlights and confetti. All motion is simulated
 * natively on the display link; JavaScript only sets targets.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeStageFXView' } })
export declare class NativeStageFXView extends View {
  public constructor()
  /** Target beam intensity, 0–1. Eased natively. */
  lights: number
  /** Where the beams start, in the view's points. */
  originX: number
  originY: number
  /** How far the beams reach, in points. */
  reach: number
  /** Target point the beams converge on, in points. */
  aimX: number
  aimY: number
  /** Target convergence, 0 (free sweep) to 1 (all beams on the aim point). */
  aim: number
  /** Expanding light ring at a point. */
  pulse(x: number, y: number): void
  /** Confetti and a light flash from a point. */
  burst(x: number, y: number): void
}
