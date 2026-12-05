import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeNotchView } from './NativeNotchView.nitro'

export interface NotchProps extends SharedViewProps {
  shape?: 'bar' | 'panel'
  notchWidth?: number
  notchDepth?: number
  center?: number
  edge?: number
  radius?: number
  glow?: number
  shimmer?: boolean
  tint?: string
  fillTop?: string
  fillBottom?: string
  stroke?: string
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    NotchView: { view: NativeNotchView; props: NotchProps }
  }
}

/** The notched bar or panel. Tab width, depth and centre spring natively. */
export const NotchView = registerView('NotchView', () => new NativeNotchView(), {
  ...viewPropsSetters,
  shape: (view, value) => { view.shape = value === 'panel' ? 1 : 0 },
  notchWidth: (view, value) => { view.notchWidth = value ?? 150 },
  notchDepth: (view, value) => { view.notchDepth = value ?? 30 },
  center: (view, value) => { view.center = value ?? -1 },
  edge: (view, value) => { view.edge = value ?? 20 },
  radius: (view, value) => { view.radius = value ?? 22 },
  glow: (view, value) => { view.glow = value ?? 0.6 },
  shimmer: (view, value) => { view.shimmer = value ?? false },
  tint: (view, value) => { view.tint = value ?? '#2EA8FF' },
  fillTop: (view, value) => { view.fillTop = value ?? '' },
  fillBottom: (view, value) => { view.fillBottom = value ?? '' },
  stroke: (view, value) => { view.stroke = value ?? '' },
})
export type { NativeNotchView }
