package com.ngocdevv.nativecook.blocks.onboarding.shapeshiftwelcome

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import com.ngocdevv.nativecook.shared.PRESS_SCALE
import com.ngocdevv.nativecook.shared.PRESS_SCALE_MS
import com.ngocdevv.nativecook.shared.rememberReducedMotion
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

object ShapeShiftWelcomeDefaults {
    /** Seconds for one autoplay loop: page 1, a swipe to 2, to 3, and two swipes back. */
    const val LOOP = 9.0

    val Pages = listOf(
        ShapeShiftWelcomePage("Catch every thought", "Jot notes the moment they land."),
        ShapeShiftWelcomePage("Turn notes into plans", "Check things off as you go."),
        ShapeShiftWelcomePage("Make it yours", "Pin, colour and sort your way."),
    )
}

/** @param subtitle One line. */
data class ShapeShiftWelcomePage(val title: String, val subtitle: String)

private val ShapeShiftBackground = Color(0xFFF2F2F7)
private val ShapeShiftInk = Color(0xFF111114)
private val ShapeShiftMute = Color(60 / 255f, 60 / 255f, 67 / 255f, 0.6f)
private val ShapeShiftAccent = Color(0xFF3478F6)
private val ShapeShiftDotGrey = Color(0xFFC7C7CC)

// Circle, rounded square, star.
private val ShapeShiftColors = listOf(ShapeShiftAccent, Color(0xFF3CCFA4), Color(0xFFFFA47E))

private const val SHAPE_SHIFT_LAST = 2

// The illustration's canvas in dp; the shape's centre is its middle.
private const val SHAPE_SHIFT_STAGE = 300f
private const val SHAPE_SHIFT_MID = SHAPE_SHIFT_STAGE / 2f

// Outline points per shape; every shape has the same count, so a morph is a lerp of radii.
private const val SHAPE_SHIFT_POINTS = 64
private const val SHAPE_SHIFT_GLYPH = 48f
private const val SHAPE_SHIFT_GLYPH_SCALE = 2f

private const val SHAPE_SHIFT_DOT = 8f
private const val SHAPE_SHIFT_PILL = 24f
private const val SHAPE_SHIFT_DOT_GAP = 8f
private const val SHAPE_SHIFT_DOTS_WIDTH = SHAPE_SHIFT_PILL + SHAPE_SHIFT_DOT * 2 + SHAPE_SHIFT_DOT_GAP * 2

// Autoplay: start second, from page, to page. Each swipe takes SHAPE_SHIFT_SWIPE seconds.
private val ShapeShiftSwipes = arrayOf(
    floatArrayOf(0.9f, 0f, 1f),
    floatArrayOf(3.0f, 1f, 2f),
    floatArrayOf(5.4f, 2f, 1f),
    floatArrayOf(6.9f, 1f, 0f),
)
private const val SHAPE_SHIFT_SWIPE = 0.9f

// The ghost finger shows LEAD before a swipe and lifts LIFT into it.
private const val SHAPE_SHIFT_FINGER_LEAD = 0.25f
private const val SHAPE_SHIFT_FINGER_MOVE = 0.7f
private const val SHAPE_SHIFT_FINGER_LIFT = 0.8f
private const val SHAPE_SHIFT_FINGER_FADE = 0.2f
private const val SHAPE_SHIFT_FINGER = 52f

// Seconds without a touch before the loop takes over again, and the settle back to page 1.
private const val SHAPE_SHIFT_RESUME = 2f
private const val SHAPE_SHIFT_SETTLE = 0.7f

// A finger's drag of this share of the screen width turns one page.
private const val SHAPE_SHIFT_DRAG_SPAN = 0.7f

// The critically damped spring that settles a page after a finger or a button.
private const val SHAPE_SHIFT_OMEGA = 14f

private fun shapeShiftRadius(shape: Int, angle: Double): Float = when (shape) {
    0 -> 118f
    1 -> (112.0 / (abs(cos(angle)).pow(5.0) + abs(sin(angle)).pow(5.0)).pow(1.0 / 5.0)).toFloat()
    else -> (112.0 * (1.0 + 0.13 * cos(8.0 * angle))).toFloat()
}

private val ShapeShiftRadii = Array(3) { shape ->
    FloatArray(SHAPE_SHIFT_POINTS) { k -> shapeShiftRadius(shape, -PI / 2 + 2 * PI * k / SHAPE_SHIFT_POINTS) }
}

private val ShapeShiftPencil = Path().apply {
    moveTo(30f, 10f); lineTo(38f, 18f); lineTo(18f, 38f); lineTo(9f, 39f); lineTo(10f, 30f); close()
    moveTo(26f, 14f); lineTo(34f, 22f)
}

private val ShapeShiftChecklist = Path().apply {
    for (y in floatArrayOf(14f, 24f, 34f)) {
        moveTo(9f, y); lineTo(12f, y + 3f); lineTo(17f, y - 3f)
        moveTo(23f, y); lineTo(39f, y)
    }
}

private val ShapeShiftSpark = Path().apply {
    moveTo(24f, 6f)
    quadraticTo(27f, 21f, 42f, 24f)
    quadraticTo(27f, 27f, 24f, 42f)
    quadraticTo(21f, 27f, 6f, 24f)
    quadraticTo(21f, 21f, 24f, 6f)
    close()
}

private fun shapeShiftInOut(u: Float): Float = if (u < 0.5f) 4f * u * u * u else 1f - (-2f * u + 2f).pow(3) / 2f

/** The page position (0…2, fractions are mid-morph) at loop time [t]. */
private fun shapeShiftLoopPosition(t: Float): Float {
    var position = 0f
    for (swipe in ShapeShiftSwipes) {
        if (t >= swipe[0]) {
            position = swipe[1] + (swipe[2] - swipe[1]) * shapeShiftInOut(((t - swipe[0]) / SHAPE_SHIFT_SWIPE).coerceIn(0f, 1f))
        }
    }
    return position
}

private fun shapeShiftMix(a: Color, b: Color, f: Float) = Color(
    red = a.red + (b.red - a.red) * f,
    green = a.green + (b.green - a.green) * f,
    blue = a.blue + (b.blue - a.blue) * f,
    alpha = 1f,
)

/**
 * Everything that moves. The frame loop and the gestures write it; the screen reads [position]
 * and [clock] only while drawing, so a frame never recomposes.
 */
private class ShapeShiftWelcomeEngine {
    /** 0…2; a fraction is mid-morph. */
    val position = mutableFloatStateOf(0f)

    /** Loop seconds while the loop drives, -1 otherwise: the ghost finger reads it. */
    val clock = mutableFloatStateOf(-1f)

    /** Changes with every touch, to wake the frame loop. */
    val wake = mutableIntStateOf(0)

    /** 0: the loop drives. 1: a finger or a button drives. 2: settling back to page 1. */
    var mode = 1
    var touching = false
    var idle = 0f
    var time = 0f
    var dragFrom = 0f
    var dragged = 0f

    private var from = 0f
    private var to = 0f
    private var velocity = 0f
    private var age = 0f

    val page: Int get() = position.floatValue.roundToInt().coerceIn(0, SHAPE_SHIFT_LAST)

    fun restart(loop: Boolean) {
        mode = if (loop) 0 else 1
        touching = false
        idle = 0f
        time = 0f
        from = 0f; to = 0f; velocity = 0f; age = 0f
        position.floatValue = 0f
        clock.floatValue = if (loop) 0f else -1f
    }

    private fun springValue(): Float {
        val d = from - to
        return to + (d + (velocity + SHAPE_SHIFT_OMEGA * d) * age) * exp(-SHAPE_SHIFT_OMEGA * age)
    }

    private fun springSpeed(): Float {
        val d = from - to
        val c = velocity + SHAPE_SHIFT_OMEGA * d
        return (c - SHAPE_SHIFT_OMEGA * (d + c * age)) * exp(-SHAPE_SHIFT_OMEGA * age)
    }

    /** A finger or a button takes over and the pages settle on [target]. */
    fun settle(target: Float, start: Float, speed: Float?, still: Boolean) {
        val carried = speed ?: if (mode != 0 && !touching) springSpeed() else 0f
        mode = 1
        idle = 0f
        clock.floatValue = -1f
        if (still) {
            from = target; to = target; velocity = 0f; age = 0f
            position.floatValue = target
        } else {
            from = start; to = target; velocity = carried; age = 0f
            position.floatValue = start
        }
        wake.intValue++
    }

    fun grab() {
        dragFrom = position.floatValue.coerceIn(0f, SHAPE_SHIFT_LAST.toFloat())
        dragged = 0f
        touching = true
        mode = 1
        idle = 0f
        clock.floatValue = -1f
        // Hold where the finger caught it.
        from = dragFrom; to = dragFrom; velocity = 0f; age = 0f
        wake.intValue++
    }

    /** One frame of [dt] seconds. Returns false when nothing is left to animate. */
    fun step(dt: Float, auto: Boolean): Boolean {
        if (mode == 0) {
            time += dt
            val t = time % ShapeShiftWelcomeDefaults.LOOP.toFloat()
            clock.floatValue = t
            position.floatValue = shapeShiftLoopPosition(t)
            return true
        }
        if (touching) return true
        age += dt
        position.floatValue = if (age > 2f) to else springValue()
        if (mode == 1) {
            if (!auto) return age < 1.5f
            idle += dt
            if (idle >= SHAPE_SHIFT_RESUME) {
                from = position.floatValue; to = 0f; velocity = 0f; age = 0f
                mode = 2
            }
        } else if (age >= SHAPE_SHIFT_SETTLE) {
            position.floatValue = 0f
            time = 0f
            clock.floatValue = 0f
            mode = 0
        }
        return true
    }
}

private fun Context.shapeShiftActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.shapeShiftActivity()
    else -> null
}

/** The shape and its glyphs, in the 300 dp stage. */
private fun DrawScope.shapeShiftArt(position: Float, outline: Path) {
    val p = position.coerceIn(0f, SHAPE_SHIFT_LAST.toFloat())
    val lower = min(SHAPE_SHIFT_LAST - 1, p.toInt())
    val f = p - lower
    val a = ShapeShiftRadii[lower]
    val b = ShapeShiftRadii[lower + 1]
    // A quarter turn per page: every shape looks the same after it, so rests are unturned.
    val turn = p * PI.toFloat() / 2f
    val squash = 1f - 0.06f * sin(PI.toFloat() * f)

    // Smooth outline: each point is a control, the curve runs through the midpoints.
    outline.rewind()
    var px = 0f
    var py = 0f
    for (k in 0..SHAPE_SHIFT_POINTS + 1) {
        val i = k % SHAPE_SHIFT_POINTS
        val r = (a[i] + (b[i] - a[i]) * f) * squash
        val angle = -PI.toFloat() / 2f + 2f * PI.toFloat() * i / SHAPE_SHIFT_POINTS + turn
        val x = SHAPE_SHIFT_MID + r * cos(angle)
        val y = SHAPE_SHIFT_MID + r * sin(angle)
        if (k == 1) outline.moveTo((px + x) / 2f, (py + y) / 2f)
        else if (k > 1) outline.quadraticTo(px, py, (px + x) / 2f, (py + y) / 2f)
        px = x
        py = y
    }
    outline.close()

    scale(density, density, pivot = Offset.Zero) {
        drawPath(outline, shapeShiftMix(ShapeShiftColors[lower], ShapeShiftColors[lower + 1], f))
        for (index in 0..SHAPE_SHIFT_LAST) {
            val shown = (1f - abs(position - index) * 2f).coerceIn(0f, 1f)
            if (shown <= 0f) continue
            val zoom = (0.8f + 0.2f * shown) * SHAPE_SHIFT_GLYPH_SCALE
            val path = when (index) { 0 -> ShapeShiftPencil; 1 -> ShapeShiftChecklist; else -> ShapeShiftSpark }
            withTransform({
                translate(SHAPE_SHIFT_MID, SHAPE_SHIFT_MID)
                scale(zoom, zoom, pivot = Offset.Zero)
                translate(-SHAPE_SHIFT_GLYPH / 2f, -SHAPE_SHIFT_GLYPH / 2f)
            }) {
                if (index == 2) drawPath(path, Color.White, alpha = shown)
                drawPath(
                    path,
                    Color.White,
                    alpha = shown,
                    style = Stroke(width = if (index == 2) 2f else 3.2f, cap = StrokeCap.Round, join = StrokeJoin.Round),
                )
            }
        }
    }
}

/** Three dots; the one of the current page is a pill, and the width travels with the position. */
private fun DrawScope.shapeShiftDots(position: Float) {
    scale(density, density, pivot = Offset.Zero) {
        var x = 0f
        for (index in 0..SHAPE_SHIFT_LAST) {
            val on = max(0f, 1f - abs(position - index))
            val width = SHAPE_SHIFT_DOT + (SHAPE_SHIFT_PILL - SHAPE_SHIFT_DOT) * on
            drawRoundRect(
                color = shapeShiftMix(ShapeShiftDotGrey, ShapeShiftAccent, min(1f, on)),
                topLeft = Offset(x, 0f),
                size = Size(width, SHAPE_SHIFT_DOT),
                cornerRadius = CornerRadius(SHAPE_SHIFT_DOT / 2f),
            )
            x += width + SHAPE_SHIFT_DOT_GAP
        }
    }
}

/**
 * A three-page welcome whose illustration is one flat shape that morphs between the pages:
 * a circle, a rounded square and a soft star. Swipe, or press Continue.
 *
 * @param pages Exactly three pages: one per shape.
 * @param autoPlay Swipes through the pages and back by itself every [ShapeShiftWelcomeDefaults.LOOP] seconds.
 * @param onDone Called when "Get started" is pressed on the last page.
 */
@Composable
fun ShapeShiftWelcome(
    modifier: Modifier = Modifier,
    pages: List<ShapeShiftWelcomePage> = ShapeShiftWelcomeDefaults.Pages,
    appName: String = "Plume",
    autoPlay: Boolean = false,
    onDone: () -> Unit = {},
) {
    val still = rememberReducedMotion()
    val view = LocalView.current
    val engine = remember { ShapeShiftWelcomeEngine() }
    val outline = remember { Path() }
    val done by rememberUpdatedState(onDone)
    val stageWidth = remember { mutableIntStateOf(0) }
    // Changes only when a page turns, so reading it does not follow every frame.
    val page = remember { derivedStateOf { engine.page } }

    LaunchedEffect(autoPlay, still) { engine.restart(autoPlay && !still) }

    val wake = engine.wake.intValue
    LaunchedEffect(autoPlay, still, wake) {
        if (still) return@LaunchedEffect
        var last = -1L
        while (true) {
            var more = true
            withFrameNanos { now ->
                // Wall time, so a stalled frame does not slow the loop.
                val dt = if (last < 0) 0f else min((now - last) / 1e9f, 1f)
                last = now
                more = engine.step(dt, autoPlay)
            }
            if (!more) break
        }
    }

    fun tick() = view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)

    fun go(target: Int) {
        val start = engine.position.floatValue.coerceIn(0f, SHAPE_SHIFT_LAST.toFloat())
        engine.settle(target.toFloat(), start, null, still)
        tick()
    }

    // The gallery's activity has light icons on both bars; this screen is pale.
    DisposableEffect(view) {
        val controller = view.context.shapeShiftActivity()?.window?.let { WindowCompat.getInsetsController(it, view) }
        val status = controller?.isAppearanceLightStatusBars
        val navigation = controller?.isAppearanceLightNavigationBars
        controller?.isAppearanceLightStatusBars = true
        controller?.isAppearanceLightNavigationBars = true
        onDispose {
            if (status != null) controller.isAppearanceLightStatusBars = status
            if (navigation != null) controller.isAppearanceLightNavigationBars = navigation
        }
    }

    val insets = WindowInsets.safeDrawing.asPaddingValues()
    val bottom = max(insets.calculateBottomPadding().value, 16f) + 8f

    Column(
        modifier
            .fillMaxSize()
            .background(ShapeShiftBackground)
            .pointerInput(still) {
                val tracker = VelocityTracker()
                fun release(speedPx: Float) {
                    val span = max(1f, size.width * SHAPE_SHIFT_DRAG_SPAN)
                    val last = SHAPE_SHIFT_LAST.toFloat()
                    val origin = engine.dragFrom.roundToInt()
                    val reach = (engine.dragFrom - engine.dragged / span).coerceIn(0f, last)
                    val speed = -speedPx / span
                    val wanted = (reach + speed * 0.2f).roundToInt()
                    val target = wanted.coerceIn(origin - 1, origin + 1).coerceIn(0, SHAPE_SHIFT_LAST)
                    engine.touching = false
                    engine.settle(target.toFloat(), reach, speed, still)
                    if (target != origin) tick()
                }
                detectHorizontalDragGestures(
                    onDragStart = {
                        tracker.resetTracking()
                        engine.grab()
                    },
                    onDragEnd = { release(tracker.calculateVelocity().x) },
                    onDragCancel = { release(0f) },
                    onHorizontalDrag = { change, amount ->
                        tracker.addPosition(change.uptimeMillis, change.position)
                        engine.dragged += amount
                        if (!still) {
                            val span = max(1f, size.width * SHAPE_SHIFT_DRAG_SPAN)
                            engine.position.floatValue =
                                (engine.dragFrom - engine.dragged / span).coerceIn(0f, SHAPE_SHIFT_LAST.toFloat())
                        }
                    },
                )
            }
            .padding(top = insets.calculateTopPadding(), bottom = bottom.dp),
    ) {
        Row(
            Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 24.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            BasicText(appName, style = TextStyle(color = ShapeShiftInk, fontSize = 17.sp, fontWeight = FontWeight.SemiBold))
            BasicText(
                "Skip",
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button) { go(SHAPE_SHIFT_LAST) }
                    .padding(horizontal = 8.dp, vertical = 8.dp),
                style = TextStyle(color = ShapeShiftAccent, fontSize = 17.sp),
            )
        }

        Box(
            Modifier.fillMaxWidth().weight(1f).onSizeChanged { stageWidth.intValue = it.width },
            contentAlignment = Alignment.Center,
        ) {
            Canvas(Modifier.size(SHAPE_SHIFT_STAGE.dp).clearAndSetSemantics {}) {
                shapeShiftArt(engine.position.floatValue, outline)
            }
            // The ghost finger of the autoplay loop.
            Box(
                Modifier
                    .size(SHAPE_SHIFT_FINGER.dp)
                    .graphicsLayer {
                        val t = engine.clock.floatValue
                        var opacity = 0f
                        var x = 0f
                        if (t >= 0f) {
                            for (swipe in ShapeShiftSwipes) {
                                val local = t - swipe[0]
                                if (local < -SHAPE_SHIFT_FINGER_LEAD || local > SHAPE_SHIFT_FINGER_LIFT) continue
                                val fadeIn = ((local + SHAPE_SHIFT_FINGER_LEAD) / SHAPE_SHIFT_FINGER_FADE).coerceIn(0f, 1f)
                                val fadeOut = ((SHAPE_SHIFT_FINGER_LIFT - local) / SHAPE_SHIFT_FINGER_FADE).coerceIn(0f, 1f)
                                opacity = min(fadeIn, fadeOut)
                                // A swipe forward starts on the right and travels left.
                                val u = shapeShiftInOut((local / SHAPE_SHIFT_FINGER_MOVE).coerceIn(0f, 1f))
                                x = (if (swipe[2] > swipe[1]) 1f else -1f) * (0.5f - u) * stageWidth.intValue * 0.44f
                            }
                        }
                        alpha = opacity
                        translationX = x
                    }
                    .background(Color(0x29111114), CircleShape)
                    .border(1.5.dp, Color.White.copy(alpha = 0.7f), CircleShape),
            )
        }

        Box(Modifier.fillMaxWidth().height(72.dp).padding(horizontal = 24.dp)) {
            pages.take(SHAPE_SHIFT_LAST + 1).forEachIndexed { index, page ->
                Column(
                    Modifier
                        .fillMaxWidth()
                        .graphicsLayer {
                            val away = index - engine.position.floatValue
                            alpha = (1f - abs(away) * 2.5f).coerceIn(0f, 1f)
                            // 12 dp of travel by the time the text has faded out.
                            translationX = away.coerceIn(-0.4f, 0.4f) * 30.dp.toPx()
                        },
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    BasicText(
                        page.title,
                        maxLines = 1,
                        style = TextStyle(
                            color = ShapeShiftInk,
                            fontSize = 28.sp,
                            lineHeight = 34.sp,
                            fontWeight = FontWeight.Bold,
                            textAlign = TextAlign.Center,
                        ),
                    )
                    BasicText(
                        page.subtitle,
                        modifier = Modifier.padding(top = 8.dp),
                        maxLines = 1,
                        style = TextStyle(color = ShapeShiftMute, fontSize = 17.sp, lineHeight = 22.sp, textAlign = TextAlign.Center),
                    )
                }
            }
        }

        Canvas(
            Modifier
                .padding(top = 28.dp)
                .align(Alignment.CenterHorizontally)
                .size(SHAPE_SHIFT_DOTS_WIDTH.dp, SHAPE_SHIFT_DOT.dp)
                .clearAndSetSemantics {},
        ) {
            shapeShiftDots(engine.position.floatValue)
        }

        val source = remember { MutableInteractionSource() }
        val pressed by source.collectIsPressedAsState()
        val press by animateFloatAsState(if (pressed && !still) PRESS_SCALE else 1f, tween(PRESS_SCALE_MS), label = "press")
        Box(
            Modifier
                .padding(top = 32.dp, start = 24.dp, end = 24.dp)
                .fillMaxWidth()
                .height(52.dp)
                .graphicsLayer {
                    scaleX = press
                    scaleY = press
                }
                .clip(RoundedCornerShape(14.dp))
                .background(ShapeShiftAccent)
                .clickable(interactionSource = source, indication = null, role = Role.Button) {
                    if (engine.page >= SHAPE_SHIFT_LAST) {
                        done()
                        go(0)
                    } else {
                        go(engine.page + 1)
                    }
                }
                .semantics { contentDescription = if (page.value >= SHAPE_SHIFT_LAST) "Get started" else "Continue" },
            contentAlignment = Alignment.Center,
        ) {
            val label = TextStyle(color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            BasicText(
                "Continue",
                modifier = Modifier.clearAndSetSemantics {}.graphicsLayer {
                    val shown = (1f - (engine.position.floatValue - 1.2f) / 0.25f).coerceIn(0f, 1f)
                    alpha = shown
                    translationY = -8.dp.toPx() * (1f - shown)
                },
                style = label,
            )
            BasicText(
                "Get started",
                modifier = Modifier.clearAndSetSemantics {}.graphicsLayer {
                    val shown = ((engine.position.floatValue - 1.55f) / 0.25f).coerceIn(0f, 1f)
                    alpha = shown
                    translationY = 8.dp.toPx() * (1f - shown)
                },
                style = label,
            )
        }
    }
}
