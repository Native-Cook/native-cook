/**
 * The clocks of the screen, stepped on the UI thread once per frame.
 *
 * In the loop every value is a pure function of the loop time t (`loopFrame`), as the designer's `ref.html` for #66
 * computes it: 18 % with two warm panes; seven gifts at 0.7…4.9 s, each lighting its group of panes one by one with a
 * flicker and stepping the progress up; dusk to night over 0.2–5.4 s; the funded beat over 5.4–6.8 s; everything
 * easing back to 18 % over 6.8–7.8 s. Every clock closes at t = 8.
 *
 * A touch takes over (live mode, answers 13–15 on #66): gifts already launched finish, the rest are dropped; a pill
 * tap launches the next unlit group; night follows the progress; at 100 % the funded beat plays and the title holds
 * "Funded."; 2 s after the last touch (not before the beat ends) everything eases back to 18 % over 1 s and the loop
 * restarts at t = 0. Reduce Motion (answer 17): one pass with no orbs, rain or couple, each group crossfading on over
 * 0.3 s at the gift times, then it holds at 100 %; a pill tap lights the next group at once, or replays when held.
 *
 * Text swaps in sequence, never crossfading (the owner's rule): the title and the pill label fade fully out, then the
 * new copy fades in on the same curve (`swapOut`, `swapIn`), in the loop, under touch and in Reduce Motion.
 *
 * Cold start: every clock holds at t = 0 (`Core.hold`, the poster's frame) until `rfp-gate` reveals the scene; the
 * first step after `release` is t = 0.
 */

/** Loop period, s. */
export const LOOP = 8.0;
/** The progress at rest. */
export const START = 0.18;
/** Gift launch times in the loop, s. */
export const GIFTS = [0.7, 1.4, 2.1, 2.8, 3.5, 4.2, 4.9];
const STEP = (1 - START) / GIFTS.length;

/** The 25 panes in design px of the 1024 × 1536 plate: [x0, y0, x1, y1, top] (top 1: the gable, 2: the left roof). */
export const PANES = [
  [410, 600, 483, 659, 1], [410, 668, 483, 775, 0], [490, 560, 552, 659, 1], [490, 668, 552, 775, 0],
  [572, 560, 648, 659, 1], [572, 668, 648, 775, 0], [655, 600, 768, 659, 1], [655, 668, 768, 775, 0],
  [168, 650, 232, 812, 2], [240, 650, 303, 812, 2], [310, 650, 348, 812, 2], [168, 830, 232, 1018, 0],
  [240, 830, 303, 1018, 0], [310, 830, 348, 1018, 0], [410, 836, 770, 862, 0], [410, 868, 515, 1055, 0],
  [520, 878, 578, 1058, 0], [582, 868, 688, 1052, 0], [692, 868, 742, 1055, 0], [875, 800, 935, 842, 0],
  [945, 800, 1010, 842, 0], [875, 850, 935, 1000, 0], [945, 850, 1010, 1000, 0], [5, 842, 32, 1020, 0],
  [38, 842, 64, 1020, 0],
];
/**
 * Each pane's sheen phase: the reference's `fract(sin(i * 12.9898) * 43758.5)` as its GPU computes it, in 32-bit
 * floats (double precision gives other phases, and the sheens land elsewhere on the glass).
 */
export const SHEEN = [
  0, 0.9219, 0.0508, 0.5469, 0.3203, 0.2969, 0.4336, 0.9795, 0.1865, 0.459, 0.8047, 0.8633, 0.3672, 0.0625, 0.1699,
  0.4441, 0.1855, 0.7813, 0.6641, 0.168, 0.207, 0.6406, 0.4712, 0.96, 0.5664,
];
/** Lit from the start. */
export const LIT = [5, 17];
/** The group each gift lights, in order; an orb lands on its group's first pane. */
export const GROUPS = [[11, 12, 13], [1, 3], [21, 22, 19], [15, 16, 18], [8, 9, 10, 0], [2, 4, 6, 7], [14, 20, 23, 24]];
const N = PANES.length;
const G = GROUPS.length;
/** Each pane's group and place in it (−1: lit from the start). */
const PANE_GROUP: number[] = [];
const PANE_K: number[] = [];
for (let i = 0; i < N; i++) {
  PANE_GROUP.push(-1);
  PANE_K.push(0);
}
GROUPS.forEach((grp, g) => grp.forEach((i, k) => {
  PANE_GROUP[i] = g;
  PANE_K[i] = k;
}));

/** Orb flight and burst, s. */
export const FLY = 0.45;
export const BURST = 0.55;
const STAGGER = 0.12;
const FLICK = 0.25;
const FUND_FROM = 5.4;
const FUND_LEN = 1.4;
const BACK_FROM = 6.8;
const BACK = 1.0;
/**
 * The title and pill swap, centred where funded crosses 0.02 (answer 10's moments, about 5.41 s and 6.79 s): the old
 * copy fades fully out over SWAP_HALF, then the new one fades in over SWAP_HALF.
 */
const SWAP_HALF = 0.12;
const SWAP = 2 * SWAP_HALF;
const EDGE = (FUND_LEN * Math.asin(0.02)) / Math.PI;
const SWAP_IN = FUND_FROM + EDGE;
const SWAP_OUT = BACK_FROM - EDGE;
/** Live: the funded beat starts this long after the last launch (5.4 − 4.9 in the loop). */
const FUND_AFTER = FUND_FROM - GIFTS[G - 1];
const IDLE = 2.0;
const NIGHT_TAU = 0.3;
const STILL_FADE = 0.3;
const NONE = 1e9;

function clamp01(x: number) {
  'worklet';
  return Math.min(1, Math.max(0, x));
}
function seg(t: number, a: number, b: number) {
  'worklet';
  return clamp01((t - a) / (b - a));
}
/** Ease-in-out quad. */
function io(x: number) {
  'worklet';
  return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2;
}
/** Ease-out cubic. */
function oc(x: number) {
  'worklet';
  return 1 - Math.pow(1 - x, 3);
}
function smooth(x: number) {
  'worklet';
  return x * x * (3 - 2 * x);
}
/**
 * The two copies' alphas at the swap's linear position x (0: the first copy, 1: the second). The first fades out over
 * the first half on a smoothstep, the second fades in over the second half on the same curve: at most one is ever
 * above 0.
 */
export function swapOut(x: number) {
  'worklet';
  return x < 0.5 ? 1 - smooth(Math.min(1, Math.max(0, 2 * x))) : 0;
}
export function swapIn(x: number) {
  'worklet';
  return x > 0.5 ? smooth(Math.min(1, Math.max(0, 2 * x - 1))) : 0;
}
/** A pane flickering on: a = 0…1 over 0.25 s (the reference's curve: up to 0.33, down to 0.3·a, then up to 1). */
function flick(a: number) {
  'worklet';
  if (a < 0) return 0;
  if (a > 1) return 1;
  return (a < 0.33 ? 1 : a < 0.55 ? 0.3 : 1) * a;
}

export function progAt(t: number) {
  'worklet';
  if (t >= BACK_FROM) return 1 - (1 - START) * io(seg(t, BACK_FROM, BACK_FROM + BACK));
  let p = START;
  for (let g = 0; g < G; g++) {
    const at = GIFTS[g];
    if (t > at + FLY) p += STEP;
    else if (t > at) p += STEP * oc(seg(t, at, at + FLY));
  }
  return Math.min(1, p);
}
export function nightAt(t: number) {
  'worklet';
  if (t < 0.2) return 0;
  if (t < FUND_FROM) return io(seg(t, 0.2, FUND_FROM));
  if (t < BACK_FROM) return 1;
  return 1 - io(seg(t, BACK_FROM, BACK_FROM + BACK));
}
function fundAt(t: number) {
  'worklet';
  return t > FUND_FROM && t < BACK_FROM ? Math.sin(seg(t, FUND_FROM, BACK_FROM) * Math.PI) : 0;
}
/** The pre-launch flash (from 0.05 s before a launch, 0.6 s long). */
function hitOf(age: number) {
  'worklet';
  const a = age + 0.05;
  return a > 0 && a < 0.6 ? Math.exp(-a * 5) : 0;
}
/** The title's linear swap position in the loop (0: "Rebuild Lakeview Library", 1: "Funded. Thank you."). */
function swapAt(t: number) {
  'worklet';
  return seg(t, SWAP_IN - SWAP / 2, SWAP_IN + SWAP / 2) * (1 - seg(t, SWAP_OUT - SWAP / 2, SWAP_OUT + SWAP / 2));
}

export type People = { hx: number; hy: number; hs: number; ha: number; roll: number };
/** The couple walking toward the entrance: feet (design px), scale, opacity and roll at loop time t. */
export function peopleAt(t: number): People {
  'worklet';
  const k = t < 7.4 ? seg(t, 0, 7.4) : 1;
  const kk = 1 - Math.pow(1 - k, 1.35);
  const hy = 1360 - kk * 270;
  const hs = 0.27 - kk * 0.15;
  const hx = 560 - kk * 30;
  const ph = (t * Math.PI) / 0.55;
  const ha = t < 0.4 ? seg(t, 0, 0.4) : t < 6.6 ? 1 : 1 - seg(t, 6.6, 7.3);
  return { hx: hx + Math.sin(ph) * 5 * hs, hy: hy - Math.abs(Math.sin(ph)) * 10 * hs, hs, ha, roll: Math.sin(ph) * 0.018 };
}

export type Frame = {
  /** Progress 0.18…1, night 0…1, the funded glow, the launch flash. */
  prog: number;
  night: number;
  fund: number;
  hit: number;
  /** The title and pill swap's linear position, 0…1 (`swapOut` and `swapIn` give the two copies' alphas). */
  swap: number;
  /** Each pane's on-level. */
  on: number[];
  /** Each gift's orb age in s (−1: none); orb g flies to GROUPS[g][0]. */
  orbs: number[];
  /** Rain rings and drizzle (closing at 8 s), clouds and stars (any clock), rain on/off. */
  T: number;
  C: number;
  rain: number;
  people: People;
};

export function loopFrame(t: number): Frame {
  'worklet';
  const on: number[] = [];
  const rev = t >= BACK_FROM ? 1 - io(seg(t, BACK_FROM, BACK_FROM + BACK)) : 1;
  for (let i = 0; i < N; i++) {
    const g = PANE_GROUP[i];
    if (g < 0) {
      on.push(1);
      continue;
    }
    on.push(flick((t - (GIFTS[g] + FLY + PANE_K[i] * STAGGER)) / FLICK) * rev);
  }
  const orbs: number[] = [];
  let hit = 0;
  for (let g = 0; g < G; g++) {
    const a = t - GIFTS[g];
    orbs.push(a >= 0 && a < FLY + BURST ? a : -1);
    hit = Math.max(hit, hitOf(a));
  }
  return {
    prog: progAt(t), night: nightAt(t), fund: fundAt(t), hit, swap: swapAt(t), on, orbs, T: t, C: t, rain: 1,
    people: peopleAt(t),
  };
}

export const MODE = { auto: 0, live: 1, still: 2 } as const;

export type Core = {
  mode: number;
  last: number;
  start: number;
  /** Live and still: seconds since the mode began, and the loop time it began at (the couple and the rain go on). */
  clock: number;
  t0: number;
  /** Each group's launch on `clock` (NONE: not launched), and whether a finger launched it. */
  launch: number[];
  user: number[];
  burstSeen: number[];
  /** Still: the next scheduled gift. */
  sched: number;
  /** Live night, the title swap's linear position. */
  night: number;
  swap: number;
  /** The way back to 18 % (its start on `clock`, or NONE) and the values it starts from. */
  back: number;
  from: { prog: number; night: number; fund: number; on: number[] };
  fundSeen: boolean;
  touches: number;
  idle: number;
  /** A touch since the last 100 %: the next 100 % is announced. */
  watching: boolean;
  /** Events for the JS side: launches by a finger (light haptic), their bursts (success), 100 % while watched. */
  launches: number;
  bursts: number;
  fundeds: number;
  /** Every clock holds at t = 0 (the poster's frame) until the scene is on screen (`release`). */
  hold: boolean;
  out: Frame;
};

function fill(n: number, v: number): number[] {
  'worklet';
  const a: number[] = [];
  for (let i = 0; i < n; i++) a.push(v);
  return a;
}

export function newCore(): Core {
  return {
    mode: MODE.auto, last: -1, start: -1, clock: 0, t0: 0, launch: fill(G, NONE), user: fill(G, 0), burstSeen: fill(G, 0),
    sched: 0, night: 0, swap: 0, back: NONE, from: { prog: START, night: 0, fund: 0, on: fill(N, 0) }, fundSeen: false,
    touches: 0, idle: 0, watching: false, launches: 0, bursts: 0, fundeds: 0, hold: true, out: loopFrame(0),
  };
}

function loopTime(c: Core) {
  'worklet';
  return c.start < 0 ? 0 : ((c.last - c.start) / 1000) % LOOP;
}

function resetGifts(c: Core) {
  'worklet';
  for (let g = 0; g < G; g++) {
    c.launch[g] = NONE;
    c.user[g] = 0;
    c.burstSeen[g] = 0;
  }
  c.back = NONE;
  c.fundSeen = false;
  c.sched = 0;
}

/** The loop hands over to live mode at loop time t, keeping what is on screen. */
function takeOver(c: Core, t: number) {
  'worklet';
  c.mode = MODE.live;
  c.clock = 0;
  c.t0 = t;
  resetGifts(c);
  for (let g = 0; g < G; g++) {
    if (GIFTS[g] <= t) {
      c.launch[g] = GIFTS[g] - t;
      c.burstSeen[g] = 1;
    }
  }
  c.fundSeen = t >= FUND_FROM;
  c.night = nightAt(t);
  c.swap = swapAt(t);
  if (t >= BACK_FROM) {
    c.back = BACK_FROM - t;
    c.from = { prog: 1, night: 1, fund: 0, on: fill(N, 1) };
  }
}

/** The next group not yet launched, or −1. */
function nextGroup(c: Core) {
  'worklet';
  for (let g = 0; g < G; g++) if (c.launch[g] >= NONE) return g;
  return -1;
}
function lastLaunch(c: Core) {
  'worklet';
  let last = -NONE;
  for (let g = 0; g < G; g++) {
    if (c.launch[g] >= NONE) return NONE;
    last = Math.max(last, c.launch[g]);
  }
  return last;
}

/** A touch anywhere: the loop holds (live); on the pill it also gives a gift. */
export function touchDown(c: Core, onPill: boolean) {
  'worklet';
  if (c.hold) return;
  c.watching = true;
  c.idle = 0;
  if (c.mode === MODE.still) {
    if (!onPill || c.back < NONE) return;
    const g = nextGroup(c);
    if (g >= 0) {
      c.launch[g] = c.clock;
      c.user[g] = 1;
      c.launches += 1;
    } else if (c.back >= NONE && c.clock - lastLaunch(c) >= FUND_AFTER + FUND_LEN) {
      // Held at 100 %: ease back to 18 %, then replay.
      c.back = c.clock;
      c.from = { prog: c.out.prog, night: c.out.night, fund: c.out.fund, on: c.out.on.slice() };
    }
    return;
  }
  if (c.mode === MODE.auto) takeOver(c, loopTime(c));
  c.touches += 1;
  if (!onPill || c.back < NONE) return;
  const g = nextGroup(c);
  if (g < 0) return;
  c.launch[g] = c.clock;
  c.user[g] = 1;
  c.launches += 1;
}

export function touchUp(c: Core) {
  'worklet';
  if (c.hold) return;
  c.touches = Math.max(0, c.touches - 1);
  c.idle = 0;
}

/** Live and still frames from the launches. */
function giftFrame(c: Core, still: boolean): Frame {
  'worklet';
  const on: number[] = [];
  let prog = START;
  let hit = 0;
  const orbs: number[] = [];
  for (let g = 0; g < G; g++) {
    const age = c.clock - c.launch[g];
    if (age >= 0) prog += age > FLY ? STEP : STEP * oc(seg(age, 0, FLY));
    if (!still) hit = Math.max(hit, hitOf(age));
    orbs.push(!still && age >= 0 && age < FLY + BURST ? age : -1);
  }
  for (let i = 0; i < N; i++) {
    const g = PANE_GROUP[i];
    if (g < 0) {
      on.push(1);
      continue;
    }
    const age = c.clock - c.launch[g];
    on.push(still ? seg(age, 0, STILL_FADE) : flick((age - FLY - PANE_K[i] * STAGGER) / FLICK));
  }
  const last = lastLaunch(c);
  const s = c.clock - (last + FUND_AFTER);
  const fund = last < NONE && s > 0 && s < FUND_LEN ? Math.sin((Math.PI * s) / FUND_LEN) : 0;
  const tA = c.t0 + c.clock;
  return {
    prog: Math.min(1, prog), night: c.night, fund, hit, swap: c.swap, on, orbs,
    T: still ? 0 : tA % LOOP, C: still ? 0 : tA, rain: still ? 0 : 1,
    people: !still && tA < LOOP ? peopleAt(tA) : { hx: 560, hy: 1360, hs: 0.27, ha: 0, roll: 0 },
  };
}

function stepGifts(c: Core, dt: number, still: boolean, autoPlay: boolean, now: number) {
  'worklet';
  c.clock += dt;
  if (still) {
    // The scheduled gifts light the next unlit group at the loop's gift times.
    while (c.sched < G && c.clock >= GIFTS[c.sched]) {
      const g = nextGroup(c);
      if (g >= 0) c.launch[g] = GIFTS[c.sched];
      c.sched += 1;
    }
  }
  let F = giftFrame(c, still);
  const last = lastLaunch(c);
  const sinceLast = last < NONE ? c.clock - last : -1;
  const funded = last < NONE && sinceLast >= FUND_AFTER;
  if (funded && !c.fundSeen) {
    c.fundSeen = true;
    if (c.watching) {
      c.fundeds += 1;
      c.watching = false;
    }
  }
  for (let g = 0; g < G; g++) {
    if (!still && c.user[g] > 0 && c.burstSeen[g] === 0 && c.clock - c.launch[g] >= FLY) {
      c.burstSeen[g] = 1;
      c.bursts += 1;
    }
  }

  // Night: the loop's curve in Reduce Motion; live, it follows the progress.
  if (still) c.night = nightAt(Math.min(c.clock, FUND_FROM));
  else c.night += ((F.prog - START) / (1 - START) - c.night) * (1 - Math.exp(-dt / NIGHT_TAU));
  // The title swaps as in the loop, out then in: centred on funded crossing 0.02.
  const swapTo = last < NONE && sinceLast >= FUND_AFTER - SWAP / 2 + EDGE && c.back >= NONE ? 1 : 0;
  c.swap = swapTo > c.swap ? Math.min(swapTo, c.swap + dt / SWAP) : Math.max(swapTo, c.swap - dt / SWAP);
  F.night = c.night;
  F.swap = c.swap;

  if (c.back < NONE) {
    const r = io(seg(c.clock - c.back, 0, BACK));
    const k = 1 - r;
    const on: number[] = [];
    for (let i = 0; i < N; i++) on.push(PANE_GROUP[i] < 0 ? 1 : c.from.on[i] * k);
    c.night = c.from.night * k;
    F = { ...F, prog: START + (c.from.prog - START) * k, night: c.night, fund: c.from.fund * k, hit: 0, on, orbs: fill(G, -1) };
    if (c.clock - c.back >= BACK) {
      resetGifts(c);
      c.night = 0;
      if (still) c.clock = 0;
      F = { ...F, prog: START, night: 0, fund: 0, on: giftFrame(c, false).on };
      if (!still && autoPlay && c.touches === 0 && c.idle >= IDLE) {
        c.mode = MODE.auto;
        c.start = now;
        c.out = loopFrame(0);
        return;
      }
    }
  }
  c.out = F;
  if (still) return;

  if (c.touches > 0) {
    c.idle = 0;
    return;
  }
  c.idle += dt;
  if (!autoPlay || c.idle < IDLE || c.back < NONE) return;
  if (last < NONE && sinceLast < FUND_AFTER + FUND_LEN) return;
  let resting = true;
  for (let g = 0; g < G; g++) if (c.launch[g] < NONE) resting = false;
  if (resting) {
    c.mode = MODE.auto;
    c.start = now;
    c.out = loopFrame(0);
    return;
  }
  // Ease back to 18 % from where it is, then the loop restarts at t = 0.
  c.back = c.clock;
  c.from = { prog: F.prog, night: F.night, fund: F.fund, on: F.on.slice() };
}

export function step(c: Core, now: number, autoPlay: boolean) {
  'worklet';
  const raw = c.last < 0 ? -1 : (now - c.last) / 1000;
  const dt = raw < 0 ? 0 : Math.min(Math.max(raw, 0), 0.05);
  c.last = now;
  if (c.hold) {
    // The first frame, as the poster shows it, until the scene is on screen.
    c.start = -1;
    c.out = c.mode === MODE.still ? giftFrame(c, true) : loopFrame(0);
    return;
  }
  if (c.mode === MODE.auto) {
    if (autoPlay) {
      if (c.start < 0) c.start = now;
      c.out = loopFrame(loopTime(c));
      return;
    }
    takeOver(c, 0);
  }
  stepGifts(c, dt, c.mode === MODE.still, autoPlay, now);
}

/** The scene is on screen: the clocks start at the next step, at t = 0 (that step advances nothing). */
export function release(c: Core) {
  'worklet';
  c.hold = false;
  c.last = -1;
}

/** The first frame the screen shows (the poster), for the loop or Reduce Motion: what `step` gives while held. */
export function firstFrame(still: boolean): Frame {
  const c = newCore();
  setStill(c, still);
  step(c, 0, true);
  return c.out;
}

export function setStill(c: Core, still: boolean) {
  'worklet';
  if (still && c.mode !== MODE.still) {
    c.mode = MODE.still;
    c.clock = 0;
    c.t0 = 0;
    c.night = 0;
    c.swap = 0;
    resetGifts(c);
  } else if (!still && c.mode === MODE.still) {
    c.mode = MODE.auto;
    c.start = -1;
  }
}

/** The counter's amount (dollars, to 100) and neighbours at progress p. */
export function countsOf(p: number) {
  'worklet';
  return { amount: Math.round((p * 100000) / 100) * 100, neighbours: Math.round(146 + p * 740) };
}
