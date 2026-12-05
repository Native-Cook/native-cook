import {
  useCallback,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
} from "react";
import {
  animatePresentation,
  Text,
  View,
  type FontAsset,
  type ViewProps,
  type ViewRef,
} from "./native";
import { AccessibilityInfo } from "react-native";

let calm = false;
AccessibilityInfo.isReduceMotionEnabled().then((value) => {
  calm = value;
});
AccessibilityInfo.addEventListener("reduceMotionChanged", (value) => {
  calm = value;
});
export const reduceMotion = () => calm;

// Only animate the presentation; final layout and hit targets remain stable.
export function Reveal({
  children,
  layout,
  style,
  identity,
  x = 0,
  y = 8,
  scale = 0.985,
  delay = 0,
  interaction = true,
  instant = false,
  roundPosition = false,
}: {
  children?: ReactNode;
  layout?: ViewProps["layout"];
  style?: ViewProps["style"];
  identity?: string | number;
  x?: number;
  y?: number;
  scale?: number;
  delay?: number;
  interaction?: boolean;
  /** Skip the entrance: the content simply appears. */
  instant?: boolean;
  roundPosition?: boolean;
}) {
  const ref = useRef<ViewRef>(null);
  useLayoutEffect(() => {
    const v = ref.current;
    if (!v || reduceMotion() || instant) return;
    v.opacity = 0.25;
    v.setTranslation(x, y, 0);
    v.setScale(scale, scale, 1);
    const a = v.animateSpring(0.34, 0.88, () => {
      v.opacity = 1;
      v.setTranslation(0, 0, 0);
      v.setScale(1, 1, 1);
    });
    a.startAnimation(delay);
    return () => a.stopAnimation(true);
  }, [identity, x, y, scale, delay, instant]);
  return (
    <View
      ref={ref}
      roundPosition={roundPosition}
      layout={layout}
      style={style}
      isUserInteractionEnabled={interaction}
    >
      {children}
    </View>
  );
}

export function useLayoutProgress(open: boolean) {
  const [progress, setProgress] = useState(open ? 1 : 0),
    current = useRef(progress);
  useLayoutEffect(() => {
    const target = open ? 1 : 0,
      from = current.current;
    if (target === from) return;
    const update = (p: number) => {
      current.current = p;
      setProgress(p);
    };
    if (reduceMotion()) {
      update(target);
      return;
    }
    let frame = 0;
    const start = performance.now(),
      duration = 200 * Math.abs(target - from);
    const tick = () => {
      const t = Math.min(1, (performance.now() - start) / duration);
      update(t === 1 ? target : target + (from - target) * Math.pow(1 - t, 3));
      if (t < 1) frame = requestAnimationFrame(tick);
    };
    frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }, [open]);
  return progress;
}

// Spring presets shared by every custom motion: [duration (s), damping ratio].
export const springs = {
  snappy: [0.3, 0.9],
  smooth: [0.56, 0.86],
  bouncy: [0.46, 0.74],
} as const;
export type Spring = keyof typeof springs;

// Commits a React update inside a UIKit spring. Starlight lays the tree out
// synchronously during the commit, so every frame that changes is interpolated
// by the platform — including frames that React computed, not just transforms.
export function useAnimateLayout() {
  return useCallback(
    (update: () => void, _spring: Spring = "smooth", delay = 0) => {
      const run = () => {
        if (reduceMotion()) update();
        else {
          const [duration, damping] = springs[_spring];
          animatePresentation(update, duration, damping);
        }
      };
      if (delay && !reduceMotion()) setTimeout(run, delay * 1000);
      else run();
    },
    [],
  );
}

// Rolling digits. Each digit is a column 0–9 clipped to one line; changing the
// value moves the column, so the motion comes from the surrounding spring.
export function Odometer({
  value,
  size,
  color,
  font,
}: {
  value: string;
  size: number;
  color: string;
  font?: FontAsset;
}) {
  const line = Math.round(size * 1.28),
    digit = Math.round(size * 0.62);
  const chars = value.split("");
  return (
    <View layout={{ flexDirection: "row", height: line }}>
      {chars.map((c, i) => {
        const key = chars.length - i;
        const n = c.charCodeAt(0) - 48;
        if (n < 0 || n > 9)
          return (
            <Text
              key={"s" + key + c}
              fontSize={size}
              font={font}
              color={color}
              layout={{ height: line }}
            >
              {c}
            </Text>
          );
        return (
          <View
            key={"d" + key}
            layout={{ width: digit, height: line, overflow: "hidden" }}
          >
            <View
              layout={{ position: "absolute", top: 0, left: 0, width: digit }}
              style={{ translateY: -n * line }}
            >
              {Array.from({ length: 10 }, (_, d) => (
                <Text
                  key={d}
                  fontSize={size}
                  font={font}
                  color={color}
                  textAlign="center"
                  layout={{ height: line, width: digit }}
                  // Only the shown digit stays opaque: the roll reads as a soft slot
                  // reel, and the hidden digits stay out of VoiceOver.
                  style={{ opacity: d === n ? 1 : 0 }}
                >
                  {String(d)}
                </Text>
              ))}
            </View>
          </View>
        );
      })}
    </View>
  );
}
