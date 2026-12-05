import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeBlurView'

/** A UIKit backdrop blur whose strength eases natively. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeBlurView' } })
export declare class NativeBlurView extends View {
  public constructor()

  /** Blur strength, 0–1. */
  amount: number
}
