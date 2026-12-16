import { Canvas, Group, Path, RoundedRect, Skia, interpolateColors } from '@shopify/react-native-skia';
import * as Haptics from 'expo-haptics';
import { StatusBar } from 'expo-status-bar';
import { useEffect, useState } from 'react';
import { Pressable, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, {
  Easing,
  ReduceMotion,
  type SharedValue,
  cancelAnimation,
  useAnimatedReaction,
  useAnimatedStyle,
  useDerivedValue,
  useFrameCallback,
  useSharedValue,
  withSpring,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';

import { PressScale } from '../../../shared/PressScale';
import { useReducedMotionPreference } from '../../../shared/useReducedMotionPreference';

export type ShapeShiftPage = {
  title: string;
  /** One line. */
  subtitle: string;
};

type Props = {
  /** Exactly three pages: one per shape. */
  pages?: ShapeShiftPage[];
  appName?: string;
  /** Swipes through the pages and back by itself every LOOP seconds. */
  autoPlay?: boolean;
  /** Called when "Get started" is pressed on the last page. */
  onDone?: () => void;
};

/** Seconds for one autoplay loop: page 1, a swipe to 2, to 3, and two swipes back. */
export const LOOP = 9;

const PAGES: ShapeShiftPage[] = [
  { title: 'Catch every thought', subtitle: 'Jot notes the moment they land.' },
  { title: 'Turn notes into plans', subtitle: 'Check things off as you go.' },
  { title: 'Make it yours', subtitle: 'Pin, colour and sort your way.' },
];

const BACKGROUND = '#F2F2F7';
const INK = '#111114';
const MUTE = 'rgba(60, 60, 67, 0.6)';
const ACCENT = '#3478F6';
const DOT_GREY = '#C7C7CC';
// Circle, rounded square, star.
const SHAPE_COLORS = [ACCENT, '#3CCFA4', '#FFA47E'];

const LAST = 2;
// The illustration's canvas and the shape's centre in it.
const STAGE = 300;
const MID = STAGE / 2;
// Outline points per shape; every shape has the same count, so a morph is a lerp of radii.
const POINTS = 64;
const GLYPH = 48;
const GLYPH_SCALE = 2;

const DOT = 8;
const PILL = 24;
const DOT_GAP = 8;
const DOTS_WIDTH = PILL + DOT * 2 + DOT_GAP * 2;

// Autoplay: [start second, from page, to page]. Each swipe takes SWIPE seconds.
const SWIPES = [[0.9, 0, 1], [3.0, 1, 2], [5.4, 2, 1], [6.9, 1, 0]];
const SWIPE = 0.9;
// The ghost finger shows FINGER_LEAD before a swipe and lifts at FINGER_LIFT into it.
const FINGER_LEAD = 0.25;
const FINGER_MOVE = 0.7;
const FINGER_LIFT = 0.8;
const FINGER_FADE = 0.2;
const FINGER_SIZE = 52;
// Seconds without a touch before the loop takes over again, and the ease back to page 1.
const RESUME = 2;
const RETURN_MS = 600;
// A finger's drag of this share of the screen width turns one page.
const DRAG_SPAN = 0.7;
const SPRING = { stiffness: 200, damping: 26, mass: 1, reduceMotion: ReduceMotion.Never } as const;

function radius(shape: number, angle: number) {
  if (shape === 0) return 118;
  if (shape === 1) {
    const c = Math.abs(Math.cos(angle));
    const s = Math.abs(Math.sin(angle));
    return 112 / Math.pow(Math.pow(c, 5) + Math.pow(s, 5), 1 / 5);
  }
  return 112 * (1 + 0.13 * Math.cos(8 * angle));
}

const RADII = [0, 1, 2].map(shape =>
  Array.from({ length: POINTS }, (_, k) => radius(shape, -Math.PI / 2 + (2 * Math.PI * k) / POINTS)),
);

const PENCIL = Skia.Path.MakeFromSVGString('M30 10 L38 18 L18 38 L9 39 L10 30 Z M26 14 L34 22')!;
const CHECKLIST = Skia.Path.MakeFromSVGString(
  'M9 14 L12 17 L17 11 M23 14 L39 14 M9 24 L12 27 L17 21 M23 24 L39 24 M9 34 L12 37 L17 31 M23 34 L39 34',
)!;
const SPARK = Skia.Path.MakeFromSVGString('M24 6 Q27 21 42 24 Q27 27 24 42 Q21 27 6 24 Q21 21 24 6 Z')!;

function clamp01(value: number) {
  'worklet';
  return Math.min(1, Math.max(0, value));
}

function inOut(u: number) {
  'worklet';
  return u < 0.5 ? 4 * u * u * u : 1 - Math.pow(-2 * u + 2, 3) / 2;
}

/** The page position (0…2, fractions are mid-morph) at loop time `t`. */
function loopPosition(t: number) {
  'worklet';
  let position = 0;
  for (let i = 0; i < SWIPES.length; i++) {
    const [start, from, to] = SWIPES[i];
    if (t >= start) position = from + (to - from) * inOut(clamp01((t - start) / SWIPE));
  }
  return position;
}

/** How much page `index` shows at `position`: 1 on it, 0 from 0.4 of a page away. */
function presence(position: number, index: number) {
  'worklet';
  return clamp01(1 - Math.abs(position - index) * 2.5);
}

function dotWidth(position: number, index: number) {
  'worklet';
  return DOT + (PILL - DOT) * Math.max(0, 1 - Math.abs(position - index));
}

function tick() {
  if (process.env.EXPO_OS !== 'web') Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {});
}

function Glyph({ index, position }: { index: number; position: SharedValue<number> }) {
  const opacity = useDerivedValue(() => clamp01(1 - Math.abs(position.get() - index) * 2));
  const transform = useDerivedValue(() => {
    const scale = (0.8 + 0.2 * opacity.get()) * GLYPH_SCALE;
    return [{ translateX: MID }, { translateY: MID }, { scale }, { translateX: -GLYPH / 2 }, { translateY: -GLYPH / 2 }];
  });
  return (
    <Group transform={transform} opacity={opacity}>
      {index === 2 ? <Path path={SPARK} color="#FFFFFF" /> : null}
      <Path
        path={index === 0 ? PENCIL : index === 1 ? CHECKLIST : SPARK}
        color="#FFFFFF"
        style="stroke"
        strokeWidth={index === 2 ? 2 : 3.2}
        strokeCap="round"
        strokeJoin="round"
      />
    </Group>
  );
}

function Illustration({ position }: { position: SharedValue<number> }) {
  const outline = useDerivedValue(() => {
    const p = Math.min(LAST, Math.max(0, position.get()));
    const lower = Math.min(LAST - 1, Math.floor(p));
    const f = p - lower;
    const a = RADII[lower];
    const b = RADII[lower + 1];
    // A quarter turn per page: every shape looks the same after it, so rests are unturned.
    const turn = (p * Math.PI) / 2;
    const squash = 1 - 0.06 * Math.sin(Math.PI * f);
    const path = Skia.Path.Make();
    let px = 0;
    let py = 0;
    let firstX = 0;
    let firstY = 0;
    for (let k = 0; k <= POINTS; k++) {
      const i = k % POINTS;
      const r = (a[i] + (b[i] - a[i]) * f) * squash;
      const angle = -Math.PI / 2 + (2 * Math.PI * i) / POINTS + turn;
      const x = MID + r * Math.cos(angle);
      const y = MID + r * Math.sin(angle);
      if (k === 0) {
        firstX = x;
        firstY = y;
      } else if (k === 1) {
        path.moveTo((px + x) / 2, (py + y) / 2);
      } else {
        // Smooth outline: each point is a control, the curve runs through the midpoints.
        path.quadTo(px, py, (px + x) / 2, (py + y) / 2);
      }
      px = x;
      py = y;
    }
    // px, py is point 0 again; close through it to the first midpoint.
    const i1 = 1;
    const r1 = (a[i1] + (b[i1] - a[i1]) * f) * squash;
    const angle1 = -Math.PI / 2 + (2 * Math.PI * i1) / POINTS + turn;
    path.quadTo(firstX, firstY, (firstX + MID + r1 * Math.cos(angle1)) / 2, (firstY + MID + r1 * Math.sin(angle1)) / 2);
    path.close();
    return path;
  });
  const color = useDerivedValue(() => interpolateColors(Math.min(LAST, Math.max(0, position.get())), [0, 1, 2], SHAPE_COLORS));

  return (
    <Canvas style={styles.canvas} pointerEvents="none">
      <Path path={outline} color={color} />
      <Glyph index={0} position={position} />
      <Glyph index={1} position={position} />
      <Glyph index={2} position={position} />
    </Canvas>
  );
}

function Dot({ index, position }: { index: number; position: SharedValue<number> }) {
  const x = useDerivedValue(() => {
    let left = 0;
    for (let i = 0; i < index; i++) left += dotWidth(position.get(), i) + DOT_GAP;
    return left;
  });
  const width = useDerivedValue(() => dotWidth(position.get(), index));
  const color = useDerivedValue(() =>
    interpolateColors(Math.max(0, 1 - Math.abs(position.get() - index)), [0, 1], [DOT_GREY, ACCENT]),
  );
  return <RoundedRect x={x} y={0} width={width} height={DOT} r={DOT / 2} color={color} />;
}

function PageText({ page, index, position }: { page: ShapeShiftPage; index: number; position: SharedValue<number> }) {
  const style = useAnimatedStyle(() => ({
    opacity: presence(position.get(), index),
    // 12 pt of travel by the time the text has faded out.
    transform: [{ translateX: Math.min(0.4, Math.max(-0.4, index - position.get())) * 30 }],
  }));
  return (
    <Animated.View style={[styles.page, style]} pointerEvents="none">
      <Text style={styles.title} numberOfLines={1}>{page.title}</Text>
      <Text style={styles.subtitle} numberOfLines={1}>{page.subtitle}</Text>
    </Animated.View>
  );
}

/**
 * A three-page welcome whose illustration is one flat shape that morphs between the pages:
 * a circle, a rounded square and a soft star. Swipe, or press Continue.
 */
export function ShapeShiftWelcome({ pages = PAGES, appName = 'Plume', autoPlay = false, onDone }: Props) {
  const reduced = useReducedMotionPreference();
  const insets = useSafeAreaInsets();
  const { width } = useWindowDimensions();
  const [page, setPage] = useState(0);

  // 0…2; a fraction is mid-morph. Everything on screen derives from it.
  const position = useSharedValue(0);
  const clock = useSharedValue(0);
  // 0: the loop drives. 1: a finger or a button drives. 2: easing back to page 1.
  const mode = useSharedValue(autoPlay && !reduced ? 0 : 1);
  const touching = useSharedValue(0);
  const idle = useSharedValue(0);
  const dragFrom = useSharedValue(0);

  useEffect(() => {
    cancelAnimation(position);
    position.set(0);
    clock.set(0);
    idle.set(0);
    mode.set(autoPlay && !reduced ? 0 : 1);
  }, [autoPlay, reduced, position, clock, idle, mode]);

  useFrameCallback(frame => {
    // Wall time, so a stalled frame does not slow the loop.
    const dt = Math.min(frame.timeSincePreviousFrame ?? 16, 1000) / 1000;
    const current = mode.get();
    if (current === 0) {
      const next = clock.get() + dt;
      clock.set(next);
      position.set(loopPosition(next % LOOP));
    } else if (current === 1 && autoPlay && touching.get() === 0) {
      const waited = idle.get() + dt;
      idle.set(waited);
      if (waited >= RESUME) {
        mode.set(2);
        position.set(withTiming(0, { duration: RETURN_MS, easing: Easing.inOut(Easing.cubic), reduceMotion: ReduceMotion.Never }, finished => {
          if (finished && mode.get() === 2) {
            clock.set(0);
            mode.set(0);
          }
        }));
      }
    }
  }, !reduced);

  useAnimatedReaction(
    () => Math.min(LAST, Math.max(0, Math.round(position.get()))),
    (now, before) => {
      if (now !== before) scheduleOnRN(setPage, now);
    },
  );

  const go = (target: number) => {
    idle.set(0);
    mode.set(1);
    position.set(reduced ? target : withSpring(target, SPRING));
    tick();
  };

  const next = () => {
    if (page >= LAST) {
      onDone?.();
      go(0);
    } else {
      go(page + 1);
    }
  };

  const pan = Gesture.Pan()
    .activeOffsetX([-10, 10])
    .failOffsetY([-16, 16])
    .onStart(() => {
      touching.set(1);
      idle.set(0);
      mode.set(1);
      cancelAnimation(position);
      dragFrom.set(Math.min(LAST, Math.max(0, position.get())));
    })
    .onUpdate(event => {
      if (reduced) return;
      position.set(Math.min(LAST, Math.max(0, dragFrom.get() - event.translationX / (width * DRAG_SPAN))));
    })
    .onEnd(event => {
      const origin = Math.round(dragFrom.get());
      const speed = -event.velocityX / (width * DRAG_SPAN);
      const reach = reduced ? dragFrom.get() - event.translationX / (width * DRAG_SPAN) : position.get();
      const wanted = Math.round(reach + speed * 0.2);
      const target = Math.min(LAST, Math.max(0, Math.min(origin + 1, Math.max(origin - 1, wanted))));
      position.set(reduced ? target : withSpring(target, { ...SPRING, velocity: speed }));
      if (target !== origin) scheduleOnRN(tick);
    })
    .onFinalize(() => {
      touching.set(0);
      idle.set(0);
    });

  const finger = useAnimatedStyle(() => {
    if (mode.get() !== 0) return { opacity: 0, transform: [{ translateX: 0 }] };
    const t = clock.get() % LOOP;
    let opacity = 0;
    let x = 0;
    for (let i = 0; i < SWIPES.length; i++) {
      const [start, from, to] = SWIPES[i];
      const local = t - start;
      if (local < -FINGER_LEAD || local > FINGER_LIFT) continue;
      opacity = Math.min(clamp01((local + FINGER_LEAD) / FINGER_FADE), clamp01((FINGER_LIFT - local) / FINGER_FADE));
      // A swipe forward starts on the right and travels left.
      x = (to > from ? 1 : -1) * (0.5 - inOut(clamp01(local / FINGER_MOVE))) * width * 0.44;
    }
    return { opacity, transform: [{ translateX: x }] };
  });

  const continueStyle = useAnimatedStyle(() => {
    const shown = clamp01(1 - (position.get() - 1.2) / 0.25);
    return { opacity: shown, transform: [{ translateY: -8 * (1 - shown) }] };
  });
  const startStyle = useAnimatedStyle(() => {
    const shown = clamp01((position.get() - 1.55) / 0.25);
    return { opacity: shown, transform: [{ translateY: 8 * (1 - shown) }] };
  });

  return (
    <GestureDetector gesture={pan}>
      <View style={[styles.screen, { paddingTop: insets.top, paddingBottom: Math.max(insets.bottom, 16) + 8 }]}>
        <StatusBar style="dark" />
        <View style={styles.header}>
          <Text style={styles.brand}>{appName}</Text>
          <Pressable
            accessibilityRole="button"
            hitSlop={12}
            onPress={() => go(LAST)}
            style={({ pressed }) => (pressed ? styles.pressed : null)}
          >
            <Text style={styles.skip}>Skip</Text>
          </Pressable>
        </View>

        <View style={styles.stage}>
          <Illustration position={position} />
          <Animated.View style={[styles.finger, finger]} pointerEvents="none" />
        </View>

        <View style={styles.pages} accessible accessibilityLabel={`${pages[page].title}. ${pages[page].subtitle}`}>
          {pages.slice(0, LAST + 1).map((item, index) => (
            <PageText key={item.title} page={item} index={index} position={position} />
          ))}
        </View>

        <Canvas style={styles.dots} pointerEvents="none">
          <Dot index={0} position={position} />
          <Dot index={1} position={position} />
          <Dot index={2} position={position} />
        </Canvas>

        <PressScale
          accessibilityRole="button"
          accessibilityLabel={page >= LAST ? 'Get started' : 'Continue'}
          reduced={reduced}
          scale={0.97}
          onPress={next}
          style={styles.button}
        >
          <Animated.Text style={[styles.buttonLabel, continueStyle]}>Continue</Animated.Text>
          <Animated.Text style={[styles.buttonLabel, startStyle]}>Get started</Animated.Text>
        </PressScale>
      </View>
    </GestureDetector>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: BACKGROUND },
  header: { height: 44, paddingHorizontal: 24, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  brand: { fontSize: 17, fontWeight: '600', color: INK, letterSpacing: -0.4 },
  skip: { fontSize: 17, color: ACCENT, letterSpacing: -0.4 },
  pressed: { opacity: 0.5 },
  stage: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  canvas: { width: STAGE, height: STAGE },
  finger: {
    position: 'absolute',
    width: FINGER_SIZE,
    height: FINGER_SIZE,
    borderRadius: FINGER_SIZE / 2,
    backgroundColor: 'rgba(17, 17, 20, 0.16)',
    borderWidth: 1.5,
    borderColor: 'rgba(255, 255, 255, 0.7)',
  },
  pages: { height: 72, marginHorizontal: 24 },
  page: { ...StyleSheet.absoluteFill, alignItems: 'center' },
  title: { fontSize: 28, lineHeight: 34, fontWeight: '700', color: INK, letterSpacing: 0.36, textAlign: 'center' },
  subtitle: { marginTop: 8, fontSize: 17, lineHeight: 22, color: MUTE, letterSpacing: -0.4, textAlign: 'center' },
  dots: { width: DOTS_WIDTH, height: DOT, alignSelf: 'center', marginTop: 28 },
  button: {
    height: 52,
    marginTop: 32,
    marginHorizontal: 24,
    borderRadius: 14,
    borderCurve: 'continuous',
    backgroundColor: ACCENT,
    alignItems: 'center',
    justifyContent: 'center',
  },
  buttonLabel: { position: 'absolute', fontSize: 17, fontWeight: '600', color: '#FFFFFF', letterSpacing: -0.4 },
});
