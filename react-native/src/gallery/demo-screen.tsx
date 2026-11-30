import { useRouter } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import { Suspense } from 'react';
import { StyleSheet, Text, View } from 'react-native';

import { BlockMenu } from './block-menu';
import { blocks } from './registry';
import { useGalleryColors } from './theme';

/**
 * One block on the whole screen. Leave it with the system's back gesture or button, or drag in from
 * the right edge for the block menu.
 */
export function DemoScreen({ slug }: { slug: string }) {
  const colors = useGalleryColors();
  // Opened alone (a deep link before a recording), the menu's handle stays invisible.
  const handleVisible = useRouter().canGoBack();
  const block = blocks.find((b) => b.slug === slug);
  if (!block) {
    return (
      <View style={[styles.screen, styles.missing, { backgroundColor: colors.background }]}>
        <Text style={[styles.missingText, { color: colors.secondary }]}>No block is named “{slug}”.</Text>
        <BlockMenu slug={slug} handleVisible />
      </View>
    );
  }
  return (
    <View style={[styles.screen, { backgroundColor: colors.background }]}>
      {/* Blocks were made under a light status bar. */}
      <StatusBar style="light" />
      <Suspense fallback={null}>
        <block.Demo />
      </Suspense>
      <BlockMenu slug={slug} handleVisible={handleVisible} />
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1 },
  missing: { alignItems: 'center', justifyContent: 'center', padding: 24 },
  missingText: { fontSize: 15, textAlign: 'center' },
});
