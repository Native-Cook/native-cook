import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeBallCanvasView } from './NativeBallCanvasView.nitro'

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    BallCanvasView: { view: NativeBallCanvasView; props: SharedViewProps }
  }
}

/** Feed the canvas through its ref; layout comes from its full-screen native bounds. */
export const BallCanvasView = registerView('BallCanvasView', () => new NativeBallCanvasView(), {
  ...viewPropsSetters,
})
export { NativeBallCanvasView }
