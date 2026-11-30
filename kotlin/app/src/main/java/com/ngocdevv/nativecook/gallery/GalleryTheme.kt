package com.ngocdevv.nativecook.gallery

import android.provider.Settings
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

/**
 * The gallery's own look: monochrome, following the system's light or dark setting, with one
 * gradient as its only colour. Blocks bring their colours with them and don't read these.
 */
@Immutable
data class GalleryPalette(
    val dark: Boolean,
    val background: Color,
    val surface: Color,
    val ink: Color,
    val secondary: Color,
    val hairline: Color,
    /** Text on an ink pill: the background colour, so a selected chip reads as a cut-out. */
    val onInk: Color,
    /** A search field or a pressed row: one step off the surface. */
    val fill: Color,
    val scrim: Color,
)

private val Light = GalleryPalette(
    dark = false,
    background = Color(0xFFFAFAFA),
    surface = Color(0xFFFFFFFF),
    ink = Color(0xFF0A0A0A),
    secondary = Color(0xFF6B6B6B),
    hairline = Color(0x14000000),
    onInk = Color(0xFFFAFAFA),
    fill = Color(0x0D000000),
    scrim = Color(0x59000000),
)

private val Dark = GalleryPalette(
    dark = true,
    background = Color(0xFF0A0A0A),
    surface = Color(0xFF141414),
    ink = Color(0xFFF5F5F5),
    secondary = Color(0xFF8E8E8E),
    hairline = Color(0x1AFFFFFF),
    onInk = Color(0xFF0A0A0A),
    fill = Color(0x14FFFFFF),
    scrim = Color(0x99000000),
)

/** The one gradient, sunset to cyan. Nothing else in the gallery is coloured. */
object GalleryGradient {
    val colors = listOf(Color(0xFFFF6A3D), Color(0xFFFF2E93), Color(0xFF7B5CFF), Color(0xFF2FD4FF))
    val horizontal: Brush = Brush.horizontalGradient(colors)
    val vertical: Brush = Brush.verticalGradient(colors)
}

/** What a block screen sits on, as before the redesign: blocks paint over it. */
val BlockBackdrop = Color(0xFF121210)

val LocalGalleryPalette = staticCompositionLocalOf { Light }

/** True when the system asks for no animation (Accessibility → Remove animations). */
val LocalReduceMotion = staticCompositionLocalOf { false }

@Composable
fun GalleryTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val palette = if (dark) Dark else Light
    val context = LocalContext.current
    val reduceMotion = remember(context) {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
    val scheme = if (dark) {
        darkColorScheme(
            primary = palette.ink, onPrimary = palette.onInk,
            background = palette.background, onBackground = palette.ink,
            surface = palette.surface, onSurface = palette.ink, onSurfaceVariant = palette.secondary,
            outline = palette.hairline,
        )
    } else {
        lightColorScheme(
            primary = palette.ink, onPrimary = palette.onInk,
            background = palette.background, onBackground = palette.ink,
            surface = palette.surface, onSurface = palette.ink, onSurfaceVariant = palette.secondary,
            outline = palette.hairline,
        )
    }
    CompositionLocalProvider(LocalGalleryPalette provides palette, LocalReduceMotion provides reduceMotion) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
