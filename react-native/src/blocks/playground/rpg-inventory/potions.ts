import { bottleMeta } from "./bottleMeta";
const roundGlass = require("./assets/potions/round-glass.png");
const roundMask = require("./assets/potions/round-mask.png");
const hexGlass = require("./assets/potions/hex-glass.png");
const hexMask = require("./assets/potions/hex-mask.png");
const coneGlass = require("./assets/potions/cone-glass.png");
const coneMask = require("./assets/potions/cone-mask.png");
const dropGlass = require("./assets/potions/drop-glass.png");
const dropMask = require("./assets/potions/drop-mask.png");
const onionGlass = require("./assets/potions/onion-glass.png");
const onionMask = require("./assets/potions/onion-mask.png");

export type Bottle = keyof typeof bottleMeta;
export interface Potion {
  id: string;
  name: string;
  bottle: Bottle;
  /** Liquid colour at the surface and at the base. */
  tint: string;
  tintBase: string;
  qty: number;
  max: number;
  effect: string;
  desc: string;
  attack: number;
  defense: number;
  magic: number;
}

export const potions: Potion[] = [
  {
    id: "life",
    name: "Life Potion",
    bottle: "round",
    tint: "#FF4062",
    tintBase: "#B3102E",
    qty: 3,
    max: 6,
    effect: "Restores 50 HP",
    desc: "Sweet and quick. Closes fresh wounds.",
    attack: 1,
    defense: 3,
    magic: 5,
  },
  {
    id: "mana",
    name: "Mana Elixir",
    bottle: "hex",
    tint: "#6BFF8E",
    tintBase: "#0EA845",
    qty: 4,
    max: 6,
    effect: "Restores 40 MP",
    desc: "Moss and moonwater. Clears the mind.",
    attack: 1,
    defense: 1,
    magic: 6,
  },
  {
    id: "clarity",
    name: "Elixir of Clarity",
    bottle: "cone",
    tint: "#5CC0FF",
    tintBase: "#6B3DFF",
    qty: 4,
    max: 6,
    effect: "Boosts magic by +5 for 1 round",
    desc: "Sharpens focus until the next turn.",
    attack: 2,
    defense: 1,
    magic: 5,
  },
  {
    id: "phoenix",
    name: "Phoenix Draught",
    bottle: "drop",
    tint: "#FFD45C",
    tintBase: "#FF5A1F",
    qty: 3,
    max: 6,
    effect: "Revives with 30 HP",
    desc: "Ember-bright and fierce. Rise once more.",
    attack: 4,
    defense: 2,
    magic: 2,
  },
  {
    id: "heart",
    name: "Heartbloom Tonic",
    bottle: "onion",
    tint: "#FF6FE0",
    tintBase: "#A21EFF",
    qty: 3,
    max: 6,
    effect: "Restores 80 HP over time",
    desc: "Petals steeped at dusk. Mends deeply.",
    attack: 1,
    defense: 4,
    magic: 3,
  },
];

export const potionById = (id: string) => potions.find((p) => p.id === id)!;

/** Maps a stack size to a fill level that still reads as liquid when nearly empty. */
export const fillLevel = (p: Potion) => 0.22 + 0.78 * (p.qty / p.max);

export const sources: Record<
  Bottle,
  [glass: typeof roundGlass, mask: typeof roundMask]
> = {
  round: [roundGlass, roundMask],
  hex: [hexGlass, hexMask],
  cone: [coneGlass, coneMask],
  drop: [dropGlass, dropMask],
  onion: [onionGlass, onionMask],
};
