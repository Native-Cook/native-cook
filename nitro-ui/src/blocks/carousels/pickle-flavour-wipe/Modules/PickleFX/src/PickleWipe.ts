import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativePickleWipeView } from './NativePickleWipeView.nitro'

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    PickleWipeView: { view: NativePickleWipeView; props: SharedViewProps }
  }
}

/** The tgfx pages. Feed it with `setImages`, `setInsets` and `setScene` through `ref`. */
export const PickleWipeView = registerView('PickleWipeView', () => new NativePickleWipeView(), {
  ...viewPropsSetters,
})
export { NativePickleWipeView }
