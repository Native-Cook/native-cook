import { FlashList } from '@shopify/flash-list';
import { useRouter } from 'expo-router';
import { useState, type ReactNode } from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import Animated, {
  Easing,
  ReduceMotion,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
  type SharedValue,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { blocks, tier, type Block } from './registry';
import { gutter, type, useGalleryColors, useIsDark, type GalleryColors } from './theme';
import { plural, searchBlocks, tree, type TreeCategory } from './tree';
import { BlockRow, GradientBar, Overline, SearchField, SectionHeader, SeeAllRow, TitleGlow } from './ui';

const ROWS_ON_HOME = 4;
const ALL = 'all';

type Item =
  | { type: 'overline'; key: string; text: string; first: boolean }
  | { type: 'section'; key: string; category: TreeCategory }
  | { type: 'row'; key: string; block: Block; first: boolean; last: boolean }
  | { type: 'more'; key: string; category: TreeCategory }
  | { type: 'note'; key: string; text: string };

/** While typing: every matching block as one flat list, whatever parent is chosen. */
function searchItems(query: string): Item[] {
  const found = searchBlocks(query);
  if (found.length === 0) return [{ type: 'note', key: 'none', text: `No blocks match “${query.trim()}”.` }];
  return [
    { type: 'note', key: 'count', text: plural(found.length) },
    ...found.map((block, i): Item => ({
      type: 'row',
      key: block.slug,
      block,
      first: i === 0,
      last: i === found.length - 1,
    })),
  ];
}

function homeItems(parent: string): Item[] {
  const items: Item[] = [];
  const groups = parent === ALL ? tree : tree.filter((group) => group.id === parent);
  groups.forEach((group, g) => {
    if (parent === ALL) items.push({ type: 'overline', key: `group-${group.id}`, text: group.name, first: g === 0 });
    for (const category of group.categories) {
      items.push({ type: 'section', key: `section-${category.id}`, category });
      const shown = category.blocks.slice(0, ROWS_ON_HOME);
      const more = category.blocks.length > shown.length;
      shown.forEach((block, i) =>
        items.push({ type: 'row', key: block.slug, block, first: i === 0, last: !more && i === shown.length - 1 }),
      );
      if (more) items.push({ type: 'more', key: `more-${category.id}`, category });
    }
  });
  return items;
}

/** The gallery's root: every block of this app by parent and child category, as on the website. */
export function GalleryScreen() {
  const router = useRouter();
  const insets = useSafeAreaInsets();
  const colors = useGalleryColors();
  const dark = useIsDark();
  const [parent, setParent] = useState(ALL);
  const [query, setQuery] = useState('');
  const searching = query.trim().length > 0;
  // Sections cross-fade in when the parent changes; Reanimated skips it under Reduce Motion.
  const fade = useSharedValue(1);

  const choose = (id: string) => {
    if (id === parent) return;
    setParent(id);
    fade.set(0);
    fade.set(withTiming(1, { duration: 220, easing: Easing.out(Easing.cubic), reduceMotion: ReduceMotion.System }));
  };

  const items = searching ? searchItems(query) : homeItems(parent);
  const open = (block: Block) => router.push({ pathname: '/[slug]', params: { slug: block.slug } });
  const openCategory = (category: TreeCategory) =>
    router.push({ pathname: '/category/[id]', params: { id: category.id } });

  const header = (
    <View style={[styles.header, { paddingTop: insets.top + 16 }]}>
      <View>
        <TitleGlow dark={dark} />
        <Text style={[type.largeTitle, { color: colors.ink }]} accessibilityRole="header">
          Native Cook
        </Text>
        <Text style={[type.secondary, styles.caption, { color: colors.secondary }]}>
          {tier} · React Native · {plural(blocks.length)}
        </Text>
      </View>
      <SearchField value={query} onChangeText={setQuery} colors={colors} />
      {searching ? null : <Chips parent={parent} onChoose={choose} colors={colors} />}
    </View>
  );

  return (
    <View style={[styles.screen, { backgroundColor: colors.background }]}>
      <FlashList
        data={items}
        keyExtractor={(item) => item.key}
        getItemType={(item) => item.type}
        keyboardDismissMode="on-drag"
        keyboardShouldPersistTaps="handled"
        ListHeaderComponent={header}
        ListFooterComponent={<View style={{ height: insets.bottom + 32 }} />}
        ListEmptyComponent={tree.length === 0 ? <Empty colors={colors} /> : null}
        renderItem={({ item }) => (
          <FadeCell fade={fade}>
            {item.type === 'note' ? (
              <Text style={[type.secondary, styles.note, { color: colors.secondary }]}>{item.text}</Text>
            ) : item.type === 'overline' ? (
              <Overline text={item.text} colors={colors} style={item.first ? styles.overlineFirst : styles.overline} />
            ) : item.type === 'section' ? (
              <SectionHeader
                name={item.category.name}
                count={item.category.blocks.length}
                colors={colors}
                onPress={() => openCategory(item.category)}
              />
            ) : item.type === 'more' ? (
              <SeeAllRow
                count={item.category.blocks.length}
                first={false}
                last
                colors={colors}
                onPress={() => openCategory(item.category)}
              />
            ) : (
              <BlockRow
                block={item.block}
                first={item.first}
                last={item.last}
                colors={colors}
                onPress={() => open(item.block)}
              />
            )}
          </FadeCell>
        )}
      />
    </View>
  );
}

function FadeCell({ fade, children }: { fade: SharedValue<number>; children: ReactNode }) {
  const style = useAnimatedStyle(() => ({
    opacity: fade.get(),
    transform: [{ translateY: (1 - fade.get()) * 8 }],
  }));
  return <Animated.View style={[styles.cell, style]}>{children}</Animated.View>;
}

/** All, then the parents in tree order. The selected one is a solid ink pill over the gradient. */
function Chips({
  parent,
  onChoose,
  colors,
}: {
  parent: string;
  onChoose: (id: string) => void;
  colors: GalleryColors;
}) {
  const chips = [{ id: ALL, name: 'All', count: blocks.length }, ...tree];
  return (
    <ScrollView
      horizontal
      showsHorizontalScrollIndicator={false}
      style={styles.chips}
      contentContainerStyle={styles.chipsContent}
      accessibilityRole="tablist"
    >
      {chips.map((chip) => {
        const selected = chip.id === parent;
        return (
          <View key={chip.id} style={styles.chipWrap}>
            <Pressable
              accessibilityRole="tab"
              accessibilityLabel={`${chip.name}, ${plural(chip.count)}`}
              accessibilityState={{ selected }}
              onPress={() => onChoose(chip.id)}
              style={({ pressed }) => [
                styles.chip,
                selected
                  ? { backgroundColor: colors.ink, borderColor: colors.ink }
                  : { backgroundColor: pressed ? colors.surfacePressed : 'transparent', borderColor: colors.hairline },
              ]}
            >
              <Text
                style={[
                  styles.chipText,
                  { color: selected ? colors.inkInverse : colors.ink },
                  selected && styles.chipTextSelected,
                ]}
              >
                {chip.name}
              </Text>
            </Pressable>
            <GradientBar style={[styles.chipBar, { opacity: selected ? 1 : 0 }]} />
          </View>
        );
      })}
    </ScrollView>
  );
}

function Empty({ colors }: { colors: GalleryColors }) {
  return (
    <View style={styles.empty}>
      <Text style={[type.row, { color: colors.ink }]}>No blocks yet</Text>
      <Text style={[type.secondary, { color: colors.secondary }]}>
        Add the first one from the repository root, then reload: npm run new -- &lt;category&gt; &lt;slug&gt;
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1 },
  header: { paddingHorizontal: gutter, gap: 16, paddingBottom: 4 },
  caption: { marginTop: 4 },
  cell: { paddingHorizontal: gutter },
  note: { paddingHorizontal: 4, paddingTop: 12, paddingBottom: 8 },
  overline: { paddingHorizontal: 4, paddingTop: 36 },
  overlineFirst: { paddingHorizontal: 4, paddingTop: 12 },
  chips: { marginHorizontal: -gutter },
  chipsContent: { gap: 8, paddingHorizontal: gutter },
  chipWrap: { gap: 6 },
  chip: {
    alignItems: 'center',
    borderRadius: 16,
    borderWidth: 1,
    height: 32,
    justifyContent: 'center',
    paddingHorizontal: 14,
  },
  chipText: { fontSize: 15, fontWeight: '500' },
  chipTextSelected: { fontWeight: '600' },
  chipBar: { marginHorizontal: 10 },
  empty: { gap: 8, paddingHorizontal: gutter + 4, paddingTop: 32 },
});
