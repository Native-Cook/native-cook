package com.ngocdevv.nativecook.gallery

import android.app.Activity
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import kotlinx.coroutines.delay

/** The screen on show: Home, a child category, or a block (opened from either). */
private data class Route(val category: String?, val block: String?) {
    val depth get() = if (block != null) 2 else if (category != null) 1 else 0
}

/**
 * The gallery, a category, or the block that is open. A block has the whole screen; a pull from its
 * right edge brings in a menu of its neighbours, and the system's back gesture or button leaves it.
 * [initialSlug] (`--es block <slug>`) opens that block at once; back from it goes to Home.
 */
@Composable
fun GalleryApp(initialSlug: String? = null, showHandle: Boolean = true) {
    var openSlug by rememberSaveable { mutableStateOf(initialSlug) }
    var categoryId by rememberSaveable { mutableStateOf<String?>(null) }
    var parent by rememberSaveable { mutableStateOf<String?>(null) }
    var query by rememberSaveable { mutableStateOf("") }
    val homeList = rememberLazyListState()
    val open = GalleryTree.block(openSlug)
    val category = GalleryTree.category(categoryId)
    val route = Route(category?.id, open?.slug)

    GalleryTheme {
        val palette = LocalGalleryPalette.current
        val reduceMotion = LocalReduceMotion.current
        val menu = rememberBlockMenuState()

        // System bar icons: the theme's on the gallery, light over a block (blocks are mostly dark),
        // and the theme's again once the menu covers most of the bar.
        val view = LocalView.current
        val menuCovers by remember { derivedStateOf { menu.progress.value > 0.5f } }
        // Switched halfway through the slide, when the incoming screen covers most of the bar.
        val blockShown by produceState(open != null, open != null) {
            if (!reduceMotion) delay(160)
            value = open != null
        }
        val lightBars = !palette.dark && (!blockShown || menuCovers)
        SideEffect {
            val window = (view.context as? Activity)?.window ?: return@SideEffect
            WindowCompat.getInsetsController(window, view).apply {
                isAppearanceLightStatusBars = lightBars
                isAppearanceLightNavigationBars = lightBars
            }
        }

        Box(modifier = Modifier.fillMaxSize().background(if (open != null) BlockBackdrop else palette.background)) {
            AnimatedContent(
                targetState = route,
                contentKey = { it },
                transitionSpec = {
                    val ms = if (reduceMotion) 0 else 320
                    val forward = targetState.depth > initialState.depth
                    when {
                        reduceMotion -> EnterTransition.None togetherWith ExitTransition.None
                        // One block replaced by another from the menu: a quick cross-fade in place.
                        targetState.depth == 2 && initialState.depth == 2 ->
                            fadeIn(tween(200)) togetherWith fadeOut(tween(200))
                        forward ->
                            (slideInHorizontally(tween(ms, easing = GalleryEase)) { it } togetherWith
                                (slideOutHorizontally(tween(ms, easing = GalleryEase)) { -it / 4 } + fadeOut(tween(ms))))
                                .apply { targetContentZIndex = 1f }
                        else ->
                            ((slideInHorizontally(tween(ms, easing = GalleryEase)) { -it / 4 } + fadeIn(tween(ms))) togetherWith
                                slideOutHorizontally(tween(ms, easing = GalleryEase)) { it })
                                .apply { targetContentZIndex = -1f }
                    }
                },
                modifier = Modifier.fillMaxSize(),
                label = "screen",
            ) { shown ->
                val block = GalleryTree.block(shown.block)
                val shownCategory = GalleryTree.category(shown.category)
                when {
                    block != null -> Box(modifier = Modifier.fillMaxSize().background(BlockBackdrop)) { block.demo() }
                    shownCategory != null -> CategoryScreen(
                        category = shownCategory,
                        onBack = { categoryId = null },
                        onOpen = { openSlug = it.slug },
                    )
                    else -> HomeScreen(
                        list = homeList,
                        parent = parent,
                        onParent = { parent = it },
                        query = query,
                        onQuery = { query = it },
                        onCategory = { categoryId = it.id },
                        onOpen = { openSlug = it.slug },
                    )
                }
            }

            BackHandler(enabled = open == null && category != null) { categoryId = null }
            if (open != null) {
                BackHandler { openSlug = null }
                // Composed after the block's back handler, so a back with the menu out closes the menu.
                BlockMenuOverlay(
                    state = menu,
                    current = open,
                    showHandle = showHandle,
                    onOpen = { openSlug = it.slug },
                    onGallery = {
                        menu.hide()
                        openSlug = null
                        categoryId = null
                    },
                )
            }
        }
    }
}
