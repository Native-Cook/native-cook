import Ionicons from '@expo/vector-icons/Ionicons';
import { FlashList } from '@shopify/flash-list';
import { useRouter } from 'expo-router';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { gutter, type, useGalleryColors, useIsDark } from './theme';
import { categoryById, plural } from './tree';
import { BlockRow, Overline, TitleGlow } from './ui';

/** Every block of one child category, under its name with the parent's above it. */
export function CategoryScreen({ id }: { id: string }) {
  const router = useRouter();
  const insets = useSafeAreaInsets();
  const colors = useGalleryColors();
  const dark = useIsDark();
  const category = categoryById.get(id);
  const list = category?.blocks ?? [];

  const back = () => (router.canGoBack() ? router.back() : router.replace('/'));

  const header = (
    <View style={[styles.header, { paddingTop: insets.top + 4 }]}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Back to Native Cook"
        onPress={back}
        hitSlop={8}
        style={({ pressed }) => [styles.back, pressed && styles.pressed]}
      >
        <Ionicons name="chevron-back" size={22} color={colors.ink} />
        <Text style={[type.body, { color: colors.ink }]}>Native Cook</Text>
      </Pressable>
      <View style={styles.titleBlock}>
        <TitleGlow dark={dark} />
        {category ? <Overline text={category.groupName} colors={colors} /> : null}
        <Text style={[type.largeTitle, { color: colors.ink }]} accessibilityRole="header">
          {category?.name ?? 'Not found'}
        </Text>
        <Text style={[type.secondary, { color: colors.secondary }]}>
          {category ? plural(list.length) : `No category is named “${id}”.`}
        </Text>
      </View>
    </View>
  );

  return (
    <View style={[styles.screen, { backgroundColor: colors.background }]}>
      <FlashList
        data={list}
        keyExtractor={(block) => block.slug}
        ListHeaderComponent={header}
        ListFooterComponent={<View style={{ height: insets.bottom + 32 }} />}
        renderItem={({ item, index }) => (
          <View style={styles.cell}>
            <BlockRow
              block={item}
              first={index === 0}
              last={index === list.length - 1}
              colors={colors}
              onPress={() => router.push({ pathname: '/[slug]', params: { slug: item.slug } })}
            />
          </View>
        )}
      />
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1 },
  header: { paddingHorizontal: gutter, paddingBottom: 20 },
  back: { alignItems: 'center', alignSelf: 'flex-start', flexDirection: 'row', height: 44, marginLeft: -6 },
  pressed: { opacity: 0.5 },
  titleBlock: { gap: 4, paddingTop: 8 },
  cell: { paddingHorizontal: gutter },
});
