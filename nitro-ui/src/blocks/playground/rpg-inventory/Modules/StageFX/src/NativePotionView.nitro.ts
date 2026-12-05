import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativePotionView'

/** A Blender-rendered bottle with live tgfx liquid. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativePotionView' } })
export declare class NativePotionView extends View {
  public constructor()

  /** Bottle kind registered with `prepare`. */
  kind: string
  /** Liquid colour at the surface, `#RRGGBB`. */
  tint: string
  /** Liquid colour at the base, `#RRGGBB`; empty uses `tint`. */
  tintBase: string
  /** Fill level, 0–1. The liquid eases toward it. */
  level: number
  /** Light the liquid casts around the bottle, 0–1. */
  glow: number
  /** A soft colour wash filling the view behind the bottle, 0–1. */
  aura: number
  /** Horizontal speed of the bottle in points per second. */
  velocity: number
  /** Idle waves and bubbles; off lets the liquid settle and stop drawing. */
  animating: boolean

  /** Registers a bottle's glass and cavity PNG files once for every potion view. */
  prepare(
    kind: string,
    glassPath: string,
    maskPath: string,
    left: number,
    right: number,
    full: number,
    empty: number,
  ): void
  /** Whether a kind has been registered. */
  hasKind(kind: string): boolean
  /** Kicks the liquid sideways. */
  slosh(force: number): void
}
