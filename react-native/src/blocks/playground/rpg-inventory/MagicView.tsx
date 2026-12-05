import { forwardRef, useEffect, useImperativeHandle, useState } from "react";
import {
  StyleSheet,
  View as RNView,
  useWindowDimensions,
  type LayoutChangeEvent,
  type ViewStyle,
} from "react-native";
import { Canvas, Picture } from "@shopify/react-native-skia";
import {
  useDerivedValue,
  useFrameCallback,
  useReducedMotion,
  useSharedValue,
} from "react-native-reanimated";
import { View, type NativeStyle } from "./native";
import { drawMagic } from "./magicDrawing";
import {
  makeMagicState,
  stepMagic,
  type RpgMagicBurst,
} from "./magicParticles";
export interface NativeMagicView {
  tint: string;
  burstAt(x: number, y: number, power: number): void;
}
function rgba(hex: string) {
  const c = hex.replace("#", "");
  return [
    parseInt(c.slice(0, 2), 16) / 255,
    parseInt(c.slice(2, 4), 16) / 255,
    parseInt(c.slice(4, 6), 16) / 255,
    1,
  ];
}
/** Direct StageFX port; optional seed supports deterministic engine comparisons. */
export const MagicView = forwardRef<
  NativeMagicView,
  {
    layout?: ViewStyle;
    style?: NativeStyle;
    intensity?: number;
    dust?: number;
    tint?: string;
    rays?: number;
    sparkle?: number;
    originX?: number;
    originY?: number;
    reach?: number;
    seed?: number;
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
    seed,
  },
  ref,
) {
  const [size, setSize] = useState({
    width: typeof layout?.width === "number" ? layout.width : 1,
    height: typeof layout?.height === "number" ? layout.height : 1,
  });
  const [initialSeed] = useState(
    () => seed ?? Math.floor(Math.random() * 4294967296),
  );
  const screen = useWindowDimensions(),
    calm = useReducedMotion();
  const target = useSharedValue(rgba(tint)),
    requests = useSharedValue<RpgMagicBurst[]>([]),
    state = useSharedValue(makeMagicState(rgba(tint), initialSeed));
  useEffect(() => {
    target.value = rgba(tint);
  }, [tint, target]);
  useImperativeHandle(
    ref,
    () => ({
      get tint() {
        return tint;
      },
      set tint(value) {
        target.set(rgba(value));
      },
      burstAt(x, y, power) {
        if (!calm) requests.set([...requests.get(), { x, y, power }]);
      },
    }),
    [tint, target, requests, calm],
  );
  useFrameCallback((frame) => {
    const current = state.value;
    const fading =
      Math.abs(current.color[0] - target.value[0]) +
        Math.abs(current.color[1] - target.value[1]) +
        Math.abs(current.color[2] - target.value[2]) >
      0.004;
    const easing = Math.abs(current.intensity - intensity) > 0.003;
    if (
      !fading &&
      !easing &&
      !current.sparks.length &&
      !current.rings.length &&
      !requests.value.length &&
      (calm || (!intensity && dust <= 0.01))
    )
      return;
    const bursts = requests.value;
    if (bursts.length) requests.set([]);
    state.value = stepMagic(
      current,
      {
        width: size.width,
        height: size.height,
        originX,
        originY,
        reach,
        intensity,
        dust,
        sparkle,
        color: target.value,
        calm,
      },
      (frame.timeSincePreviousFrame ?? 16.67) / 1000,
      bursts,
    );
  });
  const picture = useDerivedValue(() =>
    drawMagic(
      state.value,
      size.width,
      size.height,
      originX,
      originY,
      reach,
      rays,
      calm,
      size.width < screen.width - 1 || size.height < screen.height - 1,
    ),
  );
  const onLayout = (event: LayoutChangeEvent) => {
    const { width, height } = event.nativeEvent.layout;
    if (width !== size.width || height !== size.height)
      setSize({ width, height });
  };
  return (
    <View layout={layout} style={style} isUserInteractionEnabled={false}>
      <RNView
        pointerEvents="none"
        onLayout={onLayout}
        style={StyleSheet.absoluteFill}
      >
        <Canvas style={StyleSheet.absoluteFill}>
          <Picture picture={picture} />
        </Canvas>
      </RNView>
    </View>
  );
});
