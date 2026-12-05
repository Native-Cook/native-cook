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
  Fill,
  Group,
  Image,
  ImageShader,
  LinearGradient,
  Path,
  RadialGradient,
  Shader,
  Skia,
  useImage,
  vec,
  type SkRuntimeEffect,
  type SkPathBuilder,
} from "@shopify/react-native-skia";
import {
  useDerivedValue,
  useFrameCallback,
  useReducedMotion,
  useSharedValue,
  withSpring,
  withTiming,
} from "react-native-reanimated";
import { View, type NativeStyle } from "./native";
import { bottleMeta } from "./bottleMeta";
import { sources, type Bottle } from "./potions";
import {
  liquidShader,
  potionAuraShader,
  hazeShader,
  sheenShader,
  glowShader,
  sealShader,
  meterShader,
  noise,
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
    glow = 0.45,
    aura = 0.6,
    animating = true,
  },
  ref,
) {
  const { size, onLayout } = useSize(layout),
    b = bottleMeta[kind];
  const glass = useImage(sources[kind][0]),
    mask = useImage(sources[kind][1]);
  const calm = useReducedMotion(),
    clock = useEffectClock(animating);
  const velocity = useSharedValue(0),
    kick = useSharedValue(0);
  const physics = useSharedValue({
    tilt: 0,
    speed: 0,
    lastVelocity: 0,
    waves: Array<number>(36).fill(0),
    speeds: Array<number>(36).fill(0),
  });
  useImperativeHandle(
    ref,
    () => ({
      get velocity() {
        return velocity.value;
      },
      set velocity(n) {
        velocity.value = n;
      },
      slosh(force) {
        if (!calm) kick.value += force;
      },
    }),
    [calm, kick, velocity],
  );
  useFrameCallback((frame) => {
    if (calm) return;
    const old = physics.value;
    const dt = Math.min((frame.timeSincePreviousFrame ?? 16.67) / 1000, 1 / 30);
    if (
      !animating &&
      Math.abs(old.speed) + Math.abs(old.tilt) < 0.002 &&
      Math.abs(kick.value) < 0.002 &&
      velocity.value === 0
    )
      return;
    let tilt = old.tilt,
      speed = old.speed;
    const waves = old.waves.slice(),
      speeds = old.speeds.slice();
    const force = kick.value;
    kick.set(0);
    if (force) {
      speed += force;
      for (let i = 0; i < 36; i++) {
        const u = i / 35;
        speeds[i] +=
          force *
          46 *
          (Math.sin(u * Math.PI * 2) * 0.7 + Math.sin(u * Math.PI * 3) * 0.3);
      }
    }
    const acceleration = Math.max(
      -40000,
      Math.min(40000, (velocity.value - old.lastVelocity) / dt),
    );
    const omega = 2 * Math.PI * 1.45;
    speed +=
      (-omega * omega * tilt -
        2 * 0.11 * omega * speed +
        acceleration * 0.0021) *
      dt;
    tilt = Math.max(-0.62, Math.min(0.62, tilt + speed * dt));
    speeds[0] -= speed * 18 * dt * 30;
    speeds[35] += speed * 18 * dt * 30;
    const steps = Math.max(1, Math.ceil(dt * 240)),
      h = dt / steps;
    for (let step = 0; step < steps; step++) {
      const next = waves.slice();
      for (let i = 0; i < 36; i++) {
        const l = waves[Math.max(i - 1, 0)],
          r = waves[Math.min(i + 1, 35)];
        speeds[i] +=
          (900 * (l + r - 2 * waves[i]) - 26 * waves[i] - 3.2 * speeds[i]) * h;
        next[i] = Math.max(-60, Math.min(60, waves[i] + speeds[i] * h));
      }
      for (let i = 0; i < 36; i++) waves[i] = next[i];
    }
    physics.value = {
      tilt,
      speed,
      lastVelocity: velocity.value,
      waves,
      speeds,
    };
  });
  const fit = Math.min(size.width / 640, size.height / 768) * 0.9,
    ox = (size.width - 640 * fit) / 2,
    oy = (size.height - 768 * fit) / 2;
  const cx = (b.left + b.right) * 320,
    span = (b.right - b.left) * 640,
    base = (b.empty + (b.full - b.empty) * level) * 768;
  const color = rgba(tint),
    bottom = rgba(tintBase);
  const uniforms = useDerivedValue(() => ({
    uTime: clock.value,
    uTop: color,
    uBase: bottom,
    uSurf: [cx, base, Math.tan(physics.value.tilt), span],
    uFloor: [b.empty * 768, 0],
    uEnergy: [
      Math.min(
        1,
        Math.abs(physics.value.speed) * 0.5 +
          Math.abs(physics.value.tilt) * 1.5,
      ),
      0.37,
    ],
    uGlow: Math.min(glow + 0.35, 1.2),
    uTopY: b.top * 768,
    uMotion: animating && !calm ? 1 : 0,
    uWaves: physics.value.waves,
  }));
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
    uI: [aura, glow, clock.value, 0.37],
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
            <Group clip={{ x: 0, y: 0, width: 640, height: 768 }}>
              <Fill>
                <Shader source={compile(liquidShader)} uniforms={uniforms}>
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
    calm = useReducedMotion();
  useImperativeHandle(
    ref,
    () => ({
      flare() {
        if (!calm) {
          flare.value = 1;
          flare.value = withTiming(0, { duration: 850 });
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
    uI: [intensity, flare.value],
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
    clock = useEffectClock(true),
    fill = useSharedValue(value),
    flash = useSharedValue(0),
    calm = useReducedMotion();
  useEffect(() => {
    fill.value = calm
      ? value
      : withSpring(value, { stiffness: 70, damping: 15.5 });
  }, [value, calm, fill]);
  useImperativeHandle(
    ref,
    () => ({
      pulse() {
        flash.value = 1;
        flash.value = withTiming(0, { duration: 900 });
      },
    }),
    [flash],
  );
  const a = rgba(tint),
    b = rgba(tintEnd),
    trackColor = rgba(track);
  const uniforms = useDerivedValue(() => ({
    uSize: [size.width, size.height, PIXEL],
    uPad: 22,
    uTime: clock.value,
    uInset: 2,
    uFill: [fill.value, 0.3],
    uStripe: [18, 18],
    uFlash: flash.value,
    uGlint: calm ? -1 : (clock.value % 3.4) / 1.25,
    uA: a,
    uB: b,
    uTrack: trackColor,
  }));
  return (
    <Surface layout={layout} style={style} onLayout={onLayout}>
      <Canvas style={StyleSheet.absoluteFill}>
        <Fill>
          <Shader source={compile(meterShader)} uniforms={uniforms} />
        </Fill>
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
    let cx = Math.max(
      L + r + width / 2 + 14,
      Math.min(R - r - width / 2 - 14, nc.value),
    );
    if (R - L < 2 * r + width + 28) cx = w / 2;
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
      nc.value + Math.sin(clock.value * 0.7) * Math.max(nw.value, 60) * 0.4,
      shape === "bar" ? edge + nd.value : edge - nd.value * 0.5,
    ),
  );
  const end = shape === "bar" ? edge + notchDepth : size.height;
  return (
    <Surface layout={layout} style={style} onLayout={onLayout}>
      <Canvas style={StyleSheet.absoluteFill}>
        <Path path={path}>
          <LinearGradient
            start={vec(0, 0)}
            end={vec(0, end)}
            colors={
              shape === "bar"
                ? [fillTop + "00", fillTop, fillBottom]
                : [fillTop, fillBottom]
            }
            positions={shape === "bar" ? [0, 0.5, 1] : [0, 1]}
          />
        </Path>
        <Path path={path} color={stroke} style="stroke" strokeWidth={1} />
        <Path
          path={path}
          style="stroke"
          strokeWidth={1.3}
          opacity={Math.min(glow * 2.2, 1)}
        >
          <RadialGradient
            c={light}
            r={Math.max(notchWidth * 1.25, 110)}
            colors={["#BFE9FF", tint + "BF", tint + "00"]}
            positions={[0, 0.45, 1]}
          />
        </Path>
      </Canvas>
    </Surface>
  );
}

const magicSource = `uniform float2 size,origin;uniform float time,intensity,dust,reach,rays,sparkle;uniform float4 tint,burst;${noise}
float4 main(float2 pos){
 if(intensity<.001 && dust<.001 && (burst.z<0.0 || time-burst.z>1.15)) return float4(0.0);
 float2 q=(pos-origin)/max(reach,1.0);float r=length(q),ang=atan(q.y,q.x);
 float halo=exp(-r*r*2.1)*.18*intensity;
 float ray=pow(max(0.0,sin(ang*11.0+time*.17)),16.0)*exp(-r*2.8)*.13*intensity*rays;
 float dustLight=0.0;
 if(dust>.001) for(int i=0;i<22;i++){float fi=float(i);float2 seed=float2(nhash(float2(fi,1.3)),nhash(float2(fi,3.1)));float2 c=float2(seed.x*size.x+sin(time*.17+fi)*12.0,fract(seed.y-time*(.009+seed.x*.01))*size.y);float d=length(pos-c);dustLight+=exp(-d*d/(.8+seed.x*3.0))*(.25+.2*sin(time+fi))*dust;}
 float bloom=0.0;
 if(burst.z>=0.0){float age=max(0.0,time-burst.z);float fade=max(0.0,1.0-age/1.15);float2 delta=pos-burst.xy;float dist=length(delta);float ring=exp(-pow((dist-age*150.0)/2.0,2.0))*fade*fade*.5;
 for(int i=0;i<24;i++){float fi=float(i),a=fi*2.39996,v=70.0+nhash(float2(fi,2.0))*190.0;float2 c=burst.xy+float2(cos(a),sin(a))*v*age+float2(0.0,65.0*age*age);float2 d=pos-c;float sz=(1.0+nhash(float2(fi,8.0))*2.3)*fade;bloom+=exp(-dot(d,d)/max(sz*sz,.2))*fade*burst.w;}
 bloom+=ring*burst.w;}
 float a=clamp(halo+ray+dustLight+bloom,0.0,1.0);return float4(mix(tint.rgb,float3(1.0),min(bloom,.8))*a,a);
}`;
export interface NativeMagicView {
  tint: string;
  burstAt(x: number, y: number, power: number): void;
}
export const MagicView = forwardRef<
  NativeMagicView,
  FXProps & {
    intensity?: number;
    dust?: number;
    tint?: string;
    rays?: number;
    sparkle?: number;
    originX?: number;
    originY?: number;
    reach?: number;
  }
>(function MagicView(
  {
    layout,
    style,
    intensity = 0,
    dust = 0,
    tint = "#49C4FF",
    rays = 1,
    sparkle = 1,
    originX = 0.5,
    originY = 0.3,
    reach = 180,
  },
  ref,
) {
  const { size, onLayout } = useSize(layout),
    clock = useSharedValue(0),
    burst = useSharedValue([0, 0, -1, 0]),
    color = useSharedValue(rgba(tint)),
    calm = useReducedMotion();
  useFrameCallback((frame) => {
    if (
      !calm &&
      (intensity > 0 ||
        dust > 0 ||
        (burst.value[2] >= 0 && clock.value - burst.value[2] < 1.5))
    ) {
      clock.value += (frame.timeSincePreviousFrame ?? 0) / 1000;
    }
  });
  useEffect(() => {
    color.value = rgba(tint);
  }, [tint, color]);
  useImperativeHandle(
    ref,
    () => ({
      get tint() {
        return tint;
      },
      set tint(c) {
        color.value = rgba(c);
      },
      burstAt(x, y, power) {
        if (!calm) burst.value = [x, y, clock.value, power];
      },
    }),
    [color, burst, clock, calm, tint],
  );
  const uniforms = useDerivedValue(() => ({
    size: [size.width, size.height],
    origin: [originX * size.width, originY * size.height],
    time: clock.value,
    intensity,
    dust: calm ? 0 : dust,
    reach,
    rays,
    sparkle,
    tint: color.value,
    burst: burst.value,
  }));
  return (
    <Surface layout={layout} style={style} onLayout={onLayout}>
      <Canvas style={StyleSheet.absoluteFill}>
        <Fill>
          <Shader source={compile(magicSource)} uniforms={uniforms} />
        </Fill>
      </Canvas>
    </Surface>
  );
});
export function BlurView({ layout, amount }: FXProps & { amount: number }) {
  return (
    <RNView pointerEvents="none" style={[layout, { opacity: amount }]}>
      <ExpoBlur tint="dark" intensity={32} style={StyleSheet.absoluteFill} />
    </RNView>
  );
}
