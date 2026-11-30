package com.ngocdevv.nativecook.gallery

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Ease-out for the gallery's own motion. */
val GalleryEase = CubicBezierEasing(0.2f, 0f, 0f, 1f)

private const val HOME_ROWS = 4
private const val CHIPS_INDEX = 2 // header, search, then the chips

/**
 * The gallery's root: the title, a search over every block, the parent categories as chips, and the
 * child categories of the chosen parent (or of all of them) with their first blocks.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun HomeScreen(
    list: LazyListState,
    parent: String?,
    onParent: (String?) -> Unit,
    query: String,
    onQuery: (String) -> Unit,
    onCategory: (GalleryCategory) -> Unit,
    onOpen: (Block) -> Unit,
) {
    val palette = LocalGalleryPalette.current
    val reduceMotion = LocalReduceMotion.current
    val bars = WindowInsets.systemBars.asPaddingValues()
    val density = LocalDensity.current
    val searching = query.isNotBlank()
    val results = remember(query) { GalleryTree.search(query) }
    val shownGroups = GalleryTree.groups.filter { parent == null || it.id == parent }

    // A new parent fades its sections in and lifts them a little; the chips stay put.
    val reveal = remember { Animatable(1f) }
    var first by remember { mutableStateOf(true) }
    LaunchedEffect(parent) {
        if (first) { first = false; return@LaunchedEffect }
        if (list.firstVisibleItemIndex > CHIPS_INDEX) list.scrollToItem(CHIPS_INDEX)
        if (reduceMotion) return@LaunchedEffect
        reveal.snapTo(0f)
        reveal.animateTo(1f, tween(240, easing = GalleryEase))
    }
    val chipsStuck by remember { derivedStateOf { list.firstVisibleItemIndex >= CHIPS_INDEX } }
    val lift = with(density) { 12.dp.toPx() }
    val sectionMotion = Modifier.graphicsLayer {
        alpha = reveal.value
        translationY = (1f - reveal.value) * lift
    }

    LazyColumn(
        state = list,
        // Below the status bar, so the chips stick under it rather than behind it.
        modifier = Modifier.fillMaxSize().background(palette.background).windowInsetsPadding(WindowInsets.statusBars),
        contentPadding = PaddingValues(bottom = bars.calculateBottomPadding() + 32.dp),
    ) {
        item(key = "header") { HomeHeader() }
        item(key = "search") {
            SearchField(query, onQuery, modifier = Modifier.padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 12.dp))
        }

        if (searching) {
            item(key = "results") {
                Overline(
                    if (results.isEmpty()) "No blocks match" else plural(results.size, "result"),
                    modifier = Modifier.padding(start = 32.dp, end = 32.dp, top = 12.dp, bottom = 8.dp),
                )
            }
            itemsIndexed(results, key = { _, block -> "result:${block.slug}" }) { index, block ->
                BlockRow(
                    block = block,
                    position = GroupPosition.of(index, results.size),
                    onOpen = { onOpen(block) },
                    modifier = Modifier.padding(horizontal = 16.dp),
                )
            }
            return@LazyColumn
        }

        stickyHeader(key = "chips") { ParentChips(parent = parent, onParent = onParent, stuck = chipsStuck) }

        if (GalleryTree.groups.isEmpty()) {
            item(key = "empty") { Empty() }
        }

        shownGroups.forEach { group ->
            if (parent == null) {
                item(key = "group:${group.id}") {
                    Overline(group.name, modifier = sectionMotion.padding(start = 32.dp, end = 32.dp, top = 20.dp))
                }
            }
            group.categories.forEach { category -> homeSection(category, sectionMotion, onCategory, onOpen) }
        }
    }
}

private fun LazyListScope.homeSection(
    category: GalleryCategory,
    motion: Modifier,
    onCategory: (GalleryCategory) -> Unit,
    onOpen: (Block) -> Unit,
) {
    val shown = category.blocks.take(HOME_ROWS)
    val more = category.blocks.size > HOME_ROWS
    val rows = shown.size + if (more) 1 else 0
    item(key = "section:${category.id}") {
        SectionHeader(category, onClick = { onCategory(category) }, modifier = motion)
    }
    itemsIndexed(shown, key = { _, block -> "home:${category.id}:${block.slug}" }) { index, block ->
        BlockRow(
            block = block,
            position = GroupPosition.of(index, rows),
            onOpen = { onOpen(block) },
            modifier = motion.padding(horizontal = 16.dp),
        )
    }
    if (more) {
        item(key = "more:${category.id}") {
            Box(modifier = motion.padding(horizontal = 16.dp)) {
                SeeAllRow(category.blocks.size, onOpen = { onCategory(category) }, label = category.name)
            }
        }
    }
}

@Composable
private fun HomeHeader() {
    val palette = LocalGalleryPalette.current
    Box(modifier = Modifier.fillMaxWidth().padding(top = 20.dp, bottom = 12.dp)) {
        TitleGlow(modifier = Modifier.matchParentSize().offset(y = (-6).dp))
        Column(
            verticalArrangement = Arrangement.spacedBy(4.dp),
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
        ) {
            Text(
                text = "Native Cook",
                color = palette.ink,
                fontSize = 34.sp,
                lineHeight = 40.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.8).sp,
                modifier = Modifier.semantics { heading() },
            )
            Text(
                text = "$GALLERY_TIER · Jetpack Compose · ${plural(GalleryTree.blockCount, "block")}",
                color = palette.secondary,
                fontSize = 13.sp,
            )
        }
    }
}

@Composable
private fun ParentChips(parent: String?, onParent: (String?) -> Unit, stuck: Boolean) {
    val palette = LocalGalleryPalette.current
    val options = listOf<Pair<String?, String>>(null to "All") + GalleryTree.groups.map { it.id to it.name }
    val chipsList = rememberLazyListState()
    // Keep the chosen chip in view when it changes from elsewhere.
    LaunchedEffect(parent) {
        val i = options.indexOfFirst { it.first == parent }
        val visible = chipsList.layoutInfo.visibleItemsInfo
        if (visible.isNotEmpty() && (i <= visible.first().index || i >= visible.last().index)) chipsList.animateScrollToItem((i - 1).coerceAtLeast(0))
    }
    LazyRow(
        state = chipsList,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        contentPadding = PaddingValues(horizontal = 16.dp),
        modifier = Modifier
            .fillMaxWidth()
            .background(palette.background)
            .drawBehind {
                if (stuck) drawRect(palette.hairline, topLeft = Offset(0f, size.height - 1.dp.toPx()), size = Size(size.width, 1.dp.toPx()))
            }
            .padding(top = 8.dp, bottom = 6.dp),
    ) {
        items(options.size) { i ->
            val (id, name) = options[i]
            ParentChip(name = name, selected = id == parent, onClick = { onParent(id) })
        }
    }
}

@Composable
private fun ParentChip(name: String, selected: Boolean, onClick: () -> Unit) {
    val palette = LocalGalleryPalette.current
    val reduceMotion = LocalReduceMotion.current
    val underline by animateFloatAsState(
        targetValue = if (selected) 1f else 0f,
        animationSpec = if (reduceMotion) tween(0) else tween(220, easing = GalleryEase),
        label = "underline",
    )
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        FilterChip(
            selected = selected,
            onClick = onClick,
            label = { Text(name, fontSize = 14.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium) },
            shape = CircleShape,
            colors = FilterChipDefaults.filterChipColors(
                containerColor = palette.background,
                labelColor = palette.ink,
                selectedContainerColor = palette.ink,
                selectedLabelColor = palette.onInk,
            ),
            border = FilterChipDefaults.filterChipBorder(
                enabled = true,
                selected = selected,
                borderColor = if (palette.dark) palette.hairline.copy(alpha = 0.18f) else palette.hairline.copy(alpha = 0.14f),
                selectedBorderColor = palette.ink,
                borderWidth = 1.dp,
                selectedBorderWidth = 1.dp,
            ),
            modifier = Modifier
                .height(34.dp)
                .semantics {
                    contentDescription = "$name categories"
                    this.selected = selected
                },
        )
        Spacer(Modifier.height(4.dp))
        GradientBar(
            modifier = Modifier
                .width(28.dp)
                .height(2.dp)
                .graphicsLayer {
                    alpha = underline
                    scaleX = 0.4f + 0.6f * underline
                },
        )
    }
}

@Composable
private fun SectionHeader(category: GalleryCategory, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val palette = LocalGalleryPalette.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .padding(top = 16.dp)
            .clickable(onClickLabel = "Show all") { onClick() }
            .semantics(mergeDescendants = true) {
                contentDescription = "${category.name}, ${plural(category.blocks.size, "block")}"
                heading()
            }
            .heightIn(min = 44.dp)
            .padding(start = 32.dp, end = 24.dp),
    ) {
        Text(
            text = category.name,
            color = palette.ink,
            fontSize = 20.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = (-0.3).sp,
        )
        Spacer(Modifier.width(8.dp))
        Text(text = "${category.blocks.size}", color = palette.secondary, fontSize = 15.sp, modifier = Modifier.weight(1f))
        Chevron()
    }
}

@Composable
private fun Empty() {
    val palette = LocalGalleryPalette.current
    Column(
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 32.dp),
    ) {
        Text(text = "No blocks yet", color = palette.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
        Text(
            text = "Add the first one from the repository root, then build again: npm run new -- <category> <slug>",
            color = palette.secondary,
            fontSize = 15.sp,
            lineHeight = 22.sp,
        )
    }
}

/** Every block of one child category, under its parent's name. */
@Composable
fun CategoryScreen(category: GalleryCategory, onBack: () -> Unit, onOpen: (Block) -> Unit) {
    val palette = LocalGalleryPalette.current
    val bars = WindowInsets.systemBars.asPaddingValues()
    val list = rememberLazyListState()
    val titleAway by remember { derivedStateOf { list.firstVisibleItemIndex > 0 } }

    Box(modifier = Modifier.fillMaxSize().background(palette.background)) {
        LazyColumn(
            state = list,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(top = bars.calculateTopPadding() + 52.dp, bottom = bars.calculateBottomPadding() + 32.dp),
        ) {
            item(key = "title") {
                Box(modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp)) {
                    TitleGlow(modifier = Modifier.matchParentSize())
                    Column(
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                        modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
                    ) {
                        Overline(category.group.name)
                        Text(
                            text = category.name,
                            color = palette.ink,
                            fontSize = 34.sp,
                            lineHeight = 40.sp,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = (-0.8).sp,
                            modifier = Modifier.semantics { heading() },
                        )
                        Text(text = plural(category.blocks.size, "block"), color = palette.secondary, fontSize = 13.sp)
                    }
                }
            }
            itemsIndexed(category.blocks, key = { _, block -> block.slug }) { index, block ->
                BlockRow(
                    block = block,
                    position = GroupPosition.of(index, category.blocks.size),
                    onOpen = { onOpen(block) },
                    modifier = Modifier.padding(horizontal = 16.dp),
                )
            }
        }

        // The bar: a back button, and the category's name once the large title has scrolled away.
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(if (titleAway) palette.background else palette.background.copy(alpha = 0f))
                .padding(top = bars.calculateTopPadding())
                .height(52.dp),
        ) {
            IconButton(onClick = onBack, modifier = Modifier.align(Alignment.CenterStart).padding(start = 4.dp)) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "Back", tint = palette.ink)
            }
            AnimatedVisibility(
                visible = titleAway,
                enter = fadeIn(tween(160)),
                exit = fadeOut(tween(120)),
                modifier = Modifier.align(Alignment.Center),
            ) {
                Text(category.name, color = palette.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            }
            if (titleAway) {
                Box(Modifier.align(Alignment.BottomStart).fillMaxWidth().height(1.dp).background(palette.hairline))
            }
        }
    }
}
