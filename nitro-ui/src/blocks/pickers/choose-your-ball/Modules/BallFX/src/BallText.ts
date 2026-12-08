import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeBallTextView } from './NativeBallTextView.nitro'
export interface BallTextProps extends SharedViewProps {
  text: string
  fontSize?: number
  weight?: number
  kern?: number
  tabular?: boolean
  color?: string
}
declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    BallTextView: { view: NativeBallTextView; props: BallTextProps }
  }
}
export const BallTextView = registerView('BallTextView', () => new NativeBallTextView(), {
  ...viewPropsSetters,
  text: (v, x) => { v.text = x },
  fontSize: (v, x) => { v.fontSize = x ?? 9 },
  weight: (v, x) => { v.weight = x ?? 900 },
  kern: (v, x) => { v.kern = x ?? 0 },
  tabular: (v, x) => { v.tabular = x ?? false },
  color: (v, x) => { v.color = x ?? '#FFFFFF' },
})
