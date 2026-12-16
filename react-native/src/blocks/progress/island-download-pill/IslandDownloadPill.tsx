import { Ionicons } from '@expo/vector-icons';
import * as Haptics from 'expo-haptics';
import { StatusBar } from 'expo-status-bar';
import { useEffect, useState } from 'react';
import { Pressable, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import Animated, {
  ReduceMotion,
  useAnimatedProps,
  useAnimatedStyle,
  useFrameCallback,
  useReducedMotion,
  useSharedValue,
  withTiming,
  type SharedValue,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Circle, Path } from 'react-native-svg';
import { scheduleOnRN } from 'react-native-worklets';

type ShelfFile = {
  name: string;
  /** Size in megabytes; the island counts up to it. */
  mb: number;
  /** The size as the list writes it. */
  size: string;
  kind: string;
  /** Written on the type tile. */
  tag: string;
  tint: string;
};

type Props = {
  /** Plays one download by itself, in a loop, with a ghost finger. */
  autoPlay?: boolean;
  files?: ShelfFile[];
  /** Called when a download reaches 100 %. */
  onDownloaded?: (file: ShelfFile) => void;
};

const FILES: ShelfFile[] = [
  { name: 'Brand Guidelines.pdf', mb: 12.8, size: '12.8 MB', kind: 'Document', tag: 'PDF', tint: '#ff453a' },
  { name: 'Harbour Walk.mov', mb: 48, size: '48 MB', kind: 'Video', tag: 'MOV', tint: '#8e5cf6' },
  { name: 'Q3 Forecast.csv', mb: 2.1, size: '2.1 MB', kind: 'Spreadsheet', tag: 'CSV', tint: '#30b65a' },
  { name: 'Studio Session.wav', mb: 86.5, size: '86.5 MB', kind: 'Audio', tag: 'WAV', tint: '#ff9f0a' },
  { name: 'Site Photos.zip', mb: 31, size: '31 MB', kind: 'Archive', tag: 'ZIP', tint: '#5e7a96' },
];

// One loop, in seconds: rest, a ghost tap on the second file, the dot flies into the island, the
// compact ring fills, a ghost tap expands the island for a moment, the ring becomes a tick, the
// island shrinks, and the row's tick fades back to the download arrow.
export const LOOP = 9;
const TAP_AT = 1.4;
const FLIGHT = 0.55;
const FILL = 3.2;
const EXPAND_AT = 3.15;
const HOLD = 1.25;
const COLLAPSE_FOR = 0.45;
// Seconds after 100 %.
const MORPH_FOR = 0.3;
const TICK_AT = 0.2;
const PULSE_AT = 0.45;
const PULSE_FOR = 0.4;
const SHRINK_AT = 1.15;
const SHRINK_FOR = 0.45;
const RESET_AT = 7.6;
const RESET_FOR = 0.5;
const CANCEL_FOR = 0.35;
// After a touch the loop waits this long (and for a running download), then starts from rest.
const IDLE = 2;
const RETURN_FOR = 0.7;
const AUTO_ROW = 1;
// The readouts step this many times a second and roll for part of each step.
const RATE = 10;
const ROLL = 0.6;
const NEVER = 1e9;

const AUTO = 0;
const USER = 1;
const RETURN = 2;

const REST_WIDTH = 126;
const REST_HEIGHT = 37;
const COMPACT_WIDTH = 216;
const EXPANDED_HEIGHT = 110;
const EXPANDED_RADIUS = 36;
const EXPANDED_MARGIN = 20;
const ISLAND_TOP = 11;
const SIDE = 16;
const ROW = 64;
const BUTTON = 30;
// From the island's top edge to the top of the list.
const LIST_OFFSET = 164;
const RING_BOX = 22;
const RING_R = 8.5;
const RING_LENGTH = 2 * Math.PI * RING_R;
const TICK = 'M6 11.4 L9.6 15 L16.2 7.4';
const TICK_LENGTH = 15.2;
const BUTTON_R = 12;
const BUTTON_LENGTH = 2 * Math.PI * BUTTON_R;
const GHOST = 44;
const DOT = 10;

const PAGE = '#f2f2f7';
const INK = '#000000';
const MUTE = 'rgba(60,60,67,0.6)';
const RULE = 'rgba(60,60,67,0.29)';
const ACCENT = '#007aff';
const ACCENT_DARK = '#0a84ff';
const GREEN = '#34c759';
const GREEN_DARK = '#30d158';
const GREEN_INK = '#248a3d';

type Timeline = {
  clock: SharedValue<number>;
  origin: SharedValue<number>;
  mode: SharedValue<number>;
  modeAt: SharedValue<number>;
  lastTouch: SharedValue<number>;
  startAt: SharedValue<number>;
  expandAt: SharedValue<number>;
  cancelAt: SharedValue<number>;
  resetAt: SharedValue<number>;
  row: SharedValue<number>;
  prevRow: SharedValue<number>;
  prevAt: SharedValue<number>;
  buzzed: SharedValue<number>;
};

const clamp01 = (value: number) => {
  'worklet';
  return Math.min(1, Math.max(0, value));
};

const easeOut = (value: number) => {
  'worklet';
  const x = clamp01(value);
  return 1 - (1 - x) * (1 - x) * (1 - x);
};

const easeInOut = (value: number) => {
  'worklet';
  const x = clamp01(value);
  return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(2 - 2 * x, 3) / 2;
};

/** A spring from 0 to 1 as a function of the seconds since it was released (4 % overshoot). */
const spring = (seconds: number) => {
  'worklet';
  if (seconds <= 0) return 0;
  if (seconds >= 1.2) return 1;
  const zeta = 0.72;
  const omega = 16;
  const damped = omega * Math.sqrt(1 - zeta * zeta);
  return 1 - Math.exp(-zeta * omega * seconds) * (Math.cos(damped * seconds) + ((zeta * omega) / damped) * Math.sin(damped * seconds));
};

/** The download's progress, 0…1, a little uneven like a real transfer. */
const progressOf = (seconds: number) => {
  'worklet';
  const x = clamp01(seconds / FILL);
  return x - 0.035 * Math.sin(4 * Math.PI * x);
};

/** Everything the screen draws, from the clock and the times of the taps. */
const scene = (T: Timeline) => {
  'worklet';
  const now = T.clock.get();
  const sd = now - T.startAt.get();
  const sc = now - T.cancelAt.get();
  // Seconds of downloading; a cancel freezes it.
  const dl = sd - FLIGHT - Math.max(sc, 0);
  const dd = dl - FILL;
  const se = now - T.expandAt.get();
  const kept = 1 - easeInOut(sc / CANCEL_FOR);
  const compact = spring(sd - FLIGHT) * (1 - easeInOut((dd - SHRINK_AT) / SHRINK_FOR)) * kept;
  const expanded = spring(se) * (1 - easeInOut((se - HOLD) / COLLAPSE_FOR)) * (1 - easeInOut(dd / 0.3)) * kept;
  return { sd, sc, dl, dd, p: progressOf(dl), compact, expanded };
};

const islandWidth = (compact: number, expanded: number, expandedWidth: number) => {
  'worklet';
  const narrow = REST_WIDTH + (COMPACT_WIDTH - REST_WIDTH) * compact;
  return narrow + (expandedWidth - narrow) * expanded;
};

/** A readout's value one step ago and now, and how far the roll between them has come. */
const sample = (dl: number, total: number) => {
  'worklet';
  const n = Math.floor(dl * RATE);
  return {
    prev: Math.round(progressOf((n - 1) / RATE) * total),
    cur: Math.round(progressOf(n / RATE) * total),
    k: easeOut((dl * RATE - n) / ROLL),
  };
};

/** Where a digit's strip stands, in digits; it always rolls forwards. */
const rolled = (prev: number, cur: number, place: number, k: number) => {
  'worklet';
  const from = Math.floor(prev / place) % 10;
  const to = Math.floor(cur / place) % 10;
  return from + ((to - from + 10) % 10) * k;
};

/** 0…1: whether a leading digit is shown yet. */
const shown = (prev: number, cur: number, place: number, k: number) => {
  'worklet';
  if (prev >= place) return 1;
  return cur >= place ? k : 0;
};

/** The state of one row's button: downloading, downloaded, and the progress. */
const rowState = (T: Timeline, index: number) => {
  'worklet';
  const now = T.clock.get();
  const fading = T.prevRow.get() === index ? 1 - easeInOut((now - T.prevAt.get()) / 0.3) : 0;
  if (T.row.get() !== index) return { active: 0, done: fading, p: 0 };
  const s = scene(T);
  const active = easeOut(s.sd / 0.2) * (1 - easeOut(s.dd / 0.25)) * (1 - easeOut(s.sc / CANCEL_FOR));
  const done = spring(s.dd) * (1 - easeInOut((now - T.resetAt.get()) / RESET_FOR));
  return { active, done: Math.max(done, fading), p: s.p };
};

/** Writes the loop that begins at `origin`: its taps are known in advance. */
const script = (T: Timeline, origin: number) => {
  'worklet';
  T.startAt.set(origin + TAP_AT);
  T.expandAt.set(origin + EXPAND_AT);
  T.resetAt.set(origin + RESET_AT);
  T.cancelAt.set(NEVER);
  T.row.set(AUTO_ROW);
  T.prevRow.set(-1);
  T.buzzed.set(1);
};

/** The ghost finger of one tap: it fades in, glides to the target, presses and fades out. */
const ghostOf = (t: number, tap: number) => {
  'worklet';
  return {
    alpha: easeOut((t - (tap - 0.55)) / 0.2) * (1 - easeOut((t - (tap + 0.15)) / 0.25)),
    k: easeInOut((t - (tap - 0.55)) / 0.45),
    press: Math.sin(Math.PI * clamp01((t - (tap - 0.1)) / 0.28)),
  };
};

const AnimatedCircle = Animated.createAnimatedComponent(Circle);
const AnimatedPath = Animated.createAnimatedComponent(Path);

/**
 * A downloads list under a drawn Dynamic Island. A file's download button sends a dot up into the
 * island, which widens to a ring and a rolling percent; a tap on the island expands it to the file,
 * the megabytes, a bar and a cancel button. At 100 % the ring becomes a tick and the row's button
 * turns green.
 */
export function IslandDownloadPill({ autoPlay = false, files = FILES, onDownloaded }: Props) {
  const reduced = useReducedMotion();
  const insets = useSafeAreaInsets();
  const { width } = useWindowDimensions();
  const looping = autoPlay && !reduced;
  // The file the island names; it changes only on a tap.
  const [current, setCurrent] = useState(AUTO_ROW);

  const top = insets.top >= 54 ? ISLAND_TOP : insets.top + 6;
  const expandedWidth = width - EXPANDED_MARGIN * 2;
  const listTop = top + LIST_OFFSET;
  const buttonX = width - SIDE - 16 - BUTTON / 2;
  const centreX = width / 2;
  const centreY = top + REST_HEIGHT / 2;

  // Under reduced motion the clock stands still, part of the way through a download.
  const still = FLIGHT + FILL * 0.62;
  const T: Timeline = {
    clock: useSharedValue(reduced ? 100 : 0),
    origin: useSharedValue(0),
    mode: useSharedValue(looping ? AUTO : USER),
    modeAt: useSharedValue(0),
    lastTouch: useSharedValue(0),
    startAt: useSharedValue(reduced ? 100 - still : looping ? TAP_AT : NEVER),
    expandAt: useSharedValue(looping ? EXPAND_AT : NEVER),
    cancelAt: useSharedValue(NEVER),
    resetAt: useSharedValue(looping ? RESET_AT : NEVER),
    row: useSharedValue(AUTO_ROW),
    prevRow: useSharedValue(-1),
    prevAt: useSharedValue(0),
    buzzed: useSharedValue(1),
  };
  // Reduced motion's one movement: the island's contents fade in.
  const intro = useSharedValue(reduced ? 0 : 1);
  useEffect(() => {
    if (reduced) intro.set(withTiming(1, { duration: 400, reduceMotion: ReduceMotion.Never }));
  }, [reduced, intro]);

  const finished = () => {
    Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {});
    onDownloaded?.(files[T.row.get()] ?? files[0]);
  };

  useFrameCallback((frame) => {
    // The clock follows wall time, so a stalled frame does not slow the loop.
    const now = T.clock.get() + Math.min(frame.timeSincePreviousFrame ?? 0, 1000) / 1000;
    const mode = T.mode.get();
    if (mode === AUTO) {
      const into = now - T.origin.get();
      if (into >= LOOP) {
        const origin = T.origin.get() + LOOP * Math.floor(into / LOOP);
        T.origin.set(origin);
        script(T, origin);
      }
    } else if (mode === USER) {
      const sd = now - T.startAt.get();
      const sc = now - T.cancelAt.get();
      if (!T.buzzed.get() && sc < 0 && sd >= FLIGHT + FILL) {
        T.buzzed.set(1);
        scheduleOnRN(finished);
      }
      if (autoPlay && now - T.lastTouch.get() > IDLE) {
        const busy = sd >= 0 && sc < 0 && sd < FLIGHT + FILL + SHRINK_AT + SHRINK_FOR + 0.3;
        const cancelling = sc >= 0 && sc < CANCEL_FOR + 0.2;
        if (!busy && !cancelling) {
          // A downloaded row fades back to its arrow before the loop starts again.
          if (sd >= 0 && sc < 0 && now < T.resetAt.get()) T.resetAt.set(now);
          T.mode.set(RETURN);
          T.modeAt.set(now);
        }
      }
    } else if (now - T.modeAt.get() >= RETURN_FOR) {
      T.origin.set(now);
      T.mode.set(AUTO);
      script(T, now);
      scheduleOnRN(setCurrent, AUTO_ROW);
    }
    T.clock.set(now);
  }, !reduced);

  /** Any touch stops the loop where it is: what has happened stays, what was scripted is dropped. */
  const touched = () => {
    if (reduced) return;
    const now = T.clock.get();
    T.lastTouch.set(now);
    if (T.mode.get() === USER) return;
    if (T.mode.get() === AUTO) {
      if (T.startAt.get() > now) T.startAt.set(NEVER);
      if (T.expandAt.get() > now) T.expandAt.set(NEVER);
      if (T.resetAt.get() > now) T.resetAt.set(NEVER);
    }
    T.buzzed.set(now - T.startAt.get() >= FLIGHT + FILL ? 1 : 0);
    T.mode.set(USER);
  };

  const download = (index: number) => {
    if (reduced) return;
    const now = T.clock.get();
    const sd = now - T.startAt.get();
    const sc = now - T.cancelAt.get();
    // One download at a time, and the island has to be back at rest.
    if (sd >= 0 && sc < 0 && sd < FLIGHT + FILL + SHRINK_AT + SHRINK_FOR) return;
    if (sc >= 0 && sc < CANCEL_FOR) return;
    if (sd >= 0 && sc < 0 && now < T.resetAt.get()) {
      T.prevRow.set(T.row.get());
      T.prevAt.set(now);
    }
    T.row.set(index);
    T.startAt.set(now);
    T.expandAt.set(NEVER);
    T.cancelAt.set(NEVER);
    T.resetAt.set(NEVER);
    T.buzzed.set(0);
    setCurrent(index);
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {});
  };

  /** While a download runs, a tap on the island expands it, and a tap on the open island closes it. */
  const toggleIsland = () => {
    if (reduced) return;
    const now = T.clock.get();
    const dl = now - T.startAt.get() - FLIGHT;
    if (dl < 0 || dl >= FILL || now >= T.cancelAt.get()) return;
    const se = now - T.expandAt.get();
    if (se >= 0 && se < HOLD) T.expandAt.set(now - HOLD);
    else if (se < 0 || se > HOLD + COLLAPSE_FOR) T.expandAt.set(now);
    else return;
    Haptics.selectionAsync().catch(() => {});
  };

  const cancel = () => {
    if (reduced) return;
    const now = T.clock.get();
    const dl = now - T.startAt.get() - FLIGHT;
    const se = now - T.expandAt.get();
    if (dl < 0 || dl >= FILL || now >= T.cancelAt.get()) return;
    if (se < 0.15 || se > HOLD) return toggleIsland();
    T.cancelAt.set(now);
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Rigid).catch(() => {});
  };

  const islandStyle = useAnimatedStyle(() => {
    const s = scene(T);
    const open = clamp01(s.expanded);
    return {
      width: islandWidth(s.compact, s.expanded, expandedWidth),
      height: REST_HEIGHT + (EXPANDED_HEIGHT - REST_HEIGHT) * Math.max(s.expanded, 0),
      borderRadius: REST_HEIGHT / 2 + (EXPANDED_RADIUS - REST_HEIGHT / 2) * open,
      transform: [{ scale: 1 + 0.07 * Math.sin(Math.PI * clamp01((s.dd - PULSE_AT) / PULSE_FOR)) }],
      boxShadow: [
        { offsetX: 0, offsetY: 4, blurRadius: 8, color: `rgba(0,0,0,${0.14 * open})` },
        { offsetX: 0, offsetY: 18, blurRadius: 40, color: `rgba(0,0,0,${0.22 * open})` },
      ],
    };
  });
  const compactStyle = useAnimatedStyle(() => {
    const s = scene(T);
    return { opacity: clamp01(s.compact * 2 - 1) * clamp01(1 - s.expanded * 3) * intro.get() };
  });
  // The ring's tail chases its head round until the stroke is gone, while the tick draws.
  const ringSpinStyle = useAnimatedStyle(() => ({
    transform: [{ rotate: `${360 * easeInOut(scene(T).dd / MORPH_FOR)}deg` }],
  }));
  const ringTrackProps = useAnimatedProps(() => ({ opacity: 1 - easeInOut(scene(T).dd / MORPH_FOR) }));
  const ringProps = useAnimatedProps(() => {
    const s = scene(T);
    return { strokeDashoffset: RING_LENGTH * (1 - s.p * (1 - easeInOut(s.dd / MORPH_FOR))) };
  });
  const tickProps = useAnimatedProps(() => {
    const drawn = easeOut((scene(T).dd - TICK_AT) / MORPH_FOR);
    return { strokeDashoffset: TICK_LENGTH * (1 - drawn), opacity: drawn > 0 ? 1 : 0 };
  });
  const expandedStyle = useAnimatedStyle(() => {
    const s = scene(T);
    return {
      opacity: clamp01(s.expanded * 2 - 1),
      transform: [{ translateX: (islandWidth(s.compact, s.expanded, expandedWidth) - expandedWidth) / 2 }],
    };
  });
  const barStyle = useAnimatedStyle(() => ({ width: `${scene(T).p * 100}%` }));

  const dotStyle = useAnimatedStyle(() => {
    const s = scene(T);
    const f = easeInOut(s.sd / FLIGHT);
    const fromY = listTop + ROW * (T.row.get() + 0.5);
    // A quadratic curve: straight up from the button, then bending in to the island.
    const controlY = centreY + 36;
    const u = 1 - f;
    const x = u * u * buttonX + 2 * u * f * buttonX + f * f * centreX;
    const y = u * u * fromY + 2 * u * f * controlY + f * f * centreY;
    const flying = s.sd > 0 && s.sd < FLIGHT;
    return {
      opacity: flying ? clamp01(s.sd / 0.06) * (1 - clamp01((f - 0.94) / 0.06)) : 0,
      transform: [{ translateX: x - DOT / 2 }, { translateY: y - DOT / 2 }, { scale: 1 - 0.4 * f }],
    };
  });

  const ghostStyle = useAnimatedStyle(() => {
    if (T.mode.get() !== AUTO) return { opacity: 0 };
    const t = T.clock.get() - T.origin.get();
    const first = t < (TAP_AT + EXPAND_AT) / 2;
    const g = ghostOf(t, first ? TAP_AT : EXPAND_AT);
    const toX = first ? buttonX : centreX;
    const toY = first ? listTop + ROW * (AUTO_ROW + 0.5) : centreY;
    const fromX = toX + (first ? 28 : 52);
    const fromY = toY + (first ? 72 : 104);
    return {
      opacity: g.alpha,
      transform: [
        { translateX: fromX + (toX - fromX) * g.k - GHOST / 2 },
        { translateY: fromY + (toY - fromY) * g.k - GHOST / 2 },
        { scale: 1 - 0.16 * g.press },
      ],
    };
  });

  const file = files[current] ?? files[0];

  return (
    <View style={styles.screen} onTouchStart={touched}>
      <StatusBar hidden />
      <View style={[styles.page, { paddingTop: top + 49 }]}>
        <View style={styles.nav}>
          <View style={styles.back}>
            <Ionicons name="chevron-back" size={22} color={ACCENT} style={styles.backIcon} />
            <Text style={styles.navText}>Shelf</Text>
          </View>
          <Text style={styles.navText}>Select</Text>
        </View>
        <Text style={styles.title}>Downloads</Text>
        <Text style={styles.subtitle}>{files.length} files · 180 MB</Text>
        <View style={styles.card}>
          {files.map((item, index) => (
            <FileRow key={item.name} file={item} index={index} T={T} onDownload={download} />
          ))}
        </View>
        <Text style={styles.footer}>Downloaded files are kept on this device and open without a connection.</Text>
      </View>

      <Animated.View style={[styles.dot, dotStyle]} pointerEvents="none" />

      <Animated.View style={[styles.island, { top }, islandStyle]}>
        <Pressable
          style={StyleSheet.absoluteFill}
          onPress={toggleIsland}
          accessibilityRole="button"
          accessibilityLabel={`Downloading ${file.name}`}
        />

        <Animated.View style={[styles.compact, compactStyle]} pointerEvents="none">
          <View style={styles.ringBox}>
            <Animated.View style={ringSpinStyle}>
              <Svg width={RING_BOX} height={RING_BOX}>
                <AnimatedCircle
                  cx={RING_BOX / 2}
                  cy={RING_BOX / 2}
                  r={RING_R}
                  stroke="rgba(255,255,255,0.24)"
                  strokeWidth={3}
                  fill="none"
                  animatedProps={ringTrackProps}
                />
                <AnimatedCircle
                  cx={RING_BOX / 2}
                  cy={RING_BOX / 2}
                  r={RING_R}
                  stroke={ACCENT_DARK}
                  strokeWidth={3}
                  strokeLinecap="round"
                  fill="none"
                  strokeDasharray={`${RING_LENGTH} ${RING_LENGTH}`}
                  transform={`rotate(-90 ${RING_BOX / 2} ${RING_BOX / 2})`}
                  animatedProps={ringProps}
                />
              </Svg>
            </Animated.View>
            <Svg width={RING_BOX} height={RING_BOX} style={StyleSheet.absoluteFill}>
              <AnimatedPath
                d={TICK}
                stroke={GREEN_DARK}
                strokeWidth={3}
                strokeLinecap="round"
                strokeLinejoin="round"
                fill="none"
                strokeDasharray={`${TICK_LENGTH} ${TICK_LENGTH}`}
                animatedProps={tickProps}
              />
            </Svg>
          </View>
          <View style={styles.percent}>
            <Digit T={T} total={100} place={100} lead size="large" />
            <Digit T={T} total={100} place={10} lead size="large" />
            <Digit T={T} total={100} place={1} size="large" />
            <Text style={styles.percentSign}>%</Text>
          </View>
        </Animated.View>

        <Animated.View style={[styles.expanded, { width: expandedWidth }, expandedStyle]} pointerEvents="box-none">
          <View style={styles.expandedText} pointerEvents="none">
            <Text style={styles.fileName} numberOfLines={1}>{file.name}</Text>
            <Readout T={T} file={file} />
            <View style={styles.bar}>
              <Animated.View style={[styles.barFill, barStyle]} />
            </View>
          </View>
          <Pressable style={styles.cancel} onPress={cancel} hitSlop={8} accessibilityRole="button" accessibilityLabel="Cancel download">
            <Ionicons name="close" size={20} color="#ffffff" />
          </Pressable>
        </Animated.View>
      </Animated.View>

      <Animated.View style={[styles.ghost, ghostStyle]} pointerEvents="none" />
    </View>
  );
}

/** One file: its type tile, name, size and the round button that downloads it. */
function FileRow({ file, index, T, onDownload }: { file: ShelfFile; index: number; T: Timeline; onDownload: (index: number) => void }) {
  const idleStyle = useAnimatedStyle(() => {
    const s = rowState(T, index);
    return { opacity: 1 - clamp01(Math.max(s.active, s.done)) };
  });
  const activeStyle = useAnimatedStyle(() => ({ opacity: rowState(T, index).active }));
  const ringProps = useAnimatedProps(() => ({ strokeDashoffset: BUTTON_LENGTH * (1 - rowState(T, index).p) }));
  const doneStyle = useAnimatedStyle(() => {
    const done = rowState(T, index).done;
    return { opacity: clamp01(done * 1.5), transform: [{ scale: 0.6 + 0.4 * done }] };
  });
  const sizeStyle = useAnimatedStyle(() => {
    const done = clamp01(rowState(T, index).done);
    return { opacity: 1 - done, transform: [{ translateY: -4 * done }] };
  });
  const savedStyle = useAnimatedStyle(() => {
    const done = clamp01(rowState(T, index).done);
    return { opacity: done, transform: [{ translateY: 4 * (1 - done) }] };
  });

  return (
    <View style={styles.row}>
      <View style={[styles.tile, { backgroundColor: file.tint }]}>
        <Text style={styles.tileText}>{file.tag}</Text>
      </View>
      <View style={[styles.rowBody, index > 0 && styles.rowRule]}>
        <View style={styles.rowText}>
          <Text style={styles.rowName} numberOfLines={1}>{file.name}</Text>
          <View style={styles.rowDetailBox}>
            <Animated.Text style={[styles.rowDetail, sizeStyle]} numberOfLines={1}>
              {file.size} · {file.kind}
            </Animated.Text>
            <Animated.Text style={[styles.rowDetail, styles.rowSaved, savedStyle]} numberOfLines={1}>
              Downloaded
            </Animated.Text>
          </View>
        </View>
        <Pressable
          style={styles.button}
          onPress={() => onDownload(index)}
          hitSlop={10}
          accessibilityRole="button"
          accessibilityLabel={`Download ${file.name}`}
        >
          <Animated.View style={[styles.buttonLayer, styles.buttonIdle, idleStyle]}>
            <Ionicons name="arrow-down" size={17} color={ACCENT} />
          </Animated.View>
          <Animated.View style={[styles.buttonLayer, activeStyle]}>
            <Svg width={BUTTON} height={BUTTON} style={StyleSheet.absoluteFill}>
              <Circle cx={BUTTON / 2} cy={BUTTON / 2} r={BUTTON_R} stroke="rgba(0,122,255,0.18)" strokeWidth={2.5} fill="none" />
              <AnimatedCircle
                cx={BUTTON / 2}
                cy={BUTTON / 2}
                r={BUTTON_R}
                stroke={ACCENT}
                strokeWidth={2.5}
                strokeLinecap="round"
                fill="none"
                strokeDasharray={`${BUTTON_LENGTH} ${BUTTON_LENGTH}`}
                transform={`rotate(-90 ${BUTTON / 2} ${BUTTON / 2})`}
                animatedProps={ringProps}
              />
            </Svg>
            <View style={styles.buttonStop} />
          </Animated.View>
          <Animated.View style={[styles.buttonLayer, styles.buttonDone, doneStyle]}>
            <Ionicons name="checkmark" size={18} color="#ffffff" />
          </Animated.View>
        </Pressable>
      </View>
    </View>
  );
}

const DIGITS = '0\n1\n2\n3\n4\n5\n6\n7\n8\n9\n0\n1\n2\n3\n4\n5\n6\n7\n8\n9';
const LARGE = { width: 9.6, height: 20 };
const SMALL = { width: 8.2, height: 18 };

/** One rolling digit of a readout: a strip of numerals behind a one-line window. */
function Digit({ T, total, place, lead = false, size }: { T: Timeline; total: number; place: number; lead?: boolean; size: 'large' | 'small' }) {
  const box = size === 'large' ? LARGE : SMALL;
  const style = useAnimatedStyle(() => {
    const v = sample(scene(T).dl, total);
    return {
      opacity: lead ? shown(v.prev, v.cur, place, v.k) : 1,
      transform: [{ translateY: -box.height * rolled(v.prev, v.cur, place, v.k) }],
    };
  });
  return (
    <View style={[styles.digit, box]}>
      <Animated.Text style={[size === 'large' ? styles.digitLarge : styles.digitSmall, { width: box.width }, style]}>{DIGITS}</Animated.Text>
    </View>
  );
}

/** "12.4 MB of 48 MB": the megabytes roll, and the line stays flush left while digits are missing. */
function Readout({ T, file }: { T: Timeline; file: ShelfFile }) {
  const total = Math.round(file.mb * 10);
  const style = useAnimatedStyle(() => {
    const v = sample(scene(T).dl, total);
    const missing = 2 - shown(v.prev, v.cur, 1000, v.k) - shown(v.prev, v.cur, 100, v.k);
    return { transform: [{ translateX: -SMALL.width * missing }] };
  });
  return (
    <Animated.View style={[styles.readout, style]}>
      <Digit T={T} total={total} place={1000} lead size="small" />
      <Digit T={T} total={total} place={100} lead size="small" />
      <Digit T={T} total={total} place={10} size="small" />
      <Text style={styles.readoutText}>.</Text>
      <Digit T={T} total={total} place={1} size="small" />
      <Text style={styles.readoutText}> MB of {file.size}</Text>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: PAGE },
  page: { flex: 1, paddingHorizontal: SIDE },
  nav: { height: 22, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginBottom: 10 },
  back: { flexDirection: 'row', alignItems: 'center' },
  backIcon: { marginLeft: -6, marginRight: 1 },
  navText: { color: ACCENT, fontSize: 17, lineHeight: 22, letterSpacing: -0.4 },
  title: { color: INK, fontSize: 34, lineHeight: 41, fontWeight: '700', letterSpacing: 0.4, height: 41 },
  subtitle: { color: MUTE, fontSize: 15, lineHeight: 20, height: 20, marginTop: 2, marginBottom: 20 },
  card: {
    backgroundColor: '#ffffff',
    borderRadius: 20,
    borderCurve: 'continuous',
    boxShadow: [
      { offsetX: 0, offsetY: 1, blurRadius: 2, color: 'rgba(0,0,0,0.04)' },
      { offsetX: 0, offsetY: 8, blurRadius: 24, color: 'rgba(0,0,0,0.05)' },
    ],
  },
  footer: { color: MUTE, fontSize: 13, lineHeight: 18, marginTop: 8, marginHorizontal: 16 },
  row: { height: ROW, flexDirection: 'row', alignItems: 'center', paddingLeft: 16 },
  tile: { width: 40, height: 40, borderRadius: 10, borderCurve: 'continuous', alignItems: 'center', justifyContent: 'center' },
  tileText: { color: '#ffffff', fontSize: 11, lineHeight: 14, fontWeight: '700', letterSpacing: 0.2 },
  rowBody: { flex: 1, height: '100%', flexDirection: 'row', alignItems: 'center', marginLeft: 12, paddingRight: 16 },
  rowRule: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: RULE },
  rowText: { flex: 1, paddingRight: 12 },
  rowName: { color: INK, fontSize: 17, lineHeight: 22, letterSpacing: -0.4 },
  rowDetailBox: { height: 18, marginTop: 1 },
  rowDetail: { position: 'absolute', left: 0, right: 0, top: 0, color: MUTE, fontSize: 13, lineHeight: 18 },
  rowSaved: { color: GREEN_INK },
  button: { width: BUTTON, height: BUTTON },
  buttonLayer: { ...StyleSheet.absoluteFill, borderRadius: BUTTON / 2, alignItems: 'center', justifyContent: 'center' },
  buttonIdle: { backgroundColor: 'rgba(0,122,255,0.12)' },
  buttonStop: { width: 8, height: 8, borderRadius: 2, backgroundColor: ACCENT },
  buttonDone: { backgroundColor: GREEN },

  dot: { position: 'absolute', left: 0, top: 0, width: DOT, height: DOT, borderRadius: DOT / 2, backgroundColor: ACCENT },
  island: { position: 'absolute', alignSelf: 'center', backgroundColor: '#000000', borderCurve: 'continuous', overflow: 'hidden' },
  compact: { ...StyleSheet.absoluteFill, height: REST_HEIGHT },
  ringBox: { position: 'absolute', left: 9, top: (REST_HEIGHT - RING_BOX) / 2, width: RING_BOX, height: RING_BOX },
  percent: { position: 'absolute', right: 11, top: (REST_HEIGHT - LARGE.height) / 2, flexDirection: 'row' },
  percentSign: { color: '#ffffff', fontSize: 15, lineHeight: 20, fontWeight: '600', marginLeft: 1 },
  digit: { overflow: 'hidden' },
  digitLarge: { color: '#ffffff', fontSize: 15, lineHeight: 20, fontWeight: '600', textAlign: 'center', fontVariant: ['tabular-nums'] },
  digitSmall: { color: 'rgba(235,235,245,0.6)', fontSize: 13, lineHeight: 18, textAlign: 'center', fontVariant: ['tabular-nums'] },
  expanded: { position: 'absolute', left: 0, top: 0, height: EXPANDED_HEIGHT, flexDirection: 'row', alignItems: 'center', paddingHorizontal: 20 },
  expandedText: { flex: 1, marginRight: 16 },
  fileName: { color: '#ffffff', fontSize: 17, lineHeight: 22, fontWeight: '600', letterSpacing: -0.4 },
  readout: { flexDirection: 'row', height: 18, marginTop: 2 },
  readoutText: { color: 'rgba(235,235,245,0.6)', fontSize: 13, lineHeight: 18 },
  bar: { height: 4, borderRadius: 2, backgroundColor: 'rgba(255,255,255,0.2)', marginTop: 12, overflow: 'hidden' },
  barFill: { height: 4, borderRadius: 2, backgroundColor: ACCENT_DARK },
  cancel: { width: 36, height: 36, borderRadius: 18, backgroundColor: 'rgba(255,255,255,0.16)', alignItems: 'center', justifyContent: 'center' },
  ghost: {
    position: 'absolute',
    left: 0,
    top: 0,
    width: GHOST,
    height: GHOST,
    borderRadius: GHOST / 2,
    backgroundColor: 'rgba(120,120,128,0.32)',
    borderWidth: 1.5,
    borderColor: 'rgba(255,255,255,0.85)',
  },
});
