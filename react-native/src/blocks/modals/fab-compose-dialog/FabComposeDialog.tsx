// "Today" in an invented reminders app, Tally. The round + button is the dialog: one shape travels to the
// centre while its size, corner radius and colour follow one spring, and travels back when it closes.
import * as Haptics from 'expo-haptics';
import { StatusBar } from 'expo-status-bar';
import { useState } from 'react';
import { Pressable, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import Animated, {
  interpolateColor,
  useAnimatedReaction,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
  type SharedValue,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN, scheduleOnUI } from 'react-native-worklets';

import { useReducedMotionPreference } from '@/shared/useReducedMotionPreference';

import {
  clamp01,
  easeInOut,
  ghostAlphaAt,
  ghostTravelAt,
  insertAt,
  listAlphaAt,
  LOOP,
  morphAt,
  pressAt,
  RESUME_AFTER,
  SAMPLE,
  spring,
  T,
  typedAt,
} from './motion';

export { LOOP } from './motion';

export type FabComposeDialogProps = {
  /** Plays the 9 s loop until a finger takes over; it resumes 2 s after the last touch. */
  autoPlay?: boolean;
  /** Add was pressed with this title. */
  onAdd?: (title: string) => void;
};

const ACCENT = '#5856D6';
const PAGE = '#F2F2F7';
const INK = '#000000';
const SECONDARY = 'rgba(60,60,67,0.6)';
const TERTIARY = 'rgba(60,60,67,0.3)';
const HAIRLINE = 'rgba(60,60,67,0.29)';
const FILL = 'rgba(118,118,128,0.12)';

const FAB = 56;
const FAB_RADIUS = 28;
const DIALOG_RADIUS = 22;
const DIALOG_H = 188;
const BUTTONS_TOP = 124;
const ROW = 52;
const GHOST = 44;
/** Rows a visitor can add before Add only closes the dialog. */
const MAX_ADDED = 3;
const ADDED = [1, 2, 3] as const;

const REMINDERS = [
  { title: 'Water the ferns', time: '8:00' },
  { title: 'Send the March invoice', time: '9:30' },
  { title: 'Pick up dry cleaning', time: '12:15' },
  { title: 'Book the train tickets', time: '3:00' },
  { title: 'Renew library card', time: '6:45' },
] as const;

const MODE_AUTO = 0;
const MODE_MANUAL = 1;
const MODE_RETURN = 2;
const OPEN = 0;
const CANCEL = 1;
const ADD = 2;

function tick() {
  if (process.env.EXPO_OS !== 'web') Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {});
}

function success() {
  if (process.env.EXPO_OS !== 'web') Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {});
}

export function FabComposeDialog({ autoPlay = true, onAdd }: FabComposeDialogProps) {
  const { width, height } = useWindowDimensions();
  const insets = useSafeAreaInsets();
  const reduced = useReducedMotionPreference();
  const playing = autoPlay && !reduced;

  const dialogW = Math.min(width - 64, 320);
  const fabX = width - 20 - FAB / 2;
  const fabY = height - Math.max(insets.bottom, 16) - 20 - FAB / 2;
  const midX = width / 2;
  const midY = height / 2;
  const buttonW = (dialogW - 40 - 12) / 2;
  const addX = midX + dialogW / 2 - 20 - buttonW / 2;
  const addY = midY - DIALOG_H / 2 + BUTTONS_TOP + 22;

  const [checked, setChecked] = useState<readonly number[]>([]);
  const [open, setOpen] = useState(false);

  // One clock. In autoPlay everything below is a function of the loop time; after a touch the
  // same values follow three small tweens that start where the loop left them.
  const now = useSharedValue(0);
  const origin = useSharedValue(0);
  const mode = useSharedValue(playing ? MODE_AUTO : MODE_MANUAL);
  const lastTouch = useSharedValue(0);
  const returnAt = useSharedValue(0);
  const morphFrom = useSharedValue(0);
  const morphTo = useSharedValue(0);
  const morphStart = useSharedValue(0);
  const addedFrom = useSharedValue(0);
  const addedTo = useSharedValue(0);
  const addedStart = useSharedValue(0);
  const fadeFrom = useSharedValue(1);
  const fadeTo = useSharedValue(1);
  const fadeStart = useSharedValue(0);
  const typeStart = useSharedValue(Infinity);

  /** 0 the button, 1 the dialog. */
  const morph = useSharedValue(0);
  /** Rows added to the top of the list; the fraction is the row sliding in. */
  const added = useSharedValue(0);
  const listAlpha = useSharedValue(1);
  const typed = useSharedValue(0);
  const blink = useSharedValue(1);
  const addPress = useSharedValue(0);
  const ghostX = useSharedValue(fabX);
  const ghostY = useSharedValue(fabY);
  const ghostAlpha = useSharedValue(0);
  const ghostScale = useSharedValue(1);

  const resetList = () => setChecked([]);
  const report = () => {
    success();
    onAdd?.(SAMPLE);
  };

  /** A finger is on the screen: the loop stops where it is and the tweens carry on from there. */
  const touch = () => {
    'worklet';
    const at = now.get();
    lastTouch.set(at);
    if (mode.get() === MODE_RETURN) {
      mode.set(MODE_MANUAL);
      fadeFrom.set(listAlpha.get());
      fadeTo.set(1);
      fadeStart.set(at);
      return;
    }
    if (mode.get() !== MODE_AUTO) return;
    const t = (((at - origin.get()) % LOOP) + LOOP) % LOOP;
    morphFrom.set(morph.get());
    morphTo.set(t >= T.tapOpen && t < T.tapAdd ? 1 : 0);
    morphStart.set(at);
    addedFrom.set(added.get());
    addedTo.set(t >= T.insert && t < T.swap ? 1 : 0);
    addedStart.set(at);
    fadeFrom.set(listAlpha.get());
    fadeTo.set(1);
    fadeStart.set(at);
    typeStart.set(t >= T.tapOpen && t < T.tapAdd ? at - (t - T.typeStart) : Infinity);
    mode.set(MODE_MANUAL);
  };

  const act = (kind: number) => {
    'worklet';
    touch();
    const at = now.get();
    if (kind === OPEN) {
      if (morphTo.get() !== 0) return;
      morphFrom.set(morph.get());
      morphTo.set(1);
      morphStart.set(at);
      typeStart.set(at + (reduced ? 0 : 0.5));
      scheduleOnRN(tick);
      return;
    }
    if (morphTo.get() !== 1) return;
    morphFrom.set(morph.get());
    morphTo.set(0);
    morphStart.set(at);
    if (kind !== ADD) return;
    if (addedTo.get() < MAX_ADDED) {
      addedFrom.set(added.get());
      addedTo.set(addedTo.get() + 1);
      addedStart.set(at + 0.2);
    }
    scheduleOnRN(report);
  };

  useFrameCallback((frame) => {
    // Wall time: a stalled frame must not slow the loop down.
    const dt = Math.min(frame.timeSincePreviousFrame ?? 16, 1000) / 1000;
    const at = now.get() + dt;
    now.set(at);

    if (!playing && mode.get() !== MODE_MANUAL) {
      // autoPlay went away (reduced motion was switched on): rest, loop stopped.
      morphFrom.set(0);
      morphTo.set(0);
      addedFrom.set(0);
      addedTo.set(0);
      fadeFrom.set(1);
      fadeTo.set(1);
      typeStart.set(Infinity);
      mode.set(MODE_MANUAL);
    }

    if (mode.get() === MODE_AUTO) {
      const t = (((at - origin.get()) % LOOP) + LOOP) % LOOP;
      morph.set(morphAt(t));
      added.set(insertAt(t));
      listAlpha.set(listAlphaAt(t));
      typed.set(typedAt(t));
      blink.set(t % 1 < 0.55 ? 1 : 0);
      addPress.set(pressAt(t, T.tapAdd));
      const second = t > (T.tapOpen + T.tapAdd) / 2;
      const tap = second ? T.tapAdd : T.tapOpen;
      const travel = ghostTravelAt(t, tap);
      ghostAlpha.set(ghostAlphaAt(t, tap));
      ghostX.set((second ? addX : fabX) + travel * 18);
      ghostY.set((second ? addY : fabY) + travel * 26);
      ghostScale.set(1 - 0.16 * pressAt(t, tap));
      return;
    }

    if (mode.get() === MODE_MANUAL && playing && at - lastTouch.get() >= RESUME_AFTER) {
      // Nobody touched it for a while: close, fade the list and pick the loop up where it resets.
      mode.set(MODE_RETURN);
      returnAt.set(at);
      if (morphTo.get() !== 0) {
        morphFrom.set(morph.get());
        morphTo.set(0);
        morphStart.set(at);
      }
      fadeFrom.set(listAlpha.get());
      fadeTo.set(0);
      fadeStart.set(at);
    }
    if (mode.get() === MODE_RETURN && at - returnAt.get() >= 0.7) {
      addedFrom.set(0);
      addedTo.set(0);
      added.set(0);
      morph.set(0);
      typed.set(0);
      typeStart.set(Infinity);
      origin.set(at - T.swap);
      mode.set(MODE_AUTO);
      scheduleOnRN(resetList);
      return;
    }

    const morphTau = at - morphStart.get();
    const morphed = reduced ? clamp01(morphTau / 0.2) : spring(morphTau);
    const value = morphFrom.get() + (morphTo.get() - morphFrom.get()) * morphed;
    morph.set(value);
    added.set(
      addedFrom.get() + (addedTo.get() - addedFrom.get()) * easeInOut((at - addedStart.get()) / (reduced ? 0.2 : T.insertFor)),
    );
    listAlpha.set(fadeFrom.get() + (fadeTo.get() - fadeFrom.get()) * easeInOut((at - fadeStart.get()) / 0.3));
    const shown = morphTo.get() === 1 || value > 0.02;
    if (!shown) typeStart.set(Infinity);
    const letters = reduced ? SAMPLE.length : Math.floor((at - typeStart.get()) / T.char) + 1;
    typed.set(shown && at >= typeStart.get() ? Math.max(0, Math.min(SAMPLE.length, letters)) : 0);
    blink.set(at % 1 < 0.55 ? 1 : 0);
    addPress.set(0);
    ghostAlpha.set(0);
  });

  // The dialog takes touches only while it is the dialog.
  useAnimatedReaction(
    () => morph.get() > 0.5,
    (isOpen, was) => {
      if (isOpen !== was) scheduleOnRN(setOpen, isOpen);
    },
  );

  const pageStyle = useAnimatedStyle(() => ({
    transform: [{ scale: reduced ? 1 : 1 - 0.04 * clamp01(morph.get()) }],
  }));
  const cardStyle = useAnimatedStyle(() => ({
    height: (REMINDERS.length + added.get()) * ROW,
    opacity: listAlpha.get(),
  }));
  const baseStyle = useAnimatedStyle(() => ({ transform: [{ translateY: added.get() * ROW }] }));
  const backdropStyle = useAnimatedStyle(() => ({ opacity: 0.3 * clamp01(morph.get()) }));
  /** The travelling shape. Reduced motion keeps it a dialog and only fades it. */
  const shapeStyle = useAnimatedStyle(() => {
    const m = reduced ? 1 : morph.get();
    const w = FAB + (dialogW - FAB) * m;
    const h = FAB + (DIALOG_H - FAB) * m;
    return {
      left: fabX + (midX - fabX) * m - w / 2,
      top: fabY + (midY - fabY) * m - h / 2,
      width: w,
      height: h,
      borderRadius: FAB_RADIUS + (DIALOG_RADIUS - FAB_RADIUS) * m,
      opacity: reduced ? clamp01(morph.get()) : 1,
    };
  });
  const colourStyle = useAnimatedStyle(() => ({
    backgroundColor: interpolateColor(reduced ? 1 : clamp01(morph.get()), [0, 1], [ACCENT, '#FFFFFF']),
  }));
  const plusStyle = useAnimatedStyle(() => ({
    opacity: reduced ? 0 : 1 - clamp01(morph.get() / 0.4),
    transform: [{ rotate: `${45 * morph.get()}deg` }],
  }));
  const contentStyle = useAnimatedStyle(() => {
    const m = reduced ? 1 : morph.get();
    return {
      // Last 40 % of the morph.
      opacity: reduced ? 1 : clamp01((m - 0.6) / 0.4),
      transform: [{ translateX: ((dialogW - FAB) * (m - 1)) / 2 }, { translateY: ((DIALOG_H - FAB) * (m - 1)) / 2 }],
    };
  });
  const placeholderStyle = useAnimatedStyle(() => ({ opacity: typed.get() > 0 ? 0 : 1 }));
  const cursorStyle = useAnimatedStyle(() => ({ opacity: blink.get() }));
  const addStyle = useAnimatedStyle(() => ({ opacity: 1 - 0.35 * addPress.get() }));
  const ghostStyle = useAnimatedStyle(() => ({
    opacity: ghostAlpha.get(),
    transform: [
      { translateX: ghostX.get() - GHOST / 2 },
      { translateY: ghostY.get() - GHOST / 2 },
      { scale: ghostScale.get() },
    ],
  }));

  const toggle = (index: number) => {
    if (open) return;
    tick();
    setChecked((list) => (list.includes(index) ? list.filter((item) => item !== index) : [...list, index]));
  };

  return (
    <View style={styles.screen} onTouchStart={() => scheduleOnUI(touch)}>
      <StatusBar style="dark" />

      <Animated.View style={[styles.page, { paddingTop: insets.top + 28 }, pageStyle]}>
        <Text style={styles.date}>Wednesday, December 16</Text>
        <Text style={styles.title}>Today</Text>
        <Animated.View style={[styles.card, cardStyle]}>
          {ADDED.map((slot) => (
            <AddedRow key={slot} slot={slot} added={added} />
          ))}
          <Animated.View style={[styles.rows, baseStyle]}>
            {REMINDERS.map((reminder, index) => {
              const done = checked.includes(index);
              return (
                <Pressable
                  key={reminder.title}
                  style={styles.row}
                  onPress={() => toggle(index)}
                  accessibilityRole="checkbox"
                  accessibilityState={{ checked: done }}
                  accessibilityLabel={reminder.title}
                >
                  <View style={[styles.check, done && styles.checkOn]}>{done ? <View style={styles.checkMark} /> : null}</View>
                  <Text style={[styles.rowTitle, done && styles.rowDone]} numberOfLines={1}>
                    {reminder.title}
                  </Text>
                  <Text style={styles.rowTime}>{reminder.time}</Text>
                  {index < REMINDERS.length - 1 ? <View style={styles.separator} /> : null}
                </Pressable>
              );
            })}
          </Animated.View>
        </Animated.View>
      </Animated.View>

      <Animated.View style={[styles.backdrop, backdropStyle]} pointerEvents={open ? 'auto' : 'none'}>
        <Pressable style={StyleSheet.absoluteFill} onPress={() => scheduleOnUI(act, CANCEL)} accessibilityLabel="Close" />
      </Animated.View>

      {/* Reduced motion: the button stays where it is and the dialog fades over the page. */}
      {reduced ? (
        <View style={[styles.shape, styles.shadow, styles.still, { left: fabX - FAB / 2, top: fabY - FAB / 2 }]}>
          <Plus />
        </View>
      ) : null}

      <Animated.View style={[styles.shape, styles.shadow, shapeStyle, colourStyle]} pointerEvents="none" />
      <Animated.View style={[styles.shape, styles.clip, shapeStyle]} pointerEvents={open ? 'auto' : 'none'}>
        <Animated.View style={plusStyle}>
          <Plus />
        </Animated.View>
        <Animated.View style={[styles.dialog, { width: dialogW }, contentStyle]}>
          <Text style={styles.dialogTitle}>New reminder</Text>
          <View style={styles.field}>
            <Animated.Text style={[styles.placeholder, placeholderStyle]}>Title</Animated.Text>
            <TypedText typed={typed} />
            <Animated.View style={[styles.cursor, cursorStyle]} />
          </View>
          <View style={styles.buttons}>
            <Pressable
              style={({ pressed }) => [styles.button, styles.cancel, pressed && styles.pressed]}
              onPress={() => scheduleOnUI(act, CANCEL)}
              accessibilityRole="button"
            >
              <Text style={styles.cancelLabel}>Cancel</Text>
            </Pressable>
            <Pressable
              style={({ pressed }) => [styles.buttonSlot, pressed && styles.pressed]}
              onPress={() => scheduleOnUI(act, ADD)}
              accessibilityRole="button"
            >
              <Animated.View style={[styles.button, styles.add, addStyle]}>
                <Text style={styles.addLabel}>Add</Text>
              </Animated.View>
            </Pressable>
          </View>
        </Animated.View>
      </Animated.View>

      {open ? null : (
        <Pressable
          style={[styles.fabHit, { left: fabX - FAB / 2, top: fabY - FAB / 2 }]}
          onPress={() => scheduleOnUI(act, OPEN)}
          accessibilityRole="button"
          accessibilityLabel="New reminder"
        />
      )}

      <Animated.View style={[styles.ghost, ghostStyle]} pointerEvents="none" />
    </View>
  );
}

function Plus() {
  return (
    <View style={styles.plus}>
      <View style={styles.plusBar} />
      <View style={[styles.plusBar, styles.plusUp]} />
    </View>
  );
}

/** One of the rows Add puts on top of the list: above the card until its turn, then pushed down by the next. */
function AddedRow({ slot, added }: { slot: number; added: SharedValue<number> }) {
  const style = useAnimatedStyle(() => ({
    opacity: clamp01(added.get() - (slot - 1)),
    transform: [{ translateY: (added.get() - slot) * ROW }],
  }));
  return (
    <Animated.View style={[styles.row, styles.addedRow, style]}>
      <View style={styles.check} />
      <Text style={styles.rowTitle} numberOfLines={1}>
        {SAMPLE}
      </Text>
      <Text style={styles.rowTime}>Today</Text>
      <View style={styles.separator} />
    </Animated.View>
  );
}

/** The letters typed so far. Its own component, so a letter re-renders one line of text and nothing else. */
function TypedText({ typed }: { typed: SharedValue<number> }) {
  const [count, setCount] = useState(0);
  useAnimatedReaction(
    () => typed.get(),
    (value, last) => {
      if (value !== last) scheduleOnRN(setCount, value);
    },
  );
  return <Text style={styles.typed}>{SAMPLE.slice(0, count)}</Text>;
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: PAGE },
  page: { ...StyleSheet.absoluteFill, paddingHorizontal: 16 },
  date: { marginLeft: 4, fontSize: 15, lineHeight: 20, color: SECONDARY },
  title: { marginLeft: 4, marginTop: 2, fontSize: 34, lineHeight: 41, fontWeight: '700', letterSpacing: 0.4, color: INK },
  card: { marginTop: 16, borderRadius: 14, borderCurve: 'continuous', backgroundColor: '#FFFFFF', overflow: 'hidden' },
  rows: { position: 'absolute', left: 0, right: 0, top: 0 },
  row: { height: ROW, flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16 },
  addedRow: { position: 'absolute', left: 0, right: 0, top: 0 },
  check: {
    width: 24,
    height: 24,
    borderRadius: 12,
    borderWidth: 1.5,
    borderColor: '#C7C7CC',
    alignItems: 'center',
    justifyContent: 'center',
  },
  checkOn: { borderColor: ACCENT, backgroundColor: ACCENT },
  checkMark: {
    width: 6,
    height: 11,
    marginTop: -2,
    borderRightWidth: 2,
    borderBottomWidth: 2,
    borderColor: '#FFFFFF',
    transform: [{ rotate: '45deg' }],
  },
  rowTitle: { flex: 1, marginLeft: 12, fontSize: 17, lineHeight: 22, letterSpacing: -0.4, color: INK },
  rowDone: { color: SECONDARY },
  rowTime: { marginLeft: 12, fontSize: 15, lineHeight: 20, color: SECONDARY, fontVariant: ['tabular-nums'] },
  separator: { position: 'absolute', left: 52, right: 0, bottom: 0, height: StyleSheet.hairlineWidth, backgroundColor: HAIRLINE },
  backdrop: { ...StyleSheet.absoluteFill, backgroundColor: '#000000' },
  shape: { position: 'absolute', borderCurve: 'continuous' },
  shadow: { boxShadow: '0 2px 6px rgba(0,0,0,0.10), 0 12px 32px rgba(0,0,0,0.18)' },
  still: {
    width: FAB,
    height: FAB,
    borderRadius: FAB_RADIUS,
    backgroundColor: ACCENT,
    alignItems: 'center',
    justifyContent: 'center',
  },
  clip: { overflow: 'hidden', alignItems: 'center', justifyContent: 'center' },
  plus: { width: 22, height: 22, alignItems: 'center', justifyContent: 'center' },
  plusBar: { position: 'absolute', width: 22, height: 2.5, borderRadius: 1.25, backgroundColor: '#FFFFFF' },
  plusUp: { transform: [{ rotate: '90deg' }] },
  // Laid out at the dialog's full size from the shape's corner; `contentStyle` keeps it centred while the shape grows.
  dialog: { position: 'absolute', left: 0, top: 0, height: DIALOG_H },
  dialogTitle: {
    position: 'absolute',
    left: 20,
    right: 20,
    top: 20,
    textAlign: 'center',
    fontSize: 17,
    lineHeight: 22,
    fontWeight: '600',
    letterSpacing: -0.4,
    color: INK,
  },
  field: {
    position: 'absolute',
    left: 20,
    right: 20,
    top: 58,
    height: 44,
    borderRadius: 10,
    borderCurve: 'continuous',
    backgroundColor: FILL,
    paddingHorizontal: 12,
    flexDirection: 'row',
    alignItems: 'center',
  },
  placeholder: { position: 'absolute', left: 12, fontSize: 17, lineHeight: 22, letterSpacing: -0.4, color: TERTIARY },
  typed: { fontSize: 17, lineHeight: 22, letterSpacing: -0.4, color: INK },
  cursor: { width: 2, height: 22, marginLeft: 1, borderRadius: 1, backgroundColor: ACCENT },
  buttons: { position: 'absolute', left: 20, right: 20, top: BUTTONS_TOP, height: 44, flexDirection: 'row', gap: 12 },
  buttonSlot: { flex: 1 },
  button: { flex: 1, borderRadius: 12, borderCurve: 'continuous', alignItems: 'center', justifyContent: 'center' },
  cancel: { backgroundColor: FILL },
  add: { backgroundColor: ACCENT },
  pressed: { opacity: 0.6 },
  cancelLabel: { fontSize: 17, lineHeight: 22, letterSpacing: -0.4, color: ACCENT },
  addLabel: { fontSize: 17, lineHeight: 22, fontWeight: '600', letterSpacing: -0.4, color: '#FFFFFF' },
  fabHit: { position: 'absolute', width: FAB, height: FAB, borderRadius: FAB_RADIUS },
  ghost: {
    position: 'absolute',
    left: 0,
    top: 0,
    width: GHOST,
    height: GHOST,
    borderRadius: GHOST / 2,
    backgroundColor: 'rgba(60,60,67,0.22)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.7)',
  },
});
