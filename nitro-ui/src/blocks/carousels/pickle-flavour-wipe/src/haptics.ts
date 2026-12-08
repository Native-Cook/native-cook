import { Haptics } from 'app-picklefx'

let engine: Haptics | null = null
const get = () => (engine ??= new Haptics())

export const haptic = {
  /** A light impact, like expo-haptics' ImpactFeedbackStyle.Light in the React Native version. */
  light: () => {
    try {
      get().impact(0, 1)
    } catch {}
  },
}
