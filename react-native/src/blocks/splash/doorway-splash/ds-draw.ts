import type { SkCanvas, SkFont, SkImage, SkPoint, SkRuntimeEffect, SkShader } from '@shopify/react-native-skia';
import { BlurStyle, FilterMode, MipmapMode, Skia, TileMode } from '@shopify/react-native-skia';

import type { Frame } from './ds-motion';

/**
 * One frame of Doorway Splash: the scene (two shader passes, `ds-shader.ts`) and the type over it. Numbers are the
 * designer's (`ref.html` and the spec of #65) in the 393 × 852 design: the scene is scaled by height / 852 and centred
 * across; the type is centred across (`ox`) with its y × `sy`, sizes kept.
 */

/** Screen size in pt, centring offset, height scale, and one device pixel in pt. */
export type Layout = { w: number; h: number; ox: number; sy: number; px: number };
/** The glyphs of one line laid out once by a paragraph (kerning, tracking), from the line's origin (baseline y = 0).
 * Only numbers: the fonts a worklet draws with are made from the typefaces (`Fonts`). */
export type Line = { ids: number[]; pos: SkPoint[]; width: number };
export type Fonts = { title: SkFont; line: SkFont; pill: SkFont; ring: SkFont };
export type Art = {
  plate: SkImage;
  leaf: SkImage;
  girl: SkImage;
  girl2: SkImage;
  girl3: SkImage;
  fonts: Fonts;
  /** `Elsewhere`: one glyph per letter (kerned, −4 pt tracking), x from its first glyph. */
  title: Line;
  line: Line;
  pill: Line;
  /** The type ring: its glyphs and their RSXforms about its centre (scos, ssin, tx, ty per glyph). */
  ring: { ids: number[]; xf: number[] };
  /** Float slot of every uniform of the scene effect. */
  slots: Record<string, number>;
  floats: number;
};

export const DESIGN = { w: 393, h: 852 };
export const RING = { x: -4, y: 176, r: 112, text: 'TAKE THE NEXT DOOR · ELSEWHERE · TAKE THE NEXT DOOR · ELSEWHERE · ' };
export const TITLE = { x: 28, y: 702, size: 78, tracking: -4, text: 'Elsewhere' };
export const LINE = { x: 30, y: 740, size: 15, text: 'Weekend trips that start at your door.' };
export const PILL = { x: 32, y: 772, w: 329, h: 58, r: 29, baseline: 807, size: 17, text: 'Open the door' };

/** The ring's glyphs placed by their share of the circle, each centred on its angle (ref.html). */
export function ringXforms(widths: number[]) {
  const total = widths.reduce((a, b) => a + b, 0);
  let a = 0;
  return widths.map((w) => {
    const ang = a + (Math.PI * w) / total;
    a += (2 * Math.PI * w) / total;
    const c = Math.cos(ang);
    const s = Math.sin(ang);
    return { scos: c, ssin: s, tx: (-w / 2) * c + RING.r * s, ty: (-w / 2) * s - RING.r * c };
  });
}

/** Float slots of an effect's uniforms by name. */
export function uniformSlots(effect: SkRuntimeEffect) {
  const slots: Record<string, number> = {};
  for (let i = 0; i < effect.getUniformCount(); i++) slots[effect.getUniformName(i)] = effect.getUniform(i).slot;
  return { slots, floats: effect.getUniformFloatCount() };
}

/** Values shared by both passes. */
export function commonUniforms(F: Frame, L: Layout): Record<string, number[]> {
  'worklet';
  return {
    uMap: [L.w / 2, L.sy], uPd: [1 / L.px], uXf: [F.xf], uO: [F.o], uBreath: [F.breath], uT: [F.dustT], uGx: [F.gx], uGy: [F.gy],
    uGs: [F.gs], uStir: [F.stir], uLens: [F.lens], uDust: [F.dust],
  };
}

export function sceneUniforms(F: Frame, L: Layout, slots: Record<string, number>, floats: number) {
  'worklet';
  const all: Record<string, number[]> = { ...commonUniforms(F, L), uTh: [F.th], uGa: [F.ga], uRoll: [F.roll], uSwing: [F.swing] };
  const u = new Array<number>(floats).fill(0);
  for (const name in all) {
    const at = slots[name];
    const v = all[name];
    for (let i = 0; i < v.length; i++) u[at + i] = v[i];
  }
  return u;
}

export function lensUniforms(F: Frame, L: Layout): Record<string, number[]> {
  'worklet';
  return { ...commonUniforms(F, L), uFlareP: [F.flareP], uFlareS: [F.lens > 0 ? F.flareS : 0], uFlareX: [F.flareX] };
}

export function sceneChildren(art: Art): SkShader[] {
  'worklet';
  const sh = (im: SkImage) => im.makeShaderOptions(TileMode.Clamp, TileMode.Clamp, FilterMode.Linear, MipmapMode.None);
  return [sh(art.plate), sh(art.leaf), sh(art.girl), sh(art.girl2), sh(art.girl3)];
}

function rgba(r: number, g: number, b: number, a: number) {
  'worklet';
  return Float32Array.of(r / 255, g / 255, b / 255, Math.min(1, Math.max(0, a)));
}

function drawLine(canvas: SkCanvas, line: Line, font: SkFont, x: number, y: number, color: Float32Array) {
  'worklet';
  const p = Skia.Paint();
  p.setAntiAlias(true);
  p.setColor(color);
  canvas.drawGlyphs(line.ids, line.pos, x, y, font, p);
}

/** The type over the scene. ref.html's canvas shadows are Gaussian glows of σ = shadowBlur / 2 in device pixels (a
 * canvas shadow ignores the 3× transform), so σ = shadowBlur / 6 pt here; their alpha is times the fill's. */
export function drawUI(canvas: SkCanvas, F: Frame, art: Art, L: Layout) {
  'worklet';
  const { ox, sy, w, h } = L;
  const o = F.open;

  // Bottom scrim.
  const scrim = Skia.Paint();
  scrim.setShader(Skia.Shader.MakeLinearGradient(
    { x: 0, y: 560 * sy }, { x: 0, y: 852 * sy },
    [rgba(18, 8, 6, 0), rgba(18, 8, 6, 0.92), rgba(18, 8, 6, 0.96)], [0, 0.45, 1], TileMode.Clamp,
  ));
  canvas.drawRect(Skia.XYWHRect(0, 560 * sy, w, h - 560 * sy), scrim);

  // The ring of type, turning, lit by the door.
  const ta = 0.25 + 0.75 * o;
  const xf = [];
  for (let i = 0; i < art.ring.ids.length; i++) {
    xf.push(Skia.RSXform(art.ring.xf[4 * i], art.ring.xf[4 * i + 1], art.ring.xf[4 * i + 2], art.ring.xf[4 * i + 3]));
  }
  const ring = Skia.TextBlob.MakeFromRSXformGlyphs(art.ring.ids, xf, art.fonts.ring);
  canvas.save();
  canvas.translate(ox + RING.x, RING.y * sy);
  canvas.rotate((F.ring * 180) / Math.PI, 0, 0);
  if (o > 0) {
    const glow = Skia.Paint();
    glow.setAntiAlias(true);
    glow.setColor(rgba(255, 140, 40, 0.8 * o * ta));
    glow.setMaskFilter(Skia.MaskFilter.MakeBlur(BlurStyle.Normal, 14 / 6, true));
    canvas.drawTextBlob(ring, 0, 0, glow);
  }
  const rp = Skia.Paint();
  rp.setAntiAlias(true);
  rp.setColor(rgba(255, 215, 168, ta));
  canvas.drawTextBlob(ring, 0, 0, rp);
  canvas.restore();

  // The title lit letter by letter as the light sweeps across it.
  const tp = Skia.Paint();
  tp.setAntiAlias(true);
  const gp = Skia.Paint();
  gp.setAntiAlias(true);
  const n = art.title.ids.length;
  const tx = ox + TITLE.x;
  const ty = TITLE.y * sy;
  for (let i = 0; i < n; i++) {
    const k = Math.min(1, Math.max(0, (F.sw * 1.3 - i / n) * 4)) * F.titleMul;
    const a = 0.15 + 0.85 * k;
    const ids = [art.title.ids[i]];
    const pos = [art.title.pos[i]];
    if (k > 0) {
      gp.setColor(rgba(255, 150, 60, 0.9 * k * a));
      gp.setMaskFilter(Skia.MaskFilter.MakeBlur(BlurStyle.Normal, (22 / 6) * k, true));
      canvas.drawGlyphs(ids, pos, tx, ty, art.fonts.title, gp);
    }
    tp.setColor(rgba(255, 242, 228, a));
    canvas.drawGlyphs(ids, pos, tx, ty, art.fonts.title, tp);
  }

  // The line.
  drawLine(canvas, art.line, art.fonts.line, ox + LINE.x, LINE.y * sy, rgba(255, 207, 166, 0.35 + 0.65 * o));

  // The pill, glowing with the door.
  const py = PILL.y * sy;
  const rr = Skia.RRectXY(Skia.XYWHRect(ox + PILL.x, py, PILL.w, PILL.h), PILL.r, PILL.r);
  if (o > 0) {
    const glow = Skia.Paint();
    glow.setAntiAlias(true);
    glow.setColor(rgba(255, 122, 26, 0.7 * o));
    glow.setMaskFilter(Skia.MaskFilter.MakeBlur(BlurStyle.Normal, (26 / 6) * o, true));
    canvas.drawRRect(rr, glow);
  }
  const pp = Skia.Paint();
  pp.setAntiAlias(true);
  pp.setColor(Skia.Color('#FF7A1A'));
  canvas.drawRRect(rr, pp);
  drawLine(canvas, art.pill, art.fonts.pill, ox + DESIGN.w / 2 - art.pill.width / 2, py + PILL.baseline - PILL.y, rgba(26, 8, 0, 1));
}

/** The scene: the room pass under the lens filter, both in device pixels (an identity matrix), so the filter's layer
 * is not made at 1 pt per pixel and scaled up. */
export function drawScene(canvas: SkCanvas, F: Frame, art: Art, L: Layout, scene: SkRuntimeEffect, lens: SkRuntimeEffect) {
  'worklet';
  const pd = 1 / L.px;
  const shader = scene.makeShaderWithChildren(sceneUniforms(F, L, art.slots, art.floats), sceneChildren(art));
  const b = Skia.RuntimeShaderBuilder(lens);
  const lu = lensUniforms(F, L);
  for (const name in lu) b.setUniform(name, lu[name]);
  const lp = Skia.Paint();
  lp.setImageFilter(Skia.ImageFilter.MakeRuntimeShaderWithChildren(b, 0, ['image'], [null]));
  const bounds = Skia.XYWHRect(0, 0, Math.ceil(L.w * pd), Math.ceil(L.h * pd));
  canvas.save();
  canvas.scale(L.px, L.px);
  canvas.saveLayer(lp, bounds);
  const sp = Skia.Paint();
  sp.setShader(shader);
  canvas.drawRect(bounds, sp);
  canvas.restore();
  canvas.restore();
}

/** Every glow width the loop reaches (σ in pt, ×1.3 steps): the title's 22/6·k, the pill's 26/6·o. */
export const WARM_SIGMAS: number[] = [];
for (let v = 0.02; v < 4.6; v *= 1.3) WARM_SIGMAS.push(v);

/**
 * Drawn once, on the first frame after load and before that frame (which covers the whole screen with the opaque
 * scene, so none of it shows): the type lit and glowing, a glyph and the pill blurred at every glow width, and the
 * Reduce Motion crossfade layer. The GPU then compiles their pipelines at load, not as the door first opens or the
 * title first fades (first-loop hitches of 130–530 ms on the simulator).
 */
export function drawWarmup(canvas: SkCanvas, F: Frame, art: Art, L: Layout) {
  'worklet';
  const lit = { ...F, open: 1, sw: 1, titleMul: 1 };
  drawUI(canvas, lit, art, L);
  const rr = Skia.RRectXY(Skia.XYWHRect(L.ox + PILL.x, PILL.y * L.sy, PILL.w, PILL.h), PILL.r, PILL.r);
  const ids = [art.title.ids[0]];
  const pos = [art.title.pos[0]];
  for (const sigma of WARM_SIGMAS) {
    const g = Skia.Paint();
    g.setAntiAlias(true);
    g.setColor(rgba(255, 150, 60, 0.5));
    g.setMaskFilter(Skia.MaskFilter.MakeBlur(BlurStyle.Normal, sigma, true));
    canvas.drawGlyphs(ids, pos, L.ox + TITLE.x, TITLE.y * L.sy, art.fonts.title, g);
    canvas.drawRRect(rr, g);
  }
  const fade = Skia.Paint();
  fade.setAlphaf(0.5);
  canvas.saveLayer(fade, Skia.XYWHRect(0, 0, L.w, L.h));
  drawUI(canvas, lit, art, L);
  canvas.restore();
}

export function drawFrame(canvas: SkCanvas, F: Frame, art: Art, L: Layout, scene: SkRuntimeEffect, lens: SkRuntimeEffect) {
  'worklet';
  if (F.warm) drawWarmup(canvas, F, art, L);
  drawScene(canvas, F, art, L, scene, lens);
  drawUI(canvas, F, art, L);
  if (F.to && F.k > 0) {
    const fade = Skia.Paint();
    fade.setAlphaf(F.k);
    canvas.saveLayer(fade, Skia.XYWHRect(0, 0, L.w, L.h));
    drawScene(canvas, F.to, art, L, scene, lens);
    drawUI(canvas, F.to, art, L);
    canvas.restore();
  }
}
