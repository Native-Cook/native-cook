/**
 * The cold start, stepped on the UI thread once per frame (Category Drum Menu's gate, unchanged; as Aura Bands).
 *
 * At mount the screen shows a prerendered still of the first frame (plain React Native images, no shader, no Skia
 * pipeline). Once it is on screen, the first frame is drawn once off screen (the GPU pipelines compile there), then the
 * scene and copy canvases mount under the still, on screen but covered by it, drawing the first frame. After the scene
 * canvas reports its first recording installed, the third frame callback that comes on time starts the reveal: the
 * still fades out over the identical canvases in 0.2 s. The crossfade
 * advances by each frame's interval capped at one 60 Hz frame, so a stall during it holds the mix for a frame instead
 * of cutting to the end. The loop clock stays at t = 0 through the crossfade and is released when the scene is fully
 * shown, so nothing moves while the two are mixed. If the reveal has not begun FALLBACK_MS after the gate's first frame
 * (the warm-up has not finished, or frames never come on time: a software GPU, a slow device), it begins anyway once
 * the scene canvas has its first recording, with the same crossfade and the same held clock; the screen never stays on
 * the still. Numbers in, numbers out: no Skia object.
 */

/** Frame callbacks after the scene canvas reported its first recording, each on time, before the reveal. */
export const READY_FRAMES = 3;
/** A frame interval longer than this (ms) restarts the count: the main thread was busy (a pipeline compile). */
const ON_TIME_MS = 50;
/** The still → scene crossfade, s (at 60 Hz or faster; longer when frames come late). */
export const REVEAL = 0.2;
/** The crossfade's largest step per frame, ms: one 60 Hz frame, whatever the interval was. */
const REVEAL_STEP_MS = 1000 / 60;
/**
 * The fallback deadline, ms after the gate's first frame (the frame callback starts once the block's art is ready): the
 * reveal begins by then (or at the scene canvas' first recording after it) even if the warm-up or the on-time count
 * has not finished. The same in every block's gate.
 */
export const FALLBACK_MS = 1800;

export const PHASE = { still: 0, revealing: 1, shown: 2 } as const;

export type Gate = {
  phase: number;
  /** The scene canvas has its first recording (set from the JS thread). */
  armed: boolean;
  onTime: number;
  last: number;
  /** The reveal's mix: 0 the still, 1 the scene (the still's opacity is 1 − sceneIn). */
  sceneIn: number;
  /** The gate's first frame (ms), the start of the fallback deadline. */
  start: number;
  /** The deadline passed before the reveal: it begins at the canvas' first recording, with no on-time count. */
  fellBack: boolean;
};

export function newGate(): Gate {
  'worklet';
  return { phase: PHASE.still, armed: false, onTime: 0, last: -1, sceneIn: 0, start: -1, fellBack: false };
}

/** One frame at `now` (the frame callback's timestamp, ms). Returns whether the loop clock may run. */
export function gateStep(g: Gate, now: number) {
  'worklet';
  const dt = g.last < 0 ? -1 : now - g.last;
  g.last = now;
  if (g.start < 0) g.start = now;
  if (g.phase === PHASE.still) {
    if (g.armed) {
      g.onTime = dt >= 0 && dt <= ON_TIME_MS ? g.onTime + 1 : 0;
      if (g.onTime >= READY_FRAMES) g.phase = PHASE.revealing;
    }
    // The deadline: no more on-time count. The reveal begins as soon as the scene canvas has its first recording (at
    // once if it has one; the component mounts it if it is not mounted yet), never over an empty screen.
    if (g.phase === PHASE.still && now - g.start >= FALLBACK_MS) {
      g.fellBack = true;
      if (g.armed) g.phase = PHASE.revealing;
    }
    g.sceneIn = 0;
    return false;
  }
  if (g.phase === PHASE.revealing) {
    const k = g.sceneIn + Math.min(Math.max(dt, 0), REVEAL_STEP_MS) / 1000 / REVEAL;
    // 12 steps of 1/60 s sum to 1 only up to rounding.
    g.sceneIn = k >= 1 - 1e-6 ? 1 : k;
    if (g.sceneIn === 1) g.phase = PHASE.shown;
  }
  return g.phase === PHASE.shown;
}
