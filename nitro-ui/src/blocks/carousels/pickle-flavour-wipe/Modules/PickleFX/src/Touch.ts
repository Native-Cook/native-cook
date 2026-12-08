import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeTouchView } from './NativeTouchView.nitro'

export interface TouchProps extends SharedViewProps {
  onTouch?: (phase: number, x: number, y: number) => void
  accessibilityText?: string
  accessibilityHintText?: string
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    TouchView: { view: NativeTouchView; props: TouchProps }
  }
}

/** Reports touches with their position; see `NativeTouchView`. */
export const TouchView = registerView('TouchView', () => new NativeTouchView(), {
  ...viewPropsSetters,
  onTouch: (view, value) => { view.onTouch = value },
  accessibilityText: (view, value) => { view.accessibilityText = value ?? '' },
  accessibilityHintText: (view, value) => { view.accessibilityHintText = value ?? '' },
})
export { NativeTouchView }
