package com.hapticspro.godot

import com.hapticspro.godot.HapticsPlanner.Plan
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class HapticsPlannerTest {

    private val allPrims = HapticsPlanner.ALL_PRIMITIVES.toSet()
    private val api21 = DeviceProfile(21, hasVibrator = true, amplitudeControl = false)
    private val api26 = DeviceProfile(26, hasVibrator = true, amplitudeControl = true)
    private val api26NoAmp = DeviceProfile(26, hasVibrator = true, amplitudeControl = false)
    private val api29 = DeviceProfile(29, hasVibrator = true, amplitudeControl = true)
    // API 30: only the API 30 primitives exist
    private val api30 = DeviceProfile(30, true, true, setOf(1, 4, 5, 6, 7))
    private val api34 = DeviceProfile(34, true, true, allPrims, viewAvailable = true)
    private val api34NoComp = DeviceProfile(34, true, true, emptySet(), viewAvailable = true)
    private val noVib = DeviceProfile(34, hasVibrator = false, amplitudeControl = false)
    private val noPerm = DeviceProfile(34, true, true, allPrims, permissionGranted = false)

    private fun comp(plan: Plan): Plan.Composition {
        assertTrue("expected Composition, got $plan", plan is Plan.Composition)
        return plan as Plan.Composition
    }

    // ---------------------------------------------------------- impact

    @Test fun impactUsesCompositionPrimitivesOnApi31Plus() {
        assertArrayEquals(intArrayOf(7), comp(HapticsPlanner.impact(api34, 0, 1f)).primitives) // LIGHT -> TICK
        val medium = comp(HapticsPlanner.impact(api34, 1, 1f))
        assertArrayEquals(intArrayOf(1), medium.primitives)
        assertEquals(0.8f, medium.scales[0], 1e-6f)
        assertArrayEquals(intArrayOf(2), comp(HapticsPlanner.impact(api34, 2, 0.5f)).primitives) // HEAVY -> THUD
        assertArrayEquals(intArrayOf(8), comp(HapticsPlanner.impact(api34, 3, 1f)).primitives) // SOFT -> LOW_TICK
        assertArrayEquals(intArrayOf(1), comp(HapticsPlanner.impact(api34, 4, 1f)).primitives) // RIGID -> CLICK
    }

    @Test fun impactFallsBackToApi30PrimitivesWhenThudAndLowTickMissing() {
        assertArrayEquals(intArrayOf(1), comp(HapticsPlanner.impact(api30, 2, 1f)).primitives) // THUD -> CLICK
        assertArrayEquals(intArrayOf(7), comp(HapticsPlanner.impact(api30, 3, 1f)).primitives) // LOW_TICK -> TICK
    }

    @Test fun impactPredefinedOnApi29AndWhenNoPrimitives() {
        assertEquals(Plan.Predefined(5), HapticsPlanner.impact(api29, 2, 1f))
        assertEquals(Plan.Predefined(2), HapticsPlanner.impact(api29, 0, 1f))
        assertEquals(Plan.Predefined(0), HapticsPlanner.impact(api34NoComp, 4, 1f))
    }

    @Test fun impactOneShotOnApi26AndLegacyBelow() {
        assertEquals(Plan.OneShot(28, 255), HapticsPlanner.impact(api26, 2, 1f))
        assertEquals(Plan.OneShot(18, 89), HapticsPlanner.impact(api26, 1, 0.5f)) // 255*0.7*0.5 = 89.25
        assertEquals(Plan.OneShot(12, -1), HapticsPlanner.impact(api26NoAmp, 0, 1f))
        assertEquals(Plan.LegacyOneShot(14), HapticsPlanner.impact(api21, 3, 1f))
    }

    @Test fun impactClampsBadInput() {
        assertArrayEquals(intArrayOf(1), comp(HapticsPlanner.impact(api34, 99, 1f)).primitives) // -> RIGID
        assertArrayEquals(intArrayOf(7), comp(HapticsPlanner.impact(api34, -5, 1f)).primitives) // -> LIGHT
        assertEquals(1f, comp(HapticsPlanner.impact(api34, 4, 7f)).scales[0], 0f)
        assertSame(Plan.None, HapticsPlanner.impact(api34, 1, 0f))
        assertSame(Plan.None, HapticsPlanner.impact(api34, 1, Float.NaN))
    }

    @Test fun nothingPlaysWithoutVibratorOrPermission() {
        assertSame(Plan.None, HapticsPlanner.impact(noVib, 1, 1f))
        assertSame(Plan.None, HapticsPlanner.selection(noVib))
        assertSame(Plan.None, HapticsPlanner.notify(noPerm, 0))
        assertSame(Plan.None, HapticsPlanner.transient(noVib, 1f, 0.5f))
        assertSame(Plan.None, HapticsPlanner.continuous(noVib, 1f, 1f))
        assertSame(Plan.None, HapticsPlanner.oneShot(noVib, 100, 255))
        assertNull(HapticsPlanner.playComposition(noVib, intArrayOf(1), floatArrayOf(1f), intArrayOf(0)))
        assertNull(HapticsPlanner.predefined(noPerm, 0))
    }

    // ---------------------------------------------------------- selection / notify

    @Test fun selectionPrefersViewHapticOnApi30PlusWithCompositionFallback() {
        val p = HapticsPlanner.selection(api34)
        assertTrue(p is Plan.ViewHaptic)
        p as Plan.ViewHaptic
        assertEquals(4, p.constant)
        val fb = comp(p.fallback)
        assertArrayEquals(intArrayOf(7), fb.primitives)
        assertEquals(0.5f, fb.scales[0], 0f)
        // no view (activity gone) -> composition directly
        assertTrue(HapticsPlanner.selection(api34.copy(viewAvailable = false)) is Plan.Composition)
        assertEquals(Plan.Predefined(2), HapticsPlanner.selection(api29))
        assertEquals(Plan.OneShot(8, 110), HapticsPlanner.selection(api26))
        assertEquals(Plan.LegacyOneShot(8), HapticsPlanner.selection(api21))
    }

    @Test fun notifyCompositions() {
        val ok = comp(HapticsPlanner.notify(api34, 0))
        assertArrayEquals(intArrayOf(1, 1), ok.primitives)
        assertArrayEquals(floatArrayOf(0.6f, 1f), ok.scales, 0f)
        assertArrayEquals(intArrayOf(0, 78), ok.delaysMs) // 90 - 12 ms CLICK
        val warn = comp(HapticsPlanner.notify(api34, 1))
        assertArrayEquals(intArrayOf(0, 138), warn.delaysMs)
        val err = comp(HapticsPlanner.notify(api34, 2))
        assertArrayEquals(intArrayOf(2, 2, 2), err.primitives)
        assertArrayEquals(intArrayOf(0, 30, 30), err.delaysMs) // THUD 50 ms
        // API 30: no THUD -> CLICK x3
        assertArrayEquals(intArrayOf(1, 1, 1), comp(HapticsPlanner.notify(api30, 2)).primitives)
    }

    @Test fun notifyViewFallbackAndPredefinedAndWaveform() {
        val v = HapticsPlanner.notify(api34NoComp, 0)
        assertTrue(v is Plan.ViewHaptic)
        assertEquals(16, (v as Plan.ViewHaptic).constant)
        assertEquals(Plan.Predefined(1), v.fallback)
        assertEquals(17, (HapticsPlanner.notify(api34NoComp, 2) as Plan.ViewHaptic).constant)
        assertEquals(Plan.Predefined(1), HapticsPlanner.notify(api34NoComp, 1)) // WARNING has no view constant
        assertEquals(Plan.Predefined(5), HapticsPlanner.notify(api29, 2))
        val wf = HapticsPlanner.notify(api26, 0) as Plan.Waveform
        assertArrayEquals(longArrayOf(18, 72, 22), wf.timings)
        assertArrayEquals(intArrayOf(150, 0, 255), wf.amplitudes)
        val legacy = HapticsPlanner.notify(api21, 2) as Plan.LegacyPattern
        assertArrayEquals(longArrayOf(0, 25, 55, 25, 55, 25), legacy.pattern)
        assertEquals(-1, legacy.repeat)
    }

    // ---------------------------------------------------------- transient / continuous

    @Test fun transientPrimitiveTable() {
        assertEquals(2, HapticsPlanner.transientPrimitive(0.6f, 0.1f))
        assertEquals(8, HapticsPlanner.transientPrimitive(0.59f, 0.1f))
        assertEquals(1, HapticsPlanner.transientPrimitive(0.5f, 0.3f))
        assertEquals(7, HapticsPlanner.transientPrimitive(0.49f, 0.9f))
        val c = comp(HapticsPlanner.transient(api34, 0.7f, 0.9f))
        assertArrayEquals(intArrayOf(1), c.primitives)
        assertEquals(0.7f, c.scales[0], 0f)
    }

    @Test fun transientFallbacksByApiLevel() {
        assertEquals(Plan.Predefined(0), HapticsPlanner.transient(api29, 0.8f, 0.5f))
        assertEquals(Plan.Predefined(2), HapticsPlanner.transient(api29, 0.3f, 0.5f))
        assertEquals(Plan.OneShot(20, 128), HapticsPlanner.transient(api26, 0.5f, 0.5f)) // 10+20*0.5, 127.5
        assertEquals(Plan.OneShot(30, -1), HapticsPlanner.transient(api26NoAmp, 1f, 0f))
        assertEquals(Plan.LegacyOneShot(10), HapticsPlanner.transient(api21, 1f, 1f))
    }

    @Test fun continuousIsOneShotWithClampedDuration() {
        assertEquals(Plan.OneShot(250, 204), HapticsPlanner.continuous(api34, 0.25f, 0.8f))
        assertEquals(Plan.OneShot(30_000, 255), HapticsPlanner.continuous(api34, 99f, 1f))
        assertEquals(Plan.OneShot(10, 255), HapticsPlanner.continuous(api34, 0f, 1f))
        assertEquals(Plan.LegacyOneShot(500), HapticsPlanner.continuous(api21, 0.5f, 1f))
        assertSame(Plan.None, HapticsPlanner.continuous(api34, Float.NaN, 1f))
    }

    // ---------------------------------------------------------- raw extras

    @Test fun oneShotAmplitudeRules() {
        assertEquals(Plan.OneShot(100, 255), HapticsPlanner.oneShot(api34, 100, 999))
        assertEquals(Plan.OneShot(100, -1), HapticsPlanner.oneShot(api34, 100, -1))
        assertEquals(Plan.OneShot(100, -1), HapticsPlanner.oneShot(api26NoAmp, 100, 40))
        assertSame(Plan.None, HapticsPlanner.oneShot(api34, 100, 0))
        assertSame(Plan.None, HapticsPlanner.oneShot(api34, 0, 100))
        assertEquals(Plan.LegacyOneShot(100), HapticsPlanner.oneShot(api21, 100, 50))
    }

    @Test fun waveformSanitising() {
        val wf = HapticsPlanner.waveform(api34, longArrayOf(10, -5, 20, 7), intArrayOf(300, 0, 40), 9) as Plan.Waveform
        assertArrayEquals(longArrayOf(10, 0, 20), wf.timings)
        assertArrayEquals(intArrayOf(255, 0, 40), wf.amplitudes)
        assertEquals(-1, wf.repeat)
        val noAmp = HapticsPlanner.waveform(api26NoAmp, longArrayOf(10, 10), intArrayOf(40, 0), 0) as Plan.Waveform
        assertArrayEquals(intArrayOf(-1, 0), noAmp.amplitudes)
        assertEquals(0, noAmp.repeat)
        assertSame(Plan.None, HapticsPlanner.waveform(api34, longArrayOf(0, 0), intArrayOf(255, 255), -1))
        assertSame(Plan.None, HapticsPlanner.waveform(api34, longArrayOf(10, 10), intArrayOf(0, 0), -1))
        assertSame(Plan.None, HapticsPlanner.waveform(api34, longArrayOf(), intArrayOf(), -1))
    }

    @Test fun waveformToLegacyPatternMergesOnOffSegments() {
        // GDScript-style waveform with leading gap: off 30, on 20 (a=200), on 10 (a=90), off 40, on 15
        val p = HapticsPlanner.waveform(api21, longArrayOf(30, 20, 10, 40, 15), intArrayOf(0, 200, 90, 0, 255), -1)
        p as Plan.LegacyPattern
        assertArrayEquals(longArrayOf(30, 30, 40, 15), p.pattern)
        // starting "on": leading off gap of 0
        val q = HapticsPlanner.legacyPattern(longArrayOf(12, 50, 12), intArrayOf(255, 0, 255), 1)
        assertArrayEquals(longArrayOf(0, 12, 50, 12), q.pattern)
        assertEquals(2, q.repeat)
        // repeat index pointing into a merged segment cannot be represented
        assertEquals(-1, HapticsPlanner.legacyPattern(longArrayOf(10, 10, 5), intArrayOf(100, 200, 0), 1).repeat)
    }

    @Test fun compositionDelaysUseDeviceDurationsThenEstimates() {
        val prims = intArrayOf(1, 2, 7)
        val starts = intArrayOf(0, 100, 120)
        // estimates: CLICK 12, THUD 50 -> [0, 88, 0] (THUD ends at 150, TICK requested at 120)
        assertArrayEquals(intArrayOf(0, 88, 0), HapticsPlanner.compositionDelays(api34, prims, starts))
        val measured = api34.copy(primitiveDurations = mapOf(1 to 20, 2 to 10))
        assertArrayEquals(intArrayOf(0, 80, 10), HapticsPlanner.compositionDelays(measured, prims, starts))
        // first primitive delayed by its own start
        assertArrayEquals(intArrayOf(40), HapticsPlanner.compositionDelays(api34, intArrayOf(1), intArrayOf(40)))
    }

    @Test fun playCompositionValidation() {
        val ok = HapticsPlanner.playComposition(api34, intArrayOf(1, 7), floatArrayOf(2f, -1f), intArrayOf(0, 50))!!
        assertArrayEquals(floatArrayOf(1f, 0f), ok.scales, 0f)
        assertArrayEquals(intArrayOf(0, 38), ok.delaysMs)
        assertNull(HapticsPlanner.playComposition(api29, intArrayOf(1), floatArrayOf(1f), intArrayOf(0)))
        assertNull(HapticsPlanner.playComposition(api30, intArrayOf(2), floatArrayOf(1f), intArrayOf(0))) // THUD on 30
        assertNull(HapticsPlanner.playComposition(api34, intArrayOf(1, 1), floatArrayOf(1f), intArrayOf(0, 1)))
        assertNull(HapticsPlanner.playComposition(api34, intArrayOf(), floatArrayOf(), intArrayOf()))
        assertNull(HapticsPlanner.playComposition(api34, intArrayOf(99), floatArrayOf(1f), intArrayOf(0)))
    }

    @Test fun predefinedAndViewConstantGuards() {
        assertEquals(Plan.Predefined(5), HapticsPlanner.predefined(api29, 5))
        assertNull(HapticsPlanner.predefined(api29, 3))
        assertNull(HapticsPlanner.predefined(api26, 0))
        assertTrue(HapticsPlanner.viewConstantAvailable(21, 4)) // CLOCK_TICK
        assertFalse(HapticsPlanner.viewConstantAvailable(29, 16)) // CONFIRM needs 30
        assertTrue(HapticsPlanner.viewConstantAvailable(30, 17))
        assertFalse(HapticsPlanner.viewConstantAvailable(33, 26)) // SEGMENT_TICK needs 34
        assertTrue(HapticsPlanner.viewConstantAvailable(34, 27))
        assertFalse(HapticsPlanner.viewConstantAvailable(35, 999))
    }
}
