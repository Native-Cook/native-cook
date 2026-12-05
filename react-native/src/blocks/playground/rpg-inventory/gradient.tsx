import { useState } from "react";
import { type ViewStyle } from "react-native";
import { LinearGradient } from "expo-linear-gradient";
export type RpgGradientPoint = { x: number; y: number };
/** CAGradientLayer projects the unit-square coordinates before applying its bounds.
 * CoreGraphics/Expo project in physical points, so diagonal gradients need a
 * reciprocal-aspect vector to reproduce the reference at rectangular sizes.
 */
export function normalizedGradientEndpoints(
  width: number,
  height: number,
  start: RpgGradientPoint,
  end: RpgGradientPoint,
) {
  const dx = end.x - start.x,
    dy = end.y - start.y,
    length = dx * dx + dy * dy;
  if (width <= 0 || height <= 0 || !length) return { start, end };
  const physical = (dx * dx) / (width * width) + (dy * dy) / (height * height);
  return {
    start,
    end: {
      x: start.x + (dx * length) / (width * width * physical),
      y: start.y + (dy * length) / (height * height * physical),
    },
  };
}
export function RpgGradient({
  gradient,
  style,
}: {
  gradient: {
    colors: string[];
    locations?: number[];
    start?: RpgGradientPoint;
    end?: RpgGradientPoint;
  };
  style: ViewStyle;
}) {
  const [size, setSize] = useState({ width: 0, height: 0 });
  const start = gradient.start ?? { x: 0.5, y: 0 },
    end = gradient.end ?? { x: 0.5, y: 1 };
  const points = normalizedGradientEndpoints(
    size.width,
    size.height,
    start,
    end,
  );
  return (
    <LinearGradient
      pointerEvents="none"
      colors={gradient.colors as [string, string, ...string[]]}
      locations={
        gradient.locations as [number, number, ...number[]] | undefined
      }
      start={points.start}
      end={points.end}
      style={style}
      onLayout={(event) => {
        if (start.x === end.x || start.y === end.y) return;
        const { width, height } = event.nativeEvent.layout;
        if (width !== size.width || height !== size.height)
          setSize({ width, height });
      }}
    />
  );
}
