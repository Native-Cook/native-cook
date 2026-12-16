// "Today" in an invented reminders app, Tally. The round + button is the dialog: one shape travels to the
// centre while its size, corner radius and colour follow one spring, and travels back when it closes.
package com.ngocdevv.nativecook.blocks.modals.fabcomposedialog

import android.os.Build
import android.view.HapticFeedbackConstants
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
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ngocdevv.nativecook.shared.BlockSystemBars
import com.ngocdevv.nativecook.shared.SoftRoundRect
import com.ngocdevv.nativecook.shared.rememberLiveReducedMotion
import com.ngocdevv.nativecook.shared.rgba
import kotlin.math.max
import kotlin.math.min

private val FabComposeDialogAccent = Color(0xFF5856D6)
private val FabComposeDialogPage = Color(0xFFF2F2F7)
private val FabComposeDialogSecondary = rgba(60, 60, 67, 0.6f)
private val FabComposeDialogTertiary = rgba(60, 60, 67, 0.3f)
private val FabComposeDialogHairline = rgba(60, 60, 67, 0.29f)
private val FabComposeDialogFill = rgba(118, 118, 128, 0.12f)

private const val FAB = 56f
private const val DIALOG_HEIGHT = 188f
private const val ROW = 52f

private val FabComposeDialogReminders = listOf(
    "Water the ferns" to "8:00",
    "Send the March invoice" to "9:30",
    "Pick up dry cleaning" to "12:15",
    "Book the train tickets" to "3:00",
    "Renew library card" to "6:45",
)

private val FabComposeDialogBody = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Color.Black)
private val FabComposeDialogCaption = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = FabComposeDialogSecondary)

/**
 * @param autoPlay plays the 9 s loop until a finger takes over; it resumes 2 s after the last touch.
 * @param onAdd called with the title when Add is pressed.
 */
@Composable
fun FabComposeDialog(
    modifier: Modifier = Modifier,
    autoPlay: Boolean = false,
    onAdd: (String) -> Unit = {},
) {
    BlockSystemBars(darkIcons = true)
    val reduced = rememberLiveReducedMotion()
    val view = LocalView.current
    val engine = remember { FabComposeDialogEngine() }
    val added by rememberUpdatedState(onAdd)

    BoxWithConstraints(modifier.fillMaxSize().background(FabComposeDialogPage).clipToBounds()) {
        val screen = LocalDensity.current
        val width = maxWidth.value
        val height = maxHeight.value
        val bars = WindowInsets.systemBars
        val top = bars.getTop(screen) / screen.density
        val bottom = bars.getBottom(screen) / screen.density
        val dialogWidth = min(width - 64f, 320f)
        val fabBottom = max(bottom, 16f) + 20f
        val button = (dialogWidth - 40f - 12f) / 2f

        engine.fabX = width - 20f - FAB / 2f
        engine.fabY = height - fabBottom - FAB / 2f
        engine.midX = width / 2f
        engine.midY = height / 2f
        engine.dialogWidth = dialogWidth
        engine.addX = width / 2f + dialogWidth / 2f - 20f - button / 2f
        engine.addY = height / 2f - DIALOG_HEIGHT / 2f + 124f + 22f
        engine.playing = autoPlay && !reduced
        engine.reduced = reduced

        LaunchedEffect(engine) {
            while (true) withFrameNanos { engine.frame(it) }
        }

        // Recompose only when the dialog starts or stops being the dialog, and per typed letter.
        val open by remember(engine) { derivedStateOf { engine.morph() > 0.5f } }
        val typed by remember(engine) { derivedStateOf { engine.typed() } }

        fun act(kind: Int) {
            when (engine.act(kind)) {
                FabComposeDialogEngine.OPENED -> view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                FabComposeDialogEngine.ADDED -> {
                    val confirm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        HapticFeedbackConstants.CONFIRM
                    } else {
                        HapticFeedbackConstants.CONTEXT_CLICK
                    }
                    view.performHapticFeedback(confirm)
                    added(FabComposeDialogMotion.SAMPLE)
                }
            }
        }

        Box(
            Modifier
                .fillMaxSize()
                // Any finger stops the loop; the controls below still get the touch.
                .pointerInput(engine) {
                    awaitEachGesture {
                        awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                        engine.touch()
                    }
                },
        ) {
            // The page.
            Column(
                Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        val s = if (engine.reduced) 1f else 1f - 0.04f * FabComposeDialogMotion.clamp01(engine.morph())
                        scaleX = s
                        scaleY = s
                    }
                    .padding(start = 16.dp, end = 16.dp, top = (top + 28f).dp),
            ) {
                BasicText("Wednesday, December 16", Modifier.padding(start = 4.dp), style = FabComposeDialogCaption)
                BasicText(
                    "Today",
                    Modifier.padding(start = 4.dp, top = 2.dp),
                    style = TextStyle(fontSize = 34.sp, lineHeight = 41.sp, fontWeight = FontWeight.Bold, color = Color.Black),
                )
                Spacer(Modifier.height(16.dp))
                FabComposeDialogList(engine, enabled = !open)
            }

            // The dim. A tap on it closes the dialog.
            Box(
                Modifier
                    .fillMaxSize()
                    .drawBehind { drawRect(Color.Black, alpha = 0.3f * FabComposeDialogMotion.clamp01(engine.morph())) }
                    .then(
                        if (open) {
                            Modifier.pointerInput(engine) { detectTapGestures { act(FabComposeDialogEngine.CANCEL) } }
                        } else {
                            Modifier
                        },
                    ),
            )

            // The travelling shape, its shadow and the plus.
            val contact = remember { SoftRoundRect(Color.Black.copy(alpha = 0.10f), sigma = 3f) }
            val ambient = remember { SoftRoundRect(Color.Black.copy(alpha = 0.18f), sigma = 16f) }
            Box(
                Modifier.fillMaxSize().drawBehind {
                    scale(density, density, pivot = Offset.Zero) {
                        val raw = engine.morph()
                        // Reduced motion: the button stays where it is and the dialog only fades over the page.
                        val m = if (engine.reduced) 1f else raw
                        val alpha = if (engine.reduced) FabComposeDialogMotion.clamp01(raw) else 1f
                        if (engine.reduced) {
                            val x = engine.fabX - FAB / 2f
                            val y = engine.fabY - FAB / 2f
                            drawIntoCanvas {
                                contact.draw(it.nativeCanvas, x, y + 2f, FAB, FAB, FAB / 2f)
                                ambient.draw(it.nativeCanvas, x, y + 12f, FAB, FAB, FAB / 2f)
                            }
                            drawCircle(FabComposeDialogAccent, FAB / 2f, Offset(engine.fabX, engine.fabY))
                            fabComposeDialogPlus(engine.fabX, engine.fabY, 0f, 1f)
                        }
                        if (alpha > 0f) {
                            val w = max(FAB + (engine.dialogWidth - FAB) * m, 0f)
                            val h = max(FAB + (DIALOG_HEIGHT - FAB) * m, 0f)
                            val r = max(28f + (22f - 28f) * m, 0f)
                            val cx = engine.fabX + (engine.midX - engine.fabX) * m
                            val cy = engine.fabY + (engine.midY - engine.fabY) * m
                            drawIntoCanvas {
                                contact.draw(it.nativeCanvas, cx - w / 2f, cy - h / 2f + 2f, w, h, r, alpha)
                                ambient.draw(it.nativeCanvas, cx - w / 2f, cy - h / 2f + 12f, w, h, r, alpha)
                            }
                            drawRoundRect(
                                color = lerp(FabComposeDialogAccent, Color.White, FabComposeDialogMotion.clamp01(m)),
                                topLeft = Offset(cx - w / 2f, cy - h / 2f),
                                size = Size(w, h),
                                cornerRadius = CornerRadius(r),
                                alpha = alpha,
                            )
                            if (!engine.reduced) {
                                fabComposeDialogPlus(cx, cy, 45f * raw, 1f - FabComposeDialogMotion.clamp01(raw / 0.4f))
                            }
                        }
                    }
                },
            )

            // The dialog's content: laid out at full size in the centre, moved and clipped with the shape.
            Column(
                Modifier
                    .align(Alignment.Center)
                    .size(dialogWidth.dp, DIALOG_HEIGHT.dp)
                    .graphicsLayer {
                        val raw = engine.morph()
                        val m = if (engine.reduced) 1f else raw
                        translationX = (engine.fabX - engine.midX) * (1f - m) * density
                        translationY = (engine.fabY - engine.midY) * (1f - m) * density
                        // Last 40 % of the morph.
                        alpha = if (engine.reduced) FabComposeDialogMotion.clamp01(raw) else FabComposeDialogMotion.clamp01((m - 0.6f) / 0.4f)
                        clip = true
                        shape = FabComposeDialogOutline(
                            width = max(FAB + (engine.dialogWidth - FAB) * m, 0f) * density,
                            height = max(FAB + (DIALOG_HEIGHT - FAB) * m, 0f) * density,
                            radius = max(28f + (22f - 28f) * m, 0f) * density,
                        )
                    }
                    .padding(horizontal = 20.dp),
            ) {
                BasicText(
                    "New reminder",
                    Modifier.padding(top = 20.dp).fillMaxWidth().height(22.dp),
                    style = FabComposeDialogBody.copy(fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center),
                )
                Box(
                    Modifier
                        .padding(top = 16.dp)
                        .fillMaxWidth()
                        .height(44.dp)
                        .background(FabComposeDialogFill, RoundedCornerShape(10.dp))
                        .padding(horizontal = 12.dp),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    if (typed == 0) BasicText("Title", style = FabComposeDialogBody.copy(color = FabComposeDialogTertiary))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        BasicText(FabComposeDialogMotion.SAMPLE.take(typed), style = FabComposeDialogBody, maxLines = 1)
                        Box(
                            Modifier
                                .padding(start = 1.dp)
                                .size(2.dp, 22.dp)
                                .graphicsLayer { alpha = engine.cursor() }
                                .background(FabComposeDialogAccent, RoundedCornerShape(1.dp)),
                        )
                    }
                }
                Row(
                    Modifier.padding(top = 22.dp).fillMaxWidth().height(44.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(
                        Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(12.dp))
                            .background(FabComposeDialogFill)
                            .then(if (open) Modifier.clickable(role = Role.Button) { act(FabComposeDialogEngine.CANCEL) } else Modifier),
                        contentAlignment = Alignment.Center,
                    ) {
                        BasicText("Cancel", style = FabComposeDialogBody.copy(color = FabComposeDialogAccent))
                    }
                    Box(
                        Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .graphicsLayer { alpha = 1f - 0.35f * engine.addPress() }
                            .clip(RoundedCornerShape(12.dp))
                            .background(FabComposeDialogAccent)
                            .then(if (open) Modifier.clickable(role = Role.Button) { act(FabComposeDialogEngine.ADD) } else Modifier),
                        contentAlignment = Alignment.Center,
                    ) {
                        BasicText("Add", style = FabComposeDialogBody.copy(color = Color.White, fontWeight = FontWeight.SemiBold))
                    }
                }
            }

            // The + button's touch target, while it is the button.
            if (!open) {
                Box(
                    Modifier
                        .align(Alignment.BottomEnd)
                        .padding(end = 20.dp, bottom = fabBottom.dp)
                        .size(FAB.dp)
                        .clip(CircleShape)
                        .semantics { contentDescription = "New reminder" }
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Button,
                        ) { act(FabComposeDialogEngine.OPEN) },
                )
            }

            // The finger autoPlay pretends to have.
            Box(
                Modifier.fillMaxSize().drawBehind {
                    val alpha = engine.ghostAlpha()
                    if (alpha <= 0f) return@drawBehind
                    scale(density, density, pivot = Offset.Zero) {
                        val centre = Offset(engine.ghostX(), engine.ghostY())
                        val radius = 22f * engine.ghostScale()
                        drawCircle(rgba(60, 60, 67, 0.22f), radius, centre, alpha = alpha)
                        drawCircle(Color.White, radius - 0.5f, centre, alpha = 0.7f * alpha, style = Stroke(1f))
                    }
                },
            )
        }
    }
}

/** The grouped list. Its box always has room for the added rows; only the drawn card grows. */
@Composable
private fun FabComposeDialogList(engine: FabComposeDialogEngine, enabled: Boolean) {
    val outline = remember { Path() }
    Box(
        Modifier
            .fillMaxWidth()
            .height(((FabComposeDialogReminders.size + FabComposeDialogEngine.MAX_ADDED) * ROW).dp)
            .graphicsLayer { alpha = engine.listAlpha() }
            .drawWithContent {
                val cardHeight = (FabComposeDialogReminders.size + engine.added()) * ROW.dp.toPx()
                outline.rewind()
                outline.addRoundRect(RoundRect(0f, 0f, size.width, cardHeight, CornerRadius(14.dp.toPx())))
                clipPath(outline) {
                    drawRect(Color.White)
                    this@drawWithContent.drawContent()
                }
            },
    ) {
        // Rows Add puts on top: above the card until their turn, then pushed down by the next.
        for (slot in 1..FabComposeDialogEngine.MAX_ADDED) {
            FabComposeDialogRow(
                title = FabComposeDialogMotion.SAMPLE,
                time = "Today",
                done = false,
                separator = true,
                modifier = Modifier.graphicsLayer {
                    val count = engine.added()
                    alpha = FabComposeDialogMotion.clamp01(count - (slot - 1))
                    translationY = (count - slot) * ROW.dp.toPx()
                },
            )
        }
        Column(Modifier.graphicsLayer { translationY = engine.added() * ROW.dp.toPx() }) {
            FabComposeDialogReminders.forEachIndexed { index, (title, time) ->
                FabComposeDialogRow(
                    title = title,
                    time = time,
                    done = index in engine.checked,
                    separator = index < FabComposeDialogReminders.size - 1,
                    modifier = if (enabled) {
                        Modifier.clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            role = Role.Checkbox,
                        ) { engine.toggle(index) }
                    } else {
                        Modifier
                    },
                )
            }
        }
    }
}

@Composable
private fun FabComposeDialogRow(title: String, time: String, done: Boolean, separator: Boolean, modifier: Modifier = Modifier) {
    Row(
        modifier
            .fillMaxWidth()
            .height(ROW.dp)
            .drawBehind {
                if (!separator) return@drawBehind
                val inset = 52.dp.toPx()
                drawRect(FabComposeDialogHairline, Offset(inset, size.height - 1f), Size(size.width - inset, 1f))
            }
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(24.dp).drawBehind {
                if (done) {
                    drawCircle(FabComposeDialogAccent)
                    val unit = size.width / 24f
                    val mark = Path().apply {
                        moveTo(7f * unit, 12.5f * unit)
                        lineTo(10.5f * unit, 16f * unit)
                        lineTo(17f * unit, 8.5f * unit)
                    }
                    drawPath(mark, Color.White, style = Stroke(2f * unit, cap = StrokeCap.Round, join = StrokeJoin.Round))
                } else {
                    val stroke = 1.5.dp.toPx()
                    drawCircle(Color(0xFFC7C7CC), radius = (size.width - stroke) / 2f, style = Stroke(stroke))
                }
            },
        )
        BasicText(
            title,
            Modifier.weight(1f).padding(start = 12.dp),
            style = if (done) FabComposeDialogBody.copy(color = FabComposeDialogSecondary) else FabComposeDialogBody,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        BasicText(time, Modifier.padding(start = 12.dp), style = FabComposeDialogCaption)
    }
}

/** The plus, in dp units around ([cx], [cy]). */
private fun DrawScope.fabComposeDialogPlus(cx: Float, cy: Float, degrees: Float, alpha: Float) {
    if (alpha <= 0f) return
    rotate(degrees, pivot = Offset(cx, cy)) {
        drawLine(Color.White, Offset(cx - 11f, cy), Offset(cx + 11f, cy), strokeWidth = 2.5f, cap = StrokeCap.Round, alpha = alpha)
        drawLine(Color.White, Offset(cx, cy - 11f), Offset(cx, cy + 11f), strokeWidth = 2.5f, cap = StrokeCap.Round, alpha = alpha)
    }
}

/** The travelling shape's outline, centred in the dialog's full-size box, in pixels. */
private class FabComposeDialogOutline(val width: Float, val height: Float, val radius: Float) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline = Outline.Rounded(
        RoundRect(
            Rect(Offset((size.width - width) / 2f, (size.height - height) / 2f), Size(width, height)),
            CornerRadius(radius),
        ),
    )
}
