import { Haptics } from 'app-stagefx'

// Taptic feedback, one vocabulary for the whole game.
let engine: Haptics | null = null
const get = () => (engine ??= new Haptics())
const safe = (fn: () => void) => {
  try {
    fn()
  } catch {}
}

export const haptic = {
  /** Moving between options. */
  tick: () => safe(() => get().selection()),
  /** A light press. */
  tap: () => safe(() => get().impact(0, 0.8)),
  /** Something solid: a sort, an equip. */
  thud: () => safe(() => get().impact(4, 0.7)),
  /** A bottle settling into place. */
  land: () => safe(() => get().impact(3, 1)),
  success: () => safe(() => get().notify(0)),
}
