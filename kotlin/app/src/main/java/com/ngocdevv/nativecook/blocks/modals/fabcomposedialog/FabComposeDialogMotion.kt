package com.ngocdevv.nativecook.blocks.modals.fabcomposedialog

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/** Seconds in one autoPlay loop. */
const val LOOP = 9f

/** Timeline and curves of the loop: the same numbers as the React Native and Swift versions. */
internal object FabComposeDialogMotion {
    /** The ghost finger lands on the + button. */
    const val TAP_OPEN = 1.3f

    /** First letter of the sample, and seconds per letter. */
    const val TYPE_START = 2.1f
    const val CHAR = 0.11f

    /** The ghost finger lands on Add. */
    const val TAP_ADD = 4.7f

    /** The new row starts to slide in. */
    const val INSERT = 4.9f
    const val INSERT_FOR = 0.5f

    /** The list fades out, is put back to five rows at SWAP, and is back by FADE_IN. */
    const val FADE_OUT = 7.9f
    const val SWAP = 8.2f
    const val FADE_IN = 8.5f

    const val SAMPLE = "Call the dentist"
    const val RESUME_AFTER = 2f

    fun clamp01(x: Float) = x.coerceIn(0f, 1f)

    /** 0 at [a], 1 at [b]. */
    fun seg(t: Float, a: Float, b: Float) = clamp01((t - a) / (b - a))

    fun easeOut(p: Float): Float {
        val q = 1f - clamp01(p)
        return 1f - q * q * q
    }

    fun easeInOut(p: Float): Float {
        val x = clamp01(p)
        return if (x < 0.5f) 4f * x * x * x else 1f - (-2f * x + 2f).pow(3) / 2f
    }

    /** Step response of the morph's spring (stiffness 120, damping 18, mass 1), [tau] seconds after it was released. */
    fun spring(tau: Float): Float {
        if (tau <= 0f) return 0f
        val decay = 9f
        val omega = 6.245f
        return 1f - exp(-decay * tau) * (cos(omega * tau) + (decay / omega) * sin(omega * tau))
    }

    /** How open the dialog is at loop time [t]. */
    fun morphAt(t: Float): Float = when {
        t < TAP_OPEN -> 0f
        t < TAP_ADD -> spring(t - TAP_OPEN)
        else -> 1f - spring(t - TAP_ADD)
    }

    /** How far the new row is in at loop time [t]. */
    fun insertAt(t: Float): Float = if (t >= SWAP) 0f else easeInOut(seg(t, INSERT, INSERT + INSERT_FOR))

    fun listAlphaAt(t: Float): Float =
        if (t < SWAP) 1f - easeInOut(seg(t, FADE_OUT, SWAP)) else easeInOut(seg(t, SWAP, FADE_IN))

    fun typedAt(t: Float): Int {
        if (t < TYPE_START || t > TAP_ADD + 0.8f) return 0
        return min(SAMPLE.length, floor((t - TYPE_START) / CHAR).toInt() + 1)
    }

    /** 0…1…0 around a ghost tap that lands at [at]. */
    fun pressAt(t: Float, at: Float): Float = if (t < at) seg(t, at - 0.1f, at) else 1f - seg(t, at, at + 0.16f)

    fun ghostAlphaAt(t: Float, at: Float): Float =
        if (t < at) easeOut(seg(t, at - 0.5f, at - 0.2f)) else 1f - seg(t, at + 0.1f, at + 0.4f)

    /** How far the ghost finger still has to travel to a tap that lands at [at] (1 → 0). */
    fun ghostTravelAt(t: Float, at: Float): Float = 1f - easeOut(seg(t, at - 0.5f, at - 0.1f))
}

/**
 * The loop, and what a touch turns it into: three tweens that start where the loop was.
 * Every value is a function of [now], which is state: read them in draw and layer lambdas only.
 */
internal class FabComposeDialogEngine {
    /** Seconds of wall time since the block appeared. */
    var now by mutableFloatStateOf(0f)
        private set
    var checked by mutableStateOf(emptySet<Int>())

    var playing = false
    var reduced = false

    // Where things are, in dp.
    var fabX = 0f
    var fabY = 0f
    var midX = 0f
    var midY = 0f
    var dialogWidth = 0f
    var addX = 0f
    var addY = 0f

    private var mode = MANUAL
    private var started = false
    private var lastNanos = 0L
    private var origin = 0f
    private var lastTouch = 0f
    private var returnAt = 0f
    private var morphFrom = 0f
    private var morphTo = 0f
    private var morphStart = 0f
    private var addedFrom = 0f
    private var addedTo = 0f
    private var addedStart = 0f
    private var fadeFrom = 1f
    private var fadeTo = 1f
    private var fadeStart = 0f
    private var typeStart = Float.POSITIVE_INFINITY

    private val m = FabComposeDialogMotion

    private fun loopTime(at: Float): Float {
        val t = (at - origin) % LOOP
        return if (t < 0f) t + LOOP else t
    }

    /** 0 the button, 1 the dialog. */
    fun morph(): Float {
        val at = now
        if (mode == AUTO) return m.morphAt(loopTime(at))
        val tau = at - morphStart
        val morphed = if (reduced) m.clamp01(tau / 0.2f) else m.spring(tau)
        return morphFrom + (morphTo - morphFrom) * morphed
    }

    /** Rows added to the top of the list; the fraction is the row sliding in. */
    fun added(): Float {
        val at = now
        if (mode == AUTO) return m.insertAt(loopTime(at))
        return addedFrom + (addedTo - addedFrom) * m.easeInOut((at - addedStart) / (if (reduced) 0.2f else m.INSERT_FOR))
    }

    fun listAlpha(): Float {
        val at = now
        if (mode == AUTO) return m.listAlphaAt(loopTime(at))
        return fadeFrom + (fadeTo - fadeFrom) * m.easeInOut((at - fadeStart) / 0.3f)
    }

    fun typed(): Int {
        val at = now
        if (mode == AUTO) return m.typedAt(loopTime(at))
        val shown = morphTo == 1f || morph() > 0.02f
        if (!shown || at < typeStart) return 0
        val letters = if (reduced) m.SAMPLE.length else floor((at - typeStart) / m.CHAR).toInt() + 1
        return max(0, min(m.SAMPLE.length, letters))
    }

    fun cursor(): Float {
        val at = now
        val t = if (mode == AUTO) loopTime(at) else at
        return if (t % 1f < 0.55f) 1f else 0f
    }

    fun addPress(): Float {
        val at = now
        return if (mode == AUTO) m.pressAt(loopTime(at), m.TAP_ADD) else 0f
    }

    private fun secondTap(t: Float) = t > (m.TAP_OPEN + m.TAP_ADD) / 2f

    fun ghostAlpha(): Float {
        val at = now
        if (mode != AUTO) return 0f
        val t = loopTime(at)
        return m.ghostAlphaAt(t, if (secondTap(t)) m.TAP_ADD else m.TAP_OPEN)
    }

    fun ghostX(): Float {
        val t = loopTime(now)
        val second = secondTap(t)
        return (if (second) addX else fabX) + m.ghostTravelAt(t, if (second) m.TAP_ADD else m.TAP_OPEN) * 18f
    }

    fun ghostY(): Float {
        val t = loopTime(now)
        val second = secondTap(t)
        return (if (second) addY else fabY) + m.ghostTravelAt(t, if (second) m.TAP_ADD else m.TAP_OPEN) * 26f
    }

    fun ghostScale(): Float {
        val t = loopTime(now)
        return 1f - 0.16f * m.pressAt(t, if (secondTap(t)) m.TAP_ADD else m.TAP_OPEN)
    }

    /** One display frame. The clock follows wall time: a stalled frame must not slow the loop down. */
    fun frame(nanos: Long) {
        val dt = if (lastNanos == 0L) 0f else min((nanos - lastNanos) / 1e9f, 1f)
        lastNanos = nanos
        val at = now + dt
        if (!started) {
            started = true
            mode = if (playing) AUTO else MANUAL
            origin = at
        }
        if (!playing && mode != MANUAL) {
            // autoPlay went away (animations were switched off): rest, loop stopped.
            rest()
            mode = MANUAL
        }
        if (mode == MANUAL && playing && at - lastTouch >= m.RESUME_AFTER) {
            // Nobody touched it for a while: close, fade the list and pick the loop up where it resets.
            val open = morph()
            val alpha = listAlpha()
            mode = RETURN
            returnAt = at
            if (morphTo != 0f) {
                morphFrom = open
                morphTo = 0f
                morphStart = at
            }
            fadeFrom = alpha
            fadeTo = 0f
            fadeStart = at
        }
        if (mode == RETURN && at - returnAt >= 0.7f) {
            rest()
            origin = at - m.SWAP
            mode = AUTO
            checked = emptySet()
        }
        now = at
    }

    private fun rest() {
        morphFrom = 0f
        morphTo = 0f
        addedFrom = 0f
        addedTo = 0f
        fadeFrom = 1f
        fadeTo = 1f
        typeStart = Float.POSITIVE_INFINITY
    }

    /** A finger is on the screen: the loop stops where it is and the tweens carry on from there. */
    fun touch() {
        val at = now
        lastTouch = at
        if (mode == RETURN) {
            val alpha = listAlpha()
            mode = MANUAL
            fadeFrom = alpha
            fadeTo = 1f
            fadeStart = at
            return
        }
        if (mode != AUTO) return
        val t = loopTime(at)
        val open = t >= m.TAP_OPEN && t < m.TAP_ADD
        morphFrom = morph()
        addedFrom = added()
        fadeFrom = listAlpha()
        morphTo = if (open) 1f else 0f
        morphStart = at
        addedTo = if (t >= m.INSERT && t < m.SWAP) 1f else 0f
        addedStart = at
        fadeTo = 1f
        fadeStart = at
        typeStart = if (open) at - (t - m.TYPE_START) else Float.POSITIVE_INFINITY
        mode = MANUAL
    }

    /** Returns [OPENED] or [ADDED] when the press did that, else [NOTHING]. */
    fun act(kind: Int): Int {
        touch()
        val at = now
        if (kind == OPEN) {
            if (morphTo != 0f) return NOTHING
            morphFrom = morph()
            morphTo = 1f
            morphStart = at
            typeStart = at + (if (reduced) 0f else 0.5f)
            return OPENED
        }
        if (morphTo != 1f) return NOTHING
        // The letters stay while the dialog shrinks; the next opening starts clean.
        morphFrom = morph()
        morphTo = 0f
        morphStart = at
        if (kind != ADD) return NOTHING
        if (addedTo < MAX_ADDED) {
            addedFrom = added()
            addedTo += 1f
            addedStart = at + 0.2f
        }
        return ADDED
    }

    fun toggle(index: Int) {
        touch()
        checked = if (index in checked) checked - index else checked + index
    }

    companion object {
        private const val AUTO = 0
        private const val MANUAL = 1
        private const val RETURN = 2

        const val OPEN = 0
        const val CANCEL = 1
        const val ADD = 2

        const val NOTHING = 0
        const val OPENED = 1
        const val ADDED = 2

        /** Rows a visitor can add before Add only closes the dialog. */
        const val MAX_ADDED = 3
    }
}
