package com.ngocdevv.nativecook.gallery

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

val GroupRadius = 14.dp

/** Where a row sits in an inset grouped list, which decides its corners and its separator. */
enum class GroupPosition(val top: Boolean, val bottom: Boolean) {
    Single(true, true), First(true, false), Middle(false, false), Last(false, true);

    companion object {
        fun of(index: Int, count: Int) = when {
            count == 1 -> Single
            index == 0 -> First
            index == count - 1 -> Last
            else -> Middle
        }
    }
}

/**
 * One row's slice of an inset grouped surface: the surface colour, the rounded corners and the
 * hairline outline of its part of the group, and an inset separator above every row but the first.
 */
@Composable
fun Modifier.groupedSurface(position: GroupPosition, radius: Dp = GroupRadius, separatorInset: Dp = 16.dp): Modifier {
    val palette = LocalGalleryPalette.current
    val shape = RoundedCornerShape(
        topStart = if (position.top) radius else 0.dp,
        topEnd = if (position.top) radius else 0.dp,
        bottomStart = if (position.bottom) radius else 0.dp,
        bottomEnd = if (position.bottom) radius else 0.dp,
    )
    return this
        .drawWithContent {
            drawContent()
            val stroke = 1.dp.toPx()
            val r = radius.toPx()
            // A rounded rectangle taller than the row, cut to it, leaves exactly this row's part of the
            // group's outline: the top corners on the first row, the sides alone in the middle.
            val top = if (position.top) stroke / 2 else -r * 2
            val bottom = if (position.bottom) size.height - stroke / 2 else size.height + r * 2
            clipRect {
                drawRoundRect(
                    color = palette.hairline,
                    topLeft = Offset(stroke / 2, top),
                    size = Size(size.width - stroke, bottom - top),
                    cornerRadius = CornerRadius(r),
                    style = Stroke(stroke),
                )
            }
        }
        .clip(shape)
        .background(palette.surface)
        .drawBehind {
            if (!position.top) {
                val inset = separatorInset.toPx()
                drawRect(palette.hairline, topLeft = Offset(inset, 0f), size = Size(size.width - inset, 1.dp.toPx()))
            }
        }
}

/** A block in a list: its name, its spec on one line, and a chevron. */
@Composable
fun BlockRow(block: Block, position: GroupPosition, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val palette = LocalGalleryPalette.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier
            .fillMaxWidth()
            .groupedSurface(position)
            .clickable(role = Role.Button, onClickLabel = "Open", onClick = onOpen)
            .semantics(mergeDescendants = true) { contentDescription = "${block.name}. ${block.spec}" }
            .heightIn(min = 60.dp)
            .padding(start = 16.dp, end = 12.dp, top = 11.dp, bottom = 11.dp),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp), modifier = Modifier.weight(1f)) {
            Text(
                text = block.name,
                color = palette.ink,
                fontSize = 16.sp,
                lineHeight = 21.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = (-0.2).sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (block.spec.isNotEmpty()) {
                Text(
                    text = block.spec,
                    color = palette.secondary,
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Chevron()
    }
}

/** The last row of a section on Home when it holds more than it shows. */
@Composable
fun SeeAllRow(count: Int, onOpen: () -> Unit, label: String) {
    val palette = LocalGalleryPalette.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .groupedSurface(GroupPosition.Last)
            .clickable(role = Role.Button, onClick = onOpen)
            .semantics(mergeDescendants = true) { contentDescription = "See all $count $label" }
            .heightIn(min = 48.dp)
            .padding(start = 16.dp, end = 12.dp),
    ) {
        Text(
            text = "See all $count",
            color = palette.ink,
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.weight(1f),
        )
        Chevron()
    }
}

@Composable
fun Chevron(color: Color = LocalGalleryPalette.current.secondary.copy(alpha = 0.7f), size: Dp = 20.dp) {
    Icon(
        imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
        contentDescription = null,
        tint = color,
        modifier = Modifier.size(size),
    )
}

/** Small capitals above a group of sections, or above a large title. */
@Composable
fun Overline(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text.uppercase(),
        color = LocalGalleryPalette.current.secondary,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = 0.8.sp,
        modifier = modifier,
    )
}

/** The search field: a filled capsule with a magnifier, and a clear button once it holds text. */
@Composable
fun SearchField(query: String, onQuery: (String) -> Unit, modifier: Modifier = Modifier, placeholder: String = "Search blocks") {
    val palette = LocalGalleryPalette.current
    val focus = LocalFocusManager.current
    BasicTextField(
        value = query,
        onValueChange = onQuery,
        singleLine = true,
        textStyle = TextStyle(color = palette.ink, fontSize = 16.sp),
        cursorBrush = SolidColor(palette.ink),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
        modifier = modifier.fillMaxWidth().semantics { contentDescription = placeholder },
        decorationBox = { field ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .height(44.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(palette.fill)
                    .padding(start = 12.dp, end = 4.dp),
            ) {
                Icon(Icons.Rounded.Search, contentDescription = null, tint = palette.secondary, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(8.dp))
                Box(contentAlignment = Alignment.CenterStart, modifier = Modifier.weight(1f)) {
                    if (query.isEmpty()) {
                        Text(placeholder, color = palette.secondary, fontSize = 16.sp, maxLines = 1)
                    }
                    field()
                }
                if (query.isNotEmpty()) {
                    IconButton(onClick = { onQuery("") }, modifier = Modifier.size(36.dp)) {
                        Icon(Icons.Rounded.Close, contentDescription = "Clear search", tint = palette.secondary, modifier = Modifier.size(18.dp))
                    }
                }
            }
        },
    )
}

/** The gradient's faint glow behind a large title: four soft blobs, sunset to cyan. */
@Composable
fun TitleGlow(modifier: Modifier = Modifier) {
    val palette = LocalGalleryPalette.current
    val alpha = if (palette.dark) 0.20f else 0.14f
    Canvas(modifier = modifier) {
        val colors = GalleryGradient.colors
        // Spread along the title from left to right, a little above and below its baseline.
        val spots = listOf(Offset(0.10f, 0.62f), Offset(0.34f, 0.40f), Offset(0.58f, 0.66f), Offset(0.80f, 0.42f))
        spots.forEachIndexed { i, spot ->
            val center = Offset(size.width * spot.x, size.height * spot.y)
            val radius = size.height * 0.75f
            drawCircle(
                brush = Brush.radialGradient(
                    listOf(colors[i].copy(alpha = alpha), colors[i].copy(alpha = 0f)),
                    center = center,
                    radius = radius,
                ),
                radius = radius,
                center = center,
            )
        }
    }
}

/** A short bar of the gradient: under the selected chip, and beside the open block in the menu. */
@Composable
fun GradientBar(modifier: Modifier, vertical: Boolean = false) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(50))
            .background(if (vertical) GalleryGradient.vertical else GalleryGradient.horizontal),
    )
}
