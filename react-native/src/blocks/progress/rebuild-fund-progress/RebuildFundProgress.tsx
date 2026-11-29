import * as Haptics from 'expo-haptics';
import { useCallback, useEffect, useMemo, useState } from 'react';
import type { LayoutChangeEvent } from 'react-native';
import { AccessibilityInfo, PixelRatio, Platform, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import type { SharedValue } from 'react-native-reanimated';
import Animated, {
  useAnimatedReaction, useAnimatedStyle, useDerivedValue, useFrameCallback, useSharedValue,
} from 'react-native-reanimated';
import {
  AlphaType, Canvas, ColorType, createPicture, drawAsImageFromPicture, FilterMode, Image as SkImageNode, MipmapMode,
  Picture, Skia, useImage, useTypeface,
} from '@shopify/react-native-skia';
import type { SkImage } from '@shopify/react-native-skia';
import { scheduleOnRN, scheduleOnUI } from 'react-native-worklets';

import { useReducedMotionPreference } from '@/shared/useReducedMotionPreference';

import type { Art, Layout } from './rfp-draw';
import { amountText, drawFrame, makeText, PILL, uniformSlots, warmUp } from './rfp-draw';
import type { Gate } from './rfp-gate';
import { gateStep, newGate, PHASE } from './rfp-gate';
import type { Core, Frame } from './rfp-motion';
import { countsOf, firstFrame, loopFrame, newCore, release, setStill, step, touchDown, touchUp } from './rfp-motion';
import { REBUILD } from './rfp-shader';

const IMAGES = {
  library: require('./assets/library.webp'),
  couple: require('./assets/couple.webp'),
};
const FONTS = {
  onest: require('./assets/Onest-ExtraBold.ttf'),
  display: require('./assets/InterDisplay-Bold.ttf'),
  semibold: require('./assets/Inter-SemiBold.ttf'),
};
const DESIGN = { w: 393, h: 852 };

type Props = {
  /** Play the 8 s loop; a touch takes over. */
  autoPlay?: boolean;
};

/** The pixels decoded once into a raster image (a lazily decoded one sampled as black on a fresh install, #28). */
function rasterOf(image: SkImage): SkImage {
  const info = { width: image.width(), height: image.height(), colorType: ColorType.RGBA_8888, alphaType: AlphaType.Unpremul };
  const pixels = image.readPixels(0, 0, info);
  if (!(pixels instanceof Uint8Array)) return image;
  return Skia.Image.MakeImage(info, Skia.Data.fromBytes(pixels), info.width * 4) ?? image;
}

/** Half the size, each pixel the mean of 2 × 2 (bilinear exactly between four texels), as a mip level is built. */
function halve(image: SkImage): SkImage {
  const w = Math.max(1, image.width() >> 1);
  const h = Math.max(1, image.height() >> 1);
  const surface = Skia.Surface.Make(w, h);
  if (!surface) return image;
  surface.getCanvas().drawImageRectOptions(
    image, Skia.XYWHRect(0, 0, image.width(), image.height()), Skia.XYWHRect(0, 0, w, h), FilterMode.Linear, MipmapMode.None,
  );
  surface.flush();
  return rasterOf(surface.makeImageSnapshot());
}

function useArt(): Art | null {
  const library = useImage(IMAGES.library);
  const couple = useImage(IMAGES.couple);
  const onest = useTypeface(FONTS.onest);
  const display = useTypeface(FONTS.display);
  const semibold = useTypeface(FONTS.semibold);
  return useMemo(() => {
    if (!library || !couple || !onest || !display || !semibold) return null;
    const plate = rasterOf(library);
    const plate1 = halve(plate);
    const plate2 = halve(plate1);
    const plate5 = halve(halve(halve(plate2)));
    const c0 = rasterOf(couple);
    const c1 = halve(c0);
    const { slots, floats } = uniformSlots(REBUILD);
    return {
      images: { plate, plate1, plate2, plate5, couple: c0, couple1: c1, couple2: halve(c1) },
      text: makeText(onest, display, semibold),
      slots,
      floats,
    };
  }, [library, couple, onest, display, semibold]);
}

export function RebuildFundProgress({ autoPlay = false }: Props) {
  const window = useWindowDimensions();
  const [size, setSize] = useState({ w: window.width, h: window.height, measured: false });
  const art = useArt();
  const reduced = useReducedMotionPreference();

  const core = useSharedValue<Core>(newCore());
  const gate = useSharedValue<Gate>(newGate());
  const frame = useSharedValue<Frame>(loopFrame(0));
  const percent = useSharedValue(18);
  const swapped = useSharedValue(0);
  const sceneIn = useSharedValue(0);
  const seen = useSharedValue({ launches: 0, bursts: 0, fundeds: 0, phase: PHASE.poster as number });
  /** 1 while the scene also draws the warm-up set under itself (`warmUp`): until it is fully revealed. */
  const warm = useSharedValue(1);
  const [poster, setPoster] = useState<{ image: SkImage | null } | null>(null);
  const [posterGone, setPosterGone] = useState(false);
  const [live, setLive] = useState(false);

  const frames = useFrameCallback((info) => {
    let out = frame.get();
    let launches = 0;
    let bursts = 0;
    let fundeds = 0;
    let hold = true;
    core.modify((c) => {
      'worklet';
      step(c, info.timestamp, autoPlay);
      out = c.out;
      launches = c.launches;
      bursts = c.bursts;
      fundeds = c.fundeds;
      hold = c.hold;
      return c;
    }, false);
    let run = false;
    let shown = 0;
    let phase = 0;
    gate.modify((g) => {
      'worklet';
      run = gateStep(g, info.timestamp);
      shown = g.sceneIn;
      phase = g.phase;
      return g;
    }, false);
    // The scene is on screen: the clocks start at the next frame, at t = 0.
    if (run && hold) {
      core.modify((c) => {
        'worklet';
        release(c);
        return c;
      }, false);
    }
    const w = phase === PHASE.shown ? 0 : 1;
    if (warm.get() !== w) warm.set(w);
    if (sceneIn.get() !== shown) sceneIn.set(shown);
    frame.set(out);
    const p = Math.round(100 * out.prog);
    if (percent.get() !== p) percent.set(p);
    const sw = out.swap > 0.5 ? 1 : 0;
    if (swapped.get() !== sw) swapped.set(sw);
    const s = seen.get();
    if (launches !== s.launches) scheduleOnRN(onLaunch);
    if (bursts !== s.bursts) scheduleOnRN(onBurst);
    if (fundeds !== s.fundeds) scheduleOnRN(onFunded);
    if (phase !== s.phase && s.phase === PHASE.poster) scheduleOnRN(setLive, true);
    if (phase !== s.phase && phase === PHASE.shown) scheduleOnRN(setPosterGone, true);
    if (launches !== s.launches || bursts !== s.bursts || fundeds !== s.fundeds || phase !== s.phase) {
      seen.set({ launches, bursts, fundeds, phase });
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

  const layout = useMemo<Layout>(() => {
    const sy = size.h / DESIGN.h;
    return { w: size.w, h: size.h, sy, s: sy, ox: size.w / 2 - (DESIGN.w / 2) * sy };
  }, [size.w, size.h]);
  const onLayout = (e: LayoutChangeEvent) => setSize({ w: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height, measured: true });

  // The poster: the first frame drawn offscreen once the screen is measured (its pipeline compile blocks the JS
  // thread, not the UI thread). The scene canvas mounts after it, on a warm pipeline.
  const posterMade = poster !== null;
  useEffect(() => {
    if (!art || !size.measured || posterMade) return;
    let alive = true;
    const id = requestAnimationFrame(() => {
      let image: SkImage | null = null;
      try {
        image = makePoster(art, layout, reduced);
      } catch {
        image = null;
      }
      if (alive) setPoster({ image });
    });
    return () => {
      alive = false;
      cancelAnimationFrame(id);
    };
  }, [art, size.measured, layout, reduced, posterMade]);

  // The scene canvas has its first recording: the gate counts on-time frames from here before the reveal.
  const onSceneReady = useCallback(() => {
    scheduleOnUI(() => {
      'worklet';
      gate.modify((g) => {
        'worklet';
        g.armed = true;
        return g;
      }, false);
    });
  }, [gate]);
  const sceneStyle = useAnimatedStyle(() => ({ opacity: sceneIn.get() }));

  return (
    <View style={styles.screen} onLayout={onLayout}>
      <View style={StyleSheet.absoluteFill} pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        {poster?.image && !posterGone ? <Poster image={poster.image} layout={layout} /> : null}
        {art && posterMade ? (
          <Animated.View style={[StyleSheet.absoluteFill, sceneStyle]}>
            <Scene art={art} layout={layout} frame={frame} warm={warm} onReady={onSceneReady} />
          </Animated.View>
        ) : null}
      </View>
      <Controls core={core} percent={percent} swapped={swapped} layout={layout} live={live} />
    </View>
  );
}

/**
 * The first frame (`firstFrame`, the loop's t = 0 or Reduce Motion's first still) as an image at the screen's pixel
 * size, drawn offscreen with the scene canvas' own picture (the warm-up set under the frame), so it equals that
 * canvas' first frame.
 */
function makePoster(art: Art, layout: Layout, still: boolean): SkImage | null {
  const pd = PixelRatio.get();
  const F = firstFrame(still);
  const picture = createPicture((canvas) => {
    canvas.scale(pd, pd);
    warmUp(canvas, art, layout);
    drawFrame(canvas, F, art, layout);
  });
  return drawAsImageFromPicture(picture, { width: Math.round(layout.w * pd), height: Math.round(layout.h * pd) });
}

function Poster({ image, layout }: { image: SkImage; layout: Layout }) {
  return (
    <Canvas style={StyleSheet.absoluteFill}>
      <SkImageNode image={image} x={0} y={0} width={layout.w} height={layout.h} fit="fill" />
    </Canvas>
  );
}

/**
 * The whole frame as one picture. 8-bit like the poster's offscreen surface, so its pipeline is the one the poster
 * compiled (a high bit depth canvas is another pipeline). Its view fades in over the poster when the gate reveals it.
 */
function Scene({ art, layout, frame, warm, onReady }: {
  art: Art; layout: Layout; frame: SharedValue<Frame>; warm: SharedValue<number>; onReady: () => void;
}) {
  const picture = useDerivedValue(() => {
    const F = frame.get();
    const first = warm.get() > 0;
    return createPicture((canvas) => {
      if (first) warmUp(canvas, art, layout);
      drawFrame(canvas, F, art, layout);
    });
  });
  // Runs after the canvas' layout effect installed its first recording.
  useEffect(() => {
    onReady();
  }, [onReady]);
  return (
    <Canvas style={StyleSheet.absoluteFill}>
      <Picture picture={picture} />
    </Canvas>
  );
}

function Controls({ core, percent, swapped, layout, live }: {
  core: SharedValue<Core>; percent: SharedValue<number>; swapped: SharedValue<number>; layout: Layout; live: boolean;
}) {
  const { w, h, sy } = layout;
  const [pct, setPct] = useState(18);
  const [funded, setFunded] = useState(false);
  useAnimatedReaction(() => percent.get(), (now, before) => {
    if (now !== before) scheduleOnRN(setPct, now);
  });
  useAnimatedReaction(() => swapped.get(), (now, before) => {
    if (now !== before) scheduleOnRN(setFunded, now > 0);
  });

  const pill = { x: PILL.x, y: PILL.y * sy, w: PILL.w, h: PILL.h };
  // Any touch holds the loop; on the pill it also gives a gift. No touch until the scene is on screen (the poster
  // holds t = 0).
  const hold = Gesture.Pan()
    .enabled(live)
    .minDistance(0)
    .onBegin((e) => {
      const onPill = e.x >= pill.x && e.x <= pill.x + pill.w && e.y >= pill.y && e.y <= pill.y + pill.h;
      core.modify((c) => {
        'worklet';
        touchDown(c, onPill);
        return c;
      }, false);
    })
    .onFinalize(() => {
      core.modify((c) => {
        'worklet';
        touchUp(c);
        return c;
      }, false);
    });
  const give = () => scheduleOnUI(() => {
    'worklet';
    core.modify((c) => {
      'worklet';
      touchDown(c, true);
      touchUp(c);
      return c;
    }, false);
  });

  const { amount } = countsOf(pct / 100);
  return (
    <GestureDetector gesture={hold}>
      <View style={[styles.area, { width: w, height: h }]} collapsable={false}>
        <View
          accessible
          accessibilityRole="progressbar"
          accessibilityLabel={
            pct >= 100 ? 'Lakeview Library fund, funded, 100,000 dollars of 100,000'
              : `Lakeview Library fund, ${pct} percent, ${amountText(amount).slice(1)} dollars of 100,000`
          }
          accessibilityValue={{ min: 0, max: 100, now: pct }}
          style={[styles.block, { left: 28, top: 70 * sy, width: 337, height: 200 * sy }]}
        />
        <View
          accessible
          accessibilityRole="button"
          accessibilityLabel={funded ? 'Share the good news' : 'Give 25 dollars, light a window'}
          onAccessibilityTap={give}
          accessibilityActions={Platform.OS === 'android' ? [{ name: 'activate' }] : undefined}
          onAccessibilityAction={give}
          style={[styles.block, { left: pill.x, top: pill.y, width: pill.w, height: pill.h, borderRadius: PILL.r }]}
        />
      </View>
    </GestureDetector>
  );
}

/** A gift launched by a finger: a light tap. On Android expo-haptics' impact is a weak raw pulse, so ask the system
 * first. */
function onLaunch() {
  const light = () => Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
  if (Platform.OS === 'android') void Haptics.performAndroidHapticsAsync(Haptics.AndroidHaptics.Virtual_Key).catch(light).catch(() => {});
  else void light().catch(() => {});
}

/** Its burst on the pane: success. */
function onBurst() {
  const light = () => Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
  if (Platform.OS === 'android') void Haptics.performAndroidHapticsAsync(Haptics.AndroidHaptics.Confirm).catch(light).catch(() => {});
  else void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {});
}

/** 100 % reached by a finger. */
function onFunded() {
  AccessibilityInfo.announceForAccessibility('Funded');
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#0A1020' },
  area: { position: 'absolute', left: 0, top: 0 },
  block: { position: 'absolute' },
});
