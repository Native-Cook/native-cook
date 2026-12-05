import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeStageFXView } from './NativeStageFXView.nitro'

export interface StageFXProps extends SharedViewProps {
  lights?: number
  originX?: number
  originY?: number
  reach?: number
  aimX?: number
  aimY?: number
  aim?: number
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    StageFXView: { view: NativeStageFXView; props: StageFXProps }
  }
}

/** tgfx-rendered stage lights. Get the native view through `ref` to call `pulse` and `burst`. */
export const StageFX = registerView('StageFXView', () => new NativeStageFXView(), {
  ...viewPropsSetters,
  lights: (view, value) => { view.lights = value ?? 0 },
  originX: (view, value) => { view.originX = value ?? 0 },
  originY: (view, value) => { view.originY = value ?? 0 },
  reach: (view, value) => { view.reach = value ?? 300 },
  aimX: (view, value) => { view.aimX = value ?? 0 },
  aimY: (view, value) => { view.aimY = value ?? 0 },
  aim: (view, value) => { view.aim = value ?? 0 },
})
export type { NativeStageFXView }
