package com.hapticspro.godot

import android.os.Build
import android.util.Log
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import com.hapticspro.godot.HapticsPlanner.Usage

/**
 * Haptics Pro for Godot: Android plugin v2 singleton "HapticsProAndroid" (bridge v1, API.md 4.1 + 4.3 + 4.4).
 *
 * Godot calls these on its render thread. Nothing here blocks: plans are computed synchronously (cheap, cached
 * device profile) and executed on a background HandlerThread (Vibrator) or the UI thread (View haptics).
 * No method throws: every failure becomes a "haptics_error" signal. Method names use snake_case on purpose
 * (they are the GDScript-facing names); do not add default arguments (Kotlin would add synthetic overloads).
 */
@Suppress("FunctionName", "unused")
class HapticsProAndroid(godot: Godot) : GodotPlugin(godot) {

    companion object {
        const val PLUGIN_NAME = "HapticsProAndroid"
        const val BRIDGE_VERSION = 1
        const val SIGNAL_ERROR = "haptics_error"
        private const val TAG = "HapticsPro"
    }

    private val driver = VibratorDriver({ activity }, ::reportError)

    override fun getPluginName(): String = PLUGIN_NAME

    override fun getPluginSignals(): Set<SignalInfo> = setOf(SignalInfo(SIGNAL_ERROR, String::class.java))

    override fun onMainDestroy() {
        driver.stop()
        driver.shutdown()
        super.onMainDestroy()
    }

    private fun reportError(message: String) {
        Log.w(TAG, message)
        try {
            emitSignal(SIGNAL_ERROR, message)
        } catch (t: Throwable) {
            Log.w(TAG, "emitSignal failed: ${t.message}")
        }
    }

    private inline fun <T> guard(what: String, fallback: T, block: () -> T): T = try {
        block()
    } catch (t: Throwable) {
        reportError("$what: ${t.javaClass.simpleName}: ${t.message}")
        fallback
    }

    // ------------------------------------------------------------ shared core (API.md 4.1)

    @UsedByGodot
    fun bridge_version(): Int = BRIDGE_VERSION

    @UsedByGodot
    fun get_info(): String = guard("get_info", "") {
        val p = driver.profile()
        "Android ${Build.VERSION.RELEASE} (API ${p.apiLevel}) ${Build.MANUFACTURER} ${Build.MODEL}; " +
            "vibrator=${p.hasVibrator} amplitude=${p.amplitudeControl} permission=${p.permissionGranted} " +
            "vibrators=${driver.vibratorCount()} primitives=${p.supportedPrimitives.sorted()} bridge=$BRIDGE_VERSION"
    }

    @UsedByGodot
    fun is_supported(): Boolean = guard("is_supported", false) { driver.profile().canVibrate }

    @UsedByGodot
    fun get_capabilities(): Dictionary = guard("get_capabilities", Dictionary()) {
        val p = driver.profile()
        val d = Dictionary()
        d["has_vibrator"] = p.hasVibrator
        d["amplitude_control"] = p.amplitudeControl
        d["composition"] = p.hasVibrator && p.apiLevel >= 30 && p.supportedPrimitives.isNotEmpty()
        d["primitives"] = p.supportedPrimitives.sorted().toIntArray()
        d["predefined"] = p.hasVibrator && p.apiLevel >= 29
        d["api_level"] = p.apiLevel
        d["vibrator_count"] = driver.vibratorCount()
        d["native_patterns"] = p.canVibrate
        // extras (GDScript merges unknown keys as-is)
        d["vibrate_permission"] = p.permissionGranted
        d["view_haptics"] = p.viewAvailable
        d
    }

    @UsedByGodot
    fun prepare() {
        guard("prepare", Unit) { driver.profile() }
    }

    @UsedByGodot
    fun impact(style: Int, intensity: Float) {
        guard("impact", Unit) { driver.run(HapticsPlanner.impact(driver.profile(), style, intensity), Usage.TOUCH) }
    }

    @UsedByGodot
    fun selection() {
        guard("selection", Unit) { driver.run(HapticsPlanner.selection(driver.profile()), Usage.TOUCH) }
    }

    /** Overloads java.lang.Object.notify() by signature; Godot registers getDeclaredMethods() only. */
    @UsedByGodot
    fun notify(type: Int) {
        guard("notify", Unit) { driver.run(HapticsPlanner.notify(driver.profile(), type), Usage.TOUCH) }
    }

    @UsedByGodot
    fun transient(intensity: Float, sharpness: Float) {
        guard("transient", Unit) {
            driver.run(HapticsPlanner.transient(driver.profile(), intensity, sharpness), Usage.TOUCH)
        }
    }

    /** sharpness has no Android equivalent and is ignored (kept for the shared v1 signature). */
    @UsedByGodot
    @Suppress("UNUSED_PARAMETER")
    fun continuous(duration: Float, intensity: Float, sharpness: Float) {
        guard("continuous", Unit) {
            driver.run(HapticsPlanner.continuous(driver.profile(), duration, intensity), Usage.MEDIA)
        }
    }

    @UsedByGodot
    fun stop() {
        guard("stop", Unit) { driver.stop() }
    }

    // ------------------------------------------------------------ Android extras (API.md 4.3)

    @UsedByGodot
    fun vibrate_oneshot(duration_ms: Int, amplitude: Int) {
        guard("vibrate_oneshot", Unit) {
            driver.run(HapticsPlanner.oneShot(driver.profile(), duration_ms, amplitude), Usage.MEDIA)
        }
    }

    @UsedByGodot
    fun vibrate_waveform(timings_ms: LongArray, amplitudes: IntArray, repeat: Int) {
        guard("vibrate_waveform", Unit) {
            driver.run(HapticsPlanner.waveform(driver.profile(), timings_ms, amplitudes, repeat), Usage.MEDIA)
        }
    }

    @UsedByGodot
    fun play_composition(primitives: IntArray, scales: FloatArray, start_ms: IntArray): Boolean =
        guard("play_composition", false) {
            driver.run(HapticsPlanner.playComposition(driver.profile(), primitives, scales, start_ms), Usage.TOUCH)
        }

    @UsedByGodot
    fun play_predefined(effect_id: Int): Boolean = guard("play_predefined", false) {
        driver.run(HapticsPlanner.predefined(driver.profile(), effect_id), Usage.TOUCH)
    }

    /** true = the constant exists at this API level and was dispatched to the UI thread (the View's own result is
     *  not awaited: waiting would block the render thread). */
    @UsedByGodot
    fun perform_view_haptic(constant: Int): Boolean = guard("perform_view_haptic", false) {
        val act = activity
        if (act == null || !HapticsPlanner.viewConstantAvailable(Build.VERSION.SDK_INT, constant)) {
            false
        } else {
            act.runOnUiThread {
                try {
                    act.window?.decorView?.performHapticFeedback(constant)
                } catch (t: Throwable) {
                    reportError("performHapticFeedback($constant) failed: ${t.message}")
                }
            }
            true
        }
    }

    /** Optional extra (not in bridge v1 core): 0 auto, 1 touch, 2 media, 3 notification. Detect with
     *  has_java_method() (Godot 4.4+) or just call it inside a capabilities check on "api_level". */
    @UsedByGodot
    fun set_vibration_usage(usage: Int) {
        driver.usageOverride = usage.coerceIn(0, 3)
    }
}
