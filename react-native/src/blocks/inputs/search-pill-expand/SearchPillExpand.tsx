import { Ionicons } from '@expo/vector-icons';
import * as Haptics from 'expo-haptics';
import { StatusBar } from 'expo-status-bar';
import { useEffect, useMemo, useRef, useState } from 'react';
import { Pressable, StyleSheet, Text, TextInput, View, useWindowDimensions } from 'react-native';
import Animated, {
  useAnimatedReaction,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
  type SharedValue,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';

import { useReducedMotionPreference } from '@/shared/useReducedMotionPreference';

type Person = { name: string; status: string; tint: string; ink: string };

type Props = {
  /** Plays the search by itself, in a loop: open, type, clear, cancel. */
  autoPlay?: boolean;
  /** The people the list shows. */
  people?: Person[];
  /** Called when the real field's text changes. */
  onQueryChange?: (query: string) => void;
};

const PEOPLE: Person[] = [
  { name: 'Daniel Reyes', status: 'Out of office until Monday', tint: '#e3ecff', ink: '#3b63c9' },
  { name: 'Emma Okafor', status: 'At the studio', tint: '#ffe8d9', ink: '#c2622b' },
  { name: 'Jonas Weller', status: 'Typing less, calling more', tint: '#e2f4e8', ink: '#2f8a52' },
  { name: 'Marcus Bell', status: 'Available', tint: '#ede7ff', ink: '#6b4fd1' },
  { name: 'Maya Lindqvist', status: 'On a call', tint: '#ffe3ea', ink: '#c6436a' },
  { name: 'Priya Nair', status: 'Back at 3 pm', tint: '#fff1cf', ink: '#a97a12' },
  { name: 'Sofia Brandt', status: 'Travelling this week', tint: '#ddf3f5', ink: '#1f8591' },
  { name: 'Tom Hartley', status: 'Do not disturb', tint: '#ececf0', ink: '#5c5c66' },
];

// One loop, in seconds: rest, a ghost tap on search, the pill opens, "ma" is typed and the list
// filters, the clear button empties the field, Cancel closes the pill, rest.
export const LOOP = 9;
const AUTO_QUERY = 'ma';
const T_OPEN = 0.9;
const T_KEY_1 = 2.2;
const T_KEY_2 = 2.8;
const T_CLEAR = 5.5;
const T_CANCEL = 6.9;
// After a touch the loop waits this long, closes the search and starts again.
const USER_HOLD_MS = 2000;
const RESUME_MS = 900;

// The morph's spring (response 0.5 s, damping 0.82) in closed form, so it can be read at any time.
const SPRING_ZW = 0.82 * ((2 * Math.PI) / 0.5);
const SPRING_WD = ((2 * Math.PI) / 0.5) * Math.sqrt(1 - 0.82 * 0.82);
const SPRING_END = 1.2;
const FILTER_S = 0.35;
const HAS_S = 0.18;
const FADE_S = 0.22;

const MARGIN = 16;
const HEADER_TOP = 8;
const HEADER_ROW = 44;
const BUTTON = 40;
const CANCEL_WIDTH = 58;
const CANCEL_GAP = 12;
const LIST_TOP = 92;
const LIST_SHIFT = 28;
const ROW_HEIGHT = 64;
const GHOST = 44;

const PAGE = '#f2f2f7';
const FILL = '#e4e4e9';
const INK = '#1c1c1e';
const MUTE = '#8e8e93';
const ACCENT = '#5856d6';

const clamp01 = (x: number) => {
  'worklet';
  return Math.min(1, Math.max(0, x));
};

const lerp = (a: number, b: number, k: number) => {
  'worklet';
  return a + (b - a) * k;
};

const ease = (x: number) => {
  'worklet';
  const k = clamp01(x);
  return k * k * (3 - 2 * k);
};

const springStep = (s: number) => {
  'worklet';
  if (s <= 0) return 0;
  if (s >= SPRING_END) return 1;
  return 1 - Math.exp(-SPRING_ZW * s) * (Math.cos(SPRING_WD * s) + (SPRING_ZW / SPRING_WD) * Math.sin(SPRING_WD * s));
};

/** When a row leaves in the loop: 0 never, 1 with the first letter, 2 with the second. */
const dropStep = (name: string) => {
  const lower = name.toLowerCase();
  if (!lower.includes(AUTO_QUERY[0])) return 1;
  return lower.includes(AUTO_QUERY) ? 0 : 2;
};

const autoOpen = (t: number) => {
  'worklet';
  if (t < T_OPEN) return 0;
  return t < T_CANCEL ? springStep(t - T_OPEN) : 1 - springStep(t - T_CANCEL);
};

const autoVis = (drop: number, t: number) => {
  'worklet';
  if (drop === 0) return 1;
  const at = drop === 1 ? T_KEY_1 : T_KEY_2;
  if (t < at) return 1;
  return t < T_CLEAR ? 1 - ease((t - at) / FILTER_S) : ease((t - T_CLEAR) / FILTER_S);
};

const autoHas = (t: number) => {
  'worklet';
  if (t < T_KEY_1) return 0;
  return t < T_CLEAR ? clamp01((t - T_KEY_1) / HAS_S) : 1 - clamp01((t - T_CLEAR) / HAS_S);
};

const autoLength = (t: number) => {
  'worklet';
  if (t < T_KEY_1 || t >= T_CLEAR) return 0;
  return t < T_KEY_2 ? 1 : 2;
};

/** The caret is lit for half a second after a key, then blinks once a second. */
const autoCaret = (t: number) => {
  'worklet';
  const key = t >= T_CLEAR ? T_CLEAR : t >= T_KEY_2 ? T_KEY_2 : t >= T_KEY_1 ? T_KEY_1 : T_OPEN;
  const phase = (t - key) % 1;
  if (phase < 0.5) return 1;
  if (phase < 0.58) return 1 - (phase - 0.5) / 0.08;
  return phase < 0.92 ? 0 : (phase - 0.92) / 0.08;
};

/** How visible the ghost finger is around a tap at `at`. */
const tapFade = (t: number, at: number) => {
  'worklet';
  const d = t - at;
  if (d < -0.4 || d > 0.4) return 0;
  if (d < -0.12) return (d + 0.4) / 0.28;
  return d < 0.12 ? 1 : 1 - (d - 0.12) / 0.28;
};

type Tween = { from: number; to: number; start: number };
type RowTween = { from: number[]; to: number[]; start: number };
type Mode = { auto: boolean; origin: number; reduced: boolean };

/** The loop clock and, for a real touch, the tweens the finger started. */
type Channels = {
  now: SharedValue<number>;
  mode: SharedValue<Mode>;
  open: SharedValue<Tween>;
  rows: SharedValue<RowTween>;
  has: SharedValue<Tween>;
  drops: number[];
};

const loopTime = (c: Channels) => {
  'worklet';
  const t = (c.now.get() - c.mode.get().origin) % LOOP;
  return t < 0 ? t + LOOP : t;
};

/** 0 is the round button, 1 the search pill. */
const openAt = (c: Channels) => {
  'worklet';
  const mode = c.mode.get();
  if (mode.auto) return autoOpen(loopTime(c));
  const tween = c.open.get();
  const since = c.now.get() - tween.start;
  return lerp(tween.from, tween.to, mode.reduced ? ease(since / FADE_S) : springStep(since));
};

/** 1 is a row at full height, 0 a row the query removed. */
const visAt = (c: Channels, index: number) => {
  'worklet';
  if (c.mode.get().auto) return autoVis(c.drops[index], loopTime(c));
  const tween = c.rows.get();
  return lerp(tween.from[index], tween.to[index], ease((c.now.get() - tween.start) / FILTER_S));
};

/** 1 while the field holds text: the clear button and the coloured letters. */
const hasAt = (c: Channels) => {
  'worklet';
  if (c.mode.get().auto) return autoHas(loopTime(c));
  const tween = c.has.get();
  return lerp(tween.from, tween.to, clamp01((c.now.get() - tween.start) / HAS_S));
};

const matches = (name: string, query: string) => name.toLowerCase().includes(query.trim().toLowerCase());

/**
 * A contacts page whose round search button grows into a search pill: its left edge springs to the
 * margin, Cancel slides in at the right, the title folds away and the list moves up. Typing filters
 * the rows and colours the letters that match.
 */
export function SearchPillExpand({ autoPlay = false, people = PEOPLE, onQueryChange }: Props) {
  const reduced = useReducedMotionPreference();
  const insets = useSafeAreaInsets();
  const { width } = useWindowDimensions();
  const loops = autoPlay && !reduced;

  // True from a touch until the loop takes the screen back.
  const [handed, setHanded] = useState(false);
  const isAuto = loops && !handed;
  const [autoLen, setAutoLen] = useState(0);
  const [isOpen, setIsOpen] = useState(false);
  const [typed, setTyped] = useState('');
  const [shown, setShown] = useState('');
  const idle = useRef<ReturnType<typeof setTimeout> | null>(null);

  const query = isAuto ? AUTO_QUERY.slice(0, autoLen) : typed;
  // The coloured letters keep the last query while they fade out.
  if (query !== '' && query !== shown) setShown(query);

  const count = people.length;
  const drops = useMemo(() => people.map((person) => dropStep(person.name)), [people]);
  const now = useSharedValue(0);
  const mode = useSharedValue<Mode>({ auto: loops, origin: 0, reduced });
  const open = useSharedValue<Tween>({ from: 0, to: 0, start: -10 });
  const rows = useSharedValue<RowTween>({ from: people.map(() => 1), to: people.map(() => 1), start: -10 });
  const has = useSharedValue<Tween>({ from: 0, to: 0, start: -10 });
  const c = useMemo<Channels>(() => ({ now, mode, open, rows, has, drops }), [now, mode, open, rows, has, drops]);

  // The clock follows wall time; a long frame is not clamped short, or the loop would fall behind.
  useFrameCallback((frame) => {
    now.set(now.get() + Math.min((frame.timeSincePreviousFrame ?? 0) / 1000, 1));
  });

  useAnimatedReaction(
    () => (c.mode.get().auto ? autoLength(loopTime(c)) : -1),
    (length, previous) => {
      if (length !== previous && length >= 0) scheduleOnRN(setAutoLen, length);
    },
  );

  /** Hands the screen to the finger, keeping every value where the loop had it. */
  const takeOver = () => {
    const state = mode.get();
    if (!state.auto) return;
    const t = loopTime(c);
    const at = now.get();
    const visible = drops.map((drop) => autoVis(drop, t));
    open.set({ from: autoOpen(t), to: t >= T_OPEN && t < T_CANCEL ? 1 : 0, start: at - 10 });
    rows.set({ from: visible, to: visible.map((value) => (value > 0.5 ? 1 : 0)), start: at - 10 });
    has.set({ from: autoHas(t), to: autoLength(t) > 0 ? 1 : 0, start: at - 10 });
    mode.set({ ...state, auto: false });
    setTyped(AUTO_QUERY.slice(0, autoLength(t)));
    setIsOpen(t >= T_OPEN && t < T_CANCEL);
    setHanded(true);
  };

  const filter = (text: string) => {
    const at = now.get();
    rows.set({ from: people.map((_, i) => visAt(c, i)), to: people.map((p) => (matches(p.name, text) ? 1 : 0)), start: at });
    has.set({ from: hasAt(c), to: text === '' ? 0 : 1, start: at });
    setTyped(text);
  };

  const setOpen = (value: boolean) => {
    open.set({ from: openAt(c), to: value ? 1 : 0, start: now.get() });
    setIsOpen(value);
  };

  /** Starts the loop from the resting screen. */
  const restart = () => {
    mode.set({ auto: true, origin: now.get(), reduced: false });
    setAutoLen(0);
    setHanded(false);
  };

  const rest = () => {
    filter('');
    setOpen(false);
  };

  // Called on every touch: the loop stops, and comes back once the screen has been left alone.
  const touched = () => {
    takeOver();
    if (idle.current) clearTimeout(idle.current);
    if (!loops) return;
    idle.current = setTimeout(() => {
      latest.current.rest();
      idle.current = setTimeout(() => latest.current.restart(), RESUME_MS);
    }, USER_HOLD_MS);
  };

  const latest = useRef({ rest, restart });
  useEffect(() => {
    latest.current = { rest, restart };
  });

  useEffect(() => {
    if (loops) {
      latest.current.restart();
    } else {
      mode.set({ auto: false, origin: 0, reduced });
      latest.current.rest();
    }
    return () => {
      if (idle.current) clearTimeout(idle.current);
    };
  }, [loops, reduced, mode]);

  const onSearch = () => {
    touched();
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {});
    setOpen(true);
  };
  const onCancel = () => {
    touched();
    Haptics.selectionAsync().catch(() => {});
    rest();
    onQueryChange?.('');
  };
  const onClear = () => {
    touched();
    filter('');
    onQueryChange?.('');
  };
  const onType = (text: string) => {
    touched();
    filter(text);
    onQueryChange?.(text);
  };

  const pillTop = insets.top + HEADER_TOP + (HEADER_ROW - BUTTON) / 2;
  const pillMiddle = pillTop + BUTTON / 2;
  const openRight = width - MARGIN - CANCEL_WIDTH - CANCEL_GAP;

  const pillStyle = useAnimatedStyle(() => {
    const p = openAt(c);
    // Reduced motion: the pill is laid out open and fades over the round button.
    const g = c.mode.get().reduced ? 1 : p;
    const left = lerp(width - MARGIN - BUTTON, MARGIN, g);
    return { left, width: lerp(width - MARGIN, openRight, g) - left, opacity: c.mode.get().reduced ? clamp01(p) : 1 };
  });
  const buttonStyle = useAnimatedStyle(() => ({ opacity: 1 - clamp01(openAt(c)) }));
  const titleStyle = useAnimatedStyle(() => {
    const p = openAt(c);
    return {
      opacity: 1 - clamp01(p * 2.2),
      transform: [{ translateY: c.mode.get().reduced ? 0 : -14 * p }],
    };
  });
  const glassDarkStyle = useAnimatedStyle(() => {
    const p = clamp01(openAt(c));
    return { opacity: c.mode.get().reduced ? 0 : 1 - p, transform: [{ scale: lerp(1, 0.85, p) }] };
  });
  const glassMuteStyle = useAnimatedStyle(() => {
    const p = clamp01(openAt(c));
    return { opacity: c.mode.get().reduced ? 1 : p, transform: [{ scale: lerp(1, 0.85, p) }] };
  });
  const fieldStyle = useAnimatedStyle(() => ({
    opacity: c.mode.get().reduced ? 1 : clamp01((openAt(c) - 0.55) / 0.45),
  }));
  const caretStyle = useAnimatedStyle(() => {
    if (!c.mode.get().auto) return { opacity: 0 };
    const t = loopTime(c);
    return { opacity: t > T_OPEN + 0.35 && t < T_CANCEL ? autoCaret(t) : 0 };
  });
  const clearStyle = useAnimatedStyle(() => {
    const h = hasAt(c);
    return { opacity: h, transform: [{ scale: lerp(0.6, 1, h) }] };
  });
  const cancelStyle = useAnimatedStyle(() => {
    const p = openAt(c);
    return {
      opacity: clamp01((p - 0.35) / 0.65),
      transform: [{ translateX: c.mode.get().reduced ? 0 : (1 - p) * 28 }],
    };
  });
  const listStyle = useAnimatedStyle(() => ({ transform: [{ translateY: -LIST_SHIFT * openAt(c) }] }));
  const cardStyle = useAnimatedStyle(() => {
    let total = 0;
    for (let i = 0; i < count; i++) total += visAt(c, i);
    return { height: ROW_HEIGHT * total, opacity: clamp01(total * 4) };
  });
  const emptyStyle = useAnimatedStyle(() => {
    let total = 0;
    for (let i = 0; i < count; i++) total += visAt(c, i);
    return { opacity: 1 - clamp01(total * 2) };
  });
  const ghostStyle = useAnimatedStyle(() => {
    if (!c.mode.get().auto) return { opacity: 0 };
    const t = loopTime(c);
    const at = t < (T_OPEN + T_CLEAR) / 2 ? T_OPEN : t < (T_CLEAR + T_CANCEL) / 2 ? T_CLEAR : T_CANCEL;
    const x =
      at === T_OPEN ? width - MARGIN - BUTTON / 2 : at === T_CLEAR ? openRight - 19 : width - MARGIN - CANCEL_WIDTH / 2;
    const fade = tapFade(t, at);
    const press = Math.max(0, 1 - Math.abs(t - at) / 0.14);
    return {
      opacity: fade,
      transform: [
        { translateX: x - GHOST / 2 },
        { translateY: pillMiddle - GHOST / 2 + (t < at ? (1 - fade) * 10 : 0) },
        { scale: 1.1 - 0.25 * press },
      ],
    };
  });

  const live = !isAuto && isOpen;

  return (
    <View style={styles.screen} onTouchStart={touched}>
      <StatusBar style="dark" />

      <Animated.View style={[styles.header, { top: insets.top + HEADER_TOP }, titleStyle]} pointerEvents="none">
        <Text style={styles.title}>People</Text>
        <Text style={styles.subtitle}>{count} contacts in Linea</Text>
      </Animated.View>

      <Animated.View style={[styles.list, { top: insets.top + LIST_TOP }, listStyle]}>
        <Animated.Text style={[styles.empty, emptyStyle]}>No one matches “{shown.trim()}”</Animated.Text>
        <Animated.View style={[styles.card, cardStyle]}>
          {people.map((person, i) => (
            <Row key={person.name} index={i} person={person} channels={c} query={shown} />
          ))}
        </Animated.View>
      </Animated.View>

      {reduced ? (
        <Animated.View style={[styles.pill, styles.button, { top: pillTop, left: width - MARGIN - BUTTON }, buttonStyle]}>
          <Ionicons name="search" size={20} color={INK} />
        </Animated.View>
      ) : null}

      <Animated.View style={[styles.pill, { top: pillTop }, pillStyle]}>
        <Animated.View style={[styles.glass, glassDarkStyle]}>
          <Ionicons name="search" size={20} color={INK} />
        </Animated.View>
        <Animated.View style={[styles.glass, glassMuteStyle]}>
          <Ionicons name="search" size={20} color={MUTE} />
        </Animated.View>

        <Animated.View style={[styles.field, fieldStyle]} pointerEvents={live ? 'auto' : 'none'}>
          {live ? (
            <TextInput
              style={styles.input}
              value={typed}
              onChangeText={onType}
              placeholder="Search"
              placeholderTextColor={MUTE}
              selectionColor={ACCENT}
              autoFocus
              autoCorrect={false}
              autoCapitalize="none"
              returnKeyType="search"
              accessibilityLabel="Search people"
            />
          ) : (
            <>
              <Text style={styles.query}>{query}</Text>
              <Animated.View style={[styles.caret, caretStyle]} />
              {query === '' ? <Text style={styles.placeholder}>Search</Text> : null}
            </>
          )}
        </Animated.View>

        {live ? null : (
          <Pressable style={StyleSheet.absoluteFill} onPress={onSearch} accessibilityRole="button" accessibilityLabel="Search" />
        )}

        <Animated.View style={[styles.clear, clearStyle]} pointerEvents={query === '' ? 'none' : 'auto'}>
          <Pressable style={styles.clearHit} hitSlop={10} onPress={onClear} accessibilityRole="button" accessibilityLabel="Clear text">
            <Ionicons name="close" size={13} color="#ffffff" />
          </Pressable>
        </Animated.View>
      </Animated.View>

      <Animated.View style={[styles.cancel, { top: pillTop }, cancelStyle]} pointerEvents={isAuto || isOpen ? 'auto' : 'none'}>
        <Pressable style={styles.cancelHit} onPress={onCancel} accessibilityRole="button">
          <Text style={styles.cancelText} numberOfLines={1}>Cancel</Text>
        </Pressable>
      </Animated.View>

      <Animated.View style={[styles.ghost, ghostStyle]} pointerEvents="none" />
    </View>
  );
}

function initials(name: string) {
  return name.split(' ').map((part) => part[0]).join('').slice(0, 2).toUpperCase();
}

/** One person. The row's height and opacity follow the filter; rows above it decide where it sits. */
function Row({ index, person, channels, query }: { index: number; person: Person; channels: Channels; query: string }) {
  const rowStyle = useAnimatedStyle(() => {
    let above = 0;
    for (let i = 0; i < index; i++) above += visAt(channels, i);
    const v = visAt(channels, index);
    return { height: ROW_HEIGHT * v, opacity: v, transform: [{ translateY: ROW_HEIGHT * above }] };
  });
  // The first row left in the list has no rule over it.
  const ruleStyle = useAnimatedStyle(() => {
    let above = 0;
    for (let i = 0; i < index; i++) above += visAt(channels, i);
    return { opacity: clamp01(above) };
  });
  const markStyle = useAnimatedStyle(() => ({ opacity: hasAt(channels) }));

  const needle = query.trim().toLowerCase();
  const found = needle === '' ? -1 : person.name.toLowerCase().indexOf(needle);

  return (
    <Animated.View style={[styles.row, rowStyle]}>
      <View style={styles.rowInner}>
        <View style={[styles.avatar, { backgroundColor: person.tint }]}>
          <Text style={[styles.initials, { color: person.ink }]}>{initials(person.name)}</Text>
        </View>
        <View style={styles.rowBody}>
          <Animated.View style={[styles.rule, ruleStyle]} />
          <View>
            <Text style={styles.name} numberOfLines={1}>{person.name}</Text>
            {found >= 0 ? (
              <Animated.Text style={[styles.name, styles.mark, markStyle]} numberOfLines={1}>
                {person.name.slice(0, found)}
                <Text style={styles.markOn}>{person.name.slice(found, found + needle.length)}</Text>
                {person.name.slice(found + needle.length)}
              </Animated.Text>
            ) : null}
          </View>
          <Text style={styles.status} numberOfLines={1}>{person.status}</Text>
        </View>
      </View>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: PAGE },
  header: { position: 'absolute', left: MARGIN, right: MARGIN + BUTTON + 12 },
  title: { color: '#000000', fontSize: 34, lineHeight: 44, fontWeight: '700', letterSpacing: 0.4 },
  subtitle: { color: MUTE, fontSize: 15, lineHeight: 20, marginTop: 2 },

  pill: { position: 'absolute', height: BUTTON, borderRadius: BUTTON / 2, backgroundColor: FILL, overflow: 'hidden' },
  button: { width: BUTTON, alignItems: 'center', justifyContent: 'center' },
  glass: { position: 'absolute', left: 0, top: 0, width: BUTTON, height: BUTTON, alignItems: 'center', justifyContent: 'center' },
  field: { position: 'absolute', left: 38, right: 34, top: 0, height: BUTTON, flexDirection: 'row', alignItems: 'center' },
  input: { flex: 1, height: BUTTON, padding: 0, color: INK, fontSize: 17, letterSpacing: -0.4 },
  query: { color: INK, fontSize: 17, lineHeight: 22, letterSpacing: -0.4 },
  caret: { width: 2, height: 22, borderRadius: 1, backgroundColor: ACCENT, marginRight: 1 },
  placeholder: { color: MUTE, fontSize: 17, lineHeight: 22, letterSpacing: -0.4 },
  clear: { position: 'absolute', right: 10, top: (BUTTON - 18) / 2, width: 18, height: 18 },
  clearHit: { width: 18, height: 18, borderRadius: 9, backgroundColor: '#aeaeb2', alignItems: 'center', justifyContent: 'center' },
  cancel: { position: 'absolute', right: MARGIN, width: CANCEL_WIDTH, height: BUTTON },
  cancelHit: { flex: 1, alignItems: 'flex-end', justifyContent: 'center' },
  cancelText: { color: ACCENT, fontSize: 17, lineHeight: 22, letterSpacing: -0.4 },

  list: { position: 'absolute', left: MARGIN, right: MARGIN },
  empty: { position: 'absolute', left: 0, right: 0, top: 24, textAlign: 'center', color: MUTE, fontSize: 15, lineHeight: 20 },
  card: {
    backgroundColor: '#ffffff',
    borderRadius: 22,
    borderCurve: 'continuous',
    boxShadow: [
      { offsetX: 0, offsetY: 1, blurRadius: 2, color: 'rgba(0,0,0,0.04)' },
      { offsetX: 0, offsetY: 8, blurRadius: 24, color: 'rgba(0,0,0,0.05)' },
    ],
  },
  row: { position: 'absolute', left: 0, right: 0, top: 0, overflow: 'hidden' },
  rowInner: { height: ROW_HEIGHT, flexDirection: 'row', alignItems: 'center', paddingLeft: 16 },
  avatar: { width: 40, height: 40, borderRadius: 20, alignItems: 'center', justifyContent: 'center' },
  initials: { fontSize: 15, lineHeight: 20, fontWeight: '600', letterSpacing: -0.2 },
  rowBody: { flex: 1, height: ROW_HEIGHT, marginLeft: 12, paddingRight: 16, justifyContent: 'center' },
  rule: { position: 'absolute', left: 0, right: 0, top: 0, height: StyleSheet.hairlineWidth, backgroundColor: 'rgba(60,60,67,0.29)' },
  name: { color: INK, fontSize: 17, lineHeight: 22, fontWeight: '500', letterSpacing: -0.4 },
  mark: { position: 'absolute', left: 0, top: 0, color: 'transparent' },
  markOn: { color: ACCENT },
  status: { color: MUTE, fontSize: 14, lineHeight: 19, marginTop: 1, letterSpacing: -0.15 },

  ghost: {
    position: 'absolute',
    left: 0,
    top: 0,
    width: GHOST,
    height: GHOST,
    borderRadius: GHOST / 2,
    backgroundColor: 'rgba(60,60,67,0.2)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.6)',
  },
});
