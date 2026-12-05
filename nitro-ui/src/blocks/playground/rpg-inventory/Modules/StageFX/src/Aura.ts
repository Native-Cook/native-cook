import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeAuraView } from './NativeAuraView.nitro'

export type AuraMode = 'haze' | 'sheen' | 'glow' | 'seal'
const modes: Record<AuraMode, number> = { haze: 0, sheen: 1, glow: 2, seal: 3 }

export interface AuraProps extends SharedViewProps {
  mode?: AuraMode
  tint?: string
  tintEnd?: string
  intensity?: number
  radius?: number
  speed?: number
  period?: number
  seed?: number
  active?: boolean
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    AuraView: { view: NativeAuraView; props: AuraProps }
  }
}

/** A tgfx runtime-shader surface. Call `flare` through `ref`. */
export const AuraView = registerView('AuraView', () => new NativeAuraView(), {
  ...viewPropsSetters,
  mode: (view, value) => { view.mode = modes[value ?? 'haze'] },
  tint: (view, value) => { view.tint = value ?? '#2EA8FF' },
  tintEnd: (view, value) => { view.tintEnd = value ?? '' },
  intensity: (view, value) => { view.intensity = value ?? 1 },
  radius: (view, value) => { view.radius = value ?? 0 },
  speed: (view, value) => { view.speed = value ?? 1 },
  period: (view, value) => { view.period = value ?? 3.5 },
  seed: (view, value) => { view.seed = value ?? 0 },
  active: (view, value) => { view.active = value ?? true },
})
export type { NativeAuraView }
