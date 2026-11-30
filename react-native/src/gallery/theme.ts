import { useColorScheme } from 'react-native';

// The gallery's own look: monochrome, light and dark following the system, with one gradient as
// the only colour. Blocks bring their colours with them and don't read these.

export type GalleryColors = {
  background: string;
  surface: string;
  surfacePressed: string;
  ink: string;
  /** Text on an ink fill (the selected chip). */
  inkInverse: string;
  secondary: string;
  hairline: string;
  scrim: string;
};

export const lightColors: GalleryColors = {
  background: '#FAFAFA',
  surface: '#FFFFFF',
  surfacePressed: '#F0F0F0',
  ink: '#0A0A0A',
  inkInverse: '#FAFAFA',
  secondary: '#6B6B6B',
  hairline: 'rgba(0,0,0,0.08)',
  scrim: 'rgba(0,0,0,0.32)',
};

export const darkColors: GalleryColors = {
  background: '#0A0A0A',
  surface: '#141414',
  surfacePressed: '#1F1F1F',
  ink: '#F5F5F5',
  inkInverse: '#0A0A0A',
  secondary: '#8E8E8E',
  hairline: 'rgba(255,255,255,0.10)',
  scrim: 'rgba(0,0,0,0.55)',
};

/** The one gradient, sunset to cyan. Nothing else in the gallery is coloured. */
export const gradient = ['#FF6A3D', '#FF2E93', '#7B5CFF', '#2FD4FF'] as const;

export function useIsDark(): boolean {
  return useColorScheme() === 'dark';
}

export function useGalleryColors(): GalleryColors {
  return useIsDark() ? darkColors : lightColors;
}

/** System font throughout; sizes from the shared spec. */
export const type = {
  largeTitle: { fontSize: 34, fontWeight: '700', letterSpacing: -0.8 },
  row: { fontSize: 16, fontWeight: '600' },
  body: { fontSize: 16 },
  secondary: { fontSize: 13 },
  overline: { fontSize: 13, fontWeight: '600', letterSpacing: 0.6, textTransform: 'uppercase' },
} as const;

export const gutter = 16;
export const radius = 12;
