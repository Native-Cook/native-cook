import {
  makeMagicRandom,
  magicRandomWord,
  type RpgMagicRandom,
} from "./magicParticles";
export type RpgMeterSpark = {
  x: number;
  y: number;
  vx: number;
  vy: number;
  age: number;
  life: number;
  size: number;
};
export type RpgMeterState = {
  time: number;
  value: number;
  speed: number;
  flash: number;
  glint: number;
  glintClock: number;
  sparkClock: number;
  sparks: RpgMeterSpark[];
  random: RpgMagicRandom;
};
export function makeMeterState(value: number, seed: number): RpgMeterState {
  "worklet";
  return {
    time: 0,
    value,
    speed: 0,
    flash: 0,
    glint: -1,
    glintClock: 1.2,
    sparkClock: 0,
    sparks: [],
    random: makeMagicRandom(seed),
  };
}
function unit1000(random: RpgMagicRandom) {
  "worklet";
  let word = magicRandomWord(random);
  while (word < 296) word = magicRandomWord(random);
  return (word % 1000) / 1000;
}
export function stepMeter(
  previous: RpgMeterState,
  target: number,
  width: number,
  height: number,
  calm: boolean,
  elapsed: number,
): RpgMeterState {
  "worklet";
  const f = Math.fround,
    dt = f(Math.max(f(1 / 240), Math.min(f(1 / 24), elapsed))),
    s = {
      ...previous,
      time: previous.time + dt,
      sparks: previous.sparks.map((p) => ({ ...p })),
      random: {
        words: previous.random.words.slice(),
        index: previous.random.index,
      },
    };
  s.speed = f(
    s.speed + f(f(f(70 * f(target - s.value)) - f(f(15.5) * s.speed)) * dt),
  );
  s.value = f(s.value + f(s.speed * dt));
  s.flash *= Math.exp(-2.2 * dt);
  if (s.glint >= 0) {
    s.glint += dt / 1.25;
    if (s.glint > 1) s.glint = -1;
  } else if (!calm) {
    s.glintClock -= dt;
    if (s.glintClock <= 0) {
      s.glintClock = 3.4;
      s.glint = 0;
    }
  }
  const w = width - 44,
    h = height - 44;
  if (!calm && s.speed > 0.04 && w > 0) {
    s.sparkClock -= dt * Math.min(s.speed * 8, 3);
    while (s.sparkClock <= 0) {
      s.sparkClock += 0.035;
      const ins = 3,
        fw = Math.max(h - 2 * ins, (w - 2 * ins) * s.value),
        r1 = unit1000(s.random),
        r2 = unit1000(s.random);
      s.sparks.push({
        x: 22 + ins + fw + 1,
        y: 22 + ins + r1 * (h - 2 * ins),
        vx: 70 + r2 * 130,
        vy: (r1 - 0.5) * 170,
        age: 0,
        life: 0.28 + r2 * 0.3,
        size: 0.8 + r1 * 1.2,
      });
    }
  }
  for (const p of s.sparks) {
    p.age += dt;
    p.x += p.vx * dt;
    p.y += p.vy * dt;
    p.vx *= Math.exp(-3 * dt);
    p.vy = p.vy * Math.exp(-3 * dt) + 70 * dt;
  }
  s.sparks = s.sparks.filter((p) => p.age < p.life);
  return s;
}
