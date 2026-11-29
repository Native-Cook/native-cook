import * as Haptics from 'expo-haptics';
import type { ReactElement, RefObject } from 'react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { AccessibilityActionEvent, LayoutChangeEvent } from 'react-native';
import { AccessibilityInfo, Image, PixelRatio, Platform, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import type { DerivedValue, SharedValue } from 'react-native-reanimated';
import Animated, { useAnimatedStyle, useDerivedValue, useFrameCallback, useSharedValue } from 'react-native-reanimated';
import type { SkFont, SkImage, SkPath, Transforms3d } from '@shopify/react-native-skia';
import {
  Canvas, drawAsPicture, FilterMode, Glyphs, Group, ImageShader, LinearGradient, MipmapMode, Path, Rect, RoundedRect, Shader, Skia,
  useImage, useTypeface, vec,
} from '@shopify/react-native-skia';
import { scheduleOnRN, scheduleOnUI } from 'react-native-worklets';

import { useReducedMotionPreference } from '@/shared/useReducedMotionPreference';

import type { Atlases } from './pbg-art';
import { makeAtlases, rasterOf } from './pbg-art';
import type { Layout, Ui } from './pbg-draw';
import { AT, glyphsOf, INK, makeUi, PILL, uiAlphas } from './pbg-draw';
import type { Gate } from './pbg-gate';
import { gateStep, newGate, PHASE } from './pbg-gate';
import type { Core, Frame, Place, Quality } from './pbg-motion';
import {
  adjust, CAPTIONS, captionOf, dragTo, firstFrame, newCore, openGallery, setPill, setStill, step, tapAt, touchDown,
  touchUp, uniformsOf,
} from './pbg-motion';
import { PORTRAIT_BEND } from './pbg-shader';
import { STILL } from './pbg-still';

export { LOOP } from './pbg-motion';

const PRINTS = [
  require('./assets/ines.webp'),
  require('./assets/mara.webp'),
  require('./assets/lou.webp'),
  require('./assets/noor.webp'),
];
const FONTS = {
  serif: require('./assets/DMSerifDisplay-Regular.ttf'),
  italic: require('./assets/InstrumentSerif-Italic.ttf'),
  semibold: require('./assets/Inter-SemiBold.ttf'),
  medium: require('./assets/Inter-Medium.ttf'),
};
/**
 * The first frame, prerendered into one file (the Stage 1 tool still3.cjs: the block's own shader, atlases and copy
 * through CanvasKit): the scene with the scrim (the loop's t = 0, which is also Reduce Motion's rest), and below it the
 * copy's pieces.
 */
const STILL_FILE = require('./assets/still.webp');
const DESIGN = { w: 393, h: 852 };
/**
 * ref's look: 4 samples on every frame and the floor drawn in the main pass. The device switches (#73 build notes,
 * answer 5): `samplesRest` 1 draws one sample while the arc is still; `floorHalf` draws the floor on a canvas at half
 * resolution under the main one. The probe measures ref's look first; the numbers go to the coordinator before any
 * switch.
 */
export const QUALITY: Quality = { samplesRest: 4, floorHalf: false };
const SAMPLING = { filter: FilterMode.Linear, mipmap: MipmapMode.None };
const TAP_MS = 300;
const SLOP = 8;
/** The portraits' numbers in the 48 (from the captions). */
const NUMBERS = [7, 12, 19, 23];

type Props = {
  /** Play the 8 s loop; a touch takes over. */
  autoPlay?: boolean;
};

/** The copy set once (glyph lines and grown outlines). */
function useUi(): Ui | null {
  const serif = useTypeface(FONTS.serif);
  const italic = useTypeface(FONTS.italic);
  const semibold = useTypeface(FONTS.semibold);
  const medium = useTypeface(FONTS.medium);
  return useMemo(
    () => (serif && italic && semibold && medium ? makeUi({ serif, italic, semibold, medium }) : null),
    [serif, italic, semibold, medium],
  );
}

function useAtlases(): Atlases | null {
  const p0 = useImage(PRINTS[0]);
  const p1 = useImage(PRINTS[1]);
  const p2 = useImage(PRINTS[2]);
  const p3 = useImage(PRINTS[3]);
  return useMemo(() => {
    if (!p0 || !p1 || !p2 || !p3) return null;
    return makeAtlases([p0, p1, p2, p3].map(rasterOf));
  }, [p0, p1, p2, p3]);
}

/** Whether a screen reader runs (the adjustable's spoken value is only kept current then: no React render otherwise). */
function useScreenReader(reader: SharedValue<boolean>) {
  useEffect(() => {
    let current = true;
    AccessibilityInfo.isScreenReaderEnabled().then((on) => {
      if (current) reader.set(on);
    }, () => {});
    const sub = AccessibilityInfo.addEventListener('screenReaderChanged', (on: boolean) => reader.set(on));
    return () => {
      current = false;
      sub.remove();
    };
  }, [reader]);
}

export function PortraitBendGallery({ autoPlay = false }: Props) {
  const window = useWindowDimensions();
  const [size, setSize] = useState({ w: window.width, h: window.height, measured: false });
  const ui = useUi();
  const art = useAtlases();
  const reduced = useReducedMotionPreference();
  const core = useSharedValue<Core>(newCore());
  const gate = useSharedValue<Gate>(newGate());
  const frame = useSharedValue<Frame>(firstFrame(reduced));
  const quality = useSharedValue<Quality>(QUALITY);
  /** The reveal's mix (0 the still, 1 the scene); no React state changes at the reveal (a re-render there can stall). */
  const sceneIn = useSharedValue(0);
  const reader = useSharedValue(false);
  const seen = useSharedValue({ ticks: 0, taps: 0, k: 0 });
  /** The still is on screen; the first frame's GPU pipelines are compiled (warmPipelines). */
  const [stillShown, setStillShown] = useState(false);
  const [warmed, setWarmed] = useState(false);
  /** The gate's fallback deadline passed before the canvases mounted: mount them without the warm-up. */
  const [forced, setForced] = useState(false);
  const goLive = useCallback(() => setForced(true), []);
  // The adjustable's value lives in Controls (a screen reader's caption change re-renders only it).
  const captionRef = useRef<((k: number) => void) | null>(null);
  const postCaption = useCallback((k: number) => captionRef.current?.(k), []);
  useScreenReader(reader);

  // The worklets below capture only numbers, plain arrays/objects, shared values and worklets; the JS functions they
  // call go through scheduleOnRN at the frame callback's top level.
  const frames = useFrameCallback((info) => {
    let out = frame.get();
    let ticks = 0;
    let taps = 0;
    let hold = true;
    core.modify((c) => {
      'worklet';
      step(c, info.timestamp, autoPlay);
      out = c.out;
      ticks = c.ticks;
      taps = c.taps;
      hold = c.hold;
      return c;
    }, false);
    let run = false;
    let inn = 0;
    let fell = false;
    gate.modify((g) => {
      'worklet';
      const was = g.fellBack;
      run = gateStep(g, info.timestamp);
      inn = g.sceneIn;
      fell = g.fellBack && !was && !g.armed;
      return g;
    }, false);
    // The fallback deadline passed with no scene canvas recording yet (the warm-up has not finished): mount it now.
    if (fell) scheduleOnRN(goLive);
    // The scene is fully on screen: the clock starts at the next frame, at t = 0.
    if (run && hold) {
      core.modify((c) => {
        'worklet';
        c.hold = false;
        return c;
      }, false);
    }
    frame.set(out);
    if (sceneIn.get() !== inn) sceneIn.set(inn);
    const k = captionOf(out.b && out.mix > 0.5 ? out.b : out.a).k;
    const s = seen.get();
    const say = k !== s.k && reader.get();
    if (ticks !== s.ticks) scheduleOnRN(onTick);
    if (taps !== s.taps) scheduleOnRN(onTap);
    if (say) scheduleOnRN(postCaption, k);
    if (ticks !== s.ticks || taps !== s.taps || say) seen.set({ ticks, taps, k: say ? k : s.k });
  }, false);
  const ready = ui !== null && art !== null;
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
    const s = size.h / DESIGN.h;
    return { w: size.w, h: size.h, s, ox: size.w / 2 - (DESIGN.w / 2) * s };
  }, [size.w, size.h]);
  const onLayout = (e: LayoutChangeEvent) => setSize({ w: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height, measured: true });
  const onStillShown = useCallback(() => setStillShown(true), []);

  // Once the still is on screen, the first frame (scene and copy) is drawn once off screen on this (the JS) thread, so
  // every GPU pipeline it needs is compiled before the canvases exist; then they mount. It waits one frame first, so
  // the still's own commit is on screen before the compile holds this thread.
  // Once the fallback has mounted the canvases, no warm-up starts and a late one only finishes, unheard.
  const warmable = ui !== null && art !== null && size.measured && stillShown;
  useEffect(() => {
    if (!warmable || warmed || forced || !ui || !art) return;
    let current = true;
    const done = () => {
      if (current) setWarmed(true);
    };
    const id = requestAnimationFrame(() => {
      warmPipelines(firstDraws(ui, art, layout, reduced), layout, PixelRatio.get()).then(done, done);
    });
    return () => {
      current = false;
      cancelAnimationFrame(id);
    };
  }, [warmable, warmed, forced, ui, art, layout, reduced]);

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
  // The still lies over the canvases and fades out as the scene comes in: they are on screen (composited, presenting)
  // from their first frame, under the opaque still, so their first presents cost nothing visible.
  const stillStyle = useAnimatedStyle(() => ({ opacity: 1 - sceneIn.get() }));
  const live = ui !== null && art !== null && size.measured && (warmed || forced);

  return (
    <View style={styles.screen} onLayout={onLayout}>
      <View style={StyleSheet.absoluteFill} pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        {live && QUALITY.floorHalf ? <FloorCanvas art={art} layout={layout} frame={frame} quality={quality} sceneIn={sceneIn} /> : null}
        {live ? <SceneCanvas art={art} layout={layout} frame={frame} quality={quality} sceneIn={sceneIn} onReady={onSceneReady} /> : null}
        {live ? <OverlayCanvas ui={ui} layout={layout} frame={frame} /> : null}
        <Animated.View style={[styles.still, stillStyle]}>
          <Still onShown={onStillShown} />
        </Animated.View>
      </View>
      <Controls core={core} gate={gate} layout={layout} captionRef={captionRef} />
    </View>
  );
}

const pct = (v: number) => `${v * 100}%` as const;
/** The still's visible mean colour (375–440 pt wide screens): shown until its images decode. */
const STILL_MEAN = STILL.mean;

/** One rectangle of the still's file, shown filling its box (the box sized and placed by the caller). */
function Crop({ rect, onDone }: { rect: number[]; onDone: () => void }) {
  const [sx, sy, sw, sh] = rect;
  const px = STILL.px;
  return (
    <Image
      source={STILL_FILE}
      style={{ position: 'absolute', left: pct(-sx / sw), top: pct(-sy / sh), width: pct(px[0] / sw), height: pct(px[1] / sh) }}
      resizeMode="stretch"
      fadeDuration={0}
      onLoad={onDone}
      onError={onDone}
    />
  );
}

/**
 * The first frame from one bundled file, shown from the first layout pass with no shader, no Skia and no measuring:
 * the scene with its scrim (no copy) placed as the shader places it (the screen's height tall, centred across; it is
 * wider than any phone, so it always covers the width), and the copy's pieces placed by the UI's own rule (x kept, the
 * anchor's y × height / 852, size kept), so the copy stands where the canvas draws it on every screen (one picture of
 * the whole frame would put the pill, at a fixed x, up to 20 pt off on 375 and 440 pt screens). Nothing here waits for
 * React state: each part appears as soon as the file has decoded for it (a React gate on every part's onLoad queued
 * behind the art's build on the JS thread), and until then the still's container shows the picture's mean colour
 * (STILL_MEAN). `onShown` runs once every part has loaded (or failed); it only starts the warm-up.
 */
function Still({ onShown }: { onShown: () => void }) {
  const left = useRef(1 + STILL.pieces.length);
  const onDone = useCallback(() => {
    left.current -= 1;
    if (left.current === 0) onShown();
  }, [onShown]);
  const sc = STILL.scene;
  return (
    <>
      <View style={styles.stillScene}>
        <View style={{ height: '100%', aspectRatio: sc.pt[0] / sc.pt[1], overflow: 'hidden' }}>
          <Crop rect={sc.rect} onDone={onDone} />
        </View>
      </View>
      {STILL.pieces.map((p, i) => <Piece key={i} p={p} onDone={onDone} />)}
    </>
  );
}

/** A piece of the copy: its own size (pt), its top at anchor (design y) × height / 852 + dy, its left at x + dx. */
function Piece({ p, onDone }: { p: (typeof STILL.pieces)[number]; onDone: () => void }) {
  return (
    <View
      style={[styles.piece, {
        left: p.x, marginLeft: p.dx, top: pct(p.anchor / DESIGN.h), marginTop: p.dy,
        width: p.rect[2] / STILL.ratio, height: p.rect[3] / STILL.ratio,
      }]}
    >
      <Crop rect={p.rect} onDone={onDone} />
    </View>
  );
}

/** A value, or one that changes on the UI thread. */
type Live<T> = T | DerivedValue<T>;
type Uniforms = ReturnType<typeof uniformsOf>;
type Glyph = ReturnType<typeof glyphsOf>[number];
type Runs = { eyebrow: Glyph[]; numbers: Glyph[][]; names: Glyph[][]; title: Glyph[][]; line: Glyph[]; open: Glyph[] };

/** The copy's glyph runs (for the plain-glyph fallback): made once per load. */
function runsOf(ui: Ui): Runs {
  return {
    eyebrow: glyphsOf(ui.eyebrow),
    numbers: ui.numbers.map(glyphsOf),
    names: ui.names.map(glyphsOf),
    title: ui.title.map(glyphsOf),
    line: glyphsOf(ui.line),
    open: glyphsOf(ui.open),
  };
}

/** The second pass (Reduce Motion's crossfade): the next scene fading in; while the scene is not yet shown, a 1 pt strip at 0.4 %. */
function overOpacityOf(F: Frame, sceneIn: number) {
  'worklet';
  if (F.b) return F.mix;
  return sceneIn < 1 ? 0.004 : 0;
}
function overHeightOf(F: Frame, sceneIn: number, h: number) {
  'worklet';
  if (F.b) return h;
  return sceneIn < 1 ? 1 : 0;
}
/** The pill's press: 97 % about its centre. */
function pillScaleOf(pill: number) {
  'worklet';
  return [{ scale: pill > 0 ? 0.97 : 1 }];
}

/**
 * The scene's first frame and the copy's, as plain values: the element warmPipelines draws off screen. It is the same
 * draw list the canvases record for that frame (SceneDraws and OverlayDraws with derived values there).
 */
function firstDraws(ui: Ui, art: Atlases, layout: Layout, reduced: boolean) {
  return drawsAt(ui, art, layout, firstFrame(reduced), 0);
}

/** Every canvas' draws for frame F with the reveal at `sceneIn`, as plain values. */
function drawsAt(ui: Ui, art: Atlases, layout: Layout, F: Frame, sceneIn: number) {
  const place: Place = { ox: layout.ox, s: layout.s };
  const A = uiAlphas(F);
  const floor = QUALITY.floorHalf ? 1 : 0;
  return (
    <>
      {QUALITY.floorHalf ? (
        <Group transform={[{ scale: 0.5 }]}>
          <SceneDraws
            art={art} layout={layout} under={uniformsOf(F.a, F, place, QUALITY, 2)} over={uniformsOf(F.b ?? F.a, F, place, QUALITY, 2)}
            overOpacity={overOpacityOf(F, sceneIn)} overHeight={overHeightOf(F, sceneIn, layout.h)}
          />
        </Group>
      ) : null}
      <SceneDraws
        art={art}
        layout={layout}
        under={uniformsOf(F.a, F, place, QUALITY, floor)}
        over={uniformsOf(F.b ?? F.a, F, place, QUALITY, floor)}
        overOpacity={overOpacityOf(F, sceneIn)}
        overHeight={overHeightOf(F, sceneIn, layout.h)}
      />
      <OverlayDraws
        ui={ui} layout={layout} runs={runsOf(ui)} uiA={A.ui} caps={A.caps} pressed={A.pill} unpressed={1 - A.pill}
        pillScale={pillScaleOf(A.pill) as Transforms3d}
      />
    </>
  );
}

/** The four print atlases as the shader's children, in the order it declares them. */
function prints(art: Atlases) {
  return [art.a0, art.a1, art.a2, art.a3].map((image: SkImage, i) => (
    <ImageShader key={i} image={image} tx="clamp" ty="clamp" fit="none" sampling={SAMPLING} />
  ));
}

type SceneCanvasProps = { art: Atlases; layout: Layout; frame: SharedValue<Frame>; quality: SharedValue<Quality>; sceneIn: SharedValue<number> };

/**
 * The scene. 8-bit, as the still over it and the warm-up's surface (an F16 canvas would compile its own pipelines at
 * the reveal); the shader writes sRGB as ref does. It mounts only after warmPipelines, so its first frame finds every
 * pipeline compiled; it equals the still. `QUALITY.floorHalf` leaves the floor transparent for FloorCanvas under it.
 */
function SceneCanvas({ art, layout, frame, quality, sceneIn, onReady }: SceneCanvasProps & { onReady: () => void }) {
  const place = useMemo<Place>(() => ({ ox: layout.ox, s: layout.s }), [layout.ox, layout.s]);
  const floor = QUALITY.floorHalf ? 1 : 0;
  const under = useDerivedValue(() => uniformsOf(frame.get().a, frame.get(), place, quality.get(), floor));
  // Reduce Motion's crossfade: the next scene fading in, drawn only while a fade runs. Until the scene is shown it is
  // drawn as a 1 pt strip at 0.4 % over the same picture (no visible change), so the translucent pass's pipeline is
  // compiled with the first frame, not at the first crossfade.
  const over = useDerivedValue(() => {
    const F = frame.get();
    return uniformsOf(F.b ?? F.a, F, place, quality.get(), floor);
  });
  const overOpacity = useDerivedValue(() => overOpacityOf(frame.get(), sceneIn.get()));
  const overHeight = useDerivedValue(() => overHeightOf(frame.get(), sceneIn.get(), layout.h));
  // Runs after the canvas' layout effect installed its first recording.
  useEffect(() => {
    onReady();
  }, [onReady]);
  return (
    <Canvas style={StyleSheet.absoluteFill}>
      <SceneDraws art={art} layout={layout} under={under} over={over} overOpacity={overOpacity} overHeight={overHeight} />
    </Canvas>
  );
}

/** The floor and the wall at half resolution (the canvas drawn at half size and scaled up by the view; off by default). */
function FloorCanvas({ art, layout, frame, quality, sceneIn }: SceneCanvasProps) {
  const { w, h } = layout;
  const place = useMemo<Place>(() => ({ ox: layout.ox, s: layout.s }), [layout.ox, layout.s]);
  const under = useDerivedValue(() => uniformsOf(frame.get().a, frame.get(), place, quality.get(), 2));
  const over = useDerivedValue(() => {
    const F = frame.get();
    return uniformsOf(F.b ?? F.a, F, place, quality.get(), 2);
  });
  const overOpacity = useDerivedValue(() => overOpacityOf(frame.get(), sceneIn.get()));
  const overHeight = useDerivedValue(() => overHeightOf(frame.get(), sceneIn.get(), h));
  const box = { position: 'absolute' as const, left: 0, top: 0, width: w / 2, height: h / 2, transformOrigin: 'top left', transform: [{ scale: 2 }] };
  return (
    <Canvas style={box}>
      <Group transform={[{ scale: 0.5 }]}>
        <SceneDraws art={art} layout={layout} under={under} over={over} overOpacity={overOpacity} overHeight={overHeight} />
      </Group>
    </Canvas>
  );
}

function SceneDraws({ art, layout, under, over, overOpacity, overHeight }: {
  art: Atlases; layout: Layout; under: Live<Uniforms>; over: Live<Uniforms>; overOpacity: Live<number>; overHeight: Live<number>;
}) {
  const { w, h } = layout;
  return (
    <>
      <Rect x={0} y={0} width={w} height={h}>
        <Shader source={PORTRAIT_BEND} uniforms={under}>{prints(art)}</Shader>
      </Rect>
      <Rect x={0} y={0} width={w} height={overHeight} opacity={overOpacity}>
        <Shader source={PORTRAIT_BEND} uniforms={over}>{prints(art)}</Shader>
      </Rect>
    </>
  );
}

/**
 * Scrim, eyebrow, caption, title, line and pill at full resolution over the scene. The paths and fonts are props
 * (JS thread); the UI thread only moves numbers (`uiAlphas`): opacities and the pill's press.
 */
function OverlayCanvas({ ui, layout, frame }: { ui: Ui; layout: Layout; frame: SharedValue<Frame> }) {
  const runs = useMemo(() => runsOf(ui), [ui]);
  const alphas = useDerivedValue(() => uiAlphas(frame.get()));
  const uiA = useDerivedValue(() => alphas.get().ui);
  const cap0 = useDerivedValue(() => alphas.get().caps[0]);
  const cap1 = useDerivedValue(() => alphas.get().caps[1]);
  const cap2 = useDerivedValue(() => alphas.get().caps[2]);
  const cap3 = useDerivedValue(() => alphas.get().caps[3]);
  const pressed = useDerivedValue(() => alphas.get().pill);
  const unpressed = useDerivedValue(() => 1 - alphas.get().pill);
  const pillScale = useDerivedValue(() => pillScaleOf(alphas.get().pill) as Transforms3d);
  return (
    <Canvas style={StyleSheet.absoluteFill}>
      <OverlayDraws
        ui={ui} layout={layout} runs={runs} uiA={uiA} caps={[cap0, cap1, cap2, cap3]} pressed={pressed} unpressed={unpressed}
        pillScale={pillScale}
      />
    </Canvas>
  );
}

function OverlayDraws({ ui, layout, runs, uiA, caps, pressed, unpressed, pillScale }: {
  ui: Ui; layout: Layout; runs: Runs; uiA: Live<number>; caps: Live<number>[]; pressed: Live<number>; unpressed: Live<number>;
  pillScale: Live<Transforms3d>;
}) {
  const { w, h, s } = layout;
  const { fonts, paths } = ui;
  const py = PILL.y * s;
  return (
    <>
      <Group opacity={uiA}>
        <Rect x={0} y={AT.scrim * s} width={w} height={h - AT.scrim * s}>
          <LinearGradient start={vec(0, AT.scrim * s)} end={vec(0, 852 * s)} colors={INK.scrim} positions={INK.scrimAt} />
        </Rect>
        <Ink path={paths ? paths.eyebrow : null} font={fonts.eyebrow} glyphs={runs.eyebrow} x={AT.eyebrow.x} y={AT.eyebrow.y * s} color={INK.eyebrow} />
        {AT.title.map((at, i) => (
          <Ink key={i} path={paths ? paths.title[i] : null} font={fonts.title} glyphs={runs.title[i]} x={at.x} y={at.y * s} color={INK.title} />
        ))}
        <Ink path={paths ? paths.line : null} font={fonts.line} glyphs={runs.line} x={AT.line.x} y={AT.line.y * s} color={INK.line} />
        {/* The pill: pressed, it darkens 12 % and shrinks to 97 %. */}
        <Group transform={pillScale} origin={vec(PILL.x + PILL.w / 2, py + PILL.h / 2)}>
          <RoundedRect x={PILL.x} y={py} width={PILL.w} height={PILL.h} r={PILL.r} color={INK.pill} opacity={unpressed} />
          <RoundedRect x={PILL.x} y={py} width={PILL.w} height={PILL.h} r={PILL.r} color={INK.pillPressed} opacity={pressed} />
          <Ink
            path={paths ? paths.open : null}
            font={fonts.pill}
            glyphs={runs.open}
            x={PILL.x + PILL.w / 2 - ui.open.width / 2}
            y={py + PILL.baseline}
            color={INK.pillText}
          />
        </Group>
      </Group>
      {/* The caption of each portrait, at its own alpha (it already includes the full-screen fade). */}
      {caps.map((op, k) => (
        <Group key={k} opacity={op}>
          <Ink path={paths ? paths.numbers[k] : null} font={fonts.number} glyphs={runs.numbers[k]} x={AT.number.x} y={AT.number.y * s} color={INK.caption} />
          <Ink path={paths ? paths.names[k] : null} font={fonts.name} glyphs={runs.names[k]} x={AT.name.x} y={AT.name.y * s} color={INK.caption} />
        </Group>
      ))}
    </>
  );
}

/**
 * One line of text at (x, y): its grown outline (ref's weight, INK_GROW) when the platform gives glyph outlines, else
 * the plain glyphs.
 */
function Ink({ path, font, glyphs, x, y, color }: { path: SkPath | null; font: SkFont; glyphs: Glyph[]; x: number; y: number; color: Float32Array }) {
  if (path) {
    return (
      <Group transform={[{ translateX: x }, { translateY: y }]}>
        <Path path={path} color={color} />
      </Group>
    );
  }
  return <Glyphs font={font} glyphs={glyphs} x={x} y={y} color={color} />;
}

/**
 * Compiles the first frame's GPU pipelines before the canvases mount. On a fresh install a frame's first draw compiles
 * a Metal pipeline for each of its shaders (seconds for this ray tracer on a simulator), and Skia's Graphite device is
 * shared and locked while it compiles: the canvas records on Skia's own threads, but every Dawn call the main thread
 * makes meanwhile (the canvas' surface, its presents) waits, so the screen froze on the still for the whole compile.
 * Here the first frame is drawn once, on the JS thread, into an off-screen surface of the canvases' format (8-bit),
 * size and scale. The pipelines go into Graphite's cache, shared by every canvas, and nothing on the main thread uses
 * the device until the canvases mount. On a later visit the pipelines are cached and nothing compiles.
 */
async function warmPipelines(draws: ReactElement, layout: Layout, pr: number) {
  const picture = await drawAsPicture(draws, Skia.XYWHRect(0, 0, layout.w, layout.h));
  const surface = Skia.Surface.MakeOffscreen(Math.round(layout.w * pr), Math.round(layout.h * pr));
  if (surface) {
    const canvas = surface.getCanvas();
    canvas.clear(Float32Array.of(0, 0, 0, 0));
    canvas.save();
    canvas.scale(pr, pr);
    canvas.drawPicture(picture);
    canvas.restore();
    surface.flush();
    surface.dispose();
  }
  picture.dispose();
}

function Controls({ core, gate, layout, captionRef }: {
  core: SharedValue<Core>; gate: SharedValue<Gate>; layout: Layout; captionRef: RefObject<((k: number) => void) | null>;
}) {
  const { w, h, s, ox } = layout;
  const pill = { x: PILL.x, y: PILL.y * s, w: PILL.w, h: PILL.h };
  // The portrait at the centre, for the adjustable's value: set by the frame callback only while a screen reader runs.
  const [capK, setCapK] = useState(0);
  useEffect(() => {
    captionRef.current = setCapK;
    return () => {
      captionRef.current = null;
    };
  }, [captionRef]);

  // One gesture: a horizontal drag turns the arc; a press that does not move is a tap (the centre panel or the pill
  // opens the full-screen view; any tap closes it). No touch until the scene is fully on screen (the still and the
  // crossfade hold t = 0): read on the UI thread from the gate, so nothing re-renders at the reveal. A press that began
  // before then is ignored to its end; the motion core also ignores input while it holds.
  const at = useSharedValue({ x: 0, y: 0, moved: false, onPill: false, on: false });
  const press = Gesture.Pan()
    .minDistance(0)
    .onBegin((e) => {
      const on = gate.get().phase === PHASE.shown;
      const onPill = e.x >= pill.x && e.x <= pill.x + pill.w && e.y >= pill.y && e.y <= pill.y + pill.h;
      at.set({ x: e.x, y: e.y, moved: false, onPill, on });
      if (!on) return;
      core.modify((c) => {
        'worklet';
        touchDown(c);
        setPill(c, onPill);
        return c;
      }, false);
    })
    .onUpdate((e) => {
      const a = at.get();
      if (!a.on) return;
      if (!a.moved) {
        if (Math.hypot(e.translationX, e.translationY) < SLOP) return;
        at.set({ ...a, moved: true });
        core.modify((c) => {
          'worklet';
          setPill(c, false);
          return c;
        }, false);
      }
      core.modify((c) => {
        'worklet';
        dragTo(c, e.translationX / s);
        return c;
      }, false);
    })
    .onFinalize((e) => {
      const a = at.get();
      if (!a.on) return;
      core.modify((c) => {
        'worklet';
        const isTap = !a.moved && c.now - c.downAt < TAP_MS;
        if (isTap) tapAt(c, (a.x - ox) / s, a.y / s, a.onPill);
        setPill(c, false);
        touchUp(c, e.velocityX / s, e.translationX / s, a.moved);
        return c;
      }, false);
    });

  const run = (fn: (c: Core) => void) => scheduleOnUI(() => {
    'worklet';
    core.modify((c) => {
      'worklet';
      fn(c);
      return c;
    }, false);
  });
  const open = () => run((c) => {
    'worklet';
    openGallery(c);
  });
  const onGalleryAction = (e: AccessibilityActionEvent) => {
    const name = e.nativeEvent.actionName;
    if (name === 'increment' || name === 'decrement') {
      const d = name === 'increment' ? 1 : -1;
      run((c) => {
        'worklet';
        adjust(c, d);
      });
    } else if (name === 'activate') open();
  };
  const androidActivate = Platform.OS === 'android' ? [{ name: 'activate' }] : undefined;
  const [num, name] = [NUMBERS[capK], CAPTIONS[capK][1]];

  return (
    <GestureDetector gesture={press}>
      <View style={[styles.area, { width: w, height: h }]} collapsable={false}>
        <View
          accessible
          accessibilityRole="adjustable"
          accessibilityLabel="Portraits"
          accessibilityValue={{ text: `Portrait ${num} of 48, ${name}` }}
          accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }, { name: 'activate' }]}
          onAccessibilityAction={onGalleryAction}
          style={[styles.block, { left: ox + 83.5 * s, top: 150 * s, width: 226 * s, height: 511 * s }]}
        />
        <View
          accessible
          accessibilityRole="header"
          accessibilityLabel="Muse, Studio 8. Women we shot. 48 portraits, drag the arc."
          style={[styles.block, { left: 20, top: 690 * s, width: 180, height: 90 * s }]}
        />
        <View
          accessible
          accessibilityRole="button"
          accessibilityLabel="Open gallery"
          onAccessibilityTap={open}
          accessibilityActions={androidActivate}
          onAccessibilityAction={open}
          style={[styles.block, { left: pill.x, top: pill.y, width: pill.w, height: pill.h, borderRadius: PILL.r }]}
        />
      </View>
    </GestureDetector>
  );
}

/** A panel passed under the finger: a soft tick. On Android expo-haptics' impact is a weak raw pulse, so ask the system first. */
function onTick() {
  const soft = () => Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Soft);
  if (Platform.OS === 'android') void Haptics.performAndroidHapticsAsync(Haptics.AndroidHaptics.Segment_Tick).catch(soft).catch(() => {});
  else void soft().catch(() => {});
}

/** The full-screen view opened or closed: a light tick. */
function onTap() {
  const light = () => Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
  if (Platform.OS === 'android') void Haptics.performAndroidHapticsAsync(Haptics.AndroidHaptics.Virtual_Key).catch(light).catch(() => {});
  else void light().catch(() => {});
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: STILL_MEAN },
  area: { position: 'absolute', left: 0, top: 0 },
  block: { position: 'absolute' },
  /** Over the canvases; its own colour until the still's parts have decoded. */
  still: { position: 'absolute', left: 0, top: 0, right: 0, bottom: 0, backgroundColor: STILL_MEAN },
  stillScene: { position: 'absolute', left: 0, top: 0, right: 0, bottom: 0, alignItems: 'center', overflow: 'hidden' },
  piece: { position: 'absolute', overflow: 'hidden' },
});
