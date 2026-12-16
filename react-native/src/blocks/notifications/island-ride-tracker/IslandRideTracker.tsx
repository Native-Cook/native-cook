import { Ionicons } from '@expo/vector-icons';
import * as Haptics from 'expo-haptics';
import { StatusBar } from 'expo-status-bar';
import { useEffect } from 'react';
import { StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Gesture, GestureDetector, GestureHandlerRootView } from 'react-native-gesture-handler';
import Animated, {
  type SharedValue,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';

import { useReducedMotionPreference } from '../../../shared/useReducedMotionPreference';

type Props = {
  /** Plays the ride by itself, in a loop, with a ghost finger where the taps happen. */
  autoPlay?: boolean;
};

// One loop, in seconds: the compact pill rests, a ghost tap expands it, the minutes count down while
// the car crosses the route, a second tap collapses it, it shrinks to the minimal circle and returns.
export const LOOP = 9;
const TAP_OPEN = 1.45;
const EXPAND_AT = 1.5;
const COUNT_AT = 2;
/** How long the ride takes once the island is open; the minutes change every RIDE / 4. */
const RIDE = 3.6;
const TAP_CLOSE = 5.95;
const COLLAPSE_AT = 6;
const MINIMAL_AT = 6.8;
/** The ride starts over while the minimal circle hides the minutes. */
const RESET_AT = 7.25;
const COMPACT_AT = 7.7;
// After a touch the loop waits this long, then comes back through the minimal circle.
const USER_HOLD = 2;
const RESUME_GAP = 0.6;

const MINUTES = 4;
const MINUTE_STEP = RIDE / MINUTES;
const ROLL_FOR = 0.4;
const ROLL_SLIDE = 9;

// The one spring every morph uses, and the fade that replaces it under reduced motion.
const SPRING_OMEGA = 14;
const SPRING_ZETA = 0.72;
const SPRING_DONE = 1.2;
const FADE_FOR = 0.2;

const COMPACT = 0;
const EXPANDED = 1;
const MINIMAL = 2;

const PILL_WIDTH = 126;
const PILL_HEIGHT = 37;
const PILL_TOP = 11;
const EXPANDED_WIDTH = 353;
const EXPANDED_HEIGHT = 150;
const EXPANDED_RADIUS = 40;
const EXPANDED_MARGIN = 20;
const PAD = 20;
const CAR = 24;
const GHOST = 44;

const ACCENT = '#30d158';
const PAGE = '#f2f2f7';
const INK = '#111114';
const MUTE = '#8e8e93';
const RULE = 'rgba(60,60,67,0.2)';

const clamp = (value: number, low: number, high: number) => {
  'worklet';
  return Math.min(high, Math.max(low, value));
};

const smooth = (x: number) => {
  'worklet';
  const k = clamp(x, 0, 1);
  return k * k * (3 - 2 * k);
};

/** 0 → 1 along the block's spring `x` seconds after it started; a short fade under reduced motion. */
const morph = (x: number, reduced: boolean) => {
  'worklet';
  if (x <= 0) return 0;
  if (reduced) return smooth(x / FADE_FOR);
  if (x >= SPRING_DONE) return 1;
  const damped = SPRING_OMEGA * Math.sqrt(1 - SPRING_ZETA * SPRING_ZETA);
  const decay = SPRING_ZETA * SPRING_OMEGA;
  return 1 - Math.exp(-decay * x) * (Math.cos(damped * x) + (decay / damped) * Math.sin(damped * x));
};

/** The minutes left, as a number that slides from one whole minute to the next. */
const minutesAt = (ride: number) => {
  'worklet';
  let value = MINUTES;
  for (let k = 1; k < MINUTES; k++) value -= smooth((ride - k * MINUTE_STEP) / ROLL_FOR);
  return value;
};

/** The ghost finger around a tap at `at`: how visible it is, and how far it is pressed. */
const ghostShown = (t: number, at: number) => {
  'worklet';
  return clamp(1 - (Math.abs(t - at) - 0.2) / 0.25, 0, 1);
};
const ghostPress = (t: number, at: number) => {
  'worklet';
  return clamp(1 - Math.abs(t - at) / 0.14, 0, 1);
};

const buzz = () => {
  Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {});
};

/**
 * A trip page for an invented ride app and, on top of it, a drawn Dynamic Island that carries the ride
 * as a live activity: compact (car and minutes), expanded (driver, plate, route) and minimal (a
 * circle). Tap the island to expand or collapse it, tap outside to collapse, long press to expand.
 */
export function IslandRideTracker({ autoPlay = false }: Props) {
  const reducedMotion = useReducedMotionPreference();
  const insets = useSafeAreaInsets();
  const { width } = useWindowDimensions();

  const expandedWidth = Math.min(EXPANDED_WIDTH, width - EXPANDED_MARGIN * 2);
  const routeWidth = expandedWidth - PAD * 2;
  const pillTop = insets.top >= 54 ? PILL_TOP : insets.top + 6;

  const auto = useSharedValue(autoPlay && !reducedMotion);
  const reduced = useSharedValue(reducedMotion);
  const settle = useSharedValue(false);
  useEffect(() => {
    auto.set(autoPlay && !reducedMotion);
    reduced.set(reducedMotion);
    // Reduced motion shows the compact pill, still.
    if (reducedMotion) settle.set(true);
  }, [autoPlay, reducedMotion, auto, reduced, settle]);

  // A clock that only moves forward, and the time inside the loop.
  const now = useSharedValue(0);
  const loopTime = useSharedValue(0);
  // False while the loop plays, true from a touch until the loop takes over again.
  const byHand = useSharedValue(false);
  const lastTouch = useSharedValue(0);
  const resumeAt = useSharedValue(-1);
  // Which state the island is heading for, and the two morphs that take it there: `open` is 0 for the
  // compact pill and 1 for the expanded island, `small` is 1 for the minimal circle.
  const target = useSharedValue(COMPACT);
  const openFrom = useSharedValue(0);
  const openTo = useSharedValue(0);
  const openAt = useSharedValue(0);
  const smallFrom = useSharedValue(0);
  const smallTo = useSharedValue(0);
  const smallAt = useSharedValue(0);
  const open = useSharedValue(0);
  const small = useSharedValue(0);
  // Seconds of the ride that have played, the value a resumed loop keeps until the minutes are hidden,
  // and the minutes as a sliding number.
  const ride = useSharedValue(0);
  const held = useSharedValue(-1);
  const minutes = useSharedValue(MINUTES);

  const go = (next: number, at: number) => {
    'worklet';
    target.set(next);
    const openNext = next === EXPANDED ? 1 : 0;
    if (openNext !== openTo.get()) {
      openFrom.set(open.get());
      openTo.set(openNext);
      openAt.set(at);
    }
    const smallNext = next === MINIMAL ? 1 : 0;
    if (smallNext !== smallTo.get()) {
      smallFrom.set(small.get());
      smallTo.set(smallNext);
      smallAt.set(at);
    }
  };

  useFrameCallback((frame) => {
    // The clock follows wall time; a stalled frame is caught up, not slowed down.
    const dt = Math.min((frame.timeSincePreviousFrame ?? 0) / 1000, 1);
    const time = now.get() + dt;
    now.set(time);
    const still = reduced.get();
    const playing = auto.get();

    if (settle.get()) {
      settle.set(false);
      go(COMPACT, time);
    }

    if (playing && byHand.get()) {
      const due = resumeAt.get();
      if (due < 0) {
        if (time - lastTouch.get() > USER_HOLD) {
          if (target.get() === COMPACT) {
            resumeAt.set(time);
          } else {
            go(COMPACT, time);
            resumeAt.set(time + RESUME_GAP);
          }
        }
      } else if (time >= due) {
        // The loop comes back at the minimal circle, which hides the minutes while they start over.
        resumeAt.set(-1);
        byHand.set(false);
        loopTime.set(MINIMAL_AT);
        held.set(ride.get());
        go(MINIMAL, time);
      }
    }

    if (playing && !byHand.get()) {
      const before = loopTime.get();
      let t = before + dt;
      if (t >= LOOP) {
        t -= LOOP;
        held.set(-1);
      } else {
        if (before < EXPAND_AT && t >= EXPAND_AT) go(EXPANDED, time - (t - EXPAND_AT));
        if (before < COLLAPSE_AT && t >= COLLAPSE_AT) go(COMPACT, time - (t - COLLAPSE_AT));
        if (before < MINIMAL_AT && t >= MINIMAL_AT) go(MINIMAL, time - (t - MINIMAL_AT));
        if (before < COMPACT_AT && t >= COMPACT_AT) go(COMPACT, time - (t - COMPACT_AT));
      }
      loopTime.set(t);
      if (t >= RESET_AT) held.set(-1);
      if (t < COUNT_AT || t >= RESET_AT) ride.set(0);
      else ride.set(held.get() >= 0 ? held.get() : Math.min(t - COUNT_AT, RIDE));
    } else if (target.get() === EXPANDED) {
      ride.set(Math.min(ride.get() + dt, RIDE));
    }

    open.set(openFrom.get() + (openTo.get() - openFrom.get()) * morph(time - openAt.get(), still));
    small.set(smallFrom.get() + (smallTo.get() - smallFrom.get()) * morph(time - smallAt.get(), still));
    minutes.set(minutesAt(ride.get()));
  });

  const touched = () => {
    'worklet';
    byHand.set(true);
    lastTouch.set(now.get());
    resumeAt.set(-1);
  };
  const islandTap = Gesture.Tap()
    .hitSlop(8)
    .onBegin(touched)
    .onEnd((_event, success) => {
      if (!success) return;
      touched();
      const next = target.get() === EXPANDED ? COMPACT : EXPANDED;
      go(next, now.get());
      if (next === EXPANDED) scheduleOnRN(buzz);
    });
  const islandHold = Gesture.LongPress()
    .hitSlop(8)
    .minDuration(350)
    .onStart(() => {
      touched();
      if (target.get() === EXPANDED) return;
      go(EXPANDED, now.get());
      scheduleOnRN(buzz);
    })
    .onEnd(touched);
  const islandGesture = Gesture.Exclusive(islandHold, islandTap);
  const pageTap = Gesture.Tap()
    .onBegin(touched)
    .onEnd((_event, success) => {
      if (!success) return;
      touched();
      if (target.get() !== COMPACT) go(COMPACT, now.get());
    });

  const islandStyle = useAnimatedStyle(() => {
    const o = Math.max(open.get(), 0);
    const lift = clamp(o, 0, 1);
    return {
      width: Math.max(PILL_HEIGHT, PILL_WIDTH + (expandedWidth - PILL_WIDTH) * o - (PILL_WIDTH - PILL_HEIGHT) * small.get()),
      height: PILL_HEIGHT + (EXPANDED_HEIGHT - PILL_HEIGHT) * o,
      borderRadius: PILL_HEIGHT / 2 + (EXPANDED_RADIUS - PILL_HEIGHT / 2) * lift,
      boxShadow: [
        { offsetX: 0, offsetY: 4, blurRadius: 8, color: `rgba(0,0,0,${0.16 * lift})` },
        { offsetX: 0, offsetY: 18, blurRadius: 40, color: `rgba(0,0,0,${0.24 * lift})` },
      ],
    };
  });
  const dimStyle = useAnimatedStyle(() => ({ opacity: 0.08 * clamp(open.get(), 0, 1) }));
  const compactStyle = useAnimatedStyle(() => ({
    opacity: clamp(1 - open.get() * 3, 0, 1) * clamp(1 - small.get() * 3, 0, 1),
    transform: [{ translateY: reduced.get() ? 0 : clamp(open.get(), 0, 1) * 6 }],
  }));
  const expandedStyle = useAnimatedStyle(() => ({
    opacity: clamp((open.get() - 0.5) * 2, 0, 1),
    transform: [{ translateY: reduced.get() ? 0 : (clamp(open.get(), 0, 1) - 1) * 8 }],
  }));
  const minimalStyle = useAnimatedStyle(() => ({ opacity: clamp((small.get() - 0.5) * 2, 0, 1) }));
  const carStyle = useAnimatedStyle(() => ({
    transform: [{ translateX: smooth(ride.get() / RIDE) * (routeWidth - CAR) }],
  }));
  const fillStyle = useAnimatedStyle(() => ({
    transform: [{ translateX: CAR / 2 + smooth(ride.get() / RIDE) * (routeWidth - CAR) - routeWidth }],
  }));
  const ghostStyle = useAnimatedStyle(() => {
    const t = loopTime.get();
    const closing = t > (TAP_OPEN + TAP_CLOSE) / 2;
    const at = closing ? TAP_CLOSE : TAP_OPEN;
    const y = pillTop + (closing ? EXPANDED_HEIGHT : PILL_HEIGHT) / 2 - GHOST / 2;
    return {
      opacity: auto.get() && !byHand.get() ? ghostShown(t, at) : 0,
      transform: [{ translateY: y }, { scale: 1 - 0.16 * ghostPress(t, at) }],
    };
  });

  return (
    <GestureHandlerRootView style={styles.screen}>
      <StatusBar hidden />
      <GestureDetector gesture={pageTap}>
        <View style={[styles.page, { paddingTop: pillTop + PILL_HEIGHT + 24 }]} accessibilityLabel="Your ride">
          <Text style={styles.title}>Your ride</Text>
          <Text style={styles.subtitle}>Hopper · Trip to Alder Street</Text>

          <View style={styles.card}>
            <View style={styles.stop}>
              <View style={styles.rail}>
                <View style={[styles.stopDot, { backgroundColor: ACCENT }]} />
              </View>
              <View style={styles.stopText}>
                <Text style={styles.caption}>Pickup</Text>
                <Text style={styles.place} numberOfLines={1}>14 Marlow Lane</Text>
              </View>
              <Text style={styles.time}>9:41</Text>
            </View>
            <View style={styles.joint}>
              <View style={styles.rail}>
                {[0, 1, 2, 3].map((i) => (
                  <View key={i} style={styles.dash} />
                ))}
              </View>
              <View style={styles.jointRule} />
            </View>
            <View style={styles.stop}>
              <View style={styles.rail}>
                <View style={[styles.stopDot, styles.stopSquare]} />
              </View>
              <View style={styles.stopText}>
                <Text style={styles.caption}>Drop-off</Text>
                <Text style={styles.place} numberOfLines={1}>220 Alder Street</Text>
              </View>
              <Text style={styles.time}>9:52</Text>
            </View>
          </View>

          <View style={[styles.card, styles.driver]}>
            <View style={styles.avatar}>
              <Text style={styles.avatarText}>DO</Text>
            </View>
            <View style={styles.stopText}>
              <Text style={styles.place} numberOfLines={1}>Dana Okafor</Text>
              <Text style={styles.detail} numberOfLines={1}>HPR 4821 · Grey sedan</Text>
            </View>
            <Ionicons name="star" size={14} color="#ff9f0a" />
            <Text style={styles.rating}>4.9</Text>
          </View>

          <View style={styles.share} accessibilityRole="button">
            <Ionicons name="share-outline" size={18} color={INK} />
            <Text style={styles.shareText}>Share trip</Text>
          </View>
        </View>
      </GestureDetector>

      <Animated.View style={[styles.dim, dimStyle]} pointerEvents="none" />

      <View style={[styles.islandSlot, { top: pillTop }]} pointerEvents="box-none">
        <GestureDetector gesture={islandGesture}>
          <Animated.View style={[styles.island, islandStyle]} accessibilityRole="button" accessibilityLabel="Ride, arriving soon">
            <Animated.View style={[styles.compact, compactStyle]} pointerEvents="none">
              <Ionicons name="car" size={17} color={ACCENT} />
              <View style={styles.minutesRow}>
                <RollingMinute minutes={minutes} reduced={reducedMotion} style={styles.compactText} />
                <Text style={styles.compactText}> min</Text>
              </View>
            </Animated.View>

            <Animated.View style={[styles.minimal, minimalStyle]} pointerEvents="none">
              <Ionicons name="car" size={17} color={ACCENT} />
            </Animated.View>

            <Animated.View
              style={[styles.expanded, { width: expandedWidth, marginLeft: -expandedWidth / 2 }, expandedStyle]}
              pointerEvents="none">
              <View style={styles.islandAvatar}>
                <Text style={styles.islandAvatarText}>DO</Text>
              </View>
              <View style={styles.islandText}>
                <View style={styles.minutesRow}>
                  <Text style={styles.arriving}>Arriving in </Text>
                  <RollingMinute minutes={minutes} reduced={reducedMotion} style={styles.arrivingMinute} />
                  <Text style={styles.arriving}> min</Text>
                </View>
                <Text style={styles.islandDetail} numberOfLines={1}>Dana · Grey sedan</Text>
              </View>
              <View style={styles.plate}>
                <Text style={styles.plateText}>HPR 4821</Text>
              </View>

              <View style={[styles.route, { width: routeWidth }]}>
                <View style={styles.track}>
                  <Animated.View style={[styles.trackFill, { width: routeWidth }, fillStyle]} />
                </View>
                <View style={styles.routeStart} />
                <View style={styles.routeEnd} />
                <Animated.View style={[styles.car, carStyle]}>
                  <Ionicons name="car" size={13} color="#000000" />
                </Animated.View>
              </View>
              <Text style={[styles.routeLabel, styles.routeLabelStart]}>Pickup</Text>
              <Text style={[styles.routeLabel, styles.routeLabelEnd]}>Drop-off</Text>
            </Animated.View>
          </Animated.View>
        </GestureDetector>
      </View>

      <Animated.View style={[styles.ghost, { left: width / 2 - GHOST / 2 }, ghostStyle]} pointerEvents="none" />
    </GestureHandlerRootView>
  );
}

const DIGITS = [1, 2, 3, 4];

type RollingProps = {
  minutes: SharedValue<number>;
  reduced: boolean;
  style: object;
};

/** One digit that rolls to the next minute: the old one slides up and fades, the new one follows. */
function RollingMinute({ minutes, reduced, style }: RollingProps) {
  return (
    <View>
      <Text style={[style, styles.digitSpace]}>4</Text>
      {DIGITS.map((digit) => (
        <RollingDigit key={digit} digit={digit} minutes={minutes} reduced={reduced} style={style} />
      ))}
    </View>
  );
}

function RollingDigit({ digit, minutes, reduced, style }: RollingProps & { digit: number }) {
  const digitStyle = useAnimatedStyle(() => {
    const away = minutes.get() - digit;
    return {
      opacity: clamp(1 - Math.abs(away), 0, 1),
      transform: [{ translateY: reduced ? 0 : away * ROLL_SLIDE }],
    };
  });
  return <Animated.Text style={[style, styles.digit, digitStyle]}>{digit}</Animated.Text>;
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: PAGE },
  page: { flex: 1, backgroundColor: PAGE, paddingHorizontal: 20 },
  title: { color: INK, fontSize: 34, lineHeight: 41, fontWeight: '700', letterSpacing: 0.4 },
  subtitle: { color: MUTE, fontSize: 15, lineHeight: 20, marginTop: 2, marginBottom: 20 },
  card: {
    backgroundColor: '#ffffff',
    borderRadius: 20,
    borderCurve: 'continuous',
    padding: 16,
    marginBottom: 12,
    boxShadow: [
      { offsetX: 0, offsetY: 1, blurRadius: 2, color: 'rgba(0,0,0,0.04)' },
      { offsetX: 0, offsetY: 8, blurRadius: 24, color: 'rgba(0,0,0,0.06)' },
    ],
  },
  stop: { flexDirection: 'row', alignItems: 'center' },
  rail: { width: 12, alignItems: 'center', justifyContent: 'space-between', alignSelf: 'stretch', paddingVertical: 2 },
  stopDot: { width: 12, height: 12, borderRadius: 6, marginVertical: 14 },
  stopSquare: { borderRadius: 3, backgroundColor: INK },
  stopText: { flex: 1, marginLeft: 12 },
  caption: { color: MUTE, fontSize: 13, lineHeight: 18 },
  place: { color: INK, fontSize: 17, lineHeight: 22, fontWeight: '600', letterSpacing: -0.4 },
  time: { color: MUTE, fontSize: 15, lineHeight: 20, fontVariant: ['tabular-nums'] },
  joint: { flexDirection: 'row', alignItems: 'center', height: 24, marginVertical: -8 },
  dash: { width: 3, height: 3, borderRadius: 1.5, backgroundColor: 'rgba(60,60,67,0.3)' },
  jointRule: { flex: 1, height: StyleSheet.hairlineWidth, backgroundColor: RULE, marginLeft: 12 },
  driver: { flexDirection: 'row', alignItems: 'center' },
  avatar: { width: 44, height: 44, borderRadius: 22, backgroundColor: '#e5e5ea', alignItems: 'center', justifyContent: 'center' },
  avatarText: { color: INK, fontSize: 16, lineHeight: 21, fontWeight: '600' },
  detail: { color: MUTE, fontSize: 15, lineHeight: 20, marginTop: 1 },
  rating: { color: INK, fontSize: 15, lineHeight: 20, fontWeight: '600', marginLeft: 4, fontVariant: ['tabular-nums'] },
  share: {
    height: 48,
    borderRadius: 14,
    borderCurve: 'continuous',
    backgroundColor: 'rgba(118,118,128,0.12)',
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 8,
    marginTop: 4,
  },
  shareText: { color: INK, fontSize: 17, lineHeight: 22, fontWeight: '600', letterSpacing: -0.4 },

  dim: { ...StyleSheet.absoluteFill, backgroundColor: '#000000' },
  islandSlot: { position: 'absolute', left: 0, right: 0, alignItems: 'center' },
  island: { backgroundColor: '#000000', borderCurve: 'continuous', overflow: 'hidden' },
  compact: {
    position: 'absolute',
    top: 0,
    left: '50%',
    marginLeft: -PILL_WIDTH / 2,
    width: PILL_WIDTH,
    height: PILL_HEIGHT,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: 12,
  },
  minutesRow: { flexDirection: 'row', alignItems: 'center' },
  compactText: { color: ACCENT, fontSize: 14, lineHeight: 18, fontWeight: '600', fontVariant: ['tabular-nums'] },
  minimal: {
    position: 'absolute',
    top: 0,
    left: '50%',
    marginLeft: -PILL_HEIGHT / 2,
    width: PILL_HEIGHT,
    height: PILL_HEIGHT,
    alignItems: 'center',
    justifyContent: 'center',
  },
  expanded: { position: 'absolute', top: 0, left: '50%', height: EXPANDED_HEIGHT },
  islandAvatar: {
    position: 'absolute',
    left: PAD,
    top: PAD,
    width: 44,
    height: 44,
    borderRadius: 22,
    backgroundColor: '#2c2c2e',
    alignItems: 'center',
    justifyContent: 'center',
  },
  islandAvatarText: { color: '#ffffff', fontSize: 16, lineHeight: 21, fontWeight: '600' },
  islandText: { position: 'absolute', left: PAD + 44 + 12, top: PAD + 1 },
  arriving: { color: '#ffffff', fontSize: 17, lineHeight: 22, fontWeight: '600', letterSpacing: -0.4 },
  arrivingMinute: { color: ACCENT, fontSize: 17, lineHeight: 22, fontWeight: '600', fontVariant: ['tabular-nums'] },
  islandDetail: { color: MUTE, fontSize: 13, lineHeight: 18, marginTop: 2 },
  plate: {
    position: 'absolute',
    right: PAD,
    top: PAD + 8,
    height: 28,
    paddingHorizontal: 10,
    borderRadius: 8,
    borderCurve: 'continuous',
    backgroundColor: '#2c2c2e',
    justifyContent: 'center',
  },
  plateText: { color: '#ffffff', fontSize: 13, lineHeight: 18, fontWeight: '600', fontVariant: ['tabular-nums'] },
  route: { position: 'absolute', left: PAD, top: 88, height: CAR, justifyContent: 'center' },
  track: { height: 4, borderRadius: 2, backgroundColor: '#3a3a3c', overflow: 'hidden' },
  trackFill: { height: 4, backgroundColor: ACCENT },
  routeStart: { position: 'absolute', left: 0, top: CAR / 2 - 4, width: 8, height: 8, borderRadius: 4, backgroundColor: ACCENT },
  routeEnd: { position: 'absolute', right: 0, top: CAR / 2 - 4, width: 8, height: 8, borderRadius: 2, backgroundColor: '#ffffff' },
  car: {
    position: 'absolute',
    left: 0,
    top: 0,
    width: CAR,
    height: CAR,
    borderRadius: CAR / 2,
    backgroundColor: ACCENT,
    borderWidth: 2,
    borderColor: '#000000',
    alignItems: 'center',
    justifyContent: 'center',
  },
  routeLabel: { position: 'absolute', top: 116, color: MUTE, fontSize: 12, lineHeight: 16 },
  routeLabelStart: { left: PAD },
  routeLabelEnd: { right: PAD },

  digitSpace: { opacity: 0 },
  digit: { position: 'absolute', left: 0, right: 0, top: 0, textAlign: 'center' },

  ghost: {
    position: 'absolute',
    top: 0,
    width: GHOST,
    height: GHOST,
    borderRadius: GHOST / 2,
    backgroundColor: 'rgba(142,142,147,0.45)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.7)',
  },
});
