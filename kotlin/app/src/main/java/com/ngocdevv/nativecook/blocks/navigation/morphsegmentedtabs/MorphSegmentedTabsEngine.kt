package com.ngocdevv.nativecook.blocks.navigation.morphsegmentedtabs

import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/** Seconds for one autoPlay loop: Day rest, then Week, Month, Year and back to Day. */
const val LOOP = 8f

/** Everything the page shows for one range. */
internal class MorphSegmentedTabsRange(
    val label: String,
    val caption: String,
    val steps: String,
    val distance: String,
    val energy: String,
    val axisStart: String,
    val axisEnd: String,
    /** Bar heights as fractions of the chart, seven to twelve of them. */
    val bars: FloatArray,
)

internal val MorphSegmentedTabsRanges = listOf(
    MorphSegmentedTabsRange("Day", "Today", "8,412", "6.1", "412", "12 AM", "9 PM", floatArrayOf(0.08f, 0.05f, 0.24f, 0.62f, 0.46f, 0.88f, 0.7f, 0.3f)),
    MorphSegmentedTabsRange("Week", "This week", "54,930", "41.8", "2,940", "Mon", "Sun", floatArrayOf(0.62f, 0.8f, 0.45f, 0.9f, 0.7f, 0.96f, 0.55f)),
    MorphSegmentedTabsRange(
        "Month", "This month", "241,806", "184.2", "12,680", "1 Dec", "30 Dec",
        floatArrayOf(0.7f, 0.52f, 0.84f, 0.6f, 0.94f, 0.66f, 0.78f, 0.48f, 0.88f, 0.72f),
    ),
    MorphSegmentedTabsRange(
        "Year", "This year", "2,914,370", "2,216", "151,200", "Jan", "Dec",
        floatArrayOf(0.5f, 0.46f, 0.6f, 0.68f, 0.8f, 0.9f, 0.96f, 0.86f, 0.74f, 0.62f, 0.54f, 0.7f),
    ),
)

internal const val MORPH_TABS_MAX_BARS = 12
internal const val MORPH_TABS_SQUASH = 0.16f
internal const val MORPH_TABS_ROLL_FOR = 0.3f
internal const val MORPH_TABS_ROLL_STAGGER = 0.03f

private const val RESUME = 2f
private const val LEAD_FOR = 0.22f
private const val TRAIL_K = 200f
private const val TRAIL_C = 20f
private const val BAR_K = 210f
private const val BAR_C = 21f
private const val BAR_STAGGER = 0.025f
private const val STEP = 0.004f

/** The ghost finger's taps: loop time and the segment it picks. */
internal val MorphSegmentedTabsTapTimes = floatArrayOf(1.6f, 3.2f, 4.8f, 6.4f)
internal val MorphSegmentedTabsTapTargets = intArrayOf(1, 2, 3, 0)

internal fun morphTabsClamp01(t: Float) = t.coerceIn(0f, 1f)

internal fun morphTabsEaseOut(t: Float): Float {
    val u = 1f - morphTabsClamp01(t)
    return 1f - u * u * u
}

internal fun morphTabsEaseInOut(t: Float): Float {
    val u = morphTabsClamp01(t)
    return if (u < 0.5f) 4f * u * u * u else 1f - (-2f * u + 2f).pow(3) / 2f
}

private fun barHeight(range: Int, bar: Int): Float {
    val bars = MorphSegmentedTabsRanges[range].bars
    return if (bar < bars.size) bars[bar] else 0f
}

private fun barWidth(range: Int, bar: Int) = if (bar < MorphSegmentedTabsRanges[range].bars.size) 1f else 0f

/** The selection change the texts are showing. */
internal data class MorphSegmentedTabsShown(val id: Int, val from: Int, val to: Int)

/**
 * The simulation: the loop's taps or the finger go in; what the screen draws comes out as state
 * that is read in draw and layer lambdas only. Distances are in segment widths from the track's
 * inner left, so the engine needs no measurements: the resting thumb spans 0 to 1.
 */
internal class MorphSegmentedTabsEngine {
    // Set from the composition on every pass, read by the frame loop and the pointer handler.
    var autoPlay = false
    var reduced = false
    var onSelect: ((Int) -> Unit)? = null
    var onTick: (() -> Unit)? = null

    val shown = mutableStateOf(MorphSegmentedTabsShown(0, 0, 0))
    /** Seconds since the selection changed, held once the texts have settled. */
    val since = mutableFloatStateOf(9f)
    val edgeL = mutableFloatStateOf(0f)
    val edgeR = mutableFloatStateOf(1f)
    val clock = mutableFloatStateOf(0f)
    val auto = mutableStateOf(false)
    /** Changes whenever a bar has moved: a draw lambda reads it to be drawn again. */
    val chartFrame = mutableIntStateOf(0)
    val heights = FloatArray(MORPH_TABS_MAX_BARS) { barHeight(0, it) }
    val widths = FloatArray(MORPH_TABS_MAX_BARS) { barWidth(0, it) }

    private val heightV = FloatArray(MORPH_TABS_MAX_BARS)
    private val widthV = FloatArray(MORPH_TABS_MAX_BARS)
    private var started = false
    private var wasAutoPlay = false
    private var now = 0f
    private var lastTouch = -100f
    private var sel = 0
    private var prevSel = 0
    private var changeAt = -100f
    private var velL = 0f
    private var velR = 0f
    /** Which edge is on the ease-out: 1 the right one, -1 the left one, 0 neither. */
    private var lead = 0
    private var leadFrom = 0f
    private var leadAt = 0f
    private var touching = false
    private var dragging = false
    private var fingerX = 0f
    private var dragDir = 1
    private var downX = 0f

    private fun change(to: Int, byHand: Boolean) {
        if (to == sel) return
        val right = to > edgeL.floatValue
        lead = if (right) 1 else -1
        leadFrom = if (right) edgeR.floatValue else edgeL.floatValue
        leadAt = now
        prevSel = sel
        sel = to
        changeAt = now
        since.floatValue = if (reduced) 9f else 0f
        shown.value = MorphSegmentedTabsShown(shown.value.id + 1, prevSel, to)
        if (byHand) onTick?.invoke()
        onSelect?.invoke(to)
    }

    private fun segmentAt(x: Float) = floor(x).toInt().coerceIn(0, MorphSegmentedTabsRanges.size - 1)

    /** The finger came down at [x], in segment widths like every distance here. */
    fun down(x: Float) {
        touching = true
        auto.value = false
        lastTouch = now
        downX = x
        change(segmentAt(x), byHand = true)
    }

    /** The finger moved to [x]; past [slop] it drags the thumb. */
    fun move(x: Float, slop: Float) {
        lastTouch = now
        if (!dragging) {
            if (abs(x - downX) < slop) return
            dragging = true
            dragDir = if (x > downX) 1 else -1
        } else if (abs(x - fingerX) > 0.005f) {
            dragDir = if (x > fingerX) 1 else -1
        }
        fingerX = x
        val to = segmentAt(x)
        if (to != sel) {
            change(to, byHand = true)
            // The finger keeps the thumb: no ease-out towards the segment.
            lead = 0
        }
    }

    fun release() {
        lastTouch = now
        touching = false
        if (dragging) {
            dragging = false
            lead = 0
        }
    }

    /** Advances by [dt] seconds of wall time. */
    fun step(dt: Float) {
        val t0 = now
        now += dt
        if (!started || wasAutoPlay != autoPlay) {
            started = true
            wasAutoPlay = autoPlay
            auto.value = autoPlay
            clock.floatValue = 0f
        }

        if (!auto.value) {
            if (autoPlay && !touching && now - lastTouch > RESUME) {
                auto.value = true
                clock.floatValue = 0f
                change(0, byHand = false)
            }
        } else if (!reduced) {
            val c0 = clock.floatValue
            var c1 = c0 + dt
            for (k in MorphSegmentedTabsTapTimes.indices) {
                val at = MorphSegmentedTabsTapTimes[k]
                if (c0 < at && c1 >= at) change(MorphSegmentedTabsTapTargets[k], byHand = false)
            }
            if (c1 >= LOOP) c1 -= LOOP
            clock.floatValue = c1
        }

        val elapsed = now - changeAt
        if (reduced) {
            if (since.floatValue != 9f) since.floatValue = 9f
        } else if (since.floatValue < 2f) {
            since.floatValue = min(2f, elapsed)
        }

        var targetL = sel.toFloat()
        if (dragging) targetL = (fingerX - 0.5f).coerceIn(0f, MorphSegmentedTabsRanges.size - 1f)
        val targetR = targetL + 1f
        var l = edgeL.floatValue
        var r = edgeR.floatValue
        var moved = false

        if (reduced) {
            l = targetL
            r = targetR
            velL = 0f
            velR = 0f
            for (i in 0 until MORPH_TABS_MAX_BARS) {
                val th = barHeight(sel, i)
                val tw = barWidth(sel, i)
                if (heights[i] != th || widths[i] != tw) moved = true
                heights[i] = th
                widths[i] = tw
                heightV[i] = 0f
                widthV[i] = 0f
            }
        } else if (dt > 0f) {
            val n = max(1, ceil(dt / STEP).toInt())
            val h = dt / n
            val side = if (dragging) dragDir else lead
            val follow = 1f - exp(-h * 45f)
            for (j in 0 until n) {
                val e = if (dragging) 0f else morphTabsEaseOut((t0 + h * (j + 1) - leadAt) / LEAD_FOR)
                if (side > 0) {
                    r = if (dragging) r + (targetR - r) * follow else leadFrom + (targetR - leadFrom) * e
                    velR = 0f
                } else {
                    velR += (TRAIL_K * (targetR - r) - TRAIL_C * velR) * h
                    r += velR * h
                }
                if (side < 0) {
                    l = if (dragging) l + (targetL - l) * follow else leadFrom + (targetL - leadFrom) * e
                    velL = 0f
                } else {
                    velL += (TRAIL_K * (targetL - l) - TRAIL_C * velL) * h
                    l += velL * h
                }
                for (i in 0 until MORPH_TABS_MAX_BARS) {
                    val range = if (elapsed >= i * BAR_STAGGER) sel else prevSel
                    heightV[i] += (BAR_K * (barHeight(range, i) - heights[i]) - BAR_C * heightV[i]) * h
                    heights[i] += heightV[i] * h
                    widthV[i] += (BAR_K * (barWidth(range, i) - widths[i]) - BAR_C * widthV[i]) * h
                    widths[i] += widthV[i] * h
                    if (heights[i] < 0f) {
                        heights[i] = 0f
                        heightV[i] = 0f
                    }
                    if (widths[i] < 0f) {
                        widths[i] = 0f
                        widthV[i] = 0f
                    }
                }
            }
            for (i in 0 until MORPH_TABS_MAX_BARS) {
                if (abs(heightV[i]) > 0.002f || abs(widthV[i]) > 0.002f ||
                    abs(heights[i] - barHeight(sel, i)) > 0.0005f || abs(widths[i] - barWidth(sel, i)) > 0.0005f
                ) {
                    moved = true
                }
            }
        }
        // A settled edge stops writing, so a resting control is not drawn again.
        if (abs(l - targetL) < 0.0002f && abs(velL) < 0.0002f) l = targetL
        if (abs(r - targetR) < 0.0002f && abs(velR) < 0.0002f) r = targetR
        edgeL.floatValue = l
        edgeR.floatValue = r
        if (moved) chartFrame.intValue++
    }
}
