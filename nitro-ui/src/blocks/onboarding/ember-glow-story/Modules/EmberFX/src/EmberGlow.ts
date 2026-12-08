import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeEmberGlowView } from './NativeEmberGlowView.nitro'

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    EmberGlowView: { view: NativeEmberGlowView; props: SharedViewProps }
  }
}

/** The tgfx glow. Describe it with `setGlow`/`setSpot` and move it with `setPose`, through `ref`. */
export const EmberGlowView = registerView('EmberGlowView', () => new NativeEmberGlowView(), {
  ...viewPropsSetters,
})
export { NativeEmberGlowView }
