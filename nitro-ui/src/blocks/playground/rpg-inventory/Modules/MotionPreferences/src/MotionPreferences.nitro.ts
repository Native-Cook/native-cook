import { Android, iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/MotionPreferences'

@iOS({ language: 'swift', implementation: { className: 'HybridMotionPreferences' } })
@Android({ language: 'kotlin', implementation: { className: 'HybridMotionPreferences' } })
export declare class MotionPreferences extends HybridObject {
  public constructor()
  isReducedMotionEnabled(): boolean
}
