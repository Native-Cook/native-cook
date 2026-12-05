import { NativePotionView } from 'app-stagefx'
import { bottleMeta } from './bottleMeta'
import roundGlass from './assets/potions/round-glass.png'
import roundMask from './assets/potions/round-mask.png'
import hexGlass from './assets/potions/hex-glass.png'
import hexMask from './assets/potions/hex-mask.png'
import coneGlass from './assets/potions/cone-glass.png'
import coneMask from './assets/potions/cone-mask.png'
import dropGlass from './assets/potions/drop-glass.png'
import dropMask from './assets/potions/drop-mask.png'
import onionGlass from './assets/potions/onion-glass.png'
import onionMask from './assets/potions/onion-mask.png'

export type Bottle = keyof typeof bottleMeta
export interface Potion {
  id: string
  name: string
  bottle: Bottle
  /** Liquid colour at the surface and at the base. */
  tint: string
  tintBase: string
  qty: number
  max: number
  effect: string
  desc: string
  attack: number
  defense: number
  magic: number
}

export const potions: Potion[] = [
  {
    id: 'life',
    name: 'Life Potion',
    bottle: 'round',
    tint: '#FF4062',
    tintBase: '#B3102E',
    qty: 3,
    max: 6,
    effect: 'Restores 50 HP',
    desc: 'Sweet and quick. Closes fresh wounds.',
    attack: 1,
    defense: 3,
    magic: 5,
  },
  {
    id: 'mana',
    name: 'Mana Elixir',
    bottle: 'hex',
    tint: '#6BFF8E',
    tintBase: '#0EA845',
    qty: 4,
    max: 6,
    effect: 'Restores 40 MP',
    desc: 'Moss and moonwater. Clears the mind.',
    attack: 1,
    defense: 1,
    magic: 6,
  },
  {
    id: 'clarity',
    name: 'Elixir of Clarity',
    bottle: 'cone',
    tint: '#5CC0FF',
    tintBase: '#6B3DFF',
    qty: 4,
    max: 6,
    effect: 'Boosts magic by +5 for 1 round',
    desc: 'Sharpens focus until the next turn.',
    attack: 2,
    defense: 1,
    magic: 5,
  },
  {
    id: 'phoenix',
    name: 'Phoenix Draught',
    bottle: 'drop',
    tint: '#FFD45C',
    tintBase: '#FF5A1F',
    qty: 3,
    max: 6,
    effect: 'Revives with 30 HP',
    desc: 'Ember-bright and fierce. Rise once more.',
    attack: 4,
    defense: 2,
    magic: 2,
  },
  {
    id: 'heart',
    name: 'Heartbloom Tonic',
    bottle: 'onion',
    tint: '#FF6FE0',
    tintBase: '#A21EFF',
    qty: 3,
    max: 6,
    effect: 'Restores 80 HP over time',
    desc: 'Petals steeped at dusk. Mends deeply.',
    attack: 1,
    defense: 4,
    magic: 3,
  },
]

export const potionById = (id: string) => potions.find((p) => p.id === id)!

/** Maps a stack size to a fill level that still reads as liquid when nearly empty. */
export const fillLevel = (p: Potion) => 0.22 + 0.78 * (p.qty / p.max)

const sources: Record<Bottle, [glass: typeof roundGlass, mask: typeof roundMask]> = {
  round: [roundGlass, roundMask],
  hex: [hexGlass, hexMask],
  cone: [coneGlass, coneMask],
  drop: [dropGlass, dropMask],
  onion: [onionGlass, onionMask],
}

let ready: Promise<void> | undefined

/** Uploads every Blender bottle to the shared tgfx registry once. */
export function preparePotions() {
  ready ??= (async () => {
    const host = new NativePotionView()
    await Promise.all(
      (Object.keys(sources) as Bottle[]).map(async (kind) => {
        if (host.hasKind(kind)) return
        const [glass, mask] = await Promise.all(sources[kind].map((s) => s.loadImage()))
        const [g, m] = await Promise.all([
          glass.saveToTemporaryFileAsync('png'),
          mask.saveToTemporaryFileAsync('png'),
        ])
        const b = bottleMeta[kind]
        host.prepare(kind, g, m, b.left, b.right, b.full, b.empty)
      }),
    )
  })()
  return ready
}
