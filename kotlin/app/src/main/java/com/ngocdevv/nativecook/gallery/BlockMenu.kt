package com.ngocdevv.nativecook.gallery

import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.launch
import kotlin.coroutines.cancellation.CancellationException

/** How far the block menu is pulled in, 0 (hidden) to 1 (open). */
@Stable
class BlockMenuState(private val scope: CoroutineScope) {
    val progress = Animatable(0f)
    val visible by derivedStateOf { progress.value > 0f }

    fun open() { scope.launch { progress.animateTo(1f, spring(dampingRatio = 1f, stiffness = 500f)) } }
    fun close() { scope.launch { progress.animateTo(0f, tween(220, easing = GalleryEase)) } }
    fun hide() { scope.launch { progress.snapTo(0f) } }
    fun snapTo(value: Float) {
        // Undispatched, so every drag delta lands before the drag's settle runs.
        scope.launch(start = CoroutineStart.UNDISPATCHED) { progress.snapTo(value.coerceIn(0f, 1f)) }
    }

    /** Ends a drag: a fling or a pull past the middle decides which way it goes. */
    fun settle(velocity: Float, panelWidth: Float) {
        val flung = velocity / panelWidth // panels per second, negative = towards open
        when {
            flung < -1.2f -> open()
            flung > 1.2f -> close()
            progress.value > 0.5f -> open()
            else -> close()
        }
    }
}

@Composable
fun rememberBlockMenuState(): BlockMenuState {
    val scope = rememberCoroutineScope()
    return remember { BlockMenuState(scope) }
}

private val EdgeWidth = 20.dp

/**
 * Over an open block: a strip along the right edge that pulls in the menu, a small handle on it,
 * and the menu itself — a panel of the block's parent category over a dimmed scrim. The block keeps
 * every touch outside the strip. The system's back gesture or button closes the panel first.
 */
@Composable
fun BlockMenuOverlay(
    state: BlockMenuState,
    current: Block,
    showHandle: Boolean,
    onOpen: (Block) -> Unit,
    onGallery: () -> Unit,
) {
    val palette = LocalGalleryPalette.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current

    // Predictive back: the panel follows the back gesture out, and comes back if it is cancelled.
    PredictiveBackHandler(enabled = state.visible) { events ->
        val start = state.progress.value
        try {
            events.collect { event -> state.progress.snapTo(start * (1f - event.progress)) }
            scope.launch { state.progress.animateTo(0f, tween(160, easing = GalleryEase)) }
        } catch (e: CancellationException) {
            scope.launch { state.progress.animateTo(1f, spring(dampingRatio = 1f, stiffness = 500f)) }
            throw e
        }
    }
    LaunchedEffect(state.visible) { if (!state.visible) focus.clearFocus() }

    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
        val panelWidth = min(maxWidth * 0.82f, 360.dp)
        val panelPx = with(density) { panelWidth.toPx() }
        val drag = rememberDraggableState { delta -> state.snapTo(state.progress.value - delta / panelPx) }

        // The edge strip, always composed so a drag that starts on it survives the panel appearing;
        // the panel covers it once it is out. Only its middle is kept from the system's back gesture (Android allows
        // 200dp per edge), so a swipe above or below it still leaves the block as before.
        Box(
            modifier = Modifier
                .align(Alignment.CenterEnd)
                .width(EdgeWidth)
                .fillMaxHeight()
                .draggable(
                    drag,
                    Orientation.Horizontal,
                    startDragImmediately = false,
                    onDragStopped = { v -> state.settle(v, panelPx) },
                ),
        ) {
            Box(
                contentAlignment = Alignment.CenterEnd,
                modifier = Modifier
                    .align(Alignment.Center)
                    .height(200.dp)
                    .fillMaxWidth()
                    .systemGestureExclusion()
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        role = Role.Button,
                        onClickLabel = "Open",
                        onClick = state::open,
                    )
                    .semantics { contentDescription = "Open block menu" },
            ) {
                if (showHandle && !state.visible) {
                    Box(
                        modifier = Modifier
                            .padding(end = 5.dp)
                            .size(width = 4.dp, height = 44.dp)
                            .clip(RoundedCornerShape(50))
                            .background(Color(0xFF8E8E8E).copy(alpha = 0.75f))
                            .border(0.5.dp, Color.White.copy(alpha = 0.35f), RoundedCornerShape(50)),
                    )
                }
            }
        }

        if (state.visible) {
            // The scrim: tap to close, or drag it right with the panel.
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer { alpha = state.progress.value }
                    .background(palette.scrim)
                    .draggable(drag, Orientation.Horizontal, onDragStopped = { v -> state.settle(v, panelPx) })
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClickLabel = "Close menu",
                        onClick = state::close,
                    ),
            )
            Box(
                modifier = Modifier
                    .align(Alignment.CenterEnd)
                    .width(panelWidth)
                    .fillMaxHeight()
                    .graphicsLayer { translationX = (1f - state.progress.value) * (panelPx + 24f) }
                    .shadow(24.dp, RoundedCornerShape(topStart = 24.dp, bottomStart = 24.dp), clip = false)
                    .clip(RoundedCornerShape(topStart = 24.dp, bottomStart = 24.dp))
                    .background(palette.background)
                    .draggable(drag, Orientation.Horizontal, onDragStopped = { v -> state.settle(v, panelPx) })
                    .semantics { paneTitle = "Block menu" },
            ) {
                MenuPanel(
                    current = current,
                    onOpen = { block ->
                        focus.clearFocus()
                        if (block.slug != current.slug) onOpen(block)
                        state.close()
                    },
                    onGallery = onGallery,
                    onClose = state::close,
                )
            }
        }
    }
}

@Composable
private fun MenuPanel(current: Block, onOpen: (Block) -> Unit, onGallery: () -> Unit, onClose: () -> Unit) {
    val palette = LocalGalleryPalette.current
    val bars = WindowInsets.systemBars.asPaddingValues()
    val here = GalleryTree.categoryOf(current)
    val group = here?.group
    var query by remember { mutableStateOf("") }
    val results = remember(query) { GalleryTree.search(query) }
    val expanded = remember { mutableStateListOf<String>() }
    LaunchedEffect(here?.id) { here?.id?.let { if (it !in expanded) expanded += it } }

    val list = rememberLazyListState()
    // Open at the current block: header items, then each category's header and, if open, its rows.
    LaunchedEffect(current.slug) {
        if (group == null || here == null) return@LaunchedEffect
        var index = 1
        for (category in group.categories) {
            if (category.id == here.id) {
                index += 1 + category.blocks.indexOfFirst { it.slug == current.slug }.coerceAtLeast(0)
                break
            }
            index += 1 + if (category.id in expanded) category.blocks.size else 0
        }
        list.scrollToItem((index - 3).coerceAtLeast(0))
    }

    Column(modifier = Modifier.fillMaxSize().padding(top = bars.calculateTopPadding())) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().height(52.dp).padding(start = 4.dp, end = 4.dp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .clip(RoundedCornerShape(50))
                    .clickable(role = Role.Button, onClick = onGallery)
                    .semantics(mergeDescendants = true) { contentDescription = "All blocks, back to the gallery" }
                    .heightIn(min = 44.dp)
                    .padding(start = 8.dp, end = 12.dp),
            ) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = null, tint = palette.ink, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(8.dp))
                Text("All blocks", color = palette.ink, fontSize = 15.sp, fontWeight = FontWeight.Medium)
            }
            Spacer(Modifier.weight(1f))
            IconButton(onClick = onClose) {
                Icon(Icons.Rounded.Close, contentDescription = "Close menu", tint = palette.secondary)
            }
        }
        SearchField(query, { query = it }, modifier = Modifier.padding(horizontal = 16.dp).padding(bottom = 8.dp))

        LazyColumn(
            state = list,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = bars.calculateBottomPadding() + 24.dp),
        ) {
            if (query.isNotBlank()) {
                item(key = "results") {
                    Overline(
                        if (results.isEmpty()) "No blocks match" else plural(results.size, "result"),
                        modifier = Modifier.padding(start = 16.dp, top = 12.dp, bottom = 8.dp),
                    )
                }
                itemsIndexed(results, key = { _, b -> "r:${b.slug}" }) { index, block ->
                    MenuRow(block, GroupPosition.of(index, results.size), block.slug == current.slug, onOpen = { onOpen(block) })
                }
                return@LazyColumn
            }
            item(key = "title") {
                Column(modifier = Modifier.padding(start = 16.dp, top = 12.dp, bottom = 4.dp)) {
                    Overline("In this group")
                    Text(
                        text = group?.name ?: "Blocks",
                        color = palette.ink,
                        fontSize = 24.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = (-0.5).sp,
                        modifier = Modifier.padding(top = 2.dp).semantics { heading() },
                    )
                }
            }
            group?.categories?.forEach { category ->
                val open = category.id in expanded
                item(key = "c:${category.id}") {
                    DisclosureHeader(category, open, onToggle = {
                        if (open) expanded -= category.id else expanded += category.id
                    })
                }
                if (open) {
                    itemsIndexed(category.blocks, key = { _, b -> "b:${category.id}:${b.slug}" }) { index, block ->
                        MenuRow(
                            block,
                            GroupPosition.of(index, category.blocks.size),
                            block.slug == current.slug,
                            onOpen = { onOpen(block) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun DisclosureHeader(category: GalleryCategory, open: Boolean, onToggle: () -> Unit) {
    val palette = LocalGalleryPalette.current
    val turn by animateFloatAsState(if (open) 90f else 0f, tween(if (LocalReduceMotion.current) 0 else 200), label = "turn")
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button, onClick = onToggle)
            .semantics(mergeDescendants = true) {
                contentDescription = "${category.name}, ${plural(category.blocks.size, "block")}"
                stateDescription = if (open) "Expanded" else "Collapsed"
            }
            .heightIn(min = 44.dp)
            .padding(start = 16.dp, end = 8.dp),
    ) {
        Text(category.name, color = palette.ink, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.width(8.dp))
        Text("${category.blocks.size}", color = palette.secondary, fontSize = 14.sp, modifier = Modifier.weight(1f))
        Box(Modifier.rotate(turn)) { Chevron() }
    }
}

@Composable
private fun MenuRow(block: Block, position: GroupPosition, current: Boolean, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val palette = LocalGalleryPalette.current
    Box(
        modifier = modifier
            .fillMaxWidth()
            .groupedSurface(position, radius = 12.dp)
            .clickable(role = Role.Button, onClick = onOpen)
            .semantics(mergeDescendants = true) {
                contentDescription = block.name
                selected = current
                if (current) stateDescription = "Open now"
            }
            .padding(horizontal = 4.dp, vertical = 3.dp),
    ) {
        // The open block sits on a soft pill inside its row, marked by the gradient.
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 40.dp)
                .clip(RoundedCornerShape(9.dp))
                .background(if (current) palette.fill else Color.Transparent)
                .padding(end = 8.dp),
        ) {
            Box(modifier = Modifier.width(12.dp), contentAlignment = Alignment.Center) {
                if (current) GradientBar(Modifier.size(width = 3.dp, height = 18.dp), vertical = true)
            }
            Text(
                text = block.name,
                color = palette.ink,
                fontSize = 15.sp,
                fontWeight = if (current) FontWeight.SemiBold else FontWeight.Normal,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
        }
    }
}
