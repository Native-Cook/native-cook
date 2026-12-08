import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeWordView'

/**
 * One word in the system font's bold, set three times on top of itself: in the plain colour,
 * in the lit colour, and lit with a halo. `lit` and `flash` show the two upper copies.
 * NitroUI's Text has no italic, letter spacing or text shadow, which the story needs.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeWordView' } })
export declare class NativeWordView extends View {
  public constructor()

  text: string
  fontSize: number
  italic: boolean
  /** Letter spacing in points. */
  kern: number
  /** Colours, `#RRGGBB` or `#RRGGBBAA`. */
  color: string
  litColor: string
  haloColor: string
  haloRadius: number
  /** How lit the word is, 0–1. */
  lit: number
  /** How strong the halo is, 0–1. */
  flash: number
}
