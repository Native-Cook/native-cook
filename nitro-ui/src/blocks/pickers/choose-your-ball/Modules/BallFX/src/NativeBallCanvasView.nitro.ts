import { iOS } from 'nitro-core'
import type { View } from 'nitro-ui-renderer/hybrids'

export * from '#nitro/NativeBallCanvasView'

/** The picker ground, morphing wordmark and ball index, drawn with Tencent tgfx. */
@iOS({ language: 'swift', implementation: { className: 'HybridNativeBallCanvasView' } })
export declare class NativeBallCanvasView extends View {
  public constructor()

  /** One frame: offset, drain, sourceBoundary, stripTop, stripHeight, reducedMotion, chromeOpacity. */
  setScene(values: number[]): void
  /** Retargets glyphs by character and occurrence, preserving shared letters on quick changes. */
  setWordmark(hero: string, tail: string): void
  /** Ground colours in carousel slot order. */
  setPalette(colors: string[]): void
  /** JSON records in slot order: {shell:[hex,hex],accent,button,art,hero}. */
  setBalls(data: string[]): void
}
