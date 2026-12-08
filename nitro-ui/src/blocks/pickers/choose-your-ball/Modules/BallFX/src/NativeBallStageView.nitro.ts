import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'
export * from '#nitro/NativeBallStageView'

@iOS({ language: 'swift', implementation: { className: 'HybridNativeBallStageView' } })
export declare class NativeBallStageView extends View {
  public constructor()
  setPose(offset: number, tilt: number, variant: string, reducedMotion: boolean): void
}
