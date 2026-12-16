package com.ngocdevv.nativecook.blocks.notifications.islandridetracker

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.view.HapticFeedbackConstants
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.DirectionsCar
import androidx.compose.material.icons.rounded.IosShare
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.ngocdevv.nativecook.shared.SoftRoundRect
import com.ngocdevv.nativecook.shared.cssBoxShadow
import com.ngocdevv.nativecook.shared.rememberLiveReducedMotion
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

// One loop, in seconds: the compact pill rests, a ghost tap expands it, the minutes count down while
// the car crosses the route, a second tap collapses it, it shrinks to the minimal circle and returns.
const val LOOP = 9f
private const val TAP_OPEN = 1.45f
private const val EXPAND_AT = 1.5f
private const val COUNT_AT = 2f
/** How long the ride takes once the island is open; the minutes change every RIDE / 4. */
private const val RIDE = 3.6f
private const val TAP_CLOSE = 5.95f
private const val COLLAPSE_AT = 6f
private const val MINIMAL_AT = 6.8f
/** The ride starts over while the minimal circle hides the minutes. */
private const val RESET_AT = 7.25f
private const val COMPACT_AT = 7.7f
// After a touch the loop waits this long, then comes back through the minimal circle.
private const val USER_HOLD = 2f
private const val RESUME_GAP = 0.6f

private const val MINUTES = 4
private const val MINUTE_STEP = RIDE / MINUTES
private const val ROLL_FOR = 0.4f
private const val ROLL_SLIDE = 9f

// The one spring every morph uses, and the fade that replaces it under reduced motion.
private const val SPRING_OMEGA = 14f
private const val SPRING_ZETA = 0.72f
private const val SPRING_DONE = 1.2f
private const val FADE_FOR = 0.2f

private const val COMPACT = 0
private const val EXPANDED = 1
private const val MINIMAL = 2

// Sizes in dp.
private const val PILL_WIDTH = 126f
private const val PILL_HEIGHT = 37f
private const val PILL_TOP = 11f
private const val EXPANDED_WIDTH = 353f
private const val EXPANDED_HEIGHT = 150f
private const val EXPANDED_RADIUS = 40f
private const val EXPANDED_MARGIN = 20f
private const val PAD = 20f
private const val CAR = 24f
private const val GHOST = 44f

private val IslandRideTrackerAccent = Color(0xFF30D158)
private val IslandRideTrackerPage = Color(0xFFF2F2F7)
private val IslandRideTrackerInk = Color(0xFF111114)
private val IslandRideTrackerMute = Color(0xFF8E8E93)
private val IslandRideTrackerRule = Color(0x333C3C43)
private val IslandRideTrackerFill = Color(0xFF2C2C2E)
private val IslandRideTrackerTrack = Color(0xFF3A3A3C)
private val IslandRideTrackerShadowNear = SoftRoundRect(Color.Black.copy(alpha = 0.16f), 4f)
private val IslandRideTrackerShadowFar = SoftRoundRect(Color.Black.copy(alpha = 0.24f), 20f)

private fun islandRideTrackerSmooth(x: Float): Float {
    val k = x.coerceIn(0f, 1f)
    return k * k * (3f - 2f * k)
}

/** 0 → 1 along the block's spring `x` seconds after it started; a short fade under reduced motion. */
private fun islandRideTrackerMorph(x: Float, reduced: Boolean): Float {
    if (x <= 0f) return 0f
    if (reduced) return islandRideTrackerSmooth(x / FADE_FOR)
    if (x >= SPRING_DONE) return 1f
    val damped = SPRING_OMEGA * sqrt(1f - SPRING_ZETA * SPRING_ZETA)
    val decay = SPRING_ZETA * SPRING_OMEGA
    return 1f - exp(-decay * x) * (cos(damped * x) + (decay / damped) * sin(damped * x))
}

/** The minutes left, as a number that slides from one whole minute to the next. */
private fun islandRideTrackerMinutes(ride: Float): Float {
    var value = MINUTES.toFloat()
    for (k in 1 until MINUTES) value -= islandRideTrackerSmooth((ride - k * MINUTE_STEP) / ROLL_FOR)
    return value
}

private fun islandRideTrackerText(size: Float, line: Float, weight: FontWeight, color: Color) = TextStyle(
    color = color,
    fontSize = size.sp,
    lineHeight = line.sp,
    fontWeight = weight,
    platformStyle = PlatformTextStyle(includeFontPadding = false),
)

private tailrec fun Context.islandRideTrackerActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.islandRideTrackerActivity()
    else -> null
}

/**
 * The block's clock and the island's state. Every value a frame draws is a float state that is read
 * only in layout, draw and `graphicsLayer` blocks, so a frame never recomposes the screen.
 */
private class IslandRideTrackerEngine {
    /** 0 is the compact pill, 1 the expanded island; the spring may pass either end. */
    val open = mutableFloatStateOf(0f)
    /** 1 is the minimal circle. */
    val small = mutableFloatStateOf(0f)
    /** Seconds of the ride that have played, and the minutes as a sliding number. */
    val ride = mutableFloatStateOf(0f)
    val minutes = mutableFloatStateOf(MINUTES.toFloat())
    val loopTime = mutableFloatStateOf(0f)
    /** 1 while the loop plays and shows its ghost finger. */
    val ghostOn = mutableFloatStateOf(0f)

    var target = COMPACT
        private set
    var settle = false

    private var now = 0.0
    private var byHand = false
    private var lastTouch = 0.0
    private var resumeAt = -1.0
    private var openFrom = 0f
    private var openTo = 0f
    private var openAt = 0.0
    private var smallFrom = 0f
    private var smallTo = 0f
    private var smallAt = 0.0
    private var held = -1f

    fun touched() {
        byHand = true
        lastTouch = now
        resumeAt = -1.0
    }

    fun go(next: Int, at: Double = now) {
        target = next
        val openNext = if (next == EXPANDED) 1f else 0f
        if (openNext != openTo) {
            openFrom = open.floatValue
            openTo = openNext
            openAt = at
        }
        val smallNext = if (next == MINIMAL) 1f else 0f
        if (smallNext != smallTo) {
            smallFrom = small.floatValue
            smallTo = smallNext
            smallAt = at
        }
    }

    /** Moves the clock on by [dt] seconds of wall time. */
    fun step(dt: Float, playing: Boolean, reduced: Boolean) {
        now += dt
        val time = now

        if (settle) {
            settle = false
            go(COMPACT, time)
        }

        if (playing && byHand) {
            if (resumeAt < 0.0) {
                if (time - lastTouch > USER_HOLD) {
                    if (target == COMPACT) {
                        resumeAt = time
                    } else {
                        go(COMPACT, time)
                        resumeAt = time + RESUME_GAP
                    }
                }
            } else if (time >= resumeAt) {
                // The loop comes back at the minimal circle, which hides the minutes while they start over.
                resumeAt = -1.0
                byHand = false
                loopTime.floatValue = MINIMAL_AT
                held = ride.floatValue
                go(MINIMAL, time)
            }
        }

        if (playing && !byHand) {
            val before = loopTime.floatValue
            var t = before + dt
            if (t >= LOOP) {
                t -= LOOP
                held = -1f
            } else {
                if (before < EXPAND_AT && t >= EXPAND_AT) go(EXPANDED, time - (t - EXPAND_AT))
                if (before < COLLAPSE_AT && t >= COLLAPSE_AT) go(COMPACT, time - (t - COLLAPSE_AT))
                if (before < MINIMAL_AT && t >= MINIMAL_AT) go(MINIMAL, time - (t - MINIMAL_AT))
                if (before < COMPACT_AT && t >= COMPACT_AT) go(COMPACT, time - (t - COMPACT_AT))
            }
            loopTime.floatValue = t
            if (t >= RESET_AT) held = -1f
            ride.floatValue = when {
                t < COUNT_AT || t >= RESET_AT -> 0f
                held >= 0f -> held
                else -> min(t - COUNT_AT, RIDE)
            }
            ghostOn.floatValue = 1f
        } else {
            if (target == EXPANDED) ride.floatValue = min(ride.floatValue + dt, RIDE)
            ghostOn.floatValue = 0f
        }

        open.floatValue = openFrom + (openTo - openFrom) * islandRideTrackerMorph((time - openAt).toFloat(), reduced)
        small.floatValue = smallFrom + (smallTo - smallFrom) * islandRideTrackerMorph((time - smallAt).toFloat(), reduced)
        minutes.floatValue = islandRideTrackerMinutes(ride.floatValue)
    }
}

/**
 * A trip page for an invented ride app and, on top of it, a drawn Dynamic Island that carries the ride
 * as a live activity: compact (car and minutes), expanded (driver, plate, route) and minimal (a
 * circle). Tap the island to expand or collapse it, tap outside to collapse, long press to expand.
 *
 * @param autoPlay Plays the ride by itself, in a loop, with a ghost finger where the taps happen.
 */
@Composable
fun IslandRideTracker(modifier: Modifier = Modifier, autoPlay: Boolean = false) {
    val reducedMotion = rememberLiveReducedMotion()
    val view = LocalView.current
    val engine = remember { IslandRideTrackerEngine() }
    val playing by rememberUpdatedState(autoPlay && !reducedMotion)
    val reduced by rememberUpdatedState(reducedMotion)

    // Reduced motion shows the compact pill, still.
    LaunchedEffect(reducedMotion) {
        if (reducedMotion) engine.settle = true
    }

    LaunchedEffect(engine) {
        var last = 0L
        while (true) {
            withFrameNanos { nanos ->
                // The clock follows wall time; a stalled frame is caught up, not slowed down.
                val dt = if (last == 0L) 0f else min((nanos - last) / 1e9f, 1f)
                last = nanos
                engine.step(dt, playing, reduced)
            }
        }
    }

    // The island takes the place of the status bar, which is hidden while the block is on screen.
    val window = view.context.islandRideTrackerActivity()?.window
    DisposableEffect(window) {
        val controller = window?.let { WindowCompat.getInsetsController(it, view) }
        controller?.hide(WindowInsetsCompat.Type.statusBars())
        onDispose { controller?.show(WindowInsetsCompat.Type.statusBars()) }
    }

    BoxWithConstraints(modifier.fillMaxSize().background(IslandRideTrackerPage)) {
        val top = WindowInsets.systemBars.asPaddingValues().calculateTopPadding().value
        val pillTop = if (top >= 54f) PILL_TOP else top + 6f
        val screenWidth = maxWidth.value
        val expandedWidth = min(EXPANDED_WIDTH, screenWidth - EXPANDED_MARGIN * 2)

        IslandRideTrackerTrip(
            top = pillTop + PILL_HEIGHT + 24f,
            onPress = { engine.touched() },
            onTap = {
                engine.touched()
                if (engine.target != COMPACT) engine.go(COMPACT)
            },
        )

        Box(
            Modifier
                .fillMaxSize()
                .drawBehind { drawRect(Color.Black, alpha = 0.08f * engine.open.floatValue.coerceIn(0f, 1f)) },
        )

        IslandRideTrackerIsland(
            engine = engine,
            pillTop = pillTop,
            screenWidth = screenWidth,
            expandedWidth = expandedWidth,
            reduced = reducedMotion,
            onPress = { engine.touched() },
            onTap = {
                engine.touched()
                if (engine.target == EXPANDED) {
                    engine.go(COMPACT)
                } else {
                    view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                    engine.go(EXPANDED)
                }
            },
            onLongPress = {
                engine.touched()
                if (engine.target != EXPANDED) {
                    view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                    engine.go(EXPANDED)
                }
            },
        )

        // The ghost finger of the loop, on the island's centre at both taps.
        Box(
            Modifier
                .graphicsLayer {
                    val t = engine.loopTime.floatValue
                    val closing = t > (TAP_OPEN + TAP_CLOSE) / 2f
                    val at = if (closing) TAP_CLOSE else TAP_OPEN
                    val shown = (1f - (abs(t - at) - 0.2f) / 0.25f).coerceIn(0f, 1f)
                    val press = (1f - abs(t - at) / 0.14f).coerceIn(0f, 1f)
                    alpha = shown * engine.ghostOn.floatValue
                    translationX = (screenWidth / 2f - GHOST / 2f) * density
                    translationY = (pillTop + (if (closing) EXPANDED_HEIGHT else PILL_HEIGHT) / 2f - GHOST / 2f) * density
                    scaleX = 1f - 0.16f * press
                    scaleY = scaleX
                }
                .size(GHOST.dp)
                .background(Color(0x738E8E93), CircleShape)
                .border(1.dp, Color.White.copy(alpha = 0.7f), CircleShape),
        )
    }
}

// MARK: Island

/** Lays the content out at a fixed size whatever the island measures, top centre. */
private fun Modifier.islandRideTrackerPinned(width: Float, height: Float) = layout { measurable, constraints ->
    val placeable = measurable.measure(Constraints.fixed((width * density).roundToInt(), (height * density).roundToInt()))
    layout(constraints.maxWidth, constraints.maxHeight) {
        placeable.place((constraints.maxWidth - placeable.width) / 2, 0)
    }
}

@Composable
private fun IslandRideTrackerIsland(
    engine: IslandRideTrackerEngine,
    pillTop: Float,
    screenWidth: Float,
    expandedWidth: Float,
    reduced: Boolean,
    onPress: () -> Unit,
    onTap: () -> Unit,
    onLongPress: () -> Unit,
) {
    val press by rememberUpdatedState(onPress)
    val tap by rememberUpdatedState(onTap)
    val longPress by rememberUpdatedState(onLongPress)
    val still by rememberUpdatedState(reduced)

    Box(
        Modifier
            .layout { measurable, constraints ->
                val o = max(engine.open.floatValue, 0f)
                val widthDp = max(
                    PILL_HEIGHT,
                    PILL_WIDTH + (expandedWidth - PILL_WIDTH) * o - (PILL_WIDTH - PILL_HEIGHT) * engine.small.floatValue,
                )
                val heightDp = PILL_HEIGHT + (EXPANDED_HEIGHT - PILL_HEIGHT) * o
                val w = (widthDp * density).roundToInt()
                val h = (heightDp * density).roundToInt()
                val placeable = measurable.measure(Constraints.fixed(w, h))
                layout(constraints.maxWidth, constraints.maxHeight) {
                    placeable.place(((screenWidth * density - w) / 2f).roundToInt(), (pillTop * density).roundToInt())
                }
            }
            .drawBehind {
                val lift = engine.open.floatValue.coerceIn(0f, 1f)
                val radius = PILL_HEIGHT / 2f + (EXPANDED_RADIUS - PILL_HEIGHT / 2f) * lift
                val w = size.width / density
                val h = size.height / density
                scale(density, density, pivot = Offset.Zero) {
                    drawIntoCanvas {
                        IslandRideTrackerShadowNear.draw(it.nativeCanvas, 0f, 4f, w, h, radius, lift)
                        IslandRideTrackerShadowFar.draw(it.nativeCanvas, 0f, 18f, w, h, radius, lift)
                    }
                    drawRoundRect(Color.Black, Offset.Zero, Size(w, h), CornerRadius(radius))
                }
            }
            .graphicsLayer {
                val lift = engine.open.floatValue.coerceIn(0f, 1f)
                clip = true
                shape = RoundedCornerShape((PILL_HEIGHT / 2f + (EXPANDED_RADIUS - PILL_HEIGHT / 2f) * lift) * density)
            }
            .pointerInput(Unit) {
                detectTapGestures(
                    onPress = { press() },
                    onLongPress = { longPress() },
                    onTap = { tap() },
                )
            }
            .semantics {
                contentDescription = "Ride, arriving soon"
                role = Role.Button
            },
    ) {
        // Compact: the car and the minutes.
        Row(
            Modifier
                .islandRideTrackerPinned(PILL_WIDTH, PILL_HEIGHT)
                .graphicsLayer {
                    val o = engine.open.floatValue
                    alpha = (1f - o * 3f).coerceIn(0f, 1f) * (1f - engine.small.floatValue * 3f).coerceIn(0f, 1f)
                    translationY = if (still) 0f else o.coerceIn(0f, 1f) * 6f * density
                }
                .padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Icon(Icons.Rounded.DirectionsCar, null, Modifier.size(18.dp), tint = IslandRideTrackerAccent)
            Row(verticalAlignment = Alignment.CenterVertically) {
                val style = islandRideTrackerText(14f, 18f, FontWeight.SemiBold, IslandRideTrackerAccent)
                IslandRideTrackerRoll(engine, style, reduced)
                BasicText(" min", style = style, maxLines = 1)
            }
        }

        // Minimal: the car alone.
        Box(
            Modifier
                .islandRideTrackerPinned(PILL_HEIGHT, PILL_HEIGHT)
                .graphicsLayer { alpha = ((engine.small.floatValue - 0.5f) * 2f).coerceIn(0f, 1f) },
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Rounded.DirectionsCar, null, Modifier.size(18.dp), tint = IslandRideTrackerAccent)
        }

        // Expanded: the driver, the plate and the route.
        Box(
            Modifier
                .islandRideTrackerPinned(expandedWidth, EXPANDED_HEIGHT)
                .graphicsLayer {
                    val o = engine.open.floatValue
                    alpha = ((o - 0.5f) * 2f).coerceIn(0f, 1f)
                    translationY = if (still) 0f else (o.coerceIn(0f, 1f) - 1f) * 8f * density
                },
        ) {
            val routeWidth = expandedWidth - PAD * 2

            Row(
                Modifier.padding(start = PAD.dp, end = PAD.dp, top = PAD.dp).fillMaxWidth().height(44.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.size(44.dp).background(IslandRideTrackerFill, CircleShape), contentAlignment = Alignment.Center) {
                    BasicText("DO", style = islandRideTrackerText(16f, 21f, FontWeight.SemiBold, Color.White))
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        val white = islandRideTrackerText(17f, 22f, FontWeight.SemiBold, Color.White)
                        BasicText("Arriving in ", style = white, maxLines = 1)
                        IslandRideTrackerRoll(engine, white.copy(color = IslandRideTrackerAccent), reduced)
                        BasicText(" min", style = white, maxLines = 1)
                    }
                    Spacer(Modifier.height(2.dp))
                    BasicText(
                        "Dana · Grey sedan",
                        style = islandRideTrackerText(13f, 18f, FontWeight.Normal, IslandRideTrackerMute),
                        maxLines = 1,
                    )
                }
                Box(
                    Modifier.height(28.dp).background(IslandRideTrackerFill, RoundedCornerShape(8.dp)).padding(horizontal = 10.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    BasicText("HPR 4821", style = islandRideTrackerText(13f, 18f, FontWeight.SemiBold, Color.White), maxLines = 1)
                }
            }

            // The route: a track, the part already driven, both ends and the car.
            Box(
                Modifier
                    .offset(PAD.dp, 88.dp)
                    .size(routeWidth.dp, CAR.dp)
                    .drawBehind {
                        val progress = islandRideTrackerSmooth(engine.ride.floatValue / RIDE)
                        val mid = size.height / 2f
                        val line = 4.dp.toPx()
                        val end = 8.dp.toPx()
                        val carX = (CAR / 2f + progress * (routeWidth - CAR)).dp.toPx()
                        drawRoundRect(IslandRideTrackerTrack, Offset(0f, mid - line / 2f), Size(size.width, line), CornerRadius(line / 2f))
                        drawRoundRect(IslandRideTrackerAccent, Offset(0f, mid - line / 2f), Size(carX, line), CornerRadius(line / 2f))
                        drawCircle(IslandRideTrackerAccent, end / 2f, Offset(end / 2f, mid))
                        drawRoundRect(Color.White, Offset(size.width - end, mid - end / 2f), Size(end, end), CornerRadius(2.dp.toPx()))
                    },
            ) {
                Box(
                    Modifier
                        .graphicsLayer {
                            translationX = islandRideTrackerSmooth(engine.ride.floatValue / RIDE) * (routeWidth - CAR) * density
                        }
                        .size(CAR.dp)
                        .background(Color.Black, CircleShape)
                        .padding(2.dp)
                        .background(IslandRideTrackerAccent, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Rounded.DirectionsCar, null, Modifier.size(14.dp), tint = Color.Black)
                }
            }

            Row(
                Modifier.offset(PAD.dp, 116.dp).width(routeWidth.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                val label = islandRideTrackerText(12f, 16f, FontWeight.Normal, IslandRideTrackerMute)
                BasicText("Pickup", style = label, maxLines = 1)
                BasicText("Drop-off", style = label, maxLines = 1)
            }
        }
    }
}

/** One digit that rolls to the next minute: the old one slides up and fades, the new one follows. */
@Composable
private fun IslandRideTrackerRoll(engine: IslandRideTrackerEngine, style: TextStyle, reduced: Boolean) {
    val still by rememberUpdatedState(reduced)
    Box(contentAlignment = Alignment.Center) {
        BasicText("4", Modifier.graphicsLayer { alpha = 0f }, style = style, maxLines = 1)
        for (digit in 1..MINUTES) {
            BasicText(
                digit.toString(),
                Modifier.graphicsLayer {
                    val away = engine.minutes.floatValue - digit
                    alpha = (1f - abs(away)).coerceIn(0f, 1f)
                    translationY = if (still) 0f else away * ROLL_SLIDE * density
                },
                style = style,
                maxLines = 1,
            )
        }
    }
}

// MARK: Page

/** The trip page under the island. Nothing on it moves, so it is composed once. */
@Composable
private fun IslandRideTrackerTrip(top: Float, onPress: () -> Unit, onTap: () -> Unit) {
    val press by rememberUpdatedState(onPress)
    val tap by rememberUpdatedState(onTap)
    val caption = islandRideTrackerText(13f, 18f, FontWeight.Normal, IslandRideTrackerMute)
    val place = islandRideTrackerText(17f, 22f, FontWeight.SemiBold, IslandRideTrackerInk)
    val detail = islandRideTrackerText(15f, 20f, FontWeight.Normal, IslandRideTrackerMute)

    Column(
        Modifier
            .fillMaxSize()
            .pointerInput(Unit) { detectTapGestures(onPress = { press() }, onTap = { tap() }) }
            .padding(horizontal = 20.dp)
            .padding(top = top.dp),
    ) {
        BasicText("Your ride", style = islandRideTrackerText(34f, 41f, FontWeight.Bold, IslandRideTrackerInk), maxLines = 1)
        BasicText("Hopper · Trip to Alder Street", Modifier.padding(top = 2.dp, bottom = 20.dp), style = detail, maxLines = 1)

        Column(Modifier.fillMaxWidth().islandRideTrackerCard().padding(16.dp)) {
            IslandRideTrackerStop("Pickup", "14 Marlow Lane", "9:41", caption, place, detail) {
                Box(Modifier.size(12.dp).background(IslandRideTrackerAccent, CircleShape))
            }
            // The dotted line that joins the two stops, and a hairline beside it.
            Box(
                Modifier.fillMaxWidth().height(8.dp).drawBehind {
                    val mid = size.height / 2f
                    for (i in 0 until 4) {
                        drawCircle(Color(0x4D3C3C43), 1.5.dp.toPx(), Offset(6.dp.toPx(), mid + (i - 1.5f) * 6.dp.toPx()))
                    }
                    drawRect(IslandRideTrackerRule, Offset(24.dp.toPx(), mid), Size(size.width - 24.dp.toPx(), 1f))
                },
            )
            IslandRideTrackerStop("Drop-off", "220 Alder Street", "9:52", caption, place, detail) {
                Box(Modifier.size(12.dp).background(IslandRideTrackerInk, RoundedCornerShape(3.dp)))
            }
        }
        Spacer(Modifier.height(12.dp))

        Row(Modifier.fillMaxWidth().islandRideTrackerCard().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(44.dp).background(Color(0xFFE5E5EA), CircleShape), contentAlignment = Alignment.Center) {
                BasicText("DO", style = islandRideTrackerText(16f, 21f, FontWeight.SemiBold, IslandRideTrackerInk))
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                BasicText("Dana Okafor", style = place, maxLines = 1)
                BasicText("HPR 4821 · Grey sedan", Modifier.padding(top = 1.dp), style = detail, maxLines = 1)
            }
            Icon(Icons.Rounded.Star, null, Modifier.size(16.dp), tint = Color(0xFFFF9F0A))
            Spacer(Modifier.width(4.dp))
            BasicText("4.9", style = islandRideTrackerText(15f, 20f, FontWeight.SemiBold, IslandRideTrackerInk), maxLines = 1)
        }
        Spacer(Modifier.height(16.dp))

        Row(
            Modifier
                .fillMaxWidth()
                .height(48.dp)
                .background(Color(0x1F767680), RoundedCornerShape(14.dp))
                .semantics { role = Role.Button },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            Icon(Icons.Rounded.IosShare, null, Modifier.size(18.dp), tint = IslandRideTrackerInk)
            Spacer(Modifier.width(8.dp))
            BasicText("Share trip", style = place, maxLines = 1)
        }
    }
}

@Composable
private fun IslandRideTrackerStop(
    caption: String,
    place: String,
    time: String,
    captionStyle: TextStyle,
    placeStyle: TextStyle,
    timeStyle: TextStyle,
    mark: @Composable () -> Unit,
) {
    Row(Modifier.fillMaxWidth().height(44.dp), verticalAlignment = Alignment.CenterVertically) {
        mark()
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            BasicText(caption, style = captionStyle, maxLines = 1)
            BasicText(place, style = placeStyle, maxLines = 1)
        }
        BasicText(time, style = timeStyle, maxLines = 1)
    }
}

/** A white card with the soft two-layer shadow. */
private fun Modifier.islandRideTrackerCard() = this
    .cssBoxShadow(Color.Black.copy(alpha = 0.04f), 1.dp, 2.dp, 20.dp)
    .cssBoxShadow(Color.Black.copy(alpha = 0.06f), 8.dp, 24.dp, 20.dp)
    .background(Color.White, RoundedCornerShape(20.dp))
