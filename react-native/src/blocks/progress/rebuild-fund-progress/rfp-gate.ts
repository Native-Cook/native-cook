/**
 * The cold start, stepped on the UI thread once per frame (as #67's gate, without its quality fallback).
 *
 * The first frame is drawn offscreen at load (the poster) with the scene canvas' own picture, which compiles the
 * scene's pipeline before that canvas mounts. The poster shows until the scene canvas has drawn: after the canvas
 * reports its first recording installed, the third frame callback that comes on time reveals it (a 0.2 s crossfade
 * over the identical poster) and only then are the clocks released, at t = 0. The loop's first 0.7 s are its rest at
 * 18 % (the couple fading in, the drizzle), so a first present that lands a few frames late still shows t ≈ 0.
 * Numbers in, numbers out: no Skia object.
 *
 * If the reveal has not begun FALLBACK_MS after the gate's first frame (frames never come on time: a software GPU, a
 * slow device), it begins anyway once the scene canvas has its first recording, with the same crossfade; the screen
 * never stays on the poster. The canvas mounts right after the poster is drawn, so the fallback never has to mount it.
 */

/** Frame callbacks after the scene canvas reported its first recording, each on time, before the reveal. */
export const READY_FRAMES = 3;
/** A frame interval longer than this (ms) restarts the count: the main thread was busy (a pipeline compile). */
const ON_TIME_MS = 50;
/** The poster → scene crossfade, s. */
export const REVEAL = 0.2;
/**
 * The fallback deadline, ms after the gate's first frame (the frame callback starts once the block's art is ready): the
 * reveal begins by then (or at the scene canvas' first recording after it) even if the on-time count has not
 * finished. The same in every block's gate.
 */
export const FALLBACK_MS = 1800;

export const PHASE = { poster: 0, revealing: 1, shown: 2 } as const;

export type Gate = {
  phase: number;
  /** The scene canvas has its first recording (set from the JS thread). */
  armed: boolean;
  onTime: number;
  last: number;
  shownAt: number;
  /** Opacity of the scene canvas' view over the poster. */
  sceneIn: number;
  /** The gate's first frame (ms), the start of the fallback deadline. */
  start: number;
  /** The deadline passed before the reveal: it begins at the canvas' first recording, with no on-time count. */
  fellBack: boolean;
};

export function newGate(): Gate {
  'worklet';
  return {
    phase: PHASE.poster, armed: false, onTime: 0, last: -1, shownAt: -1, sceneIn: 0, start: -1, fellBack: false,
  };
}

/** One frame at `now` (the frame callback's timestamp, ms). Returns whether the clocks may run. */
export function gateStep(g: Gate, now: number) {
  'worklet';
  const dt = g.last < 0 ? -1 : now - g.last;
  g.last = now;
  if (g.start < 0) g.start = now;
  if (g.phase === PHASE.poster) {
    if (g.armed) {
      g.onTime = dt >= 0 && dt <= ON_TIME_MS ? g.onTime + 1 : 0;
      if (g.onTime >= READY_FRAMES) {
        g.phase = PHASE.revealing;
        g.shownAt = now;
      }
    }
    // The deadline: no more on-time count. The reveal begins as soon as the scene canvas has its first recording (at
    // once if it has one), never over an empty screen.
    if (g.phase === PHASE.poster && now - g.start >= FALLBACK_MS) {
      g.fellBack = true;
      if (g.armed) {
        g.phase = PHASE.revealing;
        g.shownAt = now;
      }
    }
    g.sceneIn = 0;
    return g.phase !== PHASE.poster;
  }
  const k = Math.min(1, Math.max(0, (now - g.shownAt) / 1000 / REVEAL));
  if (g.phase === PHASE.revealing && k >= 1) g.phase = PHASE.shown;
  g.sceneIn = k;
  return true;
}
