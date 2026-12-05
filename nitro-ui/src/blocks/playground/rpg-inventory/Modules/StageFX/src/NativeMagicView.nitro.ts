import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeMagicView'

/** Bloom, god rays, sparkles and motes drawn with tgfx. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeMagicView' } })
export declare class NativeMagicView extends View {
  public constructor()

  /** 0–1; eased natively. */
  intensity: number
  tint: string
  /** Light source as fractions of the view's size. */
  originX: number
  originY: number
  /** Reach of the bloom in points. */
  reach: number
  /** Strength of the god rays, 0–1. */
  rays: number
  /** Twinkle rate around the origin, as a multiple of the default. */
  sparkle: number
  /** Ambient dust drifting through the whole view, 0–1. */
  dust: number

  /** Throws a ring of sparkles out of the origin. */
  burst(): void
  /** Sparkles and a shockwave ring at a point in the view, in points. */
  burstAt(x: number, y: number, power: number): void
}
