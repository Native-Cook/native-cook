package com.ngocdevv.nativecook.blocks.progress.islanddownloadpill

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.ngocdevv.nativecook.shared.rememberReducedMotion
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * A file of the list. [mb] is its size in megabytes, which the island counts up to, and [size] the
 * same as the list writes it; [tag] is written on the type tile, which is filled with [tint].
 */
class IslandDownloadPillFile(
    val name: String,
    val mb: Float,
    val size: String,
    val kind: String,
    val tag: String,
    val tint: Color,
)

val IslandDownloadPillFiles = listOf(
    IslandDownloadPillFile("Brand Guidelines.pdf", 12.8f, "12.8 MB", "Document", "PDF", Color(0xFFFF453A)),
    IslandDownloadPillFile("Harbour Walk.mov", 48f, "48 MB", "Video", "MOV", Color(0xFF8E5CF6)),
    IslandDownloadPillFile("Q3 Forecast.csv", 2.1f, "2.1 MB", "Spreadsheet", "CSV", Color(0xFF30B65A)),
    IslandDownloadPillFile("Studio Session.wav", 86.5f, "86.5 MB", "Audio", "WAV", Color(0xFFFF9F0A)),
    IslandDownloadPillFile("Site Photos.zip", 31f, "31 MB", "Archive", "ZIP", Color(0xFF5E7A96)),
)

// One loop, in seconds: rest, a ghost tap on the second file, the dot flies into the island, the
// compact ring fills, a ghost tap expands the island for a moment, the ring becomes a tick, the
// island shrinks, and the row's tick fades back to the download arrow.
private const val LOOP = 9f
private const val TAP_AT = 1.4f
private const val FLIGHT = 0.55f
private const val FILL = 3.2f
private const val EXPAND_AT = 3.15f
private const val HOLD = 1.25f
private const val COLLAPSE_FOR = 0.45f

// Seconds after 100 %.
private const val MORPH_FOR = 0.3f
private const val TICK_AT = 0.2f
private const val PULSE_AT = 0.45f
private const val PULSE_FOR = 0.4f
private const val SHRINK_AT = 1.15f
private const val SHRINK_FOR = 0.45f
private const val RESET_AT = 7.6f
private const val RESET_FOR = 0.5f
private const val CANCEL_FOR = 0.35f

// After a touch the loop waits this long (and for a running download), then starts from rest.
private const val IDLE = 2f
private const val RETURN_FOR = 0.7f
private const val AUTO_ROW = 1

// The readouts step this many times a second and roll for part of each step.
private const val RATE = 10f
private const val ROLL = 0.6f
private const val NEVER = 1e9f

private const val AUTO = 0
private const val USER = 1
private const val RETURN = 2

// Sizes in dp.
private const val REST_WIDTH = 126f
private const val REST_HEIGHT = 37f
private const val COMPACT_WIDTH = 216f
private const val EXPANDED_HEIGHT = 110f
private const val EXPANDED_RADIUS = 36f
private const val EXPANDED_MARGIN = 20f
private const val ISLAND_TOP = 11f
private const val SIDE = 16f
private const val ROW = 64f
private const val BUTTON = 30f

/** From the island's top edge to the top of the list. */
private const val LIST_OFFSET = 164f
private const val GHOST = 44f
private const val DOT = 10f

private val PageFill = Color(0xFFF2F2F7)
private val Ink = Color.Black
private val Mute = Color(60, 60, 67, 153)
private val Rule = Color(60, 60, 67, 74)
private val Accent = Color(0xFF007AFF)
private val AccentDark = Color(0xFF0A84FF)
private val Green = Color(0xFF34C759)
private val GreenDark = Color(0xFF30D158)
private val GreenInk = Color(0xFF248A3D)
private val IslandMute = Color(235, 235, 245, 153)

private val Centered = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)

private fun islandText(
    size: Float,
    lineHeight: Float,
    weight: FontWeight,
    color: Color,
    tabular: Boolean = false,
    tracking: Float = 0f,
) = TextStyle(
    color = color,
    fontSize = size.sp,
    lineHeight = lineHeight.sp,
    fontWeight = weight,
    letterSpacing = tracking.sp,
    fontFeatureSettings = if (tabular) "tnum" else null,
    lineHeightStyle = Centered,
    platformStyle = PlatformTextStyle(includeFontPadding = false),
)

private fun clamp01(value: Float) = min(1f, max(0f, value))

private fun easeOut(value: Float): Float {
    val x = clamp01(value)
    return 1f - (1f - x) * (1f - x) * (1f - x)
}

private fun easeInOut(value: Float): Float {
    val x = clamp01(value)
    val y = 2f - 2f * x
    return if (x < 0.5f) 4f * x * x * x else 1f - y * y * y / 2f
}

/** A spring from 0 to 1 as a function of the seconds since it was released (4 % overshoot). */
private fun springTo(seconds: Float): Float {
    if (seconds <= 0f) return 0f
    if (seconds >= 1.2f) return 1f
    val zeta = 0.72f
    val omega = 16f
    val damped = omega * sqrt(1f - zeta * zeta)
    return 1f - exp(-zeta * omega * seconds) * (cos(damped * seconds) + (zeta * omega / damped) * sin(damped * seconds))
}

/** The download's progress, 0…1, a little uneven like a real transfer. */
private fun progressOf(seconds: Float): Float {
    val x = clamp01(seconds / FILL)
    return x - 0.035f * sin(4f * PI.toFloat() * x)
}

/** A readout's value one step ago and now, and how far the roll between them has come. */
private class Sample(dl: Float, total: Int) {
    private val n = floor(dl * RATE)
    val prev = (progressOf((n - 1f) / RATE) * total).roundToInt()
    val cur = (progressOf(n / RATE) * total).roundToInt()
    val k = easeOut((dl * RATE - n) / ROLL)

    /** Where a digit's strip stands, in digits; it always rolls forwards. */
    fun rolled(place: Int): Float {
        val from = (prev / place) % 10
        val to = (cur / place) % 10
        return from + ((to - from + 10) % 10) * k
    }

    /** 0…1: whether a leading digit is shown yet. */
    fun shown(place: Int): Float = if (prev >= place) 1f else if (cur >= place) k else 0f
}

/** Everything one frame draws. */
private class Scene(
    val now: Float,
    /** Seconds since the download's tap, since the cancel, of downloading, and since 100 %. */
    val sd: Float,
    val sc: Float,
    val dl: Float,
    val dd: Float,
    val p: Float,
    /** 0 the resting pill, 1 the compact island; and 0…1 the expanded one. Springs may pass 1. */
    val compact: Float,
    val expanded: Float,
)

/** One row's button: how far it is downloading, downloaded, and the progress. */
private class ButtonState(val active: Float, val done: Float, val p: Float)

/**
 * The clock and the times of the taps; every frame is drawn from them. Its fields are state, so
 * the draw lambdas that read them run again when a tap changes one.
 */
private class Timeline(val reduced: Boolean, looping: Boolean) {
    // Under reduced motion the clock stands still, part of the way through a download.
    val clock = mutableFloatStateOf(if (reduced) 100f else 0f)
    var mode by mutableIntStateOf(if (looping) AUTO else USER)
    var startAt by mutableFloatStateOf(if (reduced) 100f - FLIGHT - FILL * 0.62f else if (looping) TAP_AT else NEVER)
    var expandAt by mutableFloatStateOf(if (looping) EXPAND_AT else NEVER)
    var cancelAt by mutableFloatStateOf(NEVER)
    var resetAt by mutableFloatStateOf(if (looping) RESET_AT else NEVER)
    var row by mutableIntStateOf(AUTO_ROW)
    var prevRow by mutableIntStateOf(-1)
    var prevAt by mutableFloatStateOf(0f)
    private var modeAt = 0f
    private var lastTouch = 0f
    private var buzzed = true

    fun scene(): Scene {
        val now = clock.floatValue
        val sd = now - startAt
        val sc = now - cancelAt
        // Seconds of downloading; a cancel freezes it.
        val dl = sd - FLIGHT - max(sc, 0f)
        val dd = dl - FILL
        val se = now - expandAt
        val kept = 1f - easeInOut(sc / CANCEL_FOR)
        val compact = springTo(sd - FLIGHT) * (1f - easeInOut((dd - SHRINK_AT) / SHRINK_FOR)) * kept
        val expanded = springTo(se) * (1f - easeInOut((se - HOLD) / COLLAPSE_FOR)) * (1f - easeInOut(dd / 0.3f)) * kept
        return Scene(now, sd, sc, dl, dd, progressOf(dl), compact, expanded)
    }

    fun button(index: Int): ButtonState {
        val now = clock.floatValue
        val fading = if (prevRow == index) 1f - easeInOut((now - prevAt) / 0.3f) else 0f
        if (row != index) return ButtonState(0f, fading, 0f)
        val s = scene()
        val active = easeOut(s.sd / 0.2f) * (1f - easeOut(s.dd / 0.25f)) * (1f - easeOut(s.sc / CANCEL_FOR))
        val done = springTo(s.dd) * (1f - easeInOut((now - resetAt) / RESET_FOR))
        return ButtonState(active, max(done, fading), s.p)
    }

    /** Seconds into the loop while it plays by itself, otherwise -1. */
    fun ghost(): Float = if (mode == AUTO) clock.floatValue else -1f

    /** Writes the loop that begins now: in `AUTO` the clock is the time into the loop. */
    private fun script() {
        startAt = TAP_AT
        expandAt = EXPAND_AT
        resetAt = RESET_AT
        cancelAt = NEVER
        row = AUTO_ROW
        prevRow = -1
        buzzed = true
    }

    /** Moves the clock on by a frame. True when a download the user started has just finished. */
    fun advance(dt: Float, autoPlay: Boolean): Boolean {
        var now = clock.floatValue + dt
        var finished = false
        when (mode) {
            AUTO -> if (now >= LOOP) {
                now -= LOOP * floor(now / LOOP)
                script()
            }
            USER -> {
                val sd = now - startAt
                val sc = now - cancelAt
                if (!buzzed && sc < 0f && sd >= FLIGHT + FILL) {
                    buzzed = true
                    finished = true
                }
                if (autoPlay && now - lastTouch > IDLE) {
                    val busy = sd >= 0f && sc < 0f && sd < FLIGHT + FILL + SHRINK_AT + SHRINK_FOR + 0.3f
                    val cancelling = sc >= 0f && sc < CANCEL_FOR + 0.2f
                    if (!busy && !cancelling) {
                        // A downloaded row fades back to its arrow before the loop starts again.
                        if (sd >= 0f && sc < 0f && now < resetAt) resetAt = now
                        mode = RETURN
                        modeAt = now
                    }
                }
            }
            else -> if (now - modeAt >= RETURN_FOR) {
                now = 0f
                mode = AUTO
                script()
            }
        }
        clock.floatValue = now
        return finished
    }

    /** Any touch stops the loop where it is: what has happened stays, what was scripted is dropped. */
    fun touched() {
        if (reduced) return
        val now = clock.floatValue
        lastTouch = now
        if (mode == USER) return
        if (mode == AUTO) {
            if (startAt > now) startAt = NEVER
            if (expandAt > now) expandAt = NEVER
            if (resetAt > now) resetAt = NEVER
        }
        buzzed = now - startAt >= FLIGHT + FILL
        mode = USER
    }

    fun download(index: Int): Boolean {
        if (reduced) return false
        touched()
        val now = clock.floatValue
        val sd = now - startAt
        val sc = now - cancelAt
        // One download at a time, and the island has to be back at rest.
        if (sd >= 0f && sc < 0f && sd < FLIGHT + FILL + SHRINK_AT + SHRINK_FOR) return false
        if (sc >= 0f && sc < CANCEL_FOR) return false
        if (sd >= 0f && sc < 0f && now < resetAt) {
            prevRow = row
            prevAt = now
        }
        row = index
        startAt = now
        expandAt = NEVER
        cancelAt = NEVER
        resetAt = NEVER
        buzzed = false
        return true
    }

    /** While a download runs, a tap on the island expands it, and a tap on the open island closes it. */
    fun toggleIsland(): Boolean {
        if (reduced) return false
        val now = clock.floatValue
        val dl = now - startAt - FLIGHT
        if (dl < 0f || dl >= FILL || now >= cancelAt) return false
        val se = now - expandAt
        if (se >= 0f && se < HOLD) {
            expandAt = now - HOLD
        } else if (se < 0f || se > HOLD + COLLAPSE_FOR) {
            expandAt = now
        } else {
            return false
        }
        return true
    }

    fun cancel(): Boolean {
        if (reduced) return false
        val now = clock.floatValue
        val dl = now - startAt - FLIGHT
        val se = now - expandAt
        if (dl < 0f || dl >= FILL || now >= cancelAt) return false
        if (se < 0.15f || se > HOLD) return toggleIsland()
        cancelAt = now
        return true
    }
}

/** The texts the island draws, measured once. */
private class IslandTexts(
    val large: List<TextLayoutResult>,
    val percent: TextLayoutResult,
    val small: List<TextLayoutResult>,
    val point: TextLayoutResult,
    val names: List<TextLayoutResult>,
    val totals: List<TextLayoutResult>,
    /** Each file's size in tenths of a megabyte. */
    val tenths: List<Int>,
)

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}

/**
 * A downloads list under a drawn Dynamic Island. A file's download button sends a dot up into the
 * island, which widens to a ring and a rolling percent; a tap on the island expands it to the file,
 * the megabytes, a bar and a cancel button. At 100 % the ring becomes a tick and the row's button
 * turns green.
 *
 * @param autoPlay Plays one download by itself, in a loop, with a ghost finger.
 * @param onDownloaded Called when a download reaches 100 %.
 */
@Composable
fun IslandDownloadPill(
    modifier: Modifier = Modifier,
    autoPlay: Boolean = false,
    files: List<IslandDownloadPillFile> = IslandDownloadPillFiles,
    onDownloaded: ((IslandDownloadPillFile) -> Unit)? = null,
) {
    val reduced = rememberReducedMotion()
    val view = LocalView.current
    val density = LocalDensity.current.density
    val timeline = remember(reduced, autoPlay) { Timeline(reduced, looping = autoPlay && !reduced) }
    val playing by rememberUpdatedState(autoPlay)
    val report by rememberUpdatedState(onDownloaded)
    val listed by rememberUpdatedState(files)

    // Reduced motion's one movement: the island's contents fade in.
    val intro = remember(reduced) { Animatable(if (reduced) 0f else 1f) }
    LaunchedEffect(reduced) {
        if (reduced) intro.animateTo(1f, tween(400))
    }

    LaunchedEffect(timeline) {
        if (timeline.reduced) return@LaunchedEffect
        var last = withFrameNanos { it }
        while (true) {
            val now = withFrameNanos { it }
            // The clock follows wall time, so a stalled frame does not slow the loop.
            val dt = min((now - last) / 1e9f, 1f)
            last = now
            if (timeline.advance(dt, playing)) {
                view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                listed.getOrNull(timeline.row)?.let { report?.invoke(it) }
            }
        }
    }

    // The island takes the place of the status bar, which is hidden while the block is on screen.
    val window = view.context.activity()?.window
    DisposableEffect(window) {
        val controller = window?.let { WindowCompat.getInsetsController(it, view) }
        controller?.hide(WindowInsetsCompat.Type.statusBars())
        onDispose { controller?.show(WindowInsetsCompat.Type.statusBars()) }
    }

    val inset = WindowInsets.systemBars.asPaddingValues().calculateTopPadding().value
    val top = if (inset >= 54f) ISLAND_TOP else inset + 6f
    val topNow by rememberUpdatedState(top)

    BoxWithConstraints(
        modifier
            .fillMaxSize()
            .background(PageFill)
            .pointerInput(timeline) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    timeline.touched()
                    do {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                    } while (event.changes.any { it.pressed })
                }
            }
            // The island is drawn, so its taps are found by where they land.
            .pointerInput(timeline) {
                detectTapGestures { at ->
                    val d = this.density
                    val s = timeline.scene()
                    val expandedWidth = size.width - EXPANDED_MARGIN * 2f * d
                    val w = islandWidth(s, expandedWidth, d)
                    val h = (REST_HEIGHT + (EXPANDED_HEIGHT - REST_HEIGHT) * max(s.expanded, 0f)) * d
                    val left = (size.width - w) / 2f
                    val topPx = topNow * d
                    val slop = 8f * d
                    val cancelX = (size.width + expandedWidth) / 2f - 38f * d
                    val cancelY = topPx + EXPANDED_HEIGHT / 2f * d
                    val onCancel = s.expanded > 0.5f &&
                        (at.x - cancelX) * (at.x - cancelX) + (at.y - cancelY) * (at.y - cancelY) <= 26f * d * 26f * d
                    val onIsland = at.x >= left - slop && at.x <= left + w + slop && at.y >= topPx - slop && at.y <= topPx + h + slop
                    val changed = if (onCancel) timeline.cancel() else if (onIsland) timeline.toggleIsland() else false
                    if (changed) view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                }
            },
    ) {
        val measurer = rememberTextMeasurer()
        val nameWidth = ((maxWidth.value - EXPANDED_MARGIN * 2f - 40f - 36f - 16f) * density).roundToInt().coerceAtLeast(1)
        val texts = remember(measurer, files, nameWidth) {
            val large = islandText(15f, 20f, FontWeight.SemiBold, Color.White, tabular = true)
            val small = islandText(13f, 18f, FontWeight.Normal, IslandMute, tabular = true)
            val name = islandText(17f, 22f, FontWeight.SemiBold, Color.White, tracking = -0.4f)
            IslandTexts(
                large = List(10) { measurer.measure("$it", large) },
                percent = measurer.measure("%", large),
                small = List(10) { measurer.measure("$it", small) },
                point = measurer.measure(".", small),
                names = files.map {
                    measurer.measure(it.name, name, overflow = TextOverflow.Ellipsis, maxLines = 1, constraints = Constraints(maxWidth = nameWidth))
                },
                totals = files.map { measurer.measure(" MB of ${it.size}", small) },
                tenths = files.map { (it.mb * 10f).roundToInt() },
            )
        }
        val path = remember { Path() }
        val shadow = remember {
            android.graphics.Paint().apply {
                isAntiAlias = true
                color = android.graphics.Color.BLACK
            }
        }

        Page(files, timeline, top) { index ->
            if (timeline.download(index)) view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        }

        Canvas(Modifier.fillMaxSize()) {
            val d = this.density
            val s = timeline.scene()
            val topPx = top * d
            val centre = Offset(size.width / 2f, topPx + REST_HEIGHT / 2f * d)
            val buttonX = size.width - (SIDE + 16f + BUTTON / 2f) * d

            // The dot leaves the row's button and bends in to the island along a quadratic curve.
            if (s.sd > 0f && s.sd < FLIGHT) {
                val f = easeInOut(s.sd / FLIGHT)
                val u = 1f - f
                val fromY = (top + LIST_OFFSET + ROW * (timeline.row + 0.5f)) * d
                val x = u * u * buttonX + 2f * u * f * buttonX + f * f * centre.x
                val y = u * u * fromY + 2f * u * f * (centre.y + 36f * d) + f * f * centre.y
                val alpha = clamp01(s.sd / 0.06f) * (1f - clamp01((f - 0.94f) / 0.06f))
                drawCircle(Accent, DOT / 2f * d * (1f - 0.4f * f), Offset(x, y), alpha)
            }

            drawIsland(s, timeline.row, texts, topPx, intro.value, path, shadow)

            // The ghost finger fades in, glides to its target, presses and fades out.
            val t = timeline.ghost()
            if (t >= 0f) {
                val first = t < (TAP_AT + EXPAND_AT) / 2f
                val tap = if (first) TAP_AT else EXPAND_AT
                val alpha = easeOut((t - (tap - 0.55f)) / 0.2f) * (1f - easeOut((t - (tap + 0.15f)) / 0.25f))
                if (alpha > 0f) {
                    val k = easeInOut((t - (tap - 0.55f)) / 0.45f)
                    val press = sin(PI.toFloat() * clamp01((t - (tap - 0.1f)) / 0.28f))
                    val toX = if (first) buttonX else centre.x
                    val toY = if (first) (top + LIST_OFFSET + ROW * (AUTO_ROW + 0.5f)) * d else centre.y
                    val fromX = toX + (if (first) 28f else 52f) * d
                    val fromY = toY + (if (first) 72f else 104f) * d
                    val at = Offset(fromX + (toX - fromX) * k, fromY + (toY - fromY) * k)
                    val radius = GHOST / 2f * d * (1f - 0.16f * press)
                    drawCircle(Color(120, 120, 128), radius, at, 0.32f * alpha)
                    drawCircle(Color.White, radius - 0.75f * d, at, 0.85f * alpha, Stroke(1.5f * d))
                }
            }
        }
    }
}

private fun islandWidth(s: Scene, expandedWidth: Float, d: Float): Float {
    val narrow = (REST_WIDTH + (COMPACT_WIDTH - REST_WIDTH) * s.compact) * d
    return narrow + (expandedWidth - narrow) * s.expanded
}

/** The island: the black shape, and inside it the compact and the expanded contents. */
private fun DrawScope.drawIsland(
    s: Scene,
    row: Int,
    texts: IslandTexts,
    topPx: Float,
    intro: Float,
    path: Path,
    shadow: android.graphics.Paint,
) {
    val d = density
    val expandedWidth = size.width - EXPANDED_MARGIN * 2f * d
    val w = islandWidth(s, expandedWidth, d)
    val h = (REST_HEIGHT + (EXPANDED_HEIGHT - REST_HEIGHT) * max(s.expanded, 0f)) * d
    val open = clamp01(s.expanded)
    val radius = (REST_HEIGHT / 2f + (EXPANDED_RADIUS - REST_HEIGHT / 2f) * open) * d
    val left = (size.width - w) / 2f
    val pulse = 1f + 0.07f * sin(PI.toFloat() * clamp01((s.dd - PULSE_AT) / PULSE_FOR))

    scale(pulse, Offset(size.width / 2f, topPx + h / 2f)) {
        if (open > 0f) {
            shadow.setShadowLayer(20f * d, 0f, 14f * d, android.graphics.Color.argb((0.3f * open * 255f).roundToInt(), 0, 0, 0))
        } else {
            shadow.clearShadowLayer()
        }
        drawIntoCanvas { it.nativeCanvas.drawRoundRect(left, topPx, left + w, topPx + h, radius, radius, shadow) }

        path.reset()
        path.addRoundRect(RoundRect(left, topPx, left + w, topPx + h, CornerRadius(radius)))
        clipPath(path) {
            val compact = clamp01(s.compact * 2f - 1f) * clamp01(1f - s.expanded * 3f) * intro
            if (compact > 0.01f) drawCompact(s, texts, left, topPx, w, compact)
            val expanded = clamp01(s.expanded * 2f - 1f)
            if (expanded > 0.01f) drawExpanded(s, row, texts, (size.width - expandedWidth) / 2f, topPx, expandedWidth, expanded)
        }
    }
}

/** The compact island: the ring at the left of the camera, the percent at its right. */
private fun DrawScope.drawCompact(s: Scene, texts: IslandTexts, left: Float, topPx: Float, w: Float, alpha: Float) {
    val d = density
    val centreY = topPx + REST_HEIGHT / 2f * d
    val ring = Offset(left + 20f * d, centreY)
    // At 100 % the ring's tail chases its head round until the stroke is gone, while the same
    // stroke is drawn again as a tick.
    val morph = easeInOut(s.dd / MORPH_FOR)
    val drawn = easeOut((s.dd - TICK_AT) / MORPH_FOR)
    val line = Stroke(3f * d, cap = StrokeCap.Round, join = StrokeJoin.Round)
    drawCircle(Color.White, 8.5f * d, ring, 0.24f * (1f - morph) * alpha, Stroke(3f * d))
    val sweep = 360f * s.p * (1f - morph)
    if (sweep > 0.5f) {
        drawArc(
            AccentDark, -90f + 360f * morph, sweep, false,
            Offset(ring.x - 8.5f * d, ring.y - 8.5f * d), Size(17f * d, 17f * d), alpha, line,
        )
    }
    if (drawn > 0f) drawTick(Offset(ring.x - 11f * d, ring.y - 11f * d), d, drawn, GreenDark, alpha, line)

    val column = texts.large[0].size.width.toFloat()
    val value = Sample(s.dl, 100)
    var x = left + w - 11f * d - texts.percent.size.width
    drawText(texts.percent, topLeft = Offset(x + d, centreY - texts.percent.size.height / 2f), alpha = alpha)
    x -= column
    drawDigit(texts.large, value.rolled(1), x, centreY, alpha)
    x -= column
    drawDigit(texts.large, value.rolled(10), x, centreY, alpha * value.shown(10))
    x -= column
    drawDigit(texts.large, value.rolled(100), x, centreY, alpha * value.shown(100))
}

/** The expanded island: the file, the megabytes so far, a bar and the cancel button. */
private fun DrawScope.drawExpanded(s: Scene, row: Int, texts: IslandTexts, left: Float, topPx: Float, width: Float, alpha: Float) {
    val d = density
    val index = row.coerceIn(0, texts.names.lastIndex)
    val x0 = left + 20f * d
    // 22 for the name, 2, 18 for the megabytes, 12 and the 4 of the bar, centred in the island.
    val y0 = topPx + (EXPANDED_HEIGHT - 58f) / 2f * d
    val name = texts.names[index]
    drawText(name, topLeft = Offset(x0, y0 + 11f * d - name.size.height / 2f), alpha = alpha)

    // "12.4 MB of 48 MB": the digits roll, and the line stays flush left while digits are missing.
    val value = Sample(s.dl, texts.tenths[index])
    val column = texts.small[0].size.width.toFloat()
    val lineY = y0 + 33f * d
    var x = x0 - column * (2f - value.shown(1000) - value.shown(100))
    drawDigit(texts.small, value.rolled(1000), x, lineY, alpha * value.shown(1000))
    x += column
    drawDigit(texts.small, value.rolled(100), x, lineY, alpha * value.shown(100))
    x += column
    drawDigit(texts.small, value.rolled(10), x, lineY, alpha)
    x += column
    drawText(texts.point, topLeft = Offset(x, lineY - texts.point.size.height / 2f), alpha = alpha)
    x += texts.point.size.width
    drawDigit(texts.small, value.rolled(1), x, lineY, alpha)
    x += column
    val total = texts.totals[index]
    drawText(total, topLeft = Offset(x, lineY - total.size.height / 2f), alpha = alpha)

    val barWidth = width - (40f + 36f + 16f) * d
    val barTop = y0 + 54f * d
    val bar = CornerRadius(2f * d)
    drawRoundRect(Color.White, Offset(x0, barTop), Size(barWidth, 4f * d), bar, alpha = 0.2f * alpha)
    drawRoundRect(AccentDark, Offset(x0, barTop), Size(barWidth * s.p, 4f * d), bar, alpha = alpha)

    val cancel = Offset(left + width - 38f * d, topPx + EXPANDED_HEIGHT / 2f * d)
    drawCircle(Color.White, 18f * d, cancel, 0.16f * alpha)
    val arm = 5f * d
    drawLine(Color.White, Offset(cancel.x - arm, cancel.y - arm), Offset(cancel.x + arm, cancel.y + arm), 2f * d, StrokeCap.Round, alpha = alpha)
    drawLine(Color.White, Offset(cancel.x - arm, cancel.y + arm), Offset(cancel.x + arm, cancel.y - arm), 2f * d, StrokeCap.Round, alpha = alpha)
}

/** One rolling digit: the numeral and the next one, behind a one-line window centred on [centreY]. */
private fun DrawScope.drawDigit(digits: List<TextLayoutResult>, position: Float, x: Float, centreY: Float, alpha: Float) {
    if (alpha <= 0.01f) return
    val base = floor(position)
    val part = position - base
    val digit = base.toInt() % 10
    val now = digits[digit]
    val height = now.size.height.toFloat()
    val top = centreY - height / 2f
    clipRect(x, top, x + now.size.width, top + height) {
        drawText(now, topLeft = Offset(x, top - part * height), alpha = alpha)
        if (part > 0f) drawText(digits[(digit + 1) % 10], topLeft = Offset(x, top + (1f - part) * height), alpha = alpha)
    }
}

/** The first [drawn] of a tick in a 22-unit box whose corner is [origin]. */
private fun DrawScope.drawTick(origin: Offset, unit: Float, drawn: Float, color: Color, alpha: Float, line: Stroke) {
    val a = Offset(origin.x + 6f * unit, origin.y + 11.4f * unit)
    val b = Offset(origin.x + 9.6f * unit, origin.y + 15f * unit)
    val c = Offset(origin.x + 16.2f * unit, origin.y + 7.4f * unit)
    val short = 5.09f
    val long = 10.07f
    val length = drawn * (short + long)
    val first = clamp01(length / short)
    val second = clamp01((length - short) / long)
    val tick = Path()
    tick.moveTo(a.x, a.y)
    tick.lineTo(a.x + (b.x - a.x) * first, a.y + (b.y - a.y) * first)
    if (second > 0f) tick.lineTo(b.x + (c.x - b.x) * second, b.y + (c.y - b.y) * second)
    drawPath(tick, color, alpha, line)
}

@Composable
private fun Page(files: List<IslandDownloadPillFile>, timeline: Timeline, top: Float, onDownload: (Int) -> Unit) {
    Column(Modifier.fillMaxSize().padding(start = SIDE.dp, end = SIDE.dp, top = (top + 49f).dp)) {
        val nav = islandText(17f, 22f, FontWeight.Normal, Accent, tracking = -0.4f)
        Row(Modifier.fillMaxWidth().height(22.dp), verticalAlignment = Alignment.CenterVertically) {
            Canvas(Modifier.size(width = 15.dp, height = 22.dp)) {
                val u = density
                val chevron = Path()
                chevron.moveTo(8f * u, 5f * u)
                chevron.lineTo(2f * u, 11f * u)
                chevron.lineTo(8f * u, 17f * u)
                drawPath(chevron, Accent, style = Stroke(2.2f * u, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            BasicText("Shelf", style = nav)
            Spacer(Modifier.weight(1f))
            BasicText("Select", style = nav)
        }
        BasicText(
            "Downloads",
            Modifier.padding(top = 10.dp).height(41.dp),
            style = islandText(34f, 41f, FontWeight.Bold, Ink, tracking = 0.4f),
        )
        BasicText(
            "${files.size} files · 180 MB",
            Modifier.padding(top = 2.dp).height(20.dp),
            style = islandText(15f, 20f, FontWeight.Normal, Mute),
        )

        val shape = RoundedCornerShape(20.dp)
        Column(
            Modifier
                .padding(top = 20.dp)
                .fillMaxWidth()
                .dropShadow(shape, Shadow(1.dp, Color.Black.copy(alpha = 0.04f), offset = DpOffset(0.dp, 1.dp)))
                .dropShadow(shape, Shadow(12.dp, Color.Black.copy(alpha = 0.05f), offset = DpOffset(0.dp, 8.dp)))
                .background(Color.White, shape),
        ) {
            files.forEachIndexed { index, file ->
                FileRow(file, index, timeline) { onDownload(index) }
            }
        }

        BasicText(
            "Downloaded files are kept on this device and open without a connection.",
            Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp),
            style = islandText(13f, 18f, FontWeight.Normal, Mute),
        )
    }
}

/** One file: its type tile, name, size and the round button that downloads it. */
@Composable
private fun FileRow(file: IslandDownloadPillFile, index: Int, timeline: Timeline, onDownload: () -> Unit) {
    Row(Modifier.fillMaxWidth().height(ROW.dp).padding(start = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(40.dp).background(file.tint, RoundedCornerShape(10.dp)), contentAlignment = Alignment.Center) {
            BasicText(file.tag, style = islandText(11f, 14f, FontWeight.Bold, Color.White, tracking = 0.2f))
        }
        Row(
            Modifier
                .padding(start = 12.dp)
                .weight(1f)
                .fillMaxHeight()
                .drawBehind {
                    if (index > 0) drawLine(Rule, Offset.Zero, Offset(size.width, 0f), 1f)
                }
                // The button's touch target is 50 dp, so it reaches 6 dp from the card's edge.
                .padding(end = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                BasicText(
                    file.name,
                    Modifier.height(22.dp),
                    style = islandText(17f, 22f, FontWeight.Normal, Ink, tracking = -0.4f),
                    overflow = TextOverflow.Ellipsis,
                    maxLines = 1,
                )
                // The size gives way to "Downloaded" with a short slide.
                Box(Modifier.height(18.dp)) {
                    BasicText(
                        "${file.size} · ${file.kind}",
                        Modifier.graphicsLayer {
                            val done = clamp01(timeline.button(index).done)
                            alpha = 1f - done
                            translationY = -4.dp.toPx() * done
                        },
                        style = islandText(13f, 18f, FontWeight.Normal, Mute),
                        maxLines = 1,
                    )
                    BasicText(
                        "Downloaded",
                        Modifier.graphicsLayer {
                            val done = clamp01(timeline.button(index).done)
                            alpha = done
                            translationY = 4.dp.toPx() * (1f - done)
                        },
                        style = islandText(13f, 18f, FontWeight.Normal, GreenInk),
                        maxLines = 1,
                    )
                }
            }
            Box(
                Modifier
                    .size(50.dp)
                    .clickable(remember { MutableInteractionSource() }, indication = null, role = Role.Button, onClick = onDownload)
                    .semantics { contentDescription = "Download ${file.name}" },
                contentAlignment = Alignment.Center,
            ) {
                Canvas(Modifier.size(BUTTON.dp)) { drawButton(timeline.button(index)) }
            }
        }
    }
}

/** A row's round button: the download arrow, a small ring with a stop square, or a green tick. */
private fun DrawScope.drawButton(state: ButtonState) {
    val u = size.width / BUTTON
    val idle = 1f - clamp01(max(state.active, state.done))
    if (idle > 0f) {
        drawCircle(Accent, alpha = 0.12f * idle)
        val arrow = Path()
        arrow.moveTo(15f * u, 9f * u)
        arrow.lineTo(15f * u, 21f * u)
        arrow.moveTo(10f * u, 16f * u)
        arrow.lineTo(15f * u, 21f * u)
        arrow.lineTo(20f * u, 16f * u)
        drawPath(arrow, Accent, idle, Stroke(2f * u, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
    if (state.active > 0f) {
        drawCircle(Accent, 12f * u, alpha = 0.18f * state.active, style = Stroke(2.5f * u))
        if (state.p > 0.002f) {
            drawArc(
                Accent, -90f, 360f * state.p, false,
                Offset(3f * u, 3f * u), Size(24f * u, 24f * u), state.active, Stroke(2.5f * u, cap = StrokeCap.Round),
            )
        }
        drawRoundRect(Accent, Offset(11f * u, 11f * u), Size(8f * u, 8f * u), CornerRadius(2f * u), alpha = state.active)
    }
    if (state.done > 0f) {
        val alpha = clamp01(state.done * 1.5f)
        scale(0.6f + 0.4f * state.done) {
            drawCircle(Green, alpha = alpha)
            drawTick(
                Offset(15f * u - 11f * u * 0.9f, 15f * u - 11f * u * 0.9f), u * 0.9f, 1f, Color.White, alpha,
                Stroke(2.2f * u, cap = StrokeCap.Round, join = StrokeJoin.Round),
            )
        }
    }
}
