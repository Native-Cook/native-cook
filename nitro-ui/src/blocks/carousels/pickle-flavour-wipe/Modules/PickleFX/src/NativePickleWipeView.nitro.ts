import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativePickleWipeView'

/**
 * The whole pickle shop, drawn with tgfx: each flavour's page, the slash that wipes the next
 * one in, the bar and the dots. JavaScript computes the scene and sends it once a frame.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridNativePickleWipeView' } })
export declare class NativePickleWipeView extends View {
  public constructor()

  /** Decoded PNG files: the jars (mango, lime, garlic) and the foods (carrot, lime, garlic). */
  setImages(jars: string[], foods: string[]): void
  /** The safe area's top and bottom in points. */
  setInsets(top: number, bottom: number): void
  /** One frame: `from, fromAge, to, toAge, reveal, dir, fade, ambient`. */
  setScene(values: number[]): void
}
