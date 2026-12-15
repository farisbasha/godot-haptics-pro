package com.hapticspro.godot

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import com.hapticspro.godot.HapticsPlanner.Plan
import com.hapticspro.godot.HapticsPlanner.Usage

/**
 * Runs [Plan]s on the device. Vibrator calls go to one background HandlerThread (ordered, never blocks the Godot
 * render thread); View haptics go to the UI thread. Every platform call is wrapped: errors are reported through
 * [onError] and never thrown back across JNI.
 */
internal class VibratorDriver(
    private val activityProvider: () -> Activity?,
    private val onError: (String) -> Unit,
) {
    /** 0 auto (touch for short feedback, media for buzzes/patterns), 1 touch, 2 media, 3 notification. */
    @Volatile var usageOverride: Int = 0

    @Volatile private var profile: DeviceProfile? = null
    private var vibrator: Vibrator? = null
    private var vibratorCount = 0
    private var thread: HandlerThread? = null
    private var handler: Handler? = null
    private val lock = Any()

    val apiLevel: Int get() = Build.VERSION.SDK_INT

    /** Builds (once) and returns the device profile. Cheap after the first call. */
    fun profile(): DeviceProfile {
        profile?.let { return it.copy(viewAvailable = viewAvailable()) }
        synchronized(lock) {
            profile?.let { return it.copy(viewAvailable = viewAvailable()) }
            val p = buildProfile()
            if (context() != null) profile = p // retry later when the activity was not up yet
            return p.copy(viewAvailable = viewAvailable())
        }
    }

    fun vibratorCount(): Int {
        profile()
        return vibratorCount
    }

    private fun viewAvailable(): Boolean = activityProvider()?.window?.decorView != null

    private fun context(): Context? = activityProvider()?.applicationContext

    @SuppressLint("WrongConstant", "NewApi")
    private fun buildProfile(): DeviceProfile {
        val ctx = context() ?: return DeviceProfile(apiLevel, hasVibrator = false, amplitudeControl = false)
        val permission = try {
            ctx.checkCallingOrSelfPermission(Manifest.permission.VIBRATE) == PackageManager.PERMISSION_GRANTED
        } catch (t: Throwable) {
            true
        }
        val vib: Vibrator? = try {
            if (apiLevel >= 31) {
                val vm = ctx.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vibratorCount = vm?.vibratorIds?.size ?: 0
                vm?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                ctx.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
        } catch (t: Throwable) {
            onError("vibrator service unavailable: ${t.message}")
            null
        }
        vibrator = vib
        val has = try { vib?.hasVibrator() == true } catch (t: Throwable) { false }
        if (apiLevel < 31) vibratorCount = if (has) 1 else 0
        val ampCtl = has && apiLevel >= 26 && try { vib?.hasAmplitudeControl() == true } catch (t: Throwable) { false }
        val prims = HashSet<Int>()
        val durations = HashMap<Int, Int>()
        if (has && vib != null && apiLevel >= 30) {
            for (id in HapticsPlanner.ALL_PRIMITIVES) {
                // THUD / SPIN / LOW_TICK are API 31 ids; querying them on 30 just answers false.
                val ok = try { vib.areAllPrimitivesSupported(id) } catch (t: Throwable) { false }
                if (ok) prims.add(id)
            }
            if (apiLevel >= 31 && prims.isNotEmpty()) {
                try {
                    val ids = prims.toIntArray()
                    val d = vib.getPrimitiveDurations(*ids)
                    for (k in ids.indices) if (k < d.size && d[k] > 0) durations[ids[k]] = d[k]
                } catch (t: Throwable) {
                    // fall back to the estimate table
                }
            }
        }
        if (has && !permission) onError("android.permission.VIBRATE is missing from the manifest; haptics disabled")
        return DeviceProfile(apiLevel, has, ampCtl, prims, durations, false, permission)
    }

    private fun ensureHandler(): Handler {
        handler?.let { return it }
        synchronized(lock) {
            handler?.let { return it }
            val t = HandlerThread("HapticsPro")
            t.start()
            thread = t
            val h = Handler(t.looper)
            handler = h
            return h
        }
    }

    fun shutdown() {
        synchronized(lock) {
            thread?.quitSafely()
            thread = null
            handler = null
        }
    }

    // ---------------------------------------------------------------- execution

    /** Queues [plan]. Returns false when there is nothing to play. */
    fun run(plan: Plan?, usage: Usage): Boolean {
        if (plan == null || plan is Plan.None) return false
        if (plan is Plan.ViewHaptic) {
            val act = activityProvider() ?: return run(plan.fallback, usage)
            act.runOnUiThread {
                val done = try {
                    act.window?.decorView?.performHapticFeedback(plan.constant) == true
                } catch (t: Throwable) {
                    onError("performHapticFeedback(${plan.constant}) failed: ${t.message}")
                    false
                }
                if (!done) run(plan.fallback, usage)
            }
            return true
        }
        ensureHandler().post { execute(plan, usage) }
        return true
    }

    fun stop() {
        val h = handler
        if (h == null) {
            cancelNow()
            return
        }
        h.post { cancelNow() }
    }

    private fun cancelNow() {
        try {
            vibrator?.cancel()
        } catch (t: Throwable) {
            onError("cancel failed: ${t.message}")
        }
    }

    private fun usageFor(usage: Usage): Int = when (usageOverride) {
        1 -> 1
        2 -> 2
        3 -> 3
        else -> if (usage == Usage.TOUCH) 1 else 2
    }

    @SuppressLint("MissingPermission", "NewApi")
    private fun execute(plan: Plan, usage: Usage) {
        val vib = vibrator ?: return
        try {
            when (plan) {
                is Plan.LegacyOneShot -> legacyVibrate(vib, plan.ms, usage)
                is Plan.LegacyPattern -> legacyPattern(vib, plan.pattern, plan.repeat, usage)
                is Plan.OneShot -> vibrateEffect(vib, VibrationEffect.createOneShot(plan.ms, plan.amplitude), usage)
                is Plan.Waveform -> vibrateEffect(vib, VibrationEffect.createWaveform(plan.timings, plan.amplitudes, plan.repeat), usage)
                is Plan.Predefined -> vibrateEffect(vib, VibrationEffect.createPredefined(plan.effectId), usage)
                is Plan.Composition -> {
                    val c = VibrationEffect.startComposition()
                    for (k in plan.primitives.indices) c.addPrimitive(plan.primitives[k], plan.scales[k], plan.delaysMs[k])
                    vibrateEffect(vib, c.compose(), usage)
                }
                is Plan.ViewHaptic, Plan.None -> Unit
            }
        } catch (t: Throwable) {
            onError("vibrate failed (${plan.javaClass.simpleName}): ${t.javaClass.simpleName}: ${t.message}")
        }
    }

    @SuppressLint("MissingPermission", "NewApi")
    private fun vibrateEffect(vib: Vibrator, effect: VibrationEffect, usage: Usage) {
        val u = usageFor(usage)
        if (Build.VERSION.SDK_INT >= 33) {
            val vu = when (u) {
                1 -> VibrationAttributes.USAGE_TOUCH
                3 -> VibrationAttributes.USAGE_NOTIFICATION
                else -> VibrationAttributes.USAGE_MEDIA
            }
            vib.vibrate(effect, VibrationAttributes.createForUsage(vu))
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(effect, audioAttributes(u))
        }
    }

    private fun audioAttributes(u: Int): AudioAttributes = AudioAttributes.Builder()
        .setUsage(
            when (u) {
                1 -> AudioAttributes.USAGE_ASSISTANCE_SONIFICATION
                3 -> AudioAttributes.USAGE_NOTIFICATION
                else -> AudioAttributes.USAGE_GAME
            }
        )
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun legacyVibrate(vib: Vibrator, ms: Long, usage: Usage) {
        vib.vibrate(ms, audioAttributes(usageFor(usage)))
    }

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun legacyPattern(vib: Vibrator, pattern: LongArray, repeat: Int, usage: Usage) {
        vib.vibrate(pattern, repeat, audioAttributes(usageFor(usage)))
    }
}
