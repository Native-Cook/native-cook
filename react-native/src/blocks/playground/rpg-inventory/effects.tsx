import React, {
  forwardRef,
  useEffect,
  useImperativeHandle,
  useState,
  type ReactNode,
} from "react";
import {
  PixelRatio,
  StyleSheet,
  View as RNView,
  type LayoutChangeEvent,
  type ViewStyle,
} from "react-native";
import { BlurView as ExpoBlur } from "expo-blur";
import {
  Canvas,
  BlurMask,
  Fill,
  Group,
  Image,
  ImageShader,
  LinearGradient,
  Path,
  Picture,
  Paint,
  RadialGradient,
  Shader,
  Skia,
  useImage,
  vec,
  type SkRuntimeEffect,
  type SkPathBuilder,
} from "@shopify/react-native-skia";
import Animated, {
  useAnimatedProps,
  useAnimatedStyle,
  useDerivedValue,
  useFrameCallback,
  useReducedMotion,
  useSharedValue,
  withSpring,
} from "react-native-reanimated";
import { View, type NativeStyle } from "./native";
import { bottleMeta } from "./bottleMeta";
import {
  makeLiquidState,
  sloshLiquid,
  stepLiquid,
  liquidFrameTick,
} from "./liquid";
import {
  drawLiquidParticles,
  drawLiquidGlints,
  liquidSurfacePaths,
} from "./liquidDrawing";
import { makeMeterState, stepMeter } from "./meter";
import { drawMeterParticles, meterEdgeFade } from "./meterDrawing";
import { sources, type Bottle } from "./potions";
import {
  liquidShader,
  potionAuraShader,
  hazeShader,
  sheenShader,
  glowShader,
  sealShader,
  meterShader,
} from "./shaders";

const PIXEL = 1 / PixelRatio.get();
const effects = new Map<string, SkRuntimeEffect>();
function compile(source: string) {
  const cached = effects.get(source);
  if (cached) return cached;
  const effect = Skia.RuntimeEffect.Make(source);
  if (!effect) throw new Error("RPG Inventory: Skia shader compilation failed");
  effects.set(source, effect);
  return effect;
}
function rgba(hex: string) {
  const c = hex.replace("#", "");
  return [
    parseInt(c.slice(0, 2), 16) / 255,
    parseInt(c.slice(2, 4), 16) / 255,
    parseInt(c.slice(4, 6), 16) / 255,
    c.length === 8 ? parseInt(c.slice(6, 8), 16) / 255 : 1,
  ];
}
function useEffectClock(active: boolean) {
  const clock = useSharedValue(0),
    enabled = useSharedValue(active);
  const calm = useReducedMotion();
  useEffect(() => {
    enabled.value = active && !calm;
  }, [active, calm, enabled]);
  useFrameCallback((frame) => {
    if (enabled.value)
      clock.value += (frame.timeSincePreviousFrame ?? 0) / 1000;
  });
  return clock;
}
type FXProps = { layout?: ViewStyle; style?: NativeStyle };
function useSize(layout?: ViewStyle) {
  const [size, setSize] = useState({
    width: typeof layout?.width === "number" ? layout.width : 1,
    height: typeof layout?.height === "number" ? layout.height : 1,
  });
  const onLayout = (event: LayoutChangeEvent) => {
    const { width, height } = event.nativeEvent.layout;
    if (width !== size.width || height !== size.height)
      setSize({ width, height });
  };
  return { size, onLayout };
}
function Surface({
  layout,
  style,
  onLayout,
  children,
}: FXProps & {
  onLayout: (e: LayoutChangeEvent) => void;
  children: ReactNode;
}) {
  return (
    <View layout={layout} style={style} isUserInteractionEnabled={false}>
      <RNView
        pointerEvents="none"
        onLayout={onLayout}
        style={StyleSheet.absoluteFill}
      >
        {children}
      </RNView>
    </View>
  );
}

export interface NativePotionView {
  velocity: number;
  slosh(force: number): void;
}
export const PotionView = forwardRef<
  NativePotionView,
  FXProps & {
    kind: Bottle;
    tint: string;
    tintBase?: string;
    level: number;
    glow?: number;
    aura?: number;
    animating?: boolean;
  }
>(function PotionView(
  {
    layout,
    style,
    kind,
    tint,
    tintBase = tint,
    level,
    glow = 0.6,
    aura = 0,
    animating = true,
  },
  ref,
) {
  const { size, onLayout } = useSize(layout),
    b = bottleMeta[kind];
  const glass = useImage(sources[kind][0]),
    mask = useImage(sources[kind][1]);
  const calm = useReducedMotion();
  const [initialSeed] = useState(() => Math.floor(Math.random() * 4294967296));
  const [initialGlintClock] = useState(
    () => 0.4 + Math.floor(Math.random() * 1000) / 400,
  );
  const liquid = useSharedValue(
    makeLiquidState(initialSeed, level, glow, aura, initialGlintClock),
  );
  const liquidFrameElapsed = useSharedValue(0);
  const velocity = useSharedValue(0),
    kicks = useSharedValue<number[]>([]);
  useImperativeHandle(
    ref,
    () => ({
      get velocity() {
        return velocity.get();
      },
      set velocity(n) {
        velocity.set(n);
      },
      slosh(force) {
        if (!calm) kicks.set([...kicks.get(), force]);
      },
    }),
    [velocity, kicks, calm],
  );
  useFrameCallback((frame) => {
    // PotionCanvasView requests60Hz, unlike its120Hz Meter/Magic siblings.
    const tick = liquidFrameTick(
      liquidFrameElapsed.value,
      (frame.timeSincePreviousFrame ?? 1000 / 60) / 1000,
    );
    liquidFrameElapsed.value = tick.accumulated;
    if (!tick.elapsed) return;
    const elapsed = tick.elapsed;
    let s = liquid.value;
    const energy =
      Math.abs(s.tilt) +
      Math.abs(s.tiltSpeed) * 0.2 +
      s.heights.reduce(
        (a, v, i) => a + Math.abs(v) * 0.05 + Math.abs(s.speeds[i]) * 0.01,
        0,
      );
    if (
      !animating &&
      energy < 0.02 &&
      !kicks.value.length &&
      !s.bubbles.length &&
      !s.glints.length &&
      !s.pops.length &&
      velocity.value === s.lastVelocity &&
      Math.abs(s.level - level) < 0.001 &&
      Math.abs(s.glow - glow) < 0.002 &&
      Math.abs(s.aura - aura) < 0.002
    )
      return;
    for (const force of kicks.value) s = sloshLiquid(s, force);
    if (kicks.value.length) kicks.set([]);
    liquid.value = stepLiquid(
      s,
      {
        velocity: velocity.value,
        level,
        glow,
        aura,
        animating: animating && !calm,
        kind,
      },
      elapsed,
    );
  });
  const fit = Math.min(size.width / 640, size.height / 768) * 0.9,
    ox = (size.width - 640 * fit) / 2,
    oy = (size.height - 768 * fit) / 2;
  const cx = (b.left + b.right) * 320,
    span = (b.right - b.left) * 640;
  const color = rgba(tint),
    bottom = rgba(tintBase);
  const uniforms = useDerivedValue(() => ({
    uTime: animating && !calm ? liquid.value.time : 0,
    uLayer: 0,
    uLens: 0,
    uColumns: [
      Math.max(b.left * 640 - span * 0.25, 1),
      Math.min(b.right * 640 + span * 0.25, 639) -
        Math.max(b.left * 640 - span * 0.25, 1),
    ],
    uTop: color,
    uBase: bottom,
    uSurf: [
      cx,
      (b.empty + (b.full - b.empty) * liquid.value.level) * 768,
      Math.tan(liquid.value.tilt),
      span,
    ],
    uFloor: [b.empty * 768, 0],
    uEnergy: [
      Math.min(
        1,
        Math.abs(liquid.value.tiltSpeed) * 0.5 +
          Math.abs(liquid.value.tilt) * 1.5,
      ),
      0.37,
    ],
    uGlow: Math.min(liquid.value.glow + 0.35, 1.2),
    // Same alpha >128 scan as the native cavityTop registration.
    uTopY: { round: 331, hex: 315, cone: 292, drop: 284, onion: 296 }[kind],
    uMotion: animating && !calm ? 1 : 0,
    uWaves: liquid.value.heights,
  }));
  const surfacePaths = useDerivedValue(() =>
    liquidSurfacePaths(liquid.value, kind, animating && !calm),
  );
  const bodyPath = useDerivedValue(() => surfacePaths.value.body),
    lensPath = useDerivedValue(() => surfacePaths.value.lens);
  const lensUniforms = useDerivedValue(() => ({ ...uniforms.value, uLens: 1 }));
  const glassUniforms = useDerivedValue(() => ({
    ...uniforms.value,
    uLayer: 1,
  }));
  const bubblesPicture = useDerivedValue(() =>
    drawLiquidParticles(liquid.value, kind, color, animating && !calm),
  );
  const glintsPicture = useDerivedValue(() =>
    drawLiquidGlints(liquid.value, kind),
  );
  const rx = span * 0.5 * fit,
    ry = (b.empty - b.full) * 384 * fit;
  const auraUniforms = useDerivedValue(() => ({
    uSize: [size.width, size.height, PIXEL],
    uBody: [
      cx * fit + ox,
      (b.full + b.empty) * 384 * fit + oy,
      Math.max(rx, ry * 0.8),
      Math.max(ry, rx * 0.8),
    ],
    uFloor: [cx * fit + ox, (b.empty * 768 + 18) * fit + oy, rx],
    uI: [
      liquid.value.aura,
      liquid.value.glow,
      animating && !calm ? liquid.value.time : 0,
      0.37,
    ],
    uTop: color,
    uBase: bottom,
  }));
  return (
    <Surface layout={layout} style={style} onLayout={onLayout}>
      <Canvas style={StyleSheet.absoluteFill}>
        {(glow > 0 || aura > 0) && (
          <Fill>
            <Shader
              source={compile(potionAuraShader)}
              uniforms={auraUniforms}
            />
          </Fill>
        )}
        {mask && glass && (
          <Group
            transform={[{ translateX: ox }, { translateY: oy }, { scale: fit }]}
          >
            <Group layer={<Paint />}>
              <Path path={bodyPath}>
                <Shader source={compile(liquidShader)} uniforms={uniforms}>
                  <ImageShader
                    image={mask}
                    fit="fill"
                    rect={{ x: 0, y: 0, width: 640, height: 768 }}
                    tx="decal"
                    ty="decal"
                  />
                </Shader>
              </Path>
              <Path path={lensPath}>
                <Shader source={compile(liquidShader)} uniforms={lensUniforms}>
                  <ImageShader
                    image={mask}
                    fit="fill"
                    rect={{ x: 0, y: 0, width: 640, height: 768 }}
                    tx="decal"
                    ty="decal"
                  />
                </Shader>
              </Path>
              <Picture picture={bubblesPicture} />
              <Image
                image={mask}
                x={0}
                y={0}
                width={640}
                height={768}
                fit="fill"
                blendMode="dstIn"
              />
            </Group>
            <Group clip={{ x: 0, y: 0, width: 640, height: 768 }}>
              <Fill>
                <Shader source={compile(liquidShader)} uniforms={glassUniforms}>
                  <ImageShader
                    image={mask}
                    fit="fill"
                    rect={{ x: 0, y: 0, width: 640, height: 768 }}
                    tx="decal"
                    ty="decal"
                  />
                </Shader>
              </Fill>
            </Group>
            <Image
              image={glass}
              x={0}
              y={0}
              width={640}
              height={768}
              fit="fill"
            />
            <Picture picture={glintsPicture} />
          </Group>
        )}
      </Canvas>
    </Surface>
  );
});

export interface NativeAuraView {
  flare(): void;
}
const auraSources = {
  haze: hazeShader,
  sheen: sheenShader,
  glow: glowShader,
  seal: sealShader,
};
export const AuraView = forwardRef<
  NativeAuraView,
  FXProps & {
    mode: keyof typeof auraSources;
    tint: string;
    tintEnd?: string;
    intensity?: number;
    active?: boolean;
    radius?: number;
    period?: number;
    seed?: number;
  }
>(function AuraView(
  {
    layout,
    style,
    mode,
    tint,
    tintEnd = tint,
    intensity = 1,
    active = true,
    radius = 0,
    period = 3.5,
    seed = 0,
  },
  ref,
) {
  const { size, onLayout } = useSize(layout),
    clock = useEffectClock(active),
    flare = useSharedValue(0),
    shownIntensity = useSharedValue(intensity),
    targetIntensity = useSharedValue(intensity),
    calm = useReducedMotion();
  useEffect(() => {
    targetIntensity.value = intensity;
  }, [intensity, targetIntensity]);
  useFrameCallback((frame) => {
    const dt = Math.min((frame.timeSincePreviousFrame ?? 16.67) / 1000, 1 / 24);
    if (Math.abs(shownIntensity.value - targetIntensity.value) > 0.002)
      shownIntensity.value =
        targetIntensity.value +
        (shownIntensity.value - targetIntensity.value) * Math.exp(-4 * dt);
    if (flare.value > 0.001) flare.value *= Math.exp(-2.4 * dt);
  });
  useImperativeHandle(
    ref,
    () => ({
      flare() {
        if (!calm) {
          flare.set(1);
        }
      },
    }),
    [calm, flare],
  );
  const a = rgba(tint),
    b = rgba(tintEnd);
  const uniforms = useDerivedValue(() => ({
    uSize: [size.width, size.height, PIXEL],
    uTime: clock.value,
    uRadius: Math.min(radius, Math.min(size.width, size.height) / 2),
    uI: [shownIntensity.value, flare.value],
    uA: a,
    uB: b,
    uParams: [period, seed, 0, 0],
  }));
  return (
    <Surface layout={layout} style={style} onLayout={onLayout}>
      <Canvas style={StyleSheet.absoluteFill}>
        <Fill>
          <Shader source={compile(auraSources[mode])} uniforms={uniforms} />
        </Fill>
      </Canvas>
    </Surface>
  );
});

export interface NativeMeterView {
  pulse(): void;
}
export const MeterView = forwardRef<
  NativeMeterView,
  FXProps & { value: number; tint: string; tintEnd: string; track: string }
>(function MeterView({ layout, style, value, tint, tintEnd, track }, ref) {
  const { size, onLayout } = useSize(layout),
    calm = useReducedMotion();
  const [seed] = useState(() => Math.floor(Math.random() * 4294967296));
  const meter = useSharedValue(makeMeterState(value, seed));
  useImperativeHandle(
    ref,
    () => ({
      pulse() {
        meter.modify((s) => {
          "worklet";
          return { ...s, flash: 1, glint: 0 };
        });
      },
    }),
    [meter],
  );
  useFrameCallback((frame) => {
    const s = meter.value;
    if (
      calm &&
      Math.abs(s.speed) < 0.001 &&
      Math.abs(s.value - value) < 0.001 &&
      s.flash < 0.01 &&
      s.glint < 0 &&
      !s.sparks.length
    )
      return;
    meter.set(
      stepMeter(
        s,
        value,
        size.width,
        size.height,
        calm,
        (frame.timeSincePreviousFrame ?? 16.67) / 1000,
      ),
    );
  });
  const a = rgba(tint),
    b = rgba(tintEnd),
    trackColor = rgba(track);
  const uniforms = useDerivedValue(() => ({
    uSize: [size.width, size.height, PIXEL],
    uPad: 22,
    uTime: calm ? 0 : meter.value.time,
    uInset: Math.max(2, Math.min(4, (size.height - 44) * 0.14)),
    uFill: [
      Math.max(0, Math.min(1, meter.value.value)),
      Math.max(0, Math.min(1, meter.value.speed * 2.5)),
    ],
    uStripe: [24, calm ? 0 : 22],
    uFlash: meter.value.flash,
    uGlint: meter.value.glint,
    uA: a,
    uB: b,
    uTrack: trackColor,
  }));
  const sparks = useDerivedValue(() =>
    drawMeterParticles(meter.value, size.width, size.height, b),
  );
  const fade = useDerivedValue(() => meterEdgeFade(size.width, size.height));
  return (
    <Surface layout={layout} style={style} onLayout={onLayout}>
      <Canvas style={StyleSheet.absoluteFill}>
        <Group layer={<Paint />}>
          <Fill>
            <Shader source={compile(meterShader)} uniforms={uniforms} />
          </Fill>
          <Picture picture={sparks} />
          <Picture picture={fade} />
        </Group>
      </Canvas>
    </Surface>
  );
});

// The same concave shoulders, slanted sides and continuous corners as NotchCanvasView.
function drawTab(
  path: SkPathBuilder,
  cx: number,
  width: number,
  depth: number,
  edge: number,
  sign: number,
  round = 9,
) {
  "worklet";
  const half = width / 2;
  if (half < 1 || depth < 0.5) return;
  const shoulder = Math.min(14, depth * 0.85),
    slant = Math.min(depth * 0.32, half * 0.3),
    corner = Math.min(round, depth * 0.45, half * 0.4);
  const ax = cx - half,
    tx = ax + slant,
    ty = edge + sign * depth,
    f = Math.min(0.45, shoulder / depth),
    px = ax + slant * f,
    py = edge + sign * depth * f,
    qx = tx - (slant * corner) / depth,
    qy = ty - sign * corner;
  path.lineTo(ax - shoulder, edge);
  path.quadTo(ax, edge, px, py);
  path.lineTo(qx, qy);
  path.quadTo(tx, ty, tx + corner, ty);
  path.lineTo(2 * cx - tx - corner, ty);
  path.quadTo(2 * cx - tx, ty, 2 * cx - qx, qy);
  path.lineTo(2 * cx - px, py);
  path.quadTo(2 * cx - ax, edge, 2 * cx - ax + shoulder, edge);
}
function corner(
  path: SkPathBuilder,
  x0: number,
  y0: number,
  cx: number,
  cy: number,
  x1: number,
  y1: number,
) {
  "worklet";
  path.cubicTo(
    x0 + (cx - x0) * 0.55,
    y0 + (cy - y0) * 0.55,
    x1 + (cx - x1) * 0.55,
    y1 + (cy - y1) * 0.55,
    x1,
    y1,
  );
}
export function NotchView({
  layout,
  style,
  shape,
  edge = 20,
  notchWidth = 150,
  notchDepth = 30,
  center = -1,
  radius = 22,
  glow = 0.6,
  tint = "#2EA8FF",
  fillTop = "#0F2435",
  fillBottom = "#0A1824",
  stroke = "#1B3E57",
  shimmer = false,
}: FXProps & {
  shape: "bar" | "panel";
  edge?: number;
  notchWidth?: number;
  notchDepth?: number;
  center?: number;
  radius?: number;
  glow?: number;
  tint?: string;
  fillTop?: string;
  fillBottom?: string;
  stroke?: string;
  shimmer?: boolean;
}) {
  const { size, onLayout } = useSize(layout),
    nw = useSharedValue(notchWidth),
    nd = useSharedValue(notchDepth),
    nc = useSharedValue(center < 0 ? size.width / 2 : center),
    clock = useEffectClock(shimmer),
    calm = useReducedMotion();
  useEffect(() => {
    const config = { stiffness: 260, damping: 25 };
    nw.value = calm ? notchWidth : withSpring(notchWidth, config);
    nd.value = calm ? notchDepth : withSpring(notchDepth, config);
    nc.value = calm
      ? center < 0
        ? size.width / 2
        : center
      : withSpring(center < 0 ? size.width / 2 : center, {
          stiffness: 220,
          damping: 24,
        });
  }, [center, size.width, notchWidth, notchDepth, nw, nd, nc, calm]);
  const notchCenter = useDerivedValue(() => {
    if (shape === "bar") return nc.value;
    const L = 0.75,
      R = size.width - 0.75;
    const r = Math.min(radius, (R - L) / 2, (size.height - 0.75 - edge) / 2);
    return R - L < 2 * r + nw.value + 28
      ? size.width / 2
      : Math.max(
          L + r + nw.value / 2 + 14,
          Math.min(R - r - nw.value / 2 - 14, nc.value),
        );
  });
  const path = useDerivedValue(() => {
    const w = size.width,
      h = size.height,
      depth = nd.value,
      width = nw.value,
      p = Skia.PathBuilder.Make();
    if (shape === "bar") {
      p.moveTo(-4, edge);
      drawTab(p, nc.value, width, depth, edge, 1, radius);
      p.lineTo(w + 4, edge);
      p.lineTo(w + 4, -4);
      p.lineTo(-4, -4);
      p.close();
      return p.detach();
    }
    const L = 0.75,
      R = w - 0.75,
      T = edge,
      B = h - 0.75,
      r = Math.min(radius, (R - L) / 2, (B - T) / 2);
    const cx = notchCenter.value;
    p.moveTo(L, B - r);
    p.lineTo(L, T + r);
    corner(p, L, T + r, L, T, L + r, T);
    drawTab(p, cx, width, depth, T, -1);
    p.lineTo(R - r, T);
    corner(p, R - r, T, R, T, R, T + r);
    p.lineTo(R, B - r);
    corner(p, R, B - r, R, B, R - r, B);
    p.lineTo(L + r, B);
    corner(p, L + r, B, L, B, L, B - r);
    p.close();
    return p.detach();
  });
  const light = useDerivedValue(() =>
    vec(
      notchCenter.value +
        Math.sin(clock.value * 0.7) * Math.max(nw.value, 60) * 0.4,
      shape === "bar" ? edge + nd.value : edge - nd.value * 0.5,
    ),
  );
  const gradientStart = useDerivedValue(() =>
    vec(0, shape === "bar" ? 0 : edge - nd.value),
  );
  const gradientEnd = useDerivedValue(() =>
    vec(0, shape === "bar" ? edge + nd.value : size.height - 0.75),
  );
  const lightRadius = useDerivedValue(() => Math.max(nw.value * 1.25, 110));
  const tintColor = rgba(tint);
  const lightColors = [
    new Float32Array([
      tintColor[0] + (1 - tintColor[0]) * 0.55,
      tintColor[1] + (1 - tintColor[1]) * 0.55,
      tintColor[2] + (1 - tintColor[2]) * 0.55,
      1,
    ]),
    new Float32Array([tintColor[0], tintColor[1], tintColor[2], 0.75]),
    new Float32Array([tintColor[0], tintColor[1], tintColor[2], 0]),
  ];
  return (
    <Surface layout={layout} style={style} onLayout={onLayout}>
      <Canvas style={StyleSheet.absoluteFill}>
        <Path path={path}>
          <LinearGradient
            start={gradientStart}
            end={gradientEnd}
            colors={
              shape === "bar"
                ? [fillTop + "00", fillTop, fillBottom]
                : [fillTop, fillBottom]
            }
            positions={shape === "bar" ? [0, 0.5, 1] : [0, 1]}
          />
        </Path>
        <Path path={path} color={stroke} style="stroke" strokeWidth={1} />
        {glow > 0.01 && (
          <Path
            path={path}
            style="stroke"
            strokeWidth={5}
            opacity={glow * 0.8}
            blendMode="plus"
          >
            <RadialGradient
              c={light}
              r={lightRadius}
              colors={lightColors}
              positions={[0, 0.45, 1]}
            />
            <BlurMask blur={6} style="normal" />
          </Path>
        )}
        <Path
          path={path}
          style="stroke"
          strokeWidth={1.3}
          opacity={Math.min(glow * 2.2, 1)}
        >
          <RadialGradient
            c={light}
            r={lightRadius}
            colors={lightColors}
            positions={[0, 0.45, 1]}
          />
        </Path>
      </Canvas>
    </Surface>
  );
}

export { MagicView, type NativeMagicView } from "./MagicView";

const AnimatedExpoBlur = Animated.createAnimatedComponent(ExpoBlur);
export function BlurView({ layout, amount }: FXProps & { amount: number }) {
  const current = useSharedValue(0),
    target = useSharedValue(amount);
  useEffect(() => {
    target.value = amount;
  }, [amount, target]);
  useFrameCallback((frame) => {
    const dt = Math.min((frame.timeSincePreviousFrame ?? 16.67) / 1000, 1 / 24);
    const difference = current.value - target.value;
    if (Math.abs(difference) > 0.002)
      current.value =
        target.value +
        difference * Math.exp(-(target.value > current.value ? 5.5 : 7) * dt);
    else if (current.value !== target.value) current.value = target.value;
  });
  // Expo uses the same dark UIVisualEffectView animator fraction as BlurHostView.
  const props = useAnimatedProps(() => ({
    intensity: Math.max(0.001, Math.min(0.999, current.value)) * 100,
  }));
  const visibility = useAnimatedStyle(() => ({
    opacity: current.value < 0.002 ? 0 : 1,
  }));
  return (
    <Animated.View pointerEvents="none" style={[layout, visibility]}>
      <AnimatedExpoBlur
        tint="dark"
        animatedProps={props}
        style={StyleSheet.absoluteFill}
      />
    </Animated.View>
  );
}
