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
  useState,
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
  type LayoutChangeEvent,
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
} from "react-native-reanimated";
import { RpgGradient } from "./gradient";
import { pointRound, intrinsicPointSize } from "./pointGrid";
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
  roundPosition?: boolean;
  onLayout?: (event: LayoutChangeEvent) => void;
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
    onLayout,
  },
  ref,
) {
  const calm = useReducedMotion();
  const motionDuration = motionScope?.duration ?? 560;
  const motionDamping = motionScope?.dampingRatio ?? 0.86;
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
            // Reanimated 4 uses perceptual duration; actual settling time is 1.5x.
            duration: config.duration / 1.5,
            dampingRatio: config.dampingRatio,
          }),
        )
      : value;
  };
  useImperativeHandle(ref, () => ({
    get opacity() {
      return alpha.get();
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
    const cfg = { duration: motionDuration / 1.5, dampingRatio: motionDamping };
    ps.value = calm ? (style?.scale ?? 1) : withSpring(style?.scale ?? 1, cfg);
    px.value = calm
      ? (style?.translateX ?? 0)
      : withSpring(style?.translateX ?? 0, cfg);
    py.value = calm
      ? (style?.translateY ?? 0)
      : withSpring(style?.translateY ?? 0, cfg);
    pa.value = calm
      ? (style?.opacity ?? 1)
      : withSpring(style?.opacity ?? 1, cfg);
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
    motionDuration,
    motionDamping,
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
      onLayout={onLayout}
      disabled={disabled}
      accessibilityRole={onPress ? "button" : undefined}
      testID={testID}
      pointerEvents={isUserInteractionEnabled ? "auto" : "none"}
      collapsable={false}
      layout={
        calm
          ? undefined
          : LinearTransition.springify()
              .duration(motionDuration / 1.5)
              .dampingRatio(motionDamping)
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
        <RpgGradient
          gradient={gradient}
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
const PointPositionView = forwardRef<ViewRef, ViewProps>(
  function PointPositionView(props, ref) {
    const [offset, setOffset] = useState({ x: 0, y: 0 });
    return (
      <AnimatedRpgView
        {...props}
        ref={ref}
        style={{
          ...props.style,
          translateX: (props.style?.translateX ?? 0) + offset.x,
          translateY: (props.style?.translateY ?? 0) + offset.y,
        }}
        onLayout={(event) => {
          props.onLayout?.(event);
          const { x, y } = event.nativeEvent.layout;
          const next = { x: pointRound(x) - x, y: pointRound(y) - y };
          if (
            Math.abs(next.x - offset.x) > 0.0001 ||
            Math.abs(next.y - offset.y) > 0.0001
          )
            setOffset(next);
        }}
      />
    );
  },
);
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
    if (props.roundPosition) return <PointPositionView {...props} ref={ref} />;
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
          <RpgGradient
            gradient={gradient}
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
type TextMetrics = { width: number; height: number; rawHeight: number };
const textMetrics = new Map<string, TextMetrics>();
export function Text(props: TextProps) {
  const key =
    String(props.font ?? "RpgRegular") +
    "|" +
    (props.fontSize ?? 16) +
    "|" +
    (props.numberOfLines ?? 0) +
    "|" +
    String(props.children);
  return <PointText key={key} {...props} metricKey={key} />;
}
function PointText({
  children,
  fontSize = 16,
  font,
  color,
  layout,
  textAlign,
  numberOfLines,
  style,
  metricKey,
}: TextProps & { metricKey: string }) {
  const [metrics, setMetrics] = useState<TextMetrics | null>(
    () => textMetrics.get(metricKey) ?? null,
  );
  const [position, setPosition] = useState({ x: 0, y: 0 });
  const autoWidth =
    layout?.width === undefined &&
    layout?.left === undefined &&
    layout?.right === undefined;
  const autoHeight =
    layout?.height === undefined &&
    layout?.top === undefined &&
    layout?.bottom === undefined;
  const measuredStyle: TextStyle = {};
  if (metrics) {
    if (autoWidth) {
      measuredStyle.width = metrics.width;
      measuredStyle.maxWidth = "100%";
    }
    if (autoHeight) {
      measuredStyle.height = metrics.height;
      measuredStyle.paddingTop = (metrics.height - metrics.rawHeight) / 2;
    }
  }
  return (
    <RNText
      accessible={style?.opacity !== 0}
      allowFontScaling={false}
      ellipsizeMode="tail"
      numberOfLines={numberOfLines}
      onTextLayout={
        autoWidth || autoHeight
          ? (event) => {
              const lines = event.nativeEvent.lines;
              if (!lines.length) return;
              const rawHeight =
                lines[lines.length - 1].y +
                lines[lines.length - 1].height -
                lines[0].y;
              const size = intrinsicPointSize(
                Math.max(...lines.map((line) => line.width)),
                rawHeight,
              );
              const next = { ...size, rawHeight };
              if (
                !metrics ||
                next.width !== metrics.width ||
                next.height !== metrics.height ||
                Math.abs(next.rawHeight - metrics.rawHeight) > 0.0001
              ) {
                textMetrics.set(metricKey, next);
                setMetrics(next);
              }
            }
          : undefined
      }
      onLayout={(event) => {
        const { x, y } = event.nativeEvent.layout;
        const next = { x: pointRound(x) - x, y: pointRound(y) - y };
        if (
          Math.abs(next.x - position.x) > 0.0001 ||
          Math.abs(next.y - position.y) > 0.0001
        )
          setPosition(next);
      }}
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
        measuredStyle,
        style,
        {
          transform: [
            ...(Array.isArray(style?.transform) ? style.transform : []),
            { translateX: position.x },
            { translateY: position.y },
          ],
        },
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
