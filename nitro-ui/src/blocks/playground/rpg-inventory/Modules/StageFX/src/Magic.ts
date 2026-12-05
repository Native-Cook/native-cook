import { registerView, viewPropsSetters, type SharedViewProps } from 'nitro-ui-renderer'
import { NativeMagicView } from './NativeMagicView.nitro'

export interface MagicProps extends SharedViewProps {
  intensity?: number
  tint?: string
  originX?: number
  originY?: number
  reach?: number
  rays?: number
  sparkle?: number
  dust?: number
}

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    MagicView: { view: NativeMagicView; props: MagicProps }
  }
}

/** tgfx bloom, rays and sparkles. Call `burst` through `ref`. */
export const MagicView = registerView('MagicView', () => new NativeMagicView(), {
  ...viewPropsSetters,
  intensity: (view, value) => { view.intensity = value ?? 0 },
  tint: (view, value) => { view.tint = value ?? '#49C4FF' },
  originX: (view, value) => { view.originX = value ?? 0.5 },
  originY: (view, value) => { view.originY = value ?? 0.3 },
  reach: (view, value) => { view.reach = value ?? 180 },
  rays: (view, value) => { view.rays = value ?? 1 },
  sparkle: (view, value) => { view.sparkle = value ?? 1 },
  dust: (view, value) => { view.dust = value ?? 0 },
})
export type { NativeMagicView }
