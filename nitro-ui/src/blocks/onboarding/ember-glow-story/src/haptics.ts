import { Haptics } from 'app-emberfx'

let engine: Haptics | null = null
const get = () => (engine ??= new Haptics())

export const haptic = {
  /** A page turned by a tap, like expo-haptics' selectionAsync in the React Native version. */
  tick: () => {
    try {
      get().selection()
    } catch {}
  },
}
