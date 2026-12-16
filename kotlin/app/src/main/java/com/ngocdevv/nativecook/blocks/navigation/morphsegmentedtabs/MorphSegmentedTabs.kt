package com.ngocdevv.nativecook.blocks.navigation.morphsegmentedtabs

import android.graphics.Paint
import android.view.HapticFeedbackConstants
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ngocdevv.nativecook.shared.BlockSystemBars
import com.ngocdevv.nativecook.shared.cssBoxShadow
import com.ngocdevv.nativecook.shared.rememberReducedMotion
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/*
 Morph Segmented Tabs — the activity page of "Stride", an invented fitness app. The segmented
 control's thumb stretches like rubber between ranges: the edge that faces the new segment gets
 there first on an ease-out, the other edge follows on a spring. The chart's bars and the figures
 follow the selection.
*/

private val Page = Color(0xFFF2F2F7)
private val Track = Color(0xFFE4E4EA)
private val Ink = Color(0xFF000000)
private val Note = Color(0x993C3C43)
private val SegmentInk = Color(0xCC3C3C43)
private val Hairline = Color(0x2E3C3C43)
private val Accent = Color(0xFFFF5A1F)

private const val MARGIN = 16f
private const val TRACK_H = 36f
private const val TRACK_PAD = 2f
private const val CARD_PAD = 20f
private const val CHART_H = 150f
private const val BAR_GAP = 6f
private const val GHOST = 44f
private const val DRAG_SLOP = 6f
/** Advance of a digit and of a comma or point, as fractions of the font size. */
private const val DIGIT = 0.58f
private const val MARK = 0.3f

private val Centered = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)

private fun morphTabsText(size: Float, line: Float, weight: FontWeight, color: Color, align: TextAlign = TextAlign.Start) = TextStyle(
    color = color,
    fontSize = size.sp,
    lineHeight = line.sp,
    fontWeight = weight,
    textAlign = align,
    fontFeatureSettings = "tnum",
    lineHeightStyle = Centered,
    platformStyle = PlatformTextStyle(includeFontPadding = false),
)

private val TitleStyle = morphTabsText(34f, 41f, FontWeight.Bold, Ink)
private val AvatarStyle = morphTabsText(13f, 18f, FontWeight.SemiBold, Accent)
private val SegmentStyle = morphTabsText(13f, 18f, FontWeight.Medium, SegmentInk)
private val SegmentStrongStyle = morphTabsText(13f, 18f, FontWeight.SemiBold, Ink)
private val CaptionStyle = morphTabsText(15f, 20f, FontWeight.Normal, Note)
private val AxisStyle = morphTabsText(12f, 16f, FontWeight.Normal, Note)
private val AxisEndStyle = morphTabsText(12f, 16f, FontWeight.Normal, Note, TextAlign.End)
private val TileLabelStyle = morphTabsText(13f, 18f, FontWeight.Normal, Note)
private val RowLabelStyle = morphTabsText(17f, 22f, FontWeight.Normal, Ink)
private val RowValueStyle = morphTabsText(17f, 22f, FontWeight.Normal, Note)

private fun Modifier.morphTabsCard(radius: Float) = this
    .cssBoxShadow(Color(0x0A000000), offsetY = 1.dp, blur = 2.dp, radius = radius.dp)
    .cssBoxShadow(Color(0x0F000000), offsetY = 8.dp, blur = 24.dp, radius = radius.dp)
    .background(Color.White, RoundedCornerShape(radius.dp))

/**
 * @param autoPlay Plays the [LOOP] with a ghost finger until a touch takes over.
 * @param onSelect Called with the range's index when the selection changes.
 */
@Composable
fun MorphSegmentedTabs(
    modifier: Modifier = Modifier,
    autoPlay: Boolean = false,
    onSelect: ((index: Int) -> Unit)? = null,
) {
    val reducedMotion = rememberReducedMotion()
    val view = LocalView.current
    val engine = remember { MorphSegmentedTabsEngine() }
    // The frame loop and the pointer handler outlive a recomposition: they read these from the engine.
    SideEffect {
        engine.autoPlay = autoPlay
        engine.reduced = reducedMotion
        engine.onSelect = onSelect
        engine.onTick = { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
    }

    BlockSystemBars(darkIcons = true)

    BoxWithConstraints(modifier.fillMaxSize().background(Page)) {
        val top = WindowInsets.safeDrawing.asPaddingValues().calculateTopPadding()
        val inner = maxWidth.value - MARGIN * 2f
        val segment = (inner - TRACK_PAD * 2f) / MorphSegmentedTabsRanges.size

        LaunchedEffect(engine) {
            var last = withFrameNanos { it }
            while (true) {
                val time = withFrameNanos { it }
                // The clock follows wall time; only the spring sub-steps are short.
                engine.step(((time - last) / 1e9f).coerceIn(0f, 1f))
                last = time
            }
        }

        val shown by engine.shown
        val from = MorphSegmentedTabsRanges[shown.from]
        val to = MorphSegmentedTabsRanges[shown.to]

        Column(Modifier.fillMaxSize().padding(start = MARGIN.dp, end = MARGIN.dp, top = top + 8.dp)) {
            Row(Modifier.fillMaxWidth().height(44.dp), verticalAlignment = Alignment.CenterVertically) {
                BasicText("Activity", Modifier.weight(1f), style = TitleStyle)
                Box(Modifier.size(36.dp).background(Accent.copy(alpha = 0.14f), CircleShape), contentAlignment = Alignment.Center) {
                    BasicText("MR", style = AvatarStyle)
                }
            }
            Spacer(Modifier.height(16.dp))

            MorphSegmentedTabsControl(engine, segment)

            Spacer(Modifier.height(16.dp))
            Column(Modifier.fillMaxWidth().morphTabsCard(20f).padding(CARD_PAD.dp)) {
                MorphSegmentedTabsSwap(from.caption, to.caption, engine, CaptionStyle, 20f)
                MorphSegmentedTabsRoll(from.steps, to.steps, engine, size = 34f, unit = "steps", unitSize = 17f)
                Spacer(Modifier.height(20.dp))
                MorphSegmentedTabsChart(engine)
                Spacer(Modifier.height(8.dp))
                Row(Modifier.fillMaxWidth()) {
                    MorphSegmentedTabsSwap(from.axisStart, to.axisStart, engine, AxisStyle, 16f, Modifier.weight(1f))
                    MorphSegmentedTabsSwap(from.axisEnd, to.axisEnd, engine, AxisEndStyle, 16f, Modifier.weight(1f))
                }
            }

            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                MorphSegmentedTabsTile("Distance", from.distance, to.distance, "km", engine)
                MorphSegmentedTabsTile("Energy", from.energy, to.energy, "kcal", engine)
            }

            Spacer(Modifier.height(12.dp))
            Column(Modifier.fillMaxWidth().morphTabsCard(16f)) {
                MorphSegmentedTabsRow("Daily goal", "10,000 steps")
                Box(Modifier.padding(start = 16.dp).fillMaxWidth().height(0.5.dp).background(Hairline))
                MorphSegmentedTabsRow("Current streak", "12 days")
            }
        }
    }
}

/** The grey track, the rubber thumb, the four labels and the ghost finger. [segment] is in dp. */
@Composable
private fun MorphSegmentedTabsControl(engine: MorphSegmentedTabsEngine, segment: Float) {
    val thumbPaint = remember { Paint(Paint.ANTI_ALIAS_FLAG) }
    Box(
        Modifier
            .fillMaxWidth()
            .height(TRACK_H.dp)
            .pointerInput(engine, segment) {
                val pad = TRACK_PAD.dp.toPx()
                val unit = max(1f, segment.dp.toPx())
                val slop = DRAG_SLOP.dp.toPx() / unit
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    engine.down((down.position.x - pad) / unit)
                    while (true) {
                        val event = awaitPointerEvent()
                        val change = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!change.pressed) break
                        engine.move((change.position.x - pad) / unit, slop)
                        change.consume()
                    }
                    engine.release()
                }
            }
            .drawBehind {
                drawRoundRect(Track, cornerRadius = CornerRadius(9.dp.toPx()))
                val pad = TRACK_PAD.dp.toPx()
                val segmentPx = segment.dp.toPx()
                val left = engine.edgeL.floatValue * segmentPx
                val width = max(segmentPx * 0.5f, engine.edgeR.floatValue * segmentPx - left)
                val squash = 1f - MORPH_TABS_SQUASH * morphTabsClamp01(width / max(1f, segmentPx) - 1f)
                val full = size.height - pad * 2f
                val height = full * squash
                val y = pad + (full - height) / 2f
                val radius = 7.dp.toPx()
                thumbPaint.color = Color.White.toArgb()
                thumbPaint.setShadowLayer(4.dp.toPx(), 0f, 2.dp.toPx(), Color(0x26000000).toArgb())
                drawIntoCanvas { it.nativeCanvas.drawRoundRect(pad + left, y, pad + left + width, y + height, radius, radius, thumbPaint) }
            }
            .padding(horizontal = TRACK_PAD.dp),
    ) {
        Row(Modifier.fillMaxSize()) {
            MorphSegmentedTabsRanges.forEachIndexed { index, range ->
                Box(
                    Modifier.weight(1f).height(TRACK_H.dp).clearAndSetSemantics { contentDescription = range.label },
                    contentAlignment = Alignment.Center,
                ) {
                    BasicText(range.label, Modifier.graphicsLayer { alpha = 1f - cover(engine, index) }, style = SegmentStyle)
                    BasicText(range.label, Modifier.graphicsLayer { alpha = cover(engine, index) }, style = SegmentStrongStyle)
                }
            }
        }
        // The ghost finger: its place and pressure come from the loop clock alone.
        Box(
            Modifier
                // Taller than the track: measured unbounded, placed from the track's top left.
                .wrapContentSize(Alignment.TopStart, unbounded = true)
                .size(GHOST.dp)
                .graphicsLayer {
                    val c = engine.clock.floatValue
                    var opacity = 0f
                    var scale = 1f
                    var x = 0f
                    var y = 0f
                    for (k in MorphSegmentedTabsTapTimes.indices) {
                        val a = c - MorphSegmentedTabsTapTimes[k]
                        if (a < -0.5f || a > 0.4f) continue
                        x = (MorphSegmentedTabsTapTargets[k] + 0.5f) * segment.dp.toPx()
                        if (a < 0f) {
                            opacity = morphTabsEaseOut((a + 0.5f) / 0.25f)
                            y = 14.dp.toPx() * (1f - morphTabsEaseOut((a + 0.5f) / 0.4f))
                        } else {
                            val lift = morphTabsClamp01((a - 0.1f) / 0.3f)
                            opacity = 1f - lift
                            scale = if (a < 0.1f) 1f - 0.2f * (a / 0.1f) else 0.8f + 0.2f * lift
                        }
                    }
                    alpha = if (engine.auto.value) opacity else 0f
                    scaleX = scale
                    scaleY = scale
                    translationX = x - GHOST.dp.toPx() / 2f
                    translationY = (TRACK_H - GHOST).dp.toPx() / 2f + y
                }
                .background(Color(0x383C3C43), CircleShape)
                .border(1.dp, Color(0xB3FFFFFF), CircleShape),
        )
    }
}

/** How much of segment [index] the thumb covers, 0 to 1. */
private fun cover(engine: MorphSegmentedTabsEngine, index: Int) =
    morphTabsClamp01(min(engine.edgeR.floatValue, index + 1f) - max(engine.edgeL.floatValue, index.toFloat()))

@Composable
private fun MorphSegmentedTabsChart(engine: MorphSegmentedTabsEngine) {
    Canvas(Modifier.fillMaxWidth().height((CHART_H + 1f).dp)) {
        // Read so that the chart is drawn again when a bar has moved.
        engine.chartFrame.intValue
        val height = CHART_H.dp.toPx()
        val gap = BAR_GAP.dp.toPx()
        val rule = 0.5.dp.toPx()
        for (y in floatArrayOf(0f, height / 2f, height)) drawRect(Hairline, Offset(0f, y), Size(size.width, rule))
        var total = 0f
        for (share in engine.widths) total += share
        if (total < 0.01f) return@Canvas
        val slot = (size.width + gap) / total
        var x = 0f
        for (i in 0 until MORPH_TABS_MAX_BARS) {
            val share = engine.widths[i]
            val bw = max(0f, slot - gap) * share
            if (bw > 0.5f) {
                val bh = max(4.dp.toPx() * min(1f, share), engine.heights[i] * height)
                val radius = min(5.dp.toPx(), min(bw / 2f, bh / 2f))
                drawRoundRect(Accent, Offset(x, height - bh), Size(bw, bh), CornerRadius(radius))
            }
            x += slot * share
        }
    }
}

private class MorphSegmentedTabsGlyph(val ch: String, val x: Float, val w: Float)

private fun setGlyphs(text: String, size: Float): List<MorphSegmentedTabsGlyph> {
    val glyphs = ArrayList<MorphSegmentedTabsGlyph>(text.length)
    var x = 0f
    for (ch in text) {
        val w = (if (ch.isDigit()) DIGIT else MARK) * size
        glyphs.add(MorphSegmentedTabsGlyph(ch.toString(), x, w))
        x += w
    }
    return glyphs
}

/** A figure whose digits roll one by one from [from] to [to], with its unit sliding along. */
@Composable
private fun MorphSegmentedTabsRoll(from: String, to: String, engine: MorphSegmentedTabsEngine, size: Float, unit: String, unitSize: Float) {
    val line = (size * 1.2f).roundToInt().toFloat()
    val unitLine = (unitSize * 1.3f).roundToInt().toFloat()
    val a = remember(from, size) { setGlyphs(from, size) }
    val b = remember(to, size) { setGlyphs(to, size) }
    val widthA = a.lastOrNull()?.let { it.x + it.w } ?: 0f
    val widthB = b.lastOrNull()?.let { it.x + it.w } ?: 0f
    val style = remember(size) { morphTabsText(size, line, FontWeight.Bold, Ink, TextAlign.Center) }
    val unitStyle = remember(unitSize) { morphTabsText(unitSize, unitLine, FontWeight.Medium, Note) }
    val unitTop = line / 2f + size * 0.35f - (unitLine / 2f + unitSize * 0.35f)
    fun kept(i: Int) = i < a.size && i < b.size && a[i].ch == b[i].ch && a[i].x == b[i].x

    Box(Modifier.fillMaxWidth().height(line.dp).clipToBounds().clearAndSetSemantics { contentDescription = "$to $unit" }) {
        a.forEachIndexed { i, glyph ->
            if (!kept(i)) {
                BasicText(
                    glyph.ch,
                    Modifier.offset(x = (glyph.x - 6f).dp).width((glyph.w + 12f).dp).height(line.dp).graphicsLayer {
                        val e = morphTabsEaseOut((engine.since.floatValue - i * MORPH_TABS_ROLL_STAGGER) / MORPH_TABS_ROLL_FOR)
                        alpha = 1f - e
                        translationY = -e * line.dp.toPx() * 0.5f
                    },
                    style = style,
                    maxLines = 1,
                    softWrap = false,
                )
            }
        }
        b.forEachIndexed { i, glyph ->
            val still = kept(i)
            BasicText(
                glyph.ch,
                Modifier.offset(x = (glyph.x - 6f).dp).width((glyph.w + 12f).dp).height(line.dp).graphicsLayer {
                    val e = if (still) 1f else morphTabsEaseOut((engine.since.floatValue - i * MORPH_TABS_ROLL_STAGGER) / MORPH_TABS_ROLL_FOR)
                    alpha = e
                    translationY = (1f - e) * line.dp.toPx() * 0.5f
                },
                style = style,
                maxLines = 1,
                softWrap = false,
            )
        }
        BasicText(
            unit,
            Modifier.offset(y = unitTop.dp).graphicsLayer {
                val slide = morphTabsEaseInOut(engine.since.floatValue / MORPH_TABS_ROLL_FOR)
                translationX = (widthA + (widthB - widthA) * slide + size * 0.2f).dp.toPx()
            },
            style = unitStyle,
            maxLines = 1,
            softWrap = false,
        )
    }
}

/** A short text that crossfades with a small slide when it changes. */
@Composable
private fun MorphSegmentedTabsSwap(
    from: String,
    to: String,
    engine: MorphSegmentedTabsEngine,
    style: TextStyle,
    line: Float,
    modifier: Modifier = Modifier.fillMaxWidth(),
) {
    val same = from == to
    Box(modifier.height(line.dp)) {
        if (!same) {
            BasicText(
                from,
                Modifier.fillMaxWidth().clearAndSetSemantics { }.graphicsLayer {
                    val e = morphTabsEaseOut(engine.since.floatValue / MORPH_TABS_ROLL_FOR)
                    alpha = 1f - e
                    translationY = -6.dp.toPx() * e
                },
                style = style,
                maxLines = 1,
            )
        }
        BasicText(
            to,
            Modifier.fillMaxWidth().graphicsLayer {
                val e = if (same) 1f else morphTabsEaseOut(engine.since.floatValue / MORPH_TABS_ROLL_FOR)
                alpha = e
                translationY = 6.dp.toPx() * (1f - e)
            },
            style = style,
            maxLines = 1,
        )
    }
}

@Composable
private fun RowScope.MorphSegmentedTabsTile(label: String, from: String, to: String, unit: String, engine: MorphSegmentedTabsEngine) {
    Column(Modifier.weight(1f).morphTabsCard(16f).padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        BasicText(label, style = TileLabelStyle)
        MorphSegmentedTabsRoll(from, to, engine, size = 22f, unit = unit, unitSize = 15f)
    }
}

@Composable
private fun MorphSegmentedTabsRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth().height(48.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        BasicText(label, Modifier.weight(1f), style = RowLabelStyle)
        BasicText(value, style = RowValueStyle)
    }
}
