import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeNotchView'

/** A bar or panel whose edge forms a lit tab, drawn with tgfx. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeNotchView' } })
export declare class NativeNotchView extends View {
  public constructor()

  /** 0: header bar with a tab below its edge. 1: panel with a tab above its top edge. */
  shape: number
  /** Tab width in points. The shape springs toward it. */
  notchWidth: number
  /** Tab depth in points. */
  notchDepth: number
  /** Tab centre in points; negative centres it. Springs when it changes. */
  center: number
  /** y of the bar edge or the panel's top edge. */
  edge: number
  /** Panel corner radius. */
  radius: number
  /** Blurred edge light, 0–1. */
  glow: number
  /** A light that travels along the edge. */
  shimmer: boolean
  /** Edge light colour. */
  tint: string
  fillTop: string
  fillBottom: string
  stroke: string
}
