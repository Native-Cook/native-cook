/** Block-local translation of the original renderer's layout and imperative motion.
 * The original screen geometry remains in points; Reanimated owns presentation.
 */
import React, {
  forwardRef,
  useEffect,
  useImperativeHandle,
  useLayoutEffect,
  useMemo,
  useRef,
  type ReactNode,
} from "react";
import {
  Image as RNImage,
  View as RNView,
  StyleSheet,
  PanResponder,
  Pressable,
  Text as RNText,
  useWindowDimensions,
  type TextStyle,
  type ViewStyle,
  type ImageStyle,
  type ImageSourcePropType,
} from "react-native";
import Animated, {
  LinearTransition,
  useReducedMotion,
  useAnimatedStyle,
  useSharedValue,
  withDelay,
  withSpring,
  withTiming,
} from "react-native-reanimated";
import { LinearGradient } from "expo-linear-gradient";
export { useSafeAreaInsets } from "react-native-safe-area-context";
let motionScope: {
  duration: number;
  dampingRatio: number;
  delay: number;
} | null = null;
export function animatePresentation(
  update: () => void,
  duration: number,
  dampingRatio: number,
) {
  motionScope = { duration: duration * 1000, dampingRatio, delay: 0 };
  update();
  // React commits refs before the next event-loop turn. Those ref updates participate
  // in the same spring; subsequent finger moves remain immediate.
  setTimeout(() => {
    motionScope = null;
  }, 0);
}
export type FontAsset = string | number;
type Gradient = {
  type: "linear-gradient";
  colors: string[];
  locations?: number[];
  start?: { x: number; y: number };
  end?: { x: number; y: number };
};
export type NativeStyle = Omit<ViewStyle, "boxShadow" | "opacity"> & {
  opacity?: number;
  background?: string | Gradient;
  cornerRadius?: number;
  scale?: number;
  translateX?: number;
  translateY?: number;
  boxShadow?: {
    offsetX: number;
    offsetY: number;
    blurRadius: number;
    color: string;
  }[];
};
export interface ViewRef {
  opacity: number;
  setScale(x: number, y: number, z?: number): void;
  setTranslation(x: number, y: number, z?: number): void;
  animateSpring(
    duration: number,
    damping: number,
    update: () => void,
  ): {
    startAnimation(delay?: number): void;
    stopAnimation(finish?: boolean): void;
  };
}
const AnimatedPressable = Animated.createAnimatedComponent(Pressable);
export type ViewProps = {
  animateLayout?: boolean;
  onPress?: () => void;
  disabled?: boolean;
  children?: ReactNode;
  layout?: ViewStyle;
  style?: NativeStyle;
  isUserInteractionEnabled?: boolean;
  gestureRecognizers?: () => PanGestureRecognizer[];
  testID?: string;
};
export enum GestureRecognizerState {
  Began,
  Changed,
  Ended,
  Cancelled,
}
export class PanGestureRecognizer {
  onPan?: (g: {
    state: GestureRecognizerState;
    translation: (v: ViewRef) => { x: number; y: number };
    velocity: (v: ViewRef) => { x: number; y: number };
  }) => void;
}
export class TapGestureRecognizer extends PanGestureRecognizer {
  onTap?: () => void;
}
const AnimatedRpgView = forwardRef<ViewRef, ViewProps>(function AnimatedRpgView(
  {
    children,
    layout,
    style,
    isUserInteractionEnabled = true,
    gestureRecognizers,
    testID,
    onPress,
    disabled,
  },
  ref,
) {
  const calm = useReducedMotion();
  const sx = useSharedValue(1),
    sy = useSharedValue(1),
    tx = useSharedValue(0),
    ty = useSharedValue(0),
    alpha = useSharedValue(1);
  const ps = useSharedValue(style?.scale ?? 1),
    px = useSharedValue(style?.translateX ?? 0),
    py = useSharedValue(style?.translateY ?? 0),
    pa = useSharedValue(style?.opacity ?? 1);
  const spring = useRef<{
    duration: number;
    dampingRatio: number;
    delay: number;
  } | null>(null);
  const animate = (value: number) => {
    const config = spring.current ?? motionScope;
    return !calm && config
      ? withDelay(
          config.delay,
          withSpring(value, {
            duration: config.duration,
            dampingRatio: config.dampingRatio,
          }),
        )
      : value;
  };
  useImperativeHandle(ref, () => ({
    get opacity() {
      return alpha.value;
    },
    set opacity(n) {
      alpha.value = animate(n);
    },
    setScale(x, y) {
      sx.value = animate(x);
      sy.value = animate(y);
    },
    setTranslation(x, y) {
      tx.value = animate(x);
      ty.value = animate(y);
    },
    animateSpring(duration, damping, update) {
      return {
        startAnimation(delay = 0) {
          spring.current = {
            duration: duration * 1000,
            dampingRatio: damping,
            delay: delay * 1000,
          };
          update();
          spring.current = null;
        },
        stopAnimation() {},
      };
    },
  }));
  useEffect(() => {
    const cfg = { duration: 560, dampingRatio: 0.86 };
    ps.value = calm ? (style?.scale ?? 1) : withSpring(style?.scale ?? 1, cfg);
    px.value = calm
      ? (style?.translateX ?? 0)
      : withSpring(style?.translateX ?? 0, cfg);
    py.value = calm
      ? (style?.translateY ?? 0)
      : withSpring(style?.translateY ?? 0, cfg);
    pa.value = calm
      ? (style?.opacity ?? 1)
      : withTiming(style?.opacity ?? 1, { duration: 300 });
  }, [
    style?.scale,
    style?.translateX,
    style?.translateY,
    style?.opacity,
    ps,
    px,
    py,
    pa,
    calm,
  ]);
  const a = useAnimatedStyle(() => ({
    opacity: alpha.value * pa.value,
    transform: [
      { translateX: tx.value + px.value },
      { translateY: ty.value + py.value },
      { scaleX: sx.value * ps.value },
      { scaleY: sy.value * ps.value },
    ],
  }));
  const gestures = useRef(gestureRecognizers);
  useLayoutEffect(() => {
    gestures.current = gestureRecognizers;
  }, [gestureRecognizers]);
  const recognizers = useRef<PanGestureRecognizer[]>([]);
  const responder = useMemo(() => {
    const emit = (
      state: GestureRecognizerState,
      g: { dx: number; dy: number; vx: number; vy: number },
    ) =>
      recognizers.current.forEach((r) =>
        r.onPan?.({
          state,
          translation: () => ({ x: g.dx, y: g.dy }),
          velocity: () => ({ x: g.vx * 1000, y: g.vy * 1000 }),
        }),
      );
    // PanResponder retains these event callbacks; it never reads refs during render.
    // eslint-disable-next-line react-hooks/refs
    return PanResponder.create({
      onStartShouldSetPanResponder: () => {
        recognizers.current = gestures.current?.() ?? [];
        return recognizers.current.some(
          (r) => r instanceof TapGestureRecognizer,
        );
      },
      onMoveShouldSetPanResponder: (_, g) => {
        recognizers.current = gestures.current?.() ?? [];
        return (
          recognizers.current.length > 0 &&
          Math.abs(g.dx) > 5 &&
          Math.abs(g.dx) > Math.abs(g.dy)
        );
      },
      onPanResponderGrant: (_, g) => emit(GestureRecognizerState.Began, g),
      onPanResponderMove: (_, g) => emit(GestureRecognizerState.Changed, g),
      onPanResponderRelease: (_, g) => {
        if (Math.abs(g.dx) < 8 && Math.abs(g.dy) < 8)
          recognizers.current.forEach((r) => {
            if (r instanceof TapGestureRecognizer) r.onTap?.();
          });
        emit(GestureRecognizerState.Ended, g);
      },
      onPanResponderTerminate: (_, g) =>
        emit(GestureRecognizerState.Cancelled, g),
    });
  }, []);
  const {
    background,
    cornerRadius,
    scale,
    translateX,
    translateY,
    opacity,
    boxShadow,
    ...rest
  } = style ?? {};
  void scale;
  void translateX;
  void translateY;
  void opacity;
  const gradient = typeof background === "object" ? background : null;
  const Component = onPress ? AnimatedPressable : Animated.View;
  return (
    <Component
      onPress={onPress}
      disabled={disabled}
      accessibilityRole={onPress ? "button" : undefined}
      testID={testID}
      pointerEvents={isUserInteractionEnabled ? "auto" : "none"}
      collapsable={false}
      layout={
        calm
          ? undefined
          : LinearTransition.springify().duration(560).dampingRatio(0.86)
      }
      {...(gestureRecognizers ? responder.panHandlers : {})}
      style={[
        layout,
        rest,
        {
          borderRadius: cornerRadius ?? rest.borderRadius,
          backgroundColor:
            typeof background === "string" ? background : rest.backgroundColor,
          boxShadow,
        },
        a,
      ]}
    >
      {gradient && (
        <LinearGradient
          pointerEvents="none"
          colors={gradient.colors as [string, string, ...string[]]}
          locations={
            gradient.locations as [number, number, ...number[]] | undefined
          }
          start={gradient.start}
          end={gradient.end}
          style={{
            position: "absolute",
            left: 0,
            right: 0,
            top: 0,
            bottom: 0,
            borderRadius: cornerRadius ?? rest.borderRadius,
          }}
        />
      )}
      {children}
    </Component>
  );
});
// Static containers do not allocate shared values or register layout transitions.
// Modal content contains many small labels; only presentation layers need animation.
export const View = forwardRef<ViewRef, ViewProps>(
  function RpgView(props, ref) {
    const {
      style,
      layout,
      children,
      isUserInteractionEnabled = true,
      testID,
    } = props;
    if (
      ref ||
      props.onPress ||
      props.gestureRecognizers ||
      props.animateLayout ||
      style?.scale !== undefined ||
      style?.translateX !== undefined ||
      style?.translateY !== undefined ||
      style?.opacity !== undefined
    ) {
      return <AnimatedRpgView {...props} ref={ref} />;
    }
    const { background, cornerRadius, boxShadow, ...rest } = style ?? {};
    const gradient = typeof background === "object" ? background : null;
    return (
      <RNView
        testID={testID}
        pointerEvents={isUserInteractionEnabled ? "auto" : "none"}
        style={[
          layout,
          rest,
          {
            borderRadius: cornerRadius ?? rest.borderRadius,
            backgroundColor:
              typeof background === "string"
                ? background
                : rest.backgroundColor,
            boxShadow,
          },
        ]}
      >
        {gradient && (
          <LinearGradient
            pointerEvents="none"
            colors={gradient.colors as [string, string, ...string[]]}
            locations={
              gradient.locations as [number, number, ...number[]] | undefined
            }
            start={gradient.start}
            end={gradient.end}
            style={{
              ...StyleSheet.absoluteFill,
              borderRadius: cornerRadius ?? rest.borderRadius,
            }}
          />
        )}
        {children}
      </RNView>
    );
  },
);
export type TextProps = {
  children?: ReactNode;
  fontSize?: number;
  font?: FontAsset;
  color?: string;
  layout?: ViewStyle;
  textAlign?: TextStyle["textAlign"];
  numberOfLines?: number;
  style?: TextStyle;
};
export function Text({
  children,
  fontSize = 16,
  font,
  color,
  layout,
  textAlign,
  numberOfLines,
  style,
}: TextProps) {
  return (
    <RNText
      accessible={style?.opacity !== 0}
      numberOfLines={numberOfLines}
      style={[
        layout as TextStyle,
        {
          fontSize,
          fontFamily:
            font === undefined
              ? "RpgRegular"
              : typeof font === "string"
                ? font
                : "RpgRegular",
          color,
          textAlign,
          includeFontPadding: false,
        },
        style,
      ]}
    >
      {children}
    </RNText>
  );
}
export function Image({
  image,
  layout,
  resizeMode = "contain",
  style,
}: {
  image: ImageSourcePropType;
  layout?: ViewStyle;
  resizeMode?: "cover" | "contain";
  style?: NativeStyle;
}) {
  return (
    <RNImage
      source={image}
      resizeMode={resizeMode}
      style={[layout as ImageStyle, style as ImageStyle]}
    />
  );
}
export function useRootContext() {
  const frame = useWindowDimensions();
  return useMemo(
    () => ({
      view: { getFrame: () => frame },
      addOnSizeChangedListener: () => ({ remove() {} }),
    }),
    [frame],
  );
}
