import * as Haptics from 'expo-haptics';
import { useEffect, useMemo, useState } from 'react';
import type { LayoutChangeEvent } from 'react-native';
import { PixelRatio, Platform, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import type { SharedValue } from 'react-native-reanimated';
import { useDerivedValue, useFrameCallback, useSharedValue } from 'react-native-reanimated';
import {
  AlphaType, Canvas, ColorType, createPicture, FilterMode, FontEdging, FontHinting, MipmapMode, Picture, Skia, TextAlign, useImage,
  useTypeface,
} from '@shopify/react-native-skia';
import type { SkImage, SkTypeface, SkTypefaceFontProvider } from '@shopify/react-native-skia';
import { scheduleOnRN, scheduleOnUI } from 'react-native-worklets';

import { useReducedMotionPreference } from '@/shared/useReducedMotionPreference';

import type { Art, Layout, Line } from './ds-draw';
import { DESIGN, drawFrame, LINE, PILL, RING, ringXforms, TITLE, uniformSlots } from './ds-draw';
import type { Core, Frame } from './ds-motion';
import { dragEnd, dragStart, dragTo, loopFrame, newCore, setStill, step, tap, touchDown, touchUp } from './ds-motion';
import { LENS, SCENE_24 } from './ds-shader';

const IMAGES = {
  plate: require('./assets/plate.webp'),
  leaf: require('./assets/leaf.webp'),
  girl: require('./assets/girl.webp'),
};
const FONTS = {
  serif: require('./assets/InstrumentSerif-Italic.ttf'),
  medium: require('./assets/Inter-Medium.ttf'),
  semibold: require('./assets/Inter-SemiBold.ttf'),
};
/** The door's touch area in the design (pt): the opening with some room round it. */
const DOOR_AREA = { x0: 60, x1: 330, y0: 72, y1: 600 };

type Props = {
  /** Play the 6 s loop until a finger takes over. */
  autoPlay?: boolean;
};

/** The pixels decoded once into a raster image (a lazily decoded one sampled as black on a fresh install, #28). */
function rasterOf(image: SkImage): SkImage {
  const info = { width: image.width(), height: image.height(), colorType: ColorType.RGBA_8888, alphaType: AlphaType.Unpremul };
  const pixels = image.readPixels(0, 0, info);
  if (!(pixels instanceof Uint8Array)) return image;
  return Skia.Image.MakeImage(info, Skia.Data.fromBytes(pixels), info.width * 4) ?? image;
}

/** Half the size: a bilinear tap at the centre of every 2 × 2 block is their box average. */
function halfOf(image: SkImage): SkImage {
  const w = image.width() / 2;
  const h = image.height() / 2;
  const surf = Skia.Surface.MakeOffscreen(w, h);
  if (!surf) return image;
  const c = surf.getCanvas();
  c.clear(Skia.Color('transparent'));
  c.drawImageRectOptions(image, Skia.XYWHRect(0, 0, w * 2, h * 2), Skia.XYWHRect(0, 0, w, h), FilterMode.Linear, MipmapMode.None);
  surf.flush();
  return rasterOf(surf.makeImageSnapshot());
}

/** Mip level n of the traveller (the reference's textureLod): n box halvings, as a GL mip chain is built. A single
 * mipmapped draw-down came out sharper and gave her rim a sawtooth. */
function levelOf(image: SkImage, n: number): SkImage {
  let im = image;
  for (let i = 0; i < n; i++) im = halfOf(im);
  return im;
}

/** These Latin labels have one glyph per character. Use the paragraph's character boxes for
 * the kerned positions and the drawing font for the glyph IDs. */
function lineOf(fonts: SkTypefaceFontProvider, typeface: SkTypeface, text: string, family: string, size: number, tracking = 0): Line {
  const p = Skia.ParagraphBuilder.Make({ textAlign: TextAlign.Left }, fonts)
    .pushStyle({ color: Skia.Color('white'), fontFamilies: [family], fontSize: size, letterSpacing: tracking })
    .addText(text)
    .pop()
    .build();
  p.layout(10000);
  const font = fontOf(typeface, size);
  const ids = font.getGlyphIDs(text);
  const widths = font.getGlyphWidths(ids);
  let nextX = 0;
  const pos = ids.map((_, i) => {
    const x = p.getRectsForRange(i, i + 1)[0]?.x ?? nextX;
    nextX = x + widths[i] + tracking;
    return { x, y: 0 };
  });
  return { ids, pos, width: p.getLongestLine() };
}

/** A font for drawing in a worklet, set like the paragraph's (subpixel positions, no hinting). */
function fontOf(typeface: SkTypeface, size: number) {
  const f = Skia.Font(typeface, size);
  // Skia 2.6.2's native font setters expect numbers despite their boolean types.
  f.setSubpixel(1 as unknown as boolean);
  f.setHinting(FontHinting.None);
  f.setEdging(FontEdging.SubpixelAntiAlias);
  return f;
}

function useArt(): Art | null {
  const plate = useImage(IMAGES.plate);
  const leaf = useImage(IMAGES.leaf);
  const girl = useImage(IMAGES.girl);
  const serif = useTypeface(FONTS.serif);
  const medium = useTypeface(FONTS.medium);
  const semibold = useTypeface(FONTS.semibold);
  return useMemo(() => {
    if (!plate || !leaf || !girl || !serif || !medium || !semibold) return null;
    return makeArt(plate, leaf, girl, serif, medium, semibold);
  }, [plate, leaf, girl, serif, medium, semibold]);
}

function makeArt(plate: SkImage, leaf: SkImage, girl: SkImage, serif: SkTypeface, medium: SkTypeface, semibold: SkTypeface): Art {
  const fonts = Skia.TypefaceFontProvider.Make();
  fonts.registerFont(serif, 'ISI');
  fonts.registerFont(medium, 'IM');
  fonts.registerFont(semibold, 'ISB');
  // The title: one glyph per letter, x from its first glyph.
  const t = lineOf(fonts, serif, TITLE.text, 'ISI', TITLE.size, TITLE.tracking);
  const title: Line = { ids: t.ids, pos: t.pos.map((q) => ({ x: q.x - t.pos[0].x, y: q.y })), width: t.width };
  // The ring: each glyph by its own advance (ref.html measures every character alone), emboldened as the browser
  // synthesises the 600 weight it asked of a face declared 400.
  const ringFont = fontOf(semibold, 15);
  ringFont.setEmbolden(1 as unknown as boolean);
  const ringIds = ringFont.getGlyphIDs(RING.text);
  const xf = ringXforms(ringFont.getGlyphWidths(ringIds)).flatMap((x) => [x.scos, x.ssin, x.tx, x.ty]);
  const raw = rasterOf(girl);
  const { slots, floats } = uniformSlots(SCENE_24);
  return {
    plate: rasterOf(plate), leaf: rasterOf(leaf), girl: raw,
    girl2: levelOf(raw, 2), girl3: levelOf(raw, 3),
    fonts: { title: fontOf(serif, TITLE.size), line: fontOf(medium, LINE.size), pill: fontOf(semibold, PILL.size), ring: ringFont },
    title,
    line: lineOf(fonts, medium, LINE.text, 'IM', LINE.size),
    pill: lineOf(fonts, semibold, PILL.text, 'ISB', PILL.size),
    ring: { ids: ringIds, xf },
    slots, floats,
  };
}

export function DoorwaySplash({ autoPlay = false }: Props) {
  const window = useWindowDimensions();
  const [size, setSize] = useState({ w: window.width, h: window.height });
  const art = useArt();
  const reduced = useReducedMotionPreference();

  const core = useSharedValue<Core>(newCore());
  const frame = useSharedValue<Frame>(loopFrame(0));
  const seen = useSharedValue({ thuds: 0, steps: 0 });

  const frames = useFrameCallback((info) => {
    let out = frame.get();
    let thuds = 0;
    let steps = 0;
    core.modify((c) => {
      'worklet';
      step(c, info.timestamp, autoPlay);
      out = c.out;
      thuds = c.thuds;
      steps = c.steps;
      return c;
    }, false);
    frame.set(out);
    const s = seen.get();
    if (thuds !== s.thuds || steps !== s.steps) {
      if (thuds > s.thuds) scheduleOnRN(onThud);
      else if (steps > s.steps) scheduleOnRN(onStep);
      seen.set({ thuds, steps });
    }
  }, false);
  const ready = art !== null;
  useEffect(() => frames.setActive(ready), [frames, ready]);

  useEffect(() => {
    scheduleOnUI(() => {
      'worklet';
      core.modify((c) => {
        'worklet';
        setStill(c, reduced);
        return c;
      }, false);
    });
  }, [core, reduced]);

  const sy = size.h / DESIGN.h;
  const ox = (size.w - DESIGN.w) / 2;
  const layout = useMemo<Layout>(() => ({ w: size.w, h: size.h, ox, sy, px: 1 / PixelRatio.get() }), [size.w, size.h, ox, sy]);
  const onLayout = (e: LayoutChangeEvent) => setSize({ w: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height });

  return (
    <View style={styles.screen} onLayout={onLayout}>
      <View style={StyleSheet.absoluteFill} pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        {art ? <Scene art={art} layout={layout} frame={frame} /> : null}
      </View>
      <Controls core={core} layout={layout} />
    </View>
  );
}

function Scene({ art, layout, frame }: { art: Art; layout: Layout; frame: SharedValue<Frame> }) {
  const picture = useDerivedValue(() => {
    const F = frame.get();
    return createPicture((canvas) => drawFrame(canvas, F, art, layout, SCENE_24, LENS));
  });
  return (
    <Canvas style={StyleSheet.absoluteFill}>
      <Picture picture={picture} />
    </Canvas>
  );
}

function Controls({ core, layout }: { core: SharedValue<Core>; layout: Layout }) {
  const { ox, sy, w } = layout;
  const run = (fn: (c: Core) => void) => {
    'worklet';
    core.modify((c) => {
      'worklet';
      fn(c);
      return c;
    }, false);
  };

  const pan = Gesture.Pan()
    .activeOffsetX([-10, 10])
    .failOffsetY([-24, 24])
    .onBegin(() => run(touchDown))
    .onStart(() => run(dragStart))
    .onUpdate((e) => run((c) => dragTo(c, e.translationX / sy)))
    .onEnd((e) => run((c) => dragEnd(c, e.velocityX / sy)))
    .onFinalize(() => run(touchUp));
  const doorTap = Gesture.Tap().maxDistance(10).onEnd((_e, ok) => {
    if (ok) run(tap);
  });
  const door = Gesture.Race(pan, doorTap);
  const pill = Gesture.Tap()
    .maxDistance(16)
    .onBegin(() => run(touchDown))
    .onEnd((_e, ok) => {
      if (ok) run(tap);
    })
    .onFinalize(() => run(touchUp));

  const onActivate = () => {
    scheduleOnUI(() => {
      'worklet';
      core.modify((c) => {
        'worklet';
        touchDown(c);
        tap(c);
        touchUp(c);
        return c;
      }, false);
    });
  };

  // The door area in screen pt: the scene is scaled by sy about the screen's centre.
  const dx0 = (DOOR_AREA.x0 - DESIGN.w / 2) * sy + w / 2;
  const dx1 = (DOOR_AREA.x1 - DESIGN.w / 2) * sy + w / 2;
  return (
    <>
      <GestureDetector gesture={door}>
        <View
          collapsable={false}
          style={[styles.abs, { left: dx0, top: DOOR_AREA.y0 * sy, width: dx1 - dx0, height: (DOOR_AREA.y1 - DOOR_AREA.y0) * sy }]}
        />
      </GestureDetector>
      <View
        accessible
        accessibilityRole="header"
        accessibilityLabel="Elsewhere. Weekend trips that start at your door."
        style={[styles.abs, { left: ox + TITLE.x, top: (TITLE.y - 70) * sy, width: 340, height: (LINE.y + 10 - (TITLE.y - 70)) * sy }]}
      />
      <GestureDetector gesture={pill}>
        <View
          collapsable={false}
          accessible
          accessibilityRole="button"
          accessibilityLabel={PILL.text}
          accessibilityActions={[{ name: 'activate' }]}
          onAccessibilityAction={(e) => {
            if (e.nativeEvent.actionName === 'activate') onActivate();
          }}
          style={[styles.abs, { left: ox + PILL.x, top: PILL.y * sy, width: PILL.w, height: PILL.h, borderRadius: PILL.r }]}
        />
      </GestureDetector>
    </>
  );
}

/** The door hits full open. On Android expo-haptics' impact is a weak raw pulse, so ask the system first. */
function onThud() {
  const soft = () => Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Soft);
  if (Platform.OS === 'android') void Haptics.performAndroidHapticsAsync(Haptics.AndroidHaptics.Long_Press).catch(soft).catch(() => {});
  else void soft().catch(() => {});
}

/** One of her steps. */
function onStep() {
  const light = () => Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
  if (Platform.OS === 'android') void Haptics.performAndroidHapticsAsync(Haptics.AndroidHaptics.Segment_Tick).catch(light).catch(() => {});
  else void light().catch(() => {});
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#06070B' },
  abs: { position: 'absolute' },
});
