/**
 * Portrait Bend's motion: the 8 s loop of ref.html (#73) with the Stage 1 answers, the touch core, the full-screen
 * view and Reduce Motion. Every frame is a pure function of two clocks:
 * - the loop time `t` (the arc's four turns, the landing flash), and
 * - the free clock `T` (the dust's drift, the grain), which never resets, so a touch and the return after it never
 *   make them jump. Untouched, `T` equals `t`.
 * Positions are in panels: `rot` 1 turns the arc by one panel (STEP rad); the prints repeat every 4 panels, so any
 * multiple of 4 is the rest picture.
 */

/** Loop period, s. */
export const LOOP = 8;
/** A frame gap over this (s) is a pause, not elapsed loop time: the app was in the background. */
const RESUME_GAP = 1;
/** One panel along the ring, rad: (226 + 20) / 1200. */
export const STEP = (226 + 20) / 1200;
/** Turn starts, s; each turns the arc one panel over DUR s (back-out, c1 1.1). */
export const STEPS = [0.9, 2.9, 4.9, 6.9];
const DUR = 0.85;
/** One panel of drag, pt (a panel and its gap at z = 0, seen 1:1). */
export const PANEL_PT = 246;
/** Captions per print (k = 0..3). */
export const CAPTIONS: [string, string][] = [
  ['No. 07', 'Inès, in rust'],
  ['No. 12', 'Mara, champagne'],
  ['No. 19', 'Lou, in tulle'],
  ['No. 23', 'Noor, velvet'],
];
/** The centre panel on screen (design pt): a tap there opens it. */
export const CENTRE = { x0: 83.5, x1: 309.5, y0: 150, y1: 661 };

/** Release: a spring from the finger's velocity to the panel it would reach in 0.3 s. */
const SPRING = { w: (2 * Math.PI) / 0.55, z: 0.75, reach: 0.3 };
const IDLE_MS = 2000;
const TICK_MS = 100;
const ZOOM_MS = 400;
/** Reduce Motion: crossfades, and the swipe that steps one portrait. */
const FADE_MS = 300;
const SWIPE_PT = 40;
/**
 * The turn blur spreads 4 samples over 1/60 s of the turn. A fling is faster than any turn of the loop (1500 pt/s is
 * 6 panels/s, the loop peaks at 4.75), and past that the samples part into four ghosts, so the blur's speed is capped
 * at the loop's peak: the loop is drawn as ref, a fling blurs like the loop's fastest frame.
 */
const BLUR_MAX = 4.8;

export type Scene = {
  /** Arc position, panels. */
  rot: number;
  /** Its speed, panels/s (the turn blur). */
  rotV: number;
  /** Prints stepped on (Reduce Motion), whole number. */
  shift: number;
  /** Full-screen view, 0..1. */
  zoom: number;
};
/** One frame: the scene, and in a crossfade the scene fading in over it. */
export type Frame = {
  a: Scene;
  b: Scene | null;
  mix: number;
  flash: number;
  /** Dust clock, s in [0, 8). */
  dust: number;
  /** Grain phase, fract(T · 7). */
  grain: number;
  pill: number;
};
export type Quality = { samplesRest: number; floorHalf: boolean };
/** Where the 393 × 852 design sits: left edge (design x = 0) and scale (height / 852). */
export type Place = { ox: number; s: number };

type Fade = { from: Scene; to: Scene; at: number };

export type Core = {
  /** The cold start: the clock stays at t = 0 and every input is ignored until the scene is fully shown (pbg-gate). */
  hold: boolean;
  started: boolean;
  last: number;
  now: number;
  /** 0 the loop, 1 touch, 2 Reduce Motion. */
  mode: number;
  t: number;
  T: number;
  pos: number;
  vel: number;
  rv: number;
  down: boolean;
  downAt: number;
  grabPos: number;
  lastTouch: number;
  spring: boolean;
  target: number;
  home: boolean;
  h0: number;
  h1: number;
  hAt: number;
  hDur: number;
  open: boolean;
  zFrom: number;
  zAt: number;
  seen: number;
  lastTickAt: number;
  ticks: number;
  taps: number;
  pill: number;
  /** Reduce Motion: touched (the still loop paused), the shown scene and its crossfade. */
  rmTouched: boolean;
  rmScene: Scene;
  fade: Fade | null;
  /** Reduce Motion: a step asked for while a crossfade runs; it starts when that one ends (never cut into, never lost). */
  next: Scene | null;
  out: Frame;
};

function clamp01(x: number) {
  'worklet';
  return Math.min(1, Math.max(0, x));
}
function seg(t: number, a: number, b: number) {
  'worklet';
  return clamp01((t - a) / (b - a));
}
/** ref.html's `ob`: back-out with c1 = 1.1 (overshoots by 4.9 %). */
export function backOut(x: number) {
  'worklet';
  const c1 = 1.1;
  const c3 = c1 + 1;
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  return 1 + c3 * (x - 1) ** 3 + c1 * (x - 1) ** 2;
}
function easeInOut(x: number) {
  'worklet';
  return x < 0.5 ? 2 * x * x : 1 - (-2 * x + 2) ** 2 / 2;
}
export function mod4(i: number) {
  'worklet';
  return ((i % 4) + 4) % 4;
}
function fract(x: number) {
  'worklet';
  return x - Math.floor(x);
}
/** ref's `rotAt`: panels turned by loop time t. */
export function rotAt(t: number) {
  'worklet';
  let r = 0;
  for (let i = 0; i < STEPS.length; i++) r += backOut(seg(t, STEPS[i], STEPS[i] + DUR));
  return r;
}
/** ref's turn speed (panels/s): the backward difference over 10 ms. */
export function rotVAt(t: number) {
  'worklet';
  return (rotAt(t) - rotAt(Math.max(0, t - 0.01))) / 0.01;
}
/**
 * The landing flash: ref's e^(−6x) from 0.7 of each turn. ref keeps it for 0.6 s, so the last one (6.9 s) would run
 * past the seam (to 8.095 s, 0.048 at t = 8) and jump to 0 there. Here each lasts FLASH_LEN = 0.505 s, the time
 * from the last one's start to t = 8, and is lowered by its end value so it reaches 0 smoothly: within 0.048 of ref's
 * value at every t (×0.05 on screen), and every flash is over exactly at t = 8.
 */
const FLASH_LEN = LOOP - STEPS[STEPS.length - 1] - DUR * 0.7;
const FLASH_END = Math.exp(-6 * FLASH_LEN);
export function flashAt(t: number) {
  'worklet';
  let f = 0;
  for (let i = 0; i < STEPS.length; i++) {
    const x = t - STEPS[i] - DUR * 0.7;
    if (x > 0 && x < FLASH_LEN) f = Math.max(f, (Math.exp(-x * 6) - FLASH_END) / (1 - FLASH_END));
  }
  return f;
}

function scene(rot: number, rotV: number, shift: number, zoom: number): Scene {
  'worklet';
  return { rot, rotV, shift, zoom };
}

/** The untouched loop at loop time t (free clock T for the dust and grain; untouched T = t). */
export function loopFrame(t: number, T = t): Frame {
  'worklet';
  const tt = ((t % LOOP) + LOOP) % LOOP;
  const TT = ((T % LOOP) + LOOP) % LOOP;
  return {
    a: scene(rotAt(tt), rotVAt(tt), 0, 0),
    b: null,
    mix: 0,
    flash: flashAt(tt),
    dust: TT,
    grain: fract(TT * 7),
    pill: 0,
  };
}

/**
 * Reduce Motion's loop at loop time t: the arc never turns; at each turn start every print steps one on with a
 * 0.3 s crossfade (4 steps close the loop). No flash, the dust and the grain frozen (answer 9).
 */
export function stillFrame(t: number): Frame {
  'worklet';
  const tt = ((t % LOOP) + LOOP) % LOOP;
  let n = 0;
  let mix = 0;
  for (let i = 0; i < STEPS.length; i++) {
    if (tt >= STEPS[i]) {
      n = i + 1;
      mix = seg(tt, STEPS[i], STEPS[i] + FADE_MS / 1000);
    }
  }
  const fading = n > 0 && mix < 1;
  return {
    a: scene(0, 0, fading ? n - 1 : mod4(n), 0),
    b: fading ? scene(0, 0, n, 0) : null,
    mix: fading ? mix : 0,
    flash: 0,
    dust: 0,
    grain: 0,
    pill: 0,
  };
}

/** The first frame on screen (the cold start's still, the warm-up and the held frames): t = 0 of the loop or of Reduce Motion. */
export function firstFrame(reduced: boolean): Frame {
  'worklet';
  return reduced ? stillFrame(0) : loopFrame(0);
}

export function newCore(): Core {
  return {
    hold: true, started: false, last: 0, now: 0, mode: 0, t: 0, T: 0, pos: 0, vel: 0, rv: 0, down: false, downAt: 0, grabPos: 0,
    lastTouch: 0, spring: false, target: 0, home: false, h0: 0, h1: 0, hAt: 0, hDur: 0, open: false, zFrom: 0, zAt: -1e9,
    seen: 0, lastTickAt: -1e9, ticks: 0, taps: 0, pill: 0, rmTouched: false, rmScene: scene(0, 0, 0, 0), fade: null, next: null,
    out: loopFrame(0),
  };
}

/** The full-screen view's zoom (0..1) now: a 0.4 s ease-in-out toward `open`. */
function zoomOf(c: Core) {
  'worklet';
  const to = c.open ? 1 : 0;
  const u = easeInOut(seg(c.now, c.zAt, c.zAt + ZOOM_MS));
  return c.zFrom + (to - c.zFrom) * u;
}
function setOpen(c: Core, open: boolean) {
  'worklet';
  if (c.open === open) return;
  c.zFrom = zoomOf(c);
  c.open = open;
  c.zAt = c.now;
  c.taps += 1;
}

/** Reduce Motion: a crossfade is running. */
function isFading(c: Core) {
  'worklet';
  return c.fade !== null && c.now - c.fade.at < FADE_MS;
}

/**
 * Reduce Motion: crossfade from what is on screen to `to` over 0.3 s. While one runs, `to` waits for it (`next`, the
 * latest ask wins) and starts as it ends, so a fade is never cut into (no jump, and two captions never show at once).
 * `rmScene` is always the latest target, so the next ask builds on it.
 */
function fadeTo(c: Core, to: Scene) {
  'worklet';
  if (isFading(c)) {
    c.next = to;
    c.rmScene = to;
    return;
  }
  const from = c.fade ? c.fade.to : c.rmScene;
  c.fade = { from, to, at: c.now };
  c.rmScene = to;
}

function tick(c: Core) {
  'worklet';
  if (c.now - c.lastTickAt >= TICK_MS) {
    c.ticks += 1;
    c.lastTickAt = c.now;
  }
}

/** Takes the arc from whatever moves it (the loop, a home slide, a spring) at its current place. */
function takeOver(c: Core) {
  'worklet';
  if (c.mode === 0) {
    c.pos = rotAt(c.t);
    c.vel = rotVAt(c.t);
    c.rv = c.vel;
    c.mode = 1;
    c.seen = Math.round(c.pos);
  }
  c.home = false;
}

/** Reduce Motion on (the still loop from t = 0) or off (the loop restarts at t = 0). */
export function setStill(c: Core, on: boolean) {
  'worklet';
  if (on === (c.mode === 2)) return;
  c.mode = on ? 2 : 0;
  c.t = 0;
  c.down = false;
  c.spring = false;
  c.home = false;
  c.open = false;
  c.zFrom = 0;
  c.zAt = -1e9;
  c.rmTouched = false;
  c.rmScene = scene(0, 0, 0, 0);
  c.fade = null;
  c.next = null;
}

export function touchDown(c: Core) {
  'worklet';
  if (c.hold) return;
  c.down = true;
  c.downAt = c.now;
  c.lastTouch = c.now;
  if (c.mode === 2) {
    if (!c.rmTouched) {
      // A step fading in keeps fading (no cut to its end).
      const F = stillFrame(c.t);
      c.rmScene = F.b ?? F.a;
      c.fade = F.b ? { from: F.a, to: F.b, at: c.now - F.mix * FADE_MS } : null;
      c.rmTouched = true;
    }
    return;
  }
  takeOver(c);
  c.spring = false;
  c.grabPos = c.pos;
}

/** The finger `dx` pt from where it went down: dragging left brings the right panel in. Off while open. */
export function dragTo(c: Core, dx: number) {
  'worklet';
  if (c.hold) return;
  c.lastTouch = c.now;
  if (c.mode !== 1 || c.open) return;
  c.pos = c.grabPos - dx / PANEL_PT;
}

/** Release, with the finger's velocity (pt/s) and travel (pt); `moved` false for a tap. */
export function touchUp(c: Core, vx: number, dx: number, moved: boolean) {
  'worklet';
  if (c.hold) return;
  c.down = false;
  c.lastTouch = c.now;
  if (c.mode === 2) {
    if (moved && !c.open && Math.abs(dx) > SWIPE_PT) {
      const S = c.rmScene;
      fadeTo(c, scene(0, 0, S.shift + (dx < 0 ? 1 : -1), S.zoom));
      tick(c);
    }
    return;
  }
  if (c.mode !== 1) return;
  const v = moved && !c.open ? -vx / PANEL_PT : 0;
  c.vel = v;
  c.target = Math.round(c.pos + v * SPRING.reach);
  c.spring = true;
}

/** A tap at design point (x, y): open the centre panel (or the pill), or close the full-screen view. */
export function tapAt(c: Core, x: number, y: number, onPill: boolean) {
  'worklet';
  if (c.hold) return;
  const onCentre = x >= CENTRE.x0 && x <= CENTRE.x1 && y >= CENTRE.y0 && y <= CENTRE.y1;
  if (c.mode === 2) {
    const S = c.rmScene;
    if (S.zoom > 0.5) fadeTo(c, scene(0, 0, S.shift, 0));
    else if (onCentre || onPill) fadeTo(c, scene(0, 0, S.shift, 1));
    else return;
    c.taps += 1;
    return;
  }
  if (c.open) setOpen(c, false);
  else if (onCentre || onPill) {
    setOpen(c, true);
    c.target = Math.round(c.pos);
    c.spring = true;
  }
}

/** The Open gallery button (accessibility, or a tap on the pill). */
export function openGallery(c: Core) {
  'worklet';
  if (c.hold) return;
  touchDown(c);
  tapAt(c, -1, -1, true);
  touchUp(c, 0, 0, false);
}

/** Accessibility increment (+1) / decrement (−1): one panel on or back. */
export function adjust(c: Core, d: number) {
  'worklet';
  if (c.hold) return;
  c.lastTouch = c.now;
  if (c.mode === 2) {
    touchDown(c);
    c.down = false;
    fadeTo(c, scene(0, 0, c.rmScene.shift + d, c.rmScene.zoom));
    tick(c);
    return;
  }
  takeOver(c);
  c.target = (c.spring ? c.target : Math.round(c.pos)) + d;
  c.spring = true;
}

export function setPill(c: Core, on: boolean) {
  'worklet';
  if (c.hold) return;
  c.pill = on ? 1 : 0;
}

/**
 * How fast the caption fades with the arc's distance from a whole panel: 1 − CAPTION_FADE · distance. Only the caption
 * of the nearest panel is ever drawn, so a swap is sequential (the owner's rule): in a loop turn the old one is fully
 * out 0.112 s after the turn starts (distance 1 / 2.2), nothing shows for two frames, and the new one fades in from
 * 0.140 s to 0.405 s. ref's 4 put it out in 0.057 s, faster than the rule's 0.12 s.
 */
const CAPTION_FADE = 2.2;

/** The caption now: the print under the centre (k) and its alpha. */
export function captionOf(s: Scene) {
  'worklet';
  const n = Math.round(s.rot);
  return { k: mod4(n + s.shift), alpha: 1 - clamp01(Math.abs(s.rot - n) * CAPTION_FADE) };
}

function stepTouch(c: Core, dt: number) {
  'worklet';
  const prev = c.pos;
  if (c.down) {
    // the finger sets pos (dragTo)
  } else if (c.spring) {
    const n = Math.max(1, Math.ceil(dt * 240));
    const h = dt / n;
    for (let i = 0; i < n; i++) {
      const acc = -SPRING.w * SPRING.w * (c.pos - c.target) - 2 * SPRING.z * SPRING.w * c.vel;
      c.vel += acc * h;
      c.pos += c.vel * h;
    }
    if (Math.abs(c.pos - c.target) < 1e-4 && Math.abs(c.vel) < 1e-3) {
      c.pos = c.target;
      c.vel = 0;
      c.spring = false;
    }
  } else if (c.home) {
    const u = seg(c.now, c.hAt, c.hAt + c.hDur * 1000);
    c.pos = c.h0 + (c.h1 - c.h0) * backOut(u);
    if (u >= 1) {
      c.home = false;
      c.mode = 0;
      c.t = 0;
      c.pos = 0;
      c.rv = 0;
      return;
    }
  }
  // Panels passed under the finger or its fling tick; the automatic slide home is silent.
  const r = Math.round(c.pos);
  if (r !== c.seen) {
    if (c.down || c.spring) tick(c);
    c.seen = r;
  }
  const inst = dt > 0 ? (c.pos - prev) / dt : 0;
  c.rv = c.down ? c.rv * 0.5 + inst * 0.5 : inst;
  if (!c.down && !c.spring && !c.home && c.now - c.lastTouch >= IDLE_MS) {
    if (c.open) {
      setOpen(c, false);
      c.taps -= 1; // closing on its own is silent
    } else if (zoomOf(c) <= 0) {
      const h1 = 4 * Math.round(c.pos / 4);
      if (Math.abs(h1 - c.pos) < 1e-6) {
        c.mode = 0;
        c.t = 0;
        c.pos = 0;
        c.rv = 0;
      } else {
        c.home = true;
        c.h0 = c.pos;
        c.h1 = h1;
        c.hAt = c.now;
        c.hDur = DUR + 0.3 * Math.max(0, Math.abs(h1 - c.pos) - 1);
      }
    }
  }
}

/** `lt`: the loop's elapsed time (s), uncapped (see `step`). */
function stepStill(c: Core, lt: number, autoPlay: boolean): Frame {
  'worklet';
  if (!c.rmTouched) {
    if (autoPlay) c.t = (c.t + lt) % LOOP;
    return stillFrame(c.t);
  }
  if (c.fade && c.now - c.fade.at >= FADE_MS) {
    const shown = c.fade.to;
    c.fade = c.next ? { from: shown, to: c.next, at: c.now } : null;
    c.next = null;
  }
  if (!c.down && !c.fade && c.now - c.lastTouch >= IDLE_MS) {
    const S = c.rmScene;
    if (S.zoom > 0) fadeTo(c, scene(0, 0, S.shift, 0));
    else if (mod4(S.shift) !== 0) fadeTo(c, scene(0, 0, 0, 0));
    else {
      c.rmTouched = false;
      c.t = 0;
      c.rmScene = scene(0, 0, 0, 0);
      return stillFrame(0);
    }
  }
  const f = c.fade;
  return {
    a: f ? f.from : c.rmScene,
    b: f ? f.to : null,
    mix: f ? seg(c.now, f.at, f.at + FADE_MS) : 0,
    flash: 0,
    dust: 0,
    grain: 0,
    pill: 0,
  };
}

/** One frame at `now` (ms): advances the clocks and the touch core, and writes `c.out`. */
export function step(c: Core, now: number, autoPlay: boolean) {
  'worklet';
  if (!c.started) {
    c.started = true;
    c.last = now;
  }
  // Held (the cold start): the first frame, the clock not running; the first frame after it advances one interval.
  if (c.hold) {
    c.last = now;
    c.now = now;
    const F = firstFrame(c.mode === 2);
    F.pill = c.pill;
    c.out = F;
    return;
  }
  // Touch steps by the elapsed time capped at 0.05 s (its springs stay stable); the loop runs on the real elapsed
  // time, so a slow device keeps the 8 s period, except a gap over RESUME_GAP (back from the background), which
  // pauses it: the loop goes on where it was, without a jump or a catch-up.
  const raw = Math.max(0, (now - c.last) / 1000);
  const dt = Math.min(0.05, raw);
  const lt = raw > RESUME_GAP ? 0 : raw;
  c.last = now;
  c.now = now;
  let F: Frame;
  if (c.mode === 2) {
    F = stepStill(c, lt, autoPlay);
  } else {
    if (autoPlay || c.mode === 1) c.T = (c.T + (c.mode === 1 ? dt : lt)) % LOOP;
    if (c.mode === 1) stepTouch(c, dt);
    if (c.mode === 0) {
      if (autoPlay) c.t = (c.t + lt) % LOOP;
      F = loopFrame(c.t, c.T);
    } else {
      F = {
        a: scene(c.pos, c.rv, 0, zoomOf(c)),
        b: null,
        mix: 0,
        flash: 0,
        dust: c.T,
        grain: fract(c.T * 7),
        pill: 0,
      };
    }
  }
  F.pill = c.pill;
  c.out = F;
}

/** The shader's uniforms for one scene of a frame; `floor` 0 ref (floor inline), 1 main over a floor canvas, 2 that canvas. */
export function uniformsOf(S: Scene, F: Frame, place: Place, q: Quality, floor: number) {
  'worklet';
  const rot = S.rot - 4 * Math.floor(S.rot / 4);
  const still = Math.abs(S.rotV) < 1e-4;
  return {
    uOrigin: [place.ox, 0],
    uScale: place.s,
    uRot: rot * STEP,
    uRotV: Math.max(-BLUR_MAX, Math.min(BLUR_MAX, S.rotV)) * STEP,
    uDust: F.dust,
    uGrain: F.grain,
    uFlash: F.flash,
    uShift: mod4(S.shift),
    uZoom: S.zoom,
    uSamples: floor === 2 || (still && q.samplesRest === 1) ? 1 : 4,
    uFloor: floor,
  };
}
