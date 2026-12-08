import { iOS, type HybridObject } from 'nitro-core'
export * from '#nitro/BallTextMetrics'

@iOS({ language: 'swift', implementation: { className: 'HybridBallTextMetrics' } })
export declare class BallTextMetrics extends HybridObject {
  public constructor()
  width(text: string, size: number, kern: number, weight: number, tabular: boolean): number
  fontScale(): number
}
