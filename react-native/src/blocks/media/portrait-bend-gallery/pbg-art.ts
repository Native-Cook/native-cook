import type { SkImage } from '@shopify/react-native-skia';
import { AlphaType, ColorType, FilterMode, MipmapMode, Skia } from '@shopify/react-native-skia';

/**
 * The four prints as the shader samples them, built once at load. ref.html uploads each print with mipmaps and reads
 * LOD 0 (the panels), 1.5 (the edges' piped light), 2.5 (the floor's reflection) and 4 (the reflection's edges);
 * SkSL has no `textureLod`, so each level is its own atlas of the four prints side by side (print k at x = k · cell):
 * - `a0` LOD 0: 4 × 1024 × 1536;
 * - `a1` LOD 1.5: mips 1 and 2 mixed half and half, 4 × 512 × 768;
 * - `a2` LOD 2.5: mips 2 and 3 mixed, 4 × 256 × 384;
 * - `a3` LOD 4: mip 4, 4 × 64 × 96.
 * Mips are box-filtered as a GPU's `generateMipmap` (halving with linear sampling averages each 2 × 2 block). Each
 * level is drawn on an offscreen surface once, read back (`makeNonTextureImage`) and handed to the shader as a raster
 * copy (readPixels → MakeImage): a lazily decoded or GPU-backed image sampled as black on a fresh install on Graphite.
 */
export type Atlases = { a0: SkImage; a1: SkImage; a2: SkImage; a3: SkImage };

const W = 1024;
const H = 1536;

export function rasterOf(image: SkImage): SkImage {
  const info = { width: image.width(), height: image.height(), colorType: ColorType.RGBA_8888, alphaType: AlphaType.Unpremul };
  const pixels = image.readPixels(0, 0, info);
  if (!(pixels instanceof Uint8Array)) return image;
  return Skia.Image.MakeImage(info, Skia.Data.fromBytes(pixels), info.width * 4) ?? image;
}

type Layer = { images: SkImage[]; alpha: number };

/** One surface `cells` wide: in each cell, every layer's image k scaled to the cell, at its alpha, in order. */
function draw(cw: number, ch: number, cells: number, layers: Layer[]): SkImage {
  const surf = Skia.Surface.MakeOffscreen(cw * cells, ch);
  if (!surf) throw new Error('portrait-bend-gallery: offscreen surface');
  const canvas = surf.getCanvas();
  for (const layer of layers) {
    const paint = Skia.Paint();
    paint.setAlphaf(layer.alpha);
    layer.images.forEach((im, k) => {
      canvas.drawImageRectOptions(
        im,
        Skia.XYWHRect(0, 0, im.width(), im.height()),
        Skia.XYWHRect(k * cw, 0, cw, ch),
        FilterMode.Linear,
        MipmapMode.None,
        paint,
      );
    });
  }
  surf.flush();
  const snap = surf.makeImageSnapshot();
  return rasterOf(snap.makeNonTextureImage() ?? snap);
}

/** Each print halved (one box-filtered mip level down). */
function halve(images: SkImage[], level: number): SkImage[] {
  const cw = W >> level;
  const ch = H >> level;
  return images.map((im) => draw(cw, ch, 1, [{ images: [im], alpha: 1 }]));
}

export function makeAtlases(prints: SkImage[]): Atlases {
  const m1 = halve(prints, 1);
  const m2 = halve(m1, 2);
  const m3 = halve(m2, 3);
  const m4 = halve(m3, 4);
  return {
    a0: draw(W, H, 4, [{ images: prints, alpha: 1 }]),
    a1: draw(W >> 1, H >> 1, 4, [{ images: m1, alpha: 1 }, { images: m2, alpha: 0.5 }]),
    a2: draw(W >> 2, H >> 2, 4, [{ images: m2, alpha: 1 }, { images: m3, alpha: 0.5 }]),
    a3: draw(W >> 4, H >> 4, 4, [{ images: m4, alpha: 1 }]),
  };
}
