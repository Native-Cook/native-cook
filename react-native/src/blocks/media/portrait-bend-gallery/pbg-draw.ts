import type { SkFont, SkPath, SkTypeface } from '@shopify/react-native-skia';
import { PathOp, Skia, StrokeJoin } from '@shopify/react-native-skia';

import type { Frame } from './pbg-motion';
import { CAPTIONS, captionOf } from './pbg-motion';

/**
 * Everything over the shader: the bottom scrim, the eyebrow, the caption of the portrait at the centre (it fades out
 * and back in as the arc turns), the title, its line and the Open gallery pill. Numbers are the designer's (`ref.html`
 * and the spec of #73) in the 393 × 852 design: x kept, y × `s` (height / 852), sizes kept. The full-screen view fades
 * all of it out. The glyphs are laid out once here on the JS thread; every text is drawn as its outline grown to ref's
 * weight (`INK_GROW`, made once at load; plain `<Glyphs>` where a platform gives no outlines). Per frame only numbers
 * move (`uiAlphas`), so no UI-thread worklet holds a font, path or other Skia object.
 */

export type Line = { ids: number[]; xs: number[]; width: number };
export type Fonts = { serif: SkTypeface; italic: SkTypeface; semibold: SkTypeface; medium: SkTypeface };
/** Screen size, the scene's scale (height / 852, also the UI's vertical scale) and left edge (design x = 0). */
export type Layout = { w: number; h: number; s: number; ox: number };
/** The texts as grown outlines (JS side only), each from x = 0 on its baseline. */
export type UiPaths = { eyebrow: SkPath; numbers: SkPath[]; names: SkPath[]; title: SkPath[]; line: SkPath; open: SkPath };
export type Ui = {
  eyebrow: Line;
  numbers: Line[];
  names: Line[];
  title: Line[];
  line: Line;
  open: Line;
  fonts: { eyebrow: SkFont; number: SkFont; name: SkFont; title: SkFont; line: SkFont; pill: SkFont };
  paths: UiPaths | null;
};
export type Grow = { eyebrow: number; number: number; name: number; title: number; line: number; pill: number };

export const PILL = { x: 210, y: 782, w: 153, h: 52, r: 26, baseline: 32 };
/** Text origins (x, baseline y) in the design; y × `s` on screen. */
export const AT = {
  scrim: 540,
  eyebrow: { x: 30, y: 92 },
  number: { x: 30, y: 612 },
  name: { x: 98, y: 613 },
  title: [{ x: 28, y: 676 }, { x: 28, y: 736 }],
  line: { x: 30, y: 766 },
};
/** Colours as Skia colour arrays (sRGB 0..1). */
export const INK = {
  eyebrow: Float32Array.of(232 / 255, 162 / 255, 122 / 255, 1),
  caption: Float32Array.of(1, 230 / 255, 210 / 255, 0.85),
  title: Float32Array.of(252 / 255, 237 / 255, 226 / 255, 1),
  line: Float32Array.of(224 / 255, 165 / 255, 133 / 255, 1),
  pill: Float32Array.of(252 / 255, 237 / 255, 226 / 255, 1),
  pillPressed: Float32Array.of((252 / 255) * 0.88, (237 / 255) * 0.88, (226 / 255) * 0.88, 1),
  pillText: Float32Array.of(36 / 255, 17 / 255, 11 / 255, 1),
  scrim: [
    Float32Array.of(22 / 255, 10 / 255, 7 / 255, 0),
    Float32Array.of(22 / 255, 10 / 255, 7 / 255, 0.86),
    Float32Array.of(18 / 255, 8 / 255, 6 / 255, 0.96),
  ],
  scrimAt: [0, 0.45, 1],
};

/** A font as Canvas 2D sets it: unhinted, subpixel advances. */
export function fontOf(typeface: SkTypeface, size: number) {
  const font = Skia.Font(typeface, size);
  font.setLinearMetrics(true);
  // Skia 2.6.2's native font setter expects a number despite its boolean type.
  font.setSubpixel(1 as unknown as boolean);
  return font;
}

function unkerned(ids: number[], widths: number[], gap: number): Line {
  let x = 0;
  const xs = ids.map((_, i) => {
    const at = x;
    x += widths[i] + gap;
    return at;
  });
  return { ids, xs, width: x };
}

/**
 * Glyphs of `text` from x = 0 with `tracking` after every glyph, as a Canvas 2D `letterSpacing` sets them: with the
 * font's kerning (glyph x from a Skia paragraph laid out once), and `width` as Canvas 2D measures it (the trailing
 * tracking included).
 */
export function setLine(text: string, font: SkFont, typeface: SkTypeface, tracking = 0): Line {
  const ids = font.getGlyphIDs(text);
  const widths = font.getGlyphWidths(ids);
  const n = ids.length;
  if (n === text.length && n > 0) {
    const provider = Skia.TypefaceFontProvider.Make();
    provider.registerFont(typeface, 'Line');
    const builder = Skia.ParagraphBuilder.Make({}, provider);
    builder.pushStyle({ fontFamilies: ['Line'], fontSize: font.getSize(), letterSpacing: tracking });
    builder.addText(text);
    const para = builder.build();
    para.layout(1e6);
    const xs = ids.map((_, i) => para.getRectsForRange(i, i + 1)[0]?.x ?? Number.NaN);
    if (xs.every((x) => Number.isFinite(x))) {
      const rel = xs.map((x) => x - xs[0]);
      return { ids, xs: rel, width: rel[n - 1] + widths[n - 1] + tracking };
    }
  }
  return unkerned(ids, widths, tracking);
}

/**
 * How much each text's outline is grown (pt: the width of a round-joined stroke united with the fill) so its weight
 * matches the reference. The designer's ref.html is drawn by Chrome on macOS, whose text is heavier than Skia's plain
 * outline coverage, and heavier still for light text: Chrome's glyph masks are boosted by the text colour's luminance
 * (the caption's near-white draws 9–10 % more coverage than the same call in black, the eyebrow and line 4 %, the dark
 * pill label and the large title none). Matched against ref's own frames with the copy isolated (ref minus ref without
 * fillText, ours minus ours without the copy, 3x, t 0/2/4/6): every text 0.99–1.01 of ref's ink.
 */
export const INK_GROW: Grow = { eyebrow: 0.219, number: 0.25, name: 0.341, title: 0.27, line: 0.272, pill: 0.222 };

/**
 * One line of text as a filled outline from x = 0 on its baseline: each glyph's path at its x in the line (kerning and
 * tracking kept), united with a round-joined stroke of width `grow` (none at 0). Load time only; null when a glyph has
 * no path.
 */
function inkPath(text: string, line: Line, f: SkFont, grow: number): SkPath | null {
  if (line.ids.length !== text.length) return null;
  const fill = Skia.Path.Make();
  for (let i = 0; i < text.length; i++) {
    if (text[i] === ' ') continue;
    const glyph = Skia.Path.MakeFromText(text[i], line.xs[i], 0, f);
    if (!glyph) return null;
    fill.addPath(glyph);
  }
  if (grow <= 0) return fill;
  const stroke = fill.copy().stroke({ width: grow, join: StrokeJoin.Round });
  return stroke ? Skia.Path.MakeFromOp(fill, stroke, PathOp.Union) : null;
}

type Texts = { eyebrow: string; numbers: string[]; names: string[]; title: string[]; line: string; open: string };

function inkPaths(texts: Texts, ui: Omit<Ui, 'paths'>, grow: Grow): UiPaths | null {
  try {
    const f = ui.fonts;
    const eyebrow = inkPath(texts.eyebrow, ui.eyebrow, f.eyebrow, grow.eyebrow);
    const numbers = texts.numbers.map((t, k) => inkPath(t, ui.numbers[k], f.number, grow.number));
    const names = texts.names.map((t, k) => inkPath(t, ui.names[k], f.name, grow.name));
    const title = texts.title.map((t, i) => inkPath(t, ui.title[i], f.title, grow.title));
    const line = inkPath(texts.line, ui.line, f.line, grow.line);
    const open = inkPath(texts.open, ui.open, f.pill, grow.pill);
    const all = [eyebrow, line, open, ...numbers, ...names, ...title];
    if (all.some((p) => !p)) return null;
    return {
      eyebrow: eyebrow as SkPath, numbers: numbers as SkPath[], names: names as SkPath[], title: title as SkPath[],
      line: line as SkPath, open: open as SkPath,
    };
  } catch {
    // No glyph outlines on this platform: the texts fall back to plain glyphs.
    return null;
  }
}

export function makeUi(fonts: Fonts, grow: Grow = INK_GROW): Ui {
  const f = {
    eyebrow: fontOf(fonts.semibold, 13),
    number: fontOf(fonts.semibold, 12),
    name: fontOf(fonts.italic, 18),
    title: fontOf(fonts.serif, 66),
    line: fontOf(fonts.medium, 16),
    pill: fontOf(fonts.semibold, 17),
  };
  const texts: Texts = {
    eyebrow: 'MUSE · STUDIO 8',
    numbers: CAPTIONS.map((c) => c[0]),
    names: CAPTIONS.map((c) => c[1]),
    title: ['Women', 'we shot.'],
    line: '48 portraits · drag the arc',
    open: 'Open gallery',
  };
  const lines = {
    eyebrow: setLine(texts.eyebrow, f.eyebrow, fonts.semibold, 6),
    numbers: texts.numbers.map((t) => setLine(t, f.number, fonts.semibold, 3)),
    names: texts.names.map((t) => setLine(t, f.name, fonts.italic)),
    title: texts.title.map((t) => setLine(t, f.title, fonts.serif, -2)),
    line: setLine(texts.line, f.line, fonts.medium),
    open: setLine(texts.open, f.pill, fonts.semibold),
    fonts: f,
  };
  return { ...lines, paths: inkPaths(texts, lines, grow) };
}

/** A line's glyphs as `<Glyphs>` takes them (JS thread). */
export function glyphsOf(line: Line) {
  return line.ids.map((id, i) => ({ id, pos: { x: line.xs[i], y: 0 } }));
}

/**
 * A text swap is sequential (the owner's rule): over a crossfade's linear progress `mix`, the old text fades out over
 * the first SWAP_OUT, nothing shows between, and the new one fades in over the last SWAP_IN. With Reduce Motion's 0.3 s
 * crossfade: out over 0 → 0.12 s, in over 0.18 → 0.3 s.
 */
export const SWAP = { out: 0.4, in: 0.6 };
function clamp01(x: number) {
  'worklet';
  return Math.min(1, Math.max(0, x));
}

/**
 * How much of the copy shows in frame F, numbers only (the overlay's animated props; no Skia object is captured by a
 * UI-thread worklet): `ui` the scrim, eyebrow, title, line and pill (the full-screen view fades them), `caps` each
 * caption's alpha (k = 0..3; while Reduce Motion crossfades to another portrait, the old caption is gone before the new
 * one shows: SWAP), `pill` 1 while pressed.
 */
export function uiAlphas(F: Frame) {
  'worklet';
  const za = F.a.zoom;
  const zb = F.b ? F.b.zoom : za;
  const ui = F.b ? (1 - F.mix) * (1 - za) + F.mix * (1 - zb) : 1 - za;
  const caps = [0, 0, 0, 0];
  const ca = captionOf(F.a);
  if (!F.b) caps[ca.k] = ca.alpha * ui;
  else {
    const cb = captionOf(F.b);
    const wa = (1 - F.mix) * (1 - za);
    const wb = F.mix * (1 - zb);
    if (ca.k === cb.k) caps[ca.k] = ca.alpha * wa + cb.alpha * wb;
    else {
      caps[ca.k] = ca.alpha * (1 - clamp01(F.mix / SWAP.out)) * (1 - za);
      caps[cb.k] = cb.alpha * clamp01((F.mix - SWAP.in) / (1 - SWAP.in)) * (1 - zb);
    }
  }
  return { ui: ui <= 0.001 ? 0 : ui, caps, pill: F.pill > 0 ? 1 : 0 };
}
