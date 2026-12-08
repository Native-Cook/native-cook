import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'
export * from '#nitro/NativeBallTextView'

@iOS({ language: 'swift', implementation: { className: 'HybridNativeBallTextView' } })
export declare class NativeBallTextView extends View {
  public constructor()
  text: string
  fontSize: number
  weight: number
  kern: number
  tabular: boolean
  color: string
}
