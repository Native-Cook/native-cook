import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeWordView } from './NativeWordView.nitro'

export interface WordProps extends SharedViewProps {
  text?: string
  fontSize?: number
  italic?: boolean
  kern?: number
  color?: string
  litColor?: string
  haloColor?: string
  haloRadius?: number
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    WordView: { view: NativeWordView; props: WordProps }
  }
}

/** A word that can light up and flash. `lit` and `flash` are set through `ref` each frame. */
export const WordView = registerView('WordView', () => new NativeWordView(), {
  ...viewPropsSetters,
  text: (view, value) => { view.text = value ?? '' },
  fontSize: (view, value) => { view.fontSize = value ?? 17 },
  italic: (view, value) => { view.italic = value ?? false },
  kern: (view, value) => { view.kern = value ?? 0 },
  color: (view, value) => { view.color = value ?? '#FFFFFF' },
  litColor: (view, value) => { view.litColor = value ?? '#FFFFFF' },
  haloColor: (view, value) => { view.haloColor = value ?? '#FFFFFF' },
  haloRadius: (view, value) => { view.haloRadius = value ?? 0 },
})
export { NativeWordView }
