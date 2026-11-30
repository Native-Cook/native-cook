import Ionicons from '@expo/vector-icons/Ionicons';
import { FlashList } from '@shopify/flash-list';
import { useRouter } from 'expo-router';
import { useEffect, useState } from 'react';
import { BackHandler, Keyboard, Pressable, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, {
  Easing,
  ReduceMotion,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';

import type { Block } from './registry';
import { gutter, type, useGalleryColors, type GalleryColors } from './theme';
import { categoryOfBlock, plural, searchBlocks, tree, type TreeCategory } from './tree';
import { BlockRow, SearchField } from './ui';

// The panel an open block pulls in from the right edge to jump to another block. Only a thin strip
// along the right edge takes touches until it opens, so a block keeps every other touch.

/** How far from the right edge a drag has to start. */
const EDGE = 20;
const settleTiming = { duration: 260, easing: Easing.out(Easing.cubic), reduceMotion: ReduceMotion.System };

export function BlockMenu({ slug, handleVisible }: { slug: string; handleVisible: boolean }) {
  const router = useRouter();
  const colors = useGalleryColors();
  const { width: screenWidth } = useWindowDimensions();
  const width = Math.min(screenWidth * 0.82, 360);
  // 0 closed, 1 open. Drags write it on the UI thread; React only hears where it settles.
  const progress = useSharedValue(0);
  const [open, setOpen] = useState(false);
  const [mounted, setMounted] = useState(false);

  const animateTo = (toOpen: boolean) => {
    if (toOpen) setMounted(true);
    else Keyboard.dismiss();
    setOpen(toOpen);
    progress.set(withTiming(toOpen ? 1 : 0, settleTiming));
  };

  useEffect(() => {
    if (!open) return;
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      animateTo(false);
      return true;
    });
    return () => sub.remove();
  });

  const edgePan = Gesture.Pan()
    .activeOffsetX(-12)
    .failOffsetY([-20, 20])
    .onStart(() => {
      scheduleOnRN(setMounted, true);
    })
    .onUpdate((e) => {
      progress.set(Math.min(1, Math.max(0, -e.translationX / width)));
    })
    .onEnd((e) => {
      const toOpen = progress.get() > 0.35 || e.velocityX < -600;
      progress.set(withTiming(toOpen ? 1 : 0, settleTiming));
      scheduleOnRN(setOpen, toOpen);
    });

  const closePan = Gesture.Pan()
    .activeOffsetX(12)
    .failOffsetY([-16, 16])
    .onUpdate((e) => {
      progress.set(Math.min(1, Math.max(0, 1 - e.translationX / width)));
    })
    .onEnd((e) => {
      const toOpen = progress.get() > 0.65 && e.velocityX < 600;
      progress.set(withTiming(toOpen ? 1 : 0, settleTiming));
      scheduleOnRN(setOpen, toOpen);
    });

  const scrimStyle = useAnimatedStyle(() => ({ opacity: progress.get() }));
  const panelStyle = useAnimatedStyle(() => ({
    transform: [{ translateX: (1 - progress.get()) * (width + 32) }],
  }));

  const pick = (block: Block) => {
    if (block.slug === slug) return animateTo(false);
    // Replace, so jumping between blocks never grows the stack.
    router.replace({ pathname: '/[slug]', params: { slug: block.slug } });
  };
  const home = () => {
    animateTo(false);
    if (router.canDismiss()) router.dismissTo('/');
    else router.replace('/');
  };

  return (
    <>
      <GestureDetector gesture={edgePan}>
        <View style={styles.edge}>
          {/* For VoiceOver, TalkBack and anyone who'd rather tap; invisible when the block was opened alone. */}
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Open block menu"
            accessibilityHint="Jump to another block"
            onPress={() => animateTo(true)}
            style={[styles.handle, { opacity: handleVisible ? 1 : 0 }]}
          >
            <View style={styles.handleBar} />
          </Pressable>
        </View>
      </GestureDetector>

      <View
        style={StyleSheet.absoluteFill}
        pointerEvents={open ? 'auto' : 'none'}
        accessibilityElementsHidden={!open}
        importantForAccessibility={open ? 'auto' : 'no-hide-descendants'}
      >
        <GestureDetector gesture={closePan}>
          <View style={StyleSheet.absoluteFill}>
            <Animated.View style={[StyleSheet.absoluteFill, { backgroundColor: colors.scrim }, scrimStyle]}>
              <Pressable
                style={StyleSheet.absoluteFill}
                accessibilityRole="button"
                accessibilityLabel="Close block menu"
                onPress={() => animateTo(false)}
              />
            </Animated.View>
            <Animated.View
              accessibilityViewIsModal={open}
              accessibilityLabel="Block menu"
              style={[
                styles.panel,
                { width, backgroundColor: colors.background, borderColor: colors.hairline },
                panelStyle,
              ]}
            >
              {mounted ? <MenuContent slug={slug} colors={colors} onPick={pick} onHome={home} /> : null}
            </Animated.View>
          </View>
        </GestureDetector>
      </View>
    </>
  );
}

type Item =
  | { type: 'category'; key: string; category: TreeCategory; expanded: boolean }
  | { type: 'row'; key: string; block: Block; first: boolean; last: boolean }
  | { type: 'note'; key: string; text: string };

function MenuContent({
  slug,
  colors,
  onPick,
  onHome,
}: {
  slug: string;
  colors: GalleryColors;
  onPick: (block: Block) => void;
  onHome: () => void;
}) {
  const insets = useSafeAreaInsets();
  const current = categoryOfBlock.get(slug);
  const group = current ? tree.find((g) => g.id === current.groupId) : undefined;
  const [query, setQuery] = useState('');
  const [expanded, setExpanded] = useState<string[]>(current ? [current.id] : []);
  const searching = query.trim().length > 0;

  const toggle = (id: string) =>
    setExpanded((list) => (list.includes(id) ? list.filter((x) => x !== id) : [...list, id]));

  const rows = (list: Block[]): Item[] =>
    list.map((block, i) => ({ type: 'row', key: block.slug, block, first: i === 0, last: i === list.length - 1 }));

  let items: Item[] = [];
  if (searching) {
    const found = searchBlocks(query);
    items = found.length > 0 ? rows(found) : [{ type: 'note', key: 'none', text: `No blocks match “${query.trim()}”.` }];
  } else if (group) {
    for (const category of group.categories) {
      const open = expanded.includes(category.id);
      items.push({ type: 'category', key: `category-${category.id}`, category, expanded: open });
      if (open) items.push(...rows(category.blocks));
    }
  } else {
    items = [{ type: 'note', key: 'search', text: 'Search for a block, or go back to all blocks.' }];
  }

  return (
    <View style={styles.content}>
      <View style={[styles.menuHeader, { paddingTop: insets.top + 8 }]}>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="All blocks"
          accessibilityHint="Goes back to the gallery"
          onPress={onHome}
          hitSlop={8}
          style={({ pressed }) => [styles.home, pressed && styles.pressed]}
        >
          <Ionicons name="chevron-back" size={20} color={colors.ink} />
          <Text style={[type.body, { color: colors.ink }]}>All blocks</Text>
        </Pressable>
        {group && !searching ? (
          <Text style={[styles.menuTitle, { color: colors.ink }]} accessibilityRole="header">
            {group.name}
          </Text>
        ) : null}
        <SearchField value={query} onChangeText={setQuery} colors={colors} />
      </View>
      <FlashList
        data={items}
        extraData={slug}
        keyExtractor={(item) => item.key}
        getItemType={(item) => item.type}
        keyboardDismissMode="on-drag"
        keyboardShouldPersistTaps="handled"
        ListFooterComponent={<View style={{ height: insets.bottom + 24 }} />}
        renderItem={({ item }) => (
          <View style={styles.cell}>
            {item.type === 'note' ? (
              <Text style={[type.secondary, styles.note, { color: colors.secondary }]}>{item.text}</Text>
            ) : item.type === 'category' ? (
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={`${item.category.name}, ${plural(item.category.blocks.length)}`}
                accessibilityState={{ expanded: item.expanded }}
                onPress={() => toggle(item.category.id)}
                style={({ pressed }) => [styles.categoryRow, pressed && styles.pressed]}
              >
                <Text style={[styles.categoryName, { color: colors.ink }]} numberOfLines={1}>
                  {item.category.name}
                </Text>
                <Text style={[type.secondary, { color: colors.secondary }]}>{item.category.blocks.length}</Text>
                <View style={styles.flex} />
                <Ionicons
                  name={item.expanded ? 'chevron-down' : 'chevron-forward'}
                  size={16}
                  color={colors.secondary}
                />
              </Pressable>
            ) : (
              <BlockRow
                block={item.block}
                first={item.first}
                last={item.last}
                current={item.block.slug === slug}
                colors={colors}
                onPress={() => onPick(item.block)}
              />
            )}
          </View>
        )}
      />
    </View>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  pressed: { opacity: 0.55 },
  edge: { position: 'absolute', top: 0, bottom: 0, right: 0, width: EDGE },
  handle: {
    alignItems: 'center',
    height: 72,
    justifyContent: 'center',
    marginTop: -36,
    position: 'absolute',
    right: 0,
    top: '50%',
    width: EDGE,
  },
  handleBar: { backgroundColor: 'rgba(128,128,128,0.55)', borderRadius: 2, height: 40, width: 4 },
  panel: {
    borderLeftWidth: StyleSheet.hairlineWidth,
    bottom: 0,
    elevation: 16,
    position: 'absolute',
    right: 0,
    shadowColor: '#000',
    shadowOffset: { width: -4, height: 0 },
    shadowOpacity: 0.18,
    shadowRadius: 24,
    top: 0,
  },
  content: { flex: 1 },
  menuHeader: { gap: 12, paddingBottom: 8, paddingHorizontal: gutter },
  home: { alignItems: 'center', alignSelf: 'flex-start', flexDirection: 'row', height: 40, marginLeft: -6 },
  menuTitle: { fontSize: 28, fontWeight: '700', letterSpacing: -0.6 },
  cell: { paddingHorizontal: gutter },
  categoryRow: {
    alignItems: 'center',
    flexDirection: 'row',
    gap: 8,
    minHeight: 44,
    paddingHorizontal: 4,
    paddingTop: 12,
  },
  categoryName: { fontSize: 16, fontWeight: '600', flexShrink: 1 },
  note: { paddingHorizontal: 4, paddingTop: 12 },
});
