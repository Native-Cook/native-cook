import {
  makeMagicRandom,
  magicRandomWord,
  type RpgMagicRandom,
} from "./magicParticles";
import type { Bottle } from "./potions";
import { bottleMeta } from "./bottleMeta";
export type RpgBubble = {
  x: number;
  y: number;
  speed: number;
  radius: number;
  phase: number;
  age: number;
};
export type RpgGlint = { x: number; y: number; t: number };
export type RpgPop = { x: number; y: number; t: number; r: number };
export type RpgLiquidState = {
  time: number;
  tilt: number;
  tiltSpeed: number;
  lastVelocity: number;
  heights: number[];
  speeds: number[];
  level: number;
  glow: number;
  aura: number;
  bubbleClock: number;
  glintClock: number;
  bubbles: RpgBubble[];
  glints: RpgGlint[];
  pops: RpgPop[];
  random: RpgMagicRandom;
};
export type RpgLiquidOptions = {
  velocity: number;
  level: number;
  glow: number;
  aura: number;
  animating: boolean;
  kind: Bottle;
};
function unit(random: RpgMagicRandom) {
  "worklet";
  return Math.min(
    0.9999999403953552,
    Math.fround(magicRandomWord(random) / 4294967296),
  );
}
export function makeLiquidState(
  seed: number,
  level = 0.6,
  glow = 0.6,
  aura = 0,
  glintClock = 0.4,
): RpgLiquidState {
  "worklet";
  return {
    time: 0,
    tilt: 0,
    tiltSpeed: 0,
    lastVelocity: 0,
    heights: Array<number>(36).fill(0),
    speeds: Array<number>(36).fill(0),
    level,
    glow,
    aura,
    bubbleClock: 0,
    glintClock,
    bubbles: [],
    glints: [],
    pops: [],
    random: makeMagicRandom(seed),
  };
}
export function sloshLiquid(
  previous: RpgLiquidState,
  force: number,
): RpgLiquidState {
  "worklet";
  const f = Math.fround,
    p = f(Math.PI),
    s = {
      ...previous,
      speeds: previous.speeds.slice(),
      random: {
        words: previous.random.words.slice(),
        index: previous.random.index,
      },
    };
  force = f(force);
  s.tiltSpeed = f(s.tiltSpeed + force);
  const phase = f(f(f(unit(s.random) * 2) - 1) * p);
  for (let i = 0; i < 36; i++) {
    const u = f(i / 35),
      a = f(f(f(u * p) * 2) + phase),
      b = f(f(f(u * p) * 3) - phase);
    s.speeds[i] = f(
      s.speeds[i] +
        f(
          f(force * 46) *
            f(f(f(Math.sin(a)) * f(0.7)) + f(f(Math.sin(b)) * f(0.3))),
        ),
    );
  }
  return s;
}
export function stepLiquid(
  previous: RpgLiquidState,
  options: RpgLiquidOptions,
  elapsed: number,
): RpgLiquidState {
  "worklet";
  const f = Math.fround,
    dt = f(Math.max(f(1 / 240), Math.min(f(1 / 24), elapsed)));
  const s: RpgLiquidState = {
    ...previous,
    time: previous.time + dt,
    heights: previous.heights.slice(),
    speeds: previous.speeds.slice(),
    bubbles: previous.bubbles.map((b) => ({ ...b })),
    glints: previous.glints.map((g) => ({ ...g })),
    pops: previous.pops.map((p) => ({ ...p })),
    random: {
      words: previous.random.words.slice(),
      index: previous.random.index,
    },
  };
  s.level = options.level + (s.level - options.level) * Math.exp(-3.2 * dt);
  s.glow = options.glow + (s.glow - options.glow) * Math.exp(-5 * dt);
  s.aura = options.aura + (s.aura - options.aura) * Math.exp(-4 * dt);
  const velocity = f(options.velocity),
    acceleration = Math.max(
      -40000,
      Math.min(40000, f(f(velocity - s.lastVelocity) / dt)),
    );
  s.lastVelocity = velocity;
  const omega = f(f(2 * f(Math.PI)) * f(1.45)),
    damping = f(0.11);
  const force = f(
    f(
      f(f(-omega * omega) * s.tilt) -
        f(f(f(2 * damping) * omega) * s.tiltSpeed),
    ) + f(acceleration * f(0.0021)),
  );
  s.tiltSpeed = f(s.tiltSpeed + f(force * dt));
  s.tilt = Math.max(
    -f(0.62),
    Math.min(f(0.62), f(s.tilt + f(s.tiltSpeed * dt))),
  );
  const edgeKick = f(f(s.tiltSpeed * 18) * dt);
  s.speeds[0] = f(s.speeds[0] - f(edgeKick * 30));
  s.speeds[35] = f(s.speeds[35] + f(edgeKick * 30));
  const steps = Math.max(1, Math.ceil(f(dt / f(1 / 240)))),
    h = f(dt / steps);
  for (let step = 0; step < steps; step++) {
    const next = s.heights.slice();
    for (let i = 0; i < 36; i++) {
      const left = s.heights[Math.max(i - 1, 0)],
        right = s.heights[Math.min(i + 1, 35)];
      const force = f(
        f(
          f(900 * f(f(left + right) - f(2 * s.heights[i]))) -
            f(26 * s.heights[i]),
        ) - f(f(3.2) * s.speeds[i]),
      );
      s.speeds[i] = f(s.speeds[i] + f(force * h));
      next[i] = Math.max(
        -60,
        Math.min(60, f(s.heights[i] + f(s.speeds[i] * h))),
      );
    }
    s.heights = next;
  }
  if (options.animating) {
    s.bubbleClock -= dt;
    if (s.bubbleClock <= 0 && s.bubbles.length < 14) {
      s.bubbleClock = 0.22 + unit(s.random) * 0.5;
      s.bubbles.push({
        x: unit(s.random) * 2 - 1,
        y: 0,
        speed: 50 + unit(s.random) * 70,
        radius: 4 + unit(s.random) * 9,
        phase: unit(s.random) * 6.28,
        age: 0,
      });
    }
    s.glintClock -= dt;
    if (s.glintClock <= 0) {
      s.glintClock = 2.2 + unit(s.random) * 3;
      s.glints.push({
        x: 0.22 + unit(s.random) * 0.3,
        y: 0.2 + unit(s.random) * 0.4,
        t: 0,
      });
    }
  }
  for (const b of s.bubbles) {
    b.y += b.speed * dt;
    b.speed += 30 * dt;
    b.age += dt;
  }
  for (const p of s.pops) p.t += dt / 0.28;
  s.pops = s.pops.filter((p) => p.t < 1);
  for (const g of s.glints) g.t += dt;
  s.glints = s.glints.filter((g) => g.t <= 0.9);
  // Native collision happens during drawLiquid, after step and before publication.
  const b = bottleMeta[options.kind],
    span = (b.right - b.left) * 640,
    cx = (b.left + b.right) * 320,
    floor = b.empty * 768,
    base = (b.empty + (b.full - b.empty) * s.level) * 768;
  const x0 = Math.max(b.left * 640 - span * 0.25, 1),
    width = Math.min(b.right * 640 + span * 0.25, 639) - x0,
    depth = Math.max(floor - base, 40);
  for (const bubble of s.bubbles) {
    const rise = Math.max(0, Math.min(1, bubble.y / depth)),
      r = bubble.radius * Math.min(1, bubble.age / 0.2) * (0.8 + 0.35 * rise);
    const bx =
        cx +
        bubble.x * span * 0.3 +
        Math.sin(s.time * 2.6 + bubble.phase) * (2 + 7 * rise),
      surface = base + (bx - cx) * Math.tan(s.tilt);
    if (floor - bubble.y < surface + r) {
      bubble.speed = -1;
      s.pops.push({ x: bx, y: surface + 2, t: 0, r: Math.max(r, 3) });
      const column = Math.round(((bx - x0) / width) * 35);
      if (column >= 0 && column < 36) s.speeds[column] -= 10 + r * 2.2;
    }
  }
  s.bubbles = s.bubbles.filter((b) => b.speed >= 0);
  return s;
}

/** Native PotionCanvasView's display link is capped at60Hz even on ProMotion. */
export function liquidFrameTick(accumulated: number, elapsed: number) {
  "worklet";
  const total = accumulated + elapsed;
  return total + 1e-7 < 1 / 60
    ? { accumulated: total, elapsed: 0 }
    : { accumulated: 0, elapsed: total };
}
