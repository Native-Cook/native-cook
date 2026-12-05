import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeMeterView'

/** A striped progress bar drawn with tgfx. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeMeterView' } })
export declare class NativeMeterView extends View {
  public constructor()

  /** Fill, 0–1. Springs when it changes. */
  value: number
  tint: string
  tintEnd: string
  track: string

  /** Flares the leading edge, for a gain. */
  pulse(): void
}
