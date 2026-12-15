package com.hapticspro.godot

import kotlin.math.roundToInt

/**
 * Pure mapping logic (no android.* imports, unit-tested on the JVM): turns bridge calls into a [Plan] for the
 * device described by [DeviceProfile]. The Android executor ([VibratorDriver]) only runs plans.
 * Tables follow API.md 4.3 / 5.2 (bridge v1).
 */
object HapticsPlanner {

    // VibrationEffect.Composition.PRIMITIVE_* (CLICK/QUICK_RISE/SLOW_RISE/QUICK_FALL/TICK API 30; THUD/SPIN/LOW_TICK API 31)
    const val PRIM_CLICK = 1
    const val PRIM_THUD = 2
    const val PRIM_SPIN = 3
    const val PRIM_QUICK_RISE = 4
    const val PRIM_SLOW_RISE = 5
    const val PRIM_QUICK_FALL = 6
    const val PRIM_TICK = 7
    const val PRIM_LOW_TICK = 8
    val ALL_PRIMITIVES = intArrayOf(PRIM_CLICK, PRIM_THUD, PRIM_SPIN, PRIM_QUICK_RISE, PRIM_SLOW_RISE, PRIM_QUICK_FALL, PRIM_TICK, PRIM_LOW_TICK)

    /** Estimates when Vibrator.getPrimitiveDurations (API 31) is unavailable (API.md 5.2). */
    val PRIMITIVE_DURATION_MS = mapOf(
        PRIM_CLICK to 12, PRIM_THUD to 50, PRIM_SPIN to 70, PRIM_QUICK_RISE to 150,
        PRIM_SLOW_RISE to 500, PRIM_QUICK_FALL to 100, PRIM_TICK to 5, PRIM_LOW_TICK to 10,
    )

    // VibrationEffect.EFFECT_* (API 29)
    const val EFFECT_CLICK = 0
    const val EFFECT_DOUBLE_CLICK = 1
    const val EFFECT_TICK = 2
    const val EFFECT_HEAVY_CLICK = 5
    val PREDEFINED_EFFECTS = setOf(EFFECT_CLICK, EFFECT_DOUBLE_CLICK, EFFECT_TICK, EFFECT_HEAVY_CLICK)

    // HapticFeedbackConstants -> minimum API level (from platforms/android-35/data/api-versions.xml)
    const val HFC_CLOCK_TICK = 4
    const val HFC_CONFIRM = 16
    const val HFC_REJECT = 17
    val VIEW_CONSTANT_MIN_API = mapOf(
        0 to 3,   // LONG_PRESS
        1 to 5,   // VIRTUAL_KEY
        3 to 8,   // KEYBOARD_TAP / KEYBOARD_PRESS (27, same value)
        4 to 21,  // CLOCK_TICK
        6 to 23,  // CONTEXT_CLICK
        7 to 27,  // KEYBOARD_RELEASE
        8 to 27,  // VIRTUAL_KEY_RELEASE
        9 to 27,  // TEXT_HANDLE_MOVE
        12 to 30, // GESTURE_START
        13 to 30, // GESTURE_END
        16 to 30, // CONFIRM
        17 to 30, // REJECT
        21 to 34, // TOGGLE_ON
        22 to 34, // TOGGLE_OFF
        23 to 34, // GESTURE_THRESHOLD_ACTIVATE
        24 to 34, // GESTURE_THRESHOLD_DEACTIVATE
        25 to 34, // DRAG_START
        26 to 34, // SEGMENT_TICK
        27 to 34, // SEGMENT_FREQUENT_TICK
    )

    const val DEFAULT_AMPLITUDE = -1
    const val MAX_DURATION_MS = 30_000L

    /** Usage class of a call; the executor maps it to VibrationAttributes / AudioAttributes. */
    enum class Usage { TOUCH, MEDIA }

    sealed class Plan {
        object None : Plan()
        class Composition(val primitives: IntArray, val scales: FloatArray, val delaysMs: IntArray) : Plan()
        data class Predefined(val effectId: Int) : Plan()
        /** API 26+: amplitude 1..255 or [DEFAULT_AMPLITUDE]. */
        data class OneShot(val ms: Long, val amplitude: Int) : Plan()
        /** API 26+: parallel arrays, amplitude 0 = off, -1 = default. */
        class Waveform(val timings: LongArray, val amplitudes: IntArray, val repeat: Int) : Plan()
        /** API < 26: Vibrator.vibrate(long). */
        data class LegacyOneShot(val ms: Long) : Plan()
        /** API < 26: Vibrator.vibrate(long[] offOnPattern, repeat). */
        class LegacyPattern(val pattern: LongArray, val repeat: Int) : Plan()
        /** View.performHapticFeedback(constant) on the UI thread; [fallback] runs when it reports false. */
        class ViewHaptic(val constant: Int, val fallback: Plan) : Plan()
    }

    // ---------------------------------------------------------------- helpers

    fun clamp01(v: Float): Float = if (v.isNaN()) 0f else v.coerceIn(0f, 1f)

    fun amp(level: Float): Int = (255f * clamp01(level)).roundToInt().coerceIn(1, 255)

    private fun oneShotAmp(p: DeviceProfile, level: Float): Int = if (p.amplitudeControl) amp(level) else DEFAULT_AMPLITUDE

    fun supports(p: DeviceProfile, prim: Int): Boolean = p.apiLevel >= 30 && p.supportedPrimitives.contains(prim)

    /** Primitive with the documented fallbacks (THUD -> CLICK, LOW_TICK -> TICK); 0 when none is supported. */
    fun pickPrimitive(p: DeviceProfile, wanted: Int): Int {
        if (supports(p, wanted)) return wanted
        val alt = when (wanted) {
            PRIM_THUD -> PRIM_CLICK
            PRIM_LOW_TICK -> PRIM_TICK
            else -> 0
        }
        return if (alt != 0 && supports(p, alt)) alt else 0
    }

    /** API.md transient row: sharpness < 0.3 -> THUD (i >= 0.6) / LOW_TICK; else CLICK (i >= 0.5) / TICK. */
    fun transientPrimitive(intensity: Float, sharpness: Float): Int =
        if (sharpness < 0.3f) (if (intensity >= 0.6f) PRIM_THUD else PRIM_LOW_TICK)
        else (if (intensity >= 0.5f) PRIM_CLICK else PRIM_TICK)

    fun transientMs(sharpness: Float): Long = (10f + 20f * (1f - clamp01(sharpness))).roundToInt().toLong()

    private fun durationOf(p: DeviceProfile, prim: Int): Int =
        p.primitiveDurations[prim]?.takeIf { it > 0 } ?: PRIMITIVE_DURATION_MS[prim] ?: 0

    /**
     * Absolute start times -> Composition delays. The cursor is where the previous primitive actually ends, so a
     * start that overlaps it gets delay 0 and later delays are measured from the real end (matches GDScript
     * HapticAndroidConverter.composition_delays).
     */
    fun compositionDelays(p: DeviceProfile, primitives: IntArray, startMs: IntArray): IntArray {
        val out = IntArray(primitives.size)
        var prevEnd = 0
        for (i in primitives.indices) {
            val start = startMs[i].coerceAtLeast(0)
            out[i] = (start - prevEnd).coerceAtLeast(0)
            prevEnd = maxOf(start, prevEnd) + durationOf(p, primitives[i])
        }
        return out
    }

    private fun composition(p: DeviceProfile, prims: IntArray, scales: FloatArray, starts: IntArray): Plan.Composition =
        Plan.Composition(prims, FloatArray(scales.size) { clamp01(scales[it]) }, compositionDelays(p, prims, starts))

    private fun single(p: DeviceProfile, prim: Int, scale: Float): Plan.Composition =
        composition(p, intArrayOf(prim), floatArrayOf(scale), intArrayOf(0))

    // ---------------------------------------------------------------- semantic calls

    /** style 0..4 = LIGHT, MEDIUM, HEAVY, SOFT, RIGID (clamped). */
    fun impact(p: DeviceProfile, style: Int, intensity: Float): Plan {
        if (!p.canVibrate) return Plan.None
        val i = clamp01(intensity)
        if (i < 0.01f) return Plan.None
        val s = style.coerceIn(0, 4)
        val wanted = intArrayOf(PRIM_TICK, PRIM_CLICK, PRIM_THUD, PRIM_LOW_TICK, PRIM_CLICK)[s]
        val scale = if (s == 1) i * 0.8f else i
        val prim = pickPrimitive(p, wanted)
        if (prim != 0) return single(p, prim, scale)
        if (p.apiLevel >= 29) {
            return Plan.Predefined(intArrayOf(EFFECT_TICK, EFFECT_CLICK, EFFECT_HEAVY_CLICK, EFFECT_TICK, EFFECT_CLICK)[s])
        }
        if (p.apiLevel >= 26) {
            val ms = longArrayOf(12, 18, 28, 16, 10)[s]
            val f = floatArrayOf(0.45f, 0.7f, 1.0f, 0.4f, 0.9f)[s]
            return Plan.OneShot(ms, oneShotAmp(p, f * i))
        }
        return Plan.LegacyOneShot(longArrayOf(12, 18, 28, 14, 10)[s])
    }

    private fun selectionNoView(p: DeviceProfile): Plan {
        val prim = pickPrimitive(p, PRIM_TICK)
        if (prim != 0) return single(p, prim, 0.5f)
        if (p.apiLevel >= 29) return Plan.Predefined(EFFECT_TICK)
        if (p.apiLevel >= 26) return Plan.OneShot(8, if (p.amplitudeControl) 110 else DEFAULT_AMPLITUDE)
        return Plan.LegacyOneShot(8)
    }

    fun selection(p: DeviceProfile): Plan {
        if (!p.canVibrate) return Plan.None
        if (p.apiLevel >= 30 && p.viewAvailable) return Plan.ViewHaptic(HFC_CLOCK_TICK, selectionNoView(p))
        return selectionNoView(p)
    }

    // notify waveforms (API < 29): parallel timings / amplitudes, first segment on.
    val NOTIFY_WAVEFORMS: Array<Pair<LongArray, IntArray>> = arrayOf(
        longArrayOf(18, 72, 22) to intArrayOf(150, 0, 255),               // SUCCESS
        longArrayOf(20, 130, 20) to intArrayOf(230, 0, 230),              // WARNING
        longArrayOf(25, 55, 25, 55, 25) to intArrayOf(255, 0, 255, 0, 255), // ERROR
    )

    /** type 0 SUCCESS, 1 WARNING, 2 ERROR (clamped). */
    fun notify(p: DeviceProfile, type: Int): Plan {
        if (!p.canVibrate) return Plan.None
        val t = type.coerceIn(0, 2)
        val click = pickPrimitive(p, PRIM_CLICK)
        if (click != 0) {
            return when (t) {
                0 -> composition(p, intArrayOf(click, click), floatArrayOf(0.6f, 1.0f), intArrayOf(0, 90))
                1 -> composition(p, intArrayOf(click, click), floatArrayOf(0.9f, 0.9f), intArrayOf(0, 150))
                else -> {
                    val heavy = if (supports(p, PRIM_THUD)) PRIM_THUD else click
                    composition(p, intArrayOf(heavy, heavy, heavy), floatArrayOf(1f, 1f, 1f), intArrayOf(0, 80, 160))
                }
            }
        }
        val predefined: Plan? = if (p.apiLevel >= 29) {
            Plan.Predefined(if (t == 2) EFFECT_HEAVY_CLICK else EFFECT_DOUBLE_CLICK)
        } else null
        if (p.apiLevel >= 30 && p.viewAvailable && t != 1) {
            return Plan.ViewHaptic(if (t == 0) HFC_CONFIRM else HFC_REJECT, predefined ?: Plan.None)
        }
        if (predefined != null) return predefined
        val wf = NOTIFY_WAVEFORMS[t]
        return waveform(p, wf.first, wf.second, -1)
    }

    fun transient(p: DeviceProfile, intensity: Float, sharpness: Float): Plan {
        if (!p.canVibrate) return Plan.None
        val i = clamp01(intensity)
        if (i < 0.01f) return Plan.None
        val s = clamp01(sharpness)
        val prim = pickPrimitive(p, transientPrimitive(i, s))
        if (prim != 0) return single(p, prim, i)
        if (p.apiLevel >= 29) return Plan.Predefined(if (i >= 0.5f) EFFECT_CLICK else EFFECT_TICK)
        val ms = transientMs(s)
        if (p.apiLevel >= 26) return Plan.OneShot(ms, oneShotAmp(p, i))
        return Plan.LegacyOneShot(ms)
    }

    /** duration in seconds (clamped 0.01..30); sharpness is ignored on Android. */
    fun continuous(p: DeviceProfile, durationS: Float, intensity: Float): Plan {
        if (!p.canVibrate) return Plan.None
        val i = clamp01(intensity)
        if (i < 0.01f || durationS.isNaN()) return Plan.None
        val ms = (durationS.coerceIn(0.01f, 30f) * 1000f).roundToInt().toLong()
        if (p.apiLevel >= 26) return Plan.OneShot(ms, oneShotAmp(p, i))
        return Plan.LegacyOneShot(ms)
    }

    // ---------------------------------------------------------------- raw extras (API.md 4.3)

    fun oneShot(p: DeviceProfile, durationMs: Int, amplitude: Int): Plan {
        if (!p.canVibrate || durationMs <= 0 || amplitude == 0) return Plan.None
        val ms = durationMs.toLong().coerceIn(1L, MAX_DURATION_MS)
        if (p.apiLevel < 26) return Plan.LegacyOneShot(ms)
        val a = when {
            amplitude < 0 -> DEFAULT_AMPLITUDE
            !p.amplitudeControl -> DEFAULT_AMPLITUDE
            else -> amplitude.coerceIn(1, 255)
        }
        return Plan.OneShot(ms, a)
    }

    /**
     * Sanitises a waveform: parallel length = min of both, timings >= 0 (each capped at 30 s), amplitudes 0..255,
     * > 0 -> DEFAULT_AMPLITUDE without amplitude control, invalid repeat -> -1. All-zero timings or no "on"
     * segment -> None. API < 26 -> legacy off/on pattern.
     */
    fun waveform(p: DeviceProfile, timings: LongArray, amplitudes: IntArray, repeat: Int): Plan {
        if (!p.canVibrate) return Plan.None
        val n = minOf(timings.size, amplitudes.size)
        if (n == 0) return Plan.None
        val t = LongArray(n) { timings[it].coerceIn(0L, MAX_DURATION_MS) }
        val a = IntArray(n) {
            val v = amplitudes[it]
            when {
                v == 0 -> 0
                v < 0 -> DEFAULT_AMPLITUDE
                !p.amplitudeControl -> DEFAULT_AMPLITUDE
                else -> v.coerceIn(1, 255)
            }
        }
        if (t.all { it == 0L }) return Plan.None
        if ((0 until n).none { a[it] != 0 && t[it] > 0 }) return Plan.None
        val r = if (repeat in 0 until n) repeat else -1
        if (p.apiLevel >= 26) return Plan.Waveform(t, a, r)
        return legacyPattern(t, a, r)
    }

    /**
     * Parallel (timing, amplitude) segments -> legacy off/on alternating pattern starting with an off gap.
     * Adjacent segments of the same on/off state merge. Repeat index is mapped to the matching pattern index
     * (or -1 when it cannot be represented).
     */
    fun legacyPattern(timings: LongArray, amplitudes: IntArray, repeat: Int): Plan.LegacyPattern {
        val out = ArrayList<Long>()
        var wantOn = false // pattern[0] is an off gap
        var repeatIdx = -1
        out.add(0L)
        for (i in timings.indices) {
            val on = amplitudes[i] != 0
            if (on != wantOn) {
                out.add(0L)
                wantOn = on
            }
            if (i == repeat) repeatIdx = out.size - 1
            out[out.size - 1] = out[out.size - 1] + timings[i]
        }
        // a repeat must start at a segment boundary; when merged into the middle of one, drop the repeat
        if (repeat >= 0 && repeatIdx >= 0) {
            var startOfMerged = true
            if (repeat > 0) {
                val prevOn = amplitudes[repeat - 1] != 0
                val curOn = amplitudes[repeat] != 0
                startOfMerged = prevOn != curOn
            }
            if (!startOfMerged) repeatIdx = -1
        }
        return Plan.LegacyPattern(out.toLongArray(), repeatIdx)
    }

    /** null = rejected (API < 30, empty, length mismatch or an unsupported primitive) -> bridge returns false. */
    fun playComposition(p: DeviceProfile, primitives: IntArray, scales: FloatArray, startMs: IntArray): Plan.Composition? {
        if (!p.canVibrate || p.apiLevel < 30) return null
        val n = primitives.size
        if (n == 0 || scales.size != n || startMs.size != n) return null
        if (primitives.any { !supports(p, it) }) return null
        return composition(p, primitives, scales, startMs)
    }

    fun predefined(p: DeviceProfile, effectId: Int): Plan.Predefined? {
        if (!p.canVibrate || p.apiLevel < 29 || effectId !in PREDEFINED_EFFECTS) return null
        return Plan.Predefined(effectId)
    }

    /** true when [constant] is a known HapticFeedbackConstants value available at this API level. */
    fun viewConstantAvailable(apiLevel: Int, constant: Int): Boolean {
        val min = VIEW_CONSTANT_MIN_API[constant] ?: return false
        return apiLevel >= min
    }
}

/** What the planner knows about the device. */
data class DeviceProfile(
    val apiLevel: Int,
    val hasVibrator: Boolean,
    val amplitudeControl: Boolean,
    val supportedPrimitives: Set<Int> = emptySet(),
    val primitiveDurations: Map<Int, Int> = emptyMap(),
    val viewAvailable: Boolean = false,
    val permissionGranted: Boolean = true,
) {
    val canVibrate: Boolean get() = hasVibrator && permissionGranted
}
