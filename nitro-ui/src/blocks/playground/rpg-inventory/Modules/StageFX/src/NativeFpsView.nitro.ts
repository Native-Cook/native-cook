import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeFpsView'

/** A frame-rate HUD: the UI thread's presented FPS with a live tgfx sparkline. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeFpsView' } })
export declare class NativeFpsView extends View {
  public constructor()

  /** Frames per second measured on the JS thread; 0 hides it. */
  jsFps: number
}
