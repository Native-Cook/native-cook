import { Canvas, Path, Skia } from '@shopify/react-native-skia';
import * as Haptics from 'expo-haptics';
import { StatusBar } from 'expo-status-bar';
import { useEffect, useState } from 'react';
import { StyleSheet, Text, type TextStyle, View, useWindowDimensions } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, { type SharedValue, useAnimatedStyle, useDerivedValue, useFrameCallback, useSharedValue } from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';

import { useReducedMotionPreference } from '../../../shared/useReducedMotionPreference';

/*
 Morph Segmented Tabs — the activity page of "Stride", an invented fitness app. The segmented
 control's thumb stretches like rubber between ranges: the edge that faces the new segment gets
 there first on an ease-out, the other edge follows on a spring. The chart's bars and the figures
 follow the selection.

 One simulation runs on the UI thread. `autoPlay` feeds it taps at fixed loop times; a touch feeds
 it the finger instead, and 2 s after the last touch the loop starts again from rest.
*/

/** Seconds for one autoPlay loop: Day rest, then Week, Month, Year and back to Day. */
export const LOOP = 8;

type Range = {
  label: string;
  caption: string;
  steps: string;
  distance: string;
  energy: string;
  axis: [string, string];
  /** Bar heights as fractions of the chart, seven to twelve of them. */
  bars: number[];
};

const RANGES: Range[] = [
  { label: 'Day', caption: 'Today', steps: '8,412', distance: '6.1', energy: '412', axis: ['12 AM', '9 PM'], bars: [0.08, 0.05, 0.24, 0.62, 0.46, 0.88, 0.7, 0.3] },
  { label: 'Week', caption: 'This week', steps: '54,930', distance: '41.8', energy: '2,940', axis: ['Mon', 'Sun'], bars: [0.62, 0.8, 0.45, 0.9, 0.7, 0.96, 0.55] },
  {
    label: 'Month',
    caption: 'This month',
    steps: '241,806',
    distance: '184.2',
    energy: '12,680',
    axis: ['1 Dec', '30 Dec'],
    bars: [0.7, 0.52, 0.84, 0.6, 0.94, 0.66, 0.78, 0.48, 0.88, 0.72],
  },
  {
    label: 'Year',
    caption: 'This year',
    steps: '2,914,370',
    distance: '2,216',
    energy: '151,200',
    axis: ['Jan', 'Dec'],
    bars: [0.5, 0.46, 0.6, 0.68, 0.8, 0.9, 0.96, 0.86, 0.74, 0.62, 0.54, 0.7],
  },
];

const SEGMENTS = RANGES.length;
const MAX_BARS = 12;
const COUNTS = RANGES.map((r) => r.bars.length);
/** Every range's heights padded to MAX_BARS, one after the other. */
const HEIGHTS = RANGES.flatMap((r) => Array.from({ length: MAX_BARS }, (_, i) => r.bars[i] ?? 0));

/** The ghost finger's taps: loop time and the segment it picks. */
const TAPS = [
  { at: 1.6, to: 1 },
  { at: 3.2, to: 2 },
  { at: 4.8, to: 3 },
  { at: 6.4, to: 0 },
];

const RESUME = 2;
const LEAD_FOR = 0.22;
const TRAIL_K = 200;
const TRAIL_C = 20;
const BAR_K = 210;
const BAR_C = 21;
const BAR_STAGGER = 0.025;
const SQUASH = 0.16;
const STEP = 0.004;
const ROLL_FOR = 0.3;
const ROLL_STAGGER = 0.03;
const DRAG_SLOP = 6;

const PAGE = '#F2F2F7';
const CARD = '#FFFFFF';
const TRACK = '#E4E4EA';
const INK = '#000000';
const NOTE = 'rgba(60,60,67,0.6)';
const HAIRLINE = 'rgba(60,60,67,0.18)';
const ACCENT = '#FF5A1F';

const MARGIN = 16;
const TRACK_H = 36;
const TRACK_PAD = 2;
const CARD_PAD = 20;
const CHART_H = 150;
const BAR_GAP = 6;
const GHOST = 44;
/** Advance of a digit and of a comma or point, as fractions of the font size. */
const DIGIT = 0.64;
const MARK = 0.3;

function clamp01(t: number) {
  'worklet';
  return Math.min(1, Math.max(0, t));
}

function easeOut(t: number) {
  'worklet';
  const u = 1 - clamp01(t);
  return 1 - u * u * u;
}

function easeInOut(t: number) {
  'worklet';
  const u = clamp01(t);
  return u < 0.5 ? 4 * u * u * u : 1 - Math.pow(-2 * u + 2, 3) / 2;
}

/** The transition the texts are showing, and the clock that drives it. */
type Motion = { id: number; changeId: SharedValue<number>; since: SharedValue<number> };

type Glyph = { ch: string; x: number; w: number };

function setGlyphs(text: string, size: number) {
  const glyphs: Glyph[] = [];
  let x = 0;
  for (const ch of text) {
    const w = (ch >= '0' && ch <= '9' ? DIGIT : MARK) * size;
    glyphs.push({ ch, x, w });
    x += w;
  }
  return { glyphs, width: x };
}

function RollGlyph({ glyph, enter, delay, rise, motion, style }: { glyph: Glyph; enter: boolean; delay: number; rise: number; motion: Motion; style: TextStyle }) {
  const moving = useAnimatedStyle(() => {
    const p = motion.changeId.get() === motion.id ? motion.since.get() : 9;
    const e = easeOut((p - delay) / ROLL_FOR);
    return enter ? { opacity: e, transform: [{ translateY: (1 - e) * rise }] } : { opacity: 1 - e, transform: [{ translateY: -e * rise }] };
  });
  return <Animated.Text style={[style, styles.glyph, { left: glyph.x - 6, width: glyph.w + 12 }, moving]}>{glyph.ch}</Animated.Text>;
}

/** A figure whose digits roll one by one from `from` to `to`, with its unit sliding along. */
function Roll({ from, to, size, unit, unitSize, motion }: { from: string; to: string; size: number; unit: string; unitSize: number; motion: Motion }) {
  const line = Math.round(size * 1.2);
  const unitLine = Math.round(unitSize * 1.3);
  const a = setGlyphs(from, size);
  const b = setGlyphs(to, size);
  const style: TextStyle = { fontSize: size, lineHeight: line, fontWeight: '700', color: INK, fontVariant: ['tabular-nums'] };
  const kept = (i: number) => i < a.glyphs.length && i < b.glyphs.length && a.glyphs[i].ch === b.glyphs[i].ch && a.glyphs[i].x === b.glyphs[i].x;
  const gap = size * 0.2;
  const unitMoves = useAnimatedStyle(() => {
    const p = motion.changeId.get() === motion.id ? motion.since.get() : 9;
    return { transform: [{ translateX: a.width + (b.width - a.width) * easeInOut(p / ROLL_FOR) + gap }] };
  });
  return (
    <View style={{ height: line, overflow: 'hidden' }} accessible accessibilityLabel={`${to} ${unit}`}>
      {a.glyphs.map((glyph, i) =>
        kept(i) ? null : <RollGlyph key={`${motion.id}-out-${i}`} glyph={glyph} enter={false} delay={i * ROLL_STAGGER} rise={line * 0.5} motion={motion} style={style} />,
      )}
      {b.glyphs.map((glyph, i) =>
        kept(i) ? (
          <Text key={`keep-${i}`} style={[style, styles.glyph, { left: glyph.x - 6, width: glyph.w + 12 }]}>
            {glyph.ch}
          </Text>
        ) : (
          <RollGlyph key={`${motion.id}-in-${i}`} glyph={glyph} enter delay={i * ROLL_STAGGER} rise={line * 0.5} motion={motion} style={style} />
        ),
      )}
      <Animated.Text
        style={[
          styles.unit,
          { fontSize: unitSize, lineHeight: unitLine, top: line / 2 + size * 0.35 - (unitLine / 2 + unitSize * 0.35) },
          unitMoves,
        ]}>
        {unit}
      </Animated.Text>
    </View>
  );
}

/** A short text that crossfades with a small slide when it changes. */
function Swap({ from, to, motion, style, right }: { from: string; to: string; motion: Motion; style: TextStyle; right?: boolean }) {
  const leaving = useAnimatedStyle(() => {
    const p = motion.changeId.get() === motion.id ? motion.since.get() : 9;
    const e = easeOut(p / ROLL_FOR);
    return { opacity: from === to ? 0 : 1 - e, transform: [{ translateY: -6 * e }] };
  });
  const arriving = useAnimatedStyle(() => {
    const p = motion.changeId.get() === motion.id ? motion.since.get() : 9;
    const e = from === to ? 1 : easeOut(p / ROLL_FOR);
    return { opacity: e, transform: [{ translateY: 6 * (1 - e) }] };
  });
  const side: TextStyle = { textAlign: right ? 'right' : 'left' };
  return (
    <View style={styles.swap}>
      <Animated.Text style={[style, side, styles.swapOld, leaving]} numberOfLines={1}>
        {from}
      </Animated.Text>
      <Animated.Text style={[style, side, arriving]} numberOfLines={1}>
        {to}
      </Animated.Text>
    </View>
  );
}

/** A segment's label: regular and grey, crossfading to semibold and black as the thumb covers it. */
function SegmentLabel({ index, label, edgeL, edgeR, segment }: { index: number; label: string; edgeL: SharedValue<number>; edgeR: SharedValue<number>; segment: SharedValue<number> }) {
  const plain = useAnimatedStyle(() => {
    const w = segment.get();
    const cover = clamp01((Math.min(edgeR.get(), (index + 1) * w) - Math.max(edgeL.get(), index * w)) / w);
    return { opacity: 1 - cover };
  });
  const strong = useAnimatedStyle(() => {
    const w = segment.get();
    const cover = clamp01((Math.min(edgeR.get(), (index + 1) * w) - Math.max(edgeL.get(), index * w)) / w);
    return { opacity: cover };
  });
  return (
    <View style={styles.segment}>
      <Animated.Text style={[styles.segmentText, plain]}>{label}</Animated.Text>
      <Animated.Text style={[styles.segmentText, styles.segmentStrong, strong]}>{label}</Animated.Text>
    </View>
  );
}

type Props = {
  /** Plays the loop with a ghost finger until a touch takes over. */
  autoPlay?: boolean;
  /** Called with the range's index when the selection changes. */
  onSelect?: (index: number) => void;
};

export function MorphSegmentedTabs({ autoPlay = false, onSelect }: Props) {
  const insets = useSafeAreaInsets();
  const { width } = useWindowDimensions();
  const reducedMotion = useReducedMotionPreference();

  const inner = width - MARGIN * 2;
  const segmentW = (inner - TRACK_PAD * 2) / SEGMENTS;
  const chartW = inner - CARD_PAD * 2;

  const [shown, setShown] = useState({ id: 0, from: 0, to: 0 });

  const segment = useSharedValue(segmentW);
  const reduced = useSharedValue(reducedMotion ? 1 : 0);
  const autoOn = useSharedValue(autoPlay ? 1 : 0);
  const auto = useSharedValue(autoPlay ? 1 : 0);
  const now = useSharedValue(0);
  const clock = useSharedValue(0);
  const lastTouch = useSharedValue(-100);
  const sel = useSharedValue(0);
  const prevSel = useSharedValue(0);
  const changeAt = useSharedValue(-100);
  const changeId = useSharedValue(0);
  const since = useSharedValue(9);
  // The thumb's edges, measured from the track's inner left.
  const edgeL = useSharedValue(0);
  const edgeR = useSharedValue(segmentW);
  const velL = useSharedValue(0);
  const velR = useSharedValue(0);
  // Which edge is on the ease-out: 1 the right one, -1 the left one, 0 neither (both on springs).
  const lead = useSharedValue(0);
  const leadFrom = useSharedValue(0);
  const leadAt = useSharedValue(0);
  const dragging = useSharedValue(0);
  const fingerX = useSharedValue(0);
  const dragDir = useSharedValue(1);
  const downX = useSharedValue(0);
  // Heights, widths, then their velocities: MAX_BARS of each.
  const bars = useSharedValue<number[]>([
    ...HEIGHTS.slice(0, MAX_BARS),
    ...Array.from({ length: MAX_BARS }, (_, i) => (i < COUNTS[0] ? 1 : 0)),
    ...Array.from({ length: MAX_BARS * 2 }, () => 0),
  ]);

  useEffect(() => {
    segment.set(segmentW);
    edgeL.set(sel.get() * segmentW);
    edgeR.set((sel.get() + 1) * segmentW);
  }, [segment, segmentW, edgeL, edgeR, sel]);
  useEffect(() => {
    reduced.set(reducedMotion ? 1 : 0);
  }, [reduced, reducedMotion]);
  useEffect(() => {
    autoOn.set(autoPlay ? 1 : 0);
    auto.set(autoPlay ? 1 : 0);
    clock.set(0);
  }, [autoOn, auto, clock, autoPlay]);

  const show = (id: number, from: number, to: number) => {
    setShown({ id, from, to });
    onSelect?.(to);
  };
  const tick = () => {
    void Haptics.selectionAsync();
  };

  const change = (to: number, byHand: boolean) => {
    'worklet';
    const from = sel.get();
    if (to === from) return;
    const w = segment.get();
    const right = to * w > edgeL.get();
    lead.set(right ? 1 : -1);
    leadFrom.set(right ? edgeR.get() : edgeL.get());
    leadAt.set(now.get());
    prevSel.set(from);
    sel.set(to);
    changeAt.set(now.get());
    since.set(reduced.get() === 1 ? 9 : 0);
    const id = changeId.get() + 1;
    changeId.set(id);
    scheduleOnRN(show, id, from, to);
    if (byHand) scheduleOnRN(tick);
  };

  useFrameCallback((info) => {
    const dt = Math.min(1, (info.timeSincePreviousFrame ?? 16.7) / 1000);
    const t0 = now.get();
    const t = t0 + dt;
    now.set(t);
    const still = reduced.get() === 1;

    if (auto.get() === 0) {
      if (autoOn.get() === 1 && dragging.get() === 0 && t - lastTouch.get() > RESUME) {
        auto.set(1);
        clock.set(0);
        change(0, false);
      }
    } else if (!still) {
      const c0 = clock.get();
      let c1 = c0 + dt;
      for (let k = 0; k < TAPS.length; k++) if (c0 < TAPS[k].at && c1 >= TAPS[k].at) change(TAPS[k].to, false);
      if (c1 >= LOOP) c1 -= LOOP;
      clock.set(c1);
    }

    if (since.get() < 2) since.set(Math.min(2, t - changeAt.get()));

    const w = segment.get();
    const s = sel.get();
    const drag = dragging.get() === 1;
    let targetL = s * w;
    if (drag) targetL = Math.min((SEGMENTS - 1) * w, Math.max(0, fingerX.get() - w / 2));
    const targetR = targetL + w;
    let l = edgeL.get();
    let r = edgeR.get();
    let vl = velL.get();
    let vr = velR.get();
    const b = bars.get().slice();
    const elapsed = t - changeAt.get();
    const before = prevSel.get();

    if (still) {
      l = targetL;
      r = targetR;
      vl = 0;
      vr = 0;
      for (let i = 0; i < MAX_BARS; i++) {
        b[i] = HEIGHTS[s * MAX_BARS + i];
        b[MAX_BARS + i] = i < COUNTS[s] ? 1 : 0;
        b[MAX_BARS * 2 + i] = 0;
        b[MAX_BARS * 3 + i] = 0;
      }
    } else {
      const n = Math.max(1, Math.ceil(dt / STEP));
      const h = dt / n;
      const side = drag ? dragDir.get() : lead.get();
      const follow = 1 - Math.exp(-h * 45);
      for (let j = 0; j < n; j++) {
        const e = drag ? 0 : easeOut((t0 + h * (j + 1) - leadAt.get()) / LEAD_FOR);
        if (side > 0) {
          r = drag ? r + (targetR - r) * follow : leadFrom.get() + (targetR - leadFrom.get()) * e;
          vr = 0;
        } else {
          vr += (TRAIL_K * (targetR - r) - TRAIL_C * vr) * h;
          r += vr * h;
        }
        if (side < 0) {
          l = drag ? l + (targetL - l) * follow : leadFrom.get() + (targetL - leadFrom.get()) * e;
          vl = 0;
        } else {
          vl += (TRAIL_K * (targetL - l) - TRAIL_C * vl) * h;
          l += vl * h;
        }
        for (let i = 0; i < MAX_BARS; i++) {
          const range = elapsed >= i * BAR_STAGGER ? s : before;
          const th = HEIGHTS[range * MAX_BARS + i];
          const tw = i < COUNTS[range] ? 1 : 0;
          const hi = MAX_BARS * 2 + i;
          const wi = MAX_BARS * 3 + i;
          b[hi] += (BAR_K * (th - b[i]) - BAR_C * b[hi]) * h;
          b[i] += b[hi] * h;
          b[wi] += (BAR_K * (tw - b[MAX_BARS + i]) - BAR_C * b[wi]) * h;
          b[MAX_BARS + i] += b[wi] * h;
          if (b[i] < 0) {
            b[i] = 0;
            b[hi] = 0;
          }
          if (b[MAX_BARS + i] < 0) {
            b[MAX_BARS + i] = 0;
            b[wi] = 0;
          }
        }
      }
    }
    edgeL.set(l);
    edgeR.set(r);
    velL.set(vl);
    velR.set(vr);
    // A resting chart is left alone, so its path is not rebuilt every frame.
    const was = bars.get();
    let moved = false;
    for (let i = 0; i < MAX_BARS * 2; i++) {
      const target = i < MAX_BARS ? HEIGHTS[s * MAX_BARS + i] : i - MAX_BARS < COUNTS[s] ? 1 : 0;
      if (elapsed > 0.5 && Math.abs(b[i] - target) < 0.0005 && Math.abs(b[MAX_BARS * 2 + i]) < 0.002) {
        b[i] = target;
        b[MAX_BARS * 2 + i] = 0;
      }
      if (b[i] !== was[i]) moved = true;
    }
    if (moved) bars.set(b);
  });

  const pan = Gesture.Pan()
    .minDistance(0)
    .onBegin((e) => {
      auto.set(0);
      lastTouch.set(now.get());
      downX.set(e.x);
      const to = Math.min(SEGMENTS - 1, Math.max(0, Math.floor((e.x - TRACK_PAD) / segment.get())));
      change(to, true);
    })
    .onUpdate((e) => {
      lastTouch.set(now.get());
      const x = e.x - TRACK_PAD;
      if (dragging.get() === 0) {
        if (Math.abs(e.x - downX.get()) < DRAG_SLOP) return;
        dragging.set(1);
        dragDir.set(e.x > downX.get() ? 1 : -1);
      } else if (Math.abs(x - fingerX.get()) > 0.5) {
        dragDir.set(x > fingerX.get() ? 1 : -1);
      }
      fingerX.set(x);
      const w = segment.get();
      const to = Math.min(SEGMENTS - 1, Math.max(0, Math.floor(x / w)));
      if (to !== sel.get()) {
        change(to, true);
        // The finger keeps the thumb: no ease-out towards the segment.
        lead.set(0);
      }
    })
    .onFinalize(() => {
      lastTouch.set(now.get());
      if (dragging.get() === 1) {
        dragging.set(0);
        lead.set(0);
      }
    });

  const thumb = useAnimatedStyle(() => {
    const w = segment.get();
    const l = edgeL.get();
    const size = Math.max(w * 0.5, edgeR.get() - l);
    return { left: TRACK_PAD + l, width: size, transform: [{ scaleY: 1 - SQUASH * clamp01(size / w - 1) }] };
  });

  const ghost = useAnimatedStyle(() => {
    const c = clock.get();
    let opacity = 0;
    let scale = 1;
    let x = 0;
    let y = 0;
    for (let k = 0; k < TAPS.length; k++) {
      const a = c - TAPS[k].at;
      if (a < -0.5 || a > 0.4) continue;
      x = TRACK_PAD + (TAPS[k].to + 0.5) * segment.get();
      if (a < 0) {
        opacity = easeOut((a + 0.5) / 0.25);
        y = 14 * (1 - easeOut((a + 0.5) / 0.4));
      } else {
        const lift = clamp01((a - 0.1) / 0.3);
        opacity = 1 - lift;
        scale = a < 0.1 ? 1 - 0.2 * (a / 0.1) : 0.8 + 0.2 * lift;
      }
    }
    return {
      opacity: opacity * auto.get() * (1 - reduced.get()),
      transform: [{ translateX: x - GHOST / 2 }, { translateY: y }, { scale }],
    };
  });

  const chart = useDerivedValue(() => {
    const b = bars.get();
    const path = Skia.Path.Make();
    let total = 0;
    for (let i = 0; i < MAX_BARS; i++) total += b[MAX_BARS + i];
    if (total < 0.01) return path;
    const slot = (chartW + BAR_GAP) / total;
    let x = 0;
    for (let i = 0; i < MAX_BARS; i++) {
      const share = b[MAX_BARS + i];
      const bw = Math.max(0, slot - BAR_GAP) * share;
      if (bw > 0.3) {
        const bh = Math.max(4 * Math.min(1, share), b[i] * CHART_H);
        const radius = Math.min(5, bw / 2, bh / 2);
        path.addRRect(Skia.RRectXY(Skia.XYWHRect(x, CHART_H - bh, bw, bh), radius, radius));
      }
      x += slot * share;
    }
    return path;
  });

  const motion: Motion = { id: shown.id, changeId, since };
  const from = RANGES[shown.from];
  const to = RANGES[shown.to];

  return (
    <View style={[styles.page, { paddingTop: insets.top + 8 }]}>
      <StatusBar style="dark" />
      <View style={styles.header}>
        <Text style={styles.title}>Activity</Text>
        <View style={styles.avatar}>
          <Text style={styles.avatarText}>MR</Text>
        </View>
      </View>

      <GestureDetector gesture={pan}>
        <View style={styles.track} accessibilityRole="tablist">
          <Animated.View style={[styles.thumb, thumb]} />
          {RANGES.map((range, index) => (
            <SegmentLabel key={range.label} index={index} label={range.label} edgeL={edgeL} edgeR={edgeR} segment={segment} />
          ))}
          <Animated.View pointerEvents="none" style={[styles.ghost, ghost]} />
        </View>
      </GestureDetector>

      <View style={styles.card}>
        <Swap from={from.caption} to={to.caption} motion={motion} style={styles.caption} />
        <Roll from={from.steps} to={to.steps} size={34} unit="steps" unitSize={17} motion={motion} />
        <View style={styles.chart}>
          <View style={[styles.rule, { top: 0 }]} />
          <View style={[styles.rule, { top: CHART_H / 2 }]} />
          <Canvas style={StyleSheet.absoluteFill}>
            <Path path={chart} color={ACCENT} />
          </Canvas>
          <View style={[styles.rule, { top: CHART_H }]} />
        </View>
        <View style={styles.axis}>
          <View style={styles.axisSide}>
            <Swap from={from.axis[0]} to={to.axis[0]} motion={motion} style={styles.axisText} />
          </View>
          <View style={styles.axisSide}>
            <Swap from={from.axis[1]} to={to.axis[1]} motion={motion} style={styles.axisText} right />
          </View>
        </View>
      </View>

      <View style={styles.tiles}>
        <View style={styles.tile}>
          <Text style={styles.tileLabel}>Distance</Text>
          <Roll from={from.distance} to={to.distance} size={22} unit="km" unitSize={15} motion={motion} />
        </View>
        <View style={styles.tile}>
          <Text style={styles.tileLabel}>Energy</Text>
          <Roll from={from.energy} to={to.energy} size={22} unit="kcal" unitSize={15} motion={motion} />
        </View>
      </View>

      <View style={styles.list}>
        <View style={styles.row}>
          <Text style={styles.rowLabel}>Daily goal</Text>
          <Text style={styles.rowValue}>10,000 steps</Text>
        </View>
        <View style={styles.separator} />
        <View style={styles.row}>
          <Text style={styles.rowLabel}>Current streak</Text>
          <Text style={styles.rowValue}>12 days</Text>
        </View>
      </View>
    </View>
  );
}

const SHADOW = '0 1px 2px rgba(0,0,0,0.04), 0 8px 24px rgba(0,0,0,0.06)';

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: PAGE, paddingHorizontal: MARGIN },
  header: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', height: 44, marginBottom: 16 },
  title: { fontSize: 34, lineHeight: 41, fontWeight: '700', letterSpacing: 0.4, color: INK },
  avatar: { width: 36, height: 36, borderRadius: 18, backgroundColor: 'rgba(255,90,31,0.14)', alignItems: 'center', justifyContent: 'center' },
  avatarText: { fontSize: 13, fontWeight: '600', color: ACCENT },
  track: { height: TRACK_H, borderRadius: 9, borderCurve: 'continuous', backgroundColor: TRACK, flexDirection: 'row', padding: TRACK_PAD },
  thumb: {
    position: 'absolute',
    top: TRACK_PAD,
    height: TRACK_H - TRACK_PAD * 2,
    borderRadius: 7,
    borderCurve: 'continuous',
    backgroundColor: CARD,
    boxShadow: '0 1px 1px rgba(0,0,0,0.06), 0 3px 8px rgba(0,0,0,0.12)',
  },
  segment: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  segmentText: { position: 'absolute', fontSize: 13, lineHeight: 18, fontWeight: '500', color: 'rgba(60,60,67,0.8)' },
  segmentStrong: { fontWeight: '600', color: INK },
  ghost: {
    position: 'absolute',
    left: 0,
    top: (TRACK_H - GHOST) / 2,
    width: GHOST,
    height: GHOST,
    borderRadius: GHOST / 2,
    backgroundColor: 'rgba(60,60,67,0.22)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.7)',
  },
  card: { marginTop: 16, padding: CARD_PAD, borderRadius: 20, borderCurve: 'continuous', backgroundColor: CARD, boxShadow: SHADOW },
  caption: { fontSize: 15, lineHeight: 20, fontWeight: '400', color: NOTE },
  glyph: { position: 'absolute', top: 0, textAlign: 'center' },
  unit: { position: 'absolute', left: 0, fontWeight: '500', color: NOTE },
  swap: { alignSelf: 'stretch' },
  swapOld: { position: 'absolute', left: 0, right: 0, top: 0 },
  chart: { height: CHART_H, marginTop: 20 },
  rule: { position: 'absolute', left: 0, right: 0, height: StyleSheet.hairlineWidth, backgroundColor: HAIRLINE },
  axis: { flexDirection: 'row', marginTop: 8 },
  axisSide: { flex: 1 },
  axisText: { fontSize: 12, lineHeight: 16, fontWeight: '400', color: NOTE },
  tiles: { flexDirection: 'row', gap: 12, marginTop: 12 },
  tile: { flex: 1, padding: 16, borderRadius: 16, borderCurve: 'continuous', backgroundColor: CARD, boxShadow: SHADOW, gap: 4 },
  tileLabel: { fontSize: 13, lineHeight: 18, fontWeight: '400', color: NOTE },
  list: { marginTop: 12, borderRadius: 16, borderCurve: 'continuous', backgroundColor: CARD, boxShadow: SHADOW },
  row: { height: 48, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  rowLabel: { fontSize: 17, lineHeight: 22, color: INK },
  rowValue: { fontSize: 17, lineHeight: 22, color: NOTE },
  separator: { height: StyleSheet.hairlineWidth, marginLeft: 16, backgroundColor: HAIRLINE },
});
