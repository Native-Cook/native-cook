/**
 * The clocks of Doorway Splash, stepped on the UI thread once per frame.
 *
 * In the loop every value is a pure function of the loop time t (`loopFrame`, the designer's ref.html for #65). A touch
 * takes over at the frame on screen: the play clock `pt` keeps her walk, the title, the breath and the flare going,
 * while the door angle has its own driver (the loop's opening curve, a tween, the finger, or a spring). A tap (the
 * door or `Open the door`) opens the door and plays the walk-out from wherever it is; a second tap closes it in 0.8 s.
 * A horizontal drag on the door moves its free edge under the finger; on release it springs open (and she walks out)
 * or closed. 2 s after the last touch, once she is gone, the door closes and the loop restarts at t = 0.
 * Reduce Motion: no lens, flare sweep, dust or walking; the door opens with a 0.4 s crossfade to the open, lit state,
 * with her standing at k = 0.75 and the title lit.
 */

/** Loop period, s. */
export const LOOP = 6.0;
/** Full open angle, rad. */
export const TH_MAX = 1.4;
const CLOSE = 0.8;
const IDLE = 2.0;
const FADE = 0.4;
/** A frame gap over this (s) is a pause, not elapsed loop time: the app was in the background. */
const RESUME_GAP = 1;
/** Her steps: the bob's zeros, ph = (t − 0.9)·π/1.15. */
const STEP_T0 = 0.9;
const STEP = 1.15;
const PLAY_END = 5.9;
const WALK_END = 5.6;

/** The door's geometry, plate px (the scene shader's constants). */
const DOOR_X0 = 306;
const DOOR_X1 = 714;
const DOOR_Y1 = 1062;
const CAM_X = 512;
const FOCAL = 1500;
const PT_PER_PX = 568 / 1024;

export type Frame = {
  th: number;
  /** The leaf's projected free edge (plate px) and how open the gap is (0…1). */
  xf: number;
  o: number;
  /** Dust clock, s (period 6). */
  dustT: number;
  gx: number;
  gy: number;
  gs: number;
  ga: number;
  roll: number;
  swing: number;
  breath: number;
  stir: number;
  /** Flare: parked weight, sweep weight, sweep progress. */
  flareP: number;
  flareS: number;
  flareX: number;
  /** Type ring angle, rad. */
  ring: number;
  /** Title sweep (`sw`) and its fade multiplier. */
  sw: number;
  titleMul: number;
  /** Door openness for the UI (0…1). */
  open: number;
  lens: number;
  dust: number;
  /** Reduce Motion crossfade: draw `to` over this frame with alpha `k`. */
  to: Frame | null;
  k: number;
  /** The first frame after load: also draw every glow width and layer once, under the frame (`drawWarmup`). */
  warm: boolean;
};

function clamp01(x: number) {
  'worklet';
  return Math.min(1, Math.max(0, x));
}
function seg(t: number, a: number, b: number) {
  'worklet';
  return clamp01((t - a) / (b - a));
}
function io(x: number) {
  'worklet';
  return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2;
}
function oc(x: number) {
  'worklet';
  return 1 - Math.pow(1 - x, 3);
}
function sstep(x: number) {
  'worklet';
  const e = clamp01(x);
  return e * e * (3 - 2 * e);
}

/** The free edge's projected x (plate px) at angle th. */
export function freeX(th: number) {
  'worklet';
  const W = DOOR_X1 - DOOR_X0;
  const Z = W * Math.sin(th);
  return CAM_X + (DOOR_X0 - CAM_X + W * Math.cos(th)) * FOCAL / (FOCAL + Z);
}

/** The angle whose free edge projects to x (bisection; freeX falls monotonically over 0…π/2). */
export function thetaOfEdge(x: number) {
  'worklet';
  let a = 0;
  let b = Math.PI / 2;
  for (let i = 0; i < 28; i++) {
    const m = (a + b) / 2;
    if (freeX(m) > x) a = m;
    else b = m;
  }
  return (a + b) / 2;
}

/** The loop's opening curve on 0.4…1.9 s: ease-out cubic plus a small overshoot. */
function openCurve(x: number) {
  'worklet';
  return TH_MAX * oc(x) + 0.06 * Math.sin(x * Math.PI) * x;
}

export function thetaAt(t: number) {
  'worklet';
  if (t < 0.4) return 0;
  if (t < 1.9) return openCurve(seg(t, 0.4, 1.9));
  if (t < 5.0) return TH_MAX;
  if (t < 5.8) return TH_MAX * (1 - io(seg(t, 5.0, 5.8)));
  return 0;
}

/** The play time on the opening at which the door is at th (so a tap from a half-open door goes on from there). */
function openTimeOf(th: number) {
  'worklet';
  if (th <= 0) return 0.4;
  let a = 0;
  let b = 1;
  for (let i = 0; i < 24; i++) {
    const m = (a + b) / 2;
    if (openCurve(m) < th) a = m;
    else b = m;
  }
  return 0.4 + 1.5 * a;
}

type Walk = { gx: number; gy: number; gs: number; ga: number; roll: number; swing: number };

/** Her feet (plate px), scale, alpha and the walk's roll and suitcase swing at play time t. */
export function walkAt(t: number, walking = true): Walk {
  'worklet';
  let k: number;
  if (t < 0.9) k = 0;
  else if (t < 3.2) k = io(seg(t, 0.9, 3.2)) * 0.75;
  else if (t < 4.9) k = 0.75 + 0.25 * seg(t, 3.2, 4.9);
  else if (t < 5.6) k = 1 + 1.4 * Math.pow(seg(t, 4.9, 5.6), 1.6);
  else k = 0;
  const gy = 1000 + k * 290;
  const gs = 0.34 + k * 0.44;
  const gx = 515 + k * 25;
  const ga = t < 0.75 ? 0 : t < 1.1 ? seg(t, 0.75, 1.1) : t < 5.25 ? 1 : t < 5.6 ? 1 - seg(t, 5.25, 5.6) : 0;
  const ph = (Math.max(0, t - 0.9) * Math.PI) / 1.15;
  const w = walking && t > 0.9 && t < 5.6 ? 1 : 0;
  return {
    gx: gx + w * Math.sin(ph) * 6 * gs,
    gy: gy - w * Math.abs(Math.sin(ph)) * 16 * gs,
    gs, ga,
    roll: w * Math.sin(ph) * 0.021,
    swing: w * Math.sin(ph + 0.6) * 0.045,
  };
}

function breathAt(t: number) {
  'worklet';
  return t < 3.2 || t > 4.9 ? 1 : 1 + 0.14 * Math.sin(((t - 3.2) / 1.7) * Math.PI * 4);
}
function stirAt(t: number) {
  'worklet';
  return t < 1.5 ? 0 : t < 4.9 ? Math.min(1, (t - 1.5) / 1.2) : Math.max(0, 1 - (t - 4.9) / 0.6);
}
/** The sweep's weight: 0.1 s crossfades centred on 3.4 and 4.6 s (#65 answer 5). */
function sweepWeight(t: number) {
  'worklet';
  return sstep(seg(t, 3.35, 3.45)) * (1 - sstep(seg(t, 4.55, 4.65)));
}
function titleFade(t: number) {
  'worklet';
  return t < 5.4 ? 1 : 1 - seg(t, 5.4, 5.9);
}

/** A frame from the play time `pt` and the door angle `th`. */
function frameOf(pt: number, th: number, dustT: number, ring: number, still: boolean): Frame {
  'worklet';
  const xf = freeX(th);
  const o = clamp01((DOOR_X1 - xf) / (DOOR_X1 - DOOR_X0));
  const w = walkAt(pt, !still);
  const sweep = still ? 0 : sweepWeight(pt);
  return {
    th, xf, o, dustT,
    gx: w.gx, gy: w.gy, gs: w.gs, ga: w.ga, roll: w.roll, swing: w.swing,
    breath: still ? 1 : breathAt(pt),
    stir: still ? 0 : stirAt(pt),
    flareP: 1 - sweep,
    flareS: sweep,
    flareX: seg(pt, 3.4, 4.6),
    ring,
    sw: seg(pt, 1.6, 3.0),
    titleMul: titleFade(pt),
    open: Math.min(1, th / TH_MAX),
    lens: still ? 0 : 1,
    dust: still ? 0 : 1,
    to: null,
    k: 0,
    warm: false,
  };
}

export function loopFrame(t: number, ringOff = 0, dustOff = 0): Frame {
  'worklet';
  return frameOf(t, thetaAt(t), t + dustOff, (t * Math.PI) / 6 + ringOff, false);
}

/** Reduce Motion's two states: closed (the loop's rest) and open, lit, her standing at k = 0.75, the title lit. */
export function stillFrame(open: boolean): Frame {
  'worklet';
  if (!open) return frameOf(0, 0, 0, 0, true);
  const f = frameOf(3.2, TH_MAX, 0, 0, true);
  f.sw = 1;
  f.titleMul = 1;
  return f;
}

export const MODE = { auto: 0, live: 1, still: 2 } as const;
/** Door drivers in live mode. */
const DOOR = { follow: 0, tween: 1, drag: 2, spring: 3, hold: 4 } as const;

export type Core = {
  mode: number;
  /** Last frame timestamp, ms (-1 before the first). */
  last: number;
  /** Loop time of the auto mode, s. */
  t: number;
  ringOff: number;
  dustOff: number;
  /** Live: play clock (s on the loop's timeline) and whether it runs. */
  pt: number;
  playing: boolean;
  th: number;
  thV: number;
  door: number;
  tw0: number;
  tw1: number;
  twDur: number;
  twAge: number;
  /** Tween curve: 0 ease-in-out (close), 1 ease-out cubic (open). */
  twEase: number;
  springTo: number;
  dragEdge0: number;
  clock: number;
  ring: number;
  touches: number;
  idle: number;
  returning: boolean;
  /** Taken over from the loop and not yet tapped or dragged. */
  fresh: boolean;
  /** Reduce Motion: how far the crossfade to the open state is (0…1), its target, and the delay before the first. */
  sV: number;
  sTo: boolean;
  sWait: number;
  /** Frames left to warm the GPU pipelines on (the first one). */
  warmLeft: number;
  /** Events for the JS side. */
  thuds: number;
  steps: number;
  thudArmed: boolean;
  out: Frame;
};

export function newCore(): Core {
  return {
    mode: MODE.auto, last: -1, t: 0, ringOff: 0, dustOff: 0, pt: 0, playing: false, th: 0, thV: 0, door: DOOR.hold,
    tw0: 0, tw1: 0, twDur: 1, twAge: 0, twEase: 0, springTo: 0, dragEdge0: DOOR_X1, clock: 0, ring: 0, touches: 0,
    idle: 0, returning: false, fresh: false, sV: 0, sTo: false, sWait: 0, warmLeft: 1, thuds: 0, steps: 0, thudArmed: true,
    out: loopFrame(0),
  };
}

/** Leave the loop for the live drivers, from the frame on screen. */
function takeOver(c: Core) {
  'worklet';
  if (c.mode !== MODE.auto) return;
  c.mode = MODE.live;
  c.pt = c.t;
  c.playing = c.t >= 0.4 && c.t < PLAY_END;
  c.th = thetaAt(c.t);
  c.thV = 0;
  c.door = c.t >= 0.4 && c.t < 1.9 ? DOOR.follow : DOOR.hold;
  c.clock = c.t + c.dustOff;
  c.ring = (c.t * Math.PI) / 6 + c.ringOff;
  c.thudArmed = c.th < TH_MAX - 0.01;
  c.fresh = true;
}

function tween(c: Core, to: number, dur: number, ease: number) {
  'worklet';
  c.door = DOOR.tween;
  c.tw0 = c.th;
  c.tw1 = to;
  c.twDur = Math.max(0.05, dur);
  c.twAge = 0;
  c.twEase = ease;
}

/** Is the door on its way open (or open)? */
function opening(c: Core) {
  'worklet';
  if (c.door === DOOR.follow) return true;
  if (c.door === DOOR.tween) return c.tw1 > c.tw0;
  if (c.door === DOOR.spring) return c.springTo > 0;
  return c.th > TH_MAX / 2;
}

/** Open: the walk-out plays from wherever it is. */
function openDoor(c: Core) {
  'worklet';
  const walking = c.playing && c.pt > 0.75 && c.pt < WALK_END;
  if (!walking) {
    c.pt = openTimeOf(c.th);
    c.playing = true;
    if (c.pt < 1.9 && Math.abs(thetaAt(c.pt) - c.th) < 0.02) {
      c.door = DOOR.follow;
      return;
    }
    c.pt = Math.max(c.pt, 0.4);
  }
  tween(c, TH_MAX, 1.5 * (1 - c.th / TH_MAX), 1);
}

export function tap(c: Core) {
  'worklet';
  if (c.mode === MODE.still) {
    c.sTo = !c.sTo;
    c.sWait = 0;
    return;
  }
  // The first tap after taking over from the loop always opens; a second one closes.
  takeOver(c);
  const first = c.fresh;
  c.fresh = false;
  c.returning = false;
  c.idle = 0;
  if (!first && opening(c)) tween(c, 0, CLOSE * (c.th / TH_MAX), 0);
  else openDoor(c);
}

export function touchDown(c: Core) {
  'worklet';
  c.touches += 1;
  c.idle = 0;
  if (c.mode === MODE.still) return;
  takeOver(c);
  c.returning = false;
}

export function touchUp(c: Core) {
  'worklet';
  c.touches = Math.max(0, c.touches - 1);
  c.idle = 0;
}

export function dragStart(c: Core) {
  'worklet';
  if (c.mode !== MODE.live) return;
  c.fresh = false;
  c.door = DOOR.drag;
  c.dragEdge0 = freeX(c.th);
  c.thV = 0;
}

/** The free edge follows the finger (dx in design pt), rubber-banded past shut and fully open. */
export function dragTo(c: Core, dx: number) {
  'worklet';
  if (c.mode !== MODE.live || c.door !== DOOR.drag) return;
  const lo = freeX(TH_MAX);
  const x = c.dragEdge0 + dx / PT_PER_PX;
  let th = thetaOfEdge(Math.min(DOOR_X1, Math.max(lo, x)));
  if (x > DOOR_X1) th -= 0.08 * (1 - Math.exp(-(x - DOOR_X1) / 120));
  if (x < lo) th += 0.08 * (1 - Math.exp(-(lo - x) / 120));
  c.th = th;
}

/** Release: spring open (she walks out) or closed, carrying the finger's speed (vx, design pt/s). */
export function dragEnd(c: Core, vx: number) {
  'worklet';
  if (c.mode !== MODE.live || c.door !== DOOR.drag) return;
  const span = (DOOR_X1 - freeX(TH_MAX)) * PT_PER_PX;
  c.thV = (-vx / span) * TH_MAX;
  const open = vx < -300 ? true : vx > 300 ? false : c.th > TH_MAX / 2;
  c.door = DOOR.spring;
  c.springTo = open ? TH_MAX : 0;
  if (open && !(c.playing && c.pt > 0.75 && c.pt < WALK_END)) {
    c.pt = 0.75;
    c.playing = true;
  }
}

export function setStill(c: Core, still: boolean) {
  'worklet';
  if (still) {
    c.mode = MODE.still;
    c.sV = 0;
    c.sTo = true;
    c.sWait = 0.4;
  } else if (c.mode === MODE.still) {
    c.mode = MODE.auto;
    c.last = -1;
    c.t = 0;
    c.ringOff = 0;
    c.dustOff = 0;
  }
}

function stepDoor(c: Core, dt: number) {
  'worklet';
  const before = c.th;
  if (c.door === DOOR.follow) {
    if (c.pt >= 1.9) {
      c.th = TH_MAX;
      c.door = DOOR.hold;
    } else c.th = c.pt < 0.4 ? 0 : thetaAt(c.pt);
  } else if (c.door === DOOR.tween) {
    c.twAge += dt;
    const x = seg(c.twAge, 0, c.twDur);
    c.th = c.tw0 + (c.tw1 - c.tw0) * (c.twEase === 1 ? oc(x) : io(x));
    if (x >= 1) c.door = DOOR.hold;
  } else if (c.door === DOOR.spring) {
    // Response 0.45 s, damping ratio 0.8.
    const w = (2 * Math.PI) / 0.45;
    const h = Math.min(dt, 1 / 30);
    const a = -w * w * (c.th - c.springTo) - 2 * 0.8 * w * c.thV;
    c.thV += a * h;
    c.th += c.thV * h;
    if (Math.abs(c.th - c.springTo) < 0.0005 && Math.abs(c.thV) < 0.01) {
      c.th = c.springTo;
      c.thV = 0;
      c.door = DOOR.hold;
    }
  }
  // A soft thud when the door reaches full open; re-armed once it has swung back past halfway.
  if (c.thudArmed && before < TH_MAX - 0.001 && c.th >= TH_MAX - 0.001) {
    c.thuds += 1;
    c.thudArmed = false;
  }
  if (c.th < TH_MAX / 2) c.thudArmed = true;
}

/** One frame. `now` in ms. */
function advance(c: Core, now: number, autoPlay: boolean) {
  'worklet';
  // Live steps by the elapsed time capped at 0.1 s (its tweens and spring stay stable); the loop runs on the real
  // elapsed time, so a slow device keeps the 6 s period, except a gap over RESUME_GAP (back from the background),
  // which pauses it: the loop goes on where it was, without a jump or a catch-up.
  const raw = c.last < 0 ? 0 : Math.max(0, (now - c.last) / 1000);
  const dt = Math.min(0.1, raw);
  const lt = raw > RESUME_GAP ? 0 : raw;
  c.last = now;
  if (c.mode === MODE.still) {
    if (c.sWait > 0) c.sWait = Math.max(0, c.sWait - dt);
    else c.sV = c.sTo ? Math.min(1, c.sV + dt / FADE) : Math.max(0, c.sV - dt / FADE);
    const f = stillFrame(c.sV >= 1);
    if (c.sV > 0 && c.sV < 1) {
      f.to = stillFrame(true);
      f.k = c.sV;
    }
    c.out = f;
    return;
  }
  if (c.mode === MODE.auto) {
    if (autoPlay) c.t = (c.t + lt) % LOOP;
    c.out = loopFrame(c.t, c.ringOff, c.dustOff);
    return;
  }
  // Live.
  c.clock += dt;
  c.ring += (dt * Math.PI) / 6;
  // A door closing on her while she is still inside the room holds her there; once it is shut she is gone.
  const shut = !opening(c) && c.pt > 0.4 && walkAt(c.pt).gy <= DOOR_Y1 + 2;
  if (c.playing && !shut) {
    const before = c.pt;
    c.pt = Math.min(PLAY_END, c.pt + dt);
    // A light tick on each of her steps (the bob's zeros) while she is out and walking.
    for (let n = 1; n < 5; n++) {
      const s = STEP_T0 + n * STEP;
      if (s < WALK_END && before < s && c.pt >= s) c.steps += 1;
    }
    if (c.pt >= PLAY_END) c.playing = false;
  }
  stepDoor(c, dt);
  if (shut && c.th <= 0.0005 && c.door === DOOR.hold) {
    c.pt = 0;
    c.playing = false;
  }
  if (c.touches === 0) c.idle += dt;
  // 2 s after the last touch, once she is gone and the door is still: close, then back to the loop at t = 0.
  if (autoPlay && c.touches === 0 && c.idle >= IDLE && !c.playing) {
    if (c.th > 0.0005 && c.door === DOOR.hold) {
      tween(c, 0, CLOSE * (c.th / TH_MAX), 0);
      c.returning = true;
    } else if (c.th <= 0.0005 && c.door === DOOR.hold) {
      c.mode = MODE.auto;
      c.t = 0;
      c.th = 0;
      c.ringOff = c.ring;
      c.dustOff = c.clock;
      c.returning = false;
      c.out = loopFrame(0, c.ringOff, c.dustOff);
      return;
    }
  }
  c.out = frameOf(c.pt, c.th, c.clock, c.ring, false);
}

/** One frame (`now` in ms); the first one after load also warms the pipelines. */
export function step(c: Core, now: number, autoPlay: boolean) {
  'worklet';
  advance(c, now, autoPlay);
  c.out.warm = c.warmLeft > 0;
  if (c.warmLeft > 0) c.warmLeft -= 1;
}
