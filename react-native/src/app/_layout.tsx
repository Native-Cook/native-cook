import { DarkTheme, DefaultTheme, ThemeProvider } from 'expo-router';
import { Stack } from 'expo-router/stack';
import { StatusBar } from 'expo-status-bar';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { SafeAreaProvider } from 'react-native-safe-area-context';

import { useGalleryColors, useIsDark } from '@/gallery/theme';

export default function RootLayout() {
  const dark = useIsDark();
  const colors = useGalleryColors();
  const base = dark ? DarkTheme : DefaultTheme;
  const theme = {
    ...base,
    colors: {
      ...base.colors,
      background: colors.background,
      card: colors.background,
      border: colors.hairline,
      primary: colors.ink,
      text: colors.ink,
    },
  };

  return (
    <GestureHandlerRootView style={{ flex: 1 }}>
      <SafeAreaProvider>
        <ThemeProvider value={theme}>
          {/* The gallery follows the system; an open block sets its own (see DemoScreen). */}
          <StatusBar style="auto" />
          {/* No header anywhere: a block has the whole screen, so a recording shows nothing else. */}
          <Stack screenOptions={{ contentStyle: { backgroundColor: colors.background }, headerShown: false }} />
        </ThemeProvider>
      </SafeAreaProvider>
    </GestureHandlerRootView>
  );
}
