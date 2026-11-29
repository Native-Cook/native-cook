import type {
  SkCanvas, SkColor, SkFont, SkImage, SkPicture, SkRuntimeEffect, SkTypeface, SkTypefaceFontProvider,
} from '@shopify/react-native-skia';
import { BlurStyle, FilterMode, MipmapMode, PaintStyle, Skia, StrokeCap, TileMode } from '@shopify/react-native-skia';

import type { Frame } from './rfp-motion';
import { BURST, countsOf, FLY, GIFTS, GROUPS, PANES, SHEEN, swapIn, swapOut } from './rfp-motion';
import { REBUILD } from './rfp-shader';

/**
 * One frame of Rebuild Fund Progress as one picture: the scene (the runtime shader of `rfp-shader.ts`) and everything
 * over it: the scrims, the eyebrow and title, the liquid-light ring and its percent, the counter, the gifts (orb, trail,
 * burst) and the pill. Numbers are the designer's (`ref.html` and the spec in #66) in the 393 × 852 design: the scene
 * is scaled by height / 852 and centred across (`s`, `ox`); the UI keeps x and sizes, y × `sy` (answer 12).
 *
 * What the UI worklet holds is numbers, images, the effect and pictures, nothing else: every glyph is a small picture
 * recorded once on the JS thread with its font and colour (`Style`), and a line is glyph indices and kerned x positions
 * (`Line`). Colours are Float32Arrays. Canvas 2D shadows (`shadowBlur` b) are blurred copies under the shape, here a
 * mask filter; the reference draws on a 3× bitmap and a shadow's blur ignores the transform, so sigma = b / 6 pt.
 */

/** One text style: a picture per glyph, drawn at the pen position (baseline y = 0). */
export type Style = { pics: SkPicture[] };
/** A line in one style: picture indices into its style, x of each glyph from the line's origin, the line's width. */
export type Line = { gi: number[]; xs: number[]; width: number };
export type Text = {
  styles: { eyebrow: Style; title: Style; funded: Style; percent: Style; counter: Style; pill: Style };
  eyebrow: Line;
  title: Line[];
  funded: Line[];
  give: Line;
  share: Line;
  /** '0%'…'100%'. */
  percent: Line[];
  /** '$18,000'…'$100,000' by hundreds (index amount / 100 − 180), the middle, '279'…'886' (index n − 279), the tail. */
  amounts: Line[];
  middle: Line;
  neighbours: Line[];
  tail: Line;
};
/** The library plate and its mip levels 1, 2, 5; the couple and its levels 1, 2. */
export type Images = {
  plate: SkImage; plate1: SkImage; plate2: SkImage; plate5: SkImage; couple: SkImage; couple1: SkImage; couple2: SkImage;
};
export type Art = { images: Images; text: Text; slots: Record<string, number>; floats: number };
/** Screen size, the UI's vertical scale and the scene's scale and left edge (the design's x = 0). */
export type Layout = { w: number; h: number; sy: number; s: number; ox: number };

export const AMOUNT_FROM = 180;
export const NEIGHBOURS_FROM = 279;
export const RING = { x: 318, y: 152, r: 44, width: 8 };
export const PILL = { x: 32, y: 770, w: 329, h: 58, r: 29 };
const ORB_FROM = { x: 196, y: 786 };
/** Canvas 2D `shadowBlur` (3× bitmap px) to a blur sigma in pt. */
const SHADOW = 1 / 6;
/** Design px of the plate to design pt. */
const K = 568 / 1024;
const OFF_X = -87.5;
/** The pane table for the shader: rectangles, and each pane's top line and sheen phase. */
const PANE_RECTS = PANES.flatMap((p) => [p[0], p[1], p[2], p[3]]);
const PANE_B = PANES.flatMap((p, i) => [p[4], SHEEN[i]]);

/* ---------------------------------------------------------------- JS thread: laid out and recorded once at load */

/** One font provider per typeface for the paragraphs (made once). */
const PROVIDERS = new Map<SkTypeface, SkTypefaceFontProvider>();

/** Glyph ids and kerned x positions of one line, from x = 0. */
export type Run = { ids: number[]; xs: number[]; width: number };

/**
 * Glyphs of `text` from x = 0 with `tracking` after every glyph (as a Canvas 2D `letterSpacing` does), placed as the
 * reference's browser shapes them: with the font's kerning. The kerned positions come from a Skia paragraph laid out
 * once (only its numbers are kept); without one, the raw advances.
 */
export function setLine(text: string, font: SkFont, typeface: SkTypeface, tracking = 0): Run {
  const ids = font.getGlyphIDs(text);
  const widths = font.getGlyphWidths(ids);
  if (ids.length === text.length) {
    let fonts = PROVIDERS.get(typeface);
    if (!fonts) {
      fonts = Skia.TypefaceFontProvider.Make();
      fonts.registerFont(typeface, 'Line');
      PROVIDERS.set(typeface, fonts);
    }
    const builder = Skia.ParagraphBuilder.Make({}, fonts);
    builder.pushStyle({ fontFamilies: ['Line'], fontSize: font.getSize(), letterSpacing: tracking });
    builder.addText(text);
    const para = builder.build();
    para.layout(1e5);
    const xs = ids.map((_, i) => para.getRectsForRange(i, i + 1)[0]?.x ?? Number.NaN);
    if (xs.every((x) => Number.isFinite(x))) {
      return { ids: ids.slice(), xs: xs.map((x) => x - xs[0]), width: para.getMaxIntrinsicWidth() };
    }
  }
  let x = 0;
  const xs = ids.map((_, i) => {
    const at = x;
    x += widths[i] + tracking;
    return at;
  });
  return { ids: ids.slice(), xs, width: x };
}

/** A style that records each glyph it meets once, as a picture in its font and colour. */
export function styleOf(font: SkFont, color: string) {
  const pics: SkPicture[] = [];
  const index = new Map<number, number>();
  const paint = Skia.Paint();
  paint.setAntiAlias(true);
  paint.setColor(Skia.Color(color));
  const size = font.getSize();
  const bounds = Skia.XYWHRect(-size, -2 * size, 4 * size, 4 * size);
  const line = (run: Run): Line => ({
    gi: run.ids.map((id) => {
      const at = index.get(id);
      if (at !== undefined) return at;
      const rec = Skia.PictureRecorder();
      const c = rec.beginRecording(bounds);
      c.drawGlyphs([id], [{ x: 0, y: 0 }], 0, 0, font, paint);
      pics.push(rec.finishRecordingAsPicture());
      index.set(id, pics.length - 1);
      return pics.length - 1;
    }),
    xs: run.xs.slice(),
    width: run.width,
  });
  return { style: { pics } as Style, line };
}

/** The counter's amount as the reference writes it ('$64,200'). */
export function amountText(amount: number) {
  return `$${String(amount).replace(/\B(?=(\d{3})+(?!\d))/g, ',')}`;
}

/** A font as the reference's Canvas 2D sets type: unhinted advances, subpixel positions. */
function fontOf(typeface: SkTypeface, size: number): SkFont {
  const f = Skia.Font(typeface, size);
  f.setLinearMetrics(true);
  // Skia 2.6.2's native font setter expects a number despite its boolean type.
  f.setSubpixel(1 as unknown as boolean);
  return f;
}

/** Every line of copy laid out once by a paragraph and recorded as glyph pictures (only numbers and pictures reach
 * the UI thread). */
export function makeText(onest: SkTypeface, display: SkTypeface, semibold: SkTypeface): Text {
  const eyebrow = styleOf(fontOf(semibold, 12), '#FFC870');
  const title = styleOf(fontOf(onest, 56), '#FFFFFF');
  const funded = styleOf(fontOf(onest, 48), '#FFFFFF');
  const percent = styleOf(fontOf(display, 22), '#FFFFFF');
  const counterFont = fontOf(semibold, 15);
  const counter = styleOf(counterFont, '#FFE2B0');
  const pillFont = fontOf(semibold, 17);
  const pill = styleOf(pillFont, '#2A1A00');
  const amounts = [];
  for (let a = AMOUNT_FROM; a <= 1000; a++) amounts.push(counter.line(setLine(amountText(a * 100), counterFont, semibold)));
  const neighbours = [];
  for (let n = NEIGHBOURS_FROM; n <= 886; n++) neighbours.push(counter.line(setLine(String(n), counterFont, semibold)));
  const titleFont = fontOf(onest, 56);
  const fundedFont = fontOf(onest, 48);
  const percentFont = fontOf(display, 22);
  return {
    styles: {
      eyebrow: eyebrow.style, title: title.style, funded: funded.style, percent: percent.style, counter: counter.style,
      pill: pill.style,
    },
    eyebrow: eyebrow.line(setLine('LAKEVIEW · COMMUNITY FUND', fontOf(semibold, 12), semibold, 4)),
    title: ['Rebuild', 'Lakeview', 'Library'].map((t) => title.line(setLine(t, titleFont, onest, -2))),
    funded: ['Funded.', 'Thank you.'].map((t) => funded.line(setLine(t, fundedFont, onest, -2))),
    give: pill.line(setLine('Give $25 · light a window', pillFont, semibold)),
    share: pill.line(setLine('Share the good news', pillFont, semibold)),
    percent: Array.from({ length: 101 }, (_, i) => percent.line(setLine(`${i}%`, percentFont, display))),
    amounts,
    middle: counter.line(setLine(' of $100k · ', counterFont, semibold)),
    neighbours,
    tail: counter.line(setLine(' neighbours', counterFont, semibold)),
  };
}

/** Float slots of the effect's uniforms by name. */
export function uniformSlots(effect: SkRuntimeEffect) {
  const slots: Record<string, number> = {};
  for (let i = 0; i < effect.getUniformCount(); i++) slots[effect.getUniformName(i)] = effect.getUniform(i).slot;
  return { slots, floats: effect.getUniformFloatCount() };
}

/* ---------------------------------------------------------------- UI thread: one picture per frame */

function rgba(r: number, g: number, b: number, a: number): SkColor {
  'worklet';
  return Float32Array.of(r / 255, g / 255, b / 255, Math.min(1, Math.max(0, a)));
}

function blurPaint(color: SkColor, sigma: number) {
  'worklet';
  const p = Skia.Paint();
  p.setAntiAlias(true);
  p.setColor(color);
  p.setMaskFilter(Skia.MaskFilter.MakeBlur(BlurStyle.Normal, sigma, true));
  return p;
}

function fillPaint(color: SkColor) {
  'worklet';
  const p = Skia.Paint();
  p.setAntiAlias(true);
  p.setColor(color);
  return p;
}

function drawLine(canvas: SkCanvas, style: Style, line: Line, x: number, y: number) {
  'worklet';
  for (let i = 0; i < line.gi.length; i++) {
    canvas.save();
    canvas.translate(x + line.xs[i], y);
    canvas.drawPicture(style.pics[line.gi[i]]);
    canvas.restore();
  }
}

/** Draws `fn` at opacity a (a layer only while it fades). */
function faded(canvas: SkCanvas, a: number, fn: () => void) {
  'worklet';
  if (a <= 0.001) return;
  if (a >= 0.999) {
    fn();
    return;
  }
  canvas.saveLayer(fillPaint(rgba(0, 0, 0, a)));
  fn();
  canvas.restore();
}

/** The point on the screen where gift g's orb lands: the middle of its group's first pane (top clamped at 560 px). */
export function targetOf(g: number, L: Layout) {
  'worklet';
  const pr = PANES[GROUPS[g][0]];
  const x = ((pr[0] + pr[2]) / 2) * K + OFF_X;
  const y = ((Math.max(pr[1], 560) + pr[3]) / 2) * K;
  return { x: L.ox + x * L.s, y: y * L.s };
}

function ease(x: number) {
  'worklet';
  return 1 - Math.pow(1 - x, 3);
}

function drawGift(canvas: SkCanvas, g: number, a: number, L: Layout) {
  'worklet';
  const to = targetOf(g, L);
  const x0 = ORB_FROM.x;
  const y0 = ORB_FROM.y * L.sy;
  const side = g % 2 ? 1 : -1;
  const at = (k: number) => {
    const e = ease(k);
    const arc = Math.sin(k * Math.PI);
    return { x: x0 + (to.x - x0) * e + 40 * arc * side, y: y0 + (to.y - y0) * e - 70 * arc };
  };
  if (a < FLY) {
    const k = Math.min(1, a / FLY);
    // A trail of 14 dots behind the orb, smaller and fainter further back.
    for (let i = 14; i >= 1; i--) {
      const pt = at(Math.max(0, k - i * 0.025));
      canvas.drawCircle(pt.x, pt.y, Math.max(0.8, 6 - i * 0.35), fillPaint(rgba(255, 190, 90, 0.55 - i * 0.035)));
    }
    const pt = at(k);
    canvas.drawCircle(pt.x, pt.y, 8, blurPaint(rgba(255, 176, 32, 1), 34 * SHADOW));
    canvas.drawCircle(pt.x, pt.y, 8, fillPaint(rgba(255, 241, 201, 1)));
    return;
  }
  // The burst: 18 sparks thrown out and falling a little, and a widening ring.
  const b = Math.min(1, (a - FLY) / BURST);
  const r = 8 + 34 * b;
  const sigma = 16 * (1 - b) * SHADOW;
  const halo = sigma > 0.01 ? blurPaint(rgba(255, 176, 32, 1 - b), sigma) : null;
  const spark = fillPaint(rgba(255, 215, 140, 1 - b));
  for (let i = 0; i < 18; i++) {
    const an = (i / 18) * 6.283 + GIFTS[g];
    const x = to.x + Math.cos(an) * r;
    const y = to.y + Math.sin(an) * r * 0.8 + 14 * b * b;
    const rad = 2.2 * (1 - b) + 0.6;
    if (halo) canvas.drawCircle(x, y, rad, halo);
    canvas.drawCircle(x, y, rad, spark);
  }
  const ring = fillPaint(rgba(255, 220, 150, (1 - b) * 0.8));
  ring.setStyle(PaintStyle.Stroke);
  ring.setStrokeWidth(2);
  canvas.drawCircle(to.x, to.y, 6 + 30 * b, ring);
}

/** The scene shader's uniforms in their float slots. */
function sceneUniforms(F: Frame, L: Layout, slots: Record<string, number>, floats: number) {
  'worklet';
  const P = F.people;
  const u = new Array<number>(floats).fill(0);
  const put = (name: string, v: number[]) => {
    const at = slots[name];
    for (let i = 0; i < v.length; i++) u[at + i] = v[i];
  };
  put('uProg', [F.prog]); put('uNight', [F.night]); put('uT', [F.T]); put('uC', [F.C]); put('uRain', [F.rain]);
  put('uHx', [P.hx]); put('uHy', [P.hy]); put('uHs', [P.hs]); put('uHa', [P.ha]); put('uRoll', [P.roll]);
  put('uHit', [F.hit]); put('uFund', [F.fund]); put('uOrigin', [L.ox, 0]); put('uS', [L.s]);
  put('uOn', F.on); put('uPane', PANE_RECTS); put('uPaneB', PANE_B);
  return u;
}

export function drawScene(canvas: SkCanvas, F: Frame, art: Art, L: Layout) {
  'worklet';
  const im = art.images;
  const sh = (i: SkImage) => i.makeShaderOptions(TileMode.Clamp, TileMode.Clamp, FilterMode.Linear, MipmapMode.None);
  const shader = REBUILD.makeShaderWithChildren(
    sceneUniforms(F, L, art.slots, art.floats),
    [sh(im.plate), sh(im.plate1), sh(im.plate2), sh(im.plate5), sh(im.couple), sh(im.couple1), sh(im.couple2)],
  );
  const p = Skia.Paint();
  p.setShader(shader);
  canvas.drawRect(Skia.XYWHRect(0, 0, L.w, L.h), p);
}

export function drawUi(canvas: SkCanvas, F: Frame, text: Text, L: Layout) {
  'worklet';
  const { w, h, sy } = L;
  const st = text.styles;

  // Scrims: dark at the top and the bottom, clear through the building.
  const scrim = Skia.Paint();
  scrim.setShader(Skia.Shader.MakeLinearGradient(
    { x: 0, y: 0 }, { x: 0, y: h },
    [rgba(8, 16, 34, 0.85), rgba(8, 16, 34, 0), rgba(8, 16, 34, 0), rgba(8, 16, 34, 0.92)],
    [0, 0.36, 0.72, 1], TileMode.Clamp,
  ));
  canvas.drawRect(Skia.XYWHRect(0, 0, w, h), scrim);

  drawLine(canvas, st.eyebrow, text.eyebrow, 30, 92 * sy);

  // The title swaps to "Funded. / Thank you." at the funded beat (answer 10), in sequence: out, then in.
  const out = swapOut(F.swap);
  const into = swapIn(F.swap);
  faded(canvas, out, () => {
    for (let i = 0; i < text.title.length; i++) drawLine(canvas, st.title, text.title[i], 28, (150 + 52 * i) * sy);
  });
  faded(canvas, into, () => {
    for (let i = 0; i < text.funded.length; i++) drawLine(canvas, st.funded, text.funded[i], 28, (150 + 52 * i) * sy);
  });

  // The ring of liquid light: a white 18 % track, a glow, then the turning gradient (two turns per loop).
  const cx = RING.x;
  const cy = RING.y * sy;
  const track = fillPaint(rgba(255, 255, 255, 0.18));
  track.setStyle(PaintStyle.Stroke);
  track.setStrokeWidth(RING.width);
  canvas.drawCircle(cx, cy, RING.r, track);
  const sweep = 360 * F.prog;
  const arc = Skia.Path.Make().addArc(Skia.XYWHRect(cx - RING.r, cy - RING.r, 2 * RING.r, 2 * RING.r), -90, sweep);
  const halo = blurPaint(rgba(255, 176, 32, 1), (12 + 16 * F.fund + 18 * F.hit) * SHADOW);
  halo.setStyle(PaintStyle.Stroke);
  halo.setStrokeWidth(RING.width);
  halo.setStrokeCap(StrokeCap.Round);
  canvas.drawPath(arc, halo);
  const turn = -90 + ((F.T * 90) % 360);
  const fill = Skia.Paint();
  fill.setAntiAlias(true);
  fill.setStyle(PaintStyle.Stroke);
  fill.setStrokeWidth(RING.width);
  fill.setStrokeCap(StrokeCap.Round);
  fill.setShader(Skia.Shader.MakeSweepGradient(
    0, 0, [rgba(255, 176, 32, 1), rgba(255, 224, 138, 1), rgba(255, 176, 32, 1)], [0, 0.5, 1], TileMode.Clamp,
  ));
  canvas.save();
  canvas.translate(cx, cy);
  canvas.rotate(turn, 0, 0);
  const local = Skia.Path.Make().addArc(Skia.XYWHRect(-RING.r, -RING.r, 2 * RING.r, 2 * RING.r), -90 - turn, sweep);
  canvas.drawPath(local, fill);
  canvas.restore();

  const pct = text.percent[Math.max(0, Math.min(100, Math.round(F.prog * 100)))];
  drawLine(canvas, st.percent, pct, cx - pct.width / 2, cy + 8);

  // The counter: '$64,200 of $100k · 620 neighbours'.
  const { amount, neighbours } = countsOf(F.prog);
  const am = text.amounts[Math.max(0, Math.min(text.amounts.length - 1, amount / 100 - AMOUNT_FROM))];
  const nb = text.neighbours[Math.max(0, Math.min(text.neighbours.length - 1, neighbours - NEIGHBOURS_FROM))];
  let x = 30;
  const y = 746 * sy;
  drawLine(canvas, st.counter, am, x, y);
  x += am.width;
  drawLine(canvas, st.counter, text.middle, x, y);
  x += text.middle.width;
  drawLine(canvas, st.counter, nb, x, y);
  x += nb.width;
  drawLine(canvas, st.counter, text.tail, x, y);

  // The gifts in flight.
  for (let g = 0; g < F.orbs.length; g++) if (F.orbs[g] >= 0) drawGift(canvas, g, F.orbs[g], L);

  // The pill, glowing brighter on each launch; its label swaps with the title.
  const pill = Skia.RRectXY(Skia.XYWHRect(PILL.x, PILL.y * sy, PILL.w, PILL.h), PILL.r, PILL.r);
  const pulse = F.hit;
  canvas.drawRRect(pill, blurPaint(rgba(255, 176, 32, 0.4 + 0.6 * pulse), (18 + 20 * pulse) * SHADOW));
  canvas.drawRRect(pill, fillPaint(rgba(255, 194, 74, 1)));
  const ly = PILL.y * sy + 35;
  faded(canvas, out, () => drawLine(canvas, st.pill, text.give, 196.5 - text.give.width / 2, ly));
  faded(canvas, into, () => drawLine(canvas, st.pill, text.share, 196.5 - text.share.width / 2, ly));
}

/**
 * Graphite compiles a pipeline, and the text atlas fills, the first time each kind of draw meets the screen, which
 * would stall the frame of the first orb, burst, text fade or funded glow. Drawn under the opaque scene until the scene
 * is revealed (and in the poster), every one of them once: each glyph picture of every style, plainly and
 * through a faded layer; the orb, spark, ring and pill glows at their resting, hit and funded blurs; the sweep
 * gradient ring, the trail dots and the burst ring. The scene covers it all, so the picture on screen is unchanged.
 */
export function warmUp(canvas: SkCanvas, art: Art, L: Layout) {
  'worklet';
  const st = art.text.styles;
  const styles = [st.eyebrow, st.title, st.funded, st.percent, st.counter, st.pill];
  const x = 40;
  const y = 120 * L.sy;
  canvas.save();
  canvas.translate(x, y);
  for (let k = 0; k < styles.length; k++) for (let i = 0; i < styles[k].pics.length; i++) canvas.drawPicture(styles[k].pics[i]);
  canvas.saveLayer(fillPaint(rgba(0, 0, 0, 0.5)));
  for (let k = 0; k < styles.length; k++) for (let i = 0; i < styles[k].pics.length; i++) canvas.drawPicture(styles[k].pics[i]);
  canvas.restore();
  canvas.restore();
  // Glows: the orb, a spark, the ring at rest, on a hit and funded, the pill at rest and on a hit.
  canvas.drawCircle(x + 20, y + 20, 8, blurPaint(rgba(255, 176, 32, 1), 34 * SHADOW));
  canvas.drawCircle(x + 20, y + 20, 2, blurPaint(rgba(255, 176, 32, 0.5), 16 * SHADOW));
  const sigmas = [12, 12 + 18, 12 + 16, 12 + 16 + 18];
  for (let k = 0; k < sigmas.length; k++) {
    const halo = blurPaint(rgba(255, 176, 32, 1), sigmas[k] * SHADOW);
    halo.setStyle(PaintStyle.Stroke);
    halo.setStrokeWidth(RING.width);
    halo.setStrokeCap(StrokeCap.Round);
    canvas.drawPath(Skia.Path.Make().addArc(Skia.XYWHRect(x, y, 88, 88), -90, 90 + 90 * k), halo);
  }
  const pill = Skia.RRectXY(Skia.XYWHRect(x, y + 100, 120, 58), PILL.r, PILL.r);
  canvas.drawRRect(pill, blurPaint(rgba(255, 176, 32, 0.4), 18 * SHADOW));
  canvas.drawRRect(pill, blurPaint(rgba(255, 176, 32, 1), 38 * SHADOW));
  canvas.drawRRect(pill, fillPaint(rgba(255, 194, 74, 1)));
  // The ring's gradient stroke, a trail dot, a spark and the burst ring.
  const fill = Skia.Paint();
  fill.setAntiAlias(true);
  fill.setStyle(PaintStyle.Stroke);
  fill.setStrokeWidth(RING.width);
  fill.setStrokeCap(StrokeCap.Round);
  fill.setShader(Skia.Shader.MakeSweepGradient(
    0, 0, [rgba(255, 176, 32, 1), rgba(255, 224, 138, 1), rgba(255, 176, 32, 1)], [0, 0.5, 1], TileMode.Clamp,
  ));
  canvas.save();
  canvas.translate(x + 44, y + 44);
  canvas.rotate(30, 0, 0);
  canvas.drawPath(Skia.Path.Make().addArc(Skia.XYWHRect(-44, -44, 88, 88), -120, 200), fill);
  canvas.restore();
  canvas.drawCircle(x + 60, y + 60, 3, fillPaint(rgba(255, 190, 90, 0.3)));
  canvas.drawCircle(x + 70, y + 60, 2, fillPaint(rgba(255, 215, 140, 0.8)));
  const ring = fillPaint(rgba(255, 220, 150, 0.5));
  ring.setStyle(PaintStyle.Stroke);
  ring.setStrokeWidth(2);
  canvas.drawCircle(x + 60, y + 60, 20, ring);
}

/** The whole frame. */
export function drawFrame(canvas: SkCanvas, F: Frame, art: Art, L: Layout) {
  'worklet';
  drawScene(canvas, F, art, L);
  drawUi(canvas, F, art.text, L);
}
