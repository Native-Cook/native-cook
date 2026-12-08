import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'
export * from '#nitro/NativeBallActionView'

@iOS({ language: 'swift', implementation: { className: 'HybridNativeBallActionView' } })
export declare class NativeBallActionView extends View {
  public constructor()
  setLabel(text: string, token: number, reducedMotion: boolean): void
}
