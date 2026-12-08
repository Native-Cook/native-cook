import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeBallActionView } from './NativeBallActionView.nitro'
declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    BallActionView: { view: NativeBallActionView; props: SharedViewProps }
  }
}
export const BallActionView = registerView('BallActionView', () => new NativeBallActionView(), { ...viewPropsSetters })
export { NativeBallActionView }
