package com.ngocdevv.nativecook.blocks.inputs.searchpillexpand

import android.view.HapticFeedbackConstants
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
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
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ngocdevv.nativecook.shared.BlockSystemBars
import com.ngocdevv.nativecook.shared.rememberLiveReducedMotion
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

/** A person of the list. [tint] fills the avatar and [ink] colours its initials. */
class SearchPillExpandPerson(val name: String, val status: String, val tint: Color, val ink: Color) {
    val initials: String = name.split(' ').mapNotNull { it.firstOrNull() }.take(2).joinToString("").uppercase()
}

val SearchPillExpandPeople = listOf(
    SearchPillExpandPerson("Daniel Reyes", "Out of office until Monday", Color(0xFFE3ECFF), Color(0xFF3B63C9)),
    SearchPillExpandPerson("Emma Okafor", "At the studio", Color(0xFFFFE8D9), Color(0xFFC2622B)),
    SearchPillExpandPerson("Jonas Weller", "Typing less, calling more", Color(0xFFE2F4E8), Color(0xFF2F8A52)),
    SearchPillExpandPerson("Marcus Bell", "Available", Color(0xFFEDE7FF), Color(0xFF6B4FD1)),
    SearchPillExpandPerson("Maya Lindqvist", "On a call", Color(0xFFFFE3EA), Color(0xFFC6436A)),
    SearchPillExpandPerson("Priya Nair", "Back at 3 pm", Color(0xFFFFF1CF), Color(0xFFA97A12)),
    SearchPillExpandPerson("Sofia Brandt", "Travelling this week", Color(0xFFDDF3F5), Color(0xFF1F8591)),
    SearchPillExpandPerson("Tom Hartley", "Do not disturb", Color(0xFFECECF0), Color(0xFF5C5C66)),
)

// One loop, in seconds: rest, a ghost tap on search, the pill opens, "ma" is typed and the list
// filters, the clear button empties the field, Cancel closes the pill, rest.
const val SEARCH_PILL_EXPAND_LOOP = 9f
private const val LOOP = SEARCH_PILL_EXPAND_LOOP
private const val AUTO_QUERY = "ma"
private const val T_OPEN = 0.9f
private const val T_KEY_1 = 2.2f
private const val T_KEY_2 = 2.8f
private const val T_CLEAR = 5.5f
private const val T_CANCEL = 6.9f

// After a touch the loop waits this long, closes the search and starts again.
private const val USER_HOLD_MS = 2000L
private const val RESUME_MS = 900L

// The morph's spring (response 0.5 s, damping 0.82) in closed form, so it can be read at any time.
private val SPRING_ZW = 0.82f * (2f * PI.toFloat() / 0.5f)
private val SPRING_WD = (2f * PI.toFloat() / 0.5f) * sqrt(1f - 0.82f * 0.82f)
private const val SPRING_END = 1.2f
private const val FILTER_S = 0.35f
private const val HAS_S = 0.18f
private const val FADE_S = 0.22f

private const val MARGIN = 16f
private const val HEADER_TOP = 8f
private const val HEADER_ROW = 44f
private const val BUTTON = 40f
private const val CANCEL_WIDTH = 58f
private const val CANCEL_GAP = 12f
private const val LIST_TOP = 92f
private const val LIST_SHIFT = 28f
private const val ROW_HEIGHT = 64f
private const val GHOST = 44f
private const val FIELD_LEFT = 38f
private const val FIELD_RIGHT = 34f

private val PageFill = Color(0xFFF2F2F7)
private val PillFill = Color(0xFFE4E4E9)
private val Ink = Color(0xFF1C1C1E)
private val Mute = Color(0xFF8E8E93)
private val Accent = Color(0xFF5856D6)
private val Rule = Color(0x4A3C3C43)
private val ClearFill = Color(0xFFAEAEB2)
private val GhostFill = Color(0x333C3C43)

private fun clamp01(x: Float) = x.coerceIn(0f, 1f)

private fun mix(a: Float, b: Float, k: Float) = a + (b - a) * k

private fun ease(x: Float): Float {
    val k = clamp01(x)
    return k * k * (3f - 2f * k)
}

private fun springStep(s: Float): Float {
    if (s <= 0f) return 0f
    if (s >= SPRING_END) return 1f
    return 1f - exp(-SPRING_ZW * s) * (cos(SPRING_WD * s) + (SPRING_ZW / SPRING_WD) * sin(SPRING_WD * s))
}

/** When a row leaves in the loop: 0 never, 1 with the first letter, 2 with the second. */
private fun dropStep(name: String): Int {
    val lower = name.lowercase()
    if (!lower.contains(AUTO_QUERY.take(1))) return 1
    return if (lower.contains(AUTO_QUERY)) 0 else 2
}

private fun autoOpen(t: Float): Float {
    if (t < T_OPEN) return 0f
    return if (t < T_CANCEL) springStep(t - T_OPEN) else 1f - springStep(t - T_CANCEL)
}

private fun autoVis(drop: Int, t: Float): Float {
    if (drop == 0) return 1f
    val at = if (drop == 1) T_KEY_1 else T_KEY_2
    if (t < at) return 1f
    return if (t < T_CLEAR) 1f - ease((t - at) / FILTER_S) else ease((t - T_CLEAR) / FILTER_S)
}

private fun autoHas(t: Float): Float {
    if (t < T_KEY_1) return 0f
    return if (t < T_CLEAR) clamp01((t - T_KEY_1) / HAS_S) else 1f - clamp01((t - T_CLEAR) / HAS_S)
}

private fun autoLength(t: Float): Int {
    if (t < T_KEY_1 || t >= T_CLEAR) return 0
    return if (t < T_KEY_2) 1 else 2
}

/** The caret is lit for half a second after a key, then blinks once a second. */
private fun autoCaret(t: Float): Float {
    if (t <= T_OPEN + 0.35f || t >= T_CANCEL) return 0f
    val key = if (t >= T_CLEAR) T_CLEAR else if (t >= T_KEY_2) T_KEY_2 else if (t >= T_KEY_1) T_KEY_1 else T_OPEN
    val phase = (t - key) % 1f
    if (phase < 0.5f) return 1f
    if (phase < 0.58f) return 1f - (phase - 0.5f) / 0.08f
    return if (phase < 0.92f) 0f else (phase - 0.92f) / 0.08f
}

/** How visible the ghost finger is around a tap at [at]. */
private fun tapFade(t: Float, at: Float): Float {
    val d = t - at
    if (d < -0.4f || d > 0.4f) return 0f
    if (d < -0.12f) return (d + 0.4f) / 0.28f
    return if (d < 0.12f) 1f else 1f - (d - 0.12f) / 0.28f
}

private fun matches(name: String, query: String): Boolean = name.lowercase().contains(query.trim().lowercase())

/**
 * The loop clock and, for a real touch, the tweens the finger started. Draw and layer lambdas read
 * [clock]; everything a callback reads later is a field of this object, never a captured value.
 */
private class SearchPillExpandState(val people: List<SearchPillExpandPerson>) {
    /** Seconds of wall time, published while something moves. Read only in draw lambdas. */
    val clock = mutableFloatStateOf(0f)
    private var time = 0f
    private var busyUntil = 0f
    private var origin = 0f
    private var idle: Job? = null

    /** True while the loop drives the screen. */
    var auto by mutableStateOf(false)
    var reduced by mutableStateOf(false)
    var loops = false
    var isOpen by mutableStateOf(false)
    var typed by mutableStateOf("")

    /** The coloured letters keep the last query while they fade out. */
    var shown by mutableStateOf("")
    var autoCount by mutableIntStateOf(0)
    var autoMark by mutableIntStateOf(0)

    private val drops = IntArray(people.size) { dropStep(people[it].name) }
    private var openFrom = 0f
    private var openTo = 0f
    private var openStart = -10f
    private var rowsFrom = FloatArray(people.size) { 1f }
    private var rowsTo = FloatArray(people.size) { 1f }
    private var rowsStart = -10f
    private var hasFrom = 0f
    private var hasTo = 0f
    private var hasStart = -10f

    fun loopTime(now: Float): Float {
        val t = (now - origin) % LOOP
        return if (t < 0f) t + LOOP else t
    }

    /** 0 is the round button, 1 the search pill. */
    fun openAt(now: Float): Float {
        if (auto) return autoOpen(loopTime(now))
        val since = now - openStart
        return mix(openFrom, openTo, if (reduced) ease(since / FADE_S) else springStep(since))
    }

    /** 1 is a row at full height, 0 a row the query removed. */
    fun visAt(index: Int, now: Float): Float {
        if (auto) return autoVis(drops[index], loopTime(now))
        return mix(rowsFrom[index], rowsTo[index], ease((now - rowsStart) / FILTER_S))
    }

    /** The summed heights of the rows before [index], in rows. */
    fun aboveAt(index: Int, now: Float): Float {
        var sum = 0f
        for (i in 0 until index) sum += visAt(i, now)
        return sum
    }

    /** 1 while the field holds text: the clear button and the coloured letters. */
    fun hasAt(now: Float): Float {
        if (auto) return autoHas(loopTime(now))
        return mix(hasFrom, hasTo, clamp01((now - hasStart) / HAS_S))
    }

    /** Follows wall time: a long frame is not clamped short, or the loop would fall behind. */
    fun advance(seconds: Float) {
        time += seconds
        if (auto) {
            val t = loopTime(time)
            val length = autoLength(t)
            if (length != autoCount) autoCount = length
            val mark = if (t < T_KEY_1) 0 else if (t < T_KEY_2) 1 else 2
            if (mark != autoMark) autoMark = mark
        }
        if (auto || time < busyUntil) clock.floatValue = time
    }

    private fun busy() {
        busyUntil = time + SPRING_END + 0.2f
    }

    /** Hands the screen to the finger, keeping every value where the loop had it. */
    private fun takeOver() {
        if (!auto) return
        val t = loopTime(time)
        val open = t >= T_OPEN && t < T_CANCEL
        openFrom = autoOpen(t)
        openTo = if (open) 1f else 0f
        openStart = time - 10f
        rowsFrom = FloatArray(people.size) { autoVis(drops[it], t) }
        rowsTo = FloatArray(people.size) { if (rowsFrom[it] > 0.5f) 1f else 0f }
        rowsStart = time - 10f
        hasFrom = autoHas(t)
        hasTo = if (autoLength(t) > 0) 1f else 0f
        hasStart = time - 10f
        typed = AUTO_QUERY.take(autoLength(t))
        if (typed.isNotEmpty()) shown = typed
        isOpen = open
        auto = false
        busy()
    }

    fun filter(text: String) {
        val from = FloatArray(people.size) { visAt(it, time) }
        val has = hasAt(time)
        rowsFrom = from
        rowsTo = FloatArray(people.size) { if (matches(people[it].name, text)) 1f else 0f }
        rowsStart = time
        hasFrom = has
        hasTo = if (text.isEmpty()) 0f else 1f
        hasStart = time
        typed = text
        if (text.isNotEmpty()) shown = text
        busy()
    }

    fun open(value: Boolean) {
        openFrom = openAt(time)
        openTo = if (value) 1f else 0f
        openStart = time
        isOpen = value
        busy()
    }

    fun rest() {
        filter("")
        open(false)
    }

    /** Starts the loop from the resting screen. */
    fun restart() {
        origin = time
        autoCount = 0
        autoMark = 0
        typed = ""
        isOpen = false
        auto = true
    }

    /** Puts the resting screen up at once, for a block that does not loop. */
    fun reset() {
        idle?.cancel()
        auto = false
        openFrom = 0f
        openTo = 0f
        rowsFrom = FloatArray(people.size) { 1f }
        rowsTo = FloatArray(people.size) { 1f }
        hasFrom = 0f
        hasTo = 0f
        typed = ""
        isOpen = false
        busy()
    }

    /** Called on every touch: the loop stops, and comes back once the screen has been left alone. */
    fun touched(scope: CoroutineScope) {
        takeOver()
        idle?.cancel()
        if (!loops) return
        idle = scope.launch {
            delay(USER_HOLD_MS)
            rest()
            delay(RESUME_MS)
            restart()
        }
    }
}

/**
 * A contacts page whose round search button grows into a search pill: its left edge springs to the
 * margin, Cancel slides in at the right, the title folds away and the list moves up. Typing filters
 * the rows and colours the letters that match. [autoPlay] plays it by itself in a loop.
 */
@Composable
fun SearchPillExpand(
    modifier: Modifier = Modifier,
    autoPlay: Boolean = false,
    people: List<SearchPillExpandPerson> = SearchPillExpandPeople,
) {
    val reduced = rememberLiveReducedMotion()
    val loops = autoPlay && !reduced
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    val focusManager = LocalFocusManager.current
    val focus = remember { FocusRequester() }
    val state = remember(people) { SearchPillExpandState(people) }

    BlockSystemBars(darkIcons = true)

    LaunchedEffect(state, loops, reduced) {
        state.reduced = reduced
        state.loops = loops
        state.reset()
        if (loops) state.restart()
    }

    LaunchedEffect(state) {
        var last = 0L
        while (true) {
            withFrameNanos { nanos ->
                if (last != 0L) state.advance(((nanos - last) / 1_000_000_000f).coerceIn(0f, 1f))
                last = nanos
            }
        }
    }

    val live = !state.auto && state.isOpen
    LaunchedEffect(live) {
        if (live) focus.requestFocus() else focusManager.clearFocus()
    }

    val query = if (state.auto) AUTO_QUERY.take(state.autoCount) else state.typed
    val marked = if (state.auto) AUTO_QUERY.take(state.autoMark) else state.shown

    BoxWithConstraints(
        modifier
            .fillMaxSize()
            .background(PageFill)
            .pointerInput(state) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    state.touched(scope)
                    do {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                    } while (event.changes.any { it.pressed })
                }
            },
    ) {
        val top = WindowInsets.systemBars.asPaddingValues().calculateTopPadding().value
        val width = maxWidth.value
        val pillTop = top + HEADER_TOP + (HEADER_ROW - BUTTON) / 2f
        val openRight = width - MARGIN - CANCEL_WIDTH - CANCEL_GAP

        // The title and the count under it fold away as the pill opens.
        Column(
            Modifier
                .offset(x = MARGIN.dp, y = (top + HEADER_TOP).dp)
                .graphicsLayer {
                    val p = state.openAt(state.clock.floatValue)
                    alpha = 1f - clamp01(p * 2.2f)
                    translationY = if (state.reduced) 0f else -14.dp.toPx() * p
                },
        ) {
            Box(Modifier.height(HEADER_ROW.dp), contentAlignment = Alignment.CenterStart) {
                BasicText("People", style = TextStyle(color = Color.Black, fontSize = 34.sp, fontWeight = FontWeight.Bold))
            }
            BasicText(
                "${people.size} contacts in Linea",
                modifier = Modifier.padding(top = 2.dp),
                style = TextStyle(color = Mute, fontSize = 15.sp),
            )
        }

        SearchPillExpandList(
            state = state,
            marked = marked,
            modifier = Modifier
                .offset(x = MARGIN.dp, y = (top + LIST_TOP).dp)
                .width((width - MARGIN * 2f).dp)
                .height((ROW_HEIGHT * people.size).dp)
                .graphicsLayer { translationY = -LIST_SHIFT.dp.toPx() * state.openAt(state.clock.floatValue) },
        )

        SearchPillExpandBar(
            state = state,
            query = query,
            live = live,
            modifier = Modifier.offset(y = pillTop.dp).fillMaxWidth().height(BUTTON.dp),
        )

        // A real field for a real finger; the loop draws its own, so no keyboard comes up.
        if (live) {
            val style = TextStyle(color = Ink, fontSize = 17.sp)
            BasicTextField(
                value = state.typed,
                onValueChange = {
                    state.filter(it)
                    state.touched(scope)
                },
                modifier = Modifier
                    .offset(x = (MARGIN + FIELD_LEFT).dp, y = pillTop.dp)
                    .width(max(0f, openRight - MARGIN - FIELD_LEFT - FIELD_RIGHT).dp)
                    .height(BUTTON.dp)
                    .focusRequester(focus)
                    .graphicsLayer {
                        val p = state.openAt(state.clock.floatValue)
                        alpha = if (state.reduced) clamp01(p) else clamp01((p - 0.55f) / 0.45f)
                    }
                    .semantics { contentDescription = "Search people" },
                textStyle = style,
                singleLine = true,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                cursorBrush = SolidColor(Accent),
                decorationBox = { inner ->
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.CenterStart) {
                        if (state.typed.isEmpty()) BasicText("Search", style = style.copy(color = Mute))
                        inner()
                    }
                },
            )
        }

        // The clear button's place at the end of the open pill.
        Box(
            Modifier
                .offset(x = (openRight - FIELD_RIGHT).dp, y = pillTop.dp)
                .size(FIELD_RIGHT.dp, BUTTON.dp)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    enabled = query.isNotEmpty(),
                    onClickLabel = "Clear text",
                    role = Role.Button,
                ) { state.filter("") },
        )

        // The round button at rest; Cancel once the pill is open.
        Box(
            Modifier
                .offset(x = (width - MARGIN - CANCEL_WIDTH).dp, y = pillTop.dp)
                .size(CANCEL_WIDTH.dp, BUTTON.dp)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClickLabel = if (state.isOpen) "Cancel" else "Search",
                    role = Role.Button,
                ) {
                    if (state.isOpen) {
                        state.rest()
                    } else {
                        view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                        state.open(true)
                    }
                },
        )
    }
}

/** The pill, its glass, the drawn field, Cancel and the ghost finger, all drawn from the clock. */
@Composable
private fun SearchPillExpandBar(state: SearchPillExpandState, query: String, live: Boolean, modifier: Modifier) {
    val measurer = rememberTextMeasurer()
    val style = TextStyle(color = Ink, fontSize = 17.sp)
    val queryText = remember(query, measurer) { measurer.measure(query, style) }
    val placeholder = remember(measurer) { measurer.measure("Search", style) }
    val cancel = remember(measurer) { measurer.measure("Cancel", style) }

    Spacer(
        modifier.drawBehind {
            val now = state.clock.floatValue
            val reduced = state.reduced
            val p = state.openAt(now)
            // Reduced motion: the pill is laid out open and fades over the round button.
            val g = if (reduced) 1f else p
            val margin = MARGIN.dp.toPx()
            val button = BUTTON.dp.toPx()
            val middle = size.height / 2f
            val openRight = size.width - margin - (CANCEL_WIDTH + CANCEL_GAP).dp.toPx()
            val left = mix(size.width - margin - button, margin, g)
            val right = max(left + button, mix(size.width - margin, openRight, g))
            val pillAlpha = if (reduced) clamp01(p) else 1f
            val unit = clamp01(p)

            if (reduced) {
                val restAlpha = 1f - clamp01(p)
                drawCircle(PillFill, button / 2f, Offset(size.width - margin - button / 2f, middle), alpha = restAlpha)
                searchPillExpandGlass(Offset(size.width - margin - button / 2f, middle), 1f, Ink, restAlpha)
            }

            drawRoundRect(
                color = PillFill,
                topLeft = Offset(left, 0f),
                size = Size(right - left, button),
                cornerRadius = CornerRadius(button / 2f),
                alpha = pillAlpha,
            )
            searchPillExpandGlass(
                center = Offset(left + button / 2f, middle),
                scale = mix(1f, 0.88f, unit),
                color = if (reduced) Mute else lerp(Ink, Mute, unit),
                alpha = pillAlpha,
            )

            val fieldAlpha = (if (reduced) 1f else clamp01((p - 0.55f) / 0.45f)) * pillAlpha
            if (!live && fieldAlpha > 0f) {
                val x = left + FIELD_LEFT.dp.toPx()
                clipRect(left = x, right = max(x, right - FIELD_RIGHT.dp.toPx())) {
                    val y = middle - queryText.size.height / 2f
                    drawText(queryText, color = Ink, topLeft = Offset(x, y), alpha = fieldAlpha)
                    val caretX = x + queryText.size.width
                    val caret = if (state.auto) autoCaret(state.loopTime(now)) else 0f
                    drawRoundRect(
                        color = Accent,
                        topLeft = Offset(caretX, middle - 11.dp.toPx()),
                        size = Size(2.dp.toPx(), 22.dp.toPx()),
                        cornerRadius = CornerRadius(1.dp.toPx()),
                        alpha = fieldAlpha * caret,
                    )
                    if (query.isEmpty()) {
                        drawText(
                            placeholder,
                            color = Mute,
                            topLeft = Offset(caretX + 3.dp.toPx(), middle - placeholder.size.height / 2f),
                            alpha = fieldAlpha,
                        )
                    }
                }
            }

            val has = state.hasAt(now) * pillAlpha
            if (has > 0f) {
                val center = Offset(right - 19.dp.toPx(), middle)
                val arm = 3.2f.dp.toPx() * mix(0.6f, 1f, has)
                drawCircle(ClearFill, 9.dp.toPx() * mix(0.6f, 1f, has), center, alpha = has)
                val stroke = 1.6f.dp.toPx()
                drawLine(Color.White, center + Offset(-arm, -arm), center + Offset(arm, arm), stroke, StrokeCap.Round, alpha = has)
                drawLine(Color.White, center + Offset(-arm, arm), center + Offset(arm, -arm), stroke, StrokeCap.Round, alpha = has)
            }

            val cancelAlpha = clamp01((p - 0.35f) / 0.65f)
            if (cancelAlpha > 0f) {
                val slide = if (reduced) 0f else (1f - p) * 28.dp.toPx()
                drawText(
                    cancel,
                    color = Accent,
                    topLeft = Offset(size.width - margin - cancel.size.width + slide, middle - cancel.size.height / 2f),
                    alpha = cancelAlpha,
                )
            }

            if (state.auto) {
                val t = state.loopTime(now)
                val at = if (t < (T_OPEN + T_CLEAR) / 2f) T_OPEN else if (t < (T_CLEAR + T_CANCEL) / 2f) T_CLEAR else T_CANCEL
                val fade = tapFade(t, at)
                if (fade > 0f) {
                    val x = when (at) {
                        T_OPEN -> size.width - margin - button / 2f
                        T_CLEAR -> openRight - 19.dp.toPx()
                        else -> size.width - margin - CANCEL_WIDTH.dp.toPx() / 2f
                    }
                    val press = max(0f, 1f - abs(t - at) / 0.14f)
                    val radius = GHOST.dp.toPx() / 2f * (1.1f - 0.25f * press)
                    val center = Offset(x, middle + if (t < at) (1f - fade) * 10.dp.toPx() else 0f)
                    drawCircle(GhostFill, radius, center, alpha = fade)
                    drawCircle(Color.White, radius - 0.5f.dp.toPx(), center, alpha = 0.6f * fade, style = Stroke(1.dp.toPx()))
                }
            }
        },
    )
}

/** A magnifier, 20 dp at scale 1, centred on [center]. */
private fun DrawScope.searchPillExpandGlass(center: Offset, scale: Float, color: Color, alpha: Float) {
    if (alpha <= 0f) return
    val u = 1.dp.toPx() * scale
    val stroke = Stroke(width = 2f * u, cap = StrokeCap.Round)
    drawCircle(color, radius = 6f * u, center = center + Offset(-1.5f * u, -1.5f * u), alpha = alpha, style = stroke)
    drawLine(
        color,
        start = center + Offset(3.1f * u, 3.1f * u),
        end = center + Offset(7.2f * u, 7.2f * u),
        strokeWidth = 2f * u,
        cap = StrokeCap.Round,
        alpha = alpha,
    )
}

/** The white card and its rows. The card's height follows the rows the query leaves. */
@Composable
private fun SearchPillExpandList(state: SearchPillExpandState, marked: String, modifier: Modifier) {
    val shadowFar = remember { android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG) }
    val shadowNear = remember { android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG) }
    val count = state.people.size

    Box(
        modifier.drawBehind {
            val total = state.aboveAt(count, state.clock.floatValue)
            val height = ROW_HEIGHT.dp.toPx() * total
            val alpha = (clamp01(total * 4f) * 255f).toInt()
            if (height < 1f || alpha <= 0) return@drawBehind
            val radius = 22.dp.toPx()
            shadowFar.color = android.graphics.Color.WHITE
            shadowFar.alpha = alpha
            shadowFar.setShadowLayer(12.dp.toPx(), 0f, 8.dp.toPx(), android.graphics.Color.argb(13 * alpha / 255, 0, 0, 0))
            shadowNear.color = android.graphics.Color.WHITE
            shadowNear.alpha = alpha
            shadowNear.setShadowLayer(1.dp.toPx(), 0f, 1.dp.toPx(), android.graphics.Color.argb(10 * alpha / 255, 0, 0, 0))
            drawIntoCanvas { canvas ->
                canvas.nativeCanvas.drawRoundRect(0f, 0f, size.width, height, radius, radius, shadowFar)
                canvas.nativeCanvas.drawRoundRect(0f, 0f, size.width, height, radius, radius, shadowNear)
            }
        },
    ) {
        BasicText(
            "No one matches “${marked.trim()}”",
            modifier = Modifier
                .fillMaxWidth()
                .offset(y = 24.dp)
                .graphicsLayer { alpha = 1f - clamp01(state.aboveAt(count, state.clock.floatValue) * 2f) },
            style = TextStyle(color = Mute, fontSize = 15.sp, textAlign = TextAlign.Center),
        )
        state.people.forEachIndexed { index, person ->
            SearchPillExpandRow(state, index, person, marked)
        }
    }
}

/** One person. The row is clipped and faded by the filter; rows above it decide where it sits. */
@Composable
private fun SearchPillExpandRow(state: SearchPillExpandState, index: Int, person: SearchPillExpandPerson, marked: String) {
    val needle = marked.trim()
    val found = if (needle.isEmpty()) -1 else person.name.indexOf(needle, ignoreCase = true)
    val nameStyle = TextStyle(color = Ink, fontSize = 17.sp, fontWeight = FontWeight.Medium)

    Row(
        Modifier
            .fillMaxWidth()
            .height(ROW_HEIGHT.dp)
            .graphicsLayer {
                val now = state.clock.floatValue
                translationY = ROW_HEIGHT.dp.toPx() * state.aboveAt(index, now)
                alpha = state.visAt(index, now)
            }
            .drawWithContent {
                val now = state.clock.floatValue
                val v = state.visAt(index, now)
                if (v <= 0f) return@drawWithContent
                clipRect(bottom = size.height * v) {
                    // The first row left in the list has no rule over it.
                    val inset = 68.dp.toPx()
                    drawRect(
                        Rule,
                        topLeft = Offset(inset, 0f),
                        size = Size(size.width - inset, max(1f, 0.5f.dp.toPx())),
                        alpha = clamp01(state.aboveAt(index, now)),
                    )
                    this@drawWithContent.drawContent()
                }
            }
            .padding(start = 16.dp, end = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(40.dp).background(person.tint, CircleShape), contentAlignment = Alignment.Center) {
            BasicText(person.initials, style = TextStyle(color = person.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold))
        }
        Column(Modifier.padding(start = 12.dp)) {
            Box {
                BasicText(person.name, style = nameStyle, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (found >= 0) {
                    // The same name on top, with only the matching letters inked in the accent.
                    BasicText(
                        buildAnnotatedString {
                            withStyle(SpanStyle(color = Color.Transparent)) { append(person.name.substring(0, found)) }
                            withStyle(SpanStyle(color = Accent)) { append(person.name.substring(found, found + needle.length)) }
                            withStyle(SpanStyle(color = Color.Transparent)) { append(person.name.substring(found + needle.length)) }
                        },
                        modifier = Modifier.graphicsLayer { alpha = state.hasAt(state.clock.floatValue) },
                        style = nameStyle,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            BasicText(
                person.status,
                modifier = Modifier.padding(top = 1.dp),
                style = TextStyle(color = Mute, fontSize = 14.sp),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}
