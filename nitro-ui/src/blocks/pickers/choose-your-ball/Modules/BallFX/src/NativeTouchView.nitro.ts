import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeTouchView'

/**
 * A transparent view that reports raw touches with their position, which NitroUI's gesture
 * recognizers do not give: phase 0 down, 1 moved, 2 up, 3 cancelled, and 4 when VoiceOver
 * activates it.
 */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeTouchView' } })
export declare class NativeTouchView extends View {
  public constructor()

  onTouch?: (phase: number, x: number, y: number) => void
  /** What VoiceOver reads; it then treats the view as a button. */
  accessibilityText: string
  setControls(labels: string[], offset: number, stripTop: number, actionTop: number, actionHeight: number, currentLabel: string): void
}
