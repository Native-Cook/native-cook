import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativePotionView } from './NativePotionView.nitro'

export interface PotionProps extends SharedViewProps {
  kind?: string
  tint?: string
  tintBase?: string
  level?: number
  glow?: number
  aura?: number
  velocity?: number
  animating?: boolean
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    PotionView: { view: NativePotionView; props: PotionProps }
  }
}

/** A potion bottle with live tgfx liquid. Register bottle images with `prepare` first. */
export const PotionView = registerView('PotionView', () => new NativePotionView(), {
  ...viewPropsSetters,
  kind: (view, value) => { view.kind = value ?? '' },
  tint: (view, value) => { view.tint = value ?? '#FF3366' },
  tintBase: (view, value) => { view.tintBase = value ?? '' },
  level: (view, value) => { view.level = value ?? 0.6 },
  glow: (view, value) => { view.glow = value ?? 0.6 },
  aura: (view, value) => { view.aura = value ?? 0 },
  velocity: (view, value) => { view.velocity = value ?? 0 },
  animating: (view, value) => { view.animating = value ?? true },
})
export { NativePotionView }
