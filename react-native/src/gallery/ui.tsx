import Ionicons from '@expo/vector-icons/Ionicons';
import { LinearGradient } from 'expo-linear-gradient';
import { Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import Svg, { Defs, Ellipse, RadialGradient, Stop } from 'react-native-svg';

import type { Block } from './registry';
import { gradient, gutter, radius, type, type GalleryColors } from './theme';

// The pieces every gallery screen is built from: the title glow, grouped rows and section headers.

/** The faint, blurred glow of the one gradient behind a large title. */
export function TitleGlow({ dark }: { dark: boolean }) {
  const opacity = dark ? 0.3 : 0.2;
  return (
    <View pointerEvents="none" style={styles.glow} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      <Svg width="100%" height="100%" viewBox="0 0 400 180" preserveAspectRatio="none">
        <Defs>
          {gradient.map((color, i) => (
            <RadialGradient key={color} id={`nc-glow-${i}`} cx="50%" cy="50%" r="50%">
              <Stop offset="0" stopColor={color} stopOpacity={opacity} />
              <Stop offset="1" stopColor={color} stopOpacity={0} />
            </RadialGradient>
          ))}
        </Defs>
        {gradient.map((color, i) => (
          <Ellipse
            key={color}
            cx={50 + i * 80}
            cy={i % 2 === 0 ? 84 : 104}
            rx={130}
            ry={72}
            fill={`url(#nc-glow-${i})`}
          />
        ))}
      </Svg>
    </View>
  );
}

/** The gradient as a short horizontal or vertical bar: the selected chip's underline, the current block's mark. */
export function GradientBar({ vertical, style }: { vertical?: boolean; style?: object }) {
  return (
    <LinearGradient
      colors={gradient}
      start={{ x: 0, y: 0 }}
      end={vertical ? { x: 0, y: 1 } : { x: 1, y: 0 }}
      style={[vertical ? styles.barVertical : styles.barHorizontal, style]}
    />
  );
}

/** Filters blocks by name or description; the clear button shows once there is text. */
export function SearchField({
  value,
  onChangeText,
  colors,
}: {
  value: string;
  onChangeText: (text: string) => void;
  colors: GalleryColors;
}) {
  return (
    <View style={[styles.search, { backgroundColor: colors.surface, borderColor: colors.hairline }]}>
      <Ionicons name="search" size={16} color={colors.secondary} />
      <TextInput
        value={value}
        onChangeText={onChangeText}
        placeholder="Search blocks"
        placeholderTextColor={colors.secondary}
        selectionColor={colors.ink}
        accessibilityLabel="Search blocks"
        autoCapitalize="none"
        autoCorrect={false}
        returnKeyType="search"
        style={[type.body, styles.searchInput, { color: colors.ink }]}
      />
      {value ? (
        <Pressable accessibilityRole="button" accessibilityLabel="Clear search" hitSlop={10} onPress={() => onChangeText('')}>
          <Ionicons name="close-circle" size={16} color={colors.secondary} />
        </Pressable>
      ) : null}
    </View>
  );
}

export function Overline({ text, colors, style }: { text: string; colors: GalleryColors; style?: object }) {
  return <Text style={[type.overline, { color: colors.secondary }, style]}>{text}</Text>;
}

/** A child category's header: name and count, with a chevron when it opens the category. */
export function SectionHeader({
  name,
  count,
  colors,
  onPress,
}: {
  name: string;
  count: number;
  colors: GalleryColors;
  onPress?: () => void;
}) {
  return (
    <Pressable
      accessibilityRole={onPress ? 'button' : 'header'}
      accessibilityLabel={`${name}, ${count} ${count === 1 ? 'block' : 'blocks'}`}
      accessibilityHint={onPress ? 'Shows every block in this category' : undefined}
      disabled={!onPress}
      onPress={onPress}
      hitSlop={6}
      style={({ pressed }) => [styles.sectionHeader, pressed && styles.pressed]}
    >
      <Text style={[styles.sectionName, { color: colors.ink }]} numberOfLines={1}>
        {name}
      </Text>
      <Text style={[type.secondary, { color: colors.secondary }]}>{count}</Text>
      <View style={styles.flex} />
      {onPress ? <Ionicons name="chevron-forward" size={16} color={colors.secondary} /> : null}
    </Pressable>
  );
}

type GroupedProps = { first: boolean; last: boolean; colors: GalleryColors };

/** The rounded surface a row sits in, with a hairline between rows (inset grouped style). */
function groupedStyle({ first, last, colors }: GroupedProps, pressed: boolean) {
  return [
    styles.grouped,
    {
      backgroundColor: pressed ? colors.surfacePressed : colors.surface,
      borderColor: colors.hairline,
      borderTopWidth: first ? StyleSheet.hairlineWidth : 0,
      borderBottomWidth: last ? StyleSheet.hairlineWidth : 0,
      borderTopLeftRadius: first ? radius : 0,
      borderTopRightRadius: first ? radius : 0,
      borderBottomLeftRadius: last ? radius : 0,
      borderBottomRightRadius: last ? radius : 0,
    },
  ];
}

function Separator({ colors }: { colors: GalleryColors }) {
  return <View style={[styles.separator, { backgroundColor: colors.hairline }]} />;
}

export function BlockRow({
  block,
  current,
  onPress,
  ...grouped
}: GroupedProps & { block: Block; current?: boolean; onPress: () => void }) {
  const { colors, last } = grouped;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={block.name}
      accessibilityHint={block.spec || undefined}
      accessibilityState={{ selected: !!current }}
      onPress={onPress}
      style={({ pressed }) => [groupedStyle(grouped, pressed), styles.row]}
    >
      {current ? <GradientBar vertical style={styles.currentMark} /> : null}
      <View style={styles.rowText}>
        <Text style={[type.row, { color: colors.ink }]} numberOfLines={1}>
          {block.name}
        </Text>
        {block.spec ? (
          <Text style={[type.secondary, { color: colors.secondary }]} numberOfLines={1}>
            {block.spec}
          </Text>
        ) : null}
      </View>
      <Ionicons name="chevron-forward" size={16} color={colors.secondary} />
      {last ? null : <Separator colors={colors} />}
    </Pressable>
  );
}

/** The last row of a section that shows only some of its blocks. */
export function SeeAllRow({
  count,
  onPress,
  ...grouped
}: GroupedProps & { count: number; onPress: () => void }) {
  const { colors, last } = grouped;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`See all ${count} blocks`}
      onPress={onPress}
      style={({ pressed }) => [groupedStyle(grouped, pressed), styles.row, styles.seeAll]}
    >
      <Text style={[type.body, styles.flex, { color: colors.ink }]}>See all {count}</Text>
      <Ionicons name="chevron-forward" size={16} color={colors.secondary} />
      {last ? null : <Separator colors={colors} />}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  search: {
    alignItems: 'center',
    borderRadius: radius,
    borderWidth: StyleSheet.hairlineWidth,
    flexDirection: 'row',
    gap: 8,
    height: 40,
    paddingHorizontal: 12,
  },
  searchInput: { flex: 1, height: 40, paddingVertical: 0 },
  pressed: { opacity: 0.6 },
  glow: { position: 'absolute', left: -gutter, right: -gutter, top: -48, height: 200 },
  barHorizontal: { height: 2, borderRadius: 1 },
  barVertical: { width: 3, borderRadius: 1.5 },
  sectionHeader: {
    alignItems: 'center',
    flexDirection: 'row',
    gap: 8,
    paddingBottom: 8,
    paddingHorizontal: 4,
    paddingTop: 24,
  },
  sectionName: { fontSize: 17, fontWeight: '600', flexShrink: 1 },
  grouped: { borderLeftWidth: StyleSheet.hairlineWidth, borderRightWidth: StyleSheet.hairlineWidth },
  row: {
    alignItems: 'center',
    flexDirection: 'row',
    gap: 12,
    minHeight: 60,
    paddingHorizontal: gutter,
    paddingVertical: 10,
  },
  seeAll: { minHeight: 48 },
  rowText: { flex: 1, gap: 2 },
  currentMark: { position: 'absolute', left: 0, top: 12, bottom: 12 },
  separator: {
    position: 'absolute',
    bottom: 0,
    left: gutter,
    right: 0,
    height: StyleSheet.hairlineWidth,
  },
});
