import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/Haptics'

/** Taptic Engine feedback. */
@iOS({ language: 'swift', implementation: { className: 'HybridHaptics' } })
export declare class Haptics extends HybridObject {
  public constructor()
  /** 0 light, 1 medium, 2 heavy, 3 soft, 4 rigid; intensity 0–1. */
  impact(style: number, intensity: number): void
  /** The tick of a picker moving between values. */
  selection(): void
  /** 0 success, 1 warning, 2 error. */
  notify(kind: number): void
}
