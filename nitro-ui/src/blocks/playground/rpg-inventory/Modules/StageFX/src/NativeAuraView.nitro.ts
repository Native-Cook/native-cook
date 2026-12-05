import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeAuraView'

/** A living GPU shader surface: drifting haze, a sweeping sheen, a breathing glow or a turning seal. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeAuraView' } })
export declare class NativeAuraView extends View {
  public constructor()

  /** 0 haze, 1 sheen, 2 glow, 3 seal. */
  mode: number
  /** Main colour, `#RRGGBB`. */
  tint: string
  /** Second colour, `#RRGGBB`; empty uses `tint`. */
  tintEnd: string
  /** Strength, 0–1. Eased natively. */
  intensity: number
  /** Corner radius of the surface the effect is clipped to, in points. */
  radius: number
  /** Time scale; 1 is the designed pace. */
  speed: number
  /** Seconds between sheen sweeps. */
  period: number
  /** Phase offset, 0–1, so neighbours do not move in lockstep. */
  seed: number
  /** Runs the clock; off lets the effect settle and stop drawing. */
  active: boolean

  /** A brief surge of light. */
  flare(): void
}
