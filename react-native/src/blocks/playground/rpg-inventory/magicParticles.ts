/** Literal particle equations from the reference StageFX MagicCanvasView.mm.
 * MT19937 is explicit so a QA harness can supply the same seed on both engines.
 */
export type RpgMagicSpark = {
  x: number;
  y: number;
  vx: number;
  vy: number;
  life: number;
  age: number;
  size: number;
  spin: number;
  kind: 0 | 1 | 2;
};
export type RpgMagicRing = {
  x: number;
  y: number;
  age: number;
  life: number;
  radius: number;
};
export type RpgMagicBurst = { x: number; y: number; power: number };
export type RpgMagicRandom = { words: number[]; index: number };
export type RpgMagicState = {
  time: number;
  intensity: number;
  color: number[];
  sparkClock: number;
  moteClock: number;
  dustClock: number;
  seeded: boolean;
  sparks: RpgMagicSpark[];
  rings: RpgMagicRing[];
  random: RpgMagicRandom;
};
export type RpgMagicOptions = {
  width: number;
  height: number;
  originX: number;
  originY: number;
  reach: number;
  intensity: number;
  dust: number;
  sparkle: number;
  color: number[];
  calm: boolean;
};
export function makeMagicRandom(seed: number): RpgMagicRandom {
  "worklet";
  const words = [seed >>> 0];
  for (let i = 1; i < 624; i++) {
    const p = words[i - 1];
    words.push((Math.imul(1812433253, p ^ (p >>> 30)) + i) >>> 0);
  }
  return { words, index: 624 };
}
export function magicRandomWord(random: RpgMagicRandom): number {
  "worklet";
  if (random.index >= 624) {
    for (let i = 0; i < 624; i++) {
      const y =
        ((random.words[i] & 0x80000000) |
          (random.words[(i + 1) % 624] & 0x7fffffff)) >>>
        0;
      random.words[i] =
        (random.words[(i + 397) % 624] ^
          (y >>> 1) ^
          (y & 1 ? 0x9908b0df : 0)) >>>
        0;
    }
    random.index = 0;
  }
  let y = random.words[random.index++];
  y ^= y >>> 11;
  y ^= (y << 7) & 0x9d2c5680;
  y ^= (y << 15) & 0xefc60000;
  y ^= y >>> 18;
  return y >>> 0;
}
function unit(random: RpgMagicRandom) {
  "worklet";
  return Math.min(
    0.9999999403953552,
    Math.fround(magicRandomWord(random) / 4294967296),
  );
}
export function makeMagicState(color: number[], seed: number): RpgMagicState {
  "worklet";
  return {
    time: 0,
    intensity: 0,
    color: color.slice(),
    sparkClock: 0,
    moteClock: 0,
    dustClock: 0,
    seeded: false,
    sparks: [],
    rings: [],
    random: makeMagicRandom(seed),
  };
}
export function stepMagic(
  previous: RpgMagicState,
  options: RpgMagicOptions,
  elapsed: number,
  bursts: RpgMagicBurst[],
): RpgMagicState {
  "worklet";
  const f = Math.fround;
  const dt = f(Math.max(f(1 / 240), Math.min(f(1 / 24), elapsed)));
  const s: RpgMagicState = {
    ...previous,
    time: f(previous.time + dt),
    color: previous.color.slice(),
    sparks: previous.sparks.map((p) => ({ ...p })),
    rings: previous.rings.map((p) => ({ ...p })),
    random: {
      words: previous.random.words.slice(),
      index: previous.random.index,
    },
  };
  const random = s.random,
    k = 1 - Math.exp(-5 * dt);
  for (let i = 0; i < 3; i++) s.color[i] += (options.color[i] - s.color[i]) * k;
  s.intensity =
    options.intensity +
    (s.intensity - options.intensity) *
      Math.exp(-(options.intensity > s.intensity ? 3.6 : 5) * dt);
  const ox = options.width * options.originX,
    oy = options.height * options.originY,
    reach = options.reach;
  if (!options.calm) {
    for (const { x, y, power: p } of bursts) {
      for (let i = 0; i < Math.trunc(46 * p); i++) {
        const a = unit(random) * 6.2832,
          v = (90 + unit(random) * 260) * (0.6 + 0.4 * p);
        s.sparks.push({
          x,
          y,
          vx: Math.cos(a) * v,
          vy: Math.sin(a) * v,
          life: 0.7 + unit(random) * 0.6,
          age: 0,
          size: 2.5 + unit(random) * 5,
          spin: unit(random) * 3,
          kind: unit(random) < 0.55 ? 1 : 0,
        });
      }
      s.rings.push(
        { x, y, age: 0, life: 0.62, radius: 70 * (0.5 + 0.5 * p) },
        { x, y, age: -0.09, life: 0.7, radius: 110 * (0.5 + 0.5 * p) },
      );
    }
  }
  if (!options.calm && s.intensity > 0.02 && options.sparkle > 0.01) {
    s.sparkClock -= dt * s.intensity * options.sparkle;
    while (s.sparkClock <= 0) {
      s.sparkClock += 0.07;
      const a = unit(random) * 6.2832,
        d = (0.7 + 0.3 * Math.sqrt(unit(random))) * reach * 0.85;
      s.sparks.push({
        x: ox + Math.cos(a) * d,
        y: oy + Math.sin(a) * d * 0.7,
        vx: 0,
        vy: -6,
        life: 0.6 + unit(random) * 0.9,
        age: 0,
        size: 2 + unit(random) * 4.5,
        spin: unit(random) * 3,
        kind: 1,
      });
    }
    s.moteClock -= dt * s.intensity * options.sparkle;
    while (s.moteClock <= 0) {
      s.moteClock += 0.12;
      s.sparks.push({
        x: ox + (unit(random) * 2 - 1) * reach,
        y: oy + reach * (0.2 + unit(random) * 0.6),
        vx: (unit(random) * 2 - 1) * 6,
        vy: -(18 + unit(random) * 26),
        life: 1.8 + unit(random) * 1.4,
        age: 0,
        size: 1 + unit(random) * 1.6,
        spin: 0,
        kind: 0,
      });
    }
  }
  if (
    !options.calm &&
    options.dust > 0.01 &&
    options.width > 1 &&
    options.height > 1
  ) {
    if (!s.seeded) {
      s.seeded = true;
      const n = Math.trunc(
        ((options.width * options.height) / 9000) * options.dust,
      );
      for (let i = 0; i < n; i++)
        s.sparks.push({
          x: unit(random) * options.width,
          y: unit(random) * options.height,
          vx: (unit(random) * 2 - 1) * 5,
          vy: -(3 + unit(random) * 9),
          life: 4 + unit(random) * 5,
          age: unit(random) * 3,
          size: 0.4 + unit(random) * 0.85,
          spin: unit(random) * 6.28,
          kind: 2,
        });
    }
    s.dustClock -=
      (dt * options.dust * options.width * options.height) / 400000;
    while (s.dustClock <= 0) {
      s.dustClock += 0.1;
      s.sparks.push({
        x: unit(random) * options.width,
        y: unit(random) * options.height,
        vx: (unit(random) * 2 - 1) * 5,
        vy: -(3 + unit(random) * 9),
        life: 4 + unit(random) * 5,
        age: 0,
        size: 0.4 + unit(random) * 0.85,
        spin: unit(random) * 6.28,
        kind: 2,
      });
    }
  }
  for (const p of s.sparks) {
    // C++ stores every field and intermediate product as float32. Rounding only
    // at the shader boundary accumulates several thousandths of a point by frame120.
    p.age = f(f(p.age) + dt);
    p.x = f(f(p.x) + f(f(p.vx) * dt));
    p.y = f(f(p.y) + f(f(p.vy) * dt));
    p.vx = f(p.vx);
    p.vy = f(p.vy);
    p.life = f(p.life);
    p.size = f(p.size);
    p.spin = f(p.spin);
    if (p.kind === 1 && (Math.abs(p.vx) > 20 || Math.abs(p.vy) > 20)) {
      const drag = f(Math.exp(f(-f(3.2) * dt)));
      p.vx = f(p.vx * drag);
      p.vy = f(f(p.vy * drag) + f(40 * dt));
    }
  }
  s.sparks = s.sparks.filter((p) => p.age < p.life);
  for (const ring of s.rings) {
    ring.age = f(f(ring.age) + dt);
    ring.life = f(ring.life);
    ring.radius = f(ring.radius);
  }
  s.rings = s.rings.filter((r) => r.age < r.life);
  return s;
}
