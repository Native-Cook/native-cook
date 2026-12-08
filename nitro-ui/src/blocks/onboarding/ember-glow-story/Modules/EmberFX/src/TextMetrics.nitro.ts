import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/TextMetrics'

/** Measures text set like `NativeWordView`, so JavaScript can lay the words out. */
@iOS({ language: 'swift', implementation: { className: 'HybridTextMetrics' } })
export declare class TextMetrics extends HybridObject {
  public constructor()
  /** The advance width of `text` in the system font's bold, in points. */
  width(text: string, fontSize: number, italic: boolean, kern: number): number
}
