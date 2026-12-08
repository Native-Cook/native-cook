import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/LaunchArguments'

/** Reads `-name value` launch arguments, for holding the demo still at a moment. */
@iOS({ language: 'swift', implementation: { className: 'HybridLaunchArguments' } })
export declare class LaunchArguments extends HybridObject {
  public constructor()
  /** The value given as `-name value` at launch, or an empty string. */
  value(name: string): string
}
