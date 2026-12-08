import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeBallStageView } from './NativeBallStageView.nitro'

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    BallStageView: { view: NativeBallStageView; props: SharedViewProps }
  }
}
export const BallStageView = registerView('BallStageView', () => new NativeBallStageView(), { ...viewPropsSetters })
export { NativeBallStageView }
