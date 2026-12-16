// Timeline and curves of the Fab Compose Dialog loop. Every helper is a worklet, declared before its callers.

/** Seconds in one autoPlay loop. */
export const LOOP = 9;

export const T = {
  /** The ghost finger lands on the + button. */
  tapOpen: 1.3,
  /** First letter of the sample. */
  typeStart: 2.1,
  /** Seconds per letter. */
  char: 0.11,
  /** The ghost finger lands on Add. */
  tapAdd: 4.7,
  /** The new row starts to slide in. */
  insert: 4.9,
  insertFor: 0.5,
  /** The list fades out, is put back to five rows at `swap`, and is back by `fadeIn`. */
  fadeOut: 7.9,
  swap: 8.2,
  fadeIn: 8.5,
} as const;

export const SAMPLE = 'Call the dentist';
export const RESUME_AFTER = 2;

export function clamp01(x: number) {
  'worklet';
  return x < 0 ? 0 : x > 1 ? 1 : x;
}

/** 0 at `a`, 1 at `b`. */
export function seg(t: number, a: number, b: number) {
  'worklet';
  return clamp01((t - a) / (b - a));
}

export function easeOut(p: number) {
  'worklet';
  const q = 1 - clamp01(p);
  return 1 - q * q * q;
}

export function easeInOut(p: number) {
  'worklet';
  const x = clamp01(p);
  return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
}

/** Step response of the morph's spring (stiffness 120, damping 18, mass 1), `tau` seconds after it was released. */
export function spring(tau: number) {
  'worklet';
  if (tau <= 0) return 0;
  const decay = 9; // damping / 2
  const omega = 6.245; // sqrt(120 - 81)
  return 1 - Math.exp(-decay * tau) * (Math.cos(omega * tau) + (decay / omega) * Math.sin(omega * tau));
}

/** How open the dialog is at loop time `t`. */
export function morphAt(t: number) {
  'worklet';
  if (t < T.tapOpen) return 0;
  if (t < T.tapAdd) return spring(t - T.tapOpen);
  return 1 - spring(t - T.tapAdd);
}

/** How far the new row is in at loop time `t`. */
export function insertAt(t: number) {
  'worklet';
  if (t >= T.swap) return 0;
  return easeInOut(seg(t, T.insert, T.insert + T.insertFor));
}

/** Opacity of the list at loop time `t`. */
export function listAlphaAt(t: number) {
  'worklet';
  if (t < T.swap) return 1 - easeInOut(seg(t, T.fadeOut, T.swap));
  return easeInOut(seg(t, T.swap, T.fadeIn));
}

/** Letters typed at loop time `t`. */
export function typedAt(t: number) {
  'worklet';
  if (t < T.typeStart || t > T.tapAdd + 0.8) return 0;
  return Math.min(SAMPLE.length, Math.floor((t - T.typeStart) / T.char) + 1);
}

/** 0…1…0 around a ghost tap that lands at `at`. */
export function pressAt(t: number, at: number) {
  'worklet';
  return t < at ? seg(t, at - 0.1, at) : 1 - seg(t, at, at + 0.16);
}

/** Opacity of the ghost finger around a tap that lands at `at`. */
export function ghostAlphaAt(t: number, at: number) {
  'worklet';
  return t < at ? easeOut(seg(t, at - 0.5, at - 0.2)) : 1 - seg(t, at + 0.1, at + 0.4);
}

/** How far the ghost finger still has to travel to a tap that lands at `at` (1 → 0). */
export function ghostTravelAt(t: number, at: number) {
  'worklet';
  return 1 - easeOut(seg(t, at - 0.5, at - 0.1));
}
