import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeMeterView } from './NativeMeterView.nitro'

export interface MeterProps extends SharedViewProps {
  value?: number
  tint?: string
  tintEnd?: string
  track?: string
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    MeterView: { view: NativeMeterView; props: MeterProps }
  }
}

/** Striped tgfx progress bar. `value` springs natively; call `pulse` through `ref`. */
export const MeterView = registerView('MeterView', () => new NativeMeterView(), {
  ...viewPropsSetters,
  value: (view, value) => { view.value = value ?? 0 },
  tint: (view, value) => { view.tint = value ?? '#1E8FFF' },
  tintEnd: (view, value) => { view.tintEnd = value ?? '#7FD8FF' },
  track: (view, value) => { view.track = value ?? '#081723' },
})
export type { NativeMeterView }
